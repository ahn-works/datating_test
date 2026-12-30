import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #168 — 지도 탐색 화면이 지어낸 거리를 쓰지 않고 '위치 미정' 구역을 연결했는지
/// (화면이 Firebase 를 필요로 해서 소스 배선으로 확인한다).
void main() {
  final src = File('lib/screens/explore_map_screen.dart').readAsStringSync();

  test('좌표 없는 모임에 지어낸 거리(0.4 / 0.6 / 310)를 주지 않는다', () {
    expect(src.contains("copy['_distanceKm'] = 0.4"), isFalse);
    expect(src.contains("copy['_distanceKm'] = 0.6"), isFalse);
    expect(src.contains("copy['_distanceKm'] = 310.0"), isFalse);
    expect(src.contains("locStr.contains('여수')"), isFalse);
  });

  test('공용 계산·반경·나누기와 구역 머리글을 쓴다', () {
    expect(src.contains('markNoCoords('), isTrue);
    expect(src.contains('passesRadius('), isTrue);
    expect(src.contains('splitByMapCoords('), isTrue);
    expect(src.contains('UnplacedMeetupsHeader('), isTrue);
  });

  test('좌표 없는 카드의 거리 자리에는 위치 미정을 보인다', () {
    expect(src.contains("'위치 미정'"), isTrue);
  });

  test('좌표 없는 모임을 눌러도 지도 기준 이름은 바뀌지 않는다(좌표가 있을 때만 옮김)', () {
    final i = src.indexOf('void _focusMeetupOnMap');
    final body = src.substring(i, i + 1200);
    expect(body.contains('if (loc.isNotEmpty && lat != null && lng != null)'), isTrue);
  });
}
