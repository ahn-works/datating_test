import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_community_section.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';
import 'package:oomu_app/widgets/oomu_discovery_lifestyle_hub.dart';

/// #193 — 안드로이드는 상태바 뒤까지 앱을 그린다. 앱바가 없는 커뮤니티·발견 탭에서
/// 글이 시계·배터리와 겹쳤다. 두 탭의 스크롤 영역은 상태바 아래에서 시작해야 한다.
void main() {
  const statusBar = 44.0;

  for (final tab in const ['커뮤니티', '발견']) {
    testWidgets('#193 $tab 탭은 상태바 아래에서 시작한다', (tester) async {
      await mockNetworkImagesFor(() async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.padding = const FakeViewPadding(top: statusBar);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
            theme: OomuUiHelpers.buildTheme(), home: const OOMUHomeScreen()));
        await tester.pump(const Duration(milliseconds: 500));

        await tester.tap(find.descendant(
            of: find.byType(BottomNavigationBar), matching: find.text(tab)));
        await tester.pump(const Duration(milliseconds: 500));

        final area = tab == '커뮤니티'
            ? find.byType(HomeCommunitySection)
            : find.ancestor(
                of: find.byType(OomuDiscoveryLifestyleHub),
                matching: find.byType(ListView));
        expect(tester.getTopLeft(area.first).dy, greaterThanOrEqualTo(statusBar));
        await tester.pump(const Duration(seconds: 20));
      });
    });
  }
}
