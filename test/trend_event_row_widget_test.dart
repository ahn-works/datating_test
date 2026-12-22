import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/trend_sheet_groups.dart';
import 'package:oomu_app/widgets/trend_event_sheet_list.dart';

// #124 — 360px 폭에서 긴 제목·장소·날짜가 넘치지 않고, 포스터가 없어도 줄이 그려진다.
void main() {
  testWidgets('좁은 화면에서도 넘침 없이 한 줄이 그려진다', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final groups = groupTrendEvents([
      {
        'title': 'Stray Kids World Tour: RUN IT SEOUL SPECIAL 아주 아주 긴 제목이 두 줄을 넘어가는 경우',
        'period': '2027.01.01~2027.01.02',
        'location': '네이버 아레나 앳 인스파이어 아주 긴 장소 이름 아주 긴 장소 이름',
        'category': '놀줄아는 > 공연·콘서트',
        'poster': '',
      },
    ], DateTime(2026, 12, 22));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          TrendGroupHeader(title: groups.first.title, first: true),
          TrendEventRow(entry: groups.first.entries.first),
        ]),
      ),
    ));

    expect(tester.takeException(), isNull);
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(find.text('공연·콘서트'), findsOneWidget);
    expect(find.text('1.1(금)~1.2(토)'), findsOneWidget);
    expect(find.text('D-10'), findsOneWidget);
  });
}
