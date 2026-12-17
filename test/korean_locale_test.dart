import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/app_locale.dart';
import 'package:oomu_app/widgets/balanced_text.dart';

void main() {
  testWidgets('달력과 시간 선택이 한국어로 나온다 (OA2)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: kOomuLocale,
      supportedLocales: kOomuSupportedLocales,
      localizationsDelegates: kOomuLocalizationsDelegates,
      home: Builder(
        builder: (context) => Column(children: [
          TextButton(
            onPressed: () => showDatePicker(
              context: context,
              initialDate: DateTime(2026, 12, 15),
              firstDate: DateTime(2026, 12, 15),
              lastDate: DateTime(2027, 12, 15),
            ),
            child: const Text('date'),
          ),
          TextButton(
            onPressed: () => showTimePicker(
                context: context, initialTime: const TimeOfDay(hour: 19, minute: 0)),
            child: const Text('time'),
          ),
        ]),
      ),
    ));
    await tester.tap(find.text('date'));
    await tester.pumpAndSettle();
    expect(find.text('취소'), findsOneWidget);
    expect(find.text('확인'), findsOneWidget);
    expect(find.text('Select date'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('time'));
    await tester.pumpAndSettle();
    expect(find.text('Select time'), findsNothing);
    expect(find.text('OK'), findsNothing);
    expect(find.text('확인'), findsOneWidget);
  });

  test('대분류 이름 줄바꿈은 어절 사이에서만 한다 (OA1)', () {
    const style = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
    final out =
        BalancedText.keepAll('액티비티 & 스포츠', style, TextScaler.noScaling, 80);
    expect(out.split('\n').every((l) => !l.contains('스포') || l.contains('스포츠')), isTrue);
    expect(out.replaceAll('\n', ' '), '액티비티 & 스포츠');
  });
}
