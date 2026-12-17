import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/utils/crowd_tags.dart';

void main() {
  group('submitCrowdTag', () {
    test('로그인 토큰과 태그·구역을 서버에 보낸다', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return http.Response(
            jsonEncode({'ok': true, 'counted': true, 'count': 2}), 200);
      });
      final ok = await submitCrowdTag('보드게임 카페 탐방', 'game',
          client: client,
          idToken: () async => 'tok',
          baseUrl: 'https://example.test');
      expect(ok, isTrue);
      expect(seen.url.toString(),
          'https://example.test/api/v1/tags/crowdsourced');
      expect(seen.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(seen.body), {'tag': '보드게임 카페 탐방', 'pillar': 'game'});
    });

    test('토큰이 없으면 보내지 않고 false', () async {
      var called = false;
      final client = MockClient((req) async {
        called = true;
        return http.Response('{}', 200);
      });
      final ok = await submitCrowdTag('가나다', 'game',
          client: client, idToken: () async => null, baseUrl: 'https://x.test');
      expect(ok, isFalse);
      expect(called, isFalse);
    });

    test('서버가 거절하거나 네트워크가 실패해도 예외 없이 false', () async {
      final bad = MockClient((req) async => http.Response('{"error":"x"}', 429));
      expect(
          await submitCrowdTag('가나다', 'game',
              client: bad, idToken: () async => 't', baseUrl: 'https://x.test'),
          isFalse);
      final boom = MockClient((req) async => throw http.ClientException('down'));
      expect(
          await submitCrowdTag('가나다', 'game',
              client: boom, idToken: () async => 't', baseUrl: 'https://x.test'),
          isFalse);
    });
  });

  group('fetchCrowdTags', () {
    test('구역을 물어 추천 태그 글자만 돌려준다(이상한 항목은 버린다)', () async {
      late Uri seen;
      final client = MockClient((req) async {
        seen = req.url;
        return http.Response(
            jsonEncode({
              'tags': [
                {'tag': '레고 조립 모임', 'count': 4},
                {'tag': '', 'count': 9},
                {'count': 3},
                'x',
                {'tag': '심야 보드게임', 'count': 3},
              ]
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });
      final list = await fetchCrowdTags('game',
          client: client, idToken: () async => 't', baseUrl: 'https://x.test');
      expect(seen.queryParameters['pillar'], 'game');
      expect(list, ['레고 조립 모임', '심야 보드게임']);
    });

    test('실패하면 빈 목록(화면이 막히지 않는다)', () async {
      final bad = MockClient((req) async => http.Response('nope', 500));
      expect(
          await fetchCrowdTags('game',
              client: bad, idToken: () async => 't', baseUrl: 'https://x.test'),
          isEmpty);
      expect(
          await fetchCrowdTags('game',
              client: bad, idToken: () async => null, baseUrl: 'https://x.test'),
          isEmpty);
    });
  });
}
