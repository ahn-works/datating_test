import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/naver_map_view_types.dart';

/// #191 — 웹에서 모임 열기의 장소를 바꿔도 지도 이름표가 옛 장소로 남던 것.
/// 지도 창(iframe) 이름이 주소의 일부(좌표 4자리·글자만 남긴 장소 이름 등)만 담아서,
/// 이미 쓴 이름이 다시 나오면 Flutter 가 처음 등록한 창 만드는 함수를 다시 불렀고
/// 그 함수는 이미 사라진 화면의 옛 값을 읽었다. 이름은 주소 전체에서 정해야 한다.
void main() {
  const a = 'naver_map.html?lat=37.4979&lng=127.0276&level=3&name=%EA%B0%95%EB%82%A8%EC%97%AD&hideActions=true';
  const b = 'naver_map.html?lat=37.5446&lng=127.0557&level=3&name=%EC%84%B1%EC%88%98&hideActions=true';

  test('같은 주소는 같은 이름, 다른 주소는 다른 이름', () {
    final types = NaverMapViewTypes();
    final ta = types.forSrc(a);
    final tb = types.forSrc(b);
    expect(ta, isNot(tb));
    expect(types.forSrc(a), ta);
    expect(types.forSrc(b), tb);
  });

  test('좌표 4자리 아래·장소 이름의 공백 차이처럼 작은 차이도 다른 이름', () {
    final types = NaverMapViewTypes();
    final names = {
      types.forSrc('naver_map.html?lat=37.49791&lng=127.0&name=%EC%B9%B4%ED%8E%98%20A'),
      types.forSrc('naver_map.html?lat=37.49792&lng=127.0&name=%EC%B9%B4%ED%8E%98%20A'),
      types.forSrc('naver_map.html?lat=37.49791&lng=127.0&name=%EC%B9%B4%ED%8E%98A'),
      types.forSrc('naver_map.html?lat=37.49791&lng=127.0&name=%EC%B9%B4%ED%8E%98%20A&selectedId=1'),
      types.forSrc('naver_map.html?lat=37.49791&lng=127.0&name=%EC%B9%B4%ED%8E%98%20A&selectedId=2'),
    };
    expect(names.length, 5);
  });

  test('주소가 많아도 이름이 겹치지 않는다', () {
    final types = NaverMapViewTypes();
    final names = <String>{
      for (var i = 0; i < 2000; i++) types.forSrc('naver_map.html?lat=$i&lng=$i'),
    };
    expect(names.length, 2000);
  });
}
