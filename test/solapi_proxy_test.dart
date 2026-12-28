import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/services/solapi_sms_service.dart';
import 'package:oomu_app/utils/server_config.dart';

void main() {
  // Synthetic number used only with MockClient; no SMS is sent.
  final phone = '010${List.filled(8, '0').join()}';
  test('send uses only server proxy with normalized phone', () async {
    final service = SolapiSmsService.withClient(MockClient((request) async {
      expect(request.url.toString(),
          '${ServerConfig.serverProxyUrl}/api/sms/send');
      expect(jsonDecode(request.body), {'phone': phone});
      expect(request.headers.containsKey('Authorization'), isFalse);
      return http.Response('{"success":true}', 200);
    }));
    expect(
        (await service.sendVerificationCode('+82${phone.substring(1)}'))
            .isSuccess,
        isTrue);
  });

  test('old success cannot bypass server verification on subsequent code',
      () async {
    var calls = 0;
    final service = SolapiSmsService.withClient(MockClient((_) async {
      calls++;
      return calls == 1
          ? http.Response('{"success":true,"verified":true}', 200)
          : http.Response('{"success":false,"verified":false}', 400);
    }));
    expect(
        await service.verifyCode(rawPhone: phone, inputCode: '654321'), isTrue);
    expect(await service.verifyCode(rawPhone: phone, inputCode: '000000'),
        isFalse);
    expect(calls, 2);
  });

  test('invalid phone and nonnumeric OTP never reach network', () async {
    final service = SolapiSmsService.withClient(MockClient((_) async {
      fail('Invalid input must not reach server');
    }));
    expect((await service.sendVerificationCode(phone.substring(1))).isSuccess,
        isFalse);
    expect(await service.verifyCode(rawPhone: phone, inputCode: 'abcdef'),
        isFalse);
  });

  test('error status and malformed responses never verify', () async {
    for (final response in [
      http.Response('{"success":true,"verified":true}', 503),
      http.Response('<html>Unavailable</html>', 200),
      http.Response('{"success":false,"verified":true}', 200),
    ]) {
      final service =
          SolapiSmsService.withClient(MockClient((_) async => response));
      expect(await service.verifyCode(rawPhone: phone, inputCode: '654321'),
          isFalse);
    }
  });

  test('checkDuplicate sends the flag and maps 409 to alreadyRegistered', () async {
    final service = SolapiSmsService.withClient(MockClient((request) async {
      expect(jsonDecode(request.body), {'phone': phone, 'checkDuplicate': true});
      return http.Response(
          '{"success":false,"code":"PHONE_ALREADY_REGISTERED"}', 409);
    }));
    final res =
        await service.sendVerificationCode(phone, checkDuplicate: true);
    expect(res.isSuccess, isFalse);
    expect(res.alreadyRegistered, isTrue);
  });

  test('a plain 409 or 500 is not treated as already registered', () async {
    for (final response in [
      http.Response('{"success":false}', 409),
      http.Response('{"success":false,"code":"X"}', 500),
    ]) {
      final service =
          SolapiSmsService.withClient(MockClient((_) async => response));
      final res =
          await service.sendVerificationCode(phone, checkDuplicate: true);
      expect(res.alreadyRegistered, isFalse);
      expect(res.isSuccess, isFalse);
    }
  });

  // #123: 번호는 살아 있는 계정 하나에만 묶인다. 인증을 끝낸 번호를 서버가 내 계정에 묶는다.
  group('claimPhone (#123)', () {
    SolapiSmsService serviceReplying(http.Response response,
        {void Function(http.Request)? onRequest, String? token = 'tkn'}) {
      return SolapiSmsService.withClient(
        MockClient((request) async {
          onRequest?.call(request);
          return response;
        }),
        idToken: () async => token,
      );
    }

    test('sends the phone with the login token to /api/phone/claim', () async {
      late http.Request seen;
      final service = serviceReplying(
          http.Response('{"success":true}', 200),
          onRequest: (r) => seen = r);
      final result = await service.claimPhone('+82${phone.substring(1)}');
      expect(result.status, PhoneClaimStatus.ok);
      expect(seen.url.toString(), '${ServerConfig.serverProxyUrl}/api/phone/claim');
      expect(jsonDecode(seen.body), {'phone': phone});
      expect(seen.headers['Authorization'], 'Bearer tkn');
    });

    test('409 already registered is reported, other failures never count as ok',
        () async {
      expect(
          (await serviceReplying(http.Response(
                      '{"success":false,"code":"PHONE_ALREADY_REGISTERED"}',
                      409))
                  .claimPhone(phone))
              .status,
          PhoneClaimStatus.alreadyRegistered);
      expect(
          (await serviceReplying(http.Response(
                      '{"success":false,"code":"PHONE_NOT_VERIFIED"}', 400))
                  .claimPhone(phone))
              .status,
          PhoneClaimStatus.notVerified);
      for (final response in [
        http.Response('{"success":true}', 503),
        http.Response('<html>down</html>', 200),
        http.Response('{"success":false}', 200),
      ]) {
        expect((await serviceReplying(response).claimPhone(phone)).status,
            PhoneClaimStatus.failed);
      }
    });

    test('a network error or a missing login fails without claiming', () async {
      final down = SolapiSmsService.withClient(
          MockClient((_) async => throw http.ClientException('down')),
          idToken: () async => 'tkn');
      expect((await down.claimPhone(phone)).status, PhoneClaimStatus.failed);
      final loggedOut = SolapiSmsService.withClient(
          MockClient((_) async => fail('no token, no request')),
          idToken: () async => null);
      expect((await loggedOut.claimPhone(phone)).status, PhoneClaimStatus.failed);
      expect((await serviceReplying(http.Response('{}', 200)).claimPhone('0101')).status,
          PhoneClaimStatus.failed);
    });

    test('duplicate check on send carries the login token so my own number passes',
        () async {
      late http.Request seen;
      final service = serviceReplying(http.Response('{"success":true}', 200),
          onRequest: (r) => seen = r);
      await service.sendVerificationCode(phone, checkDuplicate: true);
      expect(seen.headers['Authorization'], 'Bearer tkn');
      await service.sendVerificationCode(phone);
      expect(seen.headers.containsKey('Authorization'), isFalse);
    });
  });

  test('findEmailByPhone returns masked accounts from the server only', () async {
    final service = SolapiSmsService.withClient(MockClient((request) async {
      expect(request.url.path, endsWith('/api/auth/find-email'));
      expect(jsonDecode(request.body), {'phone': phone, 'code': '123456'});
      return http.Response(
          '{"success":true,"accounts":[{"provider":"email","email":"abc***@x.com"},{"provider":"kakao","email":""}]}',
          200);
    }));
    final res =
        await service.findEmailByPhone(rawPhone: phone, inputCode: '123456');
    expect(res.accounts!.length, 2);
    expect(res.accounts!.first.maskedEmail, 'abc***@x.com');
    expect(res.accounts!.last.provider, 'kakao');
  });

  test('findEmailByPhone fails closed on 400, 500 and bad input', () async {
    for (final response in [
      http.Response('{"success":false}', 400),
      http.Response('oops', 500),
    ]) {
      final service =
          SolapiSmsService.withClient(MockClient((_) async => response));
      final res =
          await service.findEmailByPhone(rawPhone: phone, inputCode: '123456');
      expect(res.accounts, isNull);
      expect(res.errorMessage, isNotNull);
    }
    final never = SolapiSmsService.withClient(
        MockClient((_) async => fail('must not reach network')));
    expect((await never.findEmailByPhone(rawPhone: phone, inputCode: 'abc'))
        .accounts, isNull);
  });
}
