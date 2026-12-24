/**
 * 회원탈퇴(#174) — Firestore 에뮬레이터에서 실제 저장 모양 그대로 확인한다.
 * 가짜 프로젝트(demo-*)만 쓰므로 운영 Firebase 에 접속하지 않는다.
 * 실행: cd rules_test && npm run test:account-deletion
 */
const assert = require('node:assert');
const { after, beforeEach, test } = require('node:test');

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error('에뮬레이터에서만 실행한다(운영 DB 보호): npm run test:account-deletion');
}

const admin = require('firebase-admin');
const fbApp = admin.initializeApp({ projectId: 'demo-oomu-account-deletion' });
const db = fbApp.firestore();
const { deleteAccount } = require('../account_deletion');

const ME = 'uid_me';
const HOST = 'uid_host';
const PAL = 'uid_pal';

const okAuth = (log = []) => ({ deleteUser: async (uid) => { log.push(uid); } });
const okPhotos = async () => {};
const run = (over = {}) => deleteAccount({
  db, auth: okAuth(), uid: ME, deletePhotos: okPhotos, ...over,
});

const at = (n) => admin.firestore.Timestamp.fromMillis(1700000000000 + n * 1000);
const get = async (path) => (await db.doc(path).get()).data();
const exists = async (path) => (await db.doc(path).get()).exists;

async function wipe() {
  for (const col of await db.listCollections()) await db.recursiveDelete(col);
}

async function seed() {
  const w = {
    [`users/${ME}`]: { nickname: '나', avatarUrl: 'a/me.png', bookmarkedUsers: [PAL], savedMeetupIds: ['m_host'] },
    [`users/${ME}/private/contact`]: { phone: '01000000000' },
    [`users/${ME}/notifications/n1`]: { title: 't' },
    [`user_states/${ME}`]: { blockedUids: [] },
    [`users/${PAL}`]: { nickname: '이웃', bookmarkedUsers: [ME] },
    [`users/${PAL}/private/contact`]: { phone: '01012345678' },
    [`user_states/${PAL}`]: { blockedUids: ['x'] },
    'phone_verifications/01000000000': { verified: true, dayStart: 1700000000000, lastSentAt: 1700000000000 },
    'phone_verifications/01012345678': { verified: true, dayStart: 1700000000000, lastSentAt: 1700000000000 },

    // 내가 연 모임과 채팅방
    'meetups/m_mine': { hostUid: ME, title: '내 모임', participantIds: [ME, PAL], members: [ME, PAL] },
    [`meetups/m_mine/applications/${PAL}`]: { userId: PAL, status: 'approved', partySize: 1 },
    'chatRooms/m_mine': { hostUid: ME, participants: [ME, PAL], lastMessage: 'x' },
    'chatRooms/m_mine/messages/1': { senderId: PAL, text: '이웃 글', timestamp: at(1) },

    // 남이 연 모임에 2명으로 참여해 승인됨
    'meetups/m_host': {
      hostUid: HOST, title: '남의 모임', maxMembers: 6, occupiedSeats: 4,
      participantIds: [HOST, ME, PAL], members: [HOST, ME, PAL],
      hostAvatar: 'a/h.png', memberNames: ['나', '이웃'], memberAvatars: ['a/h.png', 'a/me.png', 'a/p.png'],
    },
    [`meetups/m_host/applications/${ME}`]: { userId: ME, nickname: '나', avatarUrl: 'a/me.png', status: 'approved', partySize: 2 },
    [`meetups/m_host/applications/${PAL}`]: { userId: PAL, nickname: '이웃', avatarUrl: 'a/p.png', status: 'approved', partySize: 1 },
    'chatRooms/m_host': { hostUid: HOST, participants: [HOST, ME, PAL], leftUserIds: [], members: 4, lastMessage: '내 마지막 말' },
    'chatRooms/m_host/messages/1': { senderId: PAL, text: '이웃 말', timestamp: at(1) },
    'chatRooms/m_host/messages/2': { senderId: ME, text: '내 말', timestamp: at(2) },
    'chatRooms/m_host/messages/3': { senderId: ME, text: '내 마지막 말', timestamp: at(3) },

    // 인원을 '2/4' 글자로 적는 옛 모임
    'meetups/m_old': { hostUid: HOST, members: '3/4', participantIds: [HOST, ME], occupiedSeats: 3 },
    [`meetups/m_old/applications/${ME}`]: { userId: ME, nickname: '나', status: 'approved', partySize: 1 },
    'chatRooms/m_old': { hostUid: HOST, participants: [HOST, ME], members: 3, lastMessage: '🎉 나님이 모임장 승인으로 단톡방에 합류했어요!' },

    // 신청만 하고 승인 대기
    'meetups/m_wait': { hostUid: HOST, participantIds: [HOST], members: [HOST], occupiedSeats: 1 },
    [`meetups/m_wait/applications/${ME}`]: { userId: ME, status: 'pending', partySize: 1 },

    // 이미 나간 방에 남은 내 말
    'chatRooms/r_left': { hostUid: HOST, participants: [HOST], leftUserIds: [ME, PAL], lastMessage: '방장 말' },
    'chatRooms/r_left/messages/1': { senderId: ME, text: '예전 내 말', timestamp: at(1) },
    'chatRooms/r_left/messages/2': { senderId: HOST, text: '방장 말', timestamp: at(2) },
    // 나와 상관없는 이웃의 합류 안내는 그대로 둔다('하나'님은 내 닉네임 '나'로 끝난다)
    'chatRooms/r_other_notice': { hostUid: HOST, participants: [HOST, ME], lastMessage: '🎉 하나님이 모임장 승인으로 단톡방에 합류했어요!' },

    // 글과 댓글
    'community_posts/p_mine': { authorId: ME, title: '내 글' },
    'community_posts/p_mine/comments/c1': { authorId: PAL, content: '이웃 댓글' },
    'community_posts/p_old': { userId: ME, title: '옛 형식 내 글' },
    'community_posts/p_pal': { authorId: PAL, title: '이웃 글', likedUserIds: [ME, HOST], likes: 2 },
    'community_posts/p_pal/comments/c1': { authorId: ME, content: '내 댓글', likedUserIds: [] },
    'community_posts/p_pal/comments/c2': { authorId: PAL, content: '이웃 댓글', likedUserIds: [ME], likes: 1 },

    // 알림·문의·신고·한도·태그
    'notifications/1': { userId: ME }, 'notifications/2': { userId: PAL },
    'inquiries/1': { userId: ME }, 'inquiries/2': { userId: PAL },
    'reports/1': { reporterId: ME, targetUid: PAL },
    [`crowd_tag_limits/${ME}`]: { count: 1 }, [`gps_verify_limits/${ME}`]: { count: 1 },
    [`contact_lookup_limits/${ME}`]: { count: 1 }, [`contact_lookup_limits/${PAL}`]: { count: 1 },
    'crowd_tags/t1': { tag: '보드게임', count: 2 },
    [`crowd_tags/t1/votes/${ME}`]: { at: 1, uid: ME }, [`crowd_tags/t1/votes/${PAL}`]: { at: 1, uid: PAL },
  };
  const batch = db.batch();
  for (const [path, data] of Object.entries(w)) batch.set(db.doc(path), data);
  await batch.commit();
}

