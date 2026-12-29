import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:oomu_app/screens/oomu_chat_room_screen.dart';
import 'package:oomu_app/utils/device_position.dart';
import 'package:oomu_app/utils/location_helper.dart';
import 'package:oomu_app/utils/meetup_distance.dart';
import 'package:oomu_app/widgets/place_search_map_modal.dart';

import 'oomu_chat_navigation_test.dart' show FakeChatRepository;

/// #180 안드로이드에서 '현재 위치'가 옛 위치이거나 자주 실패하던 것.
/// - 기기에 남은 마지막 위치를 시각 확인 없이 '지금 위치'로 쓰던 것
/// - 권한 창에 1.5초만 기다리던 것
/// - 위치를 재는 시간이 2초 안팎으로 짧던 것
Position _pos(double lat, double lng, DateTime time) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: time,
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

/// 마지막 위치와 새 위치를 따로 정할 수 있는 가짜 위치 장치.
class _Gps extends GeolocatorPlatform {
  _Gps({
    this.permission = LocationPermission.whileInUse,
    this.permissionAnswer,
    this.permissionAfter = Duration.zero,
    this.last,
    this.current,
    this.currentAfter = Duration.zero,
  });

  final LocationPermission permission;
  final LocationPermission? permissionAnswer; // 권한 창에 답하면 이 값
  final Duration permissionAfter;
  final Position? last;
  final Position? current; // null = 끝까지 답 없음
  final Duration currentAfter;

  int currentCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() {
    final answer = permissionAnswer;
    if (answer == null) return Completer<LocationPermission>().future;
    return Future.delayed(permissionAfter, () => answer);
  }

  @override
  Future<Position?> getLastKnownPosition(
          {bool forceLocationManager = false}) async =>
      last;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    currentCalls++;
    final p = current;
    if (p == null) return Completer<Position>().future;
    return Future.delayed(currentAfter, () => p);
  }
}

Future<void> _wait(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds * 2; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  late GeolocatorPlatform original;
  setUp(() => original = GeolocatorPlatform.instance);
  tearDown(() => GeolocatorPlatform.instance = original);

  final now = DateTime.now();
  final hourAgo = now.subtract(const Duration(hours: 1));

  group('isFreshPosition', () {
    test('5분 이내는 최신, 넘으면 옛 위치', () {
      final t = DateTime(2026, 12, 29, 12);
      expect(
          isFreshPosition(_pos(1, 2, t.subtract(const Duration(minutes: 4, seconds: 59))),
              now: t),
          isTrue);
      expect(
          isFreshPosition(_pos(1, 2, t.subtract(const Duration(minutes: 5, seconds: 1))),
              now: t),
          isFalse);
    });

    test('기기 시계가 앞서 미래 시각이 찍혀도 최신으로 본다', () {
      final t = DateTime(2026, 12, 29, 12);
      expect(isFreshPosition(_pos(1, 2, t.add(const Duration(minutes: 1))), now: t),
          isTrue);
    });
  });

  group('measureDevicePosition', () {
    test('새로 잰 위치를 쓴다', () async {
      final r = await measureDevicePosition(
        measure: () async => _pos(37.5, 127.0, now),
        lastKnown: () async => _pos(35.1, 129.0, now),
      );
      expect(r!.lat, 37.5);
    });

    test('재기에 실패해도 5분 안의 마지막 위치는 쓴다', () async {
      final r = await measureDevicePosition(
        measure: () async => throw TimeoutException('gps'),
        lastKnown: () async =>
            _pos(35.1, 129.0, now.subtract(const Duration(minutes: 2))),
      );
      expect(r!.lat, 35.1);
    });

    test('재기에 실패하면 한 시간 전 위치는 쓰지 않는다', () async {
      final r = await measureDevicePosition(
        measure: () async => throw TimeoutException('gps'),
        lastKnown: () async => _pos(35.1, 129.0, hourAgo),
      );
      expect(r, isNull);
    });

    test('마지막 위치를 못 읽어도(웹) 예외 없이 null', () async {
      final r = await measureDevicePosition(
        measure: () async => throw TimeoutException('gps'),
        lastKnown: () async => throw UnsupportedError('web'),
      );
      expect(r, isNull);
    });

    testWidgets('답이 없으면 8초 안에 포기한다', (tester) async {
      var done = false;
      ({double lat, double lng})? result = (lat: 0, lng: 0);
      unawaited(measureDevicePosition(
        measure: () => Completer<Position>().future,
        lastKnown: () async => null,
      ).then((r) {
        done = true;
        result = r;
      }));
      await tester.pump(const Duration(seconds: 8));
      expect(done, isTrue);
      expect(result, isNull);
    });
  });

  testWidgets('채팅 위치 공유: 한 시간 전 위치는 보내지 않는다', (tester) async {
    GeolocatorPlatform.instance = _Gps(last: _pos(35.1, 129.0, hourAgo));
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

  testWidgets('채팅 위치 공유: 옛 위치가 남아 있어도 새로 잰 위치를 보낸다', (tester) async {
    final gps = _Gps(
      last: _pos(35.1, 129.0, hourAgo),
      current: _pos(37.5563, 126.9236, now),
      currentAfter: const Duration(seconds: 3),
    );
    GeolocatorPlatform.instance = gps;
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
    await _wait(tester, 5);
    expect(gps.currentCalls, 1);
    expect(repo.writes, 1);
  });

  testWidgets('장소 검색의 현재 위치: 한 시간 전 위치로 지도를 옮기지 않는다', (tester) async {
    GeolocatorPlatform.instance = _Gps(last: _pos(35.1, 129.0, hourAgo));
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
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await _wait(tester, 10);
    expect(find.text('현재 위치를 가져오지 못했습니다.'), findsOneWidget);
    expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
  });

  testWidgets('현재 동네 찾기: 권한 창에 5초 뒤 답해도 위치를 잰다', (tester) async {
    final gps = _Gps(
      permission: LocationPermission.denied,
      permissionAnswer: LocationPermission.whileInUse,
      permissionAfter: const Duration(seconds: 5),
      current: _pos(37.5563, 126.9236, now),
    );
    GeolocatorPlatform.instance = gps;
    unawaited(LocationHelper.getCurrentDongName());
    await _wait(tester, 8);
    expect(gps.currentCalls, 1);
  });

  testWidgets('거리 계산: 한 시간 전 위치 대신 새로 잰 위치로 계산한다', (tester) async {
    GeolocatorPlatform.instance = _Gps(
      last: _pos(35.1, 129.0, hourAgo), // 부산
      current: _pos(37.5563, 126.9236, now), // 서울 마포
      currentAfter: const Duration(seconds: 1),
    );
    MeetupDistance? result;
    unawaited(MeetupDistance.fromCurrent(37.5563, 126.9236)
        .then((d) => result = d));
    await _wait(tester, 4);
    expect(result?.fromDevice, isTrue);
    expect(result!.meters, lessThan(100));
  });
}
