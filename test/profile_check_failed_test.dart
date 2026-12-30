import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/profile_check_failed.dart';

void main() {
  testWidgets('안내 문구와 다시 시도 버튼이 보이고, 누르면 한 번 호출된다', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: ProfileCheckFailed(onRetry: () => taps++),
    ));
    expect(find.text('내 정보를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('네트워크를 확인하고 다시 시도해 주세요.'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('프로필 설정 화면으로 가는 단서(가입·입력 문구)가 없다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ProfileCheckFailed(onRetry: () {}),
    ));
    expect(find.textContaining('가입'), findsNothing);
    expect(find.textContaining('프로필 설정'), findsNothing);
  });
}
