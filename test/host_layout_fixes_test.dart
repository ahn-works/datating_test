import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_host_screen.dart';
import 'package:oomu_app/ui/oomu_button.dart';
import 'package:oomu_app/data/oomu_categories.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';
import 'package:oomu_app/utils/public_spaces.dart';
import 'package:oomu_app/widgets/balanced_text.dart';
import 'package:oomu_app/widgets/public_space_views.dart';

/// 이슈 #110 B안 검수에서 나온 결함의 회귀 테스트(키보드·좁은 화면·글자 크게).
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

  Future<void> open(WidgetTester tester,
      {Size size = const Size(360, 3000),
      double textScale = 1,
      OOMUHostScreen screen = const OOMUHostScreen()}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final before = globalData.userLocation.value;
    addTearDown(() {
      globalData.userLocation.value = before;
      globalData.currentUserId.value = 'guest';
    });
    globalData.currentUserId.value = 'u1';
    globalData.userLocation.value = '여수시 화장동';
    await tester.pumpWidget(MaterialApp(
        theme: OomuUiHelpers.buildTheme(), home: screen));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder field(String hint) => find.byWidgetPredicate(
      (w) => w is TextField && (w.decoration?.hintText ?? '').contains(hint));

  ScrollController formScroll(WidgetTester tester) => tester
      .widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first)
      .controller!;

  bool truncated(WidgetTester tester, String text) => tester
      .renderObject<RenderParagraph>(find.descendant(
          of: find.text(text), matching: find.byType(RichText)))
      .didExceedMaxLines;

  for (final row in ['취향', '분위기·태그', '참여 인원']) {
    testWidgets('$row 시트를 닫아도 키보드가 다시 뜨지 않고 화면 위치가 그대로다',
        (tester) async {
      await open(tester, size: const Size(390, 700));
      await tester.showKeyboard(field('퇴근 후 동네에서'));
      await tester.pump();
      await tester.ensureVisible(find.text(row));
      await settle(tester);
      final offset = formScroll(tester).offset;
      await tester.tap(find.text(row));
      await settle(tester);
      Navigator.of(tester.element(find.byType(OOMUHostScreen))).pop();
      await settle(tester);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(formScroll(tester).offset, moreOrLessEquals(offset, epsilon: 1));
      await close(tester);
    });
  }

  for (final c in [
    (width: 360.0, scale: 1.0),
    (width: 390.0, scale: 1.0),
    (width: 430.0, scale: 1.3),
  ]) {
    testWidgets('${c.width.toInt()}폭 글자 ${c.scale}배에서 장소 이름이 잘리지 않는다',
        (tester) async {
      await open(tester, size: Size(c.width, 3000), textScale: c.scale);
      const name = '스타벅스 여수여서점';
      await tester.enterText(field('장소 이름이나 주소'), name);
      await tester.pump(const Duration(seconds: 1));
      final editable = tester.state<EditableTextState>(find.descendant(
          of: field('장소 이름이나 주소'), matching: find.byType(EditableText)));
      final painter = TextPainter(
          text: TextSpan(text: name, style: editable.widget.style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(c.scale))
        ..layout();
      expect(editable.renderEditable.size.width,
          greaterThanOrEqualTo(painter.width));
      painter.dispose();
      await close(tester);
    });
  }

  testWidgets('긴 주소와 거리가 잘리지 않는다', (tester) async {
    await open(tester);
    await tester.enterText(field('퇴근 후 동네에서'), '토익 스터디');
    await tester.pump(const Duration(seconds: 1));
    const space = PublicSpace(
        id: '1',
        name: '둔덕동주민센터 본관3층',
        address: '전라남도 여수시 좌수영로 509번길 12-3',
        lat: 34.77,
        lng: 127.69,
        meters: 300,
        reserveUrl: 'https://x.kr');
    tester
        .widget<PublicSpacePicker>(find.byType(PublicSpacePicker))
        .onSelect(space);
    await tester.pump(const Duration(seconds: 1));
    final caption = find.byKey(const ValueKey('placeCaption'));
    expect(caption, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: caption, matching: find.byType(RichText)));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.widget<Text>(caption).data, contains('좌수영로 509번길'));
    await close(tester);
  });

  for (final scale in [1.0, 1.3, 1.5, 2.0]) {
    testWidgets('글자 $scale배: 양식과 취향 시트에 넘침이 없고 여섯 대분류가 다 보인다',
        (tester) async {
      await open(tester, size: const Size(360, 1600), textScale: scale);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('취향'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      for (final cat in OOMUCategoryData.mainCategories) {
        final card = find.byKey(ValueKey('mainCat:${cat.name}'));
        expect(card, findsOneWidget, reason: cat.name);
        final rect = tester.getRect(card);
        expect(rect.left, greaterThanOrEqualTo(0), reason: cat.name);
        expect(rect.right, lessThanOrEqualTo(360), reason: cat.name);
      }
      await close(tester);
    });

    testWidgets('글자 $scale배: 날짜·시각·사진 줄이 잘리지 않는다', (tester) async {
      await open(tester, textScale: scale);
      for (final label in ['날짜 선택', '시간 선택', '대표 사진 추가 (선택)']) {
        expect(truncated(tester, label), isFalse, reason: label);
      }
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('글자 $scale배: 고른 날짜·시각이 잘리지 않는다', (tester) async {
      await open(tester);
      await tester.tap(find.text('날짜 선택'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('day_1')));
      await tester.pumpAndSettle();
      await tester.tap(find
          .byWidgetPredicate((w) {
            final key = w.key;
            return key is ValueKey<String> &&
                key.value.startsWith('time_') &&
                key.value != 'time_custom';
          })
          .first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(OomuButton));
      await tester.pumpAndSettle();
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pump(const Duration(seconds: 1));
      final picked = find.byWidgetPredicate((w) =>
          w is Text &&
          RegExp(r'^(\d+월 \d+일|(오전|오후) \d+:\d\d)$').hasMatch(w.data ?? ''));
      expect(picked, findsNWidgets(2));
      for (final text in tester.widgetList<Text>(picked)) {
        expect(truncated(tester, text.data!), isFalse, reason: text.data);
      }
      await close(tester);
    });
  }

  for (final c in [
    (width: 320.0, scale: 1.5),
    (width: 320.0, scale: 2.0),
    (width: 360.0, scale: 2.0),
  ]) {
    testWidgets('${c.width.toInt()}폭 글자 ${c.scale}배: 줄 값이 잘리거나 어절 중간에서 끊기지 않는다',
        (tester) async {
      await open(tester, size: Size(c.width, 3000), textScale: c.scale);
      Finder shown(String value) => find.byWidgetPredicate(
          (w) =>
          w is Text &&
          BalancedText.restore(w.data ?? '').replaceAll('\n', ' ') == value);
      expect(truncated(tester, tester
          .widget<Text>(shown('일상 & 푸드 · 동네 맛집 & 소셜 다이닝'))
          .data!), isFalse);
      for (final value in ['성별 무관', '20대~30대', '각자 결제']) {
        final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
            of: shown(value), matching: find.byType(RichText)));
        expect(paragraph.size.height, lessThan(15 * c.scale * 2),
            reason: '$value 는 한 줄이어야 한다');
      }
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('320폭 글자 2.0배: 사진 줄은 띄어쓰기에서만 줄을 바꾼다', (tester) async {
    await open(tester, size: const Size(320, 3000), textScale: 2);
    expect(find.text('대표 사진 추가\n(선택)'), findsOneWidget);
    await close(tester);
  });

  testWidgets('대분류를 바꿔도 전에 고른 태그를 시트에서 해제할 수 있다', (tester) async {
    await open(tester);
    await tester.tap(find.text('분위기·태그'));
    await settle(tester);
    final tag =
        (tester.widget<ActionChip>(find.byType(ActionChip).first).label as Text)
            .data!;
    await tester.tap(find.widgetWithText(ActionChip, tag));
    await settle(tester);
    await tester.tap(find.text('다 골랐어요'));
    await settle(tester);
    expect(find.text('태그 1개'), findsOneWidget);

    await tester.tap(find.text('취향'));
    await settle(tester);
    await tester.tap(find.byKey(
        ValueKey('mainCat:${OOMUCategoryData.mainCategories[1].name}')));
    await settle(tester);
    await tester.tap(find.text('다 골랐어요'));
    await settle(tester);

    await tester.tap(find.text('분위기·태그'));
    await settle(tester);
    expect(find.widgetWithText(ActionChip, tag), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, tag));
    await settle(tester);
    await tester.tap(find.text('다 골랐어요'));
    await settle(tester);
    expect(find.text('선택 안 함'), findsOneWidget);
    await close(tester);
  });

  testWidgets('키보드가 떠도 소개 오류가 아래 버튼에 가리지 않는다', (tester) async {
    await open(tester, size: const Size(360, 740));
    await tester.enterText(field('퇴근 후 동네에서'), '저녁 산책');
    await tester.tap(find.text('일정 협의'));
    await tester.enterText(field('장소 이름이나 주소'), '이순신공원');
    await tester.pump(const Duration(seconds: 1));
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tester.tap(find.widgetWithText(ElevatedButton, '모임 열기'));
    await tester.pump();
    // 소개 칸에 커서가 가면서 키보드가 올라온다.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await settle(tester);
    await settle(tester);
    final error = find.text('상세 소개를 입력해 주세요.');
    expect(error, findsOneWidget);
    expect(tester.getBottomLeft(error).dy,
        lessThanOrEqualTo(
            tester.getTopLeft(find.widgetWithText(ElevatedButton, '모임 열기')).dy -
                8));
    await close(tester);
  });
}
