import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/oomu_scroll_behavior.dart';

Widget _app() => MaterialApp(
      scrollBehavior: oomuScrollBehavior(),
      home: Scaffold(
        body: ListView(
          children: List.generate(
            6,
            (i) => SizedBox(height: 300, child: Text('행 $i')),
          ),
        ),
      ),
    );

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

// ListView 가 AlwaysScrollable 을 겹쳐 씌우므로, 물리 체인 안에 늘어남 물리가 있는지 본다.
bool _hasBouncing(ScrollPhysics? p) {
  for (var cur = p; cur != null; cur = cur.parent) {
    if (cur is BouncingScrollPhysics) return true;
  }
  return false;
}

void main() {
  group('앱 공통 스크롤 설정', () {
    testWidgets('안드로이드에서도 스크롤 끝에서 늘어났다 돌아온다', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await tester.pumpWidget(_app());

      expect(_hasBouncing(_position(tester).physics), isTrue);

      // 맨 위에서 아래로 끌면 안드로이드 기본(멈춤)이면 0 에서 멈춘다.
      // 늘어났다 돌아오는 설정이면 놓기 전까지 0 보다 작아진다.
      final gesture = await tester.startGesture(const Offset(200, 200));
      await gesture.moveBy(const Offset(0, 120));
      await tester.pump();
      expect(_position(tester).pixels, lessThan(0));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, 0); // 놓으면 제자리로 돌아온다
    });

    testWidgets('안드로이드 기본 끝 효과(빛 번짐·늘어남)가 겹쳐 붙지 않는다', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await tester.pumpWidget(_app());

      expect(find.byType(GlowingOverscrollIndicator), findsNothing);
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    });

    test('터치·마우스·트랙패드·펜으로 끌 수 있다(기존 설정 유지)', () {
      final devices = oomuScrollBehavior().dragDevices;
      expect(devices, containsAll(<PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      }));
    });
  });
}
