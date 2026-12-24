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

  // 안티 검수 FAIL(9f737fc): 홈 [+] 는 장소 칸에 내 동네를 좌표와 함께 미리 채운다.
  // 그걸 '이미 고른 장소'로 봐서, × 로 비우기 전에는 공공 공간이 뜨지 않았다.
  group('장소가 미리 채워져 있을 때', () {
    Future<void> open(WidgetTester tester, String place, String title) async {
      tester.view.physicalSize = const Size(390, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final before = globalData.userLocation.value;
      addTearDown(() => globalData.userLocation.value = before);
      globalData.currentUserId.value = 'u1';
      globalData.userLocation.value = '여수시 화장동';
      await tester.pumpWidget(MaterialApp(
          home: OOMUHostScreen(
              initialLocation: place, initialLat: 34.76, initialLng: 127.66)));
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(
          find.byWidgetPredicate((w) =>
              w is TextField &&
              (w.decoration?.hintText ?? '').contains('퇴근 후 동네에서')),
          title);
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('내 동네 이름뿐이면 스터디 모임에 공공 공간을 권한다', (tester) async {
      await open(tester, '여수시 화장동', '토익 스터디');
      expect(find.byType(PublicSpacePicker), findsOneWidget);
      await close(tester);
    });

    testWidgets('장소 칸이 비어 있고 좌표만 있으면(지도 현재 위치) 공공 공간을 권한다', (tester) async {
      await open(tester, '', '토익 스터디');
      expect(find.byType(PublicSpacePicker), findsOneWidget);
      await close(tester);
    });

    testWidgets('실제 가게를 골라 들어왔으면 권하지 않는다', (tester) async {
      await open(tester, '여수 이순신공원', '토익 스터디');
      expect(find.byType(PublicSpacePicker), findsNothing);
      await close(tester);
    });

    testWidgets('내 동네 이름뿐이어도 산책 모임이면 권하지 않는다', (tester) async {
      await open(tester, '여수시 화장동', '저녁 산책');
      expect(find.byType(PublicSpacePicker), findsNothing);
      await close(tester);
    });
  });
}
