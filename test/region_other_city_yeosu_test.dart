import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// #160 — 여수 생활권 낱말('성산'·'학동'…)을 글자 포함으로만 봐서, '창원시 성산구'·
// '마포구 성산동' 사용자가 여수로 판정됐다.
void main() {
  bool match(String current, String item) =>
      OomuUiHelpers.matchesRegionFilter(current, item);

  test('다른 지역 사용자에게 여수 장소가 섞이지 않는다', () {
    for (final current in ['창원시 성산구 상남동', '마포구 성산동', '강릉시 교동']) {
      for (final item in [
        '전남 여수시 교동 카페',
        '여수 해양공원',
        '화장동 조선다방',
        '여수 성산공원',
      ]) {
        expect(match(current, item), isFalse, reason: '$current ← $item');
      }
    }
  });

  test('다른 지역 사용자는 자기 동네 장소를 본다', () {
    expect(match('마포구 성산동', '서울 마포구 망원동 카페'), isTrue);
    expect(match('창원시 성산구 상남동', '창원시 성산구 용호동'), isTrue);
    expect(match('창원시 성산구 상남동', '창원 성산아트홀'), isTrue);
    expect(match('성남시 수정구', '성남 여수동 카페'), isTrue);
  });

  test('여수 사용자에게 보이던 장소는 그대로 보인다', () {
    for (final current in ['여수시 화장동', '전남 여수시 학동', '화장동']) {
      for (final item in [
        '여수 예울마루',
        '전남 여수시 교동 카페',
        '학동 시청 앞',
        '웅천 해변',
        '무선지구 카페',
        '성산공원',
        '화장동 축구장 입구',
        '여수 바다낚시',
        '웅천 선상낚시',
        '학동 알파문구',
        '학동 주차장 입구',
      ]) {
        expect(match(current, item), isTrue, reason: '$current ← $item');
      }
    }
  });

  // 저장 형식은 "상호 (시도 시군구 동)" 이다. 지역은 괄호 안 주소로 판정한다.
  test('상호에 여수가 있어도 주소가 다른 곳이면 그 동네 장소다', () {
    expect(match('마포구 서교동', '여수밤바다 (서울 마포구 서교동)'), isTrue);
    expect(match('영등포구 신길동', '여수꼬막 (서울 영등포구 신길동)'), isTrue);
    expect(match('마포구 서교동', '여수밤바다 서교동점'), isTrue);
  });

  test('상호에 내 시 이름이 있어도 주소가 여수면 여수 장소다', () {
    expect(match('순천시 조례동', '순천만국밥 (전남 여수시 화장동)'), isFalse);
    expect(match('광양시 중동', '광양불고기 (전남 여수시 학동)'), isFalse);
  });

  test('괄호 안 주소와 상호로 여수 사용자 목록이 어긋나지 않는다', () {
    expect(match('여수시 화장동', '성산국밥 (경남 창원시 성산구 상남동)'), isFalse);
    expect(match('화장동', '웅천항구 (전남 여수시 웅천동)'), isTrue);
    expect(match('화장동', '웅천항구'), isTrue);
  });

  test('괄호 속 안내글은 주소가 아니다', () {
    expect(match('화장동', '선소공원 (우천시 실내)'), isTrue);
    expect(match('화장동', '해양공원 (만차시 골목)'), isTrue);
    expect(match('화장동', '선소공원 (우천시 실내로 이동)'), isTrue);
    expect(match('여수시 화장동', '성산국밥 (성남시 분당구 정자동)'), isFalse);
  });

  test('여수 사용자에게 다른 지역 장소가 섞이지 않는다', () {
    for (final item in ['창원시 성산구 상남동', '마포구 성산동 카페', '서울 중구 학동빌딩']) {
      expect(match('여수시 화장동', item), isFalse, reason: item);
    }
  });
}
