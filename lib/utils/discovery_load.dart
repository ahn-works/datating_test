import 'dart:async';

/// 발견·홈 트렌드 읽기 공용 규칙(이슈 #98).
/// 서비스 파일은 건드리지 않고 화면 쪽에서 시간 제한·실패 구분만 한다.

/// 읽기 하나가 이 시간을 넘기면 '실패'로 보고 안내 띠를 보여 준다.
const Duration kDiscoveryLoadTimeout = Duration(seconds: 8);

/// 한 줄 띠를 붙이는 섹션.
enum DiscoverySection { movies, trends, travel }

/// 섹션 상태. '실패'와 '정말 빈 결과'를 구분하는 게 핵심이다.
enum DiscoveryLoadStatus { loading, ready, empty, failed }

/// 읽기 결과. [failed] 가 true 면 시간 초과 또는 예외다(데이터는 null).
class DiscoveryLoad<T> {
  final T? data;
  final bool failed;
  const DiscoveryLoad.ok(T this.data) : failed = false;
  const DiscoveryLoad.failure()
      : data = null,
        failed = true;
}

/// [fetch] 를 [timeout] 안에 끝내지 못하거나 예외가 나면 실패로 돌려준다.
/// 던지지 않는다 — 호출한 쪽은 setState 만 하면 된다.
Future<DiscoveryLoad<T>> loadWithTimeout<T>(
  Future<T> Function() fetch, {
  Duration timeout = kDiscoveryLoadTimeout,
}) async {
  try {
    final data = await fetch().timeout(timeout);
    return DiscoveryLoad<T>.ok(data);
  } catch (_) {
    return DiscoveryLoad<T>.failure();
  }
}

DiscoveryLoadStatus discoveryStatus({
  required bool loading,
  required bool failed,
  required int count,
}) {
  if (loading) return DiscoveryLoadStatus.loading;
  if (failed) return DiscoveryLoadStatus.failed;
  return count == 0 ? DiscoveryLoadStatus.empty : DiscoveryLoadStatus.ready;
}

String discoveryFailureMessage(DiscoverySection section) {
  switch (section) {
    case DiscoverySection.movies:
      return '영화를 불러오지 못했어요';
    case DiscoverySection.trends:
      return '트렌드를 불러오지 못했어요';
    case DiscoverySection.travel:
      return '여행지를 불러오지 못했어요';
  }
}

// ---------------------------------------------------------------------------
// 영화 카드 표시 (AC-04)
// ---------------------------------------------------------------------------

/// 서비스(`fetchTrendMovies`)가 문서에 값이 없을 때 채우는 기본값. 화면에서는 '값 없음'으로 본다.
const String kMovieDefaultReleaseInfo = '절찬 상영중';
const double kMovieDefaultRating = 9.2;

/// 서비스가 채운 가짜 기본 평점이면 null.
/// (기본 평점과 기본 상영문구가 함께 올 때만 가짜로 본다. TMDB 경로의 실제 평점은 날짜가 달라 안전)
double? movieRealRating(double rating, String releaseInfo) {
  if (rating == kMovieDefaultRating &&
      releaseInfo.trim() == kMovieDefaultReleaseInfo) {
    return null;
  }
  return rating;
}

/// 서비스가 채운 기본 상영문구면 null.
String? movieRealDate(String releaseInfo) {
  final t = releaseInfo.trim();
  return (t.isEmpty || t == kMovieDefaultReleaseInfo) ? null : t;
}

/// 영화 카드 부제. 날짜 자리 → (있을 때만) 평점 → 장르.
/// 날짜 자리는 period 를 먼저 쓰고, 없을 때만 date, 그것도 없을 때만 기존 문구.
String movieMetaText({
  String? period,
  String? date,
  double? rating,
  String genre = '',
}) {
  String? clean(String? s) {
    final t = s?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  final datePart = clean(period) ?? clean(date) ?? kMovieDefaultReleaseInfo;
  final parts = <String>[
    datePart,
    if (rating != null) rating.toStringAsFixed(1),
    if (genre.trim().isNotEmpty) genre.trim(),
  ];
  return parts.join(' · ');
}
