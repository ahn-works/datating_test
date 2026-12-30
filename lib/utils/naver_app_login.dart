import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'login_options.dart';

/// 안드로이드 앱에서 네이버 로그인을 마치고 앱으로 돌아오는 길(#175).
///
/// 앱 -> 네이버 로그인(브라우저) -> 웹 콜백(github.io, 웹 로그인과 같은 주소)
/// -> 웹 넘김 페이지가 `oomu://naver/callback?...` 로 앱을 연다 -> 앱이 코드를 서버에 보내 로그인.
/// 웹 로그인(브라우저에서 바로 쓰는 것)은 이 길을 쓰지 않는다.
const String kNaverAppScheme = 'oomu';
const String kNaverAppHost = 'naver';

/// 네이버 개발자센터에 등록된 웹 콜백 주소(웹 로그인과 같다).
const String kNaverWebCallback = 'https://ahn-works.github.io/datating_test/';

/// 로그인을 시작한 앱만 코드를 쓸 수 있게 묶는 값(서버 `/api/auth/naver` 의 기기 묶기).
/// verifier 는 메모리에만 두고, 그 해시(challenge)를 state 에 실어 보낸다. 서버가 sha256(verifier)==challenge 일 때만 코드를 쓴다.
/// 다른 앱이 oomu:// 링크를 가로채 코드와 state 를 얻어도 verifier 를 몰라 로그인할 수 없다.
String naverChallengeFor(String verifier) =>
    base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');

String _newNaverVerifier(Random random) => base64Url
    .encode(List<int>.generate(32, (_) => random.nextInt(256)))
    .replaceAll('=', '');

/// 앱에서 보낼 네이버 로그인 화면 주소. [state] 는 [NaverAppLoginFlow.begin] 이 만든 값.
Uri naverAppAuthorizeUri({required String clientId, required String state}) =>
    Uri.https('nid.naver.com', '/oauth2.0/authorize', {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': kNaverWebCallback,
      'state': state,
    });

enum NaverAppLoginResult {
  /// 우리 링크가 아니거나, 진행 중인 로그인이 없어서 처리하지 않았다.
  ignored,

  /// 서버가 코드를 확인했고 로그인됐다.
  success,

  /// 네이버에서 취소·거절했다.
  cancelled,

  /// 내가 보낸 로그인에서 돌아온 것이 아니다(서버에 보내지 않았다).
  stateMismatch,

  /// 서버 확인이 실패했다. 원인은 [NaverAppLoginFlow.lastError].
  failed,
}

/// 앱 네이버 로그인 한 번의 상태. 로그인 화면이 하나씩 들고 있는다.
class NaverAppLoginFlow {
  NaverAppLoginFlow({required this.exchange, Random? random})
      : _random = random ?? Random.secure();

  /// 코드를 서버에 보내 로그인한다. 실패하면 던진다.
  /// 두 번째 값은 `'<state>~<verifier>'` 다(서버가 나눠서 쓴다. 앱 서비스 코드를 바꾸지 않으려고 같은 칸을 쓴다).
  final Future<void> Function(String code, String state) exchange;

  final Random _random;
  String? _pendingState;
  String? _pendingVerifier;
  Object? lastError;

  /// 로그인을 시작할 때 부른다. 돌아올 때 같은 값인지 보려고 남겨 두고, 네이버에 보낼 값을 돌려준다.
  /// 다시 부르면 앞의 로그인은 없던 일이 된다.
  String begin() {
    final verifier = _newNaverVerifier(_random);
    final state = '${newOAuthState('naverapp')}.${naverChallengeFor(verifier)}';
    _pendingState = state;
    _pendingVerifier = verifier;
    return state;
  }

  /// 앱으로 들어온 링크를 처리한다. 네이버 콜백이 아니면 [NaverAppLoginResult.ignored].
  Future<NaverAppLoginResult> handle(Uri link) async {
    if (link.scheme != kNaverAppScheme || link.host != kNaverAppHost) {
      return NaverAppLoginResult.ignored;
    }
    final pending = _pendingState;
    final verifier = _pendingVerifier;
    if (pending == null || verifier == null) return NaverAppLoginResult.ignored;

    final q = link.queryParameters;
    // 내가 보낸 로그인에서 돌아온 것이 아니면(가짜 링크 포함) 서버에 보내지 않고, 진행 중인 로그인도 지우지 않는다.
    if (!isExpectedOAuthState(q['state'], pending)) {
      return NaverAppLoginResult.stateMismatch;
    }
    // 여기서부터는 같은 링크를 한 번만 쓴다.
    _pendingState = null;
    _pendingVerifier = null;

    final error = q['error'];
    if (error != null && error.isNotEmpty) return NaverAppLoginResult.cancelled;
    final code = q['code'];
    if (code == null || code.isEmpty) return NaverAppLoginResult.stateMismatch;

    try {
      await exchange(code, '$pending~$verifier');
      lastError = null;
      return NaverAppLoginResult.success;
    } catch (e) {
      lastError = e;
      return NaverAppLoginResult.failed;
    }
  }
}
