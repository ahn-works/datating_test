import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_sheet.dart';

// #188: 확인 창에서 제목 아래 선과 본문이 붙어 보였다(대표님 12/25 선택: 선은 두고 16px 띄우기).
void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('확인 창은 선과 본문 사이를 16px 띄운다 (글자 $scale배)', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        builder: (_, child) => MediaQuery(
            data: MediaQueryData(
                size: const Size(360, 640),
                textScaler: TextScaler.linear(scale)),
            child: child!),
        home: Builder(builder: (c) {
          context = c;
          return const Scaffold();
        }),
      ));

      final answer = OomuSheet.confirm(context,
          title: '댓글을 지울까요?', message: '지운 댓글은 되돌릴 수 없어요.');
      await tester.pumpAndSettle();

      final line = tester.getRect(find.byType(Divider));
      expect(
          tester.getRect(find.text('지운 댓글은 되돌릴 수 없어요.')).top - line.bottom, 16);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('삭제'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });
  }
}
