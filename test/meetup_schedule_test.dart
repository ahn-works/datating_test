import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';
import 'package:oomu_app/utils/meetup_member_helper.dart';
import 'package:oomu_app/utils/meetup_schedule.dart';

// 체크리스트 82번(2026-12-01): 모임 일정 단일 기준 = scheduledAt, 없으면 날짜 글자
void main() {
  pastScheduleTests();
  test('scheduledAt 이 있으면 그 값을 쓴다(글자보다 우선)', () {
    // 한국 시각 17:00 = UTC 08:00. 기기 시간대와 무관하게 17시로 읽어야 한다(#57).
    final at = DateTime.utc(2026, 12, 5, 8);
    final data = {'date': '이번주 일요일 오전 9시', 'scheduledAt': Timestamp.fromDate(at)};
    expect(MeetupSchedule.startOf(data), DateTime(2026, 12, 5, 17));
  });

  test('정확한 날짜 글자: 12월 3일(목) 오후 7시 30분 → 19:30', () {
    final d = MeetupSchedule.parseLabel('12월 3일(목) 오후 7시 30분',
        anchor: DateTime(2026, 12, 1));
    expect(d, DateTime(2026, 12, 3, 19, 30));
  });

  test('낮 12시 30분 / 오전 11시 / 저녁 8시반', () {
    final a = DateTime(2026, 12, 1);
    expect(MeetupSchedule.parseLabel('12월 5일(토) 낮 12시 30분', anchor: a),
        DateTime(2026, 12, 5, 12, 30));
    expect(MeetupSchedule.parseLabel('12월 6일(일) 오전 11시', anchor: a),
        DateTime(2026, 12, 6, 11));
    expect(MeetupSchedule.parseLabel('12월 6일 저녁 8시반', anchor: a),
        DateTime(2026, 12, 6, 20, 30));
  });

  test('12월에 만든 "1월 3일" 모임은 다음 해', () {
    expect(MeetupSchedule.parseLabel('1월 3일 오후 2시', anchor: DateTime(2026, 12, 20)),
        DateTime(2027, 1, 3, 14));
  });

  test('상대 날짜는 글을 올린 날(createdAt) 기준, 올린 날 모르면 계산 안 함', () {
    // 2026-11-24(화)에 올린 '이번 주 토요일 오후 5시' → 11/28 17:00 → 12/1 기준 지난 모임
    final data = {
      'date': '이번 주 토요일 오후 5시',
      'createdAt': Timestamp.fromDate(DateTime(2026, 11, 24, 11)),
    };
    expect(MeetupSchedule.startOf(data), DateTime(2026, 11, 28, 17));
    expect(MeetupSchedule.isPast(data, now: DateTime(2026, 12, 1)), isTrue);
    expect(MeetupSchedule.startOf({'date': '오늘 저녁 8시'}), isNull);
    expect(MeetupSchedule.isPast({'date': '오늘 저녁 8시'}), isFalse);
  });

  test('날짜를 알 수 없으면 null', () {
    expect(MeetupSchedule.parseLabel('일정 협의'), isNull);
    expect(MeetupSchedule.parseLabel(''), isNull);
    expect(MeetupSchedule.startOf(null), isNull);
  });

  test('formatLabel: 12월 5일(토) 오후 2시 / 오후 7시 30분 / 오전 12시', () {
    expect(MeetupSchedule.formatLabel(DateTime(2026, 12, 5, 14)), '12월 5일(토) 오후 2시');
    expect(MeetupSchedule.formatLabel(DateTime(2026, 12, 4, 19, 30)),
        '12월 4일(금) 오후 7시 30분');
    expect(MeetupSchedule.formatLabel(DateTime(2026, 12, 6, 0)), '12월 6일(일) 오전 12시');
  });

  test('지난 모임은 마감(모집 마감 + 사유), 앞으로 모임은 모집 중', () {
    final past = {
      'members': ['a'],
      'maxMembers': 4,
      'scheduledAt': Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 1))),
    };
    final future = {
      'members': ['a'],
      'maxMembers': 4,
      'scheduledAt': Timestamp.fromDate(DateTime.now().add(const Duration(days: 2))),
    };
    expect(MeetupMemberHelper.isClosed(past), isTrue);
    expect(MeetupMemberHelper.closeReason(past), '모임 시간이 지났어요');
    expect(MeetupMemberHelper.calcRemainingSeats(past), '모집 마감');
    expect(MeetupMemberHelper.isClosed(future), isFalse);
    expect(MeetupMemberHelper.closeReason(future), isNull);
  });

  test('카드 날짜 칸: 시작 시각에서 만들기(토 / 5 / 오후 5시)', () {
    final r = OomuMeetupCard.partsFromDateTime(DateTime(2026, 12, 5, 17));
    expect([r.weekday, r.day, r.time], ['토', 5, '오후 5시']);
    final r2 = OomuMeetupCard.partsFromDateTime(DateTime(2026, 12, 3, 19, 30));
    expect([r2.weekday, r2.day, r2.time], ['목', 3, '오후 7시 30분']);
  });
  kstWallTests();
}

