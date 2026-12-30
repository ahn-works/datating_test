const express = require('express');
const cors = require('cors');
const crypto = require('crypto');
const admin = require('firebase-admin');
const { deleteAccount } = require('./account_deletion');

// Initialize Firebase Admin SDK if not already initialized.
// - Firebase Functions / GCP: 인자 없이 기본 자격으로(기존 동작 그대로).
// - Vercel 등 외부 호스트: FIREBASE_SERVICE_ACCOUNT(JSON 문자열) 환경변수로 초기화.
if (admin.apps.length === 0) {
  try {
    let saRaw = (process.env.FIREBASE_SERVICE_ACCOUNT || '').trim();
    if (saRaw) {
      // JSON 그대로({ 로 시작) 또는 base64(붙여넣기 줄바꿈 깨짐 방지) 둘 다 받는다.
      if (!saRaw.startsWith('{')) {
        try { saRaw = Buffer.from(saRaw, 'base64').toString('utf8').trim(); } catch (_) {}
      }
      admin.initializeApp({ credential: admin.credential.cert(JSON.parse(saRaw)) });
    } else {
      admin.initializeApp();
    }
  } catch (e) {
    console.warn('[ServerProxy] Firebase Admin init notice:', e.message);
  }
}

const ADMIN_EMAILS = (process.env.ADMIN_EMAILS || '').split(',').map(s => s.trim().toLowerCase()).filter(Boolean);

const app = express();
app.use(cors({ origin: true }));
app.use(express.json());

// Naver API HUB keys are server-only. A signed-in user may search a place,
// while the weekly job supplies curated places for browse screens.
async function requireUser(req, res) {
  const match = /^Bearer (.+)$/.exec(req.get('authorization') || '');
  if (!match) { res.status(401).json({ error: '로그인이 필요해요.' }); return false; }
  try {
    const decoded = await admin.auth().verifyIdToken(match[1]);
    req.authUid = decoded.uid;
    return true;
  } catch (_) {
    res.status(401).json({ error: '로그인 상태를 확인해 주세요.' });
    return false;
  }
}

let naverCachedCredentials = null;
async function naverCredentials() {
  if (naverCachedCredentials) return naverCachedCredentials;
  let id = process.env.NAVER_API_HUB_CLIENT_ID || process.env.NAVER_MAP_CLIENT_ID || '';
  let secret = process.env.NAVER_API_HUB_CLIENT_SECRET || process.env.NAVER_MAP_CLIENT_SECRET || '';
  if (!id || !secret) {
    try {
      const db = getDb();
      const naverDoc = await db.collection('app_config').doc('naver').get();
      if (naverDoc.exists) {
        const d = naverDoc.data() || {};
        id = id || d.naverClientId || d.naverMapClientId || '';
        secret = secret || d.naverClientSecret || d.naverMapClientSecret || '';
      }
    } catch (_) {}
  }
  if (id && secret) {
    naverCachedCredentials = { id, secret };
  }
  return { id, secret };
}

function coordinate(value, min, max) {
  let n = Number(value);
  if (n > max) n /= 10000000;
  return Number.isFinite(n) && n > min && n < max ? n : null;
}

// 장소 검색 = NAVER API HUB(NCP) 지역 검색. 2026-07-31 부터 네이버 개발자센터(openapi.naver.com)에서는
// 검색 API 를 새로 쓸 수 없고, 개발자센터 키는 API HUB 에서 못 쓴다. 키는 NCP 콘솔
// (NAVER API HUB > Application > 인증 정보)에서 발급한다.
// 키 후보를 순서대로 시도해 처음 성공하는 것을 쓴다(값은 절대 응답·로그에 남기지 않고 '출처 이름'만 남긴다):
//   1) 환경변수 NAVER_APIHUB_CLIENT_ID / NAVER_APIHUB_CLIENT_SECRET   (권장 이름)
//   2) 환경변수 oomu_Client_ID / oomu_Client_Secret                   (대표님이 올린 이름)
//   3) 환경변수 NAVER_CLIENT_ID / NAVER_CLIENT_SECRET
//   4) Firestore config/api_keys 의 naverApihubClientId/Secret, naverClientId/Secret, naverMapClientId/Secret
const NAVER_APIHUB_LOCAL_URL = 'https://naverapihub.apigw.ntruss.com/search/v1/local';

// 키 후보는 5분 동안 기억한다(검색마다 Firestore 를 읽으면 그만큼 느려진다). 전부 거절되면 바로 버린다.
let naverCandidatesCache = { at: 0, list: [] };
const NAVER_CANDIDATES_TTL_MS = 5 * 60 * 1000;

async function naverSearchCandidates() {
  if (naverCandidatesCache.list.length && Date.now() - naverCandidatesCache.at < NAVER_CANDIDATES_TTL_MS) {
    return naverCandidatesCache.list;
  }
  const list = [];
  const add = (source, id, secret) => {
    id = String(id || '').trim();
    secret = String(secret || '').trim();
    if (id && secret && !list.some((c) => c.id === id && c.secret === secret)) list.push({ source, id, secret });
  };
  add('env:NAVER_APIHUB_CLIENT_ID', process.env.NAVER_APIHUB_CLIENT_ID, process.env.NAVER_APIHUB_CLIENT_SECRET);
  add('env:oomu_Client_ID', process.env.oomu_Client_ID, process.env.oomu_Client_Secret);
  add('env:NAVER_CLIENT_ID', process.env.NAVER_CLIENT_ID, process.env.NAVER_CLIENT_SECRET);
  try {
    const db = getDb();
    if (db) {
      const apiDoc = await db.collection('config').doc('api_keys').get();
      if (apiDoc.exists) {
        const cfg = apiDoc.data() || {};
        add('firestore:naverApihubClientId', cfg.naverApihubClientId, cfg.naverApihubClientSecret);
        add('firestore:naverClientId', cfg.naverClientId, cfg.naverClientSecret);
        add('firestore:naverMapClientId', cfg.naverMapClientId, cfg.naverMapClientSecret);
      }
    }
  } catch (_) {}
  if (list.length) naverCandidatesCache = { at: Date.now(), list };
  return list;
}

// 키 후보를 순서대로 API HUB 에 물어 처음 성공한 응답을 돌려준다. 실패한 시도는 원인(상태·코드)만 모은다.
async function searchNaverLocal(query, candidates, fetchImpl = fetch) {
  const url = `${NAVER_APIHUB_LOCAL_URL}?query=${encodeURIComponent(query)}&display=5&sort=random`;
  const attempts = [];
  for (const c of candidates) {
    let upstream;
    try {
      upstream = await fetchImpl(url, {
        headers: { 'X-NCP-APIGW-API-KEY-ID': c.id, 'X-NCP-APIGW-API-KEY': c.secret },
        signal: AbortSignal.timeout(2500),
      });
    } catch (e) {
      attempts.push({ source: c.source, status: 0, code: 'NETWORK', message: String(e.name || 'error') });
      continue;
    }
    if (upstream.ok) return { data: await upstream.json(), attempts };
    // 원인을 구분할 수 있게 상태·오류 코드·메시지만 남긴다(키 값은 절대 남기지 않는다).
    let code = '';
    let message = '';
    try {
      const e = await upstream.json();
      const err = e.error || e;
      code = String(err.errorCode || e.errorCode || '');
      message = String(err.message || err.errorMessage || e.errorMessage || '').slice(0, 120);
    } catch (_) {}
    attempts.push({ source: c.source, status: upstream.status, code, message });
  }
  return { data: null, attempts };
}

