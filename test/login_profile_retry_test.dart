import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/services/auth_service.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/profile_check.dart';
import 'package:oomu_app/widgets/profile_check_failed.dart';

class _FakeCredential extends Fake implements UserCredential {
  @override
  User? get user => null;
}

/// #265: 게스트로 둘러보다 로그인한 경우엔 `_AuthGate` 가 없어서, 프로필을 읽지 못하면
/// 토스트만 스치고 다시 시도할 방법이 없었다.
void main() {
  late List<Completer<ProfileCheck>> checks;
  late List<String> askedFor;

  setUp(() {
    checks = [];
    askedFor = [];
    authService.debugGoogleSignIn = () async {
      globalData.switchUser('member-1', triggerFirestoreSync: false);
      return _FakeCredential();
    };
  });
  tearDown(() {
    authService.debugGoogleSignIn = null;
    globalData.switchUser('guest');
  });

  Future<ProfileCheck> check(String uid) {
    askedFor.add(uid);
    final c = Completer<ProfileCheck>();
    checks.add(c);
    return c.future;
  }

  /// 상세 화면 위에 로그인 화면을 띄우고 구글로 로그인한다.
  Future<List<Object?>> openAndLogin(WidgetTester tester) async {
    final popped = <Object?>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => popped.add(await Navigator.push<Object?>(
                context,
                MaterialPageRoute(
                    builder: (_) => LoginScreen(
                        popOnSuccess: true, debugProfileCheck: check)))),
            child: const Text('상세 화면'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('상세 화면'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final google = find.text('Google로 시작하기');
    await tester.ensureVisible(google);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(google);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return popped;
  }

  testWidgets('읽기 실패면 다시 시도가 보이고, 다시 확인해 성공하면 원래 화면으로 돌아간다',
      (tester) async {
    final popped = await openAndLogin(tester);
    expect(askedFor, ['member-1']);

    checks[0].complete(ProfileCheck.readFailed);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ProfileCheckFailed), findsOneWidget);
    expect(popped, isEmpty);

    await tester.tap(find.text('다시 시도'));
    await tester.tap(find.text('다시 시도'), warnIfMissed: false);
    await tester.pump();
    expect(checks.length, 2, reason: '연타해도 한 번만 확인한다');

    checks[1].complete(ProfileCheck.complete);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(popped, [true]);
    expect(find.text('상세 화면'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('첫 확인이 끝나기 전에 로그인 버튼을 다시 눌러도 한 번만 확인한다', (tester) async {
    await openAndLogin(tester);
    await tester.tap(find.text('Google로 시작하기'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(checks.length, 1);
    checks[0].complete(ProfileCheck.readFailed);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('실패 화면에서 뒤로 가면 로그인 화면으로 돌아온다', (tester) async {
    final popped = await openAndLogin(tester);
    checks[0].complete(ProfileCheck.readFailed);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ProfileCheckFailed), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('login_back_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(ProfileCheckFailed), findsNothing);
    expect(find.text('Google로 시작하기'), findsOneWidget);
    expect(popped, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('확인하는 사이 계정이 바뀌면 그 결과로 화면을 옮기지 않는다', (tester) async {
    final popped = await openAndLogin(tester);
    globalData.switchUser('guest');
    checks[0].complete(ProfileCheck.complete);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(popped, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  test('읽은 프로필은 같은 계정일 때만 반영한다', () {
    final s = File('lib/screens/login_screen.dart').readAsStringSync();
    expect(s.contains('onProfileData: globalData.applyProfileData'), isFalse);
    expect(s.contains('if (globalData.activeUserId == activeUid)'), isTrue);
  });
}
