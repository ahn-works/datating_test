import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/home/home_discovery_section.dart';
import 'package:oomu_app/services/discovery_api_service.dart';
import 'package:oomu_app/widgets/oomu_discovery_lifestyle_hub.dart';

void _noop() {}

Widget _hub({
  required Future<List<TrendMovieItem>> Function() movies,
  required Future<List<CountrySpotItem>> Function() countries,
  required Future<List<Map<String, dynamic>>> Function() trends,
  Duration timeout = const Duration(milliseconds: 300),
}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: OomuDiscoveryLifestyleHub(
          currentLocation: '서울 마포구 서교동',
          initialCategoryIndex: 4,
          moviesLoader: movies,
          countriesLoader: countries,
          trendEventsLoader: trends,
          loadTimeout: timeout,
        ),
      ),
    ),
  );
}

const _movie = TrendMovieItem(
  id: 'm1',
  title: '테스트영화',
  genre: '실시간 박스오피스',
  releaseInfo: '2026.12.10 ~ 2026.12.31',
  period: '2026.12.10 ~ 2026.12.31',
  synopsis: '줄거리',
  posterUrl: '',
  badge: '박스오피스 인기',
);

void main() {
  group('발견 허브: 섹션별 독립 읽기 + 한 줄 띠 (#98)', () {
    testWidgets('영화가 안 와도(시간 초과) 트렌드는 바로 보이고, 영화 띠만 뜬다', (tester) async {
      await tester.pumpWidget(_hub(
        movies: () => Completer<List<TrendMovieItem>>().future, // 영원히 안 옴
        countries: () async => const <CountrySpotItem>[],
        trends: () async => [
          {
            'id': 't1',
            'type': 'trend',
            'badge': '공연',
            'category': '트렌드',
            'title': '빠른트렌드카드',
            'subtitle': '설명',
            'benefit': '장소',
            'image': '',
            'tip': '',
            'dday': '12.10 ~ 12.31',
          }
        ],
      ));
      await tester.pump(const Duration(milliseconds: 100));
      // 영화는 아직 기다리는 중: 띠 없음, 트렌드 카드는 이미 보임
      expect(find.text('영화를 불러오지 못했어요'), findsNothing);
      expect(find.text('빠른트렌드카드'), findsWidgets);

      await tester.pump(const Duration(milliseconds: 400)); // 제한 시간 지남
      expect(find.text('영화를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('트렌드를 불러오지 못했어요'), findsNothing);
      expect(find.text('여행지를 불러오지 못했어요'), findsNothing);
      expect(find.text('다시 시도'), findsOneWidget);
      expect(find.text('빠른트렌드카드'), findsWidgets);
    });

    testWidgets('예외는 실패 띠, 빈 결과는 띠 없음(구분)', (tester) async {
      await tester.pumpWidget(_hub(
        movies: () async => throw StateError('boom'),
        countries: () async => const <CountrySpotItem>[], // 정말 빈 결과
        trends: () async => throw StateError('boom'),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('영화를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('트렌드를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('여행지를 불러오지 못했어요'), findsNothing);
    });

    testWidgets('다시 시도는 그 섹션만 다시 읽고, 성공하면 띠가 사라진다', (tester) async {
      var movieCalls = 0;
      var trendCalls = 0;
      await tester.pumpWidget(_hub(
        movies: () async {
          movieCalls++;
          if (movieCalls == 1) throw StateError('first fails');
          return const [_movie];
        },
        countries: () async => const <CountrySpotItem>[],
        trends: () async {
          trendCalls++;
          return const <Map<String, dynamic>>[];
        },
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('영화를 불러오지 못했어요'), findsOneWidget);
      await tester.tap(find.text('다시 시도'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(movieCalls, 2);
      expect(trendCalls, 1); // 트렌드는 다시 읽지 않음
      expect(find.text('영화를 불러오지 못했어요'), findsNothing);
    });

    testWidgets('영화 카드: 평점이 없으면 평점을 안 보이고 period 가 날짜 자리에 나온다', (tester) async {
      await tester.pumpWidget(_hub(
        movies: () async => const [_movie],
        countries: () async => const <CountrySpotItem>[],
        trends: () async => const <Map<String, dynamic>>[],
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('테스트영화'), findsWidgets);
      expect(find.textContaining('9.2'), findsNothing);
      expect(find.textContaining('절찬 상영중'), findsNothing);
      expect(find.textContaining('2026.12.10 ~ 2026.12.31'), findsWidgets);
    });

    testWidgets('다시 시도를 누른 뒤 응답이 오기 전까지 띠에 \'불러오는 중…\' 이 보인다', (tester) async {
      var movieCalls = 0;
      final retry = Completer<List<TrendMovieItem>>();
      await tester.pumpWidget(_hub(
        movies: () {
          movieCalls++;
          if (movieCalls == 1) throw StateError('first fails');
          return retry.future;
        },
        countries: () async => const <CountrySpotItem>[],
        trends: () async => const <Map<String, dynamic>>[],
        timeout: const Duration(seconds: 30),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('다시 시도'), findsOneWidget);
      expect(find.text('불러오는 중…'), findsNothing);
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      expect(find.text('불러오는 중…'), findsOneWidget);
      expect(find.text('다시 시도'), findsNothing);
      expect(find.text('영화를 불러오지 못했어요'), findsOneWidget);
      retry.complete(const [_movie]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('불러오는 중…'), findsNothing);
      expect(find.text('영화를 불러오지 못했어요'), findsNothing);
    });

    testWidgets('영화 카드: 실제 평점·날짜가 있으면 그대로 보인다', (tester) async {
      await tester.pumpWidget(_hub(
        movies: () async => const [
          TrendMovieItem(
            id: 'm2',
            title: '실평점영화',
            genre: '드라마',
            rating: 8.4,
            releaseInfo: '2026-12-01',
            synopsis: '줄거리',
            posterUrl: '',
            badge: '인기',
          )
        ],
        countries: () async => const <CountrySpotItem>[],
        trends: () async => const <Map<String, dynamic>>[],
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('8.4'), findsWidgets);
      expect(find.textContaining('2026-12-01'), findsWidgets);
    });

    testWidgets('화면을 닫은 뒤 늦게 온 응답은 오류 없이 무시', (tester) async {
      final c = Completer<List<TrendMovieItem>>();
      await tester.pumpWidget(_hub(
        movies: () => c.future,
        countries: () async => const <CountrySpotItem>[],
        trends: () async => const <Map<String, dynamic>>[],
        timeout: const Duration(seconds: 30),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      c.complete(const [_movie]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });
  });

  group('홈: 트렌드 읽기 8초 제한 + 한 줄 띠 (#98)', () {
    Widget home(Future<List<Map<String, dynamic>>> Function() loader,
        {Duration timeout = const Duration(milliseconds: 300)}) {
      return MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeDiscoverySection(
              items: const [],
              currentLocation: '서울 마포구 서교동',
              onShowAllBottomSheet: _noop,
              trendEventsLoader: loader,
              loadTimeout: timeout,
            ),
          ),
        ),
      );
    }

    testWidgets('시간 초과 → 띠 + 다시 시도, 준비 문구는 숨김', (tester) async {
      await tester.pumpWidget(
          home(() => Completer<List<Map<String, dynamic>>>().future));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('트렌드를 불러오지 못했어요'), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('트렌드를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
      expect(find.text('동네 문화 행사와 핫플을 준비하고 있어요.'), findsNothing);
    });

    testWidgets('문서 0개(정상) → 기존 준비 문구, 띠 없음', (tester) async {
      await tester.pumpWidget(home(() async => const <Map<String, dynamic>>[]));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('동네 문화 행사와 핫플을 준비하고 있어요.'), findsOneWidget);
      expect(find.text('트렌드를 불러오지 못했어요'), findsNothing);
    });

    testWidgets('다시 시도 후 응답 전까지 띠에 \'불러오는 중…\'', (tester) async {
      var calls = 0;
      final second = Completer<List<Map<String, dynamic>>>();
      await tester.pumpWidget(home(() {
        calls++;
        if (calls == 1) throw StateError('fail');
        return second.future;
      }, timeout: const Duration(seconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      expect(find.text('불러오는 중…'), findsOneWidget);
      expect(find.text('다시 시도'), findsNothing);
      second.complete(const <Map<String, dynamic>>[]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('불러오는 중…'), findsNothing);
      expect(find.text('트렌드를 불러오지 못했어요'), findsNothing);
    });

    testWidgets('다시 시도 → 성공하면 띠가 사라지고 카드가 보인다', (tester) async {
      var calls = 0;
      await tester.pumpWidget(home(() async {
        calls++;
        if (calls == 1) throw StateError('fail');
        return [
          {'id': 'a', 'title': '재시도성공행사', 'category': '공연·콘서트'}
        ];
      }));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('트렌드를 불러오지 못했어요'), findsOneWidget);
      await tester.tap(find.text('다시 시도'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 2);
      expect(find.text('트렌드를 불러오지 못했어요'), findsNothing);
      expect(find.text('재시도성공행사'), findsWidgets);
    });
  });
}
