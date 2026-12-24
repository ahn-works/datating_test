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
