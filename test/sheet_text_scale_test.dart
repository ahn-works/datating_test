import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_host_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';
import 'package:oomu_app/widgets/meetup_schedule_sheet.dart';

/// #197 — 글자를 크게 하면(360폭) 모임 일정 시트와 참여 조건 선택 시트가 아래로 넘치던 것.
/// 글자 폭이 실제와 같아야 하므로 Pretendard 를 읽어 들인다.
void main() {
  setUpAll(() async {
    final loader = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      final bytes =
          File('assets/fonts/Pretendard-$weight.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  void phone(WidgetTester tester, double textScale, {double height = 740}) {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  group('모임 일정 시트', () {
    for (final scale in [1.5, 2.0]) {
      testWidgets('360폭 글자 $scale배에서 넘치지 않는다 (달력 접힘·펼침)', (tester) async {
        phone(tester, scale);
        await tester.pumpWidget(MaterialApp(
          theme: OomuUiHelpers.buildTheme(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: TextButton(
                  onPressed: () => MeetupScheduleSheet.show(ctx,
                      now: DateTime(2026, 12, 15, 19, 10)),
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '처음 열었을 때');

        // 달력을 펼친다
        expect(find.text('날짜 직접 정하기'), findsOneWidget);
        await tester.ensureVisible(find.text('날짜 직접 정하기'));
        await tester.tap(find.text('날짜 직접 정하기'));
        await tester.pumpAndSettle();
        expect(find.text('달력 닫기'), findsOneWidget, reason: '달력이 펼쳐졌다');
        expect(tester.takeException(), isNull, reason: '달력을 펼쳤을 때');

        // 시각 직접 정하기(스테퍼)를 연다
        final custom = find.byKey(const ValueKey('time_custom'));
        await tester.ensureVisible(custom);
        await tester.tap(custom);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('step_value')), findsOneWidget,
            reason: '시각 스테퍼가 열렸다');
        expect(tester.takeException(), isNull, reason: '시각 스테퍼를 열었을 때');
      });
    }
  });

  group('참여 조건 선택 시트', () {
    for (final entry in {
      '참여 인원': '참여 인원',
      '성별 제한': '성별 제한',
      '연령대': '연령대',
      '비용 안내': '비용 안내',
    }.entries) {
      for (final scale in [1.5, 2.0]) {
        testWidgets('${entry.key} 시트: 360폭 글자 $scale배에서 넘치지 않고 끝 항목까지 닿는다',
            (tester) async {
          phone(tester, scale);
          final before = globalData.userLocation.value;
          addTearDown(() {
            globalData.userLocation.value = before;
            globalData.currentUserId.value = 'guest';
          });
          globalData.currentUserId.value = 'u1';
          globalData.userLocation.value = '여수시 화장동';
          await tester.pumpWidget(MaterialApp(
              theme: OomuUiHelpers.buildTheme(),
              home: const OOMUHostScreen()));
          await tester.pump(const Duration(seconds: 1));
          final row = find.text(entry.value);
          await tester.ensureVisible(row.first);
          await tester.pump();
          await tester.tap(row.first);
          await tester.pumpAndSettle();
          expect(
              find.descendant(
                  of: find.byType(BottomSheet),
                  matching: find.text(entry.value)),
              findsOneWidget,
              reason: '시트가 열렸다(제목이 시트 안에 있다)');
          expect(tester.takeException(), isNull);
          // 마지막 항목을 누를 수 있어야 한다(시트 안에서 스크롤로라도)
          final last = {
            '참여 인원': null,
            '성별 제한': '남성만',
            '연령대': '30대~40대',
            '비용 안내': '실비 별도 안내',
          }[entry.key];
          if (last != null) {
            final item = find.text(last);
            expect(item, findsOneWidget);
            await tester.ensureVisible(item);
            await tester.pump();
            expect(tester.takeException(), isNull);
          }
        });
      }
    }
  });
}
