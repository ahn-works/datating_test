// 체크리스트 C10(뒤로가기)·C3(빈 상태 '모임 열기')·C14(채팅 목록 시간) 회귀 테스트.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_meetup_section.dart';
import 'package:oomu_app/screens/oomu_host_screen.dart';
import 'package:oomu_app/utils/firestore_time.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_nav.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

void main() {
  group('C14 formatChatListTime', () {
    final now = DateTime(2026, 12, 8, 15, 0);

    test('오늘은 오전/오후 시:분', () {
      expect(formatChatListTime(DateTime(2026, 12, 8, 9, 5), now: now),
          '오전 9:05');
      expect(formatChatListTime(DateTime(2026, 12, 8, 14, 30), now: now),
          '오후 2:30');
      expect(formatChatListTime(DateTime(2026, 12, 8, 0, 7), now: now),
          '오전 12:07');
      expect(formatChatListTime(DateTime(2026, 12, 8, 12, 0), now: now),
          '오후 12:00');
    });

    test('어제 → 어제, 올해 → 월·일, 작년 이전 → 연. 월. 일.', () {
      expect(formatChatListTime(DateTime(2026, 12, 7, 23, 59), now: now), '어제');
      expect(formatChatListTime(DateTime(2026, 11, 3, 10), now: now), '11월 3일');
      expect(formatChatListTime(DateTime(2025, 12, 31, 10), now: now),
          '2025. 12. 31.');
    });

    test('Firestore Timestamp 를 해석한다', () {
      final ts = Timestamp.fromDate(DateTime(2026, 12, 8, 17, 27));
      expect(formatChatListTime(ts, now: now), '오후 5:27');
    });

    test('없거나 해석할 수 없으면 빈 문자열 ("방금" 고정 금지)', () {
      expect(formatChatListTime(null, now: now), '');
      expect(formatChatListTime('방금', now: now), '');
    });
  });

  group('C10 oomuBack', () {
    testWidgets('이전 화면이 있으면 지금처럼 pop 한다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (c) => Scaffold(
                      body: TextButton(
                        onPressed: () => oomuBack(c),
                        child: const Text('뒤로'),
                      ),
                    ),
                  ),
                ),
                child: const Text('첫 화면'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('첫 화면'));
      await tester.pumpAndSettle();
      expect(find.text('뒤로'), findsOneWidget);

      await tester.tap(find.text('뒤로'));
      await tester.pumpAndSettle();
      expect(find.text('첫 화면'), findsOneWidget);
      expect(find.text('뒤로'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('딥링크처럼 루트로 열린 화면이면 홈(대체 화면)으로 바꾼다', (tester) async {
      // main.dart 의 home: 에 상세 화면이 바로 들어간 상황과 같다.
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => oomuBack(
                context,
                fallback: (_) => const Scaffold(body: Text('홈 대체')),
              ),
              child: const Text('딥링크 상세의 뒤로'),
            ),
          ),
        ),
      ));
      expect(Navigator.of(tester.element(find.text('딥링크 상세의 뒤로'))).canPop(),
          isFalse);

      await tester.tap(find.text('딥링크 상세의 뒤로'));
      await tester.pumpAndSettle();
      expect(find.text('홈 대체'), findsOneWidget);
      expect(find.text('딥링크 상세의 뒤로'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('C3 홈 빈 상태', () {
    testWidgets("모임 0건일 때 '모임 열기'가 개설 화면을 연다 (pushNamed 예외 없음)",
        (tester) async {
      globalData.userLocation.value = '';
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(MaterialApp(
          theme: OomuUiHelpers.buildTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeMeetupSection(
                currentLocation: '전남 여수시 화장동',
                selectedCategoryIndex: 0,
                selectedSubCategory: '전체',
                isListView: true,
                isLoading: false,
                showAllMeetups: true,
                meetups: const [],
                onToggleView: (_) {},
                onToggleShowAll: () {},
                onMeetupTap: (_) {},
                onResetFilters: () {},
              ),
            ),
          ),
        ));
        await tester.pump();
        expect(find.text('아직 등록된 모임이 없어요'), findsOneWidget);

        await tester.tap(find.text('모임 열기'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final screen =
            tester.widget<OOMUHostScreen>(find.byType(OOMUHostScreen));
        expect(screen.initialLocation, '전남 여수시 화장동');
      });
    });
  });
}
