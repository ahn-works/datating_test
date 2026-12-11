import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_meetup_section.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// #31 홈 모임 카드 하트: 상세의 찜과 같은 값을 보여주고, 카드에서 눌러 찜/해제가 된다.
Map<String, dynamic> _meetup(String id) => {
      'id': id,
      'title': '서교동 하트 확인 번개',
      'location': '서울 마포구 서교동',
      'time': '오늘 오후 7시',
      'category': '카페·디저트',
      'host': '호스트',
      'members': 1,
      'maxMembers': 4,
    };

Widget _card({
  bool isFavorite = false,
  VoidCallback? onFavoriteTap,
  VoidCallback? onTap,
}) =>
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 360,
          child: OomuMeetupCard(
            title: '제목',
            date: '2026-12-20 19:30',
            location: '서울 마포구 서교동',
            hostName: '호스트',
            members: '1/4',
            isFavorite: isFavorite,
            onFavoriteTap: onFavoriteTap,
            onTap: onTap,
          ),
        ),
      ),
    );

Widget _section(Map<String, dynamic> m) => MaterialApp(
      theme: OomuUiHelpers.buildTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: HomeMeetupSection(
            currentLocation: '서울 마포구 서교동',
            selectedCategoryIndex: 0,
            selectedSubCategory: '전체',
            isListView: false,
            isLoading: false,
            showAllMeetups: true,
            meetups: [m],
            onToggleView: (_) {},
            onToggleShowAll: () {},
            onMeetupTap: (_) {},
            onResetFilters: () {},
          ),
        ),
      ),
    );

void main() {
  setUp(() => globalData.savedMeetups.value = []);
  tearDown(() {
    globalData.savedMeetups.value = [];
    globalData.currentUserId.value = 'guest';
  });

  group('OomuMeetupCard 하트', () {
    testWidgets('찜한 모임이면 채운 코랄 하트, 아니면 빈 하트', (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_card(isFavorite: true));
        final on = tester.widget<Icon>(find.byIcon(Icons.favorite));
        expect(on.color, OomuTokens.coral);
        expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);

        await tester.pumpWidget(_card(isFavorite: false));
        expect(find.byIcon(Icons.favorite), findsNothing);
        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
      });
    });

    testWidgets('하트를 누르면 하트 콜백만 불리고 카드 onTap 은 불리지 않는다', (tester) async {
      var hearts = 0, taps = 0;
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_card(
            onFavoriteTap: () => hearts++, onTap: () => taps++));
        await tester.tap(find.byIcon(Icons.favorite_border_rounded));
        await tester.pump();
        expect(hearts, 1);
        expect(taps, 0);
      });
    });

    testWidgets('하트 터치 영역은 44x44 이상', (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_card(onFavoriteTap: () {}));
        final box = tester.getSize(find.byKey(const ValueKey('meetup_card_heart')));
        expect(box.width, greaterThanOrEqualTo(44));
        expect(box.height, greaterThanOrEqualTo(44));
      });
    });
  });

  group('홈 섹션 하트', () {
    testWidgets('상세에서 찜한 모임은 홈 카드에서도 채운 하트', (tester) async {
      final m = _meetup('heart_01');
      globalData.currentUserId.value = 'user_heart_test';
      globalData.toggleFavorite(m); // 상세 하트와 같은 함수
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_section(m));
        await tester.pump();
        expect(find.byIcon(Icons.favorite), findsOneWidget);
      });
    });

    testWidgets('로그인 상태에서 누르면 찜/해제, 연타해도 한 건만 남는다', (tester) async {
      final m = _meetup('heart_02');
      globalData.currentUserId.value = 'user_heart_test';
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_section(m));
        await tester.pump();
        final heart = find.byKey(const ValueKey('meetup_card_heart'));
        await tester.tap(heart);
        await tester.pump();
        expect(globalData.isFavorite('heart_02'), isTrue);
        expect(globalData.savedMeetups.value.length, 1);
        expect(find.byIcon(Icons.favorite), findsOneWidget);

        await tester.tap(heart);
        await tester.pump();
        expect(globalData.isFavorite('heart_02'), isFalse);
        expect(globalData.savedMeetups.value, isEmpty);

        await tester.tap(heart);
        await tester.tap(heart);
        await tester.tap(heart);
        await tester.pump();
        expect(globalData.savedMeetups.value.length, 1); // 3번 = 켜짐 1건, 중복 없음
        await tester.pump(const Duration(seconds: 3));
      });
    });

    testWidgets('비로그인이면 찜하지 않고 로그인 안내가 뜬다', (tester) async {
      final m = _meetup('heart_03');
      globalData.currentUserId.value = 'guest';
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_section(m));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('meetup_card_heart')));
        await tester.pumpAndSettle();
        expect(globalData.isFavorite('heart_03'), isFalse);
        expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
        expect(find.text('로그인하기'), findsOneWidget);
      });
    });
  });

  group('리스트형 카드 하트', () {
    testWidgets('리스트 카드도 같은 하트: 찜 표시, 누르면 하트 콜백만', (tester) async {
      var hearts = 0, taps = 0;
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: OomuMeetupCard.list(
                title: '제목',
                date: '2026-12-20 19:30',
                location: '서울 마포구 서교동',
                hostName: '호스트',
                members: '1/4',
                isFavorite: true,
                onFavoriteTap: () => hearts++,
                onTap: () => taps++,
              ),
            ),
          ),
        ));
        expect(find.byIcon(Icons.favorite), findsOneWidget);
        final box =
            tester.getSize(find.byKey(const ValueKey('meetup_card_heart')));
        expect(box.width, greaterThanOrEqualTo(44));
        expect(box.height, greaterThanOrEqualTo(44));
        await tester.tap(find.byKey(const ValueKey('meetup_card_heart')));
        await tester.pump();
        expect(hearts, 1);
        expect(taps, 0);
      });
    });

    testWidgets('홈 목록(리스트 보기)에서도 누르면 찜되고 비로그인은 로그인 안내', (tester) async {
      final m = _meetup('heart_list_01');
      Widget section() => MaterialApp(
            theme: OomuUiHelpers.buildTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: HomeMeetupSection(
                  currentLocation: '서울 마포구 서교동',
                  selectedCategoryIndex: 0,
                  selectedSubCategory: '전체',
                  isListView: true,
                  isLoading: false,
                  showAllMeetups: true,
                  meetups: [m],
                  onToggleView: (_) {},
                  onToggleShowAll: () {},
                  onMeetupTap: (_) {},
                  onResetFilters: () {},
                ),
              ),
            ),
          );
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'guest';
        await tester.pumpWidget(section());
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('meetup_card_heart')));
        await tester.pumpAndSettle();
        expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
        expect(globalData.isFavorite('heart_list_01'), isFalse);
        await tester.tap(find.text('둘러보기'));
        await tester.pumpAndSettle();

        globalData.currentUserId.value = 'user_heart_test';
        await tester.tap(find.byKey(const ValueKey('meetup_card_heart')));
        await tester.pump();
        expect(globalData.isFavorite('heart_list_01'), isTrue);
        expect(find.byIcon(Icons.favorite), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });
    });
  });
}
