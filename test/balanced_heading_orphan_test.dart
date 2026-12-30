import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/balanced_heading.dart';

/// #274: 카드 제목의 마지막 1~2글자('투어')만 둘째 줄로 떨어지던 것.
/// '&' 앞뒤를 한 덩어리로 묶은 제목에서, 첫 줄이 더 짧은 자리는 후보에서 빠져 맨 끝 자리만 남았다.
void main() {
  setUpAll(() async {
    final loader = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      final bytes =
          File('assets/fonts/Pretendard-$weight.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  Future<List<String>> linesOf(
      WidgetTester tester, String title, double width, double fontSize) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: BalancedHeading(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    height: 1.3)),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.byType(BalancedHeading), matching: find.byType(RichText)));
    final text = paragraph.text.toPlainText();
    final tops = <double, List<int>>{};
    for (var i = 0; i < text.length; i++) {
      final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1));
      if (boxes.isEmpty || text[i].trim().isEmpty) continue;
      tops.putIfAbsent(boxes.first.top.roundToDouble(), () => []).add(i);
    }
    return [
      for (final line in tops.values) text.substring(line.first, line.last + 1)
    ];
  }

  const titles = [
    '연남동 감성 카페에서 소금빵 & 드립커피 투어',
    '여수 화장동 수제 소금빵 & 바다뷰 카페 투어',
  ];

  for (final title in titles) {
    for (final fontSize in [15.0, 16.0, 17.0]) {
      testWidgets('"$title" 글자 $fontSize: 둘째 줄에 1~2글자만 남지 않는다',
          (tester) async {
        final bad = <String>[];
        for (var width = 190.0; width <= 300; width += 2) {
          final lines = await linesOf(tester, title, width, fontSize);
          if (lines.length == 2 && lines.last.length <= 2) {
            bad.add('$width: ${lines.join(' / ')}');
          }
          for (final line in lines) {
            expect(line.startsWith('&'), isFalse, reason: '$width: $lines');
          }
        }
        expect(bad, isEmpty);
      });
    }
  }

  testWidgets('외톨이가 없던 제목의 줄바꿈은 그대로다', (tester) async {
    expect(await linesOf(tester, '주말 아침 한강 러닝 같이 해요', 150, 16),
        ['주말 아침 한강', '러닝 같이 해요']);
  });
}
