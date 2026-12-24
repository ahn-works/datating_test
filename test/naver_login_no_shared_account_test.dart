import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/services/auth_service.dart';

// #22: 서버 확인이 실패하면 모두가 같은 공유 계정으로 들어가던 문제.
// 이제는 Firebase 에 로그인을 시도하지 않고 실패 안내만 던져야 한다.
// (이 테스트에는 Firebase 가 없다. 예전 코드는 폴백 로그인을 시도하다가 다른 오류로 끝난다.)
Future<void> expectNaverFails(http.Client Function() client) async {
  await http.runWithClient(() async {
    await expectLater(
      authService.handleNaverOAuthCode('code', 'naver_1'),
      throwsA(isA<NaverLoginException>().having(
          (e) => e.message, '안내 문구', contains('다시'))),
    );
  }, client);
}

void main() {
  test('서버가 500 을 주면 공유 계정으로 들어가지 않고 실패를 알린다', () async {
    await expectNaverFails(() => MockClient((_) async => http.Response('{}', 500)));
  });

  test('서버가 200 이어도 로그인 토큰이 없으면 실패를 알린다', () async {
    await expectNaverFails(() => MockClient(
        (_) async => http.Response(jsonEncode({'success': true}), 200)));
  });

  test('서버가 너무 느려 시간이 지나면 실패를 알린다', () async {
    await expectNaverFails(
        () => MockClient((_) async => throw TimeoutException('느림')));
  });

  test('네트워크가 끊겨도 실패를 알린다', () async {
    await expectNaverFails(
        () => MockClient((_) async => throw http.ClientException('끊김')));
  });
}
