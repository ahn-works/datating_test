import 'oomu_ui_helpers.dart';

/// 행사(`trend_events`)의 '우리동네' 판정. 행사는 장소(공연장 이름)와 시·도 단위
/// `region` 만 갖고 있어, 설정 동네의 시·도와 같거나 장소 글자가 설정 동네와 맞는
/// 행사를 우리동네로 본다(#154).
class EventRegion {
  EventRegion._();

  static const _cities = [
    '서울',
    '부산',
    '대구',
    '인천',
    '광주',
    '대전',
    '울산',
    '세종',
    '제주',
    '경기',
  ];

  // 동네 선택지에는 '서울'이 빠진 값('영등포구 신길동')이 있다.
  static const _seoulDistricts = [
    '종로구',
    '중구',
    '용산구',
    '성동구',
    '광진구',
    '동대문구',
    '중랑구',
    '성북구',
    '강북구',
    '도봉구',
    '노원구',
    '은평구',
    '서대문구',
    '마포구',
    '양천구',
    '강서구',
    '구로구',
    '금천구',
    '영등포구',
    '동작구',
    '관악구',
    '서초구',
    '강남구',
    '송파구',
    '강동구',
  ];

  // 경기도 시·군도 '경기' 없이 저장된다('성남시 분당구 판교동').
  static const _gyeonggi = [
    '수원시',
    '성남시',
    '의정부시',
    '안양시',
    '부천시',
    '광명시',
    '평택시',
    '동두천시',
    '안산시',
    '고양시',
    '과천시',
    '구리시',
    '남양주시',
    '오산시',
    '시흥시',
    '군포시',
    '의왕시',
    '하남시',
    '용인시',
    '파주시',
    '이천시',
    '안성시',
    '김포시',
    '화성시',
    '광주시',
    '양주시',
    '포천시',
    '여주시',
    '연천군',
    '가평군',
    '양평군',
  ];

  /// 설정 동네가 속한 시·도(행사 `region` 값). 알 수 없으면 null.
  static String? of(String location) {
    final first = location.trim().split(RegExp(r'\s+')).first;
    if (first.isEmpty) return null;
    if (_gyeonggi.contains(first)) return '경기';
    if (_seoulDistricts.contains(first)) return '서울';
    for (final city in _cities) {
      if (first.startsWith(city)) return city;
    }
    return null;
  }

  static bool isNearby(String currentLocation, Map<String, dynamic> item) {
    final region = (item['region'] ?? '').toString().trim();
    if (region.isNotEmpty && region == of(currentLocation)) return true;
    final venue = (item['location'] ?? item['place'] ?? '').toString().trim();
    return venue.isNotEmpty &&
        OomuUiHelpers.matchesRegionFilter(currentLocation, venue);
  }
}
