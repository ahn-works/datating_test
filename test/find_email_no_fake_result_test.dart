import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #55: 이메일 찾기가 인증 확인 없이 하드코딩 가짜 이메일을 보여주던 문제의 회귀 방지.
void main() {
  final src = File('lib/screens/login_screen.dart').readAsStringSync();

  test('가짜 이메일 문자열이 코드에 없다', () {
    expect(src.contains('oomu****@gmail.com'), isFalse);
  });

  test('이메일 찾기 제출은 인증번호를 서버에서 확인한다', () {
    final i = src.indexOf("'이메일 찾기'");
    expect(i, greaterThan(0));
    final before = src.substring(0, i);
    expect(before.lastIndexOf('solapiSmsService.verifyCode'),
        greaterThan(before.lastIndexOf('_feCountdownTimer?.cancel();') - 600));
    expect(src.contains('_feSecondsRemaining = 180'), isTrue, reason: '서버 유효시간 180초와 같아야 한다');
  });
}
