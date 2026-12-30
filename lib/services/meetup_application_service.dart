import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../utils/global_data.dart';
import '../utils/meetup_member_helper.dart';

/// Persisted requests only. Permission denial is surfaced; there is no simulated
/// approval or local-success fallback. Server rules must enforce the same roles.
class MeetupApplicationService {
  // Can be switched off for a maintenance build.
  static const enabled = bool.fromEnvironment('OOMU_ENABLE_APPLICATIONS', defaultValue: true);
  /// 승인 직후 채팅방 안에 남기는 합류 안내(#140). 채팅 목록 미리보기와 방 안 내용이 같아지게 한다.
  /// 문서 번호를 신청자별로 고정해서, 다시 시도해도 같은 안내가 두 번 생기지 않는다.
  static String joinNoticeId(String applicantUid) => 'join_$applicantUid';
  static Map<String, dynamic> joinNoticeData(String nickname, String hostUid) =>
      {
        'type': 'system',
        'text': '$nickname님이 모임장 승인으로 단톡방에 합류했어요',
        'senderId': hostUid,
      };

  static int capacity(Map<String, dynamic> data) =>
      MeetupMemberHelper.parseCapacity(data);

  static int attendance(Map<String, dynamic> data) =>
      MeetupMemberHelper.parseAttendance(data);

  static String hostUid(Map<String, dynamic> data) =>
      (data['hostUid'] ?? data['hostId'] ?? '').toString();

