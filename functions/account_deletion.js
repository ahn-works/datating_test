// 회원탈퇴(#174): 한 회원의 자료를 모두 지우고 계정을 마지막에 지운다.
//
// 순서
//  1) 지울 것을 전부 찾는다. 여기서 실패하면 아무것도 지우지 않는다.
//  2) 사진 → 3) 글·모임·채팅 → 4) 프로필 → 5) 로그인 계정.
// 중간에 멈춰도 계정이 남아 있으므로 같은 요청을 다시 보내면 남은 것부터 이어서 지운다.
//
// 남기는 것
//  - reports: 신고 기록(분쟁 확인용, web/delete_account.html 4번)
//  - 다른 회원의 문서에 있는 북마크·차단 목록(그 회원의 자료)
//
// collectionGroup 조회에는 firestore.indexes.json 의 색인이 필요하다. 색인이 없으면 1)에서 멈춘다.

const BATCH_SIZE = 400; // Firestore 일괄 처리 한도 500건 아래
const PAGE_SIZE = 50;

const listOf = (v) => (Array.isArray(v) ? v : []);
const without = (v, uid) => listOf(v).filter((x) => x !== uid);

// 같은 값이 여럿이면 하나만 뺀다(닉네임이 같은 다른 회원을 지우지 않게).
function withoutOne(v, value) {
  const list = [...listOf(v)];
  const i = value ? list.indexOf(value) : -1;
  if (i >= 0) list.splice(i, 1);
  return list;
}

const uniqueRefs = (refs) => [...new Map(refs.map((r) => [r.path, r])).values()];

async function collect(db, uid) {
  const meetups = db.collection('meetups');
  const posts = db.collection('community_posts');
  const rooms = db.collection('chatRooms');
  const refs = async (...queries) => {
    const snaps = await Promise.all(queries.map((q) => q.select().get()));
    return uniqueRefs(snaps.flatMap((s) => s.docs.map((d) => d.ref)));
  };

  const [
    hosted, joined, applications, myPosts, comments, likedPosts, likedComments,
    hostedRooms, memberRooms, messages, notifications, inquiries, votes, user, contact,
  ] = await Promise.all([
    refs(meetups.where('hostUid', '==', uid), meetups.where('hostId', '==', uid), meetups.where('creatorId', '==', uid)),
    refs(meetups.where('participantIds', 'array-contains', uid), meetups.where('members', 'array-contains', uid)),
    refs(db.collectionGroup('applications').where('userId', '==', uid)),
    refs(posts.where('authorId', '==', uid), posts.where('userId', '==', uid)),
    refs(db.collectionGroup('comments').where('authorId', '==', uid)),
    refs(posts.where('likedUserIds', 'array-contains', uid)),
    refs(db.collectionGroup('comments').where('likedUserIds', 'array-contains', uid)),
    refs(rooms.where('hostUid', '==', uid)),
    refs(rooms.where('participants', 'array-contains', uid), rooms.where('leftUserIds', 'array-contains', uid)),
    refs(db.collectionGroup('messages').where('senderId', '==', uid)),
    refs(db.collection('notifications').where('userId', '==', uid)),
    refs(db.collection('inquiries').where('userId', '==', uid)),
    refs(db.collectionGroup('votes').where('uid', '==', uid)),
    db.collection('users').doc(uid).get(),
    db.collection('users').doc(uid).collection('private').doc('contact').get(),
  ]);

  // 내 모임·글·방은 하위 자료까지 통째로 지운다. 모임과 채팅방은 같은 id 를 쓴다.
  // 방은 모임으로 찾기도 하므로 방을 먼저 지운다(끊겨도 다음 시도에서 찾을 수 있게).
  const whole = uniqueRefs([...hostedRooms, ...hosted.map((m) => rooms.doc(m.id)), ...hosted, ...myPosts]);
  const gone = new Set(whole.map((r) => r.path));
  const outside = (r) => !gone.has(r.path.split('/').slice(0, 2).join('/'));

  const phone = String((contact.data() || {}).phone || '').replace(/[^0-9]/g, '');
  return {
    whole,
    joined: uniqueRefs([...joined, ...applications.map((a) => a.parent.parent)]).filter(outside),
    likes: [...likedPosts, ...likedComments].filter(outside),
    rooms: uniqueRefs([...memberRooms, ...messages.map((m) => m.parent.parent)]).filter(outside),
    messages: messages.filter(outside),
    single: [
      ...comments.filter(outside), ...notifications, ...inquiries, ...votes,
      ...(phone ? [db.collection('phone_verifications').doc(phone)] : []),
    ],
    nickname: String((user.data() || {}).nickname || '').trim(),
    avatar: String((user.data() || {}).avatarUrl || '').trim(),
  };
}

async function deleteRefs(db, refs) {
  for (let i = 0; i < refs.length; i += BATCH_SIZE) {
    const batch = db.batch();
    refs.slice(i, i + BATCH_SIZE).forEach((ref) => batch.delete(ref));
    await batch.commit();
  }
}

