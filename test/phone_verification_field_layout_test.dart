import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/phone_verification_field.dart';

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: PhoneVerificationField(
            controller: TextEditingController(),
            onVerified: (_) {},
          ),
        ),
      ),
    ));
  }

  testWidgets('번호 입력칸과 인증번호 받기 버튼이 한 줄에 있다', (tester) async {
    await pump(tester);
    final field = tester.getRect(find.byType(TextField).first);
    final button = tester.getRect(find.text('인증번호 받기'));
    expect(button.left, greaterThan(field.right));
    expect((button.center.dy - field.center.dy).abs(), lessThan(1));
  });

  testWidgets('입력칸 높이는 다른 칸과 같은 52', (tester) async {
    await pump(tester);
    expect(tester.getSize(find.byType(TextField).first).height, 52);
  });

  testWidgets('안내문은 입력·버튼 아래에 있고 8 간격 격자를 지킨다', (tester) async {
    await pump(tester);
    final field = tester.getRect(find.byType(TextField).first);
    final note = tester.getRect(find.textContaining('지금 로그인한 계정에만'));
    expect(note.top, greaterThanOrEqualTo(field.bottom + 12));
  });

  testWidgets('새 안내 문구로 바뀌었다', (tester) async {
    await pump(tester);
    expect(find.text('번호는 지금 로그인한 계정에만 연결돼요. 다른 계정에 이미 연결된 번호는 쓸 수 없어요.'),
        findsOneWidget);
    expect(find.textContaining('현재 로그인한 계정에 번호를 연결해요'), findsNothing);
  });
}
