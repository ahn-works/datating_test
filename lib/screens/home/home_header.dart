import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../ui/oomu_tokens.dart';
import '../../utils/global_data.dart';
import '../../widgets/bouncy_tap.dart';
import '../explore_map_screen.dart';
import '../notification_screen.dart';

/// 홈 화면 상단 앱바 컴포넌트
class HomeHeaderAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String currentLocation;
  final VoidCallback onLocationTap;
  final ValueChanged<int>? onNotificationTabSelected;

  /// 테스트에서 안 읽은 알림 수를 직접 넣을 때만 쓴다(#32). 보통은 비워 둔다.
  final Stream<int>? debugUnreadCountStream;

  const HomeHeaderAppBar({
    super.key,
    required this.currentLocation,
    required this.onLocationTap,
    this.onNotificationTabSelected,
    this.debugUnreadCountStream,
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
                child: Center(
                  // 안 읽은 알림이 있으면 벨 오른쪽 위에 코랄 점을 단다(#32).
                  child: NotificationBellIcon(
                    debugUnreadCountStream: debugUnreadCountStream,
                    child: const Icon(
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

/// 알림 벨 + 안 읽은 알림 점(#32).
///
/// 알림 화면과 같은 쿼리(`notifications` 에서 내 `userId`, 최근 50건)를 읽고
/// `read != true` 인 문서가 있으면 점을 보인다. 알림 화면에서 읽음 처리하면 같은
/// 실시간 스트림이 바뀌어 홈으로 돌아왔을 때 점이 사라진다. 새 필드는 쓰지 않는다.
/// 게스트이거나 Firebase 가 없으면 점을 그리지 않는다.
class NotificationBellIcon extends StatefulWidget {
  final Widget child;
  final Stream<int>? debugUnreadCountStream;

  const NotificationBellIcon({
    super.key,
    required this.child,
    this.debugUnreadCountStream,
  });

  /// 알림 문서 목록에서 안 읽은 개수를 센다.
  static int countUnread(Iterable<Map<String, dynamic>> docs) =>
      docs.where((d) => d['read'] != true).length;

  @override
  State<NotificationBellIcon> createState() => _NotificationBellIconState();
}

class _NotificationBellIconState extends State<NotificationBellIcon> {
  String? _streamUid;
  Stream<int>? _unreadStream;

  Stream<int>? _streamFor(String uid) {
    if (widget.debugUnreadCountStream != null) {
      return widget.debugUnreadCountStream;
    }
    final id = uid.trim();
    if (id.isEmpty || id == 'guest' || Firebase.apps.isEmpty) return null;
    if (_streamUid != id || _unreadStream == null) {
      _streamUid = id;
      _unreadStream = FirebaseFirestore.instance
          .collection('notifications')
          .where('userId', isEqualTo: id)
          .limit(50)
          .snapshots()
          .map((snap) => NotificationBellIcon.countUnread(
              snap.docs.map((d) => d.data())));
    }
    return _unreadStream;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: globalData.currentUserId,
      builder: (context, uid, _) {
        final stream = _streamFor(uid);
        if (stream == null) return widget.child;
        return StreamBuilder<int>(
          stream: stream,
          builder: (context, snap) {
            final unread = snap.data ?? 0;
            if (unread <= 0) return widget.child;
            return Semantics(
              label: '안 읽은 알림 있음',
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  widget.child,
                  const Positioned(
                    key: ValueKey('notification_unread_dot'),
                    top: 0,
                    right: 0,
                    child: SizedBox(
                      width: 8,
                      height: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: OomuTokens.coral,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