app.get('/api/naver/places', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const query = String(req.query.q || '').trim();
  if (query.length < 2 || query.length > 80) return res.status(400).json({ error: '검색어는 2~80자로 입력해 주세요.' });
  const candidates = await naverSearchCandidates();
  if (!candidates.length) {
    return res.status(503).json({ error: '네이버 장소 검색이 설정되지 않았어요.', code: 'NAVER_SEARCH_NOT_CONFIGURED' });
  }
  let data = null;
  let attempts = [];
  try {
    ({ data, attempts } = await searchNaverLocal(query, candidates));
    if (!data) {
      naverCandidatesCache = { at: 0, list: [] }; // 키가 바뀌었을 수 있으니 다음 검색에서 다시 읽는다
      const last = attempts[attempts.length - 1] || {};
      console.error('[Naver Places] upstream failed', JSON.stringify(attempts));
      return res.status(502).json({
        error: '네이버 장소 검색에 실패했어요.',
        code: 'NAVER_SEARCH_UPSTREAM',
        upstreamStatus: last.status,
        upstreamCode: last.code,
        upstreamMessage: last.message,
        attempts,
      });
    }
    const places = (Array.isArray(data.items) ? data.items : []).map((item) => ({
      id: `naver_${crypto.createHash('sha256').update(`${item.title}|${item.address}`).digest('hex').slice(0, 16)}`,
      name: String(item.title || '').replace(/<[^>]*>/g, '').replace(/&amp;/g, '&'),
      address: String(item.address || ''),
      roadAddress: String(item.roadAddress || ''),
      category: String(item.category || ''),
      lat: coordinate(item.mapy, 30, 45),
      lng: coordinate(item.mapx, 120, 135),
      placeUrl: String(item.link || ''),
    })).filter((item) => item.lat !== null && item.lng !== null);
    return res.json({ source: 'NAVER API HUB Local Search', places });
  } catch (error) {
    console.error('[Naver Places]', error);
    return res.status(502).json({ error: '네이버 장소 검색에 실패했어요.' });
  }
});

app.get('/api/naver/geocode', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const address = String(req.query.address || '').trim();
  if (address.length < 2 || address.length > 100) return res.status(400).json({ error: '주소를 확인해 주세요.' });
  const { id, secret } = await naverCredentials();
  if (!id || !secret) return res.status(503).json({ error: '네이버 주소 검색이 설정되지 않았어요.' });
  try {
    const upstream = await fetch(`https://maps.apigw.ntruss.com/map-geocode/v2/geocode?query=${encodeURIComponent(address)}`, {
      headers: { 'X-NCP-APIGW-API-KEY-ID': id, 'X-NCP-APIGW-API-KEY': secret },
    });
    if (!upstream.ok) return res.status(502).json({ error: '네이버 주소 검색에 실패했어요.' });
    const data = await upstream.json();
    const first = Array.isArray(data.addresses) ? data.addresses[0] : null;
    const lat = coordinate(first?.y, 30, 45);
    const lng = coordinate(first?.x, 120, 135);
    return res.json(lat === null || lng === null ? { location: null } : {
      location: { lat, lng, address: first.roadAddress || first.jibunAddress || address },
    });
  } catch (error) {
    console.error('[Naver Geocode]', error);
    return res.status(502).json({ error: '네이버 주소 검색에 실패했어요.' });
  }
});

// Only an explicitly entered number is resolved. No address book is uploaded.
// The response reveals no profile details and is rate limited per signed-in UID.
app.post('/api/contacts/resolve-for-block', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const raw = String(req.body?.phone || '').replace(/[^0-9]/g, '');
  const phone = raw.startsWith('82') ? '0' + raw.slice(2) : raw;
  if (!/^010\d{8}$/.test(phone)) return res.status(400).json({ error: '휴대전화번호를 확인해 주세요.' });
  try {
    const db = getDb();
    const today = new Date().toISOString().slice(0, 10);
    const counter = db.collection('contact_lookup_limits').doc(req.authUid);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(counter);
      const count = snap.data()?.date === today ? (snap.data().count || 0) : 0;
      if (count >= 20) throw Object.assign(new Error('daily limit'), { code: 'limit' });
      tx.set(counter, { date: today, count: count + 1 }, { merge: true });
    });
    const result = await db.collectionGroup('private').where('phone', '==', phone).limit(3).get();
    const matched = result.docs.find((doc) => doc.id === 'contact' &&
      doc.ref.parent.parent?.id !== req.authUid);
    return res.json({ matched: !!matched, uid: matched?.ref.parent.parent?.id || null });
  } catch (error) {
    if (error.code === 'limit') return res.status(429).json({ error: '오늘 조회 한도를 초과했어요.' });
    console.error('[Contact Block Lookup]', error);
    return res.status(503).json({ error: '지인 계정을 확인하지 못했어요. 잠시 후 다시 시도해 주세요.' });
  }
});

// Helper: Get Firestore instance safely
function getDb() {
  return admin.firestore();
}

// 가입 화면에서 번호 인증번호를 보내기 전에, 이미 그 번호로 가입한 계정이 있는지 서버가 확인한다(#56).
// 번호는 users/{uid}/private/contact 에만 있고 클라이언트는 남의 문서를 읽을 수 없으므로 서버(Admin)만 조회할 수 있다.
// 돌려주는 것은 true/false 뿐이다(이메일·uid·닉네임 등 계정 정보는 절대 응답에 담지 않는다).
async function isPhoneRegistered(db, phone) {
  const result = await db.collectionGroup('private').where('phone', '==', phone).limit(5).get();
  return result.docs.some((doc) => doc.id === 'contact');
}

// #123: 번호 하나는 살아 있는 계정 하나에만 묶인다. 서버가 phone_claims(번호 해시 -> uid)에 기억한다.
// 번호 자체는 이 문서에 적지 않는다(문서 id 가 해시). 클라이언트는 이 컬렉션을 읽지도 쓰지도 못한다(규칙에 허용 없음).
const PHONE_VERIFIED_WINDOW_MS = 10 * 60 * 1000;

function phoneClaimId(phone) {
  return crypto.createHash('sha256').update('oomu-phone-claim:' + phone).digest('hex');
}

async function findAccount(auth, uid) {
  try {
    return await auth.getUser(uid);
  } catch (e) {
    if (e && e.code === 'auth/user-not-found') return null;
    throw e;
  }
}

async function accountExists(auth, uid) {
  return (await findAccount(auth, uid)) !== null;
}

// #203 AC-03: 연락처 문서의 번호는 회원이 직접 적을 수 있어, 그 값만으로 번호 주인이라고 보지 않는다.
// 서버가 번호를 묶기 시작한 때(#123 라이브 반영) 이전에 마지막으로 바뀐 문서만 옛 회원의 번호로 믿는다.
// updateTime 은 Firestore 가 적는 값이라 회원이 바꿀 수 없다.
const PHONE_CLAIM_STARTED_MS = Date.parse('2026-12-28T09:06:00Z');
const PHONE_CONTACT_SCAN = 50; // 가짜 연락처 몇 개로 옛 회원의 번호가 가려지지 않게

// 내 계정 말고 '살아 있는' 계정이 이 번호를 쓰고 있는지. 세 가지 중 하나면 쓰고 있는 것이다.
//  - 서버가 묶어 준 번호(phone_claims) / - Firebase 가 문자로 인증한 그 계정의 번호 / - 옛 회원의 연락처
// 탈퇴해서 계정이 없어졌으면 그 번호는 쓸 수 있다. 돌려주는 것은 true/false 뿐이다.
async function isPhoneTakenByOther(db, auth, phone, myUid) {
  const claim = await db.collection('phone_claims').doc(phoneClaimId(phone)).get();
  const claimedBy = claim.exists ? claim.data().uid : null;
  if (claimedBy && claimedBy !== myUid && await accountExists(auth, claimedBy)) return true;

  const result = await db.collectionGroup('private').where('phone', '==', phone).limit(PHONE_CONTACT_SCAN).get();
  for (const doc of result.docs) {
    const uid = doc.id === 'contact' ? doc.ref?.parent?.parent?.id : null;
    if (!uid || uid === myUid) continue;
    const account = await findAccount(auth, uid);
    if (!account) continue;
    const isOldMember = doc.updateTime.toMillis() < PHONE_CLAIM_STARTED_MS;
    if (isOldMember || account.phoneNumber === `+82${phone.slice(1)}`) return true;
  }
  return false;
}

// 문자 인증을 끝낸 번호를 내 계정에 묶는다. 이미 다른 살아 있는 계정이 쓰면 막는다.
async function claimPhone(db, auth, phone, uid, now = Date.now()) {
  const claimRef = db.collection('phone_claims').doc(phoneClaimId(phone));
  const current = await claimRef.get();
  if (current.exists && current.data().uid === uid) return { ok: true }; // 같은 계정이 다시 해도 성공

  const verificationRef = db.collection('phone_verifications').doc(phone);
  const snap = await verificationRef.get();
  const v = snap.exists ? snap.data() : null;
  if (!v || v.verified !== true || now - (v.verifiedAt || 0) > PHONE_VERIFIED_WINDOW_MS) {
    return { ok: false, code: 'PHONE_NOT_VERIFIED' };
  }
  if (await isPhoneTakenByOther(db, auth, phone, uid)) {
    return { ok: false, code: 'PHONE_ALREADY_REGISTERED' };
  }
  // 등록부 기록은 트랜잭션으로. 그 사이 다른 계정이 먼저 묶었으면 여기서 막힌다.
  const taken = await db.runTransaction(async (tx) => {
    const latest = await tx.get(claimRef);
    const owner = latest.exists ? latest.data().uid : null;
    if (owner && owner !== uid && await accountExists(auth, owner)) return true;
    tx.set(claimRef, { uid, claimedAt: now });
    return false;
  });
  if (taken) return { ok: false, code: 'PHONE_ALREADY_REGISTERED' };
  // 한 번의 문자 인증은 한 번만 쓴다(다른 계정이 이어서 쓰지 못하게).
  await verificationRef.set({ verified: false }, { merge: true });
  return { ok: true };
}

