import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/balanced_heading.dart';

/// 12/14 실측 회귀: 상세 제목이 360px 폰에서 "코인노래 / 방", "숙성고 / 기" 처럼 어절 중간에서 끊겼다.
/// 테스트 기본 글꼴(Ahem)은 글자 폭이 같아 이 문제가 재현되지 않으므로, 앱이 쓰는 Pretendard 로 확인한다.
void main() {
  const style = TextStyle(
      fontSize: 22, fontWeight: FontWeight.w700, height: 1.35, fontFamily: 'Pretendard');
  // (제목, 시험할 폭). 첫 제목은 "코인노래방 & 보드게임" 한 덩어리(195px)가 있어서, 폭 330 미만에서는
  // 줄 끝에 "코" 한 글자가 들어갈 자리가 남아 폭만으로는 어절 중간 끊김을 막을 수 없다(한글은 글자 사이에서도 줄이 바뀜).
  // 그 경우는 글자를 바꾸지 않는다는 기존 약속(oomu_08 [9])과 부딪혀 여기서는 다루지 않는다.
  const cases = <(String, List<double>)>[
    ('퇴근 후 신길동 코인노래방 & 보드게임 스트레스 탈출 팟', [340.0, 394.0]),
    ('신길역 퇴근 후 로컬 숙성고기 & 시원한 하이볼 번개', [296.0, 320.0, 328.0, 394.0]),
  ];

  testWidgets('상세 제목은 줄이 바뀌는 자리가 띄어쓰기뿐이다(실제 글꼴)', (tester) async {
    final loader = FontLoader('Pretendard')
      ..addFont(Future.value(ByteData.view(
          File('assets/fonts/Pretendard-Bold.otf').readAsBytesSync().buffer)));
    await loader.load();
    // 글꼴 로드 알림(fontsChange)이 비동기로 오므로, 받아서 처리한 뒤에 시작한다.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 50));

    for (final (title, widths) in cases) {
      for (final w in widths) {
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                        width: w, child: BalancedHeading(title, style: style))))));
        await tester.pump();
        final paragraph = tester.renderObject<RenderParagraph>(find
            .descendant(
                of: find.byType(BalancedHeading), matching: find.byType(RichText))
            .first);
        final shown = paragraph.text.toPlainText();
        // 글자는 그대로: 줄바꿈 문자와 비분리 공백을 빼면 원문과 같다.
        String squash(String v) => v.replaceAll(RegExp(r'[\s ]+'), '');
        expect(squash(shown), squash(title), reason: '글자가 바뀌면 안 된다');
        // 줄이 바뀌는 자리 바로 앞 글자는 띄어쓰기여야 한다.
        for (var i = 1; i < shown.length; i++) {
          final a = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: i - 1, extentOffset: i));
          final b = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: i, extentOffset: i + 1));
          if (a.isEmpty || b.isEmpty || b.first.top <= a.first.top) continue;
          final before = shown[i - 1];
          expect(before == ' ' || before == '\n' || before == ' ', isTrue,
              reason: 'w=$w "$title" 의 $i번째 글자 앞에서 어절이 끊김: '
                  '"${shown.substring(0, i)}" | "${shown.substring(i)}"');
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
