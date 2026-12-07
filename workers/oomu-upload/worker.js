// OOMU 사진 업로드 서버 (Cloudflare Worker + R2 버킷 oomu-spot)
// Firebase 무료(Spark) 플랜은 서버 함수를 못 써서, 사진 업로드 허가·저장·보기를 여기서 한다.
//
// POST /api/r2/sign-upload  (Authorization: Bearer <Firebase ID 토큰>)
//   body: { fileName, category: profiles|covers|chats, mimeType: image/*, contentLength }
//   -> { uploadUrl, publicUrl, key }   uploadUrl 은 5분짜리 1회용 서명 주소
// PUT  /api/r2/put?key&exp&ct&len&sig   (본문 = 사진 바이트) -> R2 저장
// GET  /f/<key>                         -> 사진 보기 (예전 봇 사진 profiles/초연.png 등 포함)
// POST /api/r2/delete  (Authorization: Bearer <Firebase ID 토큰>, body: { key 또는 url })
//   -> 본인 폴더(<category>/<본인 uid>/...)의 사진만 삭제. 남의 사진·봇 사진은 403
// POST /api/r2/delete-mine (Authorization: Bearer <Firebase ID 토큰>)
//   -> 회원 탈퇴 때 본인 폴더 3곳(profiles·covers·chats/<본인 uid>/)의 사진을 모두 삭제 (체크리스트 63번)
//
// 바인딩: BUCKET(R2 oomu-spot), SIGN_SECRET(비밀), FIREBASE_PROJECT(test-b54fc)

const ALLOWED_ORIGINS = [
  'https://ahn-works.github.io',
  'http://localhost:8090',
  'http://localhost:8092',
];
const CATEGORIES = new Set(['profiles', 'covers', 'chats']);
const MAX_BYTES = 5 * 1024 * 1024;
const JWK_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';

let jwkCache = { keys: null, until: 0 };

function cors(req) {
  const origin = req.headers.get('Origin') || '';
  const allow = ALLOWED_ORIGINS.includes(origin) ? origin : ALLOWED_ORIGINS[0];
  return {
    'Access-Control-Allow-Origin': allow,
    'Access-Control-Allow-Methods': 'GET, POST, PUT, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

function json(req, status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'X-Content-Type-Options': 'nosniff', ...cors(req) },
  });
}

