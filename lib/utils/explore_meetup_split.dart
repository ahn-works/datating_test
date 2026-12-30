/// #168 — 지도 탐색의 좌표 없는 모임 처리(순수 함수).
///
/// 좌표가 없는 모임에는 거리를 지어내지 않는다. 반경 필터는 좌표가 있는 모임에만 걸고,
/// 좌표 없는 모임은 목록 아래 '위치가 정해지지 않은 모임' 구역에 따로 보인다(핀은 찍지 않는다).

/// 지도에 핀으로 찍을 수 있는 모임인가. 지도 쪽(`naver_map_view_*`)이 lat·lng 가 비어 있지
/// 않은 것만 찍는 것과 같은 기준이되, 숫자가 아닌 값은 좌표로 치지 않는다.
bool hasMapCoords(Map<String, dynamic> m) => m['lat'] is num && m['lng'] is num;

/// 좌표 없는 모임의 표시값을 지운 복사본을 돌려준다(원본은 그대로).
/// `distance`·`_distanceKm` 를 없애고 `_noCoords: true` 로 표시한다. 좌표가 있으면 그대로 복사만 한다.
Map<String, dynamic> markNoCoords(Map<String, dynamic> m) {
  final copy = Map<String, dynamic>.from(m);
  if (hasMapCoords(copy)) {
    copy.remove('_noCoords');
    return copy;
  }
  copy.remove('distance');
  copy.remove('_distanceKm');
  copy['_noCoords'] = true;
  return copy;
}

/// 반경을 통과하는가. 좌표 없는 모임은 거리를 모르므로 반경으로 거르지 않는다
/// (별도 구역에 항상 보인다). 반경 제한이 없으면 [maxRadiusKm] 에 `double.infinity`.
bool passesRadius(Map<String, dynamic> m, double maxRadiusKm) {
  if (m['_noCoords'] == true) return true;
  final km = (m['_distanceKm'] as num?)?.toDouble();
  if (km == null) return true;
  return km <= maxRadiusKm;
}

/// 지도에 찍을 수 있는 모임과 없는 모임으로 나눈다. 각자 순서는 그대로.
({List<Map<String, dynamic>> located, List<Map<String, dynamic>> unplaced})
    splitByMapCoords(List<Map<String, dynamic>> list) {
  final located = <Map<String, dynamic>>[];
  final unplaced = <Map<String, dynamic>>[];
  for (final m in list) {
    (m['_noCoords'] == true || !hasMapCoords(m) ? unplaced : located).add(m);
  }
  return (located: located, unplaced: unplaced);
}
