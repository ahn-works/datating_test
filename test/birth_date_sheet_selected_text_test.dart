import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';
import 'package:oomu_app/widgets/birth_date_sheet.dart';

// #122 회귀: 생년월일 휠에서 가운데(선택된) 줄의 글자가 띠(selectionOverlay)에 덮여 안 보였다.
// 시험용 글꼴은 글자가 네모 덩어리로 그려지므로, 글자 한가운데 픽셀이
// 띠 색(surfaceMuted)이면 가려진 것이고 글자 색(textPrimary)이면 보이는 것이다.
void main() {
  testWidgets('가운데 선택 줄의 글자는 띠에 가려지지 않고 보인다', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: TextButton(
              onPressed: () => showBirthDateSheet(
                ctx,
                initial: DateTime(1999, 2, 13),
                today: DateTime(2026, 12, 22),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    // 가운데 줄 = 고른 값 '1999년'. 이 글자 한가운데 픽셀을 읽는다.
    final yearText = find.text('1999년');
    expect(yearText, findsOneWidget);
    final textBox = tester.getRect(yearText);

    // 시트가 그려지는 가장 가까운 RepaintBoundary 를 찾아 그림으로 뜬다.
    RenderObject node = tester.renderObject(yearText);
    while (node is! RenderRepaintBoundary) {
      node = node.parent!;
    }
    final boundary = node;
    final boundaryOrigin = boundary.localToGlobal(Offset.zero);

    final Color? pixel = await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 1);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final local = textBox.center - boundaryOrigin;
      final x = local.dx.round().clamp(0, image.width - 1);
      final y = local.dy.round().clamp(0, image.height - 1);
      final i = (y * image.width + x) * 4;
      final b = data!.buffer.asUint8List();
      return Color.fromARGB(b[i + 3], b[i], b[i + 1], b[i + 2]);
    });

    expect(pixel, isNotNull);
    expect(pixel, isNot(OomuTokens.surfaceMuted),
        reason: '글자 자리가 띠 색 그대로면 띠가 글자를 덮고 있다');
    expect(pixel, OomuTokens.textPrimary,
        reason: '가운데 줄 글자는 글자 색으로 보여야 한다');
  });
}
