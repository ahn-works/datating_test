import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #252: `_AuthGate`·로그인 화면 연결은 소스에서 확인한다(Firebase 를 못 띄우는 시험 환경).
void main() {
  final main = File('lib/main.dart').readAsStringSync();
  final login = File('lib/screens/login_screen.dart').readAsStringSync();

  String gate() {
    final i = main.indexOf('class _AuthGateState');
    expect(i, isNonNegative);
    return main.substring(i);
  }

  test('_AuthGate 는 읽기 실패를 안내 화면으로 보내고 프로필 설정으로 보내지 않는다', () {
    final g = gate();
    expect(g.contains('checkProfileState('), isTrue);
    final failed = g.indexOf('ProfileCheck.readFailed');
    final setup = g.indexOf('const ProfileSetupScreen()');
    expect(failed, isNonNegative);
    expect(setup, isNonNegative);
    expect(failed < setup, isTrue, reason: '읽기 실패 분기가 프로필 설정 분기보다 먼저여야 한다');
    expect(g.contains('ProfileCheckFailed('), isTrue);
    expect(g.contains('profileSnapshot.data == ProfileCheck.incomplete'), isTrue);
  });

  test('_AuthGate 는 다시 시도를 누를 때만 새로 확인한다(빌드마다 다시 부르지 않는다)', () {
    final g = gate();
    expect(g.contains('if (_check == null || _checkedUid != uid)'), isTrue);
    expect(g.contains('setState(() => _check = _runCheck(uid))'), isTrue);
  });

  test('로그인 화면은 읽기 실패일 때 프로필 설정으로 가지 않고 안내만 한다', () {
    final i = login.indexOf('checkProfileState(');
    expect(i, isNonNegative);
    final seg = login.substring(i, i + 900);
    final failed = seg.indexOf('ProfileCheck.readFailed');
    final setup = seg.indexOf('ProfileSetupScreen()');
    expect(failed, isNonNegative);
    expect(setup, isNonNegative);
    expect(failed < setup, isTrue);
    expect(seg.contains('return;'), isTrue);
  });

  test('서비스 함수는 건드리지 않았다(isUserProfileComplete 가 그대로 주입된다)', () {
    expect(main.contains('isComplete: authService.isUserProfileComplete'), isTrue);
    expect(login.contains('isComplete: authService.isUserProfileComplete'), isTrue);
  });
}
