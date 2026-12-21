import '../services/discovery_api_service.dart';

/// 날씨에 맞게 추천 레시피를 고르고 정렬한다(D2: 맑은 날에 "비 오는 날 스튜"가 나오던 문제).
/// 화면 쪽에서만 쓴다. 서비스의 목록은 그대로 두고, 제목 키워드로 비 오는 날·시원한 메뉴를 가른다.
bool _isRainy(RecipeItem r) =>
    r.title.contains('비 오는') || r.title.contains('스튜') || r.title.contains('국물');
bool _isCool(RecipeItem r) =>
    r.title.contains('콜드') || r.title.contains('포케') || r.title.contains('요거트');

List<RecipeItem> recipesForWeather(List<RecipeItem> all,
    {required bool hasWeather, required String condition, required double tempC}) {
  if (all.isEmpty) return all;
  final rainy = hasWeather && condition == '비';
  final hot = hasWeather && !rainy && tempC >= 22;
  final out = rainy
      ? all.toList()
      : all.where((r) => !r.title.contains('비 오는') && !(hot && _isRainy(r))).toList();
  // 안정 정렬: 날씨에 맞는 것을 앞으로.
  int rank(RecipeItem r) => rainy ? (_isRainy(r) ? 0 : 1) : (hot ? (_isCool(r) ? 0 : 1) : 0);
  final indexed = out.asMap().entries.toList()
    ..sort((a, b) {
      final c = rank(a.value).compareTo(rank(b.value));
      return c != 0 ? c : a.key.compareTo(b.key);
    });
  return indexed.map((e) => e.value).toList();
}

/// 기온을 받았는지 화면 쪽에서 추정한다. 기온 조회가 실패하면 condition 이 '알수없음' 으로 남는다
/// (기온 실패 + 미세먼지만 성공하면 tempC 는 초기값 0.0 그대로).
/// 한계: Open-Meteo 응답이 200 인데 temperature_2m 만 비면 condition 은 바뀌어 이 함수는 true 를 돌려준다
/// (드문 경우). 서비스가 hasTemp 를 노출해야 완전히 막힌다 — 서비스는 보호구역이라 승인 필요.
bool weatherHasTemp(WeatherMoodRecipe? d) =>
    d != null && d.hasWeather && d.weatherCondition != '알수없음';

/// 날씨 배지 문구. 기온이 없으면 가짜 "0.0°C" 대신 기온 부분을 뺀다.
String weatherBadgeText(WeatherMoodRecipe? d, String dong) {
  if (d == null || !d.hasWeather) return '$dong 날씨 정보를 불러올 수 없어요';
  if (!weatherHasTemp(d)) return '${d.locationName} 미세먼지 ${d.airQualityLabel}';
  return '${d.locationName} ${d.tempC.toStringAsFixed(1)}°C · 미세먼지 ${d.airQualityLabel}';
}
