import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_discovery_section.dart';
import 'package:oomu_app/utils/event_region.dart';

/// #154 — '우리동네' 칩에 여수·화장이 박혀 있어 동네와 상관없이 같은 기준이었다.
/// 행사는 장소(공연장 이름)와 시·도 `region` 만 갖고 있다.
Map<String, dynamic> _event(String title, String venue, String region) => {
      'id': title,
      'title': title,
      'category': '공연·콘서트',
      'location': venue,
      'region': region,
      'period': '2099.01.01~2099.01.02',
      'image': '',
      'poster': '',
    };

final _events = [
  _event('서울 공연', '샤롯데씨어터', '서울'),
  _event('부산 공연', '벡스코 제1전시장', '부산'),
  _event('여수 공연', '여수 예울마루', ''),
];

Future<void> _openNeighborhoodChip(WidgetTester tester, String location) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: HomeDiscoverySection(
          items: const [],
          currentLocation: location,
          onShowAllBottomSheet: () {},
          trendEventsLoader: () async => _events,
        ),
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.text('우리동네'));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('EventRegion.of', () {
    test('설정 동네에서 시·도를 알아낸다', () {
      expect(EventRegion.of('영등포구 신길동'), '서울');
      expect(EventRegion.of('중구 을지로동'), '서울');
      expect(EventRegion.of('서울특별시 마포구 서교동'), '서울');
      expect(EventRegion.of('대구 중구 동성로'), '대구');
      expect(EventRegion.of('부산 해운대구 우동'), '부산');
      expect(EventRegion.of('성남시 분당구 판교동'), '경기');
      expect(EventRegion.of('인천 연수구 송도동'), '인천');
    });

    test('모르는 곳은 null (지어내지 않는다)', () {
      expect(EventRegion.of('전남 여수시 화장동'), isNull);
      expect(EventRegion.of('창원시 성산구 상남동'), isNull);
      expect(EventRegion.of('동네 미설정'), isNull);
      expect(EventRegion.of(''), isNull);
    });
  });

  group('지역 값이 있는 행사는 장소 글자로 끌어오지 않는다', () {
    test("'문수'가 울산문수축구경기장에 걸리지 않는다", () {
      expect(
          EventRegion.isNearby(
              '여수시 문수동', _event('울산 경기', '울산문수축구경기장', '울산')),
          isFalse);
    });

    test("'나성동' 안의 '성동'으로 서울 행사가 뜨지 않는다", () {
      expect(
          EventRegion.isNearby('세종시 나성동', _event('서울 팝업', '성수동 연무장길', '서울')),
          isFalse);
    });

    test('시·도 이름이 빠진 GPS 동네도 알아본다', () {
      expect(EventRegion.of('해운대구 우동'), '부산');
      expect(EventRegion.of('수성구 범어동'), '대구');
      expect(EventRegion.of('연수구 송도동'), '인천');
      expect(EventRegion.of('유성구 봉명동'), '대전');
      expect(EventRegion.of('서귀포시 중문동'), '제주');
    });
  });

  for (final c in [
    ('영등포구 신길동', '서울 공연'),
    ('부산 해운대구 우동', '부산 공연'),
    ('전남 여수시 화장동', '여수 공연'),
  ]) {
    testWidgets('${c.$1} 의 우리동네는 ${c.$2} 만', (tester) async {
      await mockNetworkImagesFor(() async {
        await _openNeighborhoodChip(tester, c.$1);
        for (final title in ['서울 공연', '부산 공연', '여수 공연']) {
          expect(find.text(title),
              title == c.$2 ? findsOneWidget : findsNothing,
              reason: title);
        }
      });
    });
  }

  testWidgets('전국 행사는 우리동네로 치지 않는다', (tester) async {
    await mockNetworkImagesFor(() async {
      expect(
          EventRegion.isNearby(
              '영등포구 신길동', _event('영화', '전국 멀티플렉스', '전국')),
          isFalse);
    });
  });
}
