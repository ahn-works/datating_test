import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/pinned_header_clip.dart';

/// #275: 웹 지도(iframe)가 고정 상단바 뒤로 지나갈 때 뒤로가기 클릭을 가로채던 것.
/// 상단바에 가린 만큼 지도를 잘라내면 그 자리의 클릭은 상단바로 간다.
void main() {
  const statusBar = 24.0;
  const header = statusBar + kToolbarHeight; // 80
  final controller = ScrollController();

  Future<void> pump(WidgetTester tester, {required bool enabled}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 640);
    tester.view.padding = const FakeViewPadding(top: statusBar);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CustomScrollView(controller: controller, slivers: [
          const SliverAppBar(pinned: true),
          const SliverToBoxAdapter(child: SizedBox(height: 300)),
          SliverToBoxAdapter(
            child: PinnedHeaderClip(
              enabled: enabled,
              child: const SizedBox(key: ValueKey('map'), height: 200),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 1500)),
        ]),
      ),
    ));
  }

  /// 화면에 실제로 남는 지도 영역의 위쪽(화면 좌표). 다 가리면 null.
  double? visibleTop(WidgetTester tester) {
    final box = tester.renderObject<RenderClipRect>(find.descendant(
        of: find.byType(PinnedHeaderClip), matching: find.byType(ClipRect)));
    final clip = box.clipper!.getClip(box.size);
    if (clip.isEmpty) return null;
    return box.localToGlobal(clip.topLeft).dy;
  }

  testWidgets('상단바에 가린 만큼만 잘리고, 안 가리면 그대로다', (tester) async {
    await pump(tester, enabled: true);
    // 지도 위쪽 = 80 + 300 = 380, 안 가림
    expect(visibleTop(tester), 380);

    controller.jumpTo(400); // 지도 위쪽 -20, 아래쪽 180
    await tester.pump();
    expect(visibleTop(tester), header);

    controller.jumpTo(550); // 지도 아래쪽 30 → 상단바 뒤에 다 숨음
    await tester.pump();
    expect(visibleTop(tester), isNull);

    controller.jumpTo(0);
    await tester.pump();
    expect(visibleTop(tester), 380);
  });

  testWidgets('스크롤하면 자른 자리를 다시 그린다', (tester) async {
    await pump(tester, enabled: true);
    final box = tester.renderObject<RenderClipRect>(find.descendant(
        of: find.byType(PinnedHeaderClip), matching: find.byType(ClipRect)));
    controller.jumpTo(400);
    await tester.pump();
    // 지도 위쪽 -20, 상단바 아래쪽 80 → 위에서 100 만큼 잘라 그린다.
    expect(box, paints..clipRect(rect: const Rect.fromLTRB(0, 100, 390, 200)));
  });

  testWidgets('끄면(앱) 아무것도 끼우지 않는다', (tester) async {
    await pump(tester, enabled: false);
    expect(
        find.descendant(
            of: find.byType(PinnedHeaderClip), matching: find.byType(ClipRect)),
        findsNothing);
  });

  test('모임 상세의 지도는 이 위젯으로 감싼다', () {
    final s = File('lib/screens/oomu_detail_screen.dart').readAsStringSync();
    final i = s.indexOf('Widget _buildMapSection(');
    final seg = s.substring(i, s.indexOf('NaverMapView(', i));
    expect(seg.contains('PinnedHeaderClip('), isTrue);
  });
}
