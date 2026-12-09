import 'dart:convert';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'server_config.dart';

/// 서버(`/api/naver/places`, 네이버 개발자센터 '검색 > 지역' API)가 돌려주는 장소 한 곳.
class ServerPlace {
  const ServerPlace({
    required this.name,
    required this.address,
    required this.category,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String address;
  final String category;
  final double lat;
  final double lng;
}

/// 서버 검색이 실패했을 때의 원인(조용히 삼키지 않고 화면·로그가 쓸 수 있게 담는다).
class ServerPlaceSearchException implements Exception {
  const ServerPlaceSearchException(this.message,
      {this.status, this.code, this.upstreamCode});

  final String message;
  final int? status;

  /// 서버가 붙인 원인 코드(예: NAVER_SEARCH_NOT_CONFIGURED, NAVER_SEARCH_UPSTREAM)
  final String? code;

  /// 네이버가 돌려준 오류 코드(예: 024 = 인증 실패)
  final String? upstreamCode;

  @override
  String toString() =>
      'ServerPlaceSearchException($status, $code, $upstreamCode): $message';
}

double? _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse((v ?? '').toString());
}

/// 서버 응답(JSON)에서 장소 목록을 꺼낸다. 이상한 응답은 빈 목록.
/// 좌표가 없거나 한국 밖(위도 30~45, 경도 120~135 밖)이면 버린다.
List<ServerPlace> parseServerPlaces(dynamic json) {
  if (json is! Map) return const [];
  final raw = json['places'];
  if (raw is! List) return const [];
  final out = <ServerPlace>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final name = (item['name'] ?? '').toString().trim();
    final lat = _num(item['lat']);
    final lng = _num(item['lng']);
    if (name.isEmpty || lat == null || lng == null) continue;
    if (lat < 30 || lat > 45 || lng < 120 || lng > 135) continue;
    final road = (item['roadAddress'] ?? '').toString().trim();
    final jibun = (item['address'] ?? '').toString().trim();
    out.add(ServerPlace(
      name: name,
      address: road.isNotEmpty ? road : jibun,
      category: (item['category'] ?? '').toString().trim(),
      lat: lat,
      lng: lng,
    ));
  }
  return out;
}

/// 같은 장소인지 가르는 키(공백·대소문자 무시). 목록을 합칠 때 중복 제거에 쓴다.
String placeKey(String name, String address) {
  String norm(String s) => s.replaceAll(RegExp(r'\s+'), '').toLowerCase();
  return '${norm(name)}|${norm(address)}';
}

/// 서버에 장소를 묻는다. 로그인 토큰이 필요하다.
/// 실패하면 [ServerPlaceSearchException] 을 던진다(호출하는 쪽이 사용자에게 알린다).
Future<List<ServerPlace>> searchPlacesOnServer(
  String query, {
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final q = query.trim();
  if (q.length < 2) return const [];

  final token = await (idToken ??
      () async => FirebaseAuth.instance.currentUser?.getIdToken())();
  if (token == null || token.isEmpty) {
    throw const ServerPlaceSearchException('로그인이 필요해요.',
        status: 401, code: 'NOT_SIGNED_IN');
  }

  final uri = Uri.parse('${baseUrl ?? ServerConfig.serverProxyUrl}/api/naver/places')
      .replace(queryParameters: {'q': q});
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 8));
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null;
    }
    if (res.statusCode != 200) {
      final m = body is Map ? body : const {};
      throw ServerPlaceSearchException(
        (m['error'] ?? '장소 검색에 실패했어요.').toString(),
        status: res.statusCode,
        code: m['code']?.toString(),
        upstreamCode: m['upstreamCode']?.toString(),
      );
    }
    return parseServerPlaces(body);
  } finally {
    if (client == null) c.close();
  }
}

/// 검색어에 이미 지역이 들어 있으면 그대로, 아니면 "내 동네 + 검색어" → "내 구 + 검색어" → 검색어 그대로
/// 순서로 묻는다. 네이버는 한 번에 5곳만 주고 좌표 검색이 없어서, 동네 이름을 붙여야 가까운 곳이
/// 잡히고, 검색어 그대로도 물어야 어느 지역 장소든 검색된다.
List<String> placeQueryVariants(String query, String city, {String dong = ''}) {
  final q = query.trim();
  final c = city.trim();
  final d = dong.trim();
  if (c.isEmpty) return [q];
  final short = c.replaceFirst(RegExp(r'(시|군|구)$'), '');
  // 네이버 지역 검색은 한 번에 5곳뿐이라, 검색어를 바꿔 여러 번 물어야 목록이 채워진다.
  if (q.contains(c) || (short.isNotEmpty && q.contains(short))) {
    return [q, if (d.isNotEmpty && !q.contains(d)) '$d $q'];
  }
  if (d.isNotEmpty && q.contains(d)) return ['$c $q', q];
  return [
    if (d.isNotEmpty) '$c $d $q',
    '$c $q',
    q,
  ];
}