// 로그인했으면 그 uid, 아니면 null. 토큰이 틀려도 오류로 막지 않는다(가입 전 화면도 이 길을 쓴다).
async function optionalAuthUid(req) {
  const match = /^Bearer (.+)$/.exec(req.get('authorization') || '');
  if (!match) return null;
  try {
    return (await admin.auth().verifyIdToken(match[1])).uid;
  } catch (_) {
    return null;
  }
}

// #28: 연락처 일괄 차단. 앱이 보낸 번호들로 가입자를 찾아 '내' 차단 목록(user_states.blockedUids)에 넣는다.
// 번호는 이 요청 안에서만 쓰고 저장·로그하지 않는다. 응답에는 명수만 담는다(누가 가입자인지 알려 주지 않는다).
const CONTACT_SYNC_MAX = 500;
const CONTACT_SYNC_DAILY = 3;

function normalizeContactPhones(list) {
  const out = new Set();
  for (const item of Array.isArray(list) ? list : []) {
    const raw = String(item ?? '').replace(/[^0-9]/g, '');
    const phone = raw.startsWith('82') ? '0' + raw.slice(2) : raw;
    if (/^010\d{8}$/.test(phone)) out.add(phone);
  }
  return out;
}

async function syncContactBlocks(db, auth, myUid, rawPhones, now = Date.now(), fieldValue = admin.firestore.FieldValue) {
  if (!Array.isArray(rawPhones) || rawPhones.length > CONTACT_SYNC_MAX) return { ok: false, code: 'TOO_MANY' };
  const phones = [...normalizeContactPhones(rawPhones)];
  if (!phones.length) return { ok: true, matched: 0, added: 0 }; // 쓸 번호가 없으면 하루 횟수도 쓰지 않는다

  const today = kstDay(now); // 하루는 한국 시간 자정에 바뀐다(#217). UTC 날짜로 세면 오전 9시에 바뀐다
  const counter = db.collection('contact_sync_limits').doc(myUid);
  const allowed = await db.runTransaction(async (tx) => {
    const snap = await tx.get(counter);
    const count = snap.exists && snap.data().date === today ? (snap.data().count || 0) : 0;
    if (count >= CONTACT_SYNC_DAILY) return false;
    tx.set(counter, { date: today, count: count + 1 }, { merge: true });
    return true;
  });
  if (!allowed) return { ok: false, code: 'LIMIT' };

  const owners = new Set();
  for (let i = 0; i < phones.length; i += 100) { // 새로 인증한 번호: 해시 등록부
    const refs = phones.slice(i, i + 100).map((ph) => db.collection('phone_claims').doc(phoneClaimId(ph)));
    for (const snap of await db.getAll(...refs)) {
      if (snap.exists && snap.data().uid) owners.add(snap.data().uid);
    }
  }
  for (let i = 0; i < phones.length; i += 30) { // 옛 가입자: 연락처 문서
    const result = await db.collectionGroup('private').where('phone', 'in', phones.slice(i, i + 30)).get();
    for (const doc of result.docs) {
      const uid = doc.id === 'contact' ? doc.ref?.parent?.parent?.id : null;
      if (uid) owners.add(uid);
    }
  }
  owners.delete(myUid);

  const alive = [];
  for (const uid of owners) {
    if (await accountExists(auth, uid)) alive.push(uid); // 탈퇴한 계정은 세지 않는다
  }
  const stateRef = db.collection('user_states').doc(myUid);
  const state = await stateRef.get();
  const already = new Set(state.exists && Array.isArray(state.data().blockedUids) ? state.data().blockedUids : []);
  const added = alive.filter((uid) => !already.has(uid));
  if (added.length) await stateRef.set({ blockedUids: fieldValue.arrayUnion(...added) }, { merge: true });
  return { ok: true, matched: alive.length, added: added.length };
}

app.post('/api/contacts/block-sync', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  try {
    const r = await syncContactBlocks(getDb(), admin.auth(), req.authUid, req.body?.phones);
    if (r.code === 'TOO_MANY') return res.status(400).json({ error: '연락처는 한 번에 500개까지 보낼 수 있어요.', code: r.code });
    if (r.code === 'LIMIT') return res.status(429).json({ error: '오늘은 더 불러올 수 없어요. 내일 다시 해 주세요.', code: r.code });
    return res.json({ matched: r.matched, added: r.added });
  } catch (error) {
    console.error('[Contact Block Sync]', error?.code || 'failed'); // 번호·메시지는 남기지 않는다
    return res.status(503).json({ error: '지인 계정을 확인하지 못했어요. 잠시 후 다시 시도해 주세요.' });
  }
});

// -------------------------------------------------------------
// 0. Health Check
// -------------------------------------------------------------
app.get('/health', (req, res) => {
  res.json({ status: 'ok', service: 'oomu-server-proxy', timestamp: new Date().toISOString() });
});

