import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// 기기에 남은 '마지막 위치'를 지금 위치로 써도 되는 시간. 이보다 오래된 위치는 버린다(#180).
const Duration kMaxLastKnownAge = Duration(minutes: 5);

/// 새 위치를 잴 때 기다리는 시간. 실내에서는 몇 초 걸릴 수 있다.
/// 웹의 geolocator(4.1.4)는 timeLimit 을 1000배로 넘겨서 직접 끊는다(#138).
const Duration kMeasureTimeout = Duration(seconds: 7);

/// 마지막 위치를 읽는 데 기다리는 시간.
const Duration kLastKnownTimeout = Duration(seconds: 1);

/// 위치에 찍힌 시각이 [maxAge] 안인가. 기기 시계가 앞서 미래 시각이 찍혀도 최신으로 본다.
bool isFreshPosition(Position position,
    {DateTime? now, Duration maxAge = kMaxLastKnownAge}) {
  return (now ?? DateTime.now()).difference(position.timestamp) <= maxAge;
}

/// 새 위치를 한 번 잰다(정확도는 낮게, 빨리 잡히게).
Future<Position> measureCurrentPosition() => Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 6),
      ),
    );

/// 권한은 이미 받았다고 보고 기기의 지금 위치만 잰다.
/// 새로 재는 데 실패하면 마지막 위치를 쓰되, [kMaxLastKnownAge] 보다 오래된 것은 쓰지 않는다.
/// 못 쟀으면 null. 권한을 묻지 않으므로 권한 확인은 부르는 쪽 몫이다.
/// 인자는 테스트에서만 바꿔 끼운다.
Future<({double lat, double lng})?> measureDevicePosition({
  Future<Position> Function() measure = measureCurrentPosition,
  Future<Position?> Function() lastKnown = Geolocator.getLastKnownPosition,
}) async {
  try {
    final p = await measure().timeout(kMeasureTimeout);
    return (lat: p.latitude, lng: p.longitude);
  } catch (e) {
    debugPrint('[device_position] 새 위치 측정 실패, 마지막 위치를 본다: $e');
  }
  try {
    final p = await lastKnown().timeout(kLastKnownTimeout);
    if (p != null && isFreshPosition(p)) {
      return (lat: p.latitude, lng: p.longitude);
    }
  } catch (e) {
    // 웹은 마지막 위치를 지원하지 않는다.
    debugPrint('[device_position] 마지막 위치를 못 읽었다: $e');
  }
  return null;
}
