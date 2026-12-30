import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/unplaced_meetups_header.dart';

/// #168 — 지도에 못 찍는 모임 구역의 머리글.
void main() {
  Future<void> pump(WidgetTester tester, int n) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: UnplacedMeetupsHeader(count: n))),
      );

  testWidgets('제목에 개수가 들어가고 반경과 상관없다는 설명이 있다', (tester) async {
    await pump(tester, 2);
    expect(find.text('위치가 정해지지 않은 모임 (2)'), findsOneWidget);
    expect(find.textContaining('반경과 상관없이'), findsOneWidget);
    expect(find.textContaining('지도에는'), findsOneWidget);
  });

  testWidgets('개수가 바뀌면 제목도 바뀐다', (tester) async {
    await pump(tester, 7);
    expect(find.text('위치가 정해지지 않은 모임 (7)'), findsOneWidget);
  });
}