// #57: 기기 시간대와 상관없이 홈 카드와 상세가 같은 한국 시각을 보여야 한다.
void kstWallTests() {
  group('KST 벽시계(#57)', () {
    test('UTC 11:00 은 KST 20:00 (시간대 무관)', () {
      final w = MeetupSchedule.toKstWall(DateTime.utc(2026, 12, 20, 11));
      expect((w.year, w.month, w.day, w.hour, w.minute), (2026, 12, 20, 20, 0));
    });
    test('날짜 경계: UTC 14:59:59 는 KST 23:59:59, 15:00 은 다음 날 00:00', () {
      final a = MeetupSchedule.toKstWall(DateTime.utc(2026, 12, 20, 14, 59, 59));
      expect((a.day, a.hour, a.minute), (20, 23, 59));
      final b = MeetupSchedule.toKstWall(DateTime.utc(2026, 12, 20, 15));
      expect((b.day, b.hour), (21, 0));
    });
    test('startOf: scheduledAt(UTC) → 오후 8시로 읽는다', () {
      final start = MeetupSchedule.startOf(
          {'scheduledAt': DateTime.utc(2026, 12, 20, 11).toIso8601String()});
      expect(start, isNotNull);
      expect(MeetupSchedule.formatLabel(start!), '12월 20일(일) 오후 8시');
    });
    test('isPast 는 KST 기준: KST 20:00 모임은 같은 날 KST 21:00 에 지난 것', () {
      final data = {'scheduledAt': DateTime.utc(2026, 12, 20, 11).toIso8601String()};
      expect(MeetupSchedule.isPast(data, now: DateTime(2026, 12, 20, 21)), isTrue);
      expect(MeetupSchedule.isPast(data, now: DateTime(2026, 12, 20, 19)), isFalse);
    });
  });
}


void pastScheduleTests() {
  group('MeetupSchedule.isBeforeNow (OA2 과거 시각)', () {
    final now = DateTime(2026, 12, 15, 15, 30);
    test('오늘 이미 지난 시각은 과거', () {
      expect(MeetupSchedule.isBeforeNow(DateTime(2026, 12, 15), 9, 0, now: now), isTrue);
      expect(MeetupSchedule.isBeforeNow(DateTime(2026, 12, 15), 15, 29, now: now), isTrue);
    });
    test('지금 분과 이후는 허용', () {
      expect(MeetupSchedule.isBeforeNow(DateTime(2026, 12, 15), 15, 30, now: now), isFalse);
      expect(MeetupSchedule.isBeforeNow(DateTime(2026, 12, 15), 19, 0, now: now), isFalse);
    });
    test('내일 새벽은 과거가 아니고 어제는 과거', () {
      expect(MeetupSchedule.isBeforeNow(DateTime(2026, 12, 16), 1, 0, now: now), isFalse);
      expect(MeetupSchedule.isBeforeNow(DateTime(2026, 12, 14), 23, 59, now: now), isTrue);
    });
  });
}
