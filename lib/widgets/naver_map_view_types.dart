/// 일반 모드 지도 창(iframe)의 이름(viewType)을 지도 주소에서 정한다(#191).
///
/// 같은 주소면 같은 이름, 다른 주소면 반드시 다른 이름이다. 이름이 같으면 Flutter 는 처음 등록한
/// 창 만드는 함수를 다시 부르므로, 이름이 주소의 일부만 담으면(좌표 4자리·글자만 남긴 장소 이름 등)
/// 다른 장소의 지도가 옛 주소로 열린다. 그래서 이름을 주소 전체에서 얻는다.
class NaverMapViewTypes {
  final Map<String, String> _bySrc = <String, String>{};

  /// [src] 에 대응하는 viewType. 처음 보는 주소면 새 이름을 준다.
  String forSrc(String src) =>
      _bySrc.putIfAbsent(src, () => 'naver-map-v4-${_bySrc.length}');
}
