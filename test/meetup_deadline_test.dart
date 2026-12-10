import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/meetup_member_helper.dart';
import 'package:oomu_app/utils/meetup_schedule.dart';

// 이슈 #25: 24시간 안 모임이 열자마자 "마감"으로 보이던 문제 (마감 = 일시 -1일 이었다)
void main() {
  final now = DateTime(2026, 12, 9, 20, 0);

  test('일시가 2일 이상 뒤면 기존처럼 하루 전이 마감', () {
    final start = DateTime(2026, 12, 12, 19, 0);
    expect(MeetupSchedule.applicationDeadline(start, now: now),
        DateTime(2026, 12, 11, 19, 0));
  });

  test('일시가 24시간 안이면 하루 전이 이미 지났으므로 일시 자체가 마감', () {
    final start = DateTime(2026, 12, 10, 3, 16);
    expect(MeetupSchedule.applicationDeadline(start, now: now), start);
  });

  test('일정 협의(일시 없음)면 지금부터 6일 뒤(기존 7일 - 1일과 같음)', () {
    expect(MeetupSchedule.applicationDeadline(null, now: now),
        DateTime(2026, 12, 15, 20, 0));
  });

  test('폰 재현: 3시간 뒤 모임을 열어도 열자마자 마감으로 판정되지 않는다', () {
    final real = DateTime.now();
    final start = real.add(const Duration(hours: 3));
    final deadline = MeetupSchedule.applicationDeadline(start, now: real);
    final data = {
      'maxMembers': 4,
      'members': ['host'],
      'closedByHost': false,
      'status': 'open',
      'scheduledAt': start.toUtc().toIso8601String(),
      'deadline': deadline.toUtc().toIso8601String(),
    };
    expect(MeetupMemberHelper.isClosed(data), isFalse);
  });

  test('일시가 지나면 마감(기존 동작 유지)', () {
    final real = DateTime.now();
    final start = real.subtract(const Duration(hours: 1));
    final data = {
      'maxMembers': 4,
      'members': ['host'],
      'scheduledAt': start.toUtc().toIso8601String(),
      'deadline': start.toUtc().toIso8601String(),
    };
    expect(MeetupMemberHelper.isClosed(data), isTrue);
  });
}
