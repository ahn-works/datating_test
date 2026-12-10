import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/nearby_place_filter.dart';

// 이슈 #29: 자양동(광진구) 계정에 14.6km 떨어진 신길동 맛집이 "우리 동네 맛집"으로 노출됨
void main() {
  const jayangLat = 37.5400, jayangLng = 127.0700; // 광진구 자양동 근처
  const sinkilLat = 37.5020, sinkilLng = 126.9150; // 영등포구 신길동 (약 14km)

  test('내 동네에서 5km 밖(신길동)은 걸러낸다', () {
    expect(
        isNearNeighborhood(
            centerLat: jayangLat, centerLng: jayangLng, lat: sinkilLat, lng: sinkilLng),
        isFalse);
  });

  test('1km 안은 남긴다', () {
    expect(
        isNearNeighborhood(
            centerLat: jayangLat, centerLng: jayangLng, lat: 37.5445, lng: 127.0745),
        isTrue);
  });

  test('내 동네 좌표를 모르면 거르지 않는다(모르는 것을 숨기지 않음)', () {
    expect(
        isNearNeighborhood(
            centerLat: null, centerLng: null, lat: sinkilLat, lng: sinkilLng),
        isTrue);
  });

  test('장소 좌표가 없거나 0이면 거르지 않는다', () {
    expect(
        isNearNeighborhood(
            centerLat: jayangLat, centerLng: jayangLng, lat: 0, lng: 0),
        isTrue);
  });
}
