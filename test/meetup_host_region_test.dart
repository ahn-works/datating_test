import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// #151 — 장소 검색 없이 가게 이름만 적은 모임은 좌표도 동네도 없어, 만든 사람의
// 홈에서도 빠졌다. 그런 모임에는 만든 사람의 동네를 함께 저장해 판정한다.
void main() {
  bool match(String current, Map<String, dynamic> meetup) =>
      OomuUiHelpers.matchesMeetupRegion(current, meetup);

  test('좌표가 없을 때만 만든 사람의 동네를 저장한다', () {
    expect(OomuUiHelpers.meetupHostRegion(null, null, ' 여수시 화장동 '),
        {'hostRegion': '여수시 화장동'});
    expect(OomuUiHelpers.meetupHostRegion(34.77, 127.64, '여수시 화장동'), isEmpty);
    expect(OomuUiHelpers.meetupHostRegion(null, null, ''), isEmpty);
  });

  test('가게 이름만 적은 모임은 만든 사람의 동네에 보인다', () {
    final meetup = {
      'location': '아르커피',
      'lat': null,
      'lng': null,
      'hostRegion': '여수시 화장동',
    };
    expect(match('여수시 화장동', meetup), isTrue);
    expect(match('여수시 학동', meetup), isTrue);
    expect(match('마포구 서교동', meetup), isFalse);
  });

  test('적은 주소가 다른 지역이면 만든 사람의 동네로 보이지 않는다', () {
    final meetup = {
      'location': '아르커피 (서울 마포구 서교동)',
      'hostRegion': '여수시 화장동',
    };
    expect(match('여수시 화장동', meetup), isFalse);
    expect(match('마포구 서교동', meetup), isTrue);
  });

  test('좌표가 있으면 좌표로만 판정하고, 동네 정보가 없는 옛 모임은 전과 같다', () {
    expect(
        match('여수시 화장동', {
          'location': '별다방',
          'lat': 37.5113,
          'lng': 126.9214,
          'hostRegion': '여수시 화장동',
        }),
        isFalse);
    expect(match('여수시 화장동', {'location': '아르커피'}), isFalse);
  });
}
