import 'package:flutter/material.dart';

import '../screens/oomu_home_screen.dart';

/// 뒤로가기 공용 처리 (체크리스트 C10).
///
/// 딥링크(`?detail=`, `?comm_detail=`)로 들어오면 상세 화면이 Navigator 의
/// 맨 아래(루트)가 되어 `Navigator.pop` 이 돌아갈 곳이 없다(lib/main.dart:265
/// `home:` 에 상세 화면이 바로 들어감). 그래서 버튼을 눌러도 아무 일이 없었다.
///
/// - 이전 화면이 있으면: 지금까지와 똑같이 `pop` 한다.
/// - 이전 화면이 없으면: 홈의 [homeTab] 탭으로 화면을 바꾼다.
///
/// [fallback] 은 테스트에서 홈 대신 가벼운 화면을 넣기 위한 것이다.
void oomuBack(
  BuildContext context, {
  int homeTab = 0,
  WidgetBuilder? fallback,
}) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
    return;
  }
  navigator.pushReplacement(
    MaterialPageRoute(
      builder: fallback ?? (_) => OOMUHomeScreen(initialTab: homeTab),
    ),
  );
}
