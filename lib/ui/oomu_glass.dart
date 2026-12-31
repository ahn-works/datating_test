import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'oomu_tokens.dart';

/// 모임 화면 공통 "유리" 카드: 뒤가 비치게 흐리고, 흰 테두리와 아주 옅은 그림자를 둔다.
/// 대표님 승인(12/14, #64)으로 모임 관련 화면에만 쓴다. 한 화면에 여러 장을 겹치지 않는다(성능).
class OomuGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool soft;

  const OomuGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OomuTokens.s16),
    this.radius = OomuTokens.r16,
    this.soft = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: const [
          BoxShadow(
              color: OomuTokens.glassShadow,
              blurRadius: 24,
              offset: Offset(0, 8)),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
              sigmaX: OomuTokens.glassBlur, sigmaY: OomuTokens.glassBlur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: soft ? OomuTokens.glassFillSoft : OomuTokens.glassFill,
              borderRadius: borderRadius,
              border: Border.all(color: OomuTokens.glassBorder),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 유리 바텀시트. 위쪽 모서리 24, 뒤 화면이 흐리게 비친다.
Future<T?> showOomuGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double heightFactor = .86,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: Colors.black.withValues(alpha: .32),
    builder: (ctx) => Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: OomuTokens.appFrameMaxWidth),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
              top: Radius.circular(OomuTokens.r24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(
                sigmaX: OomuTokens.glassBlur, sigmaY: OomuTokens.glassBlur),
            child: Container(
              height: MediaQuery.sizeOf(ctx).height * heightFactor,
              decoration: const BoxDecoration(
                color: OomuTokens.glassFill,
                border:
                    Border(top: BorderSide(color: OomuTokens.glassBorder)),
              ),
              child: SafeArea(
                top: false,
                child: Column(children: [
                  const SizedBox(height: OomuTokens.s8),
                  Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                          color: OomuTokens.border,
                          borderRadius: BorderRadius.circular(OomuTokens.r6))),
                  Expanded(child: builder(ctx)),
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
