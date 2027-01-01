import 'package:flutter/material.dart';

import '../utils/platform_view_shield.dart';
import 'oomu_tokens.dart';

/// OOMU 공통 바텀시트 컨테이너
/// - 상단 모서리 24dp
/// - 상단 드래그 핸들 (40x4dp)
/// - 최대 폭 480dp 중앙 정렬 보장
class OomuSheet extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;
  final bool showHandle;

  /// true 면 키보드가 뜰 때 시트가 그 위로 올라오고, 내용이 화면보다 길면 안에서 스크롤된다(#190).
  /// 입력칸이 있거나 긴 시트에 켠다. 기본 false = 기존 시트 동작 그대로.
  final bool scrollable;

  const OomuSheet({
    super.key,
    this.title,
    this.subtitle,
    required this.child,
    this.trailing,
    this.showHandle = true,
    this.scrollable = false,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool isScrollControlled = true,
    // false 면 시트를 끌어서 닫는 동작을 끈다. 시트 안에서 칸을 누르는 일이 많은 시트는
    // PC 마우스가 클릭 중 살짝만 움직여도 '끌기'로 먹혀 클릭이 사라지기 때문(모임 일시).
    bool enableDrag = true,
    // true 면 시트 바깥(어두운 곳)을 눌러 닫는다. 이 시트 래퍼(Align)가 화면 전체를 덮어
    // 바깥 탭을 흡수하므로 기본 동작으론 안 닫힌다. 기본값 false = 기존 시트 동작 그대로.
    bool tapOutsideToClose = false,
    // true 면 시트가 떠 있는 동안 웹 지도(iframe)가 클릭을 가로채지 못하게 막는다(#74).
    // 시트 안에 지도가 있는 시트에는 켜지 않는다. 기본 false = 기존 시트 동작 그대로.
    bool shieldPlatformViews = false,
  }) {
    if (shieldPlatformViews) PlatformViewShield.acquire();
    final shown = showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      enableDrag: enableDrag,
      backgroundColor: Colors.transparent,
      elevation: 0,
      // 바텀시트는 화면 아래에 붙인다(Center 는 세로 가운데로 떠 있게 만들었음)
      builder: (ctx) {
        final sheet = Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: OomuTokens.appFrameMaxWidth),
            child: builder(ctx),
          ),
        );
        if (!tapOutsideToClose) return sheet;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(ctx).maybePop(),
          // 시트 안쪽 탭은 여기서 끝낸다(바깥 탭 닫기로 번지지 않게)
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: OomuTokens.appFrameMaxWidth),
              child: GestureDetector(onTap: () {}, child: builder(ctx)),
            ),
          ),
        );
      },
    );
    return shieldPlatformViews
        ? shown.whenComplete(PlatformViewShield.release)
        : shown;
  }

  /// 삭제 같은 되돌릴 수 없는 동작의 확인 시트. 확인하면 true.
  /// (기본 AlertDialog 대신 OOMU 바텀시트: 회색 취소 + 빨간 확인)
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = '삭제',
    String cancelLabel = '취소',
    // 삭제가 아닌 확인(예: 건너뛰기)은 코랄 등으로 바꿀 수 있다. 기본은 삭제용 빨강.
    Color confirmColor = OomuTokens.error,
  }) async {
    final result = await show<bool>(
      context: context,
      // 확인 시트 안에는 지도가 없다. 밑의 지도가 클릭을 가로채지 않게 늘 막는다(#276).
      shieldPlatformViews: true,
      builder: (ctx) => OomuSheet(
        title: title,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(OomuTokens.pagePadding,
              OomuTokens.s16, OomuTokens.pagePadding, OomuTokens.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                message,
                style: const TextStyle(
                  fontSize: OomuTokens.fs14,
                  height: 1.5,
                  color: OomuTokens.textSecondary,
                ),
              ),
              const SizedBox(height: OomuTokens.s20),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: OomuTokens.surfaceMuted,
                          foregroundColor: OomuTokens.textPrimary,
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r12)),
                        ),
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(cancelLabel,
                            style: const TextStyle(
                                fontSize: OomuTokens.fs15,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: OomuTokens.s8),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: confirmColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r12)),
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(confirmLabel,
                            style: const TextStyle(
                                fontSize: OomuTokens.fs15,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final sheet = Container(
      decoration: BoxDecoration(
        color: OomuTokens.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(OomuTokens.r24),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHandle) ...[
              const SizedBox(height: OomuTokens.s12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: OomuTokens.border,
                    borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s8),
            ],
            if (title != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OomuTokens.pagePadding,
                  OomuTokens.s8,
                  OomuTokens.pagePadding,
                  OomuTokens.s12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title!,
                            style: const TextStyle(
                              fontFamily: OomuTokens.fontFamily,
                              fontFamilyFallback: OomuTokens.fontFallback,
                              fontSize: OomuTokens.fs18,
                              fontWeight: OomuTokens.w700,
                              color: OomuTokens.textPrimary,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: OomuTokens.s4),
                            Text(
                              subtitle!,
                              style: const TextStyle(
                                fontFamily: OomuTokens.fontFamily,
                                fontFamilyFallback: OomuTokens.fontFallback,
                                fontSize: OomuTokens.fs12,
                                fontWeight: OomuTokens.w400,
                                color: OomuTokens.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
              ),
              const Divider(color: OomuTokens.border, height: 1, thickness: 1),
            ],
            // ListTile·InkWell 등이 잉크/배경을 그릴 Material 조상을 보장(배경은 투명)
            if (scrollable)
              Flexible(
                child: SingleChildScrollView(
                  child:
                      Material(type: MaterialType.transparency, child: child),
                ),
              )
            else
              Material(type: MaterialType.transparency, child: child),
          ],
        ),
      ),
    );
    if (!scrollable) return sheet;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: sheet,
    );
  }
}
