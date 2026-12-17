import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/utils/gps_verify.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

void main() {
  test('좌표를 로그인 토큰과 함께 서버에 보내고, 인증되면 뭉갠 좌표를 돌려받는다', () async {
    late http.Request seen;
    final client = MockClient((req) async {
      seen = req;
      return http.Response(
          jsonEncode({
            'verified': true,
            'geoCell': {'lat': 37.55, 'lng': 127.06}
          }),
          200,
          headers: _json);
    });
    final r = await verifyGpsOnServer(37.5461, 127.0577,
        client: client, idToken: () async => 't', baseUrl: 'https://x.test');
    expect(seen.url.path, '/api/v1/profile/verify-gps');
    expect(seen.headers['Authorization'], 'Bearer t');
    expect(jsonDecode(seen.body), {'lat': 37.5461, 'lng': 127.0577});
    expect(r.status, GpsVerifyStatus.ok);
    expect(r.geoLat, 37.55);
    expect(r.geoLng, 127.06);
  });

  test('서버 거절 이유(멀다·동네 없음·한도)를 구분하고 서버 문구를 그대로 쓴다', () async {
    Future<GpsVerifyResult> call(int code, String c, String msg) =>
        verifyGpsOnServer(37.5, 127.0,
            client: MockClient((_) async => http.Response(
                jsonEncode({'error': msg, 'code': c}), code,
                headers: _json)),
            idToken: () async => 't',
            baseUrl: 'https://x.test');
    final far = await call(403, 'GPS_TOO_FAR', '지금 위치가 설정한 동네와 달라요.');
    expect(far.status, GpsVerifyStatus.tooFar);
    expect(far.message, '지금 위치가 설정한 동네와 달라요.');
    expect((await call(409, 'NO_LOCATION', '먼저 동네를 설정해 주세요.')).status,
        GpsVerifyStatus.noLocation);
    expect((await call(429, 'LIMIT', '내일 다시')).status, GpsVerifyStatus.limit);
    expect((await call(502, 'GEOCODE_FAILED', '확인 못 함')).status,
        GpsVerifyStatus.failed);
  });

  test('토큰이 없거나 네트워크가 끊겨도 예외 없이 failed', () async {
    final noToken = await verifyGpsOnServer(37.5, 127.0,
        client: MockClient((_) async => http.Response('{}', 200)),
        idToken: () async => null,
        baseUrl: 'https://x.test');
    expect(noToken.status, GpsVerifyStatus.failed);
    final down = await verifyGpsOnServer(37.5, 127.0,
        client: MockClient((_) async => throw http.ClientException('down')),
        idToken: () async => 't',
        baseUrl: 'https://x.test');
    expect(down.status, GpsVerifyStatus.failed);
    expect(down.message, isNotEmpty);
  });

  test('인증됐다는 응답인데 좌표가 이상하면 인증으로 치지 않는다', () async {
    final r = await verifyGpsOnServer(37.5, 127.0,
        client: MockClient((_) async =>
            http.Response(jsonEncode({'verified': true}), 200, headers: _json)),
        idToken: () async => 't',
        baseUrl: 'https://x.test');
    expect(r.status, GpsVerifyStatus.failed);
  });
}
