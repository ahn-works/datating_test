import 'dart:math' as math;

/// 지도에 찍을 한 점.
class MapPoint {
  const MapPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// 지도 중심·확대 단계와, 지도에 찍을 점의 번호(입력 목록 기준).
class PlaceMapFit {
  const PlaceMapFit(
      {required this.lat,
      required this.lng,
      required this.level,
      required this.indices});
  final double lat;
  final double lng;

  /// `NaverMapView.zoomLevel` 값. 지도 줌 = max(11, 19 - level).
  final int level;
  final List<int> indices;
}

double _km(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}

/// 검색 결과를 지도 한 장에 담는다.
/// - 내 위치([anchorLat],[anchorLng])에서 가장 가까운 점을 기준으로, [withinKm] 안의 점만 찍는다
///   (전국 결과가 섞여도 지도가 엉뚱한 곳으로 줌아웃되지 않게).
/// - 점들이 한 화면에 들어오는 가장 큰 확대 단계를 고른다(지도 칸 가로:세로 = [aspect]:1).
/// 점이 없으면 null.
PlaceMapFit? fitPlacesForMap(
  List<MapPoint> points, {
  required double anchorLat,
  required double anchorLng,
  double withinKm = 20,
  int maxPoints = 10,
  double aspect = 1.7,
}) {
  if (points.isEmpty) return null;
  var nearest = 0;
  var best = double.infinity;
  for (var i = 0; i < points.length; i++) {
    final d = _km(anchorLat, anchorLng, points[i].lat, points[i].lng);
    if (d < best) {
      best = d;
      nearest = i;
    }
  }
  final base = points[nearest];
  final idx = <int>[
    for (var i = 0; i < points.length; i++)
      if (_km(base.lat, base.lng, points[i].lat, points[i].lng) <= withinKm) i,
  ].take(maxPoints).toList();

  var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
  for (final i in idx) {
    minLat = math.min(minLat, points[i].lat);
    maxLat = math.max(maxLat, points[i].lat);
    minLng = math.min(minLng, points[i].lng);
    maxLng = math.max(maxLng, points[i].lng);
  }
  final cLat = (minLat + maxLat) / 2;
  final cLng = (minLng + maxLng) / 2;
  // 세로 기준 반폭(km). 가로는 칸이 가로로 길어서 aspect 만큼 여유가 있다.
  final latHalf = _km(minLat, cLng, maxLat, cLng) / 2;
  final lngHalf = _km(cLat, minLng, cLat, maxLng) / 2 / aspect;
  final half = math.max(latHalf, lngHalf) * 1.3; // 가장자리 마커가 잘리지 않게 여유

  // 줌 z 에서 지도 칸(높이 200px) 반높이 ≈ 0.19km * 2^(16-z)
  var zoom = 11;
  for (var z = 16; z >= 11; z--) {
    if (half <= 0.19 * math.pow(2, 16 - z)) {
      zoom = z;
      break;
    }
  }
  return PlaceMapFit(lat: cLat, lng: cLng, level: 19 - zoom, indices: idx);
}

/// 지도 중심을 정한다.
/// - 고른 곳이 한 화면에 담긴 점들([PlaceMapFit.indices]) 안이면 화면을 그대로 둔다. 고른 곳으로 지도를 옮기면
///   반대쪽 핀이 화면 밖으로 밀려 "5곳이 다 보이는" 화면이 깨진다.
/// - 담긴 점 밖(너무 멀리 있는 곳)을 골랐으면 그곳으로 옮긴다. 고른 게 없으면 담긴 점들의 중심.
/// - 점이 하나도 없으면 [anchor](내 동네·현재 위치).
MapPoint mapCenterFor({
  required PlaceMapFit? fit,
  required List<MapPoint> points,
  required int? selectedIndex,
  required MapPoint anchor,
}) {
  if (selectedIndex != null &&
      selectedIndex >= 0 &&
      selectedIndex < points.length &&
      (fit == null || !fit.indices.contains(selectedIndex))) {
    return points[selectedIndex];
  }
  if (fit != null) return MapPoint(fit.lat, fit.lng);
  return anchor;
}
