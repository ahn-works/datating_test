import 'dart:async';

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

  testWidgets('#265 확인이 끝나기 전에 연타해도 한 번만 확인한다', (tester) async {
    var calls = 0;
    var done = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      home: ProfileCheckFailed(onRetry: () {
        calls++;
        return done.future;
      }),
    ));
    // 같은 프레임 안의 연타
    await tester.tap(find.text('다시 시도'));
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(calls, 1);
    // 확인 중에는 글자가 바뀌고, 눌러도 다시 부르지 않는다
    expect(find.text('다시 시도'), findsNothing);
    await tester.tap(find.text('확인하고 있어요…'));
    await tester.pump();
    expect(calls, 1);
    // 끝나면 다시 누를 수 있다
    done.complete();
    await tester.pump();
    done = Completer<void>()..complete();
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(calls, 2);
  });
}
