import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/naver_map_service.dart';

/// D2: AI 가 만든 가상 맛집(id naver_*_food_N)은 앱에서 쓰지 않고, 크롤러가 모은 실제 장소만 쓴다.
void main() {
  Map<String, dynamic> p(String id, String name) => {
        'id': id, 'name': name, 'address': '서울 영등포구 신길로 1', 'roadAddress': '서울 영등포구 신길로 1',
        'category': '음식점', 'lat': 37.51, 'lng': 126.91,
      };

  test('가상 맛집 id(naver_singil_food_1 등)는 빼고 실제 장소는 남긴다', () {
    final out = NaverMapService.parseCrawledPlaces([
      p('naver_singil_food_1', '신길동 화덕피자 & 내추럴와인 비스트로'),
      p('naver_singil_cafe_1', '스타벅스 영등포신길점'),
      p('naver_yeosu_food_2', '여수 화장동 숙성사시미'),
      p('naver_3f9a0c', '돼지게티'),
    ]);
    expect(out.map((e) => e.name), ['스타벅스 영등포신길점', '돼지게티']);
  });

  test('이름·좌표가 없는 항목은 버린다', () {
    final out = NaverMapService.parseCrawledPlaces([
      {'id': 'x', 'name': '', 'lat': 37.5, 'lng': 126.9},
      {'id': 'y', 'name': '좌표없음', 'lat': 0, 'lng': 0},
      p('naver_ok', '정상 가게'),
    ]);
    expect(out.map((e) => e.name), ['정상 가게']);
  });

  test('동네 문서 주소 키는 동네 이름의 sha256 앞 24자리(크롤러와 같다)', () {
    // python: hashlib.sha256('서울 영등포구 신길동'.encode()).hexdigest()[:24]
    expect(NaverMapService.regionDocKey('서울 영등포구 신길동'), '2730f93140774ef3bf0e8890');
    expect(NaverMapService.regionDocKey(' 서울 영등포구 신길동 '),
        NaverMapService.regionDocKey('서울 영등포구 신길동'));
  });
}
