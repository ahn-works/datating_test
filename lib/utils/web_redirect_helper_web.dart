// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'package:flutter/foundation.dart' show debugPrint;

import 'web_redirect_helper.dart' show stripOAuthParams;

Future<bool> redirectToExternalUrl(String url) async {
  html.window.location.href = url;
  return true;
}


void clearOAuthParamsFromUrl() {
  try {
    final now = Uri.parse(html.window.location.href);
    final clean = stripOAuthParams(now);
    if (clean != now.toString()) {
      html.window.history.replaceState(null, '', clean);
    }
  } catch (e) {
    // 주소 정리에 실패해도 로그인 자체는 막지 않는다.
    debugPrint('[OAuth] 주소창 정리 실패: $e');
  }
}
