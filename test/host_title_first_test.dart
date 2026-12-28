import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_host_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/widgets/balanced_text.dart';
import 'package:oomu_app/widgets/naver_map_view.dart';

/// 이슈 #110 B안: 제목·언제·어디서를 먼저 쓰고, 취향·태그는 한 줄로 접는다.
void main() {
  tearDown(() => globalData.currentUserId.value = 'guest');

  Future<void> open(WidgetTester tester,
      {Size size = const Size(390, 3000), OOMUHostScreen? screen}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    globalData.currentUserId.value = 'u1';
    await tester
        .pumpWidget(MaterialApp(home: screen ?? const OOMUHostScreen()));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  // 줄 값은 어절 줄바꿈용 보이지 않는 글자가 들어가므로 원문으로 되돌려 비교한다.
  Finder shown(String text) => find.byWidgetPredicate(
      (w) =>
          w is Text &&
          BalancedText.restore(w.data ?? '').replaceAll('\n', ' ') == text);

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('제목 → 언제 → 어디서 → 모임 종류 → 참여 조건 → 소개 → 사진 순서다', (tester) async {
    await open(tester);
    expect(find.text('새 모임 열기'), findsOneWidget);
    final labels = [
      '제목',
      '언제',
      '어디서',
      '모임 종류',
      '참여 조건',
      '소개',
      '대표 사진 추가 (선택)',
    ];
    final ys = [for (final label in labels) top(tester, label)];
    expect(ys, [...ys]..sort());
    await close(tester);
  });

  testWidgets('취향은 줄을 눌러 고르고, 고른 값이 줄에 보인다', (tester) async {
    await open(tester);
    // 접혀 있어 처음에는 대분류 카드가 보이지 않는다.
    expect(find.text('어떤 취향의 모임인가요?'), findsNothing);
    expect(shown('일상 & 푸드 · 동네 맛집 & 소셜 다이닝'), findsOneWidget);

    await tester.tap(find.text('취향'));
    await settle(tester);
    expect(find.text('어떤 취향의 모임인가요?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '카페 & 디저트'));
    await settle(tester);
    // 시트 안의 선택 표시가 바로 바뀐다.
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '카페 & 디저트'))
            .selected,
        isTrue);
    await tester.tap(find.text('다 골랐어요'));
    await settle(tester);
    expect(find.text('어떤 취향의 모임인가요?'), findsNothing);
    expect(shown('일상 & 푸드 · 카페 & 디저트'), findsOneWidget);
    await close(tester);
  });

  testWidgets('분위기·태그는 줄을 눌러 고르고, 고른 것이 줄에 요약된다', (tester) async {
    await open(tester);
    expect(find.text('선택 안 함'), findsOneWidget);
    await tester.tap(find.text('분위기·태그'));
    await settle(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '오늘 번개'));
    await settle(tester);
    await tester.tap(find.byType(ActionChip).first);
    await settle(tester);
    await tester.tap(find.text('다 골랐어요'));
    await settle(tester);
    expect(find.text('오늘 번개 · 태그 1개'), findsOneWidget);
    await close(tester);
  });

  testWidgets('아래로 내린 채 빈 양식을 내면 첫 오류(제목)가 보인다', (tester) async {
    await open(tester, size: const Size(390, 700));
    final scroll = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first)
        .controller!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, '모임 열기'));
    await settle(tester);
    await settle(tester);
    final error = find.text('모임 제목을 입력해 주세요.');
    expect(error, findsOneWidget);
    final y = tester.getTopLeft(error).dy;
    expect(y, greaterThan(0));
    expect(y, lessThan(600));
    await close(tester);
  });

  testWidgets('장소를 골라도 지도 그림은 없고 주소·거리만 글로 보인다', (tester) async {
    await open(tester,
        screen: const OOMUHostScreen(
            initialLocation: '여수 이순신공원',
            initialLat: 34.76,
            initialLng: 127.66));
    expect(find.byType(NaverMapView), findsNothing);
    await close(tester);
  });
}
