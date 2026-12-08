import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/utils/server_place_search.dart';

/// 이슈 #17: 앱이 서버의 네이버 장소 검색(/api/naver/places)을 실제로 부르고,
/// 결과·오류를 올바르게 다룬다.
void main() {
  Map<String, dynamic> okBody() => {
        'source': 'Naver Local Search',
        'places': [
          {
            'id': 'naver_a',
            'name': '건대입구역 2호선',
            'address': '서울 광진구 화양동',
            'roadAddress': '서울 광진구 아차산로 지하 243',
            'category': '교통,수송>지하철역',
            'lat': 37.5404,
            'lng': 127.0692,
          },
          // 좌표가 없는 항목은 버린다
          {'id': 'naver_b', 'name': '좌표없음', 'lat': null, 'lng': null},
          // 한국 밖 좌표는 버린다(서버가 단위를 잘못 변환한 경우 대비)
          {'id': 'naver_c', 'name': '이상한좌표', 'lat': 0.03, 'lng': 0.12},
          // 문자열 숫자도 받는다
          {'id': 'naver_d', 'name': '문자열좌표', 'address': '서울', 'lat': '37.5', 'lng': '127.0'},
        ],
      };

  test('parseServerPlaces: 도로명 주소를 우선 쓰고 좌표 없는·한국 밖 항목은 버린다', () {
    final list = parseServerPlaces(okBody());
    expect(list.map((e) => e.name), ['건대입구역 2호선', '문자열좌표']);
    expect(list.first.address, '서울 광진구 아차산로 지하 243');
    expect(list.first.lat, closeTo(37.5404, 1e-6));
    expect(list[1].lat, closeTo(37.5, 1e-6), reason: '문자열 숫자도 받는다');
  });

  test('parseServerPlaces: 이상한 응답은 빈 목록(앱이 죽지 않는다)', () {
    expect(parseServerPlaces(null), isEmpty);
    expect(parseServerPlaces('x'), isEmpty);
    expect(parseServerPlaces({'places': 'x'}), isEmpty);
    expect(parseServerPlaces({}), isEmpty);
  });

  test('searchPlacesOnServer: 로그인 토큰을 Bearer 로 붙이고 q 로 검색어를 보낸다', () async {
    late http.Request seen;
    final client = MockClient((req) async {
      seen = req;
      return http.Response(jsonEncode(okBody()), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final list = await searchPlacesOnServer('건대입구역',
        client: client,
        idToken: () async => 'TOKEN123',
        baseUrl: 'https://server.example');
    expect(seen.url.path, '/api/naver/places');
    expect(seen.url.queryParameters['q'], '건대입구역');
    expect(seen.headers['Authorization'], 'Bearer TOKEN123');
    expect(list.length, 2);
  });

  test('서버가 502(네이버 거절)면 원인 코드를 담은 예외를 던진다(조용히 삼키지 않는다)', () async {
    final client = MockClient((req) async => http.Response(
        jsonEncode({
          'error': '네이버 장소 검색에 실패했어요.',
          'code': 'NAVER_SEARCH_UPSTREAM',
          'upstreamStatus': 401,
          'upstreamCode': '024',
        }),
        502,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    expect(
      () => searchPlacesOnServer('건대',
          client: client, idToken: () async => 't', baseUrl: 'https://s'),
      throwsA(isA<ServerPlaceSearchException>()
          .having((e) => e.status, 'status', 502)
          .having((e) => e.code, 'code', 'NAVER_SEARCH_UPSTREAM')
          .having((e) => e.upstreamCode, 'upstreamCode', '024')),
    );
  });

  test('로그인 토큰이 없으면 네트워크를 부르지 않고 예외', () async {
    var called = false;
    final client = MockClient((req) async {
      called = true;
      return http.Response('{}', 200);
    });
    await expectLater(
      searchPlacesOnServer('건대',
          client: client, idToken: () async => null, baseUrl: 'https://s'),
      throwsA(isA<ServerPlaceSearchException>()
          .having((e) => e.status, 'status', 401)),
    );
    expect(called, isFalse);
  });

  test('검색어가 2글자 미만이면 요청하지 않고 빈 목록', () async {
    var called = false;
    final client = MockClient((req) async {
      called = true;
      return http.Response('{}', 200);
    });
    final list = await searchPlacesOnServer(' 가 ',
        client: client, idToken: () async => 't', baseUrl: 'https://s');
    expect(list, isEmpty);
    expect(called, isFalse);
  });

  test('placeKey: 공백·대소문자가 달라도 같은 장소는 같은 키(목록 합칠 때 중복 제거)', () {
    expect(placeKey('건대입구역 2호선', '서울 광진구'),
        placeKey('건대입구역2호선', '서울  광진구'));
    expect(placeKey('스타벅스', '서울 광진구'), isNot(placeKey('스타벅스', '서울 마포구')));
  });
}
