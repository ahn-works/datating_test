import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/home/home_meetup_section.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

/// #151 — 검색으로 고른 장소 이름에 동네 글자가 없으면('조선다방') 그 동네
/// 모임인데도 홈 목록에서 빠졌다. 저장된 좌표가 가리키는 동네에도 같은 지역 규칙을 적용한다.
const _me = '전남 여수시 화장동'; // 동네 중심 34.7750, 127.6450

Map<String, dynamic> _meetup(String title, String location,
        {Object? lat, Object? lng}) =>
    {
      'id': title,
      'title': title,
      'location': location,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
    };

void main() {
  group('matchesMeetupRegion', () {
    bool match(Map<String, dynamic> m) =>
        OomuUiHelpers.matchesMeetupRegion(_me, m);

    test('동네 글자가 없어도 좌표가 가까우면 우리 동네', () {
      expect(match(_meetup('a', '조선다방', lat: 34.7760, lng: 127.6460)), isTrue);
    });

    test('다른 지역 좌표는 계속 제외', () {
      expect(match(_meetup('a', '별다방', lat: 37.5113, lng: 126.9214)), isFalse);
    });

    test('가까워도 다른 구의 모임은 섞이지 않는다', () {
      // 노량진동에서 신길동까지 약 2km
      final sinGil = _meetup('a', '별다방', lat: 37.5113, lng: 126.9214);
      expect(
          OomuUiHelpers.matchesMeetupRegion('서울 동작구 노량진동', sinGil), isFalse);
      expect(
          OomuUiHelpers.matchesMeetupRegion('서울 영등포구 신길동', sinGil), isTrue);
    });

    test('좌표표에 없는 동네 사용자에게도 같은 시의 모임이 보인다', () {
      final cafe = _meetup('a', '조선다방', lat: 34.7760, lng: 127.6460);
      expect(OomuUiHelpers.matchesMeetupRegion('전남 여수시 봉산동', cafe), isTrue);
    });

    test('좌표가 없거나 이상하면 전처럼 글자로만 본다', () {
      expect(match(_meetup('a', '조선다방')), isFalse);
      expect(match(_meetup('a', '조선다방', lat: 'x', lng: 'y')), isFalse);
      expect(match(_meetup('a', '화장동 카페')), isTrue);
    });

    test('글자가 맞으면 좌표와 상관없이 그대로 보인다', () {
      expect(
          match(_meetup('a', '화장동 카페', lat: 37.5113, lng: 126.9214)), isTrue);
    });
  });

  group('동 이름은 낱말 첫머리에서만 일치한다', () {
    bool match(String me, String place) =>
        OomuUiHelpers.matchesRegionFilter(me, place);

    test('교동은 서교동·동교동·매교동이 아니다', () {
      expect(match('전남 여수시 교동', '서울 마포구 서교동'), isFalse);
      expect(match('전남 여수시 교동', '동교동 보드게임 카페'), isFalse);
      expect(match('강원 강릉시 교동', '마포구 서교동'), isFalse);
      expect(match('강원 강릉시 교동', '수원시 매교동'), isFalse);
    });

    test('같은 동 이름은 그대로 일치한다', () {
      expect(match('전남 여수시 교동', '교동 시장 골목'), isTrue);
      expect(match('강원 강릉시 교동', '(교동)짬뽕집'), isTrue);
      expect(match('전남 여수시 화장동', '여수화장동'), isTrue);
    });

    test('좌표로 구한 서교동 모임도 교동에는 안 보인다', () {
      expect(
          OomuUiHelpers.matchesMeetupRegion('전남 여수시 교동',
              _meetup('a', '보드게임 카페', lat: 37.5550, lng: 126.9210)),
          isFalse);
    });
  });

  testWidgets('홈 동네모임 목록에 가까운 가게 모임이 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: HomeMeetupSection(
            currentLocation: _me,
            selectedCategoryIndex: 0,
            selectedSubCategory: '전체',
            isListView: true,
            isLoading: false,
            meetups: [
              _meetup('가까운 다방 모임', '조선다방', lat: 34.7760, lng: 127.6460),
              _meetup('먼 다방 모임', '별다방', lat: 37.5113, lng: 126.9214),
            ],
            showAllMeetups: true,
            onToggleView: (_) {},
            onToggleShowAll: () {},
            onMeetupTap: (_) {},
            onResetFilters: () {},
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('가까운 다방 모임'), findsOneWidget);
    expect(find.text('먼 다방 모임'), findsNothing);
  });
}
