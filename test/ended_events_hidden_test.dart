import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_discovery_section.dart';
import 'package:oomu_app/services/discovery_api_service.dart';
import 'package:oomu_app/utils/trend_sheet_groups.dart';
import 'package:oomu_app/widgets/oomu_discovery_lifestyle_hub.dart';

/// #118 — 끝난 행사가 홈 카드와 발견 '요즘트렌드'에 남았다.
/// '전체보기' 시트와 같은 규칙으로 거른다.
Map<String, dynamic> _event(String title, String period) => {
      'id': title,
      'type': 'trend',
      'badge': '공연',
      'category': '공연',
      'title': title,
      'subtitle': '설명',
      'location': '고척스카이돔',
      'benefit': '장소',
      'period': period,
      'image': '',
      'poster': '',
      'tip': '',
      'linkUrl': '',
    };

/// DiscoveryApiService.fetchRealTrendEvents 가 실제로 넘기는 모양:
/// 'period' 키가 없고 기간은 'dday'(와 'subtitle')에 담긴다.
Map<String, dynamic> _fromService(String title, String period) =>
    _event(title, period)
      ..remove('period')
      ..['subtitle'] = period
      ..['dday'] = period;

final _events = [
  _event('끝난축제', '2020.12.01~2020.12.17'),
  _event('남은공연', '2099.01.01~2099.01.02'),
];

void _noop() {}

void main() {
  test('끝났는지는 전체보기 시트와 같은 규칙', () {
    final now = DateTime(2026, 12, 23);
    expect(isTrendEnded(_event('a', '2026.12.17~2026.12.17'), now), isTrue);
    expect(isTrendEnded(_event('b', '2026.12.23~2026.12.23'), now), isFalse);
    expect(isTrendEnded(_event('c', '상시 운영'), now), isFalse);
    expect(isTrendEnded(_event('d', '개봉 2026-12-01 · 절찬 상영 중'), now), isFalse);
    expect(isTrendEnded(_fromService('e', '2026.12.17~2026.12.17'), now), isTrue);
    expect(isTrendEnded(_fromService('f', '진행중'), now), isFalse);
  });

  testWidgets('전부 끝났으면 빈 칸 대신 준비 문구', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: HomeDiscoverySection(
            items: const [],
            currentLocation: '서울 마포구 서교동',
            onShowAllBottomSheet: _noop,
            trendEventsLoader: () async => [_events.first],
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('동네 문화 행사와 핫플을 준비하고 있어요.'), findsOneWidget);
  });

  testWidgets('홈 카드에 끝난 행사가 안 나온다', (tester) async {
    await mockNetworkImagesFor(() async {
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
      expect(find.textContaining('남은공연'), findsWidgets);
      expect(find.textContaining('끝난축제'), findsNothing);
    });
  });

  testWidgets('발견 요즘트렌드에 끝난 행사가 안 나온다', (tester) async {
    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OomuDiscoveryLifestyleHub(
              currentLocation: '서울 마포구 서교동',
              initialCategoryIndex: 4,
              moviesLoader: () async => const <TrendMovieItem>[],
              countriesLoader: () async => const <CountrySpotItem>[],
              trendEventsLoader: () async => [
                _fromService('끝난축제', '2020.12.01~2020.12.17'),
                _fromService('남은공연', '2099.01.01~2099.01.02'),
              ],
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('남은공연'), findsWidgets);
      expect(find.textContaining('끝난축제'), findsNothing);
    });
  });
}