async function snapshot() {
  const out = {};
  const walk = async (col) => {
    // get() 은 본문서만 지워지고 하위 자료가 남은 자리를 못 본다. listDocuments() 는 본다.
    for (const ref of await col.listDocuments()) {
      const data = (await ref.get()).data();
      out[ref.path] = data ? Object.fromEntries(Object.entries(data).sort(([a], [b]) => a.localeCompare(b))) : null;
      for (const sub of await ref.listCollections()) await walk(sub);
    }
  };
  for (const col of await db.listCollections()) await walk(col);
  return JSON.stringify(out);
}

beforeEach(async () => { await wipe(); await seed(); });
// 서버 주소를 실제로 불러 확인한다. 본인 확인과 사진 서버만 흉내 낸다.
const server = require('../app').listen(0);
const realFetch = global.fetch;
const photoCalls = [];
let photoStatus = 200;
const deletedUsers = [];
const auth = admin.auth();
auth.verifyIdToken = async (token) => {
  if (!token.startsWith('token-')) throw new Error('bad token');
  return { uid: token.slice('token-'.length) };
};
auth.deleteUser = async (uid) => { deletedUsers.push(uid); };
global.fetch = async (url, options) => {
  if (!String(url).endsWith('/api/r2/delete-mine')) return realFetch(url, options);
  photoCalls.push(options.headers.Authorization);
  return new Response('{}', { status: photoStatus });
};
const request = (token, body = {}) => realFetch(`http://127.0.0.1:${server.address().port}/api/account/delete`, {
  method: 'POST',
  headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
  body: JSON.stringify(body),
});

