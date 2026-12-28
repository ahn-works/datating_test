import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;

/// 카카오 로그인 버튼을 보여줄지. 12/28 대표님 요청으로 웹에서만 다시 켰다(12/24 에는 숨김, #23).
/// 앱에서는 카카오에서 돌아올 길(intent-filter)이 아직 없어 숨긴다.
const bool kakaoLoginEnabled =
    bool.fromEnvironment('OOMU_KAKAO_LOGIN', defaultValue: kIsWeb);

/// 카카오 공식 로그인 화면 주소. 서버가 REST 키로 코드를 바꾸므로 여기에도 REST 키를 넣는다.
Uri kakaoAuthorizeUri({
  required String clientId,
  required String redirectUri,
  required String state,
}) =>
    Uri.https('kauth.kakao.com', '/oauth/authorize', {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'state': state,
    });

/// 로그인하러 보낼 때 만드는 확인값. 돌아올 때 같은지 본다(#184).
String newOAuthState(String provider) {
  final random = Random.secure();
  final hex = List.generate(
      16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  return '${provider}_$hex';
}

/// 내가 보낸 값이 그대로 돌아왔을 때만 참. 남이 만든 링크로 남의 계정에 로그인되는 것을 막는다.
bool isExpectedOAuthState(String? returned, String? saved) =>
    saved != null && saved.isNotEmpty && returned == saved;

/// 이메일 찾기에서 '소셜로 가입한 번호'일 때의 안내. 화면에 없는 버튼으로 로그인하라고 하지 않는다.
String socialAccountGuide(Iterable<String> providers,
    {bool kakaoEnabled = kakaoLoginEnabled}) {
  final usable = providers.where((p) => p != 'kakao' || kakaoEnabled);
  if (usable.isEmpty) {
    return '카카오 로그인으로 가입한 번호예요.\n카카오 로그인은 지금은 쓸 수 없어요.';
  }
  final names = usable.map((p) => p == 'kakao'
      ? '카카오'
      : p == 'naver'
          ? '네이버'
          : '소셜');
  return '${names.join('·')} 로그인으로 가입한 번호예요.\n해당 버튼으로 로그인해 주세요.';
}
