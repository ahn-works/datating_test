import 'package:flutter/widgets.dart';

/// 홈 목록 맨 아래 여백(#53-1): 하단 플로팅 바·'+' 버튼 높이 + 16.
/// Scaffold(extendBody)가 본문 MediaQuery 의 padding.bottom 에 하단 바 높이를 넣어 주므로
/// 그 값을 쓰고, 기존 고정값(110)보다 작아지지는 않게 한다.
double homeListBottomPadding(BuildContext context) {
  final double floating = MediaQuery.of(context).padding.bottom;
  final double wanted = floating + 16;
  return wanted > 110 ? wanted : 110;
}
