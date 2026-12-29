import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:oomu_app/utils/explore_start.dart';
import 'package:oomu_app/utils/location_helper.dart';

/// #186 AC-01 — 동네 표에 없는 회원도 자기 도시 근처에서 지도를 시작한다.
void main() {
  group('LocationHelper.findCityCenter', () {
    test('동네 표에 없는 부산 동네는 부산 중심을 돌려준다', () {
      final c = LocationHelper.findCityCenter('부산 해운대구 온천동');
      expect(c, isNotNull);
      expect(c!.name, '부산');
      expect(c.lat, closeTo(35.18, 0.05));
      expect(c.lng, closeTo(129.08, 0.05));
    });

    test('광역시 광주와 경기 광주시를 가른다', () {
      expect(LocationHelper.findCityCenter('광주 북구 용봉동')!.name, '광주');
      expect(LocationHelper.findCityCenter('광주광역시 북구 용봉동')!.name, '광주');
      expect(LocationHelper.findCityCenter('경기 광주시 오포읍')!.name, '경기 광주');
      expect(LocationHelper.findCityCenter('경기도 광주시 경안동')!.name, '경기 광주');
    });

    test('글자에 도시 이름이 둘 이상 있으면 가장 앞에 나온 도시를 고른다', () {
      // 표에서는 '서울'이 '안동'보다 앞이지만, 글자에서는 '안동시'가 먼저다.
      expect(LocationHelper.findCityCenter('안동시 서울로')!.name, '안동');
      expect(LocationHelper.findCityCenter('성남시 분당구 구미동')!.name, '성남');
    });

    test('도시 이름이 없고 시·도 이름만 있으면 그 도의 중심 도시를 돌려준다', () {
      expect(LocationHelper.findCityCenter('강원 속초시 조양동')!.name, '강원');
      expect(LocationHelper.findCityCenter('경남 거제시 고현동')!.name, '거제');
      expect(LocationHelper.findCityCenter('충북 제천시 하소동')!.name, '충북');
    });

    test('모르는 글자·빈 값은 null (기본 위치로 넘긴다)', () {
      for (final t in ['', '   ', '동네 미설정', '어딘가 모를 곳']) {
        expect(LocationHelper.findCityCenter(t), isNull, reason: '"$t"');
      }
    });

    test('중심점은 같은 도시의 동네 표 좌표에서 15km 안에 있다(근사값 확인)', () {
      // 도시마다 동네 표에 있는 좌표 하나를 골라, 중심점이 그 도시 안에 있는지 본다.
      const samples = <String, String>{
        '부산': '부산 해운대구 우동',
        '대구': '대구 수성구 범어동',
        '인천': '인천 연수구 송도동',
        '광주': '광주 서구 상무동',
        '대전': '대전 서구 둔산동',
        '전주': '전주시 완산구 효자동',
        '순천': '순천시 연향동',
        '목포': '목포시 하당동',
        '광양': '광양시 중마동',
        '제주': '제주시 노형동',
        '서귀포': '서귀포시 중문동',
        '수원': '수원시 영통구 광교동',
        '성남': '성남시 분당구 판교동',
        '고양': '고양시 일산동구 장항동',
        '하남': '하남시 미사동',
      };
      samples.forEach((city, dong) {
        final center = LocationHelper.findCityCenter(city);
        final dongPt = LocationHelper.findCoordsForLocation(dong);
        expect(center, isNotNull, reason: city);
        expect(dongPt, isNotNull, reason: dong);
        final meters = Geolocator.distanceBetween(
            center!.lat, center.lng, dongPt!['lat']!, dongPt['lng']!);
        expect(meters, lessThan(15000), reason: '$city ${meters.round()}m');
      });
    });
  });

  group('resolveExploreStart — 동네 표에 없을 때', () {
    test('표에 없는 부산 동네는 부산 중심에서 시작하고, 기본값이라 모임 열기에 넘기지 않는다', () {
      final s = resolveExploreStart(userLocation: '부산 해운대구 온천동');
      expect(s.name, '부산');
      expect(s.lat, closeTo(35.18, 0.05));
      expect(s.isDefault, isTrue);
      final p = hostPrefillForSpot(
          name: s.name, lat: s.lat, lng: s.lng, isDefault: s.isDefault);
      expect((p.location, p.lat, p.lng), ('', null, null));
    });

    test('동네 표에 있는 동네는 도시 중심보다 먼저 쓴다', () {
      final s = resolveExploreStart(userLocation: '부산 해운대구 우동');
      expect(s.name, '부산 해운대구 우동');
      expect(s.isDefault, isFalse);
    });

    test('전남 여수 동네는 여수 기본 위치를 그대로 쓴다(도시 표에 여수는 없다)', () {
      final s = resolveExploreStart(userLocation: '전남 여수시 미평동');
      expect(s.name, '여수시 화장동 (성산공원)');
      expect(s.isDefault, isTrue);
    });

    test('전남 순천 동네는 이제 여수가 아니라 순천 중심에서 시작한다', () {
      final s = resolveExploreStart(userLocation: '전남 순천시 해룡면');
      expect(s.name, '순천');
      expect(s.lat, closeTo(34.95, 0.05));
    });

    test('아무것도 못 찾으면 전과 같이 서울 기본값', () {
      final s = resolveExploreStart(userLocation: '어딘가 모를 곳');
      expect(s.name, '영등포구 신길동');
      expect(s.isDefault, isTrue);
    });
  });
}