beforeEach(() => { photoCalls.length = 0; deletedUsers.length = 0; photoStatus = 200; });
after(async () => { server.close(); server.closeAllConnections(); await fbApp.delete(); });

test('서버: 로그인하지 않았거나 토큰이 틀리면 거부하고 아무것도 지우지 않는다', async () => {
  const before = await snapshot();
  assert.strictEqual((await request(null, { uid: ME })).status, 401);
  assert.strictEqual((await request('forged', { uid: ME })).status, 401);
  assert.strictEqual(await snapshot(), before);
  assert.deepStrictEqual([photoCalls, deletedUsers], [[], []]);
});

test('서버: 요청에 남의 uid 를 넣어도 로그인한 본인만 지워진다', async () => {
  const res = await request(`token-${PAL}`, { uid: ME, userId: ME });
  assert.strictEqual(res.status, 200);
  assert.deepStrictEqual(deletedUsers, [PAL]);
  assert.strictEqual(await exists(`users/${PAL}`), false);
  assert.strictEqual(await exists(`users/${ME}`), true);
  assert.strictEqual(await exists('community_posts/p_mine'), true);
  assert.deepStrictEqual(photoCalls, [`Bearer token-${PAL}`]);
});

test('서버: 사진 서버가 실패하면 503 이고 자료와 계정이 남는다', async () => {
  const before = await snapshot();
  photoStatus = 500;
  const res = await request(`token-${ME}`);
  assert.strictEqual(res.status, 503);
  const body = await res.text();
  assert.ok(!body.includes(ME) && !body.includes('0100000'), '내부 정보가 응답에 없다');
  assert.strictEqual(await snapshot(), before);
  assert.deepStrictEqual(deletedUsers, []);
});

test('안내한 범위의 내 자료가 모두 지워지고 계정은 마지막에 지워진다', async () => {
  const deleted = [];
  const auth = {
    deleteUser: async (uid) => {
      assert.strictEqual(await exists(`users/${uid}`), false, '계정보다 자료가 먼저');
      deleted.push(uid);
    },
  };
  await run({ auth });
  assert.deepStrictEqual(deleted, [ME]);
  for (const path of [
    `users/${ME}`, `users/${ME}/private/contact`, `users/${ME}/notifications/n1`, `user_states/${ME}`,
    'phone_verifications/01000000000',
    'meetups/m_mine', `meetups/m_mine/applications/${PAL}`, 'chatRooms/m_mine', 'chatRooms/m_mine/messages/1',
    `meetups/m_host/applications/${ME}`, `meetups/m_old/applications/${ME}`, `meetups/m_wait/applications/${ME}`,
    'chatRooms/m_host/messages/2', 'chatRooms/m_host/messages/3', 'chatRooms/r_left/messages/1',
    'community_posts/p_mine', 'community_posts/p_mine/comments/c1', 'community_posts/p_old',
    'community_posts/p_pal/comments/c1',
    'notifications/1', 'inquiries/1',
    `crowd_tag_limits/${ME}`, `gps_verify_limits/${ME}`, `contact_lookup_limits/${ME}`, `crowd_tags/t1/votes/${ME}`,
  ]) assert.strictEqual(await exists(path), false, `남아 있음: ${path}`);

  // uid 가 남는 곳은 신고 기록과 다른 회원 본인의 문서(북마크)뿐이다.
  const rest = JSON.parse(await snapshot());
  const leftovers = Object.keys(rest).filter((p) => p.includes(ME) || JSON.stringify(rest[p]).includes(ME));
  assert.deepStrictEqual(leftovers.sort(), ['reports/1', `users/${PAL}`]);
});

test('다른 회원의 자료는 그대로다', async () => {
  await run();
  for (const path of [
    `users/${PAL}`, `users/${PAL}/private/contact`, `user_states/${PAL}`, 'phone_verifications/01012345678',
    'meetups/m_host', `meetups/m_host/applications/${PAL}`, 'chatRooms/m_host/messages/1', 'chatRooms/r_left/messages/2',
    'community_posts/p_pal', 'community_posts/p_pal/comments/c2', 'notifications/2', 'inquiries/2', 'reports/1',
    `contact_lookup_limits/${PAL}`, `crowd_tags/t1/votes/${PAL}`,
  ]) assert.strictEqual(await exists(path), true, `사라짐: ${path}`);
});

