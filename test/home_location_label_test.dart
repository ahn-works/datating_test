import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/home_location_label.dart';

// #57: 로그인한 사람에게 '마포구 서교동' 기본값이 먼저 보였다가 신길동으로 바뀌던 깜빡임.
void main() {
  test('동네가 정해지기 전에는 기본값 대신 확인 중 문구', () {
    expect(homeLocationLabel('마포구 서교동', false), kHomeLocationPending);
    expect(homeLocationLabel('마포구 서교동', false), isNot(contains('서교동')));
  });

  test('정해진 뒤에는 그 동네를 그대로', () {
    expect(homeLocationLabel('영등포구 신길동', true), '영등포구 신길동');
  });

  test('정해졌어도 값이 비면 확인 중', () {
    expect(homeLocationLabel('  ', true), kHomeLocationPending);
  });
}
