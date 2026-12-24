import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/screens/settings_screen.dart';
import 'package:oomu_app/services/auth_service.dart';
import 'package:oomu_app/utils/global_data.dart';

// #174: 앱이 자료를 먼저 지우고 계정을 마지막에 지우다 막혀, 자료만 사라지고 계정이 남던 문제.
// 이제 지우는 일은 서버가 하고, 앱은 성공했을 때만 로그아웃한다.
void main() {
  setUp(() {
    globalData.currentUserId.value = 'u1';
    globalData.userNickname.value = '(테스트)';
    authService.debugIdToken = () async => 'token-1';
  });
  tearDown(() {
    authService.debugIdToken = null;
    globalData.resetSession();
  });

  Future<List<http.Request>> withServer(
      Future<void> Function() body, Future<http.Response> Function() reply) async {
    final sent = <http.Request>[];
    await http.runWithClient(
        body,
        () => MockClient((req) async {
              sent.add(req);
              return reply();
            }));
    return sent;
  }

  test('서버에 내 로그인 토큰으로 한 번 요청하고, 끝나면 세션을 비운다', () async {
    final sent = await withServer(
        authService.deleteAccount, () async => http.Response('{"ok":true}', 200));
    expect(sent.map((r) => '${r.method} ${r.url.path}'),
        ['POST /api/account/delete']);
    expect(sent.single.headers['Authorization'], 'Bearer token-1');
    expect(globalData.currentUserId.value, isEmpty);
    expect(globalData.userNickname.value, isEmpty);
  });

  final failures = <String, Future<http.Response> Function()>{
    '서버가 503 이면': () async => http.Response('{}', 503),
    '로그인 확인이 안 되면(401)': () async => http.Response('{}', 401),
    '네트워크가 끊기면': () async => throw http.ClientException('끊김'),
    '너무 오래 걸리면': () async => throw TimeoutException('느림'),
  };
  failures.forEach((name, reply) {
    test('$name 실패를 알리고 로그인 상태를 그대로 둔다', () async {
      await withServer(() async {
        await expectLater(authService.deleteAccount(), throwsA(anything));
      }, reply);
      expect(globalData.currentUserId.value, 'u1');
      expect(globalData.userNickname.value, '(테스트)');
    });
  });

  test('이미 지워진 계정이면 서버에 묻지 않고 세션만 비운다', () async {
    authService.debugIdToken =
        () async => throw FirebaseAuthException(code: 'user-not-found');
    final sent = await withServer(
        authService.deleteAccount, () async => http.Response('{}', 500));
    expect(sent, isEmpty);
    expect(globalData.currentUserId.value, isEmpty);
  });

  // 웹은 지워진 계정도, 비밀번호가 바뀐 계정도 user-token-expired 로 알린다.
  test('응답을 못 받은 뒤 다시 눌렀을 때 계정이 이미 없으면 끝난 것으로 본다', () async {
    await withServer(() async {
      await expectLater(authService.deleteAccount(), throwsA(anything));
    }, () async => throw TimeoutException('느림'));
    authService.debugIdToken =
        () async => throw FirebaseAuthException(code: 'user-token-expired');
    await withServer(
        authService.deleteAccount, () async => http.Response('{}', 500));
    expect(globalData.currentUserId.value, isEmpty);
  });

  test('요청한 적이 없는데 로그인이 만료됐으면 지웠다고 하지 않는다', () async {
    globalData.currentUserId.value = 'u_never_asked';
    authService.debugIdToken =
        () async => throw FirebaseAuthException(code: 'user-token-expired');
    await withServer(() async {
      await expectLater(authService.deleteAccount(),
          throwsA(isA<FirebaseAuthException>()));
    }, () async => http.Response('{}', 200));
    expect(globalData.currentUserId.value, 'u_never_asked');
  });

  test('서버가 실패라고 답한 뒤 로그인이 만료되면 지웠다고 하지 않는다', () async {
    globalData.currentUserId.value = 'u_refused';
    await withServer(() async {
      await expectLater(authService.deleteAccount(), throwsStateError);
    }, () async => http.Response('{}', 503));
    authService.debugIdToken =
        () async => throw FirebaseAuthException(code: 'user-token-expired');
    await withServer(() async {
      await expectLater(authService.deleteAccount(),
          throwsA(isA<FirebaseAuthException>()));
    }, () async => http.Response('{}', 200));
    expect(globalData.currentUserId.value, 'u_refused');
  });

  // 요청이 끊긴 뒤 계정이 살아 있는 것을 확인했거나 로그아웃했으면, 그 뒤의 만료는 탈퇴와 상관없다.
  final afterUnanswered = <String, Future<void> Function()>{
    '서버가 다시 답했으면': () => withServer(() async {
          await expectLater(authService.deleteAccount(), throwsStateError);
        }, () async => http.Response('{}', 503)),
    '로그아웃했다가 다시 들어왔으면': () async {
      await authService.signOut();
      globalData.currentUserId.value = 'u1';
    },
  };
  afterUnanswered.forEach((name, step) {
    test('답을 못 받은 뒤라도 $name 만료를 탈퇴 완료로 보지 않는다', () async {
      await withServer(() async {
        await expectLater(authService.deleteAccount(), throwsA(anything));
      }, () async => throw http.ClientException('끊김'));
      await step();
      authService.debugIdToken =
          () async => throw FirebaseAuthException(code: 'user-token-expired');
      await withServer(() async {
        await expectLater(authService.deleteAccount(),
            throwsA(isA<FirebaseAuthException>()));
      }, () async => http.Response('{}', 200));
      expect(globalData.currentUserId.value, 'u1');
    });
  });

  test('다른 계정이 보냈던 요청으로 이 계정이 지워졌다고 하지 않는다', () async {
    await withServer(() async {
      await expectLater(authService.deleteAccount(), throwsA(anything));
    }, () async => throw TimeoutException('느림'));
    globalData.currentUserId.value = 'u2';
    authService.debugIdToken =
        () async => throw FirebaseAuthException(code: 'user-token-expired');
    await withServer(() async {
      await expectLater(authService.deleteAccount(),
          throwsA(isA<FirebaseAuthException>()));
    }, () async => http.Response('{}', 200));
    expect(globalData.currentUserId.value, 'u2');
  });

  test('로그인 토큰이 없으면 지웠다고 하지 않는다', () async {
    authService.debugIdToken = () async => null;
    final sent = await withServer(() async {
      await expectLater(authService.deleteAccount(), throwsStateError);
    }, () async => http.Response('{}', 200));
    expect(sent, isEmpty);
  });

  group('설정 화면', () {
    Future<void> tapWithdraw(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('회원 탈퇴'));
      await tester.pumpAndSettle();
      expect(find.textContaining('채팅방'), findsOneWidget,
          reason: '참여자에게서도 사라진다는 안내');
      await tester.tap(find.text('탈퇴하기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('처리하는 동안 알리고, 뒤로 가기와 바깥 누르기로 닫히지 않는다', (tester) async {
      final server = Completer<http.Response>();
      await withServer(() async {
        await tapWithdraw(tester);
        expect(find.text('탈퇴를 처리하고 있어요'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('탈퇴를 처리하고 있어요'), findsOneWidget);

        server.complete(http.Response('{}', 503));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      }, () => server.future);
      expect(find.text('탈퇴를 처리하고 있어요'), findsNothing);
      expect(find.textContaining('탈퇴가 완료되지 않았어요'), findsOneWidget);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('끝나면 로그인 화면으로 가고 설정 화면으로 돌아올 수 없다', (tester) async {
      await withServer(() async {
        await tapWithdraw(tester);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));
      }, () async => http.Response('{"ok":true}', 200));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.text('탈퇴를 처리하고 있어요'), findsNothing);
      expect(globalData.currentUserId.value, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
