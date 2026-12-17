import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'server_config.dart';

/// 직접 추가한 놀거리 태그를 서버가 모으고, 많이 모인 것을 추천으로 돌려준다(이슈 #81).
/// 둘 다 '있으면 좋은 것'이라, 실패해도 예외를 올리지 않는다(내 프로필 저장·설정 화면을 막지 않는다).

Future<String?> _defaultToken() async {
  final u = FirebaseAuth.instance.currentUser;
  return u?.getIdToken();
}

/// 내가 추가한 태그를 서버에 보낸다. 보냈으면 true.
Future<bool> submitCrowdTag(
  String tag,
  String pillar, {
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final c = client ?? http.Client();
  try {
    final token = await (idToken ?? _defaultToken)();
    if (token == null || token.isEmpty) return false;
    final res = await c
        .post(
          Uri.parse(
              '${baseUrl ?? ServerConfig.serverProxyUrl}/api/v1/tags/crowdsourced'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'tag': tag, 'pillar': pillar}),
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      debugPrint('추천 태그 보내기 거절/실패: ${res.statusCode}');
      return false;
    }
    return true;
  } catch (e) {
    debugPrint('추천 태그 보내기 실패: $e');
    return false;
  } finally {
    if (client == null) c.close();
  }
}

/// 다른 분들이 많이 추가한 태그(많은 순서). 못 가져오면 빈 목록.
Future<List<String>> fetchCrowdTags(
  String pillar, {
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final c = client ?? http.Client();
  try {
    final token = await (idToken ?? _defaultToken)();
    if (token == null || token.isEmpty) return const [];
    final uri = Uri.parse(
            '${baseUrl ?? ServerConfig.serverProxyUrl}/api/v1/tags/crowdsourced')
        .replace(queryParameters: {'pillar': pillar});
    final res = await c
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      debugPrint('추천 태그 불러오기 실패: ${res.statusCode}');
      return const [];
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    final raw = body is Map ? body['tags'] : null;
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is Map &&
            e['tag'] is String &&
            (e['tag'] as String).trim().isNotEmpty)
          (e['tag'] as String).trim()
    ];
  } catch (e) {
    debugPrint('추천 태그 불러오기 실패: $e');
    return const [];
  } finally {
    if (client == null) c.close();
  }
}
