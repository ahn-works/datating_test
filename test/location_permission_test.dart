import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:oomu_app/utils/location_permission.dart';

/// #35 — '위치 허용하기' 버튼(사용자가 직접 누를 때만) 뒤의 권한 요청.
class _Fake implements LocationGateway {
  _Fake({
    this.enabled = true,
    this.current = LocationPermission.denied,
    this.afterRequest = LocationPermission.whileInUse,
    this.settingsThrows = false,
  });
  final bool enabled;
  LocationPermission current;
  final LocationPermission afterRequest;
  final bool settingsThrows;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<bool> serviceEnabled() async => enabled;
  @override
  Future<LocationPermission> check() async => current;
  @override
  Future<LocationPermission> request() async {
    requests++;
    current = afterRequest;
    return afterRequest;
  }

  @override
  Future<void> openSettings() async {
    settingsOpened++;
    if (settingsThrows) throw UnsupportedError('web');
  }
}

void main() {
  Future<bool> measured() async => true;
  Future<bool> notMeasured() async => false;

  test('위치 서비스가 꺼져 있으면 권한을 묻지 않고 이유를 알린다', () async {
    final g = _Fake(enabled: false);
    final note = await askLocationPermission(gateway: g, measure: measured);
    expect(note, contains('위치 서비스'));
    expect(g.requests, 0);
  });

  test('아직 안 물었으면(denied) 한 번 묻고, 허용되면 위치를 재서 null', () async {
    final g = _Fake(current: LocationPermission.denied);
    final note = await askLocationPermission(gateway: g, measure: measured);
    expect(note, isNull);
    expect(g.requests, 1);
  });

  test('이미 허용돼 있으면 다시 묻지 않고 위치만 잰다', () async {
    final g = _Fake(current: LocationPermission.whileInUse);
    final note = await askLocationPermission(gateway: g, measure: measured);
    expect(note, isNull);
    expect(g.requests, 0);
  });

  test('묻고도 거절하면 이유를 알린다', () async {
    final g = _Fake(afterRequest: LocationPermission.denied);
    final note = await askLocationPermission(gateway: g, measure: measured);
    expect(note, isNotNull);
    expect(note, contains('꺼져'));
  });

  test('영구 거부면 설정 화면을 열고 설정 안내를 한다', () async {
    final g = _Fake(current: LocationPermission.deniedForever);
    final note = await askLocationPermission(gateway: g, measure: measured);
    expect(g.settingsOpened, 1);
    expect(g.requests, 0);
    expect(note, contains('설정'));
  });

  test('설정 화면을 못 열어도(웹) 안내는 그대로 준다', () async {
    final g = _Fake(current: LocationPermission.deniedForever, settingsThrows: true);
    final note = await askLocationPermission(gateway: g, measure: measured);
    expect(note, contains('설정'));
  });

  test('허용됐는데 위치를 못 잡으면 다시 시도하라고 알린다', () async {
    final g = _Fake(current: LocationPermission.always);
    final note = await askLocationPermission(gateway: g, measure: notMeasured);
    expect(note, contains('다시 시도'));
  });
}
