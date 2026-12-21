import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/discovery_api_service.dart';
import 'package:oomu_app/utils/weather_recipe_picker.dart';

/// D2(검수표): 맑은 날에도 "비 오는 날 스튜"가 나오던 문제 — 추천 레시피가 날씨와 무관했다.
RecipeItem r(String id, String title) => RecipeItem(
    id: id, title: title, subtitle: '', category: '날씨맞춤', calories: 100,
    protein: '1g', prepTime: '10분', imageUrl: '', tags: const [], ingredients: const [], tip: '');

void main() {
  final all = [
    r('steak', '트러플 오일 부채살 스테이크 & 바질 파스타'),
    r('stew', '비 오는 날의 따뜻한 해산물 토마토 스튜'),
    r('poke', '저속노화 아보카도 생연어 현미 포케 볼'),
    r('cold', '면 두부 바질페스토 콜드 파스타'),
    r('toast', '무화과 리코타 치즈 오픈 사워도우 토스트'),
    r('yogurt', '얼그레이 그릭요거트 & 구운 복숭아 디저트'),
  ];
  List<String> ids(List<RecipeItem> l) => l.map((e) => e.id).toList();

  test('맑은 날에는 "비 오는 날" 레시피를 보여주지 않는다', () {
    final out = recipesForWeather(all, hasWeather: true, condition: '맑음', tempC: 15);
    expect(ids(out), isNot(contains('stew')));
    expect(out, isNotEmpty);
  });

  test('비 오는 날에는 따뜻한 국물·스튜가 맨 앞에 온다', () {
    final out = recipesForWeather(all, hasWeather: true, condition: '비', tempC: 12);
    expect(out.first.id, 'stew');
    expect(ids(out), containsAll(['steak', 'poke']));
  });

  test('더운 날(22도 이상)에는 시원한 메뉴가 앞에 오고 스튜는 빠진다', () {
    final out = recipesForWeather(all, hasWeather: true, condition: '맑음', tempC: 26);
    expect(ids(out).take(2).toSet(), {'poke', 'cold'});
    expect(ids(out), isNot(contains('stew')));
  });

  test('날씨를 모르면 비 오는 날 메뉴는 빼고 나머지는 그대로', () {
    final out = recipesForWeather(all, hasWeather: false, condition: '알수없음', tempC: 0);
    expect(ids(out), isNot(contains('stew')));
    expect(out.length, all.length - 1);
  });

  // D1(검수표): 기온 조회는 실패하고 미세먼지만 성공하면 배지에 가짜 "0.0°C" 가 찍히던 문제.
  WeatherMoodRecipe w({
    required bool hasWeather,
    required String condition,
    required double tempC,
    int pm10 = 25,
    String air = '좋음',
  }) =>
      WeatherMoodRecipe(
        locationName: '신길동',
        tempC: tempC,
        weatherCondition: condition,
        pm10: pm10,
        airQualityLabel: air,
        moodHeadline: '',
        moodSubcopy: '',
        recommendedRecipes: const [],
        hasWeather: hasWeather,
      );

  group('weatherBadgeText (D1)', () {
    test('기온 없음 + 미세먼지 있음 → 0.0 / °C 를 보여주지 않는다', () {
      final t = weatherBadgeText(
          w(hasWeather: true, condition: '알수없음', tempC: 0.0), '신길동');
      expect(t, isNot(contains('0.0')));
      expect(t, isNot(contains('°C')));
      expect(t, contains('미세먼지 좋음'));
    });

    test('기온이 정말 0도여도(조회 성공) 그대로 보여준다', () {
      final t = weatherBadgeText(
          w(hasWeather: true, condition: '맑음', tempC: 0.0), '신길동');
      expect(t, '신길동 0.0°C · 미세먼지 좋음');
    });

    test('정상 기온은 기존 문구 그대로', () {
      final t = weatherBadgeText(
          w(hasWeather: true, condition: '맑음', tempC: 18.46, air: '보통'), '신길동');
      expect(t, '신길동 18.5°C · 미세먼지 보통');
    });

    test('둘 다 실패하거나 데이터가 없으면 불러올 수 없다는 문구', () {
      expect(weatherBadgeText(null, '신길동'), '신길동 날씨 정보를 불러올 수 없어요');
      expect(
          weatherBadgeText(
              w(hasWeather: false, condition: '알수없음', tempC: 0), '신길동'),
          '신길동 날씨 정보를 불러올 수 없어요');
    });
  });

  test('기온 없음 + 미세먼지 성공이면 추천은 "날씨 모름" 취급(0도를 근거로 삼지 않는다)', () {
    expect(weatherHasTemp(w(hasWeather: true, condition: '알수없음', tempC: 0)), isFalse);
    expect(weatherHasTemp(w(hasWeather: true, condition: '맑음', tempC: 0)), isTrue);
    expect(weatherHasTemp(null), isFalse);
  });
}
