import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';

/// #35 — 거리를 못 잰 카드의 거리 자리에 '거리 보기' 칩을 둔다(빈 칸 금지).
/// 칩을 누르면 안내 시트가 열리고(카드 본문 탭과 별개), 거리가 있으면 칩은 없다.
void main() {
  for (final list in [false, true]) {
    final name = list ? '리스트 카드' : '블록 카드';

    Widget build({
      String? infoBadge,
      String? hint,
      VoidCallback? onHint,
      VoidCallback? onTap,
    }) =>
        list
            ? OomuMeetupCard.list(
                title: '금요일 러닝',
                date: '2026-12-20 19:30',
                location: '여수 화장동',
                hostName: '호스트',
                members: '1/4',
                infoBadge: infoBadge,
                distanceHint: hint,
                onDistanceHintTap: onHint,
                onTap: onTap,
              )
            : OomuMeetupCard(
                title: '금요일 러닝',
                date: '2026-12-20 19:30',
                location: '여수 화장동',
                hostName: '호스트',
                members: '1/4',
                infoBadge: infoBadge,
                distanceHint: hint,
                onDistanceHintTap: onHint,
                onTap: onTap,
              );

    Future<void> pump(WidgetTester tester, Widget card) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SizedBox(width: 360, child: card)),
      ));
      await tester.pump();
    }

    testWidgets('$name: 거리가 없고 칩 문구·콜백이 있으면 거리 자리에 칩이 보인다', (tester) async {
      await pump(tester, build(hint: '거리 보기', onHint: () {}));
      expect(find.text('거리 보기', findRichText: true), findsOneWidget);
    });

    testWidgets('$name: 칩을 누르면 칩 콜백만 불리고 카드 본문 탭은 불리지 않는다', (tester) async {
      var hint = 0;
      var card = 0;
      await pump(
          tester,
          build(
              hint: '거리 보기', onHint: () => hint++, onTap: () => card++));
      await tester.tap(find.text('거리 보기', findRichText: true));
      await tester.pump();
      expect(hint, 1);
      expect(card, 0);
    });

    testWidgets('$name: 거리가 있으면 칩은 없다', (tester) async {
      await pump(
          tester,
          build(
              infoBadge: '120m · 도보 2분', hint: '거리 보기', onHint: () {}));
      expect(find.text('거리 보기', findRichText: true), findsNothing);
      expect(find.textContaining('120m', findRichText: true), findsOneWidget);
    });

    testWidgets('$name: 콜백이 없으면 칩을 만들지 않는다(눌러도 반응 없는 칩 금지)', (tester) async {
      await pump(tester, build(hint: '거리 보기'));
      expect(find.text('거리 보기', findRichText: true), findsNothing);
    });

    testWidgets('$name: 칩의 누르는 영역은 높이 44 이상', (tester) async {
      await pump(tester, build(hint: '거리 보기', onHint: () {}));
      final box = tester.getRect(find.byKey(const ValueKey('distance-hint-tap')));
      expect(box.height, greaterThanOrEqualTo(44));
      expect(box.width, greaterThanOrEqualTo(44));
    });

    testWidgets('$name: 칩이 없는 카드는 전과 같다(힌트 값이 없으면 안 나온다)', (tester) async {
      await pump(tester, build(infoBadge: '120m · 도보 2분'));
      expect(find.byKey(const ValueKey('distance-hint-tap')), findsNothing);
    });
  }
}
