import 'dart:convert';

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