test('참여했던 모임에서 내 자리만 빠진다', async () => {
  await run();
  const m = await get('meetups/m_host');
  assert.deepStrictEqual(m.participantIds, [HOST, PAL]);
  assert.deepStrictEqual(m.members, [HOST, PAL]);
  assert.strictEqual(m.occupiedSeats, 2, '2명으로 신청했으니 2자리가 빈다');
  assert.deepStrictEqual(m.memberNames, ['이웃']);
  assert.deepStrictEqual(m.memberAvatars, ['a/h.png', 'a/p.png']);
  const old = await get('meetups/m_old');
  assert.strictEqual(old.members, '2/4');
  assert.strictEqual(old.occupiedSeats, 2);
  assert.strictEqual((await get('meetups/m_wait')).occupiedSeats, 1, '승인 전이면 인원은 그대로');
});

test('남의 채팅방에서는 내 말만 빠지고 미리보기에도 남지 않는다', async () => {
  await run();
  const room = await get('chatRooms/m_host');
  assert.deepStrictEqual(room.participants, [HOST, PAL]);
  assert.strictEqual(room.members, 2);
  assert.strictEqual(room.lastMessage, '이웃 말');
  assert.strictEqual((await get('chatRooms/m_old')).lastMessage, '', '합류 안내에 있던 내 닉네임');
  const left = await get('chatRooms/r_left');
  assert.deepStrictEqual(left.leftUserIds, [PAL]);
  assert.strictEqual(left.lastMessage, '방장 말');
  assert.ok((await get('chatRooms/r_other_notice')).lastMessage.startsWith('🎉 하나님이'));
});

test('내 말만 길게 이어져도 그 앞의 이웃 말이 미리보기가 된다', async () => {
  const batch = db.batch();
  for (let i = 0; i < 120; i++) {
    batch.set(db.doc(`chatRooms/m_host/messages/long${i}`), { senderId: ME, text: `내 말 ${i}`, timestamp: at(10 + i) });
  }
  await batch.commit();
  await run();
  assert.strictEqual((await get('chatRooms/m_host')).lastMessage, '이웃 말');
});

test('내가 누른 좋아요가 빠지고 수가 맞는다', async () => {
  await run();
  const post = await get('community_posts/p_pal');
  assert.deepStrictEqual(post.likedUserIds, [HOST]);
  assert.strictEqual(post.likes, 1);
  assert.strictEqual((await get('community_posts/p_pal/comments/c2')).likes, 0);
});

test('사진 삭제가 실패하면 아무 자료도 지우지 않는다', async () => {
  const before = await snapshot();
  const log = [];
  await assert.rejects(run({ auth: okAuth(log), deletePhotos: async () => { throw new Error('worker down'); } }));
  assert.strictEqual(await snapshot(), before);
  assert.deepStrictEqual(log, []);
});

test('자료를 찾다가 실패하면 사진도 자료도 건드리지 않는다', async () => {
  const before = await snapshot();
  let photos = 0;
  const broken = new Proxy(db, {
    get(target, key) {
      if (key === 'collectionGroup') return () => { throw new Error('index missing'); };
      const v = target[key];
      return typeof v === 'function' ? v.bind(target) : v;
    },
  });
  await assert.rejects(run({ db: broken, deletePhotos: async () => { photos++; } }));
  assert.strictEqual(await snapshot(), before);
  assert.strictEqual(photos, 0);
});

test('계정 삭제에서 멈춰도 다시 시도하면 끝난다', async () => {
  await assert.rejects(run({ auth: { deleteUser: async () => { throw new Error('auth down'); } } }));
  const middle = await get('meetups/m_host');
  const log = [];
  await run({ auth: okAuth(log) });
  assert.deepStrictEqual(log, [ME]);
  assert.strictEqual((await get('meetups/m_host')).occupiedSeats, middle.occupiedSeats, '두 번 빠지지 않는다');
});

test('어느 단계에서 끊겨도 다시 시도하면 한 번에 끝낸 것과 같다', async () => {
  await run();
  const expected = await snapshot();
  // n 번째 쓰기에서 끊는다. recursiveDelete 는 하위 문서만 지워진 채 끊긴 상황도 만든다.
  const cutAt = (n) => {
    let writes = 0;
    return new Proxy(db, {
      get(target, key) {
        const v = target[key];
        if (['runTransaction', 'batch', 'recursiveDelete'].includes(key)) {
          return (...args) => {
            if (++writes === n) throw new Error('cut');
            return v.apply(target, args);
          };
        }
        return typeof v === 'function' ? v.bind(target) : v;
      },
    });
  };
  let cuts = 0;
  for (let n = 1; ; n++) {
    await wipe();
    await seed();
    try { await run({ db: cutAt(n) }); break; } catch (e) { assert.strictEqual(e.message, 'cut'); }
    cuts++;
    await run();
    assert.strictEqual(await snapshot(), expected, `${n}번째 쓰기에서 끊긴 뒤`);
  }
  assert.ok(cuts > 10, `끊어 본 곳 ${cuts}`);
});