// 하위 자료를 먼저, 본문서를 마지막에 지운다. 본문서가 먼저 사라지면 끊겼을 때 하위 자료를 다시 찾지 못한다.
async function deleteTree(db, ref) {
  for (const sub of await ref.listCollections()) await db.recursiveDelete(sub);
  await ref.delete();
}

// 남이 연 모임에서 내 자리·이름을 빼고 신청서를 지운다. 신청서가 자리 수의 근거라 한 번에 처리한다.
async function leaveMeetup(db, meetupRef, uid, me) {
  const appRef = meetupRef.collection('applications').doc(uid);
  const roomRef = db.collection('chatRooms').doc(meetupRef.id);
  await db.runTransaction(async (tx) => {
    const [meetup, application, room] = await tx.getAll(meetupRef, appRef, roomRef);
    const data = meetup.data() || {};
    const app = application.data() || {};
    const joined = listOf(data.participantIds).includes(uid) || listOf(data.members).includes(uid);
    if (joined) {
      const seats = Math.max(1, Number(app.partySize) || 1);
      const left = (n) => Math.max(0, n - seats);
      const change = {};
      if (Array.isArray(data.participantIds)) change.participantIds = without(data.participantIds, uid);
      if (Array.isArray(data.members)) change.members = without(data.members, uid);
      if (typeof data.occupiedSeats === 'number') change.occupiedSeats = left(data.occupiedSeats);
      const ratio = /^(\d+)\/(\d+)$/.exec(typeof data.members === 'string' ? data.members.trim() : '');
      if (ratio) change.members = `${left(Number(ratio[1]))}/${ratio[2]}`;
      if (Array.isArray(data.memberNames)) change.memberNames = withoutOne(data.memberNames, app.nickname || me.nickname);
      if (Array.isArray(data.memberAvatars)) change.memberAvatars = withoutOne(data.memberAvatars, app.avatarUrl || me.avatar);
      tx.update(meetupRef, change);
      if (typeof (room.data() || {}).members === 'number') tx.update(roomRef, { members: left(room.data().members) });
    }
    if (application.exists) tx.delete(appRef);
  });
}

async function removeLike(db, ref, uid) {
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const likedUserIds = without(snap.data().likedUserIds, uid);
    tx.update(ref, { likedUserIds, likes: likedUserIds.length });
  });
}

// 방에서 나를 뺀다. 목록 미리보기(lastMessage)는 방 문서에 따로 복사돼 있어 같이 고쳐야 한다.
// 내 말을 지우기 전에 부른다: 지운 뒤 끊기면 미리보기에 내 말이 남아도 다음 시도에서 알 수 없다.
async function leaveRoom(db, roomRef, uid, me) {
  const isMine = (doc) => doc.data().senderId === uid;
  const newestFirst = roomRef.collection('messages').orderBy('timestamp', 'desc').limit(PAGE_SIZE);
  let page = await newestFirst.get();
  const lastIsMine = !page.empty && isMine(page.docs[0]);
  let other = page.docs.find((d) => !isMine(d));
  while (!other && page.size === PAGE_SIZE) {
    page = await newestFirst.startAfter(page.docs[page.size - 1]).get();
    other = page.docs.find((d) => !isMine(d));
  }
  const last = other ? other.data() : null;
  const preview = last ? String(last.text || last.title || '새 메시지') : '';

  await db.runTransaction(async (tx) => {
    const room = await tx.get(roomRef);
    if (!room.exists) return;
    const data = room.data();
    const change = {};
    if (Array.isArray(data.participants)) change.participants = without(data.participants, uid);
    if (Array.isArray(data.leftUserIds)) change.leftUserIds = without(data.leftUserIds, uid);
    // '(축하) 닉네임님이 … 합류했어요!' 안내에 남은 내 닉네임
    const notice = String(data.lastMessage || '').replace(/^[^\p{L}\p{N}]+/u, '');
    const joinNotice = me.nickname !== '' && notice.startsWith(`${me.nickname}님이`);
    if (lastIsMine || joinNotice) change.lastMessage = preview;
    if (Object.keys(change).length) tx.update(roomRef, change);
  });
}

async function deleteAuthUser(auth, uid) {
  try {
    await auth.deleteUser(uid);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error; // 이미 지워졌으면 끝난 것이다
  }
}

async function deleteAccount({ db, auth, uid, deletePhotos }) {
  if (typeof uid !== 'string' || !uid || uid.includes('/')) throw new Error('invalid uid');

  const mine = await collect(db, uid);
  await deletePhotos();

  for (const ref of mine.whole) await deleteTree(db, ref);
  for (const ref of mine.joined) await leaveMeetup(db, ref, uid, mine);
  for (const ref of mine.likes) await removeLike(db, ref, uid);
  for (const ref of mine.rooms) await leaveRoom(db, ref, uid, mine);
  await deleteRefs(db, mine.messages);
  await deleteRefs(db, mine.single);
  await deleteRefs(db, ['user_states', 'crowd_tag_limits', 'gps_verify_limits', 'contact_lookup_limits']
    .map((name) => db.collection(name).doc(uid)));

  await deleteTree(db, db.collection('users').doc(uid));
  await deleteAuthUser(auth, uid);
}

module.exports = { deleteAccount };
