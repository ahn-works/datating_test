import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/services/auth_service.dart';
import 'package:oomu_app/utils/login_options.dart';
import 'package:oomu_app/widgets/balanced_text.dart';

// #23: 카카오·구글 로그인이 실패하거나 취소돼도 앱이 몰래 다른 계정을 만들던 문제.
// 카카오는 카카오가 확인해 준 코드를 서버가 받아 준 토큰으로만, 구글은 구글이 확인해 줬을 때만 로그인한다.
// (이 테스트에는 Firebase 가 없다. 예전 코드는 계정을 만들려다 '앱 없음' 오류로 끝난다.)
void main() {
  tearDown(() => authService.debugGoogleSignIn = null);

  Future<List<http.Request>> expectKakaoFails(
    Future<UserCredential> Function() login, {
    Future<http.Response> Function(http.Request)? server,
  }) async {
    final sent = <http.Request>[];
    await http.runWithClient(() async {
      await expectLater(login(), throwsA(isA<KakaoLoginException>()));
    }, () => MockClient((req) async {
          sent.add(req);
          if (server != null) return server(req);
          return http.Response('{}', 500);
        }));
    return sent;
  }

  group('카카오', () {
    test('카카오 ID 만으로는 로그인시키지 않고 서버에 묻지도 않는다', () async {
      final sent = await expectKakaoFails(() =>
          authService.signInWithRealKakaoAccount(
              kakaoId: 'someone_else', kakaoNickname: '이웃'));
      expect(sent, isEmpty);
    });

    test('모두가 같은 계정이 되던 간편 시작은 로그인시키지 않는다', () async {
      final sent = await expectKakaoFails(() => authService.signInWithKakao());
      expect(sent, isEmpty);
    });

    final cases = <String, Future<http.Response> Function(http.Request)>{
      '서버가 500 을 주면': (_) async => http.Response('{}', 500),
      '서버가 200 이어도 토큰이 없으면': (_) async =>
          http.Response(jsonEncode({'success': true}), 200),
      '서버가 너무 느리면': (_) async => throw TimeoutException('느림'),
      '네트워크가 끊기면': (_) async => throw http.ClientException('끊김'),
    };
    cases.forEach((name, server) {
      test('$name 실패를 알리고 다른 길로 로그인하지 않는다', () async {
        final sent = await expectKakaoFails(
            () => authService.handleKakaoOAuthCode('code'),
            server: server);
        expect(sent.map((r) => r.url.path), ['/api/auth/kakao']);
      });
    });
  });

  group('구글', () {
    for (final code in ['popup-closed-by-user', 'network-request-failed']) {
      test('$code 이면 계정을 만들지 않고 그대로 실패를 알린다', () async {
        authService.debugGoogleSignIn =
            () async => throw FirebaseAuthException(code: code);
        await expectLater(
          authService.signInWithGoogle(),
          throwsA(isA<FirebaseAuthException>()
              .having((e) => e.code, 'code', code)),
        );
      });
    }
  });

  // 몰래 계정을 만든 뒤 같은 오류를 다시 던지면 위 테스트로는 못 잡는다. 만드는 곳이 하나뿐인지 직접 센다.
  test('계정을 새로 만드는 곳은 이메일 가입 한 곳뿐이다', () {
    final src = File('lib/services/auth_service.dart').readAsStringSync();
    expect('createUserWithEmailAndPassword('.allMatches(src).length, 1);
    final signUp = src.substring(src.indexOf('signUpWithEmail('));
    expect(signUp.contains('createUserWithEmailAndPassword('), isTrue);
  });

  group('이메일 찾기에서 소셜로 가입한 번호 안내', () {
    test('버튼이 있는 로그인만 그 버튼으로 하라고 안내한다', () {
      expect(socialAccountGuide({'naver'}),
          '네이버 로그인으로 가입한 번호예요.\n해당 버튼으로 로그인해 주세요.');
      expect(socialAccountGuide({'kakao', 'naver'}),
          '네이버 로그인으로 가입한 번호예요.\n해당 버튼으로 로그인해 주세요.');
    });
    test('카카오로만 가입했으면 없는 버튼을 찾게 하지 않는다', () {
      final guide = socialAccountGuide({'kakao'});
      expect(guide, contains('지금은 쓸 수 없어요'));
      expect(guide, isNot(contains('해당 버튼')));
    });
    test('카카오를 다시 켜면 전처럼 카카오 버튼으로 안내한다', () {
      expect(socialAccountGuide({'kakao'}, kakaoEnabled: true),
          '카카오 로그인으로 가입한 번호예요.\n해당 버튼으로 로그인해 주세요.');
    });
  });

  group('로그인 화면', () {
    Future<void> open(WidgetTester tester, int stage) async {
      await tester
          .pumpWidget(MaterialApp(home: LoginScreen(initialStage: stage)));
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> tapGoogle(WidgetTester tester) async {
      final google = find.text('Google로 시작하기');
      await tester.ensureVisible(google);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(google);
      await tester.pump(const Duration(milliseconds: 600));
    }

    for (final stage in [1, 2]) {
      testWidgets('$stage단계: 카카오 버튼은 없고 구글은 그대로 있다', (tester) async {
        await open(tester, stage);
        expect(find.textContaining('카카오'), findsNothing);
        expect(find.text('Google로 시작하기'), findsOneWidget);
        if (stage == 2) expect(find.text('네이버로 시작하기'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }

    // 웹은 popup-closed-by-user, 안드로이드는 web-context-canceled 로 온다.
    for (final code in ['popup-closed-by-user', 'web-context-canceled']) {
      testWidgets('구글 창을 닫으면($code) 오류 문구 없이 로그인 화면에 머문다',
          (tester) async {
        authService.debugGoogleSignIn =
            () async => throw FirebaseAuthException(code: code);
        await open(tester, 2);
        await tapGoogle(tester);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.textContaining('완료하지 못했어요'), findsNothing);
        expect(find.textContaining('확인하고 다시'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('구글이 실패하면 이유를 알리고 로그인 화면에 머문다', (tester) async {
      authService.debugGoogleSignIn = () async =>
          throw FirebaseAuthException(code: 'network-request-failed');
      await open(tester, 2);
      await tapGoogle(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text(BalancedText.display('Google 로그인을 완료하지 못했어요. 다시 시도해 주세요.')),
          findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