// -------------------------------------------------------------
// 1. Solapi SMS Proxy: /api/sms/send
// -------------------------------------------------------------
app.post('/api/sms/send', async (req, res) => {
  try {
    const rawPhone = (req.body.phone || '').toString().trim();
    const cleanPhone = rawPhone.replace(/[^0-9]/g, '');

    // Phone format validation (010xxxxxxxx)
    if (!cleanPhone.startsWith('010') || cleanPhone.length < 10 || cleanPhone.length > 11) {
      return res.status(400).json({ success: false, message: '010으로 시작하는 올바른 휴대폰 번호를 입력해 주세요.' });
    }

    const db = getDb();

    // 가입 화면만 checkDuplicate:true 로 부른다. 이미 가입된 번호면 문자를 보내지 않고(비용·스팸 방지) 알려준다.
    // 조회 자체가 실패하면 가입을 막지 않고 로그만 남긴다(문자 발송은 계속).
    if (req.body.checkDuplicate === true) {
      try {
        // 내 계정이 이미 쓰는 번호(다시 인증)는 막지 않고, 남의 살아 있는 계정이 쓰면 문자를 보내지 않는다(#123).
        if (await isPhoneTakenByOther(db, admin.auth(), cleanPhone, await optionalAuthUid(req))) {
          return res.status(409).json({
            success: false,
            code: 'PHONE_ALREADY_REGISTERED',
            message: '이미 가입된 번호예요. 기존 계정으로 로그인해 주세요.'
          });
        }
      } catch (e) {
        console.warn('[ServerProxy] phone duplicate lookup failed:', e.code || e.message);
      }
    }

    const verificationRef = db.collection('phone_verifications').doc(cleanPhone);
    const existingSnap = await verificationRef.get().catch(() => null);

    const now = Date.now();
    if (existingSnap && existingSnap.exists) {
      const data = existingSnap.data();
      // Rate limiting: At least 30 seconds between sends
      if (data.lastSentAt && now - data.lastSentAt < 30000) {
        const waitSec = Math.ceil((30000 - (now - data.lastSentAt)) / 1000);
        return res.status(429).json({ success: false, message: `${waitSec}초 후 다시 요청할 수 있습니다.` });
      }

      // Daily attempt limit: max 10 sends per 24 hours
      if (data.dayStart && now - data.dayStart < 86400000 && (data.sendsToday || 0) >= 10) {
        return res.status(429).json({ success: false, message: '일일 인증번호 요청 한도(10회)를 초과했습니다. 내일 다시 시도해 주세요.' });
      }
    }

    // Generate secure 6-digit OTP
    const otp = crypto.randomInt(100000, 999999).toString();
    const salt = crypto.randomBytes(16).toString('hex');
    const hashedCode = crypto.createHash('sha256').update(otp + salt).digest('hex');

    const dayStart = existingSnap && existingSnap.exists && (now - (existingSnap.data().dayStart || 0) < 86400000)
      ? existingSnap.data().dayStart
      : now;
    const sendsToday = existingSnap && existingSnap.exists && (now - (existingSnap.data().dayStart || 0) < 86400000)
      ? (existingSnap.data().sendsToday || 0) + 1
      : 1;

    // Save hashed OTP with 3-minute expiry to Firestore
    await verificationRef.set({
      phone: cleanPhone,
      hashedCode,
      salt,
      expiresAt: now + 180000, // 3 minutes
      attempts: 0,
      lastSentAt: now,
      dayStart,
      sendsToday,
      verified: false,
      updatedAt: admin.firestore.FieldValue.serverTimestamp()
    }, { merge: true }).catch(e => console.warn('[ServerProxy] OTP persist failed:', e.message));

    // Retrieve server-side credentials
    let apiKey = process.env.SOLAPI_API_KEY || '';
    let apiSecret = process.env.SOLAPI_API_SECRET || '';
    let senderNumber = process.env.SOLAPI_SENDER_NUMBER || '';
    let kakaoPfId = process.env.SOLAPI_KAKAO_PFID || '';
    let kakaoTemplateId = process.env.SOLAPI_KAKAO_TEMPLATE_ID || '';

    // Load from Firestore app_config/solapi if not set in env
    if (!apiKey || !apiSecret || !senderNumber || !kakaoPfId) {
      try {
        const solapiDoc = await db.collection('app_config').doc('solapi').get();
        if (solapiDoc.exists) {
          const cfg = solapiDoc.data();
          apiKey = apiKey || cfg.solapiApiKey || '';
          apiSecret = apiSecret || cfg.solapiApiSecret || '';
          senderNumber = senderNumber || cfg.solapiSenderNumber || '';
          kakaoPfId = kakaoPfId || cfg.solapiKakaoPfId || '';
          kakaoTemplateId = kakaoTemplateId || cfg.solapiKakaoTemplateId || '';
        }
      } catch (e) {
        console.warn('[ServerProxy] Firestore solapi config read notice:', e.message);
      }
    }

    if (!apiKey || !apiSecret || !senderNumber) {
      // In testing/dev environments without server keys configured:
      return res.status(503).json({
        success: false,
        message: '서버에 SMS 발송 키가 설정되지 않았습니다. 관리자에게 문의하세요.',
        code: 'SMS_CREDENTIALS_MISSING'
      });
    }

    // Build Solapi Messages v4 HMAC-SHA256 signature
    const dateStr = new Date().toISOString();
    const solapiSalt = Date.now().toString() + crypto.randomInt(1000, 9999).toString();
    const hmac = crypto.createHmac('sha256', apiSecret);
    hmac.update(dateStr + solapiSalt);
    const signature = hmac.digest('hex');
    const authHeader = `HMAC-SHA256 apiKey=${apiKey}, date=${dateStr}, salt=${solapiSalt}, signature=${signature}`;

    const messageText = `[OOMU] 💞동네 취향 모임 💞\n\n안녕하세요! 우무(OOMU)입니다.\n요청하신 인증번호를 확인해 주세요.\n\n     인증번호 : [${otp}]\n     유효시간 : 3분 이내\n\n안전을 위해 타인과 공유하지 마세요!`;

    const messagePayload = {
      to: cleanPhone,
      from: senderNumber,
      text: messageText
    };

    if (kakaoPfId && kakaoTemplateId) {
      messagePayload.kakaoOptions = {
        pfId: kakaoPfId,
        templateId: kakaoTemplateId,
        variables: {
          '#{인증번호}': otp
        },
        disableSms: false
      };
    }

    let solapiRes = await fetch('https://api.solapi.com/messages/v4/send', {
      method: 'POST',
      headers: {
        'Authorization': authHeader,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        message: messagePayload
      })
    });

    // 알림톡 템플릿 검수 중이거나 알림톡 발송 실패 시 순수 SMS로 즉시 폴백 재시도
    if (!solapiRes.ok && messagePayload.kakaoOptions) {
      delete messagePayload.kakaoOptions;
      const retryDate = new Date().toISOString();
      const retrySalt = Date.now().toString() + crypto.randomInt(1000, 9999).toString();
      const retryHmac = crypto.createHmac('sha256', apiSecret);
      retryHmac.update(retryDate + retrySalt);
      const retrySig = retryHmac.digest('hex');
      const retryAuth = `HMAC-SHA256 apiKey=${apiKey}, date=${retryDate}, salt=${retrySalt}, signature=${retrySig}`;
      solapiRes = await fetch('https://api.solapi.com/messages/v4/send', {
        method: 'POST',
        headers: {
          'Authorization': retryAuth,
          'Content-Type': 'application/json'
        },
        body: JSON.stringify({
          message: messagePayload
        })
      });
    }

    if (!solapiRes.ok) {
      const errText = await solapiRes.text();
      console.error('[ServerProxy] Solapi send error:', solapiRes.status, errText);
      return res.status(502).json({ success: false, message: 'SMS 발송사 응답 오류가 발생했습니다.' });
    }

    return res.json({ success: true, message: '인증번호가 발송되었습니다.', expiresIn: 180 });
  } catch (err) {
    console.error('[ServerProxy] /api/sms/send error:', err);
    return res.status(500).json({ success: false, message: '서버 내부 오류가 발생했습니다.' });
  }
});

// -------------------------------------------------------------
// 2. Solapi SMS Proxy: /api/sms/verify
// -------------------------------------------------------------
// 인증번호 확인 공용 로직(/api/sms/verify 와 /api/auth/find-email 이 같이 쓴다).
// 성공하면 인증번호를 소비(삭제)해서 같은 번호로 재사용할 수 없다. 실패 시 { ok:false, message } 를 돌려준다.
async function consumePhoneCode(db, cleanPhone, code) {
  const verificationRef = db.collection('phone_verifications').doc(cleanPhone);
  const snap = await verificationRef.get();

  if (!snap.exists) {
    return { ok: false, message: '인증 요청 내역이 없습니다. 인증번호를 다시 요청해 주세요.' };
  }

  const data = snap.data();
  const now = Date.now();

  // Check expiry
  if (now > (data.expiresAt || 0)) {
    return { ok: false, message: '인증번호 유효시간(3분)이 만료되었습니다. 다시 요청해 주세요.' };
  }

  // Check attempt limit
  if ((data.attempts || 0) >= 5) {
    return { ok: false, message: '인증 실패 횟수(5회)를 초과했습니다. 다시 요청해 주세요.' };
  }

  // Validate hash
  const inputHash = crypto.createHash('sha256').update(code + (data.salt || '')).digest('hex');
  if (inputHash !== data.hashedCode) {
    await verificationRef.update({
      attempts: admin.firestore.FieldValue.increment(1)
    });
    return { ok: false, message: '인증번호가 일치하지 않습니다.' };
  }

  // Mark as verified
  await verificationRef.update({
    verified: true,
    verifiedAt: now,
    hashedCode: admin.firestore.FieldValue.delete(), // Consume OTP
    salt: admin.firestore.FieldValue.delete()
  });
  return { ok: true };
}

// #123: 문자 인증을 끝낸 번호를 내 계정에 묶는다. 이미 다른 계정이 쓰는 번호면 409.
app.post('/api/phone/claim', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const phone = String(req.body?.phone || '').replace(/[^0-9]/g, '');
  if (!/^010\d{8}$/.test(phone)) {
    return res.status(400).json({ success: false, message: '010으로 시작하는 휴대폰 번호를 확인해 주세요.' });
  }
  try {
    const result = await claimPhone(getDb(), admin.auth(), phone, req.authUid);
    if (result.ok) return res.json({ success: true });
    if (result.code === 'PHONE_ALREADY_REGISTERED') {
      return res.status(409).json({
        success: false,
        code: result.code,
        message: '이미 다른 계정에 연결된 번호예요. 기존 계정으로 로그인해 주세요.'
      });
    }
    return res.status(400).json({ success: false, code: result.code, message: '문자 인증을 먼저 끝내 주세요.' });
  } catch (err) {
    console.error('[Phone Claim]', err.code || err.message);
    return res.status(503).json({ success: false, message: '번호를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.' });
  }
});

app.post('/api/sms/verify', async (req, res) => {
  try {
    const rawPhone = (req.body.phone || '').toString().trim();
    const cleanPhone = rawPhone.replace(/[^0-9]/g, '');
    const code = (req.body.code || '').toString().trim();

    if (!cleanPhone || !code) {
      return res.status(400).json({ success: false, message: '전화번호와 인증번호를 입력해 주세요.' });
    }

    const result = await consumePhoneCode(getDb(), cleanPhone, code);
    if (!result.ok) {
      return res.status(400).json({ success: false, message: result.message });
    }
    return res.json({ success: true, verified: true, message: '휴대폰 본인인증이 완료되었습니다.' });
  } catch (err) {
    console.error('[ServerProxy] /api/sms/verify error:', err);
    return res.status(500).json({ success: false, message: '서버 내부 오류가 발생했습니다.' });
  }
});

