import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/oomu_chat_room_screen.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/utils/location_helper.dart';
import 'package:oomu_app/utils/meetup_distance.dart';
import 'package:oomu_app/widgets/place_search_map_modal.dart';

import 'oomu_chat_navigation_test.dart' show FakeChatRepository;

/// #138 웹에서 브라우저가 위치 응답을 안 주면 화면이 끝없이 기다리던 것.
/// 가짜 위치 장치가 답을 안 주거나 늦게 준다. 웹처럼 마지막 위치는 지원하지 않는다.
class _FakeGps extends GeolocatorPlatform {
  _FakeGps({this.permission = LocationPermission.whileInUse, this.answerAfter});

  final LocationPermission permission;
  final Duration? answerAfter; // null = 끝까지 답 없음

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() =>
      Completer<LocationPermission>().future;

  @override
  Future<Position?> getLastKnownPosition(
          {bool forceLocationManager = false}) async =>
      throw UnsupportedError('web');

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    final after = answerAfter;
    if (after == null) return Completer<Position>().future;
    return Future.delayed(
        after,
        () => Position(
              latitude: 37.5563,
              longitude: 126.9236,
              timestamp: DateTime(2026, 12, 23),
              accuracy: 10,
              altitude: 0,
              altitudeAccuracy: 0,
              heading: 0,
              headingAccuracy: 0,
              speed: 0,
              speedAccuracy: 0,
            ));
  }
}

/// 스낵바가 차례로 뜨고 지므로 시간을 잘게 흘린다.
Future<void> _wait(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds * 2; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _openModal(WidgetTester tester) async {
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
}

void main() {
  late GeolocatorPlatform original;
  setUp(() => original = GeolocatorPlatform.instance);
  tearDown(() => GeolocatorPlatform.instance = original);

  testWidgets('거리 계산: 답이 없어도 10초 안에 끝난다', (tester) async {
    GeolocatorPlatform.instance = _FakeGps();
    var done = false;
    unawaited(MeetupDistance.fromCurrent(37.5563, 126.9236,
            userLocation: '서울 마포구 서교동')
        .then((_) => done = true));
    await _wait(tester, 10);
    expect(done, isTrue);
  });

  testWidgets('거리 계산: 5초 걸려 온 위치는 버리지 않는다', (tester) async {
    GeolocatorPlatform.instance =
        _FakeGps(answerAfter: const Duration(seconds: 5));
    MeetupDistance? result;
    unawaited(MeetupDistance.fromCurrent(37.5563, 126.9236)
        .then((d) => result = d));
    await _wait(tester, 6);
    expect(result?.fromDevice, isTrue);
  });

  testWidgets('현재 동네 찾기: 답이 없어도 10초 안에 끝난다', (tester) async {
    GeolocatorPlatform.instance = _FakeGps();
    var done = false;
    unawaited(LocationHelper.getCurrentDongName().then((_) => done = true));
    await _wait(tester, 10);
    expect(done, isTrue);
  });

  testWidgets('장소 검색의 현재 위치: 10초 안에 안내가 뜨고 버튼이 풀린다', (tester) async {
    GeolocatorPlatform.instance = _FakeGps();
    await _openModal(tester);
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await _wait(tester, 10);
    expect(find.text('현재 위치를 가져오지 못했습니다.'), findsOneWidget);
    expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
  });

  testWidgets('장소 검색의 현재 위치: 권한 요청이 안 끝나도 16초 안에 풀린다', (tester) async {
    GeolocatorPlatform.instance =
        _FakeGps(permission: LocationPermission.denied);
    await _openModal(tester);
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await _wait(tester, 16);
    expect(find.text('현재 위치를 가져오지 못했습니다.'), findsOneWidget);
    expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
  });

  testWidgets('채팅 위치 공유: 10초 안에 실패를 알리고 아무것도 안 보낸다', (tester) async {
    GeolocatorPlatform.instance = _FakeGps();
    final repo = FakeChatRepository();
    addTearDown(repo.sessions.close);
    addTearDown(repo.updates.close);
    await tester.pumpWidget(MaterialApp(
      home: OOMUChatScreen(
          title: '방', memberCount: 2, chatRoomId: 'r', repository: repo),
    ));
    await _wait(tester, 1);
    await tester.tap(find.byTooltip('도구함 열기'));
    await _wait(tester, 1);
    await tester.tap(find.text('위치 공유'));
    await _wait(tester, 10);
    expect(find.text('현재 위치를 확인하지 못했어요. 위치는 전송하지 않았어요.'), findsOneWidget);
    expect(repo.writes, 0);
  });

  testWidgets('채팅 위치 공유: 4초 걸려 온 위치는 그대로 보낸다', (tester) async {
    GeolocatorPlatform.instance =
        _FakeGps(answerAfter: const Duration(seconds: 4));
    final repo = FakeChatRepository();
    addTearDown(repo.sessions.close);
    addTearDown(repo.updates.close);
    await tester.pumpWidget(MaterialApp(
      home: OOMUChatScreen(
          title: '방', memberCount: 2, chatRoomId: 'r', repository: repo),
    ));
    await _wait(tester, 1);
    await tester.tap(find.byTooltip('도구함 열기'));
    await _wait(tester, 1);
    await tester.tap(find.text('위치 공유'));
    await _wait(tester, 6);
    expect(repo.writes, 1);
  });

  testWidgets('홈 동네 설정: 찾는 중에 창을 닫아도 오류가 안 난다', (tester) async {
    GeolocatorPlatform.instance = _FakeGps();
    await mockNetworkImagesFor(() async {
      // 테스트 글꼴은 실제보다 넓어 좁은 폭에서는 넘친다. 여기서는 배치를 보지 않는다.
      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: OOMUHomeScreen()));
      await _wait(tester, 1);
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await _wait(tester, 1);
      await tester.tap(find.text('현재 위치로 동네 자동 찾기 (GPS 연동)'));
      await _wait(tester, 1);
      await tester.tapAt(const Offset(195, 20)); // 창 바깥을 눌러 닫기
      await _wait(tester, 1);
      expect(find.text('우리 동네 설정'), findsNothing);
      await _wait(tester, 10);
      expect(tester.takeException(), isNull);
    });
  });
}
