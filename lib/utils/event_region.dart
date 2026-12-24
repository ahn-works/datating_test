import 'oomu_ui_helpers.dart';

/// 행사(`trend_events`)의 '우리동네' 판정. 행사는 장소(공연장 이름)와 시·도 단위
/// `region` 만 갖고 있어, 설정 동네의 시·도와 같은 행사를 우리동네로 본다.
/// `region` 이 빈 행사만 장소 글자로 판정한다(#154).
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

  // GPS 로 잡은 이름은 시·도가 빠진다('해운대구 우동'). 한 도시에만 있는 이름만 넣는다.
  static const _cityByDistrict = {
    '해운대구': '부산',
    '부산진구': '부산',
    '수영구': '부산',
    '동래구': '부산',
    '사하구': '부산',
    '사상구': '부산',
    '금정구': '부산',
    '연제구': '부산',
    '영도구': '부산',
    '기장군': '부산',
    '수성구': '대구',
    '달서구': '대구',
    '달성군': '대구',
    '연수구': '인천',
    '남동구': '인천',
    '부평구': '인천',
    '계양구': '인천',
    '미추홀구': '인천',
    '유성구': '대전',
    '대덕구': '대전',
    '광산구': '광주',
    '제주시': '제주',
    '서귀포시': '제주',
  };

  /// 설정 동네가 속한 시·도(행사 `region` 값). 알 수 없으면 null.
  static String? of(String location) {
    final first = location.trim().split(RegExp(r'\s+')).first;
    if (first.isEmpty) return null;
    if (_gyeonggi.contains(first)) return '경기';
    if (_seoulDistricts.contains(first)) return '서울';
    final byDistrict = _cityByDistrict[first];
    if (byDistrict != null) return byDistrict;
    for (final city in _cities) {
      if (first.startsWith(city)) return city;
    }
    return null;
  }

  static bool isNearby(String currentLocation, Map<String, dynamic> item) {
    // 지역 값이 있으면 그것만 본다. 장소 글자까지 보면 '문수'가
    // '울산문수축구경기장'에 걸리듯 다른 도시 행사가 섞인다.
    final region = (item['region'] ?? '').toString().trim();
    if (region.isNotEmpty) return region == of(currentLocation);
    final venue = (item['location'] ?? item['place'] ?? '').toString().trim();
    return venue.isNotEmpty &&
        OomuUiHelpers.matchesRegionFilter(currentLocation, venue);
  }
}
