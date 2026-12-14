import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_bottom_inset.dart';
import 'package:oomu_app/screens/home/home_discovery_section.dart';
import 'package:oomu_app/screens/home/home_meetup_section.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// 이슈 #48(하트 눌림 피드백) · #53 ①⑤⑥ 회귀 테스트.
Widget _card({required bool list, VoidCallback? onFav}) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 360,
          child: OomuMeetupCard(
            title: '제목',
            date: '2026-12-20 19:30',
            location: '서울 마포구 서교동',
            hostName: '호스트',
            members: '1/4',
            variant: list
                ? OomuMeetupCardVariant.list
                : OomuMeetupCardVariant.block,
            onFavoriteTap: onFav,
          ),
        ),
      ),
    );

double _heartScale(WidgetTester tester) {
  final scales = tester.widgetList<Transform>(find.ancestor(
      of: find.byIcon(Icons.favorite_border_rounded),
      matching: find.byType(Transform)));
  // 하트 바로 위의 눌림 변환(가장 가까운 Transform)의 배율.
  final t = scales.last.transform;
  return t.storage[0];
}

void main() {
  for (final list in [false, true]) {
    testWidgets('#48 하트를 누르고 있으면 눌림 반응이 보인다 (listView=$list)',
        (tester) async {
      await mockNetworkImagesFor(() async {
        var taps = 0;
        await tester.pumpWidget(_card(list: list, onFav: () => taps++));
        expect(_heartScale(tester), 1.0);
        final g = await tester.startGesture(
            tester.getCenter(find.byKey(const ValueKey('meetup_card_heart'))));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 150));
        expect(_heartScale(tester), lessThan(1.0));
        final size =
            tester.getSize(find.byKey(const ValueKey('meetup_card_heart')));
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
        await g.up();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(_heartScale(tester), 1.0);
        expect(taps, 1);
      });
    });
  }

  testWidgets('#53-1 목록 하단 여백은 하단 플로팅 요소 높이 + 16', (tester) async {
    late double pad;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        extendBody: true,
        bottomNavigationBar: const SizedBox(height: 120),
        body: Builder(builder: (c) {
          pad = homeListBottomPadding(c);
          return const SizedBox();
        }),
      ),
    ));
    expect(pad, 136);
  });

  testWidgets('#53-1 플로팅 요소가 작아도 기존 110 이상은 유지', (tester) async {
    late double pad;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (c) {
          pad = homeListBottomPadding(c);
          return const SizedBox();
        }),
      ),
    ));
    expect(pad, 110);
  });

  testWidgets("#53-5 '전체보기' 터치 영역은 44 이상", (tester) async {
    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(MaterialApp(
        theme: OomuUiHelpers.buildTheme(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: HomeDiscoverySection(
              items: [],
              currentLocation: '서울 마포구 서교동',
              onShowAllBottomSheet: _noop,
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      final target = find.ancestor(
          of: find.text('전체보기'), matching: find.byType(GestureDetector));
      expect(target, findsWidgets);
      final size = tester.getSize(target.first);
      expect(size.height, greaterThanOrEqualTo(44));
      expect(size.width, greaterThanOrEqualTo(44));
    });
  });

  testWidgets("#53-6 '동네 모임 더보기' 버튼에 그림자가 없다", (tester) async {
    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(MaterialApp(
        theme: OomuUiHelpers.buildTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeMeetupSection(
              currentLocation: '서울 마포구 서교동',
              selectedCategoryIndex: 0,
              selectedSubCategory: '전체',
              isListView: false,
              isLoading: false,
              showAllMeetups: false,
              meetups: [
                for (var i = 0; i < 8; i++)
                  {
                    'id': 'm$i',
                    'title': '모임 $i',
                    'location': '서울 마포구 서교동',
                    'time': '오늘 오후 7시',
                    'category': '카페·디저트',
                    'host': '호스트',
                    'members': 1,
                    'maxMembers': 4,
                  }
              ],
              onToggleView: (_) {},
              onToggleShowAll: () {},
              onMeetupTap: (_) {},
              onResetFilters: () {},
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      final label = find.textContaining('동네 모임 더보기');
      expect(label, findsOneWidget);
      final box = tester
          .widgetList<Container>(
              find.ancestor(of: label, matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.border != null);
      expect(box.boxShadow, anyOf(isNull, isEmpty));
    });
  });
}

void _noop() {}