// 이메일 찾기용: 화면에 보여줄 이메일은 앞 3글자만 남기고 가린다(예: abc***@naver.com).
function maskEmail(email) {
  const [local, domain] = String(email || '').split('@');
  if (!local || !domain) return '';
  const shown = local.slice(0, Math.min(3, Math.max(1, local.length - 1)));
  return `${shown}${'*'.repeat(Math.max(3, local.length - shown.length))}@${domain}`;
}

// 소셜 가입 계정은 내부용 가짜 이메일(@oomu.app)을 쓰므로 이메일 대신 가입 방식만 알려준다.
function describeAccount(uid, email) {
  if (!email || email.endsWith('@oomu.app')) {
    if (uid.startsWith('kakao_')) return { provider: 'kakao', email: '' };
    if (uid.startsWith('naver_')) return { provider: 'naver', email: '' };
    return { provider: 'other', email: '' };
  }
  return { provider: 'email', email: maskEmail(email) };
}

// 가입한 번호로 이메일 찾기(#55): 인증번호를 서버가 확인하고, 맞으면 그 번호의 계정 이메일을 가려서 돌려준다.
// uid 등 다른 정보는 담지 않는다. 인증번호 5회 실패 제한은 consumePhoneCode 가 지킨다.
app.post('/api/auth/find-email', async (req, res) => {
  try {
    const cleanPhone = (req.body.phone || '').toString().replace(/[^0-9]/g, '');
    const code = (req.body.code || '').toString().trim();
    if (!/^010\d{8}$/.test(cleanPhone) || !/^\d{6}$/.test(code)) {
      return res.status(400).json({ success: false, message: '전화번호와 인증번호를 확인해 주세요.' });
    }
    const db = getDb();
    const check = await consumePhoneCode(db, cleanPhone, code);
    if (!check.ok) {
      return res.status(400).json({ success: false, message: check.message });
    }
    const found = await db.collectionGroup('private').where('phone', '==', cleanPhone).limit(5).get();
    const accounts = [];
    for (const doc of found.docs) {
      if (doc.id !== 'contact') continue;
      const uid = doc.ref.parent.parent && doc.ref.parent.parent.id;
      if (!uid) continue;
      try {
        const user = await admin.auth().getUser(uid);
        accounts.push(describeAccount(uid, user.email || ''));
      } catch (e) {
        // 문서만 남고 계정이 지워진 경우는 건너뛴다.
        if (!(e && e.code === 'auth/user-not-found')) throw e;
      }
    }
    return res.json({ success: true, accounts });
  } catch (err) {
    console.error('[ServerProxy] /api/auth/find-email error:', err);
    return res.status(500).json({ success: false, message: '이메일을 찾지 못했어요. 잠시 후 다시 시도해 주세요.' });
  }
});

// -------------------------------------------------------------
// 3. Cloudflare R2 Presigned Upload Proxy: /api/r2/sign-upload
// -------------------------------------------------------------
app.post('/api/r2/sign-upload', async (req, res) => {
  try {
    // 1. Verify user authentication (Firebase Auth Bearer token)
    const authHeader = req.headers.authorization || '';
    if (!authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, message: '로그인이 필요합니다.' });
    }
    const idToken = authHeader.substring(7).trim();
    let decodedToken;
    try {
      decodedToken = await admin.auth().verifyIdToken(idToken);
    } catch (e) {
      return res.status(401).json({ success: false, message: '유효하지 않은 인증 토큰입니다.' });
    }

    const { fileName, category, mimeType, contentLength } = req.body;
    if (!fileName || !category) {
      return res.status(400).json({ success: false, message: '파일명과 카테고리는 필수 항목입니다.' });
    }

    // Allowed MIME types and size limit (15MB)
    const allowedMime = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
    const cleanMime = (mimeType || 'image/jpeg').toLowerCase();
    if (!allowedMime.includes(cleanMime)) {
      return res.status(400).json({ success: false, message: '지원하지 않는 이미지 형식입니다. (JPG, PNG, WebP, GIF만 허용)' });
    }
    if (contentLength && Number(contentLength) > 15 * 1024 * 1024) {
      return res.status(400).json({ success: false, message: '파일 크기는 최대 15MB 이하만 가능합니다.' });
    }

    // Resolve storage key path
    const ext = fileName.includes('.') ? fileName.split('.').pop().toLowerCase() : 'jpg';
    const timestamp = Date.now();
    const safeKey = `${category}/${decodedToken.uid}_${timestamp}.${ext}`;

    // R2 S3 Presigned URL generation using AWS SDK
    const { S3Client, PutObjectCommand } = require('@aws-sdk/client-s3');
    const { getSignedUrl } = require('@aws-sdk/s3-request-presigner');

    let accountId = process.env.R2_ACCOUNT_ID || 'd85501dd64bfa1bfa98e3bcfb7d48d4e';
    let accessKeyId = process.env.R2_ACCESS_KEY_ID || '';
    let secretAccessKey = process.env.R2_SECRET_ACCESS_KEY || '';
    let bucketName = process.env.R2_BUCKET_NAME || 'oomu-spot';
    let publicBaseUrl = process.env.R2_PUBLIC_BASE_URL || 'https://pub-8d0ba75990524458bc26ba403bf6aef4.r2.dev';

    if (!accessKeyId || !secretAccessKey) {
      try {
        const db = getDb();
        if (db) {
          const r2Doc = await db.collection('config').doc('r2_storage').get();
          if (r2Doc.exists) {
            const r2Cfg = r2Doc.data();
            accountId = r2Cfg.accountId || accountId;
            accessKeyId = accessKeyId || r2Cfg.accessKeyId || '';
            secretAccessKey = secretAccessKey || r2Cfg.secretAccessKey || '';
            bucketName = r2Cfg.bucketName || bucketName;
            publicBaseUrl = r2Cfg.publicBaseUrl || publicBaseUrl;
          }
        }
      } catch (e) {
        console.warn('[ServerProxy] Firestore r2_storage read notice:', e.message);
      }
    }

    if (!accessKeyId || !secretAccessKey) {
      return res.status(503).json({
        success: false,
        message: '서버에 Cloudflare R2 스토리지 키가 설정되지 않았습니다.',
        code: 'R2_CREDENTIALS_MISSING'
      });
    }

    const s3Client = new S3Client({
      region: 'auto',
      endpoint: `https://${accountId}.r2.cloudflarestorage.com`,
      credentials: { accessKeyId, secretAccessKey }
    });

    const command = new PutObjectCommand({
      Bucket: bucketName,
      Key: safeKey,
      ContentType: cleanMime
    });

    // Generate Presigned PUT URL expiring in 5 minutes (300 seconds)
    const uploadUrl = await getSignedUrl(s3Client, command, { expiresIn: 300 });
    const publicUrl = `${publicBaseUrl}/${safeKey}`;

    return res.json({
      success: true,
      uploadUrl,
      publicUrl,
      key: safeKey,
      expiresIn: 300
    });
  } catch (err) {
    console.error('[ServerProxy] /api/r2/sign-upload error:', err);
    return res.status(500).json({ success: false, message: 'R2 업로드 URL 생성 중 오류가 발생했습니다.' });
  }
});

// 네이버 로그인용 Firebase 계정을 보장한다. 같은 이메일의 다른 방식 계정(구글 등)이 이미 있으면
// createUser 가 email-already-exists 로 실패해 로그인이 500 으로 끝났다(#22).
// 이때는 자동으로 합치지 않고(남의 계정 탈취 위험) 네이버 전용 이메일로 별도 계정을 만든다.
async function ensureNaverUser(authApi, { uid, email, naverId, nickname }) {
  try {
    return await authApi.getUser(uid);
  } catch (_) {
    // 아직 계정이 없으면 새로 만든다.
  }
  const ownEmail = `naver_${naverId}@oomu.app`;
  try {
    return await authApi.createUser({
      uid,
      email: email.includes('@') ? email : ownEmail,
      displayName: nickname
    });
  } catch (e) {
    if (e && e.code === 'auth/email-already-exists') {
      return await authApi.createUser({ uid, email: ownEmail, displayName: nickname });
    }
    throw e;
  }
}

