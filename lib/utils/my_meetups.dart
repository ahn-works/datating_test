import 'package:flutter/foundation.dart';

import 'meetup_member_helper.dart';
import 'meetup_schedule.dart';

/// '내 모임 > 참여 예정'의 두 묶음(#153 A안). 다가오는 모임은 가까운 날짜부터,
/// 지난 모임은 최근 것부터. 일시가 없는 모임(일정 협의)은 다가오는 쪽 맨 뒤에 둔다.
({List<Map<String, dynamic>> upcoming, List<Map<String, dynamic>> past})
    splitMyMeetups(Iterable<Map<String, dynamic>> meetups, {DateTime? now}) {
  final at = now ?? MeetupSchedule.kstNow();
  final upcoming = <(DateTime?, Map<String, dynamic>)>[];
  final past = <(DateTime, Map<String, dynamic>)>[];
  for (final m in meetups) {
    final start = MeetupSchedule.startOf(m);
    if (start != null && start.isBefore(at)) {
      past.add((start, m));
    } else {
      upcoming.add((start, m));
    }
  }
  final undated = upcoming.where((e) => e.$1 == null).toList();
  final dated = upcoming.where((e) => e.$1 != null).toList()
    ..sort((a, b) => a.$1!.compareTo(b.$1!));
  past.sort((a, b) => b.$1.compareTo(a.$1));
  return (
    upcoming: [for (final e in dated.followedBy(undated)) e.$2],
    past: [for (final e in past) e.$2],
  );
}

/// 내가 신청하고 기다리는 중일 수 있는 모임: 남이 열었고, 아직 안 지났고, 내가 멤버가 아닌 것.
List<Map<String, dynamic>> pendingCandidates(
        Iterable<Map<String, dynamic>> meetups,
        {required String uid,
        String nick = '',
        DateTime? now}) =>
    [
      for (final m in meetups)
        if ((m['hostUid'] ?? m['hostId'] ?? '').toString().isNotEmpty &&
            !MeetupMemberHelper.isHostedByMe(m, uid: uid, nick: nick) &&
            !MeetupMemberHelper.isGuestMember(m, uid: uid, nick: nick) &&
            !MeetupSchedule.isPast(m, now: now))
          m
    ];

/// [ids] 가운데 내 신청이 승인 대기인 모임. 보안 규칙이 '내 신청 한 건 읽기'만 허용해
/// 모임마다 한 번씩 읽는다. 읽기 수가 다가오는 모임 수만큼 늘어나므로, 모임이 수백 개가
/// 되면 규칙에 신청 묶음 조회를 열어 한 번에 읽는 쪽으로 바꿔야 한다.
Future<Set<String>> findPending(
    Iterable<String> ids, Future<String?> Function(String id) statusOf) async {
  final found = await Future.wait(ids.map((id) async {
    try {
      // 응답이 없는 한 건 때문에 목록 전체가 로딩에 멈추지 않게 한다.
      final status = await statusOf(id).timeout(const Duration(seconds: 8));
      return status == 'pending' ? id : null;
    } catch (e) {
      debugPrint('[my_meetups] 신청 상태 읽기 실패($id): $e');
      return null;
    }
  }));
  return found.nonNulls.toSet();
}
