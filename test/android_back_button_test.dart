import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/screens/profile_setup_screen.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

/// #179 — 안드로이드에서 휴대폰 뒤로 가기를 누르면 이전으로 가지 않고 앱이 닫혔다.
/// 시스템 뒤로 가기는 `handlePopRoute` 로 흉내 낸다. 앱이 닫히면 플랫폼 채널로
/// `SystemNavigator.pop` 이 나가므로, 그 호출이 있었는지로 "닫혔는지"를 본다.
void main() {
  late List<String> platformCalls;

  // 글자 폭이 실제와 같아야 가짜 넘침 오류가 안 나서 Pretendard 를 읽어 들인다.
  setUpAll(() async {
    final loader = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      final bytes =
          File('assets/fonts/Pretendard-$weight.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  setUp(() {
    platformCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  bool appClosed() => platformCalls.contains('SystemNavigator.pop');

  Future<void> useMobileSize(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  group('홈 탭 (AC-01)', () {
    for (final tab in const [1, 2, 3, 4]) {
      testWidgets('$tab번 탭에서 뒤로 가기는 앱을 닫지 않고 홈(모임) 탭으로 간다',
          (tester) async {
        await mockNetworkImagesFor(() async {
          await useMobileSize(tester);
          await tester.pumpWidget(MaterialApp(
              theme: OomuUiHelpers.buildTheme(),
              home: OOMUHomeScreen(initialTab: tab)));
          await tester.pump(const Duration(milliseconds: 500));
          int current() => tester
              .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
              .currentIndex;
          expect(current(), tab);

          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 500));

          expect(current(), 0);
          expect(appClosed(), isFalse);
        });
      });
    }

    testWidgets('홈 탭에서 뒤로 가기를 누르면 앱을 나간다', (tester) async {
      await mockNetworkImagesFor(() async {
        await useMobileSize(tester);
        await tester.pumpWidget(MaterialApp(
            theme: OomuUiHelpers.buildTheme(), home: const OOMUHomeScreen()));
        await tester.pump(const Duration(milliseconds: 500));

        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(appClosed(), isTrue);
      });
    });

    testWidgets('다른 탭에서 한 번, 홈에서 한 번 더 누르면 그때 나간다', (tester) async {
      await mockNetworkImagesFor(() async {
        await useMobileSize(tester);
        await tester.pumpWidget(MaterialApp(
            theme: OomuUiHelpers.buildTheme(),
            home: const OOMUHomeScreen(initialTab: 3)));
        await tester.pump(const Duration(milliseconds: 500));

        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 500));
        expect(appClosed(), isFalse);

        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(appClosed(), isTrue);
      });
    });
  });

  group('가입·이메일 찾기 (AC-02)', () {
    for (final stage in const [3, 4]) {
      testWidgets('$stage단계에서 뒤로 가기는 로그인 단계로 간다', (tester) async {
        await useMobileSize(tester);
        await tester.pumpWidget(
            MaterialApp(
            theme: OomuUiHelpers.buildTheme(),
            home: LoginScreen(initialStage: stage)));
        await tester.pump();
        expect(find.byKey(ValueKey<int>(stage)), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey<int>(2)), findsOneWidget);
        expect(find.byKey(ValueKey<int>(stage)), findsNothing);
        expect(appClosed(), isFalse);
      });
    }

    testWidgets('가입 화면에서 쓴 입력은 뒤로 갔다 다시 와도 남아 있다', (tester) async {
      await useMobileSize(tester);
      await tester.pumpWidget(
          MaterialApp(
              theme: OomuUiHelpers.buildTheme(),
              home: const LoginScreen(initialStage: 3)));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'keep-me');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('회원가입'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<int>(3)), findsOneWidget);
      expect(find.text('keep-me'), findsOneWidget);
    });

    testWidgets('로그인 단계에서는 앱을 나간다(돌아갈 곳이 없다)', (tester) async {
      await useMobileSize(tester);
      await tester.pumpWidget(
          MaterialApp(
              theme: OomuUiHelpers.buildTheme(),
              home: const LoginScreen(initialStage: 2)));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(appClosed(), isTrue);
    });
  });

  group('프로필 등록 (AC-02)', () {
    for (final step in const [2, 3, 4]) {
      testWidgets('$step단계에서 뒤로 가기는 앞 단계로 간다', (tester) async {
        await useMobileSize(tester);
        await tester.pumpWidget(
            MaterialApp(
            theme: OomuUiHelpers.buildTheme(),
            home: ProfileSetupScreen(initialStep: step)));
        await tester.pumpAndSettle();
        expect(find.text('$step / 4'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.text('${step - 1} / 4'), findsOneWidget);
        expect(appClosed(), isFalse);
      });
    }

    testWidgets('1단계에서 뒤로 가기는 앱을 닫지 않고 "다음에 할까요?" 를 묻는다',
        (tester) async {
      await useMobileSize(tester);
      await tester
          .pumpWidget(MaterialApp(
              theme: OomuUiHelpers.buildTheme(),
              home: const ProfileSetupScreen()));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('프로필 등록을 다음에 할까요?'), findsOneWidget);
      expect(appClosed(), isFalse);
    });

    testWidgets('다른 화면 위에 열린 수정 화면은 뒤로 가기로 닫히고 이전 화면이 남는다',
        (tester) async {
      await useMobileSize(tester);
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          const ProfileSetupScreen(isEditing: true)),
                ),
                child: const Text('수정 열기'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('수정 열기'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileSetupScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(ProfileSetupScreen), findsNothing);
      expect(find.text('수정 열기'), findsOneWidget);
      expect(appClosed(), isFalse);
    });
  });
}
