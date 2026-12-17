import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/birth_date.dart';
import 'package:oomu_app/widgets/birth_date_sheet.dart';

void main() {
  final today = DateTime(2026, 12, 17);

  group('BirthDate 계산', () {
    test('저장 형식은 기존과 같은 YYYY.MM.DD', () {
      expect(BirthDate.format(DateTime(1999, 2, 3)), '1999.02.03');
    });

    test('YYYY.MM.DD 문자열을 읽는다', () {
      expect(BirthDate.tryParse('1999.02.13'), DateTime(1999, 2, 13));
    });

    test('없는 날짜·이상한 글자는 null', () {
      expect(BirthDate.tryParse('1999.02.30'), isNull);
      expect(BirthDate.tryParse(''), isNull);
      expect(BirthDate.tryParse('abc'), isNull);
      expect(BirthDate.tryParse('1999.13.01'), isNull);
    });

    test('만 나이는 생일이 지났는지로 센다', () {
      expect(BirthDate.ageOn(DateTime(1999, 12, 17), today), 27);
      expect(BirthDate.ageOn(DateTime(1999, 12, 18), today), 26);
    });

    test('만 19세 생일 당일부터 가입할 수 있다', () {
      expect(BirthDate.isAdult(DateTime(2007, 12, 17), today), isTrue);
      expect(BirthDate.isAdult(DateTime(2007, 12, 18), today), isFalse);
    });

    test('고를 수 있는 마지막 해는 올해 - 19', () {
      expect(BirthDate.maxYear(today), 2007);
      expect(BirthDate.minYear, 1940);
    });

    test('월별 날짜 수(윤년 포함)', () {
      expect(BirthDate.daysInMonth(2000, 2), 29);
      expect(BirthDate.daysInMonth(1999, 2), 28);
      expect(BirthDate.daysInMonth(1999, 4), 30);
      expect(BirthDate.daysInMonth(1999, 12), 31);
    });

    test('안내 문구: 가능하면 만 나이, 미성년이면 가입 불가', () {
      expect(BirthDate.hint(DateTime(1999, 2, 13), today), '만 27세예요');
      expect(BirthDate.hint(DateTime(2010, 1, 1), today), '만 19세 이상만 가입할 수 있어요');
    });
  });

  group('생년월일 휠 시트', () {
    Future<DateTime?> open(WidgetTester tester, {DateTime? initial}) async {
      DateTime? result;
      var done = false;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showBirthDateSheet(context,
                      initial: initial, today: today);
                  done = true;
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text('선택 완료'), findsOneWidget);
      await tester.tap(find.text('선택 완료'));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      return result;
    }

    testWidgets('처음엔 1999.01.01 에서 시작한다', (tester) async {
      expect(await open(tester), DateTime(1999, 1, 1));
    });

    testWidgets('이미 고른 날짜가 있으면 그 날짜에서 시작한다', (tester) async {
      expect(await open(tester, initial: DateTime(1994, 7, 21)),
          DateTime(1994, 7, 21));
    });

    testWidgets('만 19세 미만 연도는 목록에 없다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showBirthDateSheet(context, today: today),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      // 연도 휠을 맨 위까지 끌어올려도 마지막 해는 2007년(올해 2026 - 19)
      await tester.drag(
          find.byKey(const ValueKey('birth-year')), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('2007년'), findsOneWidget);
      expect(find.text('2008년'), findsNothing);
    });

    testWidgets('1월 31일에서 월을 2월로 넘기면 날짜가 28일로 맞춰진다', (tester) async {
      DateTime? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showBirthDateSheet(context,
                  initial: DateTime(1999, 1, 31), today: today),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.drag(
          find.byKey(const ValueKey('birth-month')), const Offset(0, -44));
      await tester.pumpAndSettle();
      await tester.tap(find.text('선택 완료'));
      await tester.pumpAndSettle();
      expect(result, DateTime(1999, 2, 28));
    });
  });
}