function b64urlToBytes(s) {
  s = s.replace(/-/g, '+').replace(/_/g, '/');
  while (s.length % 4) s += '=';
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function getJwks() {
  const now = Date.now();
  if (jwkCache.keys && jwkCache.until > now) return jwkCache.keys;
  const res = await fetch(JWK_URL);
  if (!res.ok) throw new Error('jwk fetch failed');
  const data = await res.json();
  jwkCache = { keys: data.keys || [], until: now + 60 * 60 * 1000 };
  return jwkCache.keys;
}

// Firebase ID 토큰(RS256) 검증. 성공 시 uid 반환, 실패 시 null.
async function verifyFirebaseToken(token, projectId) {
  try {
    const [h, p, s] = token.split('.');
    if (!h || !p || !s) return null;
    const header = JSON.parse(new TextDecoder().decode(b64urlToBytes(h)));
    const payload = JSON.parse(new TextDecoder().decode(b64urlToBytes(p)));
    if (header.alg !== 'RS256' || !header.kid) return null;
    const now = Math.floor(Date.now() / 1000);
    if (payload.aud !== projectId) return null;
    if (payload.iss !== `https://securetoken.google.com/${projectId}`) return null;
    if (!payload.sub || typeof payload.sub !== 'string') return null;
    if (!(payload.exp > now) || !(payload.iat <= now + 300)) return null;
    const jwk = (await getJwks()).find((k) => k.kid === header.kid);
    if (!jwk) return null;
    const key = await crypto.subtle.importKey(
      'jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
    const ok = await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5', key, b64urlToBytes(s), new TextEncoder().encode(`${h}.${p}`));
    return ok ? payload.sub : null;
  } catch (_) {
    return null;
  }
}

async function hmacHex(secret, msg) {
  const key = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(msg));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function safeEqual(a, b) {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

const EXT = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif', 'image/heic': 'heic' };

async function signUpload(req, env, origin) {
  const auth = req.headers.get('Authorization') || '';
  const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
  const uid = token ? await verifyFirebaseToken(token, env.FIREBASE_PROJECT) : null;
  if (!uid) return json(req, 401, { error: '로그인이 필요해요' });

  let body;
  try { body = await req.json(); } catch (_) { return json(req, 400, { error: 'bad json' }); }
  const category = String(body.category || '');
  const mime = String(body.mimeType || '').toLowerCase();
  const len = Number(body.contentLength || 0);
  if (!CATEGORIES.has(category)) return json(req, 400, { error: 'bad category' });
  if (!EXT[mime]) return json(req, 400, { error: '사진 파일만 올릴 수 있어요' });
  if (!(len > 0 && len <= MAX_BYTES)) return json(req, 413, { error: '5MB 이하 사진만 올릴 수 있어요' });

  const rand = crypto.getRandomValues(new Uint8Array(6));
  const id = [...rand].map((b) => b.toString(16).padStart(2, '0')).join('');
  const key = `${category}/${uid}/${Date.now()}-${id}.${EXT[mime]}`;
  const exp = Math.floor(Date.now() / 1000) + 300;
  const sig = await hmacHex(env.SIGN_SECRET, `${key}|${exp}|${mime}|${len}`);
  const q = new URLSearchParams({ key, exp: String(exp), ct: mime, len: String(len), sig });
  return json(req, 200, {
    key,
    uploadUrl: `${origin}/api/r2/put?${q.toString()}`,
    publicUrl: `${origin}/f/${key}`,
  });
}

const HEIC_BRANDS = new Set(['heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1', 'msf1']);

// 파일 앞부분(매직 바이트)이 선언한 사진 형식과 맞는지 확인 (체크리스트 43번)
function looksLikeImage(bytes, mime) {
  const b = new Uint8Array(bytes.slice(0, 16));
  const at = (i, arr) => arr.every((v, k) => b[i + k] === v);
  switch (mime) {
    case 'image/jpeg': return at(0, [0xFF, 0xD8, 0xFF]);
    case 'image/png': return at(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    case 'image/gif': return at(0, [0x47, 0x49, 0x46, 0x38]);
    case 'image/webp': return at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50]);
    case 'image/heic': {
      // 'ftyp' 뒤 브랜드까지 HEIC 계열인지 확인(mp4·HTML 거부, 체크리스트 57번)
      if (!at(4, [0x66, 0x74, 0x79, 0x70])) return false;
      const brand = String.fromCharCode(b[8], b[9], b[10], b[11]);
      return HEIC_BRANDS.has(brand);
    }
    default: return false;
  }
}

async function putUpload(req, env, url) {
  const key = url.searchParams.get('key') || '';
  const exp = Number(url.searchParams.get('exp') || 0);
  const ct = url.searchParams.get('ct') || '';
  const len = Number(url.searchParams.get('len') || 0);
  const sig = url.searchParams.get('sig') || '';
  if (!key || !(exp > Math.floor(Date.now() / 1000))) return json(req, 403, { error: 'expired' });
  const expect = await hmacHex(env.SIGN_SECRET, `${key}|${exp}|${ct}|${len}`);
  if (!safeEqual(expect, sig)) return json(req, 403, { error: 'bad signature' });
  const bytes = await req.arrayBuffer();
  if (bytes.byteLength === 0 || bytes.byteLength > len || bytes.byteLength > MAX_BYTES) {
    return json(req, 413, { error: 'size mismatch' });
  }
  if (!looksLikeImage(bytes, ct)) return json(req, 415, { error: '사진 파일만 올릴 수 있어요' });
  if (await env.BUCKET.head(key)) return json(req, 409, { error: 'already uploaded' });
  await env.BUCKET.put(key, bytes, { httpMetadata: { contentType: ct, cacheControl: 'public, max-age=31536000, immutable' } });
  return json(req, 200, { ok: true, key });
}

async function deleteFile(req, env) {
  const auth = req.headers.get('Authorization') || '';
  const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
  const uid = token ? await verifyFirebaseToken(token, env.FIREBASE_PROJECT) : null;
  if (!uid) return json(req, 401, { error: '로그인이 필요해요' });
  let body;
  try { body = await req.json(); } catch (_) { return json(req, 400, { error: 'bad json' }); }
  let key = String(body.key || '');
  if (!key && body.url) {
    const i = String(body.url).indexOf('/f/');
    if (i >= 0) key = decodeURIComponent(String(body.url).slice(i + 3).split('?')[0]);
  }
  const parts = key.split('/');
  if (parts.length !== 3 || !CATEGORIES.has(parts[0]) || parts[1] !== uid || key.includes('..')) {
    return json(req, 403, { error: '본인이 올린 사진만 지울 수 있어요' });
  }
  await env.BUCKET.delete(key);
  return json(req, 200, { ok: true, key });
}

// 회원 탈퇴: 토큰 주인의 폴더만 통째로 지운다. 다른 사람·봇 사진은 경로가 달라 건드리지 않는다.
async function deleteMine(req, env) {
  const auth = req.headers.get('Authorization') || '';
  const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
  const uid = token ? await verifyFirebaseToken(token, env.FIREBASE_PROJECT) : null;
  if (!uid) return json(req, 401, { error: '로그인이 필요해요' });
  let deleted = 0;
  for (const category of CATEGORIES) {
    let cursor;
    do {
      const page = await env.BUCKET.list({ prefix: `${category}/${uid}/`, cursor, limit: 1000 });
      const keys = page.objects.map((o) => o.key);
      if (keys.length) {
        await env.BUCKET.delete(keys);
        deleted += keys.length;
      }
      cursor = page.truncated ? page.cursor : undefined;
    } while (cursor);
  }
  return json(req, 200, { ok: true, deleted });
}

async function getFile(req, env, key) {
  const obj = await env.BUCKET.get(key);
  if (!obj) return new Response('not found', { status: 404, headers: cors(req) });
  const headers = new Headers(cors(req));
  obj.writeHttpMetadata(headers);
  headers.set('etag', obj.httpEtag);
  headers.set('Cache-Control', 'public, max-age=31536000, immutable');
  headers.set('X-Content-Type-Options', 'nosniff');
  return new Response(obj.body, { headers });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors(req) });
    if (req.method === 'POST' && url.pathname === '/api/r2/sign-upload') return signUpload(req, env, url.origin);
    if (req.method === 'PUT' && url.pathname === '/api/r2/put') return putUpload(req, env, url);
    if (req.method === 'POST' && url.pathname === '/api/r2/delete') return deleteFile(req, env);
    if (req.method === 'POST' && url.pathname === '/api/r2/delete-mine') return deleteMine(req, env);
    if (req.method === 'GET' && url.pathname.startsWith('/f/')) {
      const key = decodeURIComponent(url.pathname.slice(3));
      const okNew = /^(profiles|covers|chats)\/[A-Za-z0-9_-]+\/[0-9]+-[0-9a-f]+\.(jpg|png|webp|gif|heic)$/.test(key);
      const okLegacy = /^(profiles|covers|chats|posters|avatars)\/[^\/]+\.(jpg|jpeg|png|webp|gif)$/i.test(key) && !key.includes('..');
      if (!okNew && !okLegacy) {
        return new Response('not found', { status: 404, headers: cors(req) });
      }
      return getFile(req, env, key);
    }
    if (req.method === 'GET' && url.pathname === '/health') return json(req, 200, { ok: true });
    return json(req, 404, { error: 'not found' });
  },
};