test('이미 지워진 계정이면 성공으로 끝난다', async () => {
  await run({ auth: { deleteUser: async () => { throw Object.assign(new Error('gone'), { code: 'auth/user-not-found' }); } } });
});

test('uid 가 비면 아무것도 하지 않고 거부한다', async () => {
  const before = await snapshot();
  for (const uid of ['', undefined, null, 'a/b']) await assert.rejects(run({ uid }));
  assert.strictEqual(await snapshot(), before);
});

test('자료가 500건을 넘어도 모두 지운다', async () => {
  for (let i = 0; i < 3; i++) {
    const b = db.batch();
    for (let j = 0; j < 400; j++) b.set(db.collection('notifications').doc(`many_${i}_${j}`), { userId: ME });
    await b.commit();
  }
  await run();
  assert.strictEqual((await db.collection('notifications').where('userId', '==', ME).get()).size, 0);
});

// ── 내가 적을 수 있는 값으로 남의 자료를 건드릴 수 없어야 한다(독립 검수 12/24) ──

test('내 연락처에 남의 번호를 적고 탈퇴해도 그 번호의 문자 한도는 풀리지 않는다', async () => {
  const hour = 3600000;
  const now = Date.now();
  await db.doc(`users/${ME}/private/contact`).set({ phone: '010-1234-5678' });
  for (const victim of [
    { verified: false, sendsToday: 10, dayStart: now - 23 * hour, lastSentAt: now - 22 * hour },
    { verified: false, sendsToday: 10, dayStart: now - 25 * hour, lastSentAt: now - 2 * hour },
  ]) {
    await db.doc('phone_verifications/01012345678').set(victim);
    await run();
    assert.deepStrictEqual(await get('phone_verifications/01012345678'), victim);
    await db.doc(`users/${ME}/private/contact`).set({ phone: '010-1234-5678' });
  }
});

test('방금 인증을 마친 내 번호는 가입한 날 탈퇴해도 남지 않는다', async () => {
  const now = Date.now();
  await db.doc('phone_verifications/01000000000').set({ verified: true, verifiedAt: now, dayStart: now, lastSentAt: now, sendsToday: 1 });
  await run();
  assert.strictEqual(await exists('phone_verifications/01000000000'), false);
});

test('다른 회원이 쓰는 번호면 그 회원이 인증을 마쳤어도 문자 한도를 풀지 않는다', async () => {
  const now = Date.now();
  const victim = { verified: true, sendsToday: 10, dayStart: now - 1000, lastSentAt: now - 1000 };
  await db.doc('phone_verifications/01012345678').set(victim);
  for (const mine of [{ contact: '010-1234-5678' }, { contact: '01012345678', x1: '01012345678', x2: '01012345678' }]) {
    for (const [id, phone] of Object.entries(mine)) await db.doc(`users/${ME}/private/${id}`).set({ phone });
    await run();
    assert.deepStrictEqual(await get('phone_verifications/01012345678'), victim);
  }
});

test('번호 색인이 없으면 아무것도 지우기 전에 멈춘다', async () => {
  const before = await snapshot();
  const noPhoneIndex = new Proxy(db, {
    get(target, key) {
      if (key === 'collectionGroup') return (id) => { if (id === 'private') throw new Error('index missing'); return target.collectionGroup(id); };
      const v = target[key];
      return typeof v === 'function' ? v.bind(target) : v;
    },
  });
  await assert.rejects(run({ db: noPhoneIndex }));
  assert.strictEqual(await snapshot(), before);
});

test('승인을 기다리던 모임의 이웃 합류 안내는 이름이 같아도 그대로다', async () => {
  const notice = '🎉 이웃님이 모임장 승인으로 단톡방에 합류했어요!';
  await db.doc(`meetups/m_wait/applications/${ME}`).update({ nickname: '이웃' });
  await db.doc('chatRooms/m_wait').set({ hostUid: HOST, participants: [HOST, PAL], lastMessage: notice });
  await run();
  assert.strictEqual((await get('chatRooms/m_wait')).lastMessage, notice);
});

