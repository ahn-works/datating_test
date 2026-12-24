import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/meetup_schedule.dart';

/// #91 — 모임 열기에서 고른 시각은 '한국 시각'이다. 기기 시간대의 DateTime 을
/// 그대로 저장하면 해외 기기에서 만든 모임이 어긋난다.
/// `TZ=America/Los_Angeles flutter test` 로도 같은 결과여야 한다.
void main() {
  final picked = DateTime(2026, 12, 28, 19, 30); // 고른 값(벽시계)

  test('저장할 순간은 기기 시간대와 상관없이 KST 19:30 = UTC 10:30', () {
    final saved = MeetupSchedule.fromKstWall(picked);
    expect(saved.isUtc, isTrue);
    expect(saved, DateTime.utc(2026, 12, 28, 10, 30));
  });

  test('저장한 값을 다시 읽으면 고른 시각 그대로다', () {
    final saved = MeetupSchedule.fromKstWall(picked);
    expect(MeetupSchedule.toKstWall(saved), picked);
    expect(MeetupSchedule.startOf({'scheduledAt': saved.toIso8601String()}),
        picked);
  });

  test('날짜가 바뀌는 새벽 시각도 맞다', () {
    final dawn = DateTime(2027, 1, 1, 0, 10);
    final saved = MeetupSchedule.fromKstWall(dawn);
    expect(saved, DateTime.utc(2026, 12, 31, 15, 10));
    expect(MeetupSchedule.toKstWall(saved), dawn);
  });

  // 서머타임 전환일(LA 2027-03-14)에 걸쳐도 마감은 '하루 전 같은 시각'이다.
  test('마감은 서머타임 기기에서도 하루 전 같은 벽시계 시각', () {
    final deadline = MeetupSchedule.applicationDeadline(
        DateTime(2027, 3, 14, 19),
        now: DateTime(2027, 3, 1));
    expect(deadline, DateTime(2027, 3, 13, 19));
    expect(MeetupSchedule.fromKstWall(deadline),
        DateTime.utc(2027, 3, 13, 10));
  });
}
