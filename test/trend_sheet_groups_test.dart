import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/trend_sheet_groups.dart';

// #124 — 홈 '우리 동네 인기 트렌드 전체' 시트의 날짜별 묶음 계산.
// 오늘 = 2026-12-22(화).
final DateTime _today = DateTime(2026, 12, 22);

Map<String, dynamic> _ev(String title, String period,
        {String location = '', String category = ''}) =>
    {
      'title': title,
      'period': period,
      'location': location,
      'category': category,
    };

void main() {
  group('날짜 읽기', () {
    test('기간 문자열에서 시작·종료일을 읽는다', () {
      final r = TrendDates.parse('2027.01.01~2027.01.02');
      expect(r.start, DateTime(2027, 1, 1));
      expect(r.end, DateTime(2027, 1, 2));
    });

    test('날짜 하나만 있으면 시작일만 있다(종료일 없음)', () {
      final r = TrendDates.parse('개봉 2026-12-16 · 절찬 상영 중');
      expect(r.start, DateTime(2026, 12, 16));
      expect(r.end, isNull);
    });

    test('날짜가 없거나 상시·일정 확인이면 날짜 없음', () {
      expect(TrendDates.parse('상시 / 일정 확인').start, isNull);
      expect(TrendDates.parse('토요일 17:00').start, isNull);
      expect(TrendDates.parse('').start, isNull);
    });
  });

  group('날짜 글자', () {
    test('하루짜리는 요일과 함께 한 번만', () {
      expect(TrendDates.label(DateTime(2027, 5, 8), DateTime(2027, 5, 8)),
          '5.8(토)');
    });
    test('이틀 이상은 시작~종료', () {
      expect(TrendDates.label(DateTime(2027, 1, 1), DateTime(2027, 1, 2)),
          '1.1(금)~1.2(토)');
    });
  });

  group('묶음', () {
    test('끝난 행사는 빠진다', () {
      final s = groupTrendEvents([
        _ev('12/17 에 끝난 축제', '2026.12.17~2026.12.17'),
        _ev('다음 공연', '2027.01.01~2027.01.02'),
      ], _today);
      final titles =
          s.expand((e) => e.entries).map((e) => e.title).toList();
      expect(titles, ['다음 공연']);
    });

    test('진행 중 → N월 → 일정 확인 필요 순서로 묶는다', () {
      final s = groupTrendEvents([
        _ev('재즈', '상시 / 일정 확인'),
        _ev('5월 공연', '2027.05.08~2027.05.08'),
        _ev('1월 공연 B', '2027.01.30~2027.01.31'),
        _ev('1월 공연 A', '2027.01.01~2027.01.02'),
        _ev('영화', '개봉 2026-12-16 · 절찬 상영 중'),
      ], _today);
      expect(s.map((e) => e.title).toList(),
          ['진행 중', '2027년 1월', '2027년 5월', '일정 확인 필요']);
      expect(s[1].entries.map((e) => e.title).toList(),
          ['1월 공연 A', '1월 공연 B']);
    });

    test('올해 안의 달은 연도 없이 N월', () {
      final s = groupTrendEvents(
          [_ev('연말 행사', '2026.12.30~2026.12.31')], _today);
      expect(s.single.title, '12월');
    });

    test('D-day: 며칠 남았는지, 진행 중은 배지 글자 없음', () {
      final s = groupTrendEvents([
        _ev('1월 공연', '2027.01.01~2027.01.02'),
        _ev('오늘 시작', '2026.12.22~2026.12.23'),
      ], _today);
      final cur = s.firstWhere((e) => e.title == '진행 중');
      expect(cur.entries.single.badge, '진행 중');
      final jan = s.firstWhere((e) => e.title == '2027년 1월');
      expect(jan.entries.single.badge, 'D-10');
    });

    test('장소가 같은 말로 두 번 찍히면 한 번만 보인다', () {
      final s = groupTrendEvents([
        _ev('콘서트', '2027.01.01~2027.01.02', location: '고척스카이돔 고척스카이돔'),
      ], _today);
      expect(s.single.entries.single.location, '고척스카이돔');
    });

    test('분류는 \'>\' 뒤 마지막 말만 쓴다', () {
      final s = groupTrendEvents([
        _ev('콘서트', '2027.01.01~2027.01.02', category: '놀줄아는 > 공연·콘서트'),
      ], _today);
      expect(s.single.entries.single.category, '공연·콘서트');
    });

    test('날짜가 하나뿐인 지난 행사는 끝난 것으로 보고 뺀다(영화 상영 중만 남김)', () {
      final s = groupTrendEvents([
        _ev('지난 하루 행사', '2026-12-10'),
        _ev('상영 중 영화', '개봉 2026-12-10 · 절찬 상영 중'),
      ], _today);
      final titles = s.expand((e) => e.entries).map((e) => e.title).toList();
      expect(titles, ['상영 중 영화']);
    });

    test('항목이 없으면 빈 목록', () {
      expect(groupTrendEvents(const [], _today), isEmpty);
    });
  });
}
