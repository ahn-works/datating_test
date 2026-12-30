import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/explore_meetup_split.dart';

/// #168 — 좌표가 없는 모임에 지어낸 거리(0.4 / 0.6 / 310km)를 주던 것을 없애고,
/// 반경 필터는 좌표 있는 모임에만 적용하며, 좌표 없는 모임은 '위치 미정' 구역으로 나눈다.
void main() {
  Map<String, dynamic> meetup(String id, {Object? mLat, Object? mLng, String loc = '여수 학동'}) => {
        'id': id,
        'location': loc,
        if (mLat != null) 'lat': mLat,
        if (mLng != null) 'lng': mLng,
      };

  group('hasMapCoords', () {
    test('lat·lng 가 둘 다 숫자면 지도에 찍을 수 있다', () {
      expect(hasMapCoords(meetup('a', mLat: 34.7, mLng: 127.6)), isTrue);
    });
    test('하나라도 없으면 지도에 못 찍는다', () {
      expect(hasMapCoords(meetup('a', mLat: 34.7)), isFalse);
      expect(hasMapCoords(meetup('a', mLng: 127.6)), isFalse);
      expect(hasMapCoords(meetup('a')), isFalse);
    });
    test('숫자가 아닌 값(글자)은 좌표로 치지 않는다(캐스트 오류로 화면이 죽지 않게)', () {
      expect(hasMapCoords(meetup('a', mLat: '34.7', mLng: '127.6')), isFalse);
    });
  });

  group('markNoCoords', () {
    test('좌표가 없으면 거리를 지어내지 않는다: _distanceKm 도 distance 도 없고 _noCoords 표시', () {
      for (final loc in ['여수 학동', '경기 성남시 분당구', '']) {
        final out = markNoCoords(
          meetup('b', loc: loc)
            ..['distance'] = '2.1km'
            ..['_distanceKm'] = 0.4,
        );
        expect(out['_noCoords'], isTrue, reason: loc);
        expect(out.containsKey('_distanceKm'), isFalse, reason: loc);
        expect(out.containsKey('distance'), isFalse, reason: loc);
      }
    });

    test('좌표가 있으면 값은 건드리지 않는다', () {
      final out = markNoCoords(
          meetup('a', mLat: 34.7, mLng: 127.6)..['distance'] = '120m'..['_distanceKm'] = 0.1);
      expect(out['_noCoords'], isNot(true));
      expect(out['distance'], '120m');
      expect(out['_distanceKm'], 0.1);
    });

    test('원본 맵은 바꾸지 않는다', () {
      final src = meetup('c');
      markNoCoords(src);
      expect(src.containsKey('_noCoords'), isFalse);
    });
  });

  group('passesRadius', () {
    test('좌표 있는 모임은 반경 밖이면 뺀다', () {
      final far = meetup('far', mLat: 37.5, mLng: 127.0)..['_distanceKm'] = 310.0;
      final near = meetup('near', mLat: 34.7680, mLng: 127.6540)..['_distanceKm'] = 0.1;
      expect(passesRadius(far, 3.5), isFalse);
      expect(passesRadius(near, 3.5), isTrue);
    });

    test('반경 제한이 없으면(전체) 모두 통과한다', () {
      final far = meetup('far', mLat: 37.5, mLng: 127.0)..['_distanceKm'] = 310.0;
      expect(passesRadius(far, double.infinity), isTrue);
    });

    test('좌표 없는 모임은 반경과 상관없이 통과한다(별도 구역에 보인다)', () {
      final none = markNoCoords(meetup('none'));
      expect(passesRadius(none, 1.8), isTrue);
      expect(passesRadius(none, 0.1), isTrue);
    });
  });

  group('splitByMapCoords', () {
    test('좌표 있는 것과 없는 것으로 나누고 각자 순서는 그대로다', () {
      final list = [
        markNoCoords(meetup('1', mLat: 34.7, mLng: 127.6)),
        markNoCoords(meetup('2')),
        markNoCoords(meetup('3', mLat: 34.8, mLng: 127.7)),
        markNoCoords(meetup('4')),
      ];
      final s = splitByMapCoords(list);
      expect(s.located.map((m) => m['id']), ['1', '3']);
      expect(s.unplaced.map((m) => m['id']), ['2', '4']);
    });

    test('빈 목록이면 둘 다 빈 목록', () {
      final s = splitByMapCoords(const []);
      expect(s.located, isEmpty);
      expect(s.unplaced, isEmpty);
    });
  });
}
