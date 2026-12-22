import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/discovery_api_service.dart';
import 'package:oomu_app/utils/discovery_load.dart';

/// 이슈 #98 후속: 서비스가 읽기 오류를 삼켜 빈 목록으로 돌려주면 화면 띠가 안 뜬다.
/// '실패'와 '정말 빈 결과'를 호출자가 구분할 수 있어야 한다.
void main() {
  group('readWithFallback: 실패 vs 빈 결과', () {
    test('주 출처가 예외 + 대체 출처도 비면 예외를 다시 던진다(실패)', () async {
      await expectLater(
        readWithFallback<int>(
          primary: () async => throw StateError('firestore down'),
          fallback: () async => const <int>[],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('주 출처가 예외 + 대체 출처가 예외여도 처음 예외를 던진다', () async {
      await expectLater(
        readWithFallback<int>(
          primary: () async => throw StateError('first'),
          fallback: () async => throw ArgumentError('second'),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('주 출처가 예외여도 대체 출처에 데이터가 있으면 그 데이터(실패 아님)', () async {
      final r = await readWithFallback<int>(
        primary: () async => throw StateError('firestore down'),
        fallback: () async => const [1, 2],
      );
      expect(r, [1, 2]);
    });

    test('주 출처가 정상으로 비었고 대체도 비면 빈 목록(정말 빈 결과, 예외 아님)', () async {
      final r = await readWithFallback<int>(
        primary: () async => const <int>[],
        fallback: () async => const <int>[],
      );
      expect(r, isEmpty);
    });

    test('주 출처가 정상으로 비었고 대체가 예외여도 빈 목록(주 출처는 성공했으므로)', () async {
      final r = await readWithFallback<int>(
        primary: () async => const <int>[],
        fallback: () async => throw StateError('tmdb down'),
      );
      expect(r, isEmpty);
    });

    test('주 출처에 데이터가 있으면 대체는 부르지 않는다', () async {
      var fallbackCalls = 0;
      final r = await readWithFallback<int>(
        primary: () async => const [7],
        fallback: () async {
          fallbackCalls++;
          return const [9];
        },
      );
      expect(r, [7]);
      expect(fallbackCalls, 0);
    });

    test('대체 출처 없이 주 출처 예외면 그대로 던진다', () async {
      await expectLater(
        readWithFallback<int>(primary: () async => throw StateError('x')),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('서비스 공개 함수: 읽기 예외가 호출자에게 전달된다', () {
    // 테스트 환경은 Firebase 앱이 초기화되지 않아 Firestore 읽기가 예외를 낸다(= 읽기 실패와 같은 모양).
    test('fetchRealTrendEvents 는 예외를 삼켜 빈 목록으로 바꾸지 않는다', () async {
      await expectLater(
          DiscoveryApiService.instance.fetchRealTrendEvents(), throwsA(anything));
    });

    test('fetchTrendMovies 는 모든 출처가 실패하면 빈 목록 대신 예외', () async {
      await expectLater(
          DiscoveryApiService.instance.fetchTrendMovies(), throwsA(anything));
    });
  });

  group('trendMovieFromDoc: 가짜 값 없이 문서 값만', () {
    test('문서에 rating·date 가 없으면 평점 null, 날짜 자리는 period', () {
      final m = trendMovieFromDoc('d1', {
        'title': '영화A',
        'period': '2026.12.10 ~ 2026.12.31',
        'genre': '드라마',
      });
      expect(m.rating, isNull);
      expect(m.period, '2026.12.10 ~ 2026.12.31');
      expect(m.releaseInfo, '2026.12.10 ~ 2026.12.31');
    });

    test('date 가 있으면 releaseInfo 는 date, period 는 그대로 보관', () {
      final m = trendMovieFromDoc('d2', {
        'title': '영화B',
        'date': '2026-12-01',
        'period': '12.01 ~ 12.20',
        'rating': 8.4,
      });
      expect(m.releaseInfo, '2026-12-01');
      expect(m.period, '12.01 ~ 12.20');
      expect(m.rating, 8.4);
    });

    test('date·period 둘 다 없으면 빈 값(가짜 절찬 상영중 없음)', () {
      final m = trendMovieFromDoc('d3', {'title': '영화C'});
      expect(m.releaseInfo, '');
      expect(m.period, isNull);
      expect(m.rating, isNull);
    });
  });

  group('trendMovieFromTmdb', () {
    test('평점이 없거나 0(투표 없음)이면 null, 있으면 값', () {
      expect(trendMovieFromTmdb({'id': 1, 'title': 'T'}).rating, isNull);
      expect(trendMovieFromTmdb({'id': 1, 'title': 'T', 'vote_average': 0}).rating,
          isNull);
      expect(
          trendMovieFromTmdb({'id': 1, 'title': 'T', 'vote_average': 7.3}).rating,
          7.3);
    });

    test('개봉일이 없으면 가짜 문구 대신 빈 값', () {
      expect(trendMovieFromTmdb({'id': 2, 'title': 'T'}).releaseInfo, '');
      expect(
          trendMovieFromTmdb({'id': 2, 'title': 'T', 'release_date': '2026-11-05'})
              .releaseInfo,
          '2026-11-05');
    });
  });

  group('movieMetaText: 평점·날짜가 없으면 표시하지 않는다', () {
    test('rating null → 평점 문자열 없음', () {
      final t = movieMetaText(period: '12.10 ~ 12.31', genre: '드라마');
      expect(t, '12.10 ~ 12.31 · 드라마');
      expect(t.contains('9.2'), isFalse);
    });

    test('날짜·평점 모두 없으면 장르만(가짜 절찬 상영중 없음)', () {
      expect(movieMetaText(genre: '드라마'), '드라마');
      expect(movieMetaText(period: '  ', date: '', genre: ''), '');
    });

    test('period 가 date 보다 먼저 날짜 자리에', () {
      expect(movieMetaText(period: '12.10', date: '2026-12-01', genre: 'x'),
          '12.10 · x');
    });
  });
}