// -------------------------------------------------------------
// 4. Naver OAuth Token Proxy: /api/auth/naver
// -------------------------------------------------------------
// 앱 네이버 로그인(#175)의 기기 묶기.
// 안드로이드 앱은 로그인을 시작할 때 비밀값(verifier)을 만들어 메모리에만 두고, 그 해시(challenge)를 state 에 실어 보낸다:
//   state = naverapp_<난수>.<challenge>   (challenge = base64url(sha256(verifier)), 43자)
// 돌아와 코드를 서버에 보낼 때는 state 자리에 '<state>~<verifier>' 를 넣는다(앱 쪽 서비스 코드를 바꾸지 않으려고 같은 칸을 쓴다).
// 서버는 sha256(verifier) 가 state 안의 challenge 와 같을 때만 코드를 네이버에 교환한다.
// 다른 앱이 oomu:// 링크를 가로채 코드와 state 를 얻어도 verifier 는 로그인을 시작한 앱만 알아서 로그인할 수 없다.
// 전제: 네이버가 토큰 교환 때 state 를 인가 때 값과 대조해 준다(대조하지 않으면 이 묶기는 우회된다 - 실제 로그인으로 확인 전, UNVERIFIED).
// 웹 로그인(state 가 naverapp_ 로 시작하지 않음)은 건드리지 않는다. challenge 가 없는 옛 앱 state 는 그대로 받는다.
const NAVER_APP_STATE_RE = /^naverapp_([A-Za-z0-9]{8,64})(?:\.([A-Za-z0-9_-]{43}))?$/;
const NAVER_VERIFIER_RE = /^[A-Za-z0-9_-]{43,128}$/;

// 앱이 보낸 state 칸을 (네이버에 넘길 state, verifier) 로 나눈다. '~' 는 base64url 에 없는 글자다.
function splitNaverExchangeState(raw) {
  const text = typeof raw === 'string' ? raw : '';
  const i = text.indexOf('~');
  if (i < 0) return { state: text, verifier: '' };
  return { state: text.slice(0, i), verifier: text.slice(i + 1) };
}

// { ok: true, bound } 또는 { ok: false, reason }. bound 는 기기 묶기를 확인했다는 뜻.
// 네이버 토큰 교환 주소(#242). 값에 & 같은 글자가 들어 있어도 다른 값을 덧붙이지 못하게 모두 인코딩한다.
// 앱·웹이 보내는 값(영숫자 . _ - ~)은 인코딩해도 그대로라 같은 주소가 된다.
function buildNaverTokenUrl(clientId, clientSecret, code, state) {
  const q = (v) => encodeURIComponent(String(v == null ? '' : v));
  return `https://nid.naver.com/oauth2.0/token?grant_type=authorization_code&client_id=${q(clientId)}&client_secret=${q(clientSecret)}&code=${q(code)}&state=${q(state)}`;
}

function checkNaverAppBinding(state, verifier) {
  if (typeof state !== 'string' || !state.startsWith('naverapp_')) {
    return { ok: true, bound: false }; // 웹 로그인
  }
  const m = NAVER_APP_STATE_RE.exec(state);
  if (!m) return { ok: false, reason: 'bad_state' };
  const challenge = m[2];
  if (!challenge) return { ok: true, bound: false }; // 기기 묶기 전의 옛 앱
  if (typeof verifier !== 'string' || !NAVER_VERIFIER_RE.test(verifier)) {
    return { ok: false, reason: 'no_verifier' };
  }
  const expected = Buffer.from(
    crypto.createHash('sha256').update(verifier).digest('base64url'));
  const actual = Buffer.from(challenge);
  if (expected.length !== actual.length || !crypto.timingSafeEqual(expected, actual)) {
    return { ok: false, reason: 'mismatch' };
  }
  return { ok: true, bound: true };
}

app.post('/api/auth/naver', async (req, res) => {
  try {
    const { code, state: rawState } = req.body;
    if (!code || !rawState) {
      return res.status(400).json({ success: false, message: '인가 코드(code)와 상태(state)는 필수입니다.' });
    }

    // 앱 로그인이면 이 코드를 받은 앱이 로그인을 시작한 앱인지 먼저 본다(#175). 틀리면 네이버에 코드를 쓰지 않는다.
    const { state, verifier } = splitNaverExchangeState(rawState);
    const binding = checkNaverAppBinding(state, verifier);
    if (!binding.ok) {
      console.warn('[ServerProxy] /api/auth/naver 앱 로그인 확인 실패:', binding.reason);
      return res.status(400).json({
        success: false,
        message: '네이버 로그인을 시작한 앱에서 다시 시도해 주세요.',
        code: 'NAVER_BINDING_FAILED'
      });
    }

    let clientId = process.env.NAVER_CLIENT_ID || '';
    let clientSecret = process.env.NAVER_CLIENT_SECRET || '';

    if (!clientId || !clientSecret) {
      try {
        const db = getDb();
        if (db) {
          const apiDoc = await db.collection('config').doc('api_keys').get();
          if (apiDoc.exists) {
            const apiCfg = apiDoc.data();
            clientId = clientId || apiCfg.naverClientId || '';
            clientSecret = clientSecret || apiCfg.naverClientSecret || '';
          }
        }
      } catch (e) {
        console.warn('[ServerProxy] Firestore api_keys read notice:', e.message);
      }
    }
    clientId = clientId || '8GUg95zrKv0Cw6g4aTmi';

    if (!clientSecret) {
      return res.status(503).json({
        success: false,
        message: '서버에 네이버 클라이언트 시크릿이 설정되지 않았습니다.',
        code: 'NAVER_SECRET_MISSING'
      });
    }

    // 1. Exchange code for access token with Naver OAuth server
    const tokenUrl = buildNaverTokenUrl(clientId, clientSecret, code, state);
    const tokenResp = await fetch(tokenUrl);
    const tokenData = await tokenResp.json();

    if (!tokenResp.ok || !tokenData.access_token) {
      return res.status(400).json({ success: false, message: '네이버 토큰 교환에 실패했습니다.', error: tokenData });
    }

    // 2. Fetch user profile from Naver API
    const userResp = await fetch('https://openapi.naver.com/v1/nid/me', {
      headers: { 'Authorization': `Bearer ${tokenData.access_token}` }
    });
    const userData = await userResp.json();

    if (!userResp.ok || userData.resultcode !== '00') {
      return res.status(400).json({ success: false, message: '네이버 사용자 정보 조회 실패' });
    }

    const naverProfile = userData.response;
    const naverId = naverProfile.id;
    const naverEmail = (naverProfile.email || '').trim().toLowerCase();
    const naverNick = naverProfile.nickname || naverProfile.name || '네이버회원';

    // 3. Map to deterministic Firebase Auth UID: naver_<naverId>
    const uid = `naver_${naverId}`;
    const isAdmin = ADMIN_EMAILS.includes(naverEmail);

    // 4. Ensure Firebase user exists & set Custom Claims
    const userRecord = await ensureNaverUser(admin.auth(), {
      uid, email: naverEmail, naverId, nickname: naverNick
    });

    // Assign admin: true custom claim if included in ADMIN_EMAILS
    await admin.auth().setCustomUserClaims(uid, {
      admin: isAdmin,
      provider: 'naver'
    });

    // 5. Generate Firebase Custom Token
    const customToken = await admin.auth().createCustomToken(uid, {
      admin: isAdmin,
      provider: 'naver'
    });

    // Sync user role to Firestore
    const db = getDb();
    await db.collection('users').doc(uid).set({
      userId: uid,
      nickname: naverNick,
      role: isAdmin ? 'admin' : 'user',
      provider: 'naver',
      updatedAt: admin.firestore.FieldValue.serverTimestamp()
    }, { merge: true });

    return res.json({
      success: true,
      customToken,
      isAdmin,
      user: {
        uid,
        email: naverEmail,
        nickname: naverNick,
        role: isAdmin ? 'admin' : 'user'
      }
    });
  } catch (err) {
    console.error('[ServerProxy] /api/auth/naver error:', err);
    return res.status(500).json({ success: false, message: '네이버 로그인 처리 중 서버 오류가 발생했습니다.' });
  }
});

