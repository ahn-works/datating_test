import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_sheet.dart';
import 'package:oomu_app/ui/oomu_skeleton.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/public_spaces.dart';
import 'package:oomu_app/widgets/public_space_views.dart';

/// 이슈 #165: 공공 공간 목록이 세 화면에서 불러오는 중·없음·실패까지 보여 준다.
void main() {
  PublicSpace space(String name, int meters, {String url = 'https://x.kr'}) =>
      PublicSpace(
          id: name,
          name: name,
          address: '전남 여수시 좌수영로 509 (둔덕동)',
          lat: 34.77,
          lng: 127.69,
          meters: meters,
          reserveUrl: url);

  Future<void> pump(WidgetTester tester, Widget child,
      {double width = 360, double textScale = 1}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 800), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ));
  }

  setUp(() => globalData.currentUserId.value = 'u1');
  tearDown(() => globalData.currentUserId.value = 'guest');

  final five = [
    for (var i = 1; i <= 5; i++) space('여수시 아주 긴 이름의 주민센터 회의실 $i호', i * 300)
  ];

  testWidgets('A: 두 곳만 보여 주고 [선택]을 누르면 그 장소를 돌려준다', (tester) async {
    PublicSpace? got;
    await pump(
        tester,
        PublicSpacePicker(
            region: '여수시 화장동',
            selected: null,
            onSelect: (s) => got = s,
            loader: (type, region) async {
              expect(type, PublicSpaceType.meeting);
              expect(region, '여수시 화장동');
              return five;
            }));
    await tester.pumpAndSettle();
    expect(find.text('선택'), findsNWidgets(2));
    expect(find.text('300m · 여수시 좌수영로 509'), findsOneWidget);
    await tester.tap(find.text('선택').last);
    expect(got, five[1]);
  });

  testWidgets('A: 더 보기 시트에서 골라도 같은 장소가 전달된다', (tester) async {
    PublicSpace? got;
    await pump(
        tester,
        PublicSpacePicker(
            region: 'r',
            selected: null,
            onSelect: (s) => got = s,
            loader: (_, __) async => five));
    await tester.pumpAndSettle();
    await tester.tap(find.text('더 보기'));
    await tester.pumpAndSettle();
    expect(find.text('가까운 회의실'), findsOneWidget);
    await tester.tap(find.text(five[3].name));
    await tester.pumpAndSettle();
    expect(got, five[3]);
    expect(find.text('가까운 회의실'), findsNothing);
  });

  testWidgets('A: 고른 뒤에는 자동 예약이 아니라는 안내와 예약 버튼을 보인다', (tester) async {
    await pump(
        tester,
        PublicSpacePicker(
            region: 'r',
            selected: five.first,
            onSelect: (_) {},
            loader: (_, __) async => fail('고른 뒤에는 부르지 않는다')));
    expect(find.text('이 공간은 따로 예약해야 해요'), findsOneWidget);
    expect(find.text('예약 페이지 보기'), findsOneWidget);
  });

  testWidgets('A: 예약 주소가 없는 곳은 지도 버튼을 보인다', (tester) async {
    await pump(
        tester,
        PublicSpacePicker(
            region: 'r',
            selected: space('소회의실', 100, url: ''),
            onSelect: (_) {},
            loader: (_, __) async => []));
    expect(find.text('예약 페이지 보기'), findsNothing);
    expect(find.text('지도에서 보기'), findsOneWidget);
  });

  testWidgets('A: 불러오는 중 자리와 시트의 아이콘 칸이 바탕과 구분된다', (tester) async {
    Color? colorOf(Finder f) => (tester
            .widget<Container>(
                find.descendant(of: f, matching: find.byType(Container)).first)
            .decoration as BoxDecoration)
        .color;
    Finder iconBox(Finder scope) => find
        .ancestor(
            of: find.descendant(
                of: scope, matching: find.byIcon(Icons.meeting_room_outlined)),
            matching: find.byType(Container))
        .first;
    Color? boxColor(Finder box) =>
        (tester.widget<Container>(box).decoration as BoxDecoration).color;

    final wait = Completer<List<PublicSpace>>();
    await pump(
        tester,
        PublicSpacePicker(
            region: 'r',
            selected: null,
            onSelect: (_) {},
            loader: (_, __) => wait.future));
    expect(colorOf(find.byType(OomuSkeleton).first), OomuTokens.surface);

    wait.complete(five);
    await tester.pumpAndSettle();
    expect(
        boxColor(iconBox(find.byType(PublicSpacePicker))), OomuTokens.surface);
    await tester.tap(find.text('더 보기'));
    await tester.pumpAndSettle();
    expect(boxColor(iconBox(find.byType(OomuSheet))), OomuTokens.surfaceMuted);
  });

  testWidgets('동네가 없을 때와 동네 위치를 못 찾았을 때를 구분해 안내한다', (tester) async {
    Future<void> show(String region) async {
      await pump(
          tester,
          PublicSpacePicker(
              key: UniqueKey(),
              region: region,
              selected: null,
              onSelect: (_) {},
              loader: (_, __) async =>
                  throw const PublicSpaceException('REGION_NOT_FOUND')));
      await tester.pumpAndSettle();
      expect(find.text('다시 시도'), findsNothing);
    }

    await show('');
    expect(find.text('동네를 먼저 설정하면 가까운 곳을 보여 드려요'), findsOneWidget);
    await show('고흥군 봉래면');
    expect(find.text('우리 동네 위치를 찾지 못했어요'), findsOneWidget);
  });

  testWidgets('B: 실패하면 다시 시도할 수 있고, 없으면 없다고 말한다', (tester) async {
    var calls = 0;
    await pump(
        tester,
        PublicSpaceSection(
            region: 'r',
            loader: (_, __) async {
              if (++calls == 1) throw const PublicSpaceException('X');
              return [];
            }));
    await tester.pumpAndSettle();
    expect(find.text('회의실 목록을 불러오지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('10km 안에 등록된 회의실이 없어요'), findsOneWidget);
  });

  testWidgets('B: 종류를 바꾼 뒤 늦게 온 앞 종류의 응답을 보이지 않는다', (tester) async {
    final waits = {
      for (final t in PublicSpaceType.values) t: Completer<List<PublicSpace>>()
    };
    await pump(tester,
        PublicSpaceSection(region: 'r', loader: (t, _) => waits[t]!.future));
    await tester.tap(find.text('주차장'));
    await tester.pump();
    waits[PublicSpaceType.parking]!.complete([space('보건소 주차장', 500)]);
    await tester.pumpAndSettle();
    waits[PublicSpaceType.meeting]!.complete([space('늦은 회의실', 100)]);
    await tester.pumpAndSettle();
    expect(find.text('보건소 주차장'), findsOneWidget);
    expect(find.text('늦은 회의실'), findsNothing);
  });

  testWidgets('B: 비로그인은 서버를 부르지 않고 로그인 버튼을 보인다', (tester) async {
    globalData.currentUserId.value = 'guest';
    await pump(
        tester,
        PublicSpaceSection(
            region: 'r', loader: (_, __) async => fail('부르지 않는다')));
    await tester.pumpAndSettle();
    expect(find.text('로그인하기'), findsOneWidget);
  });

  testWidgets('B: 360 폭에 글자를 키워도 넘치지 않는다', (tester) async {
    await pump(
        tester, PublicSpaceSection(region: 'r', loader: (_, __) async => five),
        textScale: 1.6);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('C: 1km 안 주차장만 보이고, 멀거나 없거나 실패하면 줄이 없다', (tester) async {
    Future<void> show(Future<List<PublicSpace>> Function() load) async {
      await pump(
          tester,
          NearbyParkingRow(
              key: UniqueKey(),
              lat: 1,
              lng: 1,
              loader: (_, __, ___) => load()));
      await tester.pumpAndSettle();
    }

    await show(() async => [space('보건소 주차장', 320)]);
    expect(find.text('보건소 주차장 320m'), findsOneWidget);
    await show(() async => [space('먼 주차장', 1001)]);
    expect(find.text('주차'), findsNothing);
    await show(() async => []);
    expect(find.text('주차'), findsNothing);
    await show(() async => throw const PublicSpaceException('X'));
    expect(find.text('주차'), findsNothing);
    globalData.currentUserId.value = 'guest';
    await show(() async => fail('비로그인은 부르지 않는다'));
    expect(find.text('주차'), findsNothing);
  });
}
