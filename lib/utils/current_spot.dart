import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'location_helper.dart';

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
    if (name == null || name.trim().isEmpty) {
      name = LocationHelper.nearestDongName(pos.lat, pos.lng);
    }
    return CurrentSpot(
      lat: pos.lat,
      lng: pos.lng,
      name: name?.trim() ?? '현재 위치',
      message: name == null ? '현재 위치로 옮겼어요' : '${name.trim()} 근처로 옮겼어요',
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
    message: '위치를 못 읽어서 설정한 동네($dong)로 옮겼어요',
    fromDevice: false,
  );
}

/// 기기의 지금 위치. 권한이 없거나 위치 기능이 꺼졌거나 너무 늦으면 null.
Future<({double lat, double lng})?> readDevicePosition() async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      // 권한 창을 그냥 두면 '지도 이동 중'이 끝나지 않으므로 제한 시간을 둔다.
      permission = await Geolocator.requestPermission().timeout(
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
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (e) {
      debugPrint('[current_spot] 새 위치 측정 실패, 마지막 위치를 본다: $e');
      position = await Geolocator.getLastKnownPosition();
    }
    if (position == null) return null;
    return (lat: position.latitude, lng: position.longitude);
  } catch (e) {
    debugPrint('[current_spot] 기기 위치 읽기 실패: $e');
    return null;
  }
}