double _meters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) *
          math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}

/// 같은 장소(이름+주소)를 한 번만 남기고 기준 좌표에서 가까운 순으로 정렬한다.
List<ServerPlace> dedupeNearestFirst(
    List<ServerPlace> places, double lat, double lng) {
  final seen = <String>{};
  final out = <ServerPlace>[
    for (final p in places)
      if (seen.add(placeKey(p.name, p.address))) p,
  ];
  out.sort((a, b) => _meters(lat, lng, a.lat, a.lng)
      .compareTo(_meters(lat, lng, b.lat, b.lng)));
  return out;
}

/// 한 번의 검색이 목록·지도에 보여 주는 장소 수. 네이버 지역 검색이 한 번에 5곳을 주므로
/// 5로 고정한다(#17). 변형 검색어·앱 내장 목록을 합쳐도 이 수를 넘기지 않는다.
const int kPlaceSearchLimit = 5;

String _fold(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// 검색어가 후보와 얼마나 맞는지. 검색어의 모든 낱말이 이름·분류·주소 중 어딘가에 들어 있으면 0
/// (잘 맞음), 아니면 1. 5곳만 보여 줘야 해서, 이름이 정확히 맞는 먼 곳이 가까운 다른 곳에 밀려
/// 잘리지 않게 하려는 기준이다.
int placeMatchTier(String query,
    {required String name, String category = '', String address = ''}) {
  final tokens = query
      .trim()
      .split(RegExp(r'\s+'))
      .map(_fold)
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return 1;
  final hay = _fold('$name $category $address');
  return tokens.every(hay.contains) ? 0 : 1;
}

/// 후보 중 보여 줄 [limit]곳을 고른다. 검색어와 잘 맞는 곳을 먼저, 같은 단계에서는 ([lat],[lng])에서
/// 가까운 순. 같은 장소(이름+주소)는 한 번만 남긴다. 후보가 적으면 있는 만큼만 돌려준다.
List<T> pickTopPlaces<T>(
  Iterable<T> candidates,
  String query, {
  required double lat,
  required double lng,
  required ({String name, String category, String address, double lat, double lng})
          Function(T) read,
  int limit = kPlaceSearchLimit,
}) {
  final seen = <String>{};
  final scored = <({T item, int tier, double meters})>[];
  for (final c in candidates) {
    final r = read(c);
    if (!seen.add(placeKey(r.name, r.address))) continue;
    scored.add((
      item: c,
      tier: placeMatchTier(query,
          name: r.name, category: r.category, address: r.address),
      meters: _meters(lat, lng, r.lat, r.lng),
    ));
  }
  scored.sort((a, b) {
    final byTier = a.tier.compareTo(b.tier);
    return byTier != 0 ? byTier : a.meters.compareTo(b.meters);
  });
  return [for (final s in scored.take(limit)) s.item];
}

({String name, String category, String address, double lat, double lng})
    _readServerPlace(ServerPlace p) => (
          name: p.name,
          category: p.category,
          address: p.address,
          lat: p.lat,
          lng: p.lng
        );

/// 어느 지역의 장소든 검색한다. 변형 검색어를 함께 묻고(한쪽이 실패해도 다른 쪽 결과를 쓴다),
/// 검색어와 잘 맞고 내 위치에서 가까운 [kPlaceSearchLimit]곳만 돌려준다. 전부 실패하면 첫 오류를 던진다.
Future<List<ServerPlace>> searchPlacesNearby(
  String query, {
  required String city,
  String dong = '',
  required double lat,
  required double lng,
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
  void Function(List<ServerPlace> sofar)? onPartial,
}) async {
  final variants = placeQueryVariants(query, city, dong: dong);
  ServerPlaceSearchException? firstError;
  final merged = <ServerPlace>[];
  await Future.wait(variants.map((v) async {
    try {
      final r = await searchPlacesOnServer(v,
          client: client, idToken: idToken, baseUrl: baseUrl);
      if (r.isEmpty) return;
      merged.addAll(r);
      // 느린 쪽을 기다리지 않고, 먼저 온 결과부터 화면에 보여준다.
      onPartial?.call(pickTopPlaces(merged, query,
          lat: lat, lng: lng, read: _readServerPlace));
    } on ServerPlaceSearchException catch (e) {
      firstError ??= e;
    } on Exception catch (e) {
      // 시간 초과(8초)·연결 끊김은 이 검색어 하나의 실패일 뿐이다. 그대로 위로 올리면
      // 다른 검색어의 성공한 결과(이미 화면에 보인 목록 포함)까지 버려진다.
      firstError ??= ServerPlaceSearchException(
          '장소 검색이 잠시 안 돼요. (${e.runtimeType})',
          code: 'NETWORK');
    }
  }));
  if (merged.isEmpty && firstError != null) throw firstError!;
  return pickTopPlaces(merged, query,
      lat: lat, lng: lng, read: _readServerPlace);
}
