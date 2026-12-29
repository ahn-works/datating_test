import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/current_spot.dart';
import 'package:oomu_app/utils/explore_start.dart';

/// #186 — 동네 표에 없는 회원이 지도 탭을 열면 다른 동네(예: '영등포구 신길동')에서 시작하고,
/// 그 이름이 '모임 열기'의 장소로 넘어가 고치지 않고 저장하면 남의 동네 모임이 됐다.
void main() {
  group('resolveExploreStart', () {
    test('표에 있는 동네는 그 동네에서 시작한다', () {
      final s = resolveExploreStart(userLocation: '여수시 학동');
      expect(s.name, '여수시 학동');
      expect(s.isDefault, isFalse);
      expect(s.lat, closeTo(34.7604, 0.001));
    });

    test('표에 없고 도시도 모르는 동네는 기본 위치(서울)에서 시작하고 기본값이라고 알린다', () {
      final s = resolveExploreStart(userLocation: '어딘가 모를 곳');
      expect(s.isDefault, isTrue);
      expect(s.name, '영등포구 신길동'); // 지도가 실제로 보여 주는 곳의 이름
    });

    test('표에 없는 여수 동네는 여수 기본 위치에서 시작하고 기본값이라고 알린다', () {
      final s = resolveExploreStart(userLocation: '전남 여수시 미평동');
      expect(s.isDefault, isTrue);
      expect(s.name, '여수시 화장동 (성산공원)');
      expect(s.lat, closeTo(34.7677, 0.001));
    });

    test('동네를 정하지 않았으면(빈 값·동네 미설정) 기본값이다', () {
      for (final loc in ['', '   ', '동네 미설정']) {
        final s = resolveExploreStart(userLocation: loc);
        expect(s.isDefault, isTrue, reason: '"$loc"');
        expect(s.name, '영등포구 신길동');
      }
    });

    test('좌표와 이름을 직접 넘기면 그 곳이고 기본값이 아니다', () {
      final s = resolveExploreStart(
        userLocation: '',
        initialLat: 35.1,
        initialLng: 129.0,
        initialSpotName: '해운대',
      );
      expect((s.lat, s.lng, s.name, s.isDefault), (35.1, 129.0, '해운대', false));
    });

    test('좌표만 넘기고 이름이 없으면 이름을 모르므로 기본값으로 본다', () {
      final s = resolveExploreStart(
          userLocation: '', initialLat: 35.1, initialLng: 129.0);
      expect(s.isDefault, isTrue);
      expect((s.lat, s.lng), (35.1, 129.0));
    });
  });

  group('hostPrefillForSpot', () {
    test('기본 위치는 이름도 좌표도 모임 열기에 넘기지 않는다', () {
      final p = hostPrefillForSpot(
          name: '영등포구 신길동', lat: 37.5113, lng: 126.9214, isDefault: true);
      expect((p.location, p.lat, p.lng), ('', null, null));
    });
    test('사용자가 고른 곳은 이름과 좌표를 넘긴다', () {
      final p = hostPrefillForSpot(
          name: '여수시 학동', lat: 34.7604, lng: 127.6622, isDefault: false);
      expect((p.location, p.lat, p.lng), ('여수시 학동', 34.7604, 127.6622));
    });
    test('이름을 못 찾은 현재 위치는 이름 없이 좌표만 넘긴다', () {
      final p = hostPrefillForSpot(
          name: kUnnamedSpot, lat: 35.1, lng: 129.0, isDefault: false);
      expect((p.location, p.lat, p.lng), ('', 35.1, 129.0));
    });
  });
}