// 5. Kakao OAuth -> Firebase Custom Token
app.post('/api/auth/kakao', async (req, res) => {
  try {
    const { code, redirectUri } = req.body || {};
    const db = getDb();

    // 앱이 보낸 kakaoId 만으로는 로그인시키지 않는다. 남의 ID 를 적으면 그 계정이 되기 때문이다(#23).
    if (!code) {
      return res.status(400).json({ success: false, message: '인가 코드(code)는 필수입니다.' });
    }
    let restKey = process.env.KAKAO_REST_API_KEY || '';
    if (!restKey && db) {
      try {
        const kDoc = await db.collection('config').doc('kakao_auth').get();
        if (kDoc.exists) {
          restKey = kDoc.data().kakaoRestApiKey || '';
        }
        if (!restKey) {
          const pubKDoc = await db.collection('app_config').doc('kakao').get();
          if (pubKDoc.exists) {
            restKey = pubKDoc.data().kakaoRestApiKey || '';
          }
        }
      } catch (e) {
        console.warn('[ServerProxy] Firestore kakao_auth read notice:', e.message);
      }
    }
    if (!restKey) {
      return res.status(503).json({ success: false, message: '서버에 카카오 키가 설정되지 않았습니다.', code: 'KAKAO_KEY_MISSING' });
    }
    const params = new URLSearchParams({ grant_type: 'authorization_code', client_id: restKey, code });
    if (redirectUri) params.append('redirect_uri', redirectUri);
    if (process.env.KAKAO_CLIENT_SECRET) params.append('client_secret', process.env.KAKAO_CLIENT_SECRET);
    const tokenResp = await fetch('https://kauth.kakao.com/oauth/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8' },
      body: params.toString()
    });
    const tokenData = await tokenResp.json();
    if (!tokenResp.ok || !tokenData.access_token) {
      return res.status(400).json({ success: false, message: '카카오 토큰 발급에 실패했습니다.' });
    }
    const userResp = await fetch('https://kapi.kakao.com/v2/user/me', {
      headers: { Authorization: 'Bearer ' + tokenData.access_token }
    });
    const u = await userResp.json();
    if (!userResp.ok || !u.id) {
      return res.status(400).json({ success: false, message: '카카오 사용자 정보 조회 실패' });
    }
    const uid = 'kakao_' + u.id;
    const nick = ((u.properties && u.properties.nickname) || '카카오회원').toString();
    try {
      await admin.auth().getUser(uid);
    } catch (e) {
      await admin.auth().createUser({ uid, displayName: nick });
    }
    const customToken = await admin.auth().createCustomToken(uid, { provider: 'kakao' });
    if (db) {
      await db.collection('users').doc(uid).set({
        userId: uid, nickname: nick, provider: 'kakao',
        updatedAt: admin.firestore.FieldValue.serverTimestamp()
      }, { merge: true }).catch(() => {});
    }
    return res.json({ success: true, customToken, user: { uid, nickname: nick } });
  } catch (err) {
    console.error('[ServerProxy] /api/auth/kakao error:', err);
    return res.status(500).json({ success: false, message: '카카오 로그인 처리 중 서버 오류가 발생했습니다.' });
  }
});

// -------------------------------------------------------------
// 직접 추가한 놀거리 태그 모으기 (#81)
// 5단계 설정에서 사람들이 직접 쓴 태그를 서버(Admin)만 crowd_tags 에 센다. 클라이언트 접근은 규칙상 기본 거부.
// - 한 사람이 같은 태그는 한 번만 센다(crowd_tags/{id}/votes/{uid}). 하루 20개까지.
// - 기준(기본 3명) 이상 모인 태그만 추천 목록에 나간다. 응답에는 누가 썼는지 담지 않는다.
// -------------------------------------------------------------
const CROWD_TAG_MIN_LEN = 2;
const CROWD_TAG_MAX_LEN = 20; // 앱의 ProfileTasteOptions.maxCustomTagLength 와 같다
const CROWD_TAG_DAILY_LIMIT = 20;
const CROWD_TAG_MIN_COUNT = 3;
const CROWD_PILLAR = /^[a-z]{2,20}$/;
// 최소한만 거른다(심한 욕설). 신고·검수는 별도 운영 과제.
const CROWD_TAG_BLOCKED = ['시발', '씨발', '병신', '개새끼', '좆', '지랄'];

