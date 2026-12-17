import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/utils/gov_data_api.dart';

/// 공공데이터(data.go.kr) 연결: 앱은 서버(/api/gov/...)만 부르고, 결과·오류를 올바르게 다룬다.
void main() {
  Map<String, dynamic> wrap(dynamic items, {String rc = '00'}) => {
        'response': {
          'header': {'resultCode': rc, 'resultMsg': rc == '00' ? 'NORMAL SERVICE.' : 'SERVICE_KEY_IS_NOT_REGISTERED_ERROR'},
          'body': {'items': items, 'totalCount': 2},
        },
      };

  test('parseGovItems: 여러 건(List)과 한 건(Map) 모두 목록으로 꺼낸다', () {
    final many = parseGovItems(wrap({
      'item': [
        {'title': '연남동 플리마켓'},
        {'title': '망원 한강 음악회'},
      ]
    }));
    expect(many.map((e) => e['title']), ['연남동 플리마켓', '망원 한강 음악회']);

    final one = parseGovItems(wrap({'item': {'title': '하나뿐인 전시'}}));
    expect(one.single['title'], '하나뿐인 전시');
  });

  test('parseGovItems: 0건이면 빈 목록(items 가 빈 문자열로 오는 서비스 대비)', () {
    expect(parseGovItems(wrap('')), isEmpty);
    expect(parseGovItems(wrap({'item': []})), isEmpty);
  });

  test('parseGovItems: HTTP 200 이어도 결과 코드가 정상이 아니면 실패로 던진다', () {
    expect(
      () => parseGovItems(wrap('', rc: '30')),
      throwsA(isA<GovDataException>().having((e) => e.resultCode, 'resultCode', '30')),
    );
  });

  test('parseGovItems: TourAPI 식 정상 코드 0000 도 통과', () {
    expect(parseGovItems(wrap({'item': {'title': 'x'}}, rc: '0000')).length, 1);
  });

  test('fetchGovItems: 서버 /api/gov/<경로> 를 토큰과 함께 부르고 키는 보내지 않는다', () async {
    late http.Request seen;
    final client = MockClient((req) async {
      seen = req;
      return http.Response.bytes(utf8.encode(jsonEncode(wrap({'item': {'title': '연남동 전시'}}))), 200);
    });
    final items = await fetchGovItems(
      'B553457/cultureinfo/area2',
      query: {'keyword': '연남동', 'numOfRows': '20'},
      client: client,
      idToken: () async => 'tok',
      baseUrl: 'https://server.test',
    );
    expect(items.single['title'], '연남동 전시');
    expect(seen.url.path, '/api/gov/B553457/cultureinfo/area2');
    expect(seen.url.queryParameters['keyword'], '연남동');
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(seen.url.queryParameters.keys.map((k) => k.toLowerCase()), isNot(contains('servicekey')),
        reason: '키는 서버만 붙인다');
  });

  test('fetchGovItems: 로그인 안 했으면 서버에 묻지 않고 NOT_SIGNED_IN', () async {
    var called = false;
    final client = MockClient((_) async {
      called = true;
      return http.Response('{}', 200);
    });
    await expectLater(
      fetchGovItems('B553457/cultureinfo/area2', client: client, idToken: () async => null),
      throwsA(isA<GovDataException>().having((e) => e.code, 'code', 'NOT_SIGNED_IN')),
    );
    expect(called, isFalse);
  });

  test('fetchGovItems: 이상한 경로는 서버에 보내기 전에 거절', () async {
    final client = MockClient((_) async => http.Response('{}', 200));
    for (final bad in ['../x', 'B553457', 'a b/c', 'evil.com/x']) {
      await expectLater(
        fetchGovItems(bad, client: client, idToken: () async => 'tok'),
        throwsA(isA<GovDataException>().having((e) => e.code, 'code', 'GOV_BAD_PATH')),
        reason: bad,
      );
    }
  });

  test('fetchGovItems: 서버 오류(503 미설정 등)는 원인 코드를 담아 던진다', () async {
    final client = MockClient((_) async => http.Response.bytes(
        utf8.encode(jsonEncode({'error': '공공데이터 연결이 설정되지 않았어요.', 'code': 'GOV_NOT_CONFIGURED'})), 503));
    await expectLater(
      fetchGovItems('B553457/cultureinfo/area2', client: client, idToken: () async => 'tok', baseUrl: 'https://s'),
      throwsA(isA<GovDataException>()
          .having((e) => e.status, 'status', 503)
          .having((e) => e.code, 'code', 'GOV_NOT_CONFIGURED')),
    );
  });

  test('fetchGovItems: JSON 이 아닌(XML) 응답은 GOV_NOT_JSON', () async {
    final client = MockClient((_) async => http.Response('<response/>', 200));
    await expectLater(
      fetchGovItems('B553881/someService/op', client: client, idToken: () async => 'tok', baseUrl: 'https://s'),
      throwsA(isA<GovDataException>().having((e) => e.code, 'code', 'GOV_NOT_JSON')),
    );
  });
}
