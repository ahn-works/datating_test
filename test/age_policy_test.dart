import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/profile_edit_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// 대표님 12/29 결정: 가입 나이는 만 19세로 통일한다 (#181 AC-03).
// 앱 가입 화면·서버 확인·앱 안 이용약관은 이미 만 19세다. 웹 약관과 프로필 수정 안내만 달랐다.
void main() {
  group('웹 문서의 가입 나이', () {
    test('이용약관 제3조는 만 19세 미만 가입 불가를 적는다', () {
      final html = File('web/terms.html').readAsStringSync();
      expect(html, contains('만 19세 미만은 서비스에 가입할 수 없습니다.'));
    });

    for (final name in [
      'privacy.html',
      'terms.html',
      'child_safety.html',
      'delete_account.html',
    ]) {
      test('$name 에 옛 기준(만 14세)이 남아 있지 않다', () {
        final html = File('web/$name').readAsStringSync();
        expect(html, isNot(contains('만 14세')));
        expect(html, isNot(contains('14세 미만')));
      });
    }

    test('이용약관은 고친 날짜를 밝힌다', () {
      final html = File('web/terms.html').readAsStringSync();
      expect(html, contains('최종 개정: 2026년 12월 29일 (가입 연령 기준 정정)'));
    });
  });

  group('프로필 수정 화면의 나이 안내', () {
    tearDown(globalData.resetSession);

    testWidgets('만 19세 미만을 넣으면 "만 19세 이상"이라고 알려 준다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      globalData.currentUserId.value = 'age-policy-test';

      await tester.pumpWidget(MaterialApp(
        theme: OomuUiHelpers.buildTheme(),
        home: const ProfileEditScreen(),
      ));
      await tester.pumpAndSettle();

      Finder fieldWithHint(String hint) => find.ancestor(
            of: find.text(hint),
            matching: find.byType(TextField),
          );

      await tester.enterText(fieldWithHint('예: 오오무 운영팀 또는 닉네임'), '테스트닉');
      await tester.enterText(fieldWithHint('예: 29'), '18');
      await tester.pump();

      final save = find.text('저장하기');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump();

      expect(find.text('올바른 나이를 입력해주세요 (만 19세 이상).'), findsOneWidget);
      expect(find.textContaining('20세'), findsNothing);
    });
  });
}
