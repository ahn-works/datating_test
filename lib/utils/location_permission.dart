import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// 기기 위치 기능을 부르는 입구. 시험에서는 가짜로 바꿔 끼운다.
abstract class LocationGateway {
  Future<bool> serviceEnabled();
  Future<LocationPermission> check();
  Future<LocationPermission> request();
  Future<void> openSettings();
}

class GeolocatorGateway implements LocationGateway {
  const GeolocatorGateway();
  @override
  Future<bool> serviceEnabled() => Geolocator.isLocationServiceEnabled();
  @override
  Future<LocationPermission> check() => Geolocator.checkPermission();
  @override
  Future<LocationPermission> request() => Geolocator.requestPermission();
  @override
  Future<void> openSettings() => Geolocator.openAppSettings();
}

/// #35 — 홈의 '거리 보기' 시트에서 사용자가 '위치 허용하기'를 눌렀을 때만 부른다.
/// (홈이 열릴 때 저절로 권한 창을 띄우지 않는다.)
///
/// 켜졌고 위치도 잡혔으면 null, 못 했으면 시트에 보일 이유.
/// [measure] 는 지금 위치를 다시 재서 잡았는지(true) 돌려준다.
Future<String?> askLocationPermission({
  LocationGateway gateway = const GeolocatorGateway(),
  required Future<bool> Function() measure,
}) async {
  if (!await gateway.serviceEnabled()) {
    return '휴대폰의 위치 서비스가 꺼져 있어요. 켠 뒤 다시 눌러 주세요.';
  }
  var permission = await gateway.check();
  if (permission == LocationPermission.denied) {
    permission = await gateway.request();
  }
  if (permission == LocationPermission.deniedForever) {
    try {
      await gateway.openSettings();
    } catch (e) {
      debugPrint('[LocationPermission] 앱 설정 열기 실패(웹 등): $e');
    }
    return '위치 권한이 막혀 있어요. 설정에서 위치를 허용해 주세요.';
  }
  if (permission != LocationPermission.whileInUse &&
      permission != LocationPermission.always) {
    return '위치 권한이 아직 꺼져 있어요.';
  }
  final ok = await measure();
  return ok ? null : '지금 위치를 잡지 못했어요. 잠시 후 다시 시도해 주세요.';
}
