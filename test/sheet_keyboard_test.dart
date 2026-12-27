import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/widgets/ugc_action_sheets.dart';

// #190: 키보드가 뜨면 참여 신청·비밀번호 재설정 창의 보내기 버튼이 키보드 뒤로 숨었다.
void _phone(WidgetTester tester, Size size, double scale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// 키보드가 뜬 뒤 [button] 이 (필요하면 창 안에서 스크롤해) 키보드 위에 온전히 보이는지.
Future<void> _expectAboveKeyboard(
    WidgetTester tester, Size size, Finder button) async {
  const keyboard = 300.0;
  tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
  await tester.pumpAndSettle();
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  expect(tester.getRect(button).bottom,
      lessThanOrEqualTo(size.height - keyboard));
  expect(button.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

void main() {
  tearDown(() => globalData.currentUserId.value = 'guest');

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 1.3),
    (const Size(390, 844), 1.0),
    (const Size(430, 932), 1.3),
  ]) {
    final label = '${size.width.toInt()}x${size.height.toInt()} 글자 $scale배';

    testWidgets('키보드가 떠도 참여 신청 창의 전송 버튼이 보인다 ($label)', (tester) async {
      _phone(tester, size, scale);
      globalData.currentUserId.value = 'user_sheet_keyboard';
      await tester.pumpWidget(const MaterialApp(
        home: OOMUDetailScreen(meetup: {
          'id': 'sheet_keyboard',
          'title': '키보드 확인 모임',
          'imageUrl': 'assets/images/cover_salt_bread.jpg',
          'members': 2,
          'maxMembers': 4,
        }),
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('참여 신청하기'));
      await tester.tap(find.text('참여 신청하기'));
      await tester.pumpAndSettle();
      await _expectAboveKeyboard(tester, size, find.text('신청서 전송하기'));
    });

    testWidgets('키보드가 떠도 비밀번호 재설정 창의 발송 버튼이 보인다 ($label)', (tester) async {
      _phone(tester, size, scale);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('비밀번호 재설정'));
      await tester.tap(find.text('비밀번호 재설정'));
      await tester.pumpAndSettle();
      await _expectAboveKeyboard(tester, size, find.text('이메일 발송'));
    });
  }

  testWidgets('낮은 화면에서도 신고 사유를 끝까지 고를 수 있다', (tester) async {
    _phone(tester, const Size(360, 420), 1.3);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        context = c;
        return const Scaffold();
      }),
    ));
    UgcActionSheets.showReportDialog(
        context: context, targetType: '게시글', targetId: 'p', targetUser: 'u');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('기타 부적절한 사유'));
    await tester.pumpAndSettle();
    expect(find.text('기타 부적절한 사유').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
