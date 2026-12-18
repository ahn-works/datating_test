import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

/// 앱 전체 스크롤 설정(#89, 터치 감각 A안).
///
/// 모든 플랫폼에서 스크롤 끝이 살짝 늘어났다 돌아온다. 화면마다 따로 정하면
/// 기기마다 느낌이 달라서 앱 공통 한 곳에서 정한다.
/// 안드로이드 기본 끝 효과(빛 번짐·늘어남)는 끈다. 켜 두면 같은 순간에 효과가 두 번 보인다.
/// 터치·마우스·트랙패드·펜으로 끌 수 있는 기존 설정은 그대로 둔다.
ScrollBehavior oomuScrollBehavior() => const MaterialScrollBehavior().copyWith(
      dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      },
      physics: const BouncingScrollPhysics(),
      overscroll: false,
    );
