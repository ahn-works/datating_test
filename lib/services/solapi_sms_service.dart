import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../utils/server_config.dart';

class SolapiSendResult {
  final bool isSuccess;
  final String? verificationId;
  final String? errorMessage;

  /// 서버가 "이미 가입된 번호"라고 답했을 때만 true(#56). 가입 화면에서 로그인 안내로 바꿀 때 쓴다.
  final bool alreadyRegistered;
  const SolapiSendResult(
      {required this.isSuccess,
      this.verificationId,
      this.errorMessage,
      this.alreadyRegistered = false});
  factory SolapiSendResult.success(String id) =>
      SolapiSendResult(isSuccess: true, verificationId: id);
  factory SolapiSendResult.error(String message) =>
      SolapiSendResult(isSuccess: false, errorMessage: message);
  factory SolapiSendResult.alreadyRegistered(String message) =>
      SolapiSendResult(
          isSuccess: false, errorMessage: message, alreadyRegistered: true);
}

/// 이메일 찾기 결과 한 건. [maskedEmail] 이 비어 있으면 소셜 가입이라 [provider] 로만 안내한다.
class FoundAccount {
  final String provider;
  final String maskedEmail;
  const FoundAccount({required this.provider, required this.maskedEmail});
}

/// [accounts] 가 null 이면 인증 실패/오류([errorMessage]), 빈 목록이면 가입된 계정 없음.
class FindEmailResult {
  final List<FoundAccount>? accounts;
  final String? errorMessage;
  const FindEmailResult({this.accounts, this.errorMessage});
}

/// OTP generation, secrets, expiry and verification belong to the server.
/// Never cache an OTP or treat previous success as new verification proof.
class SolapiSmsService {
  static final SolapiSmsService _instance = SolapiSmsService._(http.Client());
  factory SolapiSmsService() => _instance;
  SolapiSmsService._(this._client);
  @visibleForTesting
  SolapiSmsService.withClient(http.Client client) : _client = client;
  final http.Client _client;

  String normalizePhone(String raw) {
    var clean = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('82')) clean = '0${clean.substring(2)}';
    return clean;
  }

  Future<http.Response> _post(String path, Map<String, Object> body) => _client
      .post(
        Uri.parse('${ServerConfig.serverProxyUrl}/api/sms/$path'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 15));

  /// [checkDuplicate] 가 true 면 서버가 먼저 "이미 가입된 번호"인지 보고, 맞으면 문자를 보내지 않는다(가입 화면용).
  Future<SolapiSendResult> sendVerificationCode(String rawPhone,
      {bool checkDuplicate = false}) async {
    final phone = normalizePhone(rawPhone);
    if (!RegExp(r'^010\d{8}$').hasMatch(phone)) {
      return SolapiSendResult.error('010으로 시작하는 휴대폰 번호 11자리를 입력해 주세요.');
    }
    try {
      final response = await _post('send', {
        'phone': phone,
        if (checkDuplicate) 'checkDuplicate': true,
      });
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && data['success'] == true) {
        return SolapiSendResult.success('solapi_$phone');
      }
      if (response.statusCode == 409 &&
          data['code'] == 'PHONE_ALREADY_REGISTERED') {
        return SolapiSendResult.alreadyRegistered('이미 가입된 번호예요. 기존 계정으로 로그인해 주세요.');
      }
      if (response.statusCode == 429) {
        return SolapiSendResult.error('인증 요청이 많아요. 잠시 후 다시 시도해 주세요.');
      }
    } catch (_) {
      // Do not log phone numbers, OTPs or response bodies.
    }
    return SolapiSendResult.error('인증번호를 보내지 못했어요. 잠시 후 다시 시도해 주세요.');
  }

  Future<bool> verifyCode(
      {required String rawPhone, required String inputCode}) async {
    final phone = normalizePhone(rawPhone);
    final code = inputCode.trim();
    if (!RegExp(r'^010\d{8}$').hasMatch(phone) ||
        !RegExp(r'^\d{6}$').hasMatch(code)) {
      return false;
    }
    try {
      final response = await _post('verify', {'phone': phone, 'code': code});
      if (response.statusCode != 200) return false;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['success'] == true && data['verified'] == true;
    } catch (_) {
      return false;
    }
  }

  /// 가입한 번호로 이메일 찾기(#55). 인증번호 확인과 계정 조회를 서버가 한 번에 한다(이메일은 가려서 온다).
  Future<FindEmailResult> findEmailByPhone(
      {required String rawPhone, required String inputCode}) async {
    final phone = normalizePhone(rawPhone);
    final code = inputCode.trim();
    if (!RegExp(r'^010\d{8}$').hasMatch(phone) ||
        !RegExp(r'^\d{6}$').hasMatch(code)) {
      return const FindEmailResult(errorMessage: '전화번호와 인증번호를 확인해 주세요.');
    }
    try {
      final response = await _client
          .post(
            Uri.parse('${ServerConfig.serverProxyUrl}/api/auth/find-email'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'phone': phone, 'code': code}),
          )
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 &&
          data['success'] == true &&
          data['accounts'] is List) {
        return FindEmailResult(
          accounts: [
            for (final a in (data['accounts'] as List))
              if (a is Map)
                FoundAccount(
                  provider: (a['provider'] ?? 'other').toString(),
                  maskedEmail: (a['email'] ?? '').toString(),
                ),
          ],
        );
      }
      if (response.statusCode == 400) {
        return const FindEmailResult(errorMessage: '인증번호가 맞지 않거나 시간이 지났어요');
      }
    } catch (_) {
      // Do not log phone numbers, OTPs or response bodies.
    }
    return const FindEmailResult(
        errorMessage: '이메일을 찾지 못했어요. 잠시 후 다시 시도해 주세요.');
  }
}

final solapiSmsService = SolapiSmsService();
