import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'location_helper.dart';
import 'server_config.dart';
import 'server_place_search.dart';

/// 공유누리(행정안전부)에서 빌려주는 공공 공간의 종류(이슈 #165).
enum PublicSpaceType {
  meeting('회의실'),
  culture('문화·숙박'),
  parking('주차장');

  const PublicSpaceType(this.label);
  final String label;
}

class PublicSpace {
  const PublicSpace({
    required this.id,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.meters,
    this.reserveUrl = '',
  });

  final String id;
  final String name;
  final String address;
  final double lat;
  final double lng;

  /// 물어본 자리에서의 직선거리(m)
  final int meters;
  final String reserveUrl;

  /// 시·도와 괄호(동 이름·층)를 뺀 짧은 주소. '여수시 좌수영로 509'
  String get shortAddress {
    final words = address.split('(').first.trim().split(RegExp(r'\s+'));
    final hasProvince =
        words.length > 2 && RegExp(r'(시|군|구)$').hasMatch(words[1]);
    return (hasProvince ? words.skip(1) : words).join(' ');
  }

  /// 모임 장소로 적을 이름. '소회의실'처럼 짧은 이름은 어디인지 알 수 없어 주소를 붙인다.
  String get placeLabel =>
      name.length <= 6 && address.isNotEmpty ? '$name, $shortAddress' : name;
}

/// 공공 공간을 못 불러온 이유. [code] 는 서버가 붙인 원인 코드.
class PublicSpaceException implements Exception {
  const PublicSpaceException(this.code, {this.status});

  final String code;
  final int? status;

  @override
  String toString() => 'PublicSpaceException($status, $code)';
}

/// 서버 응답에서 공간 목록을 꺼낸다. 이름·좌표가 없는 항목은 버린다.
List<PublicSpace> parsePublicSpaces(dynamic json) {
  final raw = json is Map ? json['spaces'] : null;
  if (raw is! List) return const [];
  final out = <PublicSpace>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final name = (item['name'] ?? '').toString().trim();
    final lat = item['lat'];
    final lng = item['lng'];
    final meters = item['distance'];
    if (name.isEmpty || lat is! num || lng is! num || meters is! num) continue;
    final url = (item['reserveUrl'] ?? '').toString().trim();
    out.add(PublicSpace(
      id: (item['id'] ?? '').toString(),
      name: name,
      address: (item['address'] ?? '').toString().trim(),
      lat: lat.toDouble(),
      lng: lng.toDouble(),
      meters: meters.round(),
      reserveUrl: RegExp(r'^https?://').hasMatch(url) ? url : '',
    ));
  }
  return out;
}

final Map<String, List<PublicSpace>> _spaceCache = {};

/// 좌표에서 10km 안의 공공 공간(가까운 순, 최대 20곳). 로그인 토큰이 필요하다.
/// 서버가 하루 첫 요청에서 전국 목록을 받아 두느라 20초쯤 걸릴 수 있다.
Future<List<PublicSpace>> fetchPublicSpaces(
  PublicSpaceType type,
  double lat,
  double lng, {
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final key =
      '${type.name}|${lat.toStringAsFixed(3)}|${lng.toStringAsFixed(3)}';
  final cached = _spaceCache[key];
  if (cached != null && client == null) return cached;

  final token = await (idToken ??
      () async => FirebaseAuth.instance.currentUser?.getIdToken())();
  if (token == null || token.isEmpty) {
    throw const PublicSpaceException('NOT_SIGNED_IN', status: 401);
  }
  final uri = Uri.parse(
          '${baseUrl ?? ServerConfig.serverProxyUrl}/api/eshare/near/${type.name}')
      .replace(queryParameters: {'lat': '$lat', 'lng': '$lng'});
  final c = client ?? http.Client();
  try {
    final res = await c.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 30));
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null;
    }
    if (res.statusCode != 200 || body is! Map) {
      throw PublicSpaceException(
        (body is Map ? body['code'] : null)?.toString() ?? 'BAD_RESPONSE',
        status: res.statusCode,
      );
    }
    final spaces = parsePublicSpaces(body);
    if (client == null) _spaceCache[key] = spaces;
    return spaces;
  } finally {
    if (client == null) c.close();
  }
}

final Map<String, ({double lat, double lng})> _centerCache = {};

Set<String> _districtWords(String region) => region
    .split(RegExp(r'\s+'))
    .where((w) => w.length > 1 && RegExp(r'(시|군|구)$').hasMatch(w))
    .toSet();

/// 동네 이름의 가운데 좌표. 앱에 든 동네 표에서 찾고, 없으면 그 동네 행정복지센터를
/// 서버에 물어 쓴다. 표에는 동 이름만 같은 다른 구가 잡힐 수 있어 시·군·구를 맞춰 본다.
Future<({double lat, double lng})?> regionCenter(
  String region, {
  Future<List<ServerPlace>> Function(String query) search =
      searchPlacesOnServer,
}) async {
  final name = region.trim();
  if (name.isEmpty || name == '동네 미설정') return null;
  final known = _centerCache[name];
  if (known != null) return known;

  final districts = _districtWords(name);
  final table = LocationHelper.findCoordsForLocation(name);
  if (table != null) {
    final found = LocationHelper.nearestDongName(table['lat']!, table['lng']!,
        maxKm: 0.1);
    if (districts.isEmpty ||
        _districtWords(found ?? '').any(districts.contains)) {
      return _centerCache[name] = (lat: table['lat']!, lng: table['lng']!);
    }
  }
  for (final place in await search('$name 행정복지센터')) {
    if (districts.isEmpty || districts.any(place.address.contains)) {
      return _centerCache[name] = (lat: place.lat, lng: place.lng);
    }
  }
  return null;
}

/// 내 동네에서 가까운 공공 공간. 동네 좌표를 못 찾으면 [PublicSpaceException].
Future<List<PublicSpace>> loadPublicSpacesNearRegion(
    PublicSpaceType type, String region) async {
  final center = await regionCenter(region);
  if (center == null) throw const PublicSpaceException('REGION_NOT_FOUND');
  return fetchPublicSpaces(type, center.lat, center.lng);
}

// 제목은 아무 말이나 들어오므로 뜻이 분명한 표현만 둔다. '책'·'강의'·'미팅'처럼
// 다른 말에도 흔한 낱말은 '책모임', '팀 미팅'같이 묶어서만 본다('산책 모임', '3:3 미팅' 제외).
final _meetingRoomPhrases = RegExp(r'스터디|세미나|모각코|북\s?클럽|조별\s?과제'
    r'|공부(?!터)|(?<!구)독서|토론(?!토)|(?<![산대정])책\s?(?:모임|읽|같이)'
    r'|(?<![가-힣])회의(?!감|적)|(?:정기|주민|동아리|화상|임원|운영|팀)\s?회의'
    r'|(?:팀|업무|비즈니스)\s?미팅');

/// 공공 회의실을 권할 만한 모임인지(스터디·회의·미팅).
bool suggestsMeetingRoom({
  required String subCategory,
  String title = '',
  Iterable<String> tags = const [],
}) =>
    subCategory.startsWith('소셜 게더링') ||
    _meetingRoomPhrases.hasMatch([title, ...tags].join(' '));
