import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'server_config.dart';

/// 동네 GPS 인증 요청 결과(이슈 #82). 인증 여부는 서버가 정하고, 앱은 결과만 받는다.
enum GpsVerifyStatus { ok, tooFar, noLocation, limit, failed }

class GpsVerifyResult {
  const GpsVerifyResult(this.status, {this.message = '', this.geoLat, this.geoLng});

  final GpsVerifyStatus status;

  /// 서버가 준(또는 앱이 만든) 사용자용 문구. 그대로 토스트에 쓴다.
  final String message;

  /// 서버가 기록한, 약 1km 격자로 뭉갠 좌표(인증됐을 때만).
  final double? geoLat;
  final double? geoLng;
}

const _failedMessage = '동네 인증을 마치지 못했어요. 잠시 후 다시 해주세요.';

Future<String?> _defaultToken() async => FirebaseAuth.instance.currentUser?.getIdToken();

/// 현재 좌표를 서버에 보내 프로필 동네와 맞는지 확인받는다. 예외를 올리지 않는다.
Future<GpsVerifyResult> verifyGpsOnServer(
  double lat,
  double lng, {
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final c = client ?? http.Client();
  try {
    final token = await (idToken ?? _defaultToken)();
    if (token == null || token.isEmpty) {
      return const GpsVerifyResult(GpsVerifyStatus.failed,
          message: '로그인이 필요해요.');
    }
    final res = await c
        .post(
          Uri.parse(
              '${baseUrl ?? ServerConfig.serverProxyUrl}/api/v1/profile/verify-gps'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'lat': lat, 'lng': lng}),
        )
        .timeout(const Duration(seconds: 10));
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null;
    }
    final m = body is Map ? body : const {};
    final msg = (m['error'] ?? '').toString();
    if (res.statusCode == 200 && m['verified'] == true) {
      final cell = m['geoCell'];
      final la = cell is Map && cell['lat'] is num ? (cell['lat'] as num).toDouble() : null;
      final lo = cell is Map && cell['lng'] is num ? (cell['lng'] as num).toDouble() : null;
      if (la == null || lo == null) {
        return const GpsVerifyResult(GpsVerifyStatus.failed, message: _failedMessage);
      }
      return GpsVerifyResult(GpsVerifyStatus.ok, geoLat: la, geoLng: lo);
    }
    final status = switch (m['code']?.toString()) {
      'GPS_TOO_FAR' => GpsVerifyStatus.tooFar,
      'NO_LOCATION' => GpsVerifyStatus.noLocation,
      'LIMIT' => GpsVerifyStatus.limit,
      _ => GpsVerifyStatus.failed,
    };
    return GpsVerifyResult(status, message: msg.isEmpty ? _failedMessage : msg);
  } catch (e) {
    debugPrint('동네 인증 요청 실패: $e');
    return const GpsVerifyResult(GpsVerifyStatus.failed, message: _failedMessage);
  } finally {
    if (client == null) c.close();
  }
}
