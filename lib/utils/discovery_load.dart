import 'dart:async';

/// 발견·홈 트렌드 읽기 공용 규칙(이슈 #98).
/// 화면 쪽에서 시간 제한·실패 구분을 한다(서비스는 읽기 예외를 던져 준다).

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

/// 영화 카드 부제. 날짜 자리 → (있을 때만) 평점 → 장르.
/// 날짜 자리는 period 를 먼저 쓰고, 없을 때만 date. 둘 다 없으면 그 자리는 비운다
/// (가짜 '절찬 상영중'·평점 9.2 를 채우지 않는다 — #98).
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

  final datePart = clean(period) ?? clean(date);
  final parts = <String>[
    if (datePart != null) datePart,
    if (rating != null) rating.toStringAsFixed(1),
    if (genre.trim().isNotEmpty) genre.trim(),
  ];
  return parts.join(' · ');
}
