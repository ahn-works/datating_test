import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_sheet.dart';
import 'package:oomu_app/widgets/place_search_map_modal.dart';

/// #267: 긴 바텀시트가 폰 상단의 시계·와이파이·배터리 줄까지 올라가 겹치던 것.
void main() {
  const statusBar = 48.0;

  Future<BuildContext> pumpPhone(WidgetTester tester,
      {double keyboard = 0, double width = 390}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    tester.view.padding = const FakeViewPadding(top: statusBar);
    tester.view.viewPadding = const FakeViewPadding(top: statusBar);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox.expand();
    }))));
    return context;
  }

  testWidgets('공통 시트는 내용이 길어도 상태바 아래에서 시작한다', (tester) async {
    final context = await pumpPhone(tester);
    OomuSheet.show<void>(
      context: context,
      builder: (_) => const OomuSheet(
          scrollable: true, child: SizedBox(height: 2000, child: Text('긴 내용'))),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(OomuSheet)).dy,
        greaterThanOrEqualTo(statusBar));
  });

  testWidgets('짧은 시트의 자리와 높이는 그대로다', (tester) async {
    final context = await pumpPhone(tester);
    OomuSheet.show<void>(
      context: context,
      builder: (_) =>
          const OomuSheet(showHandle: false, child: SizedBox(height: 200)),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(OomuSheet)),
        const Rect.fromLTRB(0, 644, 390, 844));
  });

  // 폭 480: 시험용 글꼴은 한글이 넓어 머리글이 가로로 넘친다(place_search_keyboard_test 와 같은 이유).
  testWidgets('장소 검색 시트는 키보드가 올라와도 상태바를 덮지 않는다', (tester) async {
    final context = await pumpPhone(tester, keyboard: 330, width: 480);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PlaceSearchMapModal(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final header = find.descendant(
        of: find.byType(PlaceSearchMapModal), matching: find.byType(Container));
    expect(tester.getTopLeft(header.first).dy, greaterThanOrEqualTo(statusBar));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  });

  test('화면 끝까지 커질 수 있는 시트는 모두 useSafeArea 를 켠다', () {
    final missing = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final s = file.readAsStringSync();
      for (final m in RegExp(r'showModalBottomSheet(?:<[^(]*>)?\(').allMatches(s)) {
        final end = s.indexOf('builder:', m.end);
        final args = s.substring(m.end, end < 0 ? s.length : end);
        if (!args.contains('isScrollControlled:')) continue;
        if (!args.contains('useSafeArea: true')) {
          final line = '\n'.allMatches(s.substring(0, m.start)).length + 1;
          missing.add('${file.path}:$line');
        }
      }
    }
    expect(missing, isEmpty);
  });
}
