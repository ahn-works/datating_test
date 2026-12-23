import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_discovery_section.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

/// #130 — 홈에만 있는 '+' 가 메뉴바를 좁혀서, 다른 탭의 MY 자리에 '+' 가 왔다.
/// B안: 메뉴바는 모든 탭에서 같은 자리, '+' 는 그 위에 띄운다.
void main() {
  for (final size in const [Size(360, 640), Size(390, 844)]) {
    testWidgets('#130 ${size.width.toInt()}폭: 탭을 바꿔도 MY 자리가 그대로다',
        (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
            theme: OomuUiHelpers.buildTheme(),
            home: const OOMUHomeScreen()));
        await tester.pump(const Duration(milliseconds: 500));

        final plus = find.byTooltip('새 모임 열기');
        final bar = find.byType(BottomNavigationBar);
        final myOnHome = tester.getCenter(find.descendant(
            of: bar, matching: find.text('MY')));
        final barRect = tester.getRect(bar);
        final plusRect = tester.getRect(plus);

        // '+' 는 메뉴바 위, 오른쪽 끝을 맞춘다(겹치지 않는다)
        expect(plusRect.bottom, lessThanOrEqualTo(barRect.top - 8));
        expect(plusRect.right, closeTo(size.width - 16, 1.5));

        await tester.tap(find.descendant(
            of: bar, matching: find.text('커뮤니티')));
        await tester.pump(const Duration(milliseconds: 500));

        expect(plus, findsNothing);
        final myOnOther = tester.getCenter(find.descendant(
            of: bar, matching: find.text('MY')));
        expect(myOnOther.dx, closeTo(myOnHome.dx, 0.5));
        expect(tester.getRect(bar).width, closeTo(barRect.width, 0.5));
      });
    });

    testWidgets('#130 ${size.width.toInt()}폭: 목록 끝까지 내리면 마지막 내용이 + 에 안 가린다',
        (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
            theme: OomuUiHelpers.buildTheme(),
            home: const OOMUHomeScreen()));
        await tester.pump(const Duration(milliseconds: 500));

        final list = find.byType(CustomScrollView).first;
        for (var i = 0; i < 8; i++) {
          await tester.drag(list, const Offset(0, -600));
          await tester.pump(const Duration(milliseconds: 300));
        }

        final lastContent = tester.getRect(find.byType(HomeDiscoverySection));
        final plusRect = tester.getRect(find.byTooltip('새 모임 열기'));
        expect(lastContent.bottom, lessThanOrEqualTo(plusRect.top));
      });
    });
  }
}