  static Future<void> request(String meetupId, String message,
      {required bool withFriend}) async {
    if (!enabled) throw StateError('아직 참여 신청을 받을 수 없어요.');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('로그인 후 참여 신청해 주세요.');
    final db = FirebaseFirestore.instance;
    final meetup = db.collection('meetups').doc(meetupId);
    final request = meetup.collection('applications').doc(user.uid);
    String targetHostUid = '';
    String meetupTitle = '';
    await db.runTransaction((tx) async {
      final snapshot = await tx.get(meetup);
      if (!snapshot.exists) {
        throw StateError('이 모임은 신청할 수 없어요. 모임 정보를 새로 확인해 주세요.');
      }
      final data = snapshot.data()!;
      targetHostUid = hostUid(data);
      meetupTitle = (data['title'] ?? '').toString();
      if (targetHostUid.isEmpty) {
        throw StateError('모임장 계정 정보를 확인할 수 없어 신청을 중단했어요.');
      }
      if (targetHostUid == user.uid) throw StateError('내가 개설한 모임에는 신청할 수 없어요.');
      final previous = await tx.get(request);
      if (previous.data()?['status'] == 'approved' ||
          previous.data()?['status'] == 'pending') {
        throw StateError('이미 신청한 모임이에요. 기존 신청 상태를 확인해 주세요.');
      }
      if (MeetupMemberHelper.isClosed(data)) throw StateError('마감된 모임이에요.');
      final seats = withFriend ? 2 : 1;
      if (capacity(data) <= 0 || attendance(data) + seats > capacity(data)) {
        throw StateError('참여 가능한 자리가 부족해요.');
      }
      final applicantNick = globalData.userNickname.value.trim().isNotEmpty
          ? globalData.userNickname.value.trim()
          : (user.displayName?.trim().isNotEmpty == true
              ? user.displayName!.trim()
              : '동네 이웃');
      final applicantAvatar = globalData.userAvatar.value.trim();
      tx.set(request, {
        'userId': user.uid,
        'nickname': applicantNick,
        if (applicantAvatar.isNotEmpty) 'avatarUrl': applicantAvatar,
        'message': message.trim(),
        'partySize': seats,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    if (targetHostUid.isNotEmpty) {
      try {
        await db.collection('notifications').add({
          'userId': targetHostUid,
          'type': 'meetup_request',
          'title': '새로운 모임 참여 신청이 도착했어요',
          'body': meetupTitle.isNotEmpty
              ? '[$meetupTitle] 모임에 참여 신청이 들어왔어요.'
              : '모임에 새로운 참여 신청이 있어요.',
          'meetupId': meetupId,
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }
  }

  static Future<void> decide(String meetupId, String applicantUid,
      {required bool approve}) async {
    if (!enabled) throw StateError('아직 참여 신청을 받을 수 없어요.');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('로그인 상태를 확인해 주세요.');
    final db = FirebaseFirestore.instance;
    final meetup = db.collection('meetups').doc(meetupId);
    final request = meetup.collection('applications').doc(applicantUid);
    String meetupTitle = '';
    String joinedNick = '';
    await db.runTransaction((tx) async {
      final meeting = await tx.get(meetup);
      final application = await tx.get(request);
      final data = meeting.data();
      if (data == null || hostUid(data) != user.uid) {
        throw StateError('모임장만 신청을 처리할 수 있어요.');
      }
      meetupTitle = (data['title'] ?? '').toString();
      if (application.data()?['status'] != 'pending') {
        throw StateError('이미 처리된 신청이에요.');
      }
      if (approve) {
        if (MeetupMemberHelper.isClosed(data)) throw StateError('마감된 모임이에요.');
        final appData = application.data() ?? const <String, dynamic>{};
        final seats = (appData['partySize'] as num?)?.toInt() ?? 1;
        final next = attendance(data) + seats;
        if (capacity(data) <= 0 || next > capacity(data)) {
          throw StateError('모임 정원을 초과해 승인할 수 없어요.');
        }
        final applicantNick = (appData['nickname'] ?? '새 멤버').toString().trim();
        final applicantAvatar = (appData['avatarUrl'] ?? '').toString().trim();
        joinedNick = applicantNick;
        final rawMembers = data['members'];
        final updates = <String, dynamic>{
          'occupiedSeats': next,
          'participantIds': FieldValue.arrayUnion([applicantUid]),
          if (applicantNick.isNotEmpty)
            'memberNames': FieldValue.arrayUnion([applicantNick]),
          if (applicantAvatar.isNotEmpty)
            'memberAvatars': FieldValue.arrayUnion([applicantAvatar]),
        };
        if (rawMembers is List) {
          updates['members'] = FieldValue.arrayUnion([applicantUid]);
        } else {
          updates['members'] = '$next/${capacity(data)}';
        }
        tx.update(meetup, updates);
        tx.set(db.collection('chatRooms').doc(meetupId), {
          'id': meetupId,
          'meetupId': meetupId,
          'title': (data['title'] ?? '').toString(),
          'location': (data['location'] ?? '').toString(),
          'date': (data['date'] ?? '').toString(),
          'hostUid': user.uid,
          'isGroup': true,
          'members': next,
          'lastMessage': '🎉 $applicantNick님이 모임장 승인으로 단톡방에 합류했어요!',
          'lastMessageTime': '방금',
          'time': '방금',
          'participants': FieldValue.arrayUnion([user.uid, applicantUid]),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      tx.update(request, {
        'status': approve ? 'approved' : 'rejected',
        'reviewedAt': FieldValue.serverTimestamp()
      });
    });

    if (approve && joinedNick.isNotEmpty) {
      // 방 문서와 참여자 목록이 저장된 뒤에 쓴다(규칙이 참여자만 메시지를 만들게 한다).
      // 실패해도 승인은 이미 끝났으므로 막지 않고 로그만 남긴다.
      try {
        await db
            .collection('chatRooms')
            .doc(meetupId)
            .collection('messages')
            .doc(joinNoticeId(applicantUid))
            .set({
          ...joinNoticeData(joinedNick, user.uid),
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        debugPrint('[MeetupApplicationService] 합류 안내 메시지 저장 실패: $e');
      }
    }

    if (applicantUid.isNotEmpty) {
      try {
        await db.collection('notifications').add({
          'userId': applicantUid,
          'type': 'meetup_decision',
          'title': approve ? '모임 신청이 승인됐어요' : '모임 신청이 처리되었어요',
          'body': approve
              ? (meetupTitle.isNotEmpty
                  ? '[$meetupTitle] 모임 참여가 승인되었어요! 채팅방을 확인해 보세요.'
                  : '모임 참여가 승인되었어요!')
              : (meetupTitle.isNotEmpty
                  ? '[$meetupTitle] 모임 참여 신청이 아쉽게도 승인되지 않았어요.'
                  : '신청이 승인되지 않았어요.'),
          'meetupId': meetupId,
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }
  }
}
