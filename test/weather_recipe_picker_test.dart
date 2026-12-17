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
}
