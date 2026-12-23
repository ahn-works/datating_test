import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:oomu_app/utils/current_spot.dart';

void main() {
  Future<({double lat, double lng})?> device() async =>
      (lat: 37.5113, lng: 126.9214);
  Future<({double lat, double lng})?> noDevice() async => null;
  Future<String?> noRegion(double lat, double lng) async => null;

  group('지도 "현재 위치" 버튼', () {
    test('기기 위치를 읽으면 그 좌표로 간다(설정 동네와 달라도)', () async {
      final spot = await resolveCurrentSpot(
        readDevice: device,
        regionName: (lat, lng) async => '영등포구 신길동',
        savedDong: '전남 여수시 화장동',
      );
      expect(spot!.lat, 37.5113);
      expect(spot.lng, 126.9214);
      expect(spot.name, '영등포구 신길동');
      expect(spot.fromDevice, isTrue);
    });

    test('장소 서버가 동네 이름을 모르면 가까운 동네 표에서 찾는다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: device,
        regionName: noRegion,
        savedDong: '',
      );
      expect(spot!.name, '영등포구 신길동');
      expect(spot.fromDevice, isTrue);
    });

    test('장소 서버가 도로 이름을 주면 가까운 동네 이름을 쓴다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: device,
        regionName: (lat, lng) async => '영등포구 영등포로',
        savedDong: '',
      );
      expect(spot!.name, '영등포구 신길동');
    });

    test('가까운 동네를 모르면 도로 이름이라도 쓴다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: () async => (lat: 36.0, lng: 128.0),
        regionName: (lat, lng) async => '구미시 송원동로10길',
        savedDong: '',
      );
      expect(spot!.name, '구미시 송원동로10길');
    });

    test('가까운 동네가 없으면 이름을 지어내지 않고 "현재 위치"라고 한다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: () async => (lat: 36.0, lng: 128.0),
        regionName: noRegion,
        savedDong: '영등포구 신길동',
      );
      expect(spot!.lat, 36.0);
      expect(spot.name, '현재 위치');
    });

    test('동네 이름 조회가 실패해도 기기 좌표로는 간다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: device,
        regionName: (lat, lng) async => throw Exception('network'),
        savedDong: '',
      );
      expect(spot!.lat, 37.5113);
      expect(spot.fromDevice, isTrue);
    });

    test('기기 위치를 못 읽으면 설정한 동네로 가고, 그렇게 말한다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: noDevice,
        regionName: noRegion,
        savedDong: '영등포구 신길동',
      );
      expect(spot!.lat, 37.5113);
      expect(spot.lng, 126.9214);
      expect(spot.name, '영등포구 신길동');
      expect(spot.fromDevice, isFalse);
      expect(spot.message, contains('우리 동네'));
      // 게스트는 동네를 고른 적이 없어도 기본값이 있으므로 '설정한'이라고 하지 않는다.
      expect(spot.message, isNot(contains('설정한')));
      expect(spot.message, isNot(contains('GPS 현재 위치')));
    });

    test('기기 위치 읽기가 예외를 던져도 설정 동네로 간다', () async {
      final spot = await resolveCurrentSpot(
        readDevice: () async => throw Exception('denied'),
        regionName: noRegion,
        savedDong: '영등포구 신길동',
      );
      expect(spot!.fromDevice, isFalse);
    });

    test('기기 위치도 설정 동네도 없으면 아무 데도 안 간다', () async {
      for (final dong in ['', '동네 미설정', '달나라 토끼동']) {
        final spot = await resolveCurrentSpot(
          readDevice: noDevice,
          regionName: noRegion,
          savedDong: dong,
        );
        expect(spot, isNull, reason: dong);
      }
    });

    test('지도 화면의 버튼은 고정 좌표 대신 이 함수를 쓴다', () {
      final s = File('lib/screens/explore_map_screen.dart').readAsStringSync();
      final start = s.indexOf('Future<void> _moveToCurrentGps()');
      final body = s.substring(start, s.indexOf('double _calculateDistanceKm'));
      expect(body, contains('resolveCurrentSpot'));
      expect(body, isNot(contains('126.9238')));
      expect(body, isNot(contains('내 GPS 현재 위치')));
    });
  });

  test('이름을 못 찾은 곳은 모임 장소 칸에 글자를 채우지 않는다', () {
    expect(hostPrefill(kUnnamedSpot), '');
    expect(hostPrefill('영등포구 신길동'), '영등포구 신길동');
    final s = File('lib/screens/explore_map_screen.dart').readAsStringSync();
    expect(s.contains('initialLocation: _currentSpotName,'), isFalse);
  });

  group('기기 위치 읽기', () {
    Future<LocationPermission> allowed() async => LocationPermission.whileInUse;
    Future<Position?> webNoLast() async => throw UnsupportedError('web');
    Position at(DateTime time) => Position(
          latitude: 37.5113,
          longitude: 126.9214,
          timestamp: time,
          accuracy: 10,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        );

    testWidgets('브라우저가 끝내 답하지 않아도 8초 안에 포기한다', (tester) async {
      var done = false;
      ({double lat, double lng})? result;
      readDevicePosition(
        checkPermission: allowed,
        measure: () => Completer<Position>().future,
        lastKnown: webNoLast,
      ).then((r) {
        done = true;
        result = r;
      });
      await tester.pump(const Duration(seconds: 8));
      expect(done, isTrue);
      expect(result, isNull);
    });

    test('측정에 실패했을 때 오래된 마지막 위치는 쓰지 않는다', () async {
      final r = await readDevicePosition(
        checkPermission: allowed,
        measure: () async => throw TimeoutException('gps'),
        lastKnown: () async =>
            at(DateTime.now().subtract(const Duration(hours: 1))),
      );
      expect(r, isNull);
    });

    test('방금 잡힌 마지막 위치는 쓴다', () async {
      final r = await readDevicePosition(
        checkPermission: allowed,
        measure: () async => throw TimeoutException('gps'),
        lastKnown: () async =>
            at(DateTime.now().subtract(const Duration(seconds: 30))),
      );
      expect(r!.lat, 37.5113);
    });

    test('권한을 거부하면 null', () async {
      final r = await readDevicePosition(
        checkPermission: () async => LocationPermission.denied,
        requestPermission: () async => LocationPermission.denied,
        measure: () async => at(DateTime.now()),
      );
      expect(r, isNull);
    });
  });
}
