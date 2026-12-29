import 'current_spot.dart';
import 'location_helper.dart';

/// 지도 탐색 화면이 처음 보여 주는 곳(#186).
class ExploreStart {
  final double lat;
  final double lng;

  /// 지도가 실제로 보여 주는 곳의 이름
  final String name;

  /// 사용자의 동네가 아니라 앱이 정한 기본 위치면 true. 이 이름은 '모임 열기'에 넘기지 않는다.
  final bool isDefault;

  const ExploreStart({
    required this.lat,
    required this.lng,
    required this.name,
    required this.isDefault,
  });
}

const double _yeosuLat = 34.7677;
const double _yeosuLng = 127.6534;
const String _yeosuName = '여수시 화장동 (성산공원)';
const double _seoulLat = 37.5113;
const double _seoulLng = 126.9214;
const String _seoulName = '영등포구 신길동';

/// 지도 탐색을 열 때 처음 보여 줄 곳. 사용자의 동네가 동네 좌표표에 있으면 거기서 시작하고,
/// 없으면 도시 중심 → 여수 기본 위치 → 서울 순서로 정하되 기본값이라고 알린다.
ExploreStart resolveExploreStart({
  required String userLocation,
  double? initialLat,
  double? initialLng,
  String? initialSpotName,
  Map<String, double>? Function(String) findCoords =
      LocationHelper.findCoordsForLocation,
}) {
  if (initialLat != null && initialLng != null) {
    return ExploreStart(
      lat: initialLat,
      lng: initialLng,
      name: initialSpotName ?? _yeosuName,
      isDefault: initialSpotName == null,
    );
  }
  final userLoc = userLocation.trim();
  final coords = findCoords(userLoc.isNotEmpty ? userLoc : _seoulName);
  if (coords != null) {
    return ExploreStart(
      lat: coords['lat']!,
      lng: coords['lng']!,
      name: userLoc.isNotEmpty ? userLoc : _seoulName,
      isDefault: userLoc.isEmpty,
    );
  }
  // 동네 표에는 없지만 도시를 알 수 있으면 그 도시 중심에서 시작한다(#186). 동네 단위가 아니므로
  // 기본값(isDefault)으로 두어 '모임 열기'에는 넘기지 않는다.
  final city = LocationHelper.findCityCenter(userLoc);
  if (city != null) {
    return ExploreStart(
        lat: city.lat, lng: city.lng, name: city.name, isDefault: true);
  }
  if (userLoc.contains('여수') || userLoc.contains('화장동') || userLoc.contains('전남')) {
    return const ExploreStart(
        lat: _yeosuLat, lng: _yeosuLng, name: _yeosuName, isDefault: true);
  }
  return const ExploreStart(
      lat: _seoulLat, lng: _seoulLng, name: _seoulName, isDefault: true);
}

/// '모임 열기'에 미리 넘길 장소(#186).
class HostPrefill {
  final String location;
  final double? lat;
  final double? lng;
  const HostPrefill({required this.location, this.lat, this.lng});
}

/// 지도 탐색에서 '모임 열기'를 눌렀을 때 넘길 장소. 앱이 정한 기본 위치라면 이름도 좌표도 넘기지 않는다
/// (모임 열기가 그 좌표를 선택된 장소로 받아, 이름만 고쳐 저장하면 남의 동네 좌표로 저장되기 때문).
/// 이름을 못 찾은 현재 위치(kUnnamedSpot)는 좌표만 넘긴다.
HostPrefill hostPrefillForSpot({
  required String name,
  required double lat,
  required double lng,
  required bool isDefault,
}) {
  if (isDefault) return const HostPrefill(location: '');
  return HostPrefill(location: hostPrefill(name), lat: lat, lng: lng);
}
