import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'server_config.dart';

/// 공공데이터포털(data.go.kr) 호출 헬퍼.
///
/// 앱은 data.go.kr 을 직접 부르지 않는다(CORS 가 막히고 인증키가 노출되므로).
/// 서버(`/api/gov/<기관코드>/<서비스>/<기능>`, functions/app.js)가 키를 붙여 대신 부르고,
/// 여기서는 로그인 토큰만 붙여서 서버에 묻는다. 키는 앱 어디에도 없다.
///
/// 오늘 승인된 서비스 경로(기능 이름은 각 서비스 참고문서를 확인해서 붙인다):
///   - 문화정보(한국문화정보원): `B553457/cultureinfo/period2|area2|detail2|livelihood2|realm2`
///   - 그 밖의 관광·단기예보·상가·체육시설·화장품·음양력·충전소·생필품도 같은 방식으로 경로만 바꾼다.

/// 공공데이터 호출이 실패했을 때의 원인. 조용히 삼키지 않고 화면이 오류 상태를 보여 줄 수 있게 담는다.
class GovDataException implements Exception {
  const GovDataException(this.message, {this.status, this.code, this.resultCode});

  final String message;

  /// HTTP 상태(서버가 돌려준 값). 서버까지 못 갔으면 null.
  final int? status;

  /// 서버가 붙인 원인 코드(예: GOV_NOT_CONFIGURED, GOV_UPSTREAM, GOV_BAD_PATH, NOT_SIGNED_IN)
  final String? code;

  /// data.go.kr 이 본문에 담아 준 결과 코드(정상 00/0000 이 아닐 때, 예: 30 = 등록되지 않은 키)
  final String? resultCode;

  @override
  String toString() => 'GovDataException($status, $code, $resultCode): $message';
}

const _okResultCodes = {'0', '00', '000', '0000'};

/// data.go.kr 표준 JSON(`response.header` + `response.body.items.item`)에서 항목 목록을 꺼낸다.
/// - 결과 코드가 정상이 아니면 [GovDataException] 을 던진다(포털은 오류도 HTTP 200 으로 준다).
/// - 항목이 1개면 Map, 여러 개면 List 로 오는 경우가 있어 둘 다 받는다. 0건이면 빈 목록.
List<Map<String, dynamic>> parseGovItems(dynamic json) {
  if (json is! Map) {
    throw const GovDataException('공공데이터 응답 형식이 달라요.', code: 'GOV_FORMAT');
  }
  final response = json['response'];
  if (response is! Map) {
    throw const GovDataException('공공데이터 응답 형식이 달라요.', code: 'GOV_FORMAT');
  }
  final header = response['header'];
  if (header is Map) {
    final rc = (header['resultCode'] ?? '').toString().trim();
    if (rc.isNotEmpty && !_okResultCodes.contains(rc)) {
      throw GovDataException(
        (header['resultMsg'] ?? '공공데이터를 불러오지 못했어요.').toString(),
        code: 'GOV_RESULT',
        resultCode: rc,
      );
    }
  }
  final body = response['body'];
  if (body is! Map) return const [];
  final items = body['items'];
  if (items is! Map) return const []; // 0건이면 items 가 '' 로 오는 서비스가 있다
  final item = items['item'];
  if (item is Map) return [Map<String, dynamic>.from(item)];
  if (item is List) {
    return [
      for (final e in item)
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }
  return const [];
}

/// 서버를 거쳐 data.go.kr 을 부르고 항목 목록을 돌려준다. 로그인 토큰이 필요하다.
/// [path] 예: `B553457/cultureinfo/area2`, [query] 예: `{'keyword': '연남동', 'numOfRows': '20'}`
/// 실패하면 [GovDataException] 을 던진다(호출하는 쪽이 오류 상태를 보여 준다).
Future<List<Map<String, dynamic>>> fetchGovItems(
  String path, {
  Map<String, String> query = const {},
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final p = path.trim().replaceAll(RegExp(r'^/+|/+$'), '');
  if (!RegExp(r'^[A-Za-z0-9]{2,20}/[A-Za-z0-9_]{2,60}(/[A-Za-z0-9_]{1,60}){0,2}$').hasMatch(p)) {
    throw const GovDataException('요청 주소가 올바르지 않아요.', status: 400, code: 'GOV_BAD_PATH');
  }

  final token = await (idToken ?? () async => FirebaseAuth.instance.currentUser?.getIdToken())();
  if (token == null || token.isEmpty) {
    throw const GovDataException('로그인이 필요해요.', status: 401, code: 'NOT_SIGNED_IN');
  }

  final uri = Uri.parse('${baseUrl ?? ServerConfig.serverProxyUrl}/api/gov/$p')
      .replace(queryParameters: query.isEmpty ? null : query);
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null;
    }
    if (res.statusCode != 200) {
      final m = body is Map ? body : const {};
      throw GovDataException(
        (m['error'] ?? '공공데이터를 불러오지 못했어요.').toString(),
        status: res.statusCode,
        code: m['code']?.toString(),
      );
    }
    if (body == null) {
      // JSON 을 지원하지 않는 서비스는 XML 로 온다. 그 서비스는 XML 파서를 따로 붙여야 한다.
      throw const GovDataException('이 서비스는 JSON 을 주지 않아요.', status: 200, code: 'GOV_NOT_JSON');
    }
    return parseGovItems(body);
  } finally {
    if (client == null) c.close();
  }
}
