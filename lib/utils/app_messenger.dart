import 'package:flutter/material.dart';

/// 앱 전체에서 화면 문맥(BuildContext) 없이 토스트(SnackBar)를 띄우기 위한 열쇠.
/// `MaterialApp.scaffoldMessengerKey` 에 연결한다(lib/main.dart).
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// 저장 실패를 짧게 알린다. 메신저가 아직 없으면(앱 시작 직후·시험) 조용히 지나간다.
void showSaveFailedToast(String message) {
  final messenger = appMessengerKey.currentState;
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
