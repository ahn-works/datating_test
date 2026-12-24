import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_discovery_section.dart';
import 'package:oomu_app/ui/oomu_empty_state.dart';

/// #57 AC-03 — 결과가 0개인 분류 칩을 누르면 안내 없이 빈 칸만 남았다.
final _events = [
  {
    'id': 'a',
    'type': 'trend',
    'badge': '공연',
    'category': '공연·콘서트',
    'title': '남은 콘서트',
    'subtitle': '설명',
    'location': '고척스카이돔',
    'benefit': '장소',
    'period': '2099.01.01~2099.01.02',
    'image': '',
    'poster': '',
    'tip': '',
    'linkUrl': '',
  },
];

void _noop() {}

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: HomeDiscoverySection(
          items: const [],
          currentLocation: '서울 마포구 서교동',
          onShowAllBottomSheet: _noop,
          trendEventsLoader: () async => _events,
        ),
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('결과가 0개인 칩은 안내와 버튼을 보여준다', (tester) async {
    await mockNetworkImagesFor(() async {
      await _pump(tester);
      expect(find.byType(OomuEmptyState), findsNothing);

      await tester.tap(find.text('뮤지컬'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(OomuEmptyState), findsOneWidget);
      expect(find.text('뮤지컬 소식이 아직 없어요'), findsOneWidget);
      expect(find.text('전체 보기'), findsOneWidget);
    });
  });

  testWidgets('안내의 버튼을 누르면 전체 목록으로 돌아온다', (tester) async {
    await mockNetworkImagesFor(() async {
      await _pump(tester);
      await tester.tap(find.text('우리동네'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('우리동네 소식이 아직 없어요'), findsOneWidget);

      await tester.ensureVisible(find.text('전체 보기'));
      await tester.tap(find.text('전체 보기'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(OomuEmptyState), findsNothing);
      expect(find.text('남은 콘서트'), findsOneWidget);
    });
  });
}
