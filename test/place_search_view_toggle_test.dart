import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/place_search_map_modal.dart';

/// #17 장소 검색 화면: [목록 | 지도] 토글이 목록과 지도를 번갈아 보여 주는지.
void main() {
  testWidgets('목록 기본, 지도 탭하면 지도 칸만 보이고 다시 목록으로 돌아온다', (tester) async {
    tester.view.physicalSize = const Size(600 * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: PlaceSearchMapModal(initialLatLng: null),
        ),
      ),
    ));
    await tester.pump();

    // 기본은 목록 보기: 토글 두 칸이 있고, 지도 자리(안내 문구)는 없다.
    expect(find.text('목록 0곳'), findsOneWidget);
    expect(find.text('지도'), findsOneWidget);
    expect(find.text('네이버에서 장소를 검색해 선택해 주세요.'), findsNothing);

    await tester.tap(find.text('지도'));
    await tester.pump();
    // 지도 보기: 검색 전 안내 문구가 지도 자리에 보인다.
    expect(find.text('네이버에서 장소를 검색해 선택해 주세요.'), findsOneWidget);

    await tester.tap(find.text('목록 0곳'));
    await tester.pump();
    expect(find.text('네이버에서 장소를 검색해 선택해 주세요.'), findsNothing);
  });
}
