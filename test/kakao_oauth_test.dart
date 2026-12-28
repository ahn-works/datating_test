import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/utils/login_options.dart';
import 'package:oomu_app/widgets/balanced_text.dart';

// 카카오 로그인 되살리기: 카카오 공식 화면 하나로만 간다(#23 '1초 간편 시작'은 없앤다, #184 state).
void main() {
  test('카카오 화면 주소에 REST 키·돌아올 주소·확인값이 들어간다', () {
    final uri = kakaoAuthorizeUri(
      clientId: 'restkey',
      redirectUri: 'https://ahn-works.github.io/datating_test/',
      state: 'kakao_abc',
    );
    expect(uri.host, 'kauth.kakao.com');
    expect(uri.path, '/oauth/authorize');
    expect(uri.queryParameters, {
      'client_id': 'restkey',
      'redirect_uri': 'https://ahn-works.github.io/datating_test/',
      'response_type': 'code',
      'state': 'kakao_abc',
    });
  });

  test('확인값은 매번 다르고 어느 로그인인지 알 수 있다', () {
    final a = newOAuthState('kakao');
    final b = newOAuthState('kakao');
    expect(a, startsWith('kakao_'));
    expect(a.length, 'kakao_'.length + 32);
    expect(a, isNot(b));
  });

  test('내가 보낸 확인값이 돌아왔을 때만 받는다', () {
    expect(isExpectedOAuthState('kakao_1', 'kakao_1'), isTrue);
    expect(isExpectedOAuthState('kakao_2', 'kakao_1'), isFalse);
    expect(isExpectedOAuthState(null, 'kakao_1'), isFalse);
    expect(isExpectedOAuthState('kakao_1', null), isFalse);
    expect(isExpectedOAuthState('', ''), isFalse);
  });

  test('로그인 화면에 카카오 확인 없이 들어가는 길이 없다', () {
    final src = File('lib/screens/login_screen.dart').readAsStringSync();
    expect(src.contains('signInWithKakao('), isFalse);
    expect(src.contains('1초 간편 시작'), isFalse);
    expect(src.contains('isExpectedOAuthState('), isTrue);
  });

  testWidgets('안내 문구는 낱말 중간에서 끊지 않는다 (390px 에서 "주세 / 요")', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen(initialStage: 2)));
    await tester.pump(const Duration(milliseconds: 600));
    final login = find.text('로그인').last;
    await tester.ensureVisible(login);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(login);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(BalancedText.display('아이디(이메일)를 입력해 주세요')),
        findsOneWidget);
  });
}