function normalizeCrowdTag(raw) {
  if (typeof raw !== 'string') return { ok: false, message: '태그를 입력해 주세요.' };
  const tag = raw.replace(/^[#\s]+/, '').replace(/\s+/g, ' ').trim();
  if (tag.length < CROWD_TAG_MIN_LEN) return { ok: false, message: '태그는 2자 이상이에요.' };
  if (tag.length > CROWD_TAG_MAX_LEN) return { ok: false, message: `태그는 ${CROWD_TAG_MAX_LEN}자까지 쓸 수 있어요.` };
  if (!/^[가-힣ㄱ-ㅎㅏ-ㅣa-zA-Z0-9 ·&+\-!?~.,'()]+$/.test(tag)) return { ok: false, message: '쓸 수 없는 글자가 있어요.' };
  if (/https?:|www\.|\.(com|kr|net|org|io)\b|@/i.test(tag)) return { ok: false, message: '주소나 계정은 태그로 쓸 수 없어요.' };
  if (/\d[\d\s.\-]{4,}\d/.test(tag)) return { ok: false, message: '전화번호 같은 숫자는 태그로 쓸 수 없어요.' };
  const flat = tag.replace(/[\s·.\-]/g, '');
  if (CROWD_TAG_BLOCKED.some((w) => flat.includes(w))) return { ok: false, message: '쓸 수 없는 표현이 들어 있어요.' };
  return { ok: true, tag };
}

function crowdTagDocId(pillar, tag) {
  const h = crypto.createHash('sha256').update(tag.toLowerCase()).digest('hex').slice(0, 32);
  return `${pillar}_${h}`;
}

function kstDay(now = Date.now()) {
  return new Date(now + 9 * 3600 * 1000).toISOString().slice(0, 10);
}

// 이미 센 태그면 아무것도 바꾸지 않고(한도도 쓰지 않음), 새로 세면 횟수+1. 한도를 넘으면 code 'limit' 예외.
async function recordCrowdTag(db, uid, tag, pillar, today = kstDay()) {
  const tagRef = db.collection('crowd_tags').doc(crowdTagDocId(pillar, tag));
  const voteRef = tagRef.collection('votes').doc(uid);
  const limitRef = db.collection('crowd_tag_limits').doc(uid);
  return db.runTransaction(async (tx) => {
    const tagSnap = await tx.get(tagRef);
    const voteSnap = await tx.get(voteRef);
    const limitSnap = await tx.get(limitRef);
    const before = tagSnap.exists ? (tagSnap.data().count || 0) : 0;
    if (voteSnap.exists) return { counted: false, count: before };
    const ld = limitSnap.exists ? limitSnap.data() : {};
    const used = ld.date === today ? (ld.count || 0) : 0;
    if (used >= CROWD_TAG_DAILY_LIMIT) throw Object.assign(new Error('daily limit'), { code: 'limit' });
    const now = Date.now();
    tx.set(voteRef, { at: now, uid }); // uid: 탈퇴할 때 내 기록을 찾아 지우기 위해(#174)
    tx.set(tagRef, { tag, pillar, count: before + 1, updatedAt: now }, { merge: true });
    tx.set(limitRef, { date: today, count: used + 1 }, { merge: true });
    return { counted: true, count: before + 1 };
  });
}

async function listCrowdTags(db, pillar, { min = CROWD_TAG_MIN_COUNT, limit = 20 } = {}) {
  const snap = await db.collection('crowd_tags').where('pillar', '==', pillar).limit(300).get();
  return snap.docs
    .map((d) => d.data())
    .filter((d) => typeof d.tag === 'string' && (d.count || 0) >= min)
    .sort((a, b) => (b.count || 0) - (a.count || 0) || a.tag.localeCompare(b.tag))
    .slice(0, Math.max(1, Math.min(50, limit)))
    .map((d) => ({ tag: d.tag, count: d.count }));
}

app.post('/api/v1/tags/crowdsourced', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const pillar = String(req.body?.pillar || '');
  if (!CROWD_PILLAR.test(pillar)) return res.status(400).json({ error: '놀거리 구역을 확인해 주세요.' });
  const norm = normalizeCrowdTag(req.body?.tag);
  if (!norm.ok) return res.status(400).json({ error: norm.message });
  try {
    const result = await recordCrowdTag(getDb(), req.authUid, norm.tag, pillar);
    return res.json({ ok: true, counted: result.counted, count: result.count });
  } catch (error) {
    if (error.code === 'limit') return res.status(429).json({ error: '오늘 추가할 수 있는 태그를 다 썼어요.' });
    console.error('[Crowd Tags POST]', error);
    return res.status(503).json({ error: '태그를 보내지 못했어요. 잠시 후 다시 해주세요.' });
  }
});

app.get('/api/v1/tags/crowdsourced', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const pillar = String(req.query?.pillar || '');
  if (!CROWD_PILLAR.test(pillar)) return res.status(400).json({ error: '놀거리 구역을 확인해 주세요.' });
  const limit = parseInt(String(req.query?.limit || '20'), 10);
  try {
    const tags = await listCrowdTags(getDb(), pillar, { limit: Number.isFinite(limit) ? limit : 20 });
    return res.json({ tags });
  } catch (error) {
    console.error('[Crowd Tags GET]', error);
    return res.status(503).json({ error: '추천 태그를 불러오지 못했어요.' });
  }
});

// -------------------------------------------------------------
// 동네 GPS 인증을 서버가 확인 (#82)
// 앱이 보낸 현재 좌표가 프로필에 저장된 동네(서버가 직접 읽음) 중심에서 3km 안일 때만,
// 서버(Admin SDK)가 users/{uid} 에 gpsVerifiedAt·geoCell 을 기록한다. 클라이언트는 이 두 필드를 못 바꾼다(보안 규칙).
// 한계: 좌표 자체는 앱이 보내는 값이라, 일부러 조작한 요청까지 가려내지는 못한다. '인증 표시를 앱이 마음대로 켜는' 길을 막는 것이다.
// -------------------------------------------------------------
const GPS_VERIFY_MAX_METERS = 3000;
const GPS_VERIFY_DAILY_LIMIT = 10;

function haversineMeters(lat1, lng1, lat2, lng2) {
  const R = 6371000;
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const a = Math.sin(dLat / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(a)));
}

// 주소 하나를 좌표로. 못 찾으면 null, 네이버 호출이 실패하면 예외.
async function naverGeocodeOne(address) {
  const { id, secret } = await naverCredentials();
  if (!id || !secret) throw new Error('naver geocode not configured');
  const upstream = await fetch(`https://maps.apigw.ntruss.com/map-geocode/v2/geocode?query=${encodeURIComponent(address)}`, {
    headers: { 'X-NCP-APIGW-API-KEY-ID': id, 'X-NCP-APIGW-API-KEY': secret },
  });
  if (!upstream.ok) throw new Error(`naver geocode ${upstream.status}`);
  const data = await upstream.json();
  const first = Array.isArray(data.addresses) ? data.addresses[0] : null;
  const lat = coordinate(first?.y, 30, 45);
  const lng = coordinate(first?.x, 120, 135);
  return lat === null || lng === null ? null : { lat, lng };
}

// 실패 이유는 error.code: no_location · geocode_failed · far · limit
async function verifyGps(db, uid, lat, lng, geocode, { now = Date.now(), today = kstDay(now) } = {}) {
  const fail = (code) => Object.assign(new Error(code), { code });
  const userRef = db.collection('users').doc(uid);
  const snap = await userRef.get();
  const location = snap.exists ? String((snap.data() || {}).location || '').trim() : '';
  if (!location || location === '동네 미설정') throw fail('no_location');

  // 시도 횟수는 맞든 틀리든 센다(좌표를 바꿔 가며 계속 찔러 보는 것을 막는다).
  const limitRef = db.collection('gps_verify_limits').doc(uid);
  await db.runTransaction(async (tx) => {
    const ls = await tx.get(limitRef);
    const d = ls.exists ? ls.data() : {};
    const used = d.date === today ? (d.count || 0) : 0;
    if (used >= GPS_VERIFY_DAILY_LIMIT) throw fail('limit');
    tx.set(limitRef, { date: today, count: used + 1 }, { merge: true });
  });

  let center = null;
  try {
    center = await geocode(location);
  } catch (e) {
    console.error('[GPS Verify] geocode', e.message);
    throw fail('geocode_failed');
  }
  if (!center) throw fail('geocode_failed');
  if (haversineMeters(lat, lng, center.lat, center.lng) > GPS_VERIFY_MAX_METERS) throw fail('far');

  // 정확한 좌표는 저장하지 않고 소수 둘째 자리(약 1km 격자)로 뭉갠다.
  const cell = (v) => Math.round(v * 100) / 100;
  const geoCell = { lat: cell(lat), lng: cell(lng) };
  await userRef.set({ gpsVerifiedAt: now, geoCell }, { merge: true });
  return { verified: true, geoCell };
}

app.post('/api/v1/profile/verify-gps', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  const lat = coordinate(req.body?.lat, 30, 45);
  const lng = coordinate(req.body?.lng, 120, 135);
  if (lat === null || lng === null) return res.status(400).json({ error: '현재 위치를 확인해 주세요.', code: 'BAD_COORDS' });
  try {
    const r = await verifyGps(getDb(), req.authUid, lat, lng, naverGeocodeOne);
    return res.json({ verified: true, geoCell: r.geoCell });
  } catch (error) {
    switch (error.code) {
      case 'no_location': return res.status(409).json({ error: '먼저 프로필에서 동네를 설정해 주세요.', code: 'NO_LOCATION' });
      case 'far': return res.status(403).json({ error: '지금 위치가 설정한 동네와 달라요.', code: 'GPS_TOO_FAR' });
      case 'limit': return res.status(429).json({ error: '오늘 인증 시도를 다 썼어요. 내일 다시 해주세요.', code: 'LIMIT' });
      case 'geocode_failed': return res.status(502).json({ error: '설정한 동네 위치를 확인하지 못했어요.', code: 'GEOCODE_FAILED' });
      default:
        console.error('[GPS Verify]', error);
        return res.status(503).json({ error: '동네 인증을 마치지 못했어요. 잠시 후 다시 해주세요.', code: 'FAILED' });
    }
  }
});

// -------------------------------------------------------------
// 회원탈퇴 (#174)
// 지울 계정은 로그인 토큰에서만 정한다. 요청 본문의 uid 는 읽지 않는다.
// 앱에서 직접 지우면 로그인한 지 오래된 계정은 Firebase 가 막아(requires-recent-login)
// 자료만 사라지고 계정이 남았다. 서버(Admin)는 이 제한을 받지 않는다.
// -------------------------------------------------------------
const PHOTO_SERVER_URL = (process.env.OOMU_R2_UPLOAD_URL || 'https://oomu-upload.ansimhyang60.workers.dev').replace(/\/$/, '');

async function deletePhotosOf(authorization) {
  const response = await fetch(`${PHOTO_SERVER_URL}/api/r2/delete-mine`, {
    method: 'POST',
    headers: { Authorization: authorization, 'Content-Type': 'application/json' },
    body: '{}',
    signal: AbortSignal.timeout(20000),
  });
  if (!response.ok) throw new Error(`photo server ${response.status}`);
}

app.post('/api/account/delete', async (req, res) => {
  if (!(await requireUser(req, res))) return;
  try {
    await deleteAccount({
      db: getDb(),
      auth: admin.auth(),
      uid: req.authUid,
      deletePhotos: () => deletePhotosOf(req.get('authorization')),
    });
    return res.json({ ok: true });
  } catch (error) {
    // 문서 경로에 전화번호가 들어 있어 오류 전문은 남기지 않는다.
    console.error('[Account Delete]', error.code || error.name || 'error');
    return res.status(503).json({ error: '탈퇴를 끝내지 못했어요. 잠시 후 다시 시도해 주세요.' });
  }
});

module.exports = app;
// 테스트용(서버 동작에는 쓰이지 않는다)
module.exports.searchNaverLocal = searchNaverLocal;
module.exports.coordinate = coordinate;
module.exports.ensureNaverUser = ensureNaverUser;
module.exports.splitNaverExchangeState = splitNaverExchangeState;
module.exports.checkNaverAppBinding = checkNaverAppBinding;
module.exports.buildNaverTokenUrl = buildNaverTokenUrl;
module.exports.isPhoneRegistered = isPhoneRegistered;
module.exports.phoneClaimId = phoneClaimId;
module.exports.isPhoneTakenByOther = isPhoneTakenByOther;
module.exports.normalizeContactPhones = normalizeContactPhones;
module.exports.syncContactBlocks = syncContactBlocks;
module.exports.claimPhone = claimPhone;
module.exports.consumePhoneCode = consumePhoneCode;
module.exports.maskEmail = maskEmail;
module.exports.describeAccount = describeAccount;
module.exports.normalizeCrowdTag = normalizeCrowdTag;
module.exports.recordCrowdTag = recordCrowdTag;
module.exports.listCrowdTags = listCrowdTags;
module.exports.haversineMeters = haversineMeters;
module.exports.verifyGps = verifyGps;

