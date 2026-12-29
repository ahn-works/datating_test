import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #35 홈 카드 거리: 기기 위치를 잴 때 상세·채팅·장소 검색과 같은 방식(measureDevicePosition)을 쓴다.
/// 홈 화면은 Firebase 가 있어야 그려져 시험에서 띄울 수 없으므로, 배선(어떤 함수를 부르는가)만 소스로 확인한다.
/// 위치를 재는 동작 자체(낮은 정확도·7초 제한·5분 안의 마지막 위치)는 test/stale_location_test.dart 가 확인한다.
void main() {
  final src = File('lib/screens/oomu_home_screen.dart').readAsStringSync();

  test('홈 화면이 Geolocator.getCurrentPosition 을 직접 부르지 않는다', () {
    expect(src.contains('Geolocator.getCurrentPosition('), isFalse,
        reason: '웹에서 제한 시간이 1000배가 되고 마지막 위치 대체도 없다(#138·#180)');
  });

  test('홈 화면은 공용 measureDevicePosition 으로 기기 위치를 잰다', () {
    expect(src.contains('measureDevicePosition('), isTrue);
    expect(src.contains("import '../utils/device_position.dart'"), isTrue);
  });

  test('위치 서비스·권한 확인은 그대로 남아 있다(권한 창을 새로 띄우지 않는다)', () {
    expect(src.contains('Geolocator.isLocationServiceEnabled()'), isTrue);
    expect(src.contains('Geolocator.checkPermission()'), isTrue);
    expect(src.contains('Geolocator.requestPermission('), isFalse);
  });
}
