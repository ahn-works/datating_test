import 'web_redirect_helper_stub.dart'
    if (dart.library.html) 'web_redirect_helper_web.dart' as impl;

Future<bool> redirectToExternalUrl(String url) => impl.redirectToExternalUrl(url);

/// 로그인 인가 코드가 주소창에 남지 않게 지운다(웹 전용, 앱에서는 아무 일 없음).
/// 안 지우면 로그아웃 뒤 로그인 화면이 다시 뜰 때 옛 코드를 또 처리한다(#22).
void clearOAuthParamsFromUrl() => impl.clearOAuthParamsFromUrl();

const _oauthKeys = {'code', 'state', 'error', 'error_description'};

/// 주소에서 인가 코드 관련 값(code·state·error·error_description)만 지운 주소를 돌려준다.
/// 쿼리와 해시(#/login?code=..) 안의 쿼리 둘 다 처리하고, 나머지 값·경로는 그대로 둔다.
String stripOAuthParams(Uri uri) {
  String stripQuery(String query) {
    final kept = query
        .split('&')
        .where((p) => p.isNotEmpty && !_oauthKeys.contains(p.split('=').first))
        .toList();
    return kept.join('&');
  }

  final query = stripQuery(uri.query);
  var fragment = uri.fragment;
  final q = fragment.indexOf('?');
  if (q != -1) {
    final rest = stripQuery(fragment.substring(q + 1));
    fragment = rest.isEmpty ? fragment.substring(0, q) : '${fragment.substring(0, q)}?$rest';
  }

  final base = uri.replace(query: '', fragment: '').toString();
  final noMarks = base.replaceAll(RegExp(r'[?#]+$'), '');
  final buf = StringBuffer(noMarks);
  if (query.isNotEmpty) buf.write('?$query');
  if (fragment.isNotEmpty) buf.write('#$fragment');
  return buf.toString();
}

/// 로그인하러 나가기 전에 확인값을 이 브라우저에 남긴다(웹 전용).
void saveOAuthState(String state) => impl.saveOAuthState(state);

/// 남겨 둔 확인값을 꺼내고 지운다(한 번만 쓴다). 없으면 null.
String? takeOAuthState() => impl.takeOAuthState();
