import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/utils/public_spaces.dart';
import 'package:oomu_app/utils/server_place_search.dart';

/// 이슈 #165: 공유누리 공공 공간을 서버(/api/eshare/near)에서 받아 온다.
void main() {
  final row = {
    'id': 'A1',
    'name': '둔덕동주민센터 본관3층',
    'address': '전남광주통합특별시 여수시 좌수영로 509 (둔덕동) 둔덕동주민센터 3층',
    'lat': 34.77,
    'lng': 127.69,
    'reserveUrl': 'https://www.eshare.go.kr/x',
    'distance': 4600,
  };
  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});

  test('이름·좌표·거리가 없는 항목과 이상한 응답은 버린다', () {
    final list = parsePublicSpaces({
      'spaces': [
        row,
        {...row, 'name': ' '},
        {...row, 'lat': null},
        {...row, 'distance': null},
        {...row, 'reserveUrl': 'javascript:alert(1)'},
        'x',
      ]
    });
    expect(list.length, 2);
    expect(list.first.shortAddress, '여수시 좌수영로 509');
    expect(list.first.reserveUrl, 'https://www.eshare.go.kr/x');
    expect(list.last.reserveUrl, '', reason: '웹 주소가 아니면 열지 않는다');
    expect(parsePublicSpaces(null), isEmpty);
    expect(parsePublicSpaces({'spaces': 'x'}), isEmpty);
  });

  test('짧은 이름은 모임 장소로 적을 때 주소를 붙인다', () {
    PublicSpace space(String name, String address) => PublicSpace(
        id: '1', name: name, address: address, lat: 1, lng: 1, meters: 1);
    expect(space('소회의실', '전남 여수시 삼동3길 13 (주삼동) 3층').placeLabel,
        '소회의실, 여수시 삼동3길 13');
    expect(space('둔덕동주민센터 본관3층', '전남 여수시 좌수영로 509').placeLabel, '둔덕동주민센터 본관3층');
    expect(space('회의실', '세종특별자치시 한누리대로 2130').placeLabel,
        '회의실, 세종특별자치시 한누리대로 2130');
    expect(space('회의실', '').placeLabel, '회의실');
  });

  test('로그인 토큰을 붙여 종류·좌표로 묻는다', () async {
    late http.Request seen;
    final list =
        await fetchPublicSpaces(PublicSpaceType.meeting, 34.775, 127.645,
            client: MockClient((req) async {
              seen = req;
              return json({
                'spaces': [row]
              });
            }),
            idToken: () async => 'TOKEN',
            baseUrl: 'https://server.example');
    expect(seen.url.toString(),
        'https://server.example/api/eshare/near/meeting?lat=34.775&lng=127.645');
    expect(seen.headers['Authorization'], 'Bearer TOKEN');
    expect(list.single.name, '둔덕동주민센터 본관3층');
  });

  test('실패는 빈 목록으로 숨기지 않고 원인 코드와 함께 알린다', () async {
    Future<Object?> run(http.Response res, {String? token = 'T'}) async {
      try {
        await fetchPublicSpaces(PublicSpaceType.parking, 1, 1,
            client: MockClient((_) async => res),
            idToken: () async => token,
            baseUrl: 'https://server.example');
        return null;
      } on PublicSpaceException catch (e) {
        return e.code;
      }
    }

    expect(
        await run(json({'code': 'ESHARE_UPSTREAM'}, 502)), 'ESHARE_UPSTREAM');
    expect(await run(http.Response('<html>', 200)), 'BAD_RESPONSE');
    expect(await run(json({'spaces': []}), token: null), 'NOT_SIGNED_IN');
  });

  group('동네 가운데 좌표', () {
    ServerPlace place(String address) => ServerPlace(
        name: '행정복지센터',
        address: address,
        category: '',
        lat: 37.52,
        lng: 126.99);

    test('표에 있는 동네는 서버에 묻지 않는다', () async {
      final c = await regionCenter('전남 여수시 화장동',
          search: (_) => throw StateError('묻지 않아야 한다'));
      expect(c!.lat, closeTo(34.77, 0.05));
    });

    test('동 이름만 같은 다른 구의 좌표를 쓰지 않는다', () async {
      // 표에는 강남구 신사동만 있다. 관악구·은평구에도 신사동이 있다.
      final asked = <String>[];
      final c = await regionCenter('은평구 신사동', search: (q) async {
        asked.add(q);
        return [place('서울 강남구 신사동 1'), place('서울 은평구 신사동 2')];
      });
      expect(asked, ['은평구 신사동 행정복지센터']);
      expect(c!.lng, 126.99);
    });

    test('못 찾거나 동네를 안 정했으면 null', () async {
      expect(await regionCenter('은평구 없는동', search: (_) async => []), isNull);
      expect(await regionCenter(' '), isNull);
      expect(await regionCenter('동네 미설정'), isNull);
    });
  });

  test('회의실은 스터디·회의·미팅 모임에만 권한다', () {
    bool on(String sub, {String title = '', List<String> tags = const []}) =>
        suggestsMeetingRoom(subCategory: sub, title: title, tags: tags);
    expect(on('소셜 게더링 (모임 아지트)'), isTrue);
    expect(on('카페 & 디저트', title: '토익 스터디 하실 분'), isTrue);
    expect(on('카페 & 디저트', tags: ['소소한 동네 독서&자기계발 스터디']), isTrue);
    expect(on('카페 & 디저트', title: '퇴근 후 커피'), isFalse);
    expect(on('동네 술 한잔'), isFalse);
    expect(on('야외 액티비티', title: '저녁 산책'), isFalse);
    expect(on('카페 & 디저트', title: '같이 책 읽어요'), isTrue);
  });

  test('확실한 표현이 있을 때만 회의실을 권한다', () {
    bool on(String title, {List<String> tags = const []}) =>
        suggestsMeetingRoom(subCategory: '카페 & 디저트', title: title, tags: tags);
    // 에이전트 검수에서 잘못 뜬 제목들
    for (final title in [
      '저녁 산책 모임',
      '산책 같이 하실 분',
      '한강의 야경 보러 가요',
      '최강의 매운맛 도전',
      '정책 이야기',
      '책임감 있는 러닝 메이트',
      '책가방 나눔',
      '동네 책방 투어',
      '토론토 맛집 추억',
      '교회의 밤',
      '우리 사회의 온기',
      '기회의 땅 여행기',
      '회의감 드는 날 한잔',
      '3:3 미팅',
      '3vs3 미팅',
      '솔로 남녀 미팅',
      '목공부터 배우는 원데이 클래스',
      '배구공부터 챙겨 오세요',
      'OTT 구독서비스 4인 팟',
      '보컬 레코딩 체험',
      '비대면접수 마라톤 같이 뛰어요',
      '코딩 끝나고 치맥',
      '강의 말고 바다 보러 가요',
    ]) {
      expect(on(title), isFalse, reason: title);
    }
    expect(on('같이 놀아요', tags: ['미팅', '3:3']), isFalse);
    for (final title in [
      '토익 스터디',
      '같이 공부해요',
      '독서토론',
      '책모임 하실 분',
      '책 같이 읽으실 분',
      '그림책 읽는 엄마들',
      '북클럽',
      '회의 장소 구해요',
      '정기회의 장소 구해요',
      '팀회의 하실 분',
      '입주민 대표 주민회의',
      '팀 미팅 장소 구해요',
      '조별과제 하실 분',
      '카페에서 모각코',
    ]) {
      expect(on(title), isTrue, reason: title);
    }
  });
}
