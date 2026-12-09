import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:oomu_app/widgets/place_search_map_modal.dart';

/// #17: 앱 내장 목록(최대 10)과 서버 결과(최대 15)를 합쳐도 화면에는 5곳만 간다.
void main() {
  PlaceSearchResult r(String name, double lat, {String addr = '서울 광진구', String cat = '카페'}) =>
      PlaceSearchResult(
          name: name, address: '$addr $name', category: cat, latLng: LatLng(lat, 127.07));

  test('내장 목록 10곳 + 서버 15곳을 합쳐도 5곳만 보여 준다', () {
    final all = [
      for (var i = 0; i < 10; i++) r('내장 카페$i', 37.540 + i * 0.001),
      for (var i = 0; i < 15; i++) r('서버 카페$i', 37.545 + i * 0.001),
    ];
    final shown = pickShownResults(all, '카페', anchor: const LatLng(37.54, 127.07));
    expect(shown.length, 5);
  });

  test('이름이 정확히 맞는 곳은 멀리 있어도 5곳 안에 든다', () {
    final all = [
      for (var i = 0; i < 8; i++) r('카페$i', 37.540 + i * 0.001),
      r('스타벅스 여수죽림점', 34.8, addr: '전남 여수시', cat: '음식점>카페'),
    ];
    final shown = pickShownResults(all, '스타벅스 여수죽림점',
        anchor: const LatLng(37.54, 127.07));
    expect(shown.first.name, '스타벅스 여수죽림점');
    expect(shown.length, 5);
  });

  test('5곳보다 적으면 있는 만큼', () {
    final shown = pickShownResults([r('카페A', 37.54)], '카페',
        anchor: const LatLng(37.54, 127.07));
    expect(shown.length, 1);
  });
}
