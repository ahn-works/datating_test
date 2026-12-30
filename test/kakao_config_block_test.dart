import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/naver_map_service.dart';

// #18: Firestore app_config/kakao 읽기를 규칙으로 막아도 네이버 지도가 영향받지 않아야 한다.
// 지도는 기본 클라이언트 ID(공개 값)를 코드에 갖고 있어 그 문서를 읽지 않는다.
void main() {
  test('네이버 지도 클라이언트 ID 는 DB 문서 없이도 기본값이 있다', () async {
    expect(NaverMapService.defaultNaverClientId, isNotEmpty);
    expect(NaverMapService.naverClientId, isNotEmpty);
    expect(NaverMapService.ncpKeyId, isNotEmpty);
    // 이미 불러온 상태라 DB 를 읽지 않고 바로 끝난다(Firebase 초기화 없이도 오류 없음).
    await NaverMapService.ensureKeysLoaded();
    expect(NaverMapService.naverClientId, NaverMapService.defaultNaverClientId);
  });
}
