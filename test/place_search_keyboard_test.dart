import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/place_search_map_modal.dart';

/// #17 장소 검색 화면: 폰에서 키보드가 올라와도 목록이 2~3줄로 줄거나 키보드에 가리지 않는다.
///
/// Flutter 웹은 키보드가 올라올 때 기기에 따라 다르게 알려 준다(엔진 소스 확인).
///  - 안드로이드: 화면 높이 자체가 줄어든다(viewInsets 0).
///  - iOS: 화면 높이는 그대로, 키보드 높이가 viewInsets.bottom 으로 따로 온다.
/// 모달은 앱에서 showModalBottomSheet 로 열리므로(Scaffold 밖) 같은 방식으로 연다.
///
/// 화면 폭을 480 으로 둔 건 테스트 기본 글꼴(한글이 넓다)에서 헤더가 넘치는 걸 피하려는 것이다.
/// 실제 폰 글꼴에서는 360px 폭에서도 맞는 것을 브라우저로 확인했다.
void main() {
  const keyboardAreaMinListHeight = 260.0; // 행 하나가 약 72px → 3~4줄

  Future<void> openModal(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showModalBottomSheet<PlaceSearchResult>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => const PlaceSearchMapModal(),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('iOS 식: 키보드 높이(viewInsets)가 따로 올 때 시트가 키보드 위로 올라가 목록이 가려지지 않는다',
      (tester) async {
    tester.view.physicalSize = const Size(480 * 3, 860 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    addTearDown(tester.view.reset);

    await openModal(tester);

    final list = tester.getRect(find.byType(ListView));
    expect(list.bottom, lessThanOrEqualTo(860 - 300 + 0.5),
        reason: '목록 아래쪽이 키보드(아래쪽 300px)에 가리면 4번째 줄부터 못 누른다');
    expect(list.height, greaterThanOrEqualTo(keyboardAreaMinListHeight),
        reason: '키보드가 올라와도 목록이 3~4줄 이상 보여야 한다');
  });

  testWidgets('안드로이드 식: 키보드 때문에 화면이 낮아져도(520px) 검색창을 누르면 목록이 충분히 남는다',
      (tester) async {
    tester.view.physicalSize = const Size(480 * 3, 520 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await openModal(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();

    final list = tester.getRect(find.byType(ListView));
    expect(list.height, greaterThanOrEqualTo(keyboardAreaMinListHeight),
        reason: '아래 확정 영역이 화면을 차지해 목록이 2~3줄만 남으면 안 된다');
  });

  testWidgets('고른 장소가 없고 키보드가 올라와 있으면 확정 영역을 숨기고, 검색 버튼으로 키보드를 내리면 다시 보인다',
      (tester) async {
    tester.view.physicalSize = const Size(480 * 3, 520 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await openModal(tester);
    expect(find.text('이 위치로 장소 설정하기'), findsOneWidget,
        reason: '키보드가 없으면 확정 버튼이 보인다(눌림은 장소를 고른 뒤)');

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('이 위치로 장소 설정하기'), findsNothing,
        reason: '키보드가 올라와 있는 동안은 목록 자리를 넓힌다');

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse,
        reason: '키보드의 검색 버튼을 누르면 키보드가 내려가 목록 전체를 볼 수 있다');
    expect(find.text('이 위치로 장소 설정하기'), findsOneWidget);
  });

  testWidgets('지도 탭을 누르면 키보드가 내려간다', (tester) async {
    tester.view.physicalSize = const Size(480 * 3, 860 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await openModal(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.text('지도'));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
