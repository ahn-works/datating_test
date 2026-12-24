import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/meetup_schedule.dart';

// 이슈 #27: 내일(12/10) 모임이 홈 '오늘 번개'에 뜨던 문제.
// 원인: 오늘인지 글자('오늘'·'2026.12.09')로만 보는데, 개설 화면이 저장하는 글자는
// '12월 10일 오전 3시 16분' 이라 날짜 비교가 한 번도 일어나지 않았고, 대분류 이름이 '오늘 번개'라
// 태그에 '번개'가 들어 있다는 이유만으로 통과했다.
void main() {
  final now = DateTime(2026, 12, 9, 20, 0); // KST 벽시계 값
  // 한국 시각을 UTC 순간으로 만든다(기기 시간대와 무관하게 같은 결과, #57).
  DateTime kst(int y, int m, int d, [int h = 0, int mi = 0]) =>
      DateTime.utc(y, m, d, h - 9, mi);

  Map<String, dynamic> meetup({
    required DateTime? at,
    required String label,
    List<String> tags = const ['오늘 번개', '핫플', '소소하게'],
    String title = '야식 같이 먹어요',
  }) =>
      {
        'title': title,
        'date': label,
        'tags': tags,
        'category': '핫플',
        if (at != null) 'scheduledAt': Timestamp.fromDate(at),
      };

  test('폰 재현: 내일 새벽(12/10 03:16) 모임은 대분류가 번개여도 오늘 번개가 아니다', () {
    final item = meetup(at: kst(2026, 12, 10, 3, 16), label: '12월 10일 오전 3시 16분');
    expect(MeetupSchedule.isTodayLightning(item, now: now), isFalse);
  });

  test('오늘 밤(12/09 22:30) 모임은 오늘 번개다', () {
    final item = meetup(at: kst(2026, 12, 9, 22, 30), label: '12월 9일 오후 10시 30분');
    expect(MeetupSchedule.isTodayLightning(item, now: now), isTrue);
  });

  test('일정 협의(시각 없음)인 번개 태그 모임은 기존처럼 노출', () {
    final item = meetup(at: null, label: '일정 협의');
    expect(MeetupSchedule.isTodayLightning(item, now: now), isTrue);
  });

  test('일정 협의이고 번개 표시도 없으면 노출하지 않는다', () {
    final item = meetup(
        at: null, label: '일정 협의', tags: const ['카페'], title: '카페 가요');
    expect(MeetupSchedule.isTodayLightning(item, now: now), isFalse);
  });

  test('시각을 모르고 글자가 "오늘 오후 2시"면 노출(기존 동작)', () {
    final item = meetup(at: null, label: '오늘 오후 2시', tags: const ['카페'], title: '카페');
    expect(MeetupSchedule.isTodayLightning(item, now: now), isTrue);
  });
}