test('방장이 이웃인 채팅방은 같은 id 로 내 모임을 만들어도 지워지지 않는다', async () => {
  await db.doc('chatRooms/m_fake').set({ hostUid: HOST, participants: [HOST, PAL], lastMessage: '이웃 말' });
  await db.doc('chatRooms/m_fake/messages/1').set({ senderId: PAL, text: '이웃 말', timestamp: at(1) });
  await db.doc('meetups/m_fake').set({ hostUid: ME });
  await run();
  assert.strictEqual(await exists('meetups/m_fake'), false);
  assert.strictEqual(await exists('chatRooms/m_fake'), true);
  assert.strictEqual(await exists('chatRooms/m_fake/messages/1'), true);
});

test('방장·글쓴이가 이웃이면 옛 필드에 내 uid 가 있어도 지워지지 않는다', async () => {
  await db.doc('meetups/m_pal').set({ hostUid: PAL, creatorId: ME });
  await db.doc('meetups/m_legacy').set({ hostId: ME });
  await db.doc('community_posts/p_mixed').set({ authorId: PAL, userId: ME });
  await run();
  assert.strictEqual(await exists('meetups/m_pal'), true);
  assert.strictEqual(await exists('community_posts/p_mixed'), true);
  assert.strictEqual(await exists('meetups/m_legacy'), false, '옛 필드만 있으면 내 모임이다');
});

test('이름과 사진이 같은 이웃이 남아 있으면 모임에서 그 이름과 사진을 빼지 않는다', async () => {
  await db.doc(`meetups/m_host/applications/${ME}`).update({ nickname: '이웃', avatarUrl: 'a/p.png' });
  await db.doc('meetups/m_host').update({ memberNames: ['이웃'], memberAvatars: ['a/h.png', 'a/p.png'] });
  await run();
  const m = await get('meetups/m_host');
  assert.deepStrictEqual([m.memberNames, m.memberAvatars], [['이웃'], ['a/h.png', 'a/p.png']]);
  assert.deepStrictEqual([m.participantIds, m.occupiedSeats], [[HOST, PAL], 2], '자리는 내 것만 빠진다');
});

test('방장과 같은 사진을 써도 방장 사진은 남는다', async () => {
  await db.doc(`meetups/m_host/applications/${ME}`).update({ avatarUrl: 'a/h.png' });
  await db.doc('meetups/m_host').update({ memberAvatars: ['a/h.png', 'a/p.png'] });
  await run();
  assert.deepStrictEqual((await get('meetups/m_host')).memberAvatars, ['a/h.png', 'a/p.png']);
});

test('승인을 기다리는 이웃과 이름이 같으면 내 이름은 빠진다', async () => {
  await db.doc('meetups/m_host/applications/uid_wait').set({ userId: 'uid_wait', nickname: '나', status: 'pending' });
  await run();
  assert.deepStrictEqual((await get('meetups/m_host')).memberNames, ['이웃']);
});

test('닉네임을 바꾼 뒤 탈퇴해도 합류 안내에 옛 닉네임이 남지 않는다', async () => {
  await db.doc(`users/${ME}`).update({ nickname: '새이름' });
  await db.doc('chatRooms/m_old/messages/1').set({ senderId: HOST, text: '방장 말', timestamp: at(1) });
  await run();
  assert.strictEqual((await get('chatRooms/m_old')).lastMessage, '방장 말');
});

test('서버: 실패 기록에 회원 정보나 오류 전문을 적지 않는다', async () => {
  const lines = [];
  const original = console.error;
  console.error = (...args) => lines.push(args.map(String).join(' '));
  auth.deleteUser = async (uid) => { throw Object.assign(new Error(`secret ${uid}`), { code: 'auth/internal-error' }); };
  try {
    assert.strictEqual((await request(`token-${ME}`)).status, 503);
  } finally {
    console.error = original;
    auth.deleteUser = async (uid) => { deletedUsers.push(uid); };
  }
  assert.strictEqual(lines.length, 1);
  assert.ok(!lines[0].includes(ME) && !lines[0].includes('secret'), lines[0]);
});

test('서버: 태그 투표에 uid 를 적어 탈퇴할 때 찾을 수 있다', async () => {
  const { recordCrowdTag } = require('../app');
  await recordCrowdTag(db, ME, '산책', 'cafe');
  const mine = () => db.collectionGroup('votes').where('uid', '==', ME).get();
  assert.strictEqual((await mine()).size, 2);
  await run();
  assert.strictEqual((await mine()).size, 0);
});
