import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/place_map_fit.dart';

/// 이슈 #17: 검색 결과를 지도 한 장에 담는 계산.
void main() {
  test('점이 없으면 null', () {
    expect(fitPlacesForMap(const [], anchorLat: 37.5, anchorLng: 127.0), isNull);
  });

  test('한 점이면 그 점이 중심, 가장 큰 확대(레벨 3)', () {
    final f = fitPlacesForMap(const [MapPoint(37.54, 127.07)],
        anchorLat: 37.5, anchorLng: 127.0)!;
    expect(f.lat, closeTo(37.54, 1e-9));
    expect(f.lng, closeTo(127.07, 1e-9));
    expect(f.level, 3);
    expect(f.indices, [0]);
  });

  test('몇백 m 안에 모여 있으면 크게(레벨 3~4), 수 km 퍼져 있으면 작게(레벨 5 이상)', () {
    final near = fitPlacesForMap(const [
      MapPoint(37.5400, 127.0700),
      MapPoint(37.5420, 127.0720),
    ], anchorLat: 37.54, anchorLng: 127.07)!;
    expect(near.level, lessThanOrEqualTo(4));

    final wide = fitPlacesForMap(const [
      MapPoint(37.54, 127.07),
      MapPoint(37.58, 127.12),
      MapPoint(37.50, 127.03),
    ], anchorLat: 37.54, anchorLng: 127.07)!;
    expect(wide.level, greaterThanOrEqualTo(6));
  });

  test('전국 결과가 섞여도 내 위치와 가장 가까운 점 둘레만 찍는다(지도가 엉뚱하게 줌아웃되지 않는다)', () {
    final f = fitPlacesForMap(const [
      MapPoint(35.10, 129.00), // 부산
      MapPoint(37.54, 127.07), // 서울(내 위치 근처)
      MapPoint(37.55, 127.08),
      MapPoint(34.75, 127.66), // 여수
    ], anchorLat: 37.54, anchorLng: 127.07)!;
    expect(f.indices, [1, 2]);
    expect(f.lat, closeTo(37.545, 0.01));
  });

  test('최대 10개까지만', () {
    final pts = [for (var i = 0; i < 15; i++) MapPoint(37.54 + i * 0.0001, 127.07)];
    final f = fitPlacesForMap(pts, anchorLat: 37.54, anchorLng: 127.07)!;
    expect(f.indices.length, 10);
  });

  // 고른 곳으로 지도를 옮기면 반대쪽 핀이 화면 밖으로 밀려 사라진다. 한 화면에 담긴 점을 고르면 그대로 둔다.
  test('mapCenterFor: 고른 곳이 한 화면에 담긴 점이면 지도를 움직이지 않는다', () {
    const pts = [MapPoint(37.540, 127.070), MapPoint(37.550, 127.090), MapPoint(37.545, 127.080)];
    final fit = fitPlacesForMap(pts, anchorLat: 37.54, anchorLng: 127.07)!;
    final c = mapCenterFor(fit: fit, points: pts, selectedIndex: 1, anchor: const MapPoint(37.54, 127.07));
    expect(c.lat, closeTo(fit.lat, 1e-9));
    expect(c.lng, closeTo(fit.lng, 1e-9));
  });

  test('mapCenterFor: 고른 곳이 화면에 담긴 점 밖(너무 멀리)이면 그곳으로 옮긴다', () {
    const pts = [MapPoint(37.54, 127.07), MapPoint(37.55, 127.08), MapPoint(34.75, 127.66)];
    final fit = fitPlacesForMap(pts, anchorLat: 37.54, anchorLng: 127.07)!;
    expect(fit.indices, [0, 1]);
    final c = mapCenterFor(fit: fit, points: pts, selectedIndex: 2, anchor: const MapPoint(37.54, 127.07));
    expect(c.lat, closeTo(34.75, 1e-9));
    expect(c.lng, closeTo(127.66, 1e-9));
  });

  test('mapCenterFor: 고른 곳이 없으면 담긴 점들의 중심, 점이 없으면 기준 좌표', () {
    const pts = [MapPoint(37.540, 127.070), MapPoint(37.550, 127.090)];
    final fit = fitPlacesForMap(pts, anchorLat: 37.54, anchorLng: 127.07)!;
    final c = mapCenterFor(fit: fit, points: pts, selectedIndex: null, anchor: const MapPoint(1, 2));
    expect(c.lat, closeTo(fit.lat, 1e-9));
    final none = mapCenterFor(fit: null, points: const [], selectedIndex: null, anchor: const MapPoint(37.5, 127.0));
    expect(none.lat, 37.5);
    expect(none.lng, 127.0);
  });
}
