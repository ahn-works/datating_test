import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/services/discovery_api_service.dart';

/// #29 AC-01: 좌표를 모르는 동네는 서울시청 날씨를 동네 이름으로 보여 주지 않는다(정직하게 '못 가져왔다'고 표시).
void main() {
  http.Response ok() => http.Response(
      jsonEncode({'current': {'temperature_2m': 6.6, 'weather_code': 0, 'pm10': 20}}), 200);

  test('좌표를 모르는 동네는 날씨를 요청하지 않고 못 가져왔다고 알린다', () async {
    final requested = <Uri>[];
    final client = MockClient((req) async {
      requested.add(req.url);
      return ok();
    });
    final res = await DiscoveryApiService.instance
        .fetchWeatherAndRecipes('인천광역시 부평구 부개동', client: client);
    expect(requested, isEmpty, reason: '서울시청 좌표로 대신 요청하면 안 된다');
    expect(res.hasWeather, isFalse);
    expect(res.moodSubcopy, contains('좌표'));
    expect(res.moodHeadline, isNot(contains('°C')));
    expect(res.moodSubcopy, isNot(contains('°C')));
  });

  test('신길동은 영등포 좌표로 날씨를 요청한다(서울시청 좌표 아님)', () async {
    final requested = <Uri>[];
    final client = MockClient((req) async {
      requested.add(req.url);
      return ok();
    });
    final res = await DiscoveryApiService.instance
        .fetchWeatherAndRecipes('서울 영등포구 신길동', client: client);
    expect(res.hasWeather, isTrue);
    expect(requested, isNotEmpty);
    final lat = double.parse(requested.first.queryParameters['latitude']!);
    final lon = double.parse(requested.first.queryParameters['longitude']!);
    expect((lat - 37.5086).abs() < 0.02 && (lon - 126.9170).abs() < 0.02, isTrue,
        reason: '요청 좌표: $lat,$lon');
    expect(res.locationName, '신길동');
  });
}
