import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'location_helper.dart';

/// 동네 이름을 못 찾았을 때 쓰는 이름. 장소 이름이 아니므로 저장하지 않는다.
const String kUnnamedSpot = '현재 위치';

/// '새 모임 개설'의 장소 칸에 미리 채울 값. 이름을 못 찾았으면 비워 둔다.
String hostPrefill(String spotName) =>
    spotName == kUnnamedSpot ? '' : spotName;

/// 지도 '현재 위치' 버튼이 옮겨 갈 곳.
class CurrentSpot {
  final double lat;
  final double lng;

  /// 지도와 '새 모임 개설'에 넘기는 장소 이름
  final String name;

  /// 화면 아래에 띄우는 한 줄
  final String message;

  /// 기기 위치면 true, 설정한 동네로 대신 옮기면 false
  final bool fromDevice;

  const CurrentSpot({
    required this.lat,
    required this.lng,
    required this.name,
    required this.message,
    required this.fromDevice,
  });
}

/// 기기 위치를 읽으면 거기로, 못 읽으면 설정한 동네로, 둘 다 없으면 null(지도를 옮기지 않는다).
Future<CurrentSpot?> resolveCurrentSpot({
  required Future<({double lat, double lng})?> Function() readDevice,
  required Future<String?> Function(double lat, double lng) regionName,
  required String savedDong,
}) async {
  ({double lat, double lng})? pos;
  try {
    pos = await readDevice();
  } catch (e) {
    debugPrint('[current_spot] 기기 위치 읽기 실패: $e');
  }

  if (pos != null) {
    String? name;
    try {
      name = await regionName(pos.lat, pos.lng)
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[current_spot] 동네 이름 조회 실패: $e');
    }
    // 장소 서버는 도로명 주소에서 이름을 잘라 '영등포로' 같은 길 이름을 줄 때가 많다.
    name = name?.trim();
    if (name == null ||
        name.isEmpty ||
        name.endsWith('로') ||
        name.endsWith('길')) {
      name = LocationHelper.nearestDongName(pos.lat, pos.lng) ??
          (name == null || name.isEmpty ? null : name);
    }
    return CurrentSpot(
      lat: pos.lat,
      lng: pos.lng,
      name: name ?? kUnnamedSpot,
      message: name == null ? '현재 위치로 옮겼어요' : '$name 근처로 옮겼어요',
      fromDevice: true,
    );
  }

  final dong = savedDong.trim();
  if (dong.isEmpty || dong == '동네 미설정') return null;
  final coords = LocationHelper.findCoordsForLocation(dong);
  if (coords == null) return null;
  return CurrentSpot(
    lat: coords['lat']!,
    lng: coords['lng']!,
    name: dong,
    message: '위치를 못 읽어서 우리 동네($dong)로 옮겼어요',
    fromDevice: false,
  );
}

/// 기기의 지금 위치. 권한이 없거나 위치 기능이 꺼졌거나 너무 늦으면 null.
/// 인자는 테스트에서만 바꿔 끼운다.
Future<({double lat, double lng})?> readDevicePosition({
  Future<LocationPermission> Function() checkPermission =
      Geolocator.checkPermission,
  Future<LocationPermission> Function() requestPermission =
      Geolocator.requestPermission,
  Future<Position> Function() measure = _measure,
  Future<Position?> Function() lastKnown = Geolocator.getLastKnownPosition,
}) async {
  try {
    var permission = await checkPermission();
    if (permission == LocationPermission.denied) {
      // 권한 창을 그냥 두면 '지도 이동 중'이 끝나지 않으므로 제한 시간을 둔다.
      permission = await requestPermission().timeout(
        const Duration(seconds: 15),
        onTimeout: () => LocationPermission.denied,
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    Position? position;
    try {
      // 웹의 geolocator(4.1.4)는 timeLimit 을 1000배로 넘겨서 직접 끊는다.
      position = await measure().timeout(const Duration(seconds: 7));
    } catch (e) {
      debugPrint('[current_spot] 새 위치 측정 실패, 마지막 위치를 본다: $e');
      position = await lastKnown().timeout(const Duration(seconds: 1));
      // 한참 전 위치를 '지금 위치'라고 하지 않는다.
      if (position != null &&
          DateTime.now().difference(position.timestamp) >
              const Duration(minutes: 5)) {
        return null;
      }
    }
    if (position == null) return null;
    return (lat: position.latitude, lng: position.longitude);
  } catch (e) {
    debugPrint('[current_spot] 기기 위치 읽기 실패: $e');
    return null;
  }
}

Future<Position> _measure() => Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 6),
      ),
    );
