import 'package:flutter/foundation.dart';

import 'platform_view_shield_stub.dart'
    if (dart.library.html) 'platform_view_shield_web.dart' as impl;

/// 시트·모달이 떠 있는 동안 웹의 지도 iframe 이 클릭을 가로채지 못하게 막는다(#74).
///
/// 웹에서 지도(iframe)는 Flutter 화면 위 DOM 층이라, 위에 시트가 그려져 있어도 시트와 겹친 칸의
/// 클릭을 iframe 이 먼저 받는다(날짜 칸·시각 칩·닫기 X 가 안 눌림). 시트가 열려 있는 동안만
/// 페이지의 iframe 에 `pointer-events: none` 을 걸고, 닫히면 원래 값으로 되돌린다.
/// 시트가 겹쳐 열려도(깊이 계산) 마지막 시트가 닫힐 때 한 번만 복원한다. 웹이 아니면 아무 일도 안 한다.
class PlatformViewShield {
  PlatformViewShield._();

  static int _depth = 0;

  @visibleForTesting
  static void Function() applyHook = impl.shieldPlatformViews;
  @visibleForTesting
  static void Function() restoreHook = impl.restorePlatformViews;

  @visibleForTesting
  static int get depth => _depth;

  /// 테스트 사이에 열린 채 끝난 시트가 깊이를 남기지 않게 비운다.
  @visibleForTesting
  static void resetForTest() => _depth = 0;

  static void acquire() {
    _depth++;
    if (_depth == 1) applyHook();
  }

  static void release() {
    if (_depth == 0) return;
    _depth--;
    if (_depth == 0) restoreHook();
  }
}
