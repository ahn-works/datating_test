import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/trend_sheet_groups.dart';
import 'package:oomu_app/widgets/trend_event_sheet_list.dart';

// #124 검수 FAIL 반영 — 날짜로 못 읽는 기간 글자, 끝 연도 없는 기간, 읽기 실패.
void main() {
  final now = DateTime(2026, 12, 22);
  Map<String, dynamic> event(String period) =>
      {'title': '행사', 'period': period};

  test('날짜를 못 읽으면 원래 기간 글자를 그대로 보여준다', () {
    for (final period in ['토요일 17:00', '상시 운영', '절찬 상영 중']) {
      final group = groupTrendEvents([event(period)], now).single;
      expect(group.title, kTrendGroupUnknown);
      expect(group.entries.single.dateLabel, period);
    }
  });

  test('끝 연도가 없는 기간은 시작 연도로 읽고 진행 중이면 남긴다', () {
    final group = groupTrendEvents([event('2026.12.20~12.31')], now).single;
    expect(group.title, kTrendGroupOngoing);
    expect(group.entries.single.dateLabel, '12.20(일)~12.31(목)');
  });

  test('해를 넘기는 끝 날짜는 다음 해로 읽는다', () {
    final dates = TrendDates.parse('2026.12.20~1.5');
    expect(dates.end, DateTime(2027, 1, 5));
  });

  test('끝이 열린 기간은 시작이 지났으면 진행 중이다', () {
    final group = groupTrendEvents([event('2026.10.01~')], now).single;
    expect(group.title, kTrendGroupOngoing);
    expect(group.entries.single.dateLabel, '10.1(목)~');
  });

  test('물결표 앞에 점이 있거나 끝이 월·일 글자여도 읽는다', () {
    for (final period in [
      '2026.12.01.~12.31.',
      '2026. 12. 1. ~ 12. 31.',
      '2026.12.01~12월 31일',
    ]) {
      expect(TrendDates.parse(period).end, DateTime(2026, 12, 31),
          reason: period);
    }
    expect(TrendDates.parse('2026.10.01.~').openEnded, isTrue);
  });

  test('끊긴 상태의 빈 캐시는 행사 없음이 아니라 읽기 실패다', () {
    expect(isFailedEmptyRead(empty: true, fromCache: true), isTrue);
    expect(isFailedEmptyRead(empty: true, fromCache: false), isFalse);
    expect(isFailedEmptyRead(empty: false, fromCache: true), isFalse);
  });

  testWidgets('읽기 실패는 빈 목록과 다른 문구와 다시 시도 버튼을 보여준다', (tester) async {
    var retried = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TrendSheetMessage(
            loading: false, failed: true, onRetry: () => retried++),
      ),
    ));
    expect(find.text('행사를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('지금 볼 수 있는 행사가 없어요'), findsNothing);
    await tester.tap(find.text('다시 시도'));
    expect(retried, 1);
  });

  test('시간 범위의 물결표는 열린 기간이 아니다', () {
    expect(groupTrendEvents([event('2026.12.10 14:00~17:00')], now), isEmpty);
  });

  test('끝 날짜만 일(day)로 적은 기간을 읽는다', () {
    expect(groupTrendEvents([event('2026.12.01~15')], now), isEmpty);
    expect(TrendDates.parse('2026.12.01~15').end, DateTime(2026, 12, 15));
  });

  test("'~날짜' 는 끝 날짜다", () {
    expect(groupTrendEvents([event('~2026.12.01')], now), isEmpty);
    final group = groupTrendEvents([event('~2027.03.01')], now).single;
    expect(group.title, kTrendGroupOngoing);
    expect(group.entries.single.dateLabel, '~3.1(월)');
  });

  testWidgets('읽기 실패 뒤 다시 시도하면 예외 없이 목록을 불러온다', (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TrendSheetLoader(
          load: () async {
            calls++;
            if (calls == 1) throw StateError('읽기 실패');
            return [
              {'title': '다시 불러온 행사'}
            ];
          },
          builder: (context, snapshot, retry) => snapshot.hasData
              ? Text(snapshot.data!.single['title'] as String)
              : TrendSheetMessage(
                  loading: snapshot.connectionState != ConnectionState.done,
                  failed: snapshot.hasError,
                  onRetry: retry),
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('다시 불러온 행사'), findsOneWidget);
    expect(calls, 2);
  });
}
