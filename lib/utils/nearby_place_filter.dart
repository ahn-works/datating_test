import 'dart:math' as math;

/// 내 동네에서 [maxMeters] 안에 있는 장소인가 (이슈 #29).
/// 동네 좌표나 장소 좌표를 모르면 true — 모르는 것을 숨기지 않는다.
bool isNearNeighborhood({
  required double? centerLat,
  required double? centerLng,
  required double lat,
  required double lng,
  double maxMeters = 5000,
}) {
  if (centerLat == null || centerLng == null) return true;
  if (lat.isNaN || lng.isNaN || lat <= 0 || lng <= 0) return true;
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat - centerLat);
  final dLng = rad(lng - centerLng);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(centerLat)) *
          math.cos(rad(lat)) *
          math.pow(math.sin(dLng / 2), 2);
  final meters = 2 * r * math.asin(math.sqrt(a.toDouble()));
  return meters <= maxMeters;
}
