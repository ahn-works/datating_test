import 'dart:async';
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

  // 이슈 #17(추가): 어느 지역의 장소든 검색되고, 가까운 곳이 먼저 나온다.
  test('placeQueryVariants: 지역이 없으면 "내 구 + 검색어"와 검색어 그대로 둘 다 묻는다', () {
    expect(placeQueryVariants('스타벅스', '광진구'), ['광진구 스타벅스', '스타벅스']);
    expect(placeQueryVariants('광진 스타벅스', '광진구'), ['광진 스타벅스']);
    expect(placeQueryVariants('스타벅스', ''), ['스타벅스']);
  });

  test('placeQueryVariants: 동네를 알면 "구 동네 검색어"를 가장 먼저 묻는다(가까운 곳이 먼저 잡히게)', () {
    expect(placeQueryVariants('국밥', '여수시', dong: '화장동'),
        ['여수시 화장동 국밥', '여수시 국밥', '국밥']);
    // 검색어에 동네가 이미 있으면 동네를 또 붙이지 않는다.
    expect(placeQueryVariants('화장동 국밥', '여수시', dong: '화장동'),
        ['여수시 화장동 국밥', '화장동 국밥']);
    // 구 이름이 이미 있으면 그대로만.
    expect(placeQueryVariants('여수 국밥', '여수시', dong: '화장동'), ['여수 국밥', '화장동 여수 국밥']);
    // 동네를 모르면 예전과 같다.
    expect(placeQueryVariants('국밥', '여수시'), ['여수시 국밥', '국밥']);
  });

  ServerPlace sp(String name, double lat, double lng, [String addr = '주소']) =>
      ServerPlace(
          name: name, address: addr, category: '', lat: lat, lng: lng);

  test('dedupeNearestFirst: 같은 장소는 한 번만, 기준점에서 가까운 순', () {
    final list = dedupeNearestFirst([
      sp('부산점', 35.1, 129.0),
      sp('건대점', 37.54, 127.07, '서울 광진구'),
      sp('건대점', 37.54, 127.07, '서울  광진구'), // 공백만 다른 중복
      sp('강남점', 37.50, 127.03),
    ], 37.5405, 127.0692);
    expect(list.map((e) => e.name), ['건대점', '강남점', '부산점']);
  });

  test('searchPlacesNearby: 다른 구 장소도 남기고, 한쪽 검색이 실패해도 다른 쪽 결과를 쓴다', () async {
    final seenQueries = <String>[];
    final client = MockClient((req) async {
      final q = req.url.queryParameters['q']!;
      seenQueries.add(q);
      if (q.startsWith('광진구')) {
        return http.Response(jsonEncode({'error': 'x', 'code': 'NAVER_SEARCH_UPSTREAM'}), 502);
      }
      return http.Response(
          jsonEncode({
            'places': [
              {'name': '부산 스타벅스', 'address': '부산', 'lat': 35.1, 'lng': 129.0},
              {'name': '건대 스타벅스', 'address': '서울 광진구', 'lat': 37.54, 'lng': 127.07},
            ]
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final list = await searchPlacesNearby('스타벅스',
        city: '광진구',
        lat: 37.5405,
        lng: 127.0692,
        client: client,
        idToken: () async => 't',
        baseUrl: 'https://s');
    expect(seenQueries.toSet(), {'광진구 스타벅스', '스타벅스'});
    expect(list.map((e) => e.name), ['건대 스타벅스', '부산 스타벅스'],
        reason: '다른 지역 장소도 버리지 않고, 가까운 순');
  });

  test('searchPlacesNearby: 두 검색이 모두 실패하면 오류를 던진다(조용히 빈 목록 아님)', () async {
    final client = MockClient((req) async => http.Response('{}', 502));
    await expectLater(
      searchPlacesNearby('카페',
          city: '광진구',
          lat: 37.5,
          lng: 127.0,
          client: client,
          idToken: () async => 't',
          baseUrl: 'https://s'),
      throwsA(isA<ServerPlaceSearchException>()),
    );
  });

  // #17: 한 검색이 시간 초과(8초)·연결 끊김으로 실패했을 때 예외 종류가 ServerPlaceSearchException 이
  // 아니라서 그대로 위로 올라갔고, 화면이 이미 보여 준 목록까지 비웠다("목록이 떴다가 사라짐").
  test('searchPlacesNearby: 한 검색이 시간 초과·연결 끊김으로 실패해도 다른 검색 결과를 쓴다', () async {
    final client = MockClient((req) async {
      final q = req.url.queryParameters['q']!;
      if (q == '광진구 화양동 스타벅스') throw TimeoutException('8초 안에 응답 없음');
      if (q == '광진구 스타벅스') throw http.ClientException('연결이 끊겼어요');
      return http.Response(
          jsonEncode({
            'places': [
              {'name': '건대 스타벅스', 'address': '서울 광진구', 'lat': 37.54, 'lng': 127.07},
            ]
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final list = await searchPlacesNearby('스타벅스',
        city: '광진구',
        dong: '화양동',
        lat: 37.5405,
        lng: 127.0692,
        client: client,
        idToken: () async => 't',
        baseUrl: 'https://s');
    expect(list.map((e) => e.name), ['건대 스타벅스'],
        reason: '두 검색이 예외로 끝나도 성공한 검색의 결과는 남는다');
  });

  test('searchPlacesNearby: 모두 시간 초과면 ServerPlaceSearchException 으로 알린다(모르는 예외로 새지 않는다)',
      () async {
    final client =
        MockClient((req) async => throw TimeoutException('8초 안에 응답 없음'));
    await expectLater(
      searchPlacesNearby('카페',
          city: '광진구',
          lat: 37.5,
          lng: 127.0,
          client: client,
          idToken: () async => 't',
          baseUrl: 'https://s'),
      throwsA(isA<ServerPlaceSearchException>()
          .having((e) => e.code, 'code', 'NETWORK')),
    );
  });

  test('searchPlacesNearby: 느린 검색을 기다리지 않고 먼저 온 결과부터 onPartial 로 알린다', () async {
    final partials = <List<String>>[];
    final client = MockClient((req) async {
      final q = req.url.queryParameters['q']!;
      if (!q.startsWith('광진구')) {
        // 검색어 그대로(전국) 쪽은 느리다
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return http.Response(
            jsonEncode({
              'places': [
                {'name': '부산 스타벅스', 'address': '부산', 'lat': 35.1, 'lng': 129.0},
              ]
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(
          jsonEncode({
            'places': [
              {'name': '건대 스타벅스', 'address': '서울 광진구', 'lat': 37.54, 'lng': 127.07},
            ]
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final done = await searchPlacesNearby('스타벅스',
        city: '광진구',
        lat: 37.5405,
        lng: 127.0692,
        client: client,
        idToken: () async => 't',
        baseUrl: 'https://s',
        onPartial: (l) => partials.add(l.map((e) => e.name).toList()));
    expect(partials.first, ['건대 스타벅스'], reason: '빠른 쪽이 먼저 화면에 간다');
    expect(partials.last, ['건대 스타벅스', '부산 스타벅스']);
    expect(done.map((e) => e.name), ['건대 스타벅스', '부산 스타벅스']);
  });

  // ── #17 한 번에 5곳 고정 ────────────────────────────────────────────
  // 네이버 지역 검색은 한 번에 5곳을 준다. 변형 검색어 3개 + 앱 내장 목록을 합치면 15~25곳이 되어
  // 개수가 들쭉날쭉했다. 한 번의 검색이 보여 주는 장소는 5곳으로 고정한다.

  ServerPlace spc(String name, double lat, double lng,
          {String addr = '주소', String cat = ''}) =>
      ServerPlace(name: name, address: addr, category: cat, lat: lat, lng: lng);

  ({String name, String category, String address, double lat, double lng})
      readSp(ServerPlace p) => (
            name: p.name,
            category: p.category,
            address: p.address,
            lat: p.lat,
            lng: p.lng
          );

  test('kPlaceSearchLimit 은 5', () {
    expect(kPlaceSearchLimit, 5);
  });

  test('placeMatchTier: 검색어의 모든 낱말이 이름·분류·주소에 있으면 0, 아니면 1', () {
    expect(placeMatchTier('스타벅스', name: '스타벅스 건대점'), 0);
    expect(placeMatchTier('스타벅스 건대', name: '스타벅스 건대입구역점'), 0);
    expect(
        placeMatchTier('스타벅스 건대',
            name: '스타벅스 화양점', address: '서울 광진구 화양동'),
        1);
    expect(placeMatchTier('국밥', name: '할매집', category: '음식점>한식>국밥'), 0,
        reason: '분류에 검색어가 있으면 맞는 곳');
    expect(
        placeMatchTier('화양동 카페',
            name: '블루보틀', category: '카페', address: '서울 광진구 화양동'),
        0);
    expect(placeMatchTier('starbucks', name: 'Starbucks 강남'), 0,
        reason: '대소문자는 구분하지 않는다');
  });

  test('pickTopPlaces: 후보가 많아도 5곳만 돌려준다', () {
    final cands = [
      for (var i = 0; i < 12; i++) spc('스타벅스 $i호점', 37.54 + i * 0.001, 127.07),
    ];
    final r = pickTopPlaces(cands, '스타벅스',
        lat: 37.54, lng: 127.07, read: readSp);
    expect(r.length, 5);
    expect(r.map((e) => e.name),
        ['스타벅스 0호점', '스타벅스 1호점', '스타벅스 2호점', '스타벅스 3호점', '스타벅스 4호점'],
        reason: '같은 단계에서는 가까운 순');
  });

  test('pickTopPlaces: 이름이 정확히 맞는 먼 곳이, 가깝지만 안 맞는 곳보다 먼저 나온다', () {
    final cands = [
      for (var i = 0; i < 6; i++) spc('카페${String.fromCharCode(65 + i)}', 37.54 + i * 0.001, 127.07),
      spc('스타벅스 여수죽림점', 34.8, 127.7, addr: '전남 여수시'),
    ];
    final r = pickTopPlaces(cands, '스타벅스 여수죽림점',
        lat: 37.54, lng: 127.07, read: readSp);
    expect(r.length, 5);
    expect(r.first.name, '스타벅스 여수죽림점');
    expect(r.skip(1).map((e) => e.name), ['카페A', '카페B', '카페C', '카페D']);
  });

  test('pickTopPlaces: 같은 장소(이름+주소)는 한 번만, 5곳보다 적으면 있는 만큼', () {
    final r = pickTopPlaces([
      spc('건대점', 37.54, 127.07, addr: '서울 광진구'),
      spc('건대점', 37.54, 127.07, addr: '서울  광진구'),
      spc('강남점', 37.50, 127.03),
    ], '점', lat: 37.54, lng: 127.07, read: readSp);
    expect(r.map((e) => e.name), ['건대점', '강남점']);
  });

  Map<String, dynamic> place(String name, double lat) =>
      {'name': name, 'address': '서울 광진구 $name', 'lat': lat, 'lng': 127.07};

  http.Response json200(List<Map<String, dynamic>> places) =>
      http.Response(jsonEncode({'places': places}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});

  test('searchPlacesNearby: 변형 검색어 3개가 5곳씩 줘도 화면에는 5곳만 간다(중간 결과도 5곳 이하)', () async {
    final partialSizes = <int>[];
    final client = MockClient((req) async {
      final q = req.url.queryParameters['q']!;
      final base = q.startsWith('광진구 화양동') ? 37.540 : (q.startsWith('광진구') ? 37.550 : 37.560);
      return json200([
        for (var i = 0; i < 5; i++) place('스타벅스 ${q.hashCode % 97}-$i', base + i * 0.0001),
      ]);
    });
    final list = await searchPlacesNearby('스타벅스',
        city: '광진구',
        dong: '화양동',
        lat: 37.5405,
        lng: 127.0692,
        client: client,
        idToken: () async => 't',
        baseUrl: 'https://s',
        onPartial: (l) => partialSizes.add(l.length));
    expect(list.length, 5);
    expect(partialSizes, isNotEmpty);
    expect(partialSizes.every((n) => n <= 5), isTrue,
        reason: '먼저 온 결과를 보여 주는 중에도 5곳을 넘지 않는다: $partialSizes');
  });

  test('searchPlacesNearby: 이름이 정확히 맞는 곳(검색어 그대로 쪽 결과)이 가까운 다른 곳에 밀려 잘리지 않는다', () async {
    final client = MockClient((req) async {
      final q = req.url.queryParameters['q']!;
      if (q == '스타벅스 여수죽림점') {
        return json200([
          {'name': '스타벅스 여수죽림점', 'address': '전남 여수시', 'lat': 34.80, 'lng': 127.70},
        ]);
      }
      return json200([
        for (var i = 0; i < 5; i++) place('스타벅스 건대${q.length}-$i', 37.540 + i * 0.0002),
      ]);
    });
    final list = await searchPlacesNearby('스타벅스 여수죽림점',
        city: '광진구',
        dong: '화양동',
        lat: 37.5405,
        lng: 127.0692,
        client: client,
        idToken: () async => 't',
        baseUrl: 'https://s');
    expect(list.length, 5);
    expect(list.first.name, '스타벅스 여수죽림점');
  });
}
