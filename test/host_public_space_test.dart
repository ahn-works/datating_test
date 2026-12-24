import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_host_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/public_spaces.dart';
import 'package:oomu_app/widgets/public_space_views.dart';

/// 이슈 #165: 모임 열기에서 공공 공간을 고른 뒤 장소를 고치면 예약 안내가 사라진다.
void main() {
  tearDown(() => globalData.currentUserId.value = 'guest');

  testWidgets('장소 글자를 고쳤다가 되돌려도 고른 상태로 남지 않는다', (tester) async {
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    globalData.currentUserId.value = 'u1';
    await tester.pumpWidget(const MaterialApp(home: OOMUHostScreen()));
    await tester.pump(const Duration(seconds: 1));

    final title = find.byWidgetPredicate((w) =>
        w is TextField && (w.decoration?.hintText ?? '').contains('퇴근 후 동네에서'));
    await tester.enterText(title, '토익 스터디');
    await tester.pump(const Duration(seconds: 1));
    PublicSpacePicker picker() =>
        tester.widget<PublicSpacePicker>(find.byType(PublicSpacePicker));
    const space = PublicSpace(
        id: '1',
        name: '둔덕동주민센터 본관3층',
        address: '전남 여수시 좌수영로 509',
        lat: 34.77,
        lng: 127.69,
        meters: 300,
        reserveUrl: 'https://x.kr');
    picker().onSelect(space);
    await tester.pump(const Duration(seconds: 1));
    expect(picker().selected, space);

    final place = find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == space.placeLabel);
    await tester.enterText(place, '${space.placeLabel}1');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
        find.byWidgetPredicate((w) =>
            w is TextField && w.controller?.text == '${space.placeLabel}1'),
        space.placeLabel);
    await tester.pump(const Duration(milliseconds: 100));
    expect(picker().selected, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
