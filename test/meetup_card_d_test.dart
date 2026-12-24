import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';

// 시안 D 날짜 칸·장소 줄 만들기(2026-12-01)
void main() {
  final now = DateTime(2026, 12, 1); // 화요일

  test('"12월 5일(토) 오후 5시" → 토 / 5 / 오후 5시', () {
    final r = OomuMeetupCard.parseDateLabel('12월 5일(토) 오후 5시', now)!;
    expect([r.weekday, r.day, r.time], ['토', 5, '오후 5시']);
  });

  test('"이번주 토요일 오후 2시" → 이번 주 토요일(12/5)', () {
    final r = OomuMeetupCard.parseDateLabel('이번주 토요일 오후 2시', now)!;
    expect([r.weekday, r.day, r.time], ['토', 5, '오후 2시']);
  });

  test('"오늘 저녁 8시" → 화 / 1', () {
    final r = OomuMeetupCard.parseDateLabel('오늘 저녁 8시', now)!;
    expect([r.weekday, r.day, r.time], ['화', 1, '저녁 8시']);
  });

  test('날짜를 알 수 없으면 null(원래 글자 그대로 보임)', () {
    expect(OomuMeetupCard.parseDateLabel('추후 공지', now), isNull);
    expect(OomuMeetupCard.parseDateLabel('', now), isNull);
  });

  test('장소 줄: 동이면 앞에 붙이고, 도로명이면 장소만', () {
    expect(OomuMeetupCard.shortPlace('빵그읏 (전남 여수시 화장동)'), '화장동 빵그읏');
    expect(OomuMeetupCard.shortPlace('홍대입구역 9번 출구 (서울 마포구 양화로)'), '홍대입구역 9번 출구');
    expect(OomuMeetupCard.shortPlace('선소1공원'), '선소1공원');
  });
}
