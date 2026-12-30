import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../utils/global_data.dart';
import '../utils/meetup_member_helper.dart';

/// 신청자가 스스로 빠진 결과(#258). 승인 전이면 신청 취소, 승인 뒤면 모임 나가기.
enum MeetupWithdrawKind { cancelledRequest, leftMeetup }

/// Persisted requests only. Permission denial is surfaced; there is no simulated
/// approval or local-success fallback. Server rules must enforce the same roles.
class MeetupApplicationService {
  // Can be switched off for a maintenance build.
  static const enabled = bool.fromEnvironment('OOMU_ENABLE_APPLICATIONS', defaultValue: true);
  /// 신청자가 모임장에게 보낸 신청 알림의 문서 번호(#258). 신청자가 취소·탈퇴할 때
  /// 이 번호로 자기 알림만 지운다(규칙: notifId == 'req_모임_내uid').
  static String requestNoticeId(String meetupId, String applicantUid) =>
      'req_${meetupId}_$applicantUid';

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
        await db
            .collection('notifications')
            .doc(requestNoticeId(meetupId, user.uid))
            .set({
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
      } catch (e) {
        debugPrint('[MeetupApplicationService] 신청 알림 저장 실패: $e');
      }
    }
  }

  /// 신청자 본인이 스스로 빠진다(#258). 승인 전이면 신청을 취소하고, 승인 뒤면 모임에서 나간다.
  /// 같은 동작 하나로 처리하고, 어느 쪽이었는지를 돌려준다.
  /// 모임 문서·채팅방·신청서는 한 거래로 함께 바꾸고, 모임장에게 갔던 신청 알림은 거래 뒤에 지운다.
  static Future<MeetupWithdrawKind> withdraw(String meetupId) async {
    if (!enabled) throw StateError('아직 참여 신청을 받을 수 없어요.');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('로그인 상태를 확인해 주세요.');
    final uid = user.uid;
    final db = FirebaseFirestore.instance;
    final meetup = db.collection('meetups').doc(meetupId);
    final request = meetup.collection('applications').doc(uid);
    final chatRoom = db.collection('chatRooms').doc(meetupId);
    MeetupWithdrawKind? kind;
    await db.runTransaction((tx) async {
      // 거래 안에서는 읽기를 모두 끝낸 뒤에 쓴다.
      final application = await tx.get(request);
      final appData = application.data();
      final status = appData?['status'];
      if (status == 'pending') {
        tx.delete(request);
        kind = MeetupWithdrawKind.cancelledRequest;
        return;
      }
      if (status == 'rejected') throw StateError('이미 거절된 신청이라 취소할 수 없어요.');
      if (status != 'approved') throw StateError('취소할 신청이 없어요. 화면을 새로 열어 주세요.');

      final meeting = await tx.get(meetup);
      final room = await tx.get(chatRoom);
      final data = meeting.data();
      if (data == null) throw StateError('모임 정보를 찾을 수 없어요. 화면을 새로 열어 주세요.');
      final seats = (appData?['partySize'] as num?)?.toInt() ?? 1;
      final rawSeats = data['occupiedSeats'];
      if (rawSeats is! int || rawSeats < seats) {
        throw StateError('모임 인원 정보를 확인할 수 없어 나가기를 멈췄어요. 모임장에게 문의해 주세요.');
      }
      final next = rawSeats - seats;
      final updates = <String, dynamic>{
        'occupiedSeats': next,
        'participantIds': FieldValue.arrayRemove([uid]),
      };
      final rawMembers = data['members'];
      if (rawMembers is List) {
        updates['members'] = FieldValue.arrayRemove([uid]);
      } else if (rawMembers is String && rawMembers.split('/').length == 2) {
        updates['members'] = '$next/${rawMembers.split('/')[1]}';
      }
      // 이름·사진은 같은 값이 다른 사람에게도 있을 수 있어, 내 것 하나(처음 만나는 것)만 뺀다.
      List<dynamic>? withoutOne(dynamic list, String value) {
        if (list is! List || value.isEmpty) return null;
        final copy = List<dynamic>.of(list);
        return copy.remove(value) ? copy : null;
      }

      final names = withoutOne(
          data['memberNames'], (appData?['nickname'] ?? '').toString().trim());
      if (names != null) updates['memberNames'] = names;
      final avatars = withoutOne(
          data['memberAvatars'], (appData?['avatarUrl'] ?? '').toString().trim());
      if (avatars != null) updates['memberAvatars'] = avatars;

      tx.update(meetup, updates);
      final roomParticipants = room.data()?['participants'];
      if (room.exists && roomParticipants is List && roomParticipants.contains(uid)) {
        tx.update(chatRoom, {
          'participants': FieldValue.arrayRemove([uid]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.delete(request);
      kind = MeetupWithdrawKind.leftMeetup;
    });

    // 모임장 쪽에 남은 신청 알림 정리. 예전 방식(무작위 번호)으로 만든 알림은 번호를 몰라 못 지운다.
    // 정리에 실패해도 취소·탈퇴는 이미 끝났으므로 막지 않는다.
    try {
      await db
          .collection('notifications')
          .doc(requestNoticeId(meetupId, uid))
          .delete();
    } catch (e) {
      debugPrint('[MeetupApplicationService] 신청 알림 정리 실패: $e');
    }
    return kind ?? MeetupWithdrawKind.cancelledRequest;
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
