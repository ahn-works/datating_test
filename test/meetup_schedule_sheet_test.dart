import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_button.dart';
import 'package:oomu_app/utils/platform_view_shield.dart';
import 'package:oomu_app/widgets/meetup_schedule_sheet.dart';

// 지금 = 2026-12-15 19:10 (KST 벽시계)
final DateTime _now = DateTime(2026, 12, 15, 19, 10);

Future<MeetupScheduleChoice?> _open(
  WidgetTester tester, {
  DateTime? date,
  TimeOfDay? time,
}) async {
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  MeetupScheduleChoice? result;
  await tester.pumpWidget(MaterialApp(
    // 앱(main.dart)과 같은 설정: 마우스로도 끌어서 스크롤된다 → 가로 줄 안의 클릭과 경쟁한다
    scrollBehavior: const MaterialScrollBehavior().copyWith(
      dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      },
    ),
    home: Scaffold(
      body: Builder(
        builder: (ctx) => Center(
          child: TextButton(
            onPressed: () async {
              // 실제 앱이 쓰는 열기 함수 그대로(끌어서 닫기 끔 포함)
              result = await MeetupScheduleSheet.show(
                ctx,
                initialDate: date,
                initialTime: time,
                now: _now,
              );
            },
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  return result;
}

String stepValue(WidgetTester t) =>
    t.widget<Text>(find.byKey(const ValueKey('step_value'))).data!;

Finder OomuCta() => find.byType(OomuButton);

void main() {
  group('MeetupScheduleMath', () {
    test('오늘 가장 이른 30분 단위 시각은 지금 이후', () {
      expect(
          MeetupScheduleMath.earliestStepToday(DateTime(2026, 12, 15, 19, 10)),
          19 * 60 + 30);
      expect(
          MeetupScheduleMath.earliestStepToday(DateTime(2026, 12, 15, 19, 30)),
          19 * 60 + 30);
      expect(
          MeetupScheduleMath.earliestStepToday(DateTime(2026, 12, 15, 23, 40)),
          isNull);
    });

    test('스테퍼는 최소~23:30 안에서만 움직인다', () {
      expect(MeetupScheduleMath.stepped(19 * 60 + 30, -30, min: 19 * 60 + 30),
          19 * 60 + 30);
      expect(
          MeetupScheduleMath.stepped(23 * 60 + 30, 30, min: 0), 23 * 60 + 30);
      expect(MeetupScheduleMath.stepped(19 * 60, 30, min: 0), 19 * 60 + 30);
    });

    test('달력: 어제는 못 고르고 오늘~365일 뒤까지 고른다', () {
      expect(MeetupScheduleMath.isSelectableDay(DateTime(2026, 12, 14), _now),
          isFalse);
      expect(MeetupScheduleMath.isSelectableDay(DateTime(2026, 12, 15), _now),
          isTrue);
      expect(MeetupScheduleMath.isSelectableDay(DateTime(2027, 12, 15), _now),
          isTrue);
      expect(MeetupScheduleMath.isSelectableDay(DateTime(2027, 12, 16), _now),
          isFalse);
    });

    test('라벨 말투', () {
      expect(MeetupScheduleMath.label(DateTime(2026, 12, 15), 19, 30),
          '12월 15일 오후 7시 30분');
      expect(MeetupScheduleMath.label(DateTime(2026, 12, 16), 12, 0),
          '12월 16일 오후 12시');
      expect(MeetupScheduleMath.timeLabel(0, 0), '오전 12:00');
    });
  });

  group('MeetupScheduleSheet', () {
    setUp(PlatformViewShield.resetForTest);
    testWidgets('처음엔 정하기 버튼이 막혀 있다', (tester) async {
      await _open(tester);
      expect(find.text('날짜를 골라 주세요'), findsOneWidget);
      expect(tester.widget<OomuButton>(OomuCta()).onPressed, isNull);
    });

    testWidgets('오늘을 고르면 지난 시각 칩은 눌리지 않는다', (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('day_0')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('time_12_0')));
      await tester.pump();
      expect(find.text('시간을 골라 주세요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('time_19_30')));
      await tester.pump();
      expect(find.text('12월 15일 오후 7시 30분으로 정하기'), findsOneWidget);
      expect(find.text('오늘은 지금(오후 7:10) 이후 시각만 고를 수 있어요.'), findsOneWidget);
    });

    testWidgets('고른 시각이 있는 채로 오늘로 바꾸면 지난 시각은 비워진다', (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('day_1')));
      await tester.tap(find.byKey(const ValueKey('time_12_0')));
      await tester.pump();
      expect(find.text('12월 16일 오후 12시로 정하기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day_0')));
      await tester.pump();
      expect(find.text('시간을 골라 주세요'), findsOneWidget);
      expect(tester.widget<OomuButton>(OomuCta()).onPressed, isNull);
    });

    testWidgets('날짜 직접 정하기: 지난 날은 막히고 먼 날짜를 고른다', (tester) async {
      await _open(tester);
      await tester.tap(find.text('날짜 직접 정하기'));
      await tester.pumpAndSettle();
      expect(find.text('2026년 12월'), findsOneWidget);
      // 어제(14일)는 눌러도 아무 일 없다
      await tester.tap(find.byKey(const ValueKey('cal_12_14')));
      await tester.pump();
      expect(find.text('날짜를 골라 주세요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cal_next')));
      await tester.pumpAndSettle();
      expect(find.text('2027년 1월'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cal_1_20')));
      await tester.tap(find.byKey(const ValueKey('time_18_30')));
      await tester.pump();
      expect(find.text('1월 20일 오후 6시 30분으로 정하기'), findsOneWidget);
    });

    testWidgets('PC 마우스: 클릭 중 살짝 움직여도 날짜가 눌린다', (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('time_21_0')));
      await tester.pump();
      // i: 오늘(12/15)+i 일. 마우스가 클릭 중 1~6px 움직인 경우(진짜 마우스는 흔들린다)
      for (final e in const {2: 1.0, 3: 2.0, 4: 3.0, 5: 6.0}.entries) {
        final center = tester.getCenter(find.byKey(ValueKey('day_${e.key}')));
        final g =
            await tester.startGesture(center, kind: PointerDeviceKind.mouse);
        await g.moveBy(Offset(e.value, 0));
        await g.up();
        await tester.pump();
        expect(find.text('12월 ${15 + e.key}일 오후 9시로 정하기'), findsOneWidget,
            reason: '마우스가 ${e.value}px 움직인 클릭이 먹혀야 한다(day_${e.key})');
      }
    });

    testWidgets('PC 마우스: 시각 칩·직접 정하기·± 도 살짝 움직인 클릭이 먹힌다', (tester) async {
      await _open(tester);
      Future<void> mouseClick(
          String key, double jitterX, double jitterY) async {
        final c = tester.getCenter(find.byKey(ValueKey(key)));
        final g = await tester.startGesture(c, kind: PointerDeviceKind.mouse);
        await g.moveBy(Offset(jitterX, jitterY));
        await g.up();
        await tester.pump();
      }

      await mouseClick('day_13', 3, 3); // 14번째 날(12/28): 이제 스크롤 없이 바로 보인다
      await mouseClick('time_19_30', 2, 4);
      expect(find.text('12월 28일 오후 7시 30분으로 정하기'), findsOneWidget);
      await mouseClick('time_custom', 3, 3);
      await mouseClick('step_plus', 3, 3);
      expect(find.text('12월 28일 오후 8시로 정하기'), findsOneWidget);
    });

    testWidgets('오늘을 고르거나 바꿔도 날짜 줄이 움직이지 않는다', (tester) async {
      await _open(tester);
      final before = tester.getTopLeft(find.byKey(const ValueKey('day_0'))).dy;
      await tester.tap(find.byKey(const ValueKey('day_0'))); // 오늘: 안내 문구가 나타난다
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(const ValueKey('day_0'))).dy, before);
      await tester.tap(find.byKey(const ValueKey('day_1')));
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(const ValueKey('day_0'))).dy, before);
    });

    testWidgets('시트가 떠 있는 동안만 뒤의 지도(iframe) 클릭을 막는다(#74)', (tester) async {
      var applied = 0;
      var restored = 0;
      final oldApply = PlatformViewShield.applyHook;
      final oldRestore = PlatformViewShield.restoreHook;
      PlatformViewShield.applyHook = () => applied++;
      PlatformViewShield.restoreHook = () => restored++;
      addTearDown(() {
        PlatformViewShield.applyHook = oldApply;
        PlatformViewShield.restoreHook = oldRestore;
      });
      await _open(tester);
      expect(applied, 1);
      expect(restored, 0);
      await tester.tap(find.byKey(const ValueKey('sheet_close')));
      await tester.pumpAndSettle();
      expect(restored, 1);
      expect(PlatformViewShield.depth, 0);
    });

    testWidgets('시트 바깥(어두운 곳)을 누르면 닫힌다', (tester) async {
      await _open(tester);
      expect(find.text('언제 만날까요?'), findsOneWidget);
      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      expect(find.text('언제 만날까요?'), findsNothing);
    });

    testWidgets('Esc 로 닫힌다', (tester) async {
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('언제 만날까요?'), findsNothing);
    });

    testWidgets('닫기(X) 버튼으로 값 없이 닫을 수 있다', (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('sheet_close')));
      await tester.pumpAndSettle();
      expect(find.text('언제 만날까요?'), findsNothing);
    });

    testWidgets('360px 에서도 날짜 줄 한 칸은 44px 이상이다', (tester) async {
      await _open(tester);
      tester.view.physicalSize = const Size(360 * 2, 800 * 2);
      await tester.pumpAndSettle();
      for (final k in ['day_0', 'day_6', 'day_7', 'day_13']) {
        final size = tester.getSize(find.byKey(ValueKey(k)));
        expect(size.width, greaterThanOrEqualTo(44), reason: k);
        expect(size.height, greaterThanOrEqualTo(44), reason: k);
      }
    });

    testWidgets('360px 에서도 달력 날짜 칸은 44px 이상이다', (tester) async {
      await _open(tester);
      tester.view.physicalSize = const Size(360 * 2, 800 * 2);
      await tester.pumpAndSettle();
      await tester.tap(find.text('날짜 직접 정하기'));
      await tester.pumpAndSettle();
      final size = tester.getSize(find.byKey(const ValueKey('cal_12_20')));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    });

    testWidgets('달력은 이번 달보다 앞으로 못 간다', (tester) async {
      await _open(tester);
      await tester.tap(find.text('날짜 직접 정하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cal_prev')));
      await tester.pump();
      expect(find.text('2026년 12월'), findsOneWidget);
    });

    testWidgets('시각 직접 정하기: 오늘은 지금 이후부터 30분씩', (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('day_0')));
      await tester.tap(find.byKey(const ValueKey('time_custom')));
      await tester.pump();
      expect(find.byKey(const ValueKey('step_value')), findsOneWidget);
      expect(stepValue(tester), '오후 7:30');
      // 더 이르게는 못 간다
      await tester.tap(find.byKey(const ValueKey('step_minus')));
      await tester.pump();
      expect(stepValue(tester), '오후 7:30');
      await tester.tap(find.byKey(const ValueKey('step_plus')));
      await tester.pump();
      expect(stepValue(tester), '오후 8:00');
      expect(find.text('12월 15일 오후 8시로 정하기'), findsOneWidget);
    });

    testWidgets('내일은 이른 시각도 직접 고른다', (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('day_1')));
      await tester.tap(find.byKey(const ValueKey('time_custom')));
      await tester.pump();
      expect(stepValue(tester), '오후 7:00');
      for (var i = 0; i < 24; i++) {
        await tester.tap(find.byKey(const ValueKey('step_minus')));
        await tester.pump();
      }
      expect(stepValue(tester), '오전 7:00');
    });

    testWidgets('정하기를 누르면 고른 날짜·시각을 돌려준다', (tester) async {
      MeetupScheduleChoice? got;
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                got = await MeetupScheduleSheet.show(ctx, now: _now);
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('day_2')));
      await tester.tap(find.byKey(const ValueKey('time_21_0')));
      await tester.pump();
      await tester.tap(OomuCta());
      await tester.pumpAndSettle();
      expect(got, isNotNull);
      expect(got!.date, DateTime(2026, 12, 17));
      expect(got!.time, const TimeOfDay(hour: 21, minute: 0));
    });

    testWidgets('이미 고른 값으로 열면 그대로 보인다', (tester) async {
      await _open(tester,
          date: DateTime(2026, 12, 18),
          time: const TimeOfDay(hour: 19, minute: 30));
      expect(find.text('12월 18일 오후 7시 30분으로 정하기'), findsOneWidget);
    });

    testWidgets('이미 지난 값으로 열면 비우고 다시 고르게 한다', (tester) async {
      await _open(tester,
          date: DateTime(2026, 12, 15),
          time: const TimeOfDay(hour: 12, minute: 0));
      expect(find.text('시간을 골라 주세요'), findsOneWidget);
    });
  });
}
