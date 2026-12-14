import 'package:flutter/material.dart';

import '../../ui/oomu_tokens.dart';
import '../../widgets/bouncy_tap.dart';
import '../../widgets/notification_bell_badge.dart';
import '../explore_map_screen.dart';
import '../notification_screen.dart';

/// 홈 화면 상단 앱바 컴포넌트
class HomeHeaderAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String currentLocation;
  final VoidCallback onLocationTap;
  final ValueChanged<int>? onNotificationTabSelected;

  const HomeHeaderAppBar({
    super.key,
    required this.currentLocation,
    required this.onLocationTap,
    this.onNotificationTabSelected,
  });

  // 상단 타이틀(동네) 56 + 검색바 줄 56
  @override
  Size get preferredSize => const Size.fromHeight(56.0 + 56.0);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: OomuTokens.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: OomuTokens.spacingLg,
      // 동네 타이틀 아래에 실제 검색바 한 줄(탭하면 키워드 검색 화면으로).
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(56.0),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              OomuTokens.s20, 0, OomuTokens.s20, OomuTokens.s12),
          child: Semantics(
            button: true,
            label: '모임 검색',
            child: BouncyTap(
              scaleDown: 0.98,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ExploreMapScreen()),
                );
              },
              child: Container(
                height: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: OomuTokens.s16),
                decoration: BoxDecoration(
                  color: OomuTokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.search_rounded,
                        size: 20, color: OomuTokens.textMuted),
                    SizedBox(width: OomuTokens.s8),
                    Flexible(
                      child: Text(
                        '어떤 모임을 찾으세요?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          color: OomuTokens.textMuted,
                          fontWeight: OomuTokens.w500,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      title: BouncyTap(
        scaleDown: 0.96,
        onTap: onLocationTap,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: OomuTokens.touchTargetMin),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  currentLocation,
                  style: const TextStyle(
                    fontWeight: OomuTokens.weightBold,
                    fontSize: OomuTokens.fs20,
                    color: OomuTokens.textPrimary,
                    fontFamily: OomuTokens.fontFamily,
                    letterSpacing: -0.4,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: OomuTokens.spacingXs),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: OomuTokens.textPrimary,
              ),
            ],
          ),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Semantics(
            button: true,
            label: '알림',
            child: BouncyTap(
              scaleDown: 0.92,
              onTap: () async {
                final tab = await Navigator.push<int>(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationScreen()),
                );
                if (tab != null && onNotificationTabSelected != null) {
                  onNotificationTabSelected!(tab);
                }
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: OomuTokens.touchTargetMin,
                ),
                child: const Center(
                  child: NotificationBellBadge(
                    child: Icon(
                      Icons.notifications_none_rounded,
                      color: OomuTokens.textPrimary,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
