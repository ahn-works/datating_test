import 'package:flutter/material.dart';

import '../ui/oomu_avatar.dart';
import '../ui/oomu_button.dart';
import '../ui/oomu_login_prompt.dart';
import '../ui/oomu_skeleton.dart';
import '../ui/oomu_tokens.dart';
import '../utils/bookmark_store.dart';
import '../utils/oomu_ui_helpers.dart';
import 'empty_state_screen.dart';
import 'oomu_home_screen.dart';
import 'user_profile_screen.dart';

/// 목록의 한 줄(이슈 #80). 프로필을 못 찾으면 [missing] 으로 남겨 뺄 수 있게 한다.
class BookmarkedUser {
  const BookmarkedUser({
    required this.uid,
    required this.name,
    this.location = '',
    this.avatarUrl = '',
    this.found = true,
  });

  const BookmarkedUser.missing(this.uid)
      : name = '더 이상 볼 수 없는 친구',
        location = '',
        avatarUrl = '',
        found = false;

  final String uid;
  final String name;
  final String location;
  final String avatarUrl;
  final bool found;
}

/// 내 관심 동네친구 목록(마이페이지 → 관심 동네친구).
class BookmarkedUsersScreen extends StatefulWidget {
  const BookmarkedUsersScreen({
    super.key,
    this.store,
    this.loader,
    this.onOpenProfile,
    this.onBrowse,
  });

  /// 테스트에서 바꿔 끼운다(기본: 앱 전체 하나).
  final BookmarkStore? store;

  /// 테스트용: 아이디 목록 → 프로필 줄. 기본은 users/bots 문서를 읽는다.
  final Future<List<BookmarkedUser>> Function(List<String> ids)? loader;

  /// 테스트용: 줄을 눌렀을 때. 기본은 프로필 화면을 연다.
  final void Function(BuildContext context, BookmarkedUser user)? onOpenProfile;

  /// 테스트용: 빈 상태의 '동네 친구 둘러보기' 를 눌렀을 때. 기본은 동네모임 탭(홈 첫 화면)으로 간다(#85).
  final void Function(BuildContext context)? onBrowse;

  @override
  State<BookmarkedUsersScreen> createState() => _BookmarkedUsersScreenState();
}

class _BookmarkedUsersScreenState extends State<BookmarkedUsersScreen> {
  BookmarkStore get _store => widget.store ?? bookmarkStore;

  List<BookmarkedUser> _users = const [];
  bool _loading = true;
  bool _failed = false;
  final Set<String> _removing = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 빈 상태 버튼: 동네모임 탭의 첫 화면으로 간다(이름과 달리 화면만 닫던 것, #85).
  void _browse(BuildContext context) {
    final custom = widget.onBrowse;
    if (custom != null) {
      custom(context);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OOMUHomeScreen(initialTab: 0)),
      (route) => false,
    );
  }

  static Future<List<BookmarkedUser>> _defaultLoader(List<String> ids) {
    return Future.wait(ids.map((id) async {
      final r = await OomuUiHelpers.fetchUserOrBotProfile(uid: id);
      if (r == null) return BookmarkedUser.missing(id);
      final d = r.value;
      return BookmarkedUser(
        uid: id,
        name: (d['nickname'] ?? d['name'] ?? '').toString().trim().isEmpty
            ? '닉네임 미설정'
            : (d['nickname'] ?? d['name']).toString().trim(),
        location: (d['location'] ?? d['address'] ?? '').toString().trim(),
        avatarUrl: (d['photoUrl'] ?? d['avatarUrl'] ?? '').toString().trim(),
      );
    }));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      await _store.ensureLoaded();
      // 최근에 담은 친구가 위로 오게 뒤집는다.
      final ids = _store.ids.value.toList().reversed.toList();
      final rows = ids.isEmpty
          ? const <BookmarkedUser>[]
          : await (widget.loader ?? _defaultLoader)(ids);
      if (!mounted) return;
      setState(() {
        _users = rows;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[BookmarkedUsersScreen] 불러오기 실패: $e');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _remove(BookmarkedUser u) async {
    if (_removing.contains(u.uid)) return;
    _removing.add(u.uid);
    try {
      await _store.toggle(u.uid);
      if (!mounted) return;
      setState(() => _users = [
            for (final x in _users)
              if (x.uid != u.uid) x
          ]);
    } catch (e) {
      debugPrint('[BookmarkedUsersScreen] 빼기 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장하지 못했어요. 잠시 후 다시 눌러 주세요.')),
        );
      }
    } finally {
      _removing.remove(u.uid);
    }
  }

  void _open(BookmarkedUser u) {
    if (widget.onOpenProfile != null) {
      widget.onOpenProfile!(context, u);
      return;
    }
    if (!u.found) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          userId: u.uid,
          userName: u.name,
          userLocation: u.location,
          userAvatar: u.avatarUrl,
        ),
      ),
    ).then((_) {
      // 프로필에서 담기를 풀고 돌아왔을 수 있다.
      if (!mounted) return;
      final still = _store.ids.value;
      final next = [
        for (final x in _users)
          if (still.contains(x.uid)) x
      ];
      if (next.length != _users.length) setState(() => _users = next);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: '뒤로가기',
          icon: const Icon(Icons.arrow_back_rounded,
              color: OomuTokens.textPrimary, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          '관심 동네친구',
          style: TextStyle(
            color: OomuTokens.textPrimary,
            fontWeight: OomuTokens.w700,
            fontSize: OomuTokens.fs18,
          ),
        ),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (!_store.loggedIn) {
      return EmptyStateScreen(
        icon: Icons.bookmark_border_rounded,
        title: '로그인이 필요해요',
        message: '로그인하면 마음에 든 동네친구를\n여기에 모아 둘 수 있어요.',
        actionLabel: '로그인하기',
        onAction: () => promptLogin(context,
            message: '관심 동네친구를 보려면 먼저 로그인해 주세요.'),
      );
    }
    if (_loading) {
      return ListView.separated(
        key: const ValueKey('bookmark_skeleton'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(OomuTokens.s20),
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(height: OomuTokens.s12),
        itemBuilder: (_, __) => const Row(
          children: [
            OomuSkeleton.circle(size: 48),
            SizedBox(width: OomuTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OomuSkeleton(width: 120, height: 14),
                  SizedBox(height: OomuTokens.s8),
                  OomuSkeleton(width: 180, height: 12),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(OomuTokens.s32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('불러오지 못했어요',
                  style: TextStyle(
                      fontSize: OomuTokens.fs18,
                      fontWeight: OomuTokens.w700,
                      color: OomuTokens.textPrimary)),
              const SizedBox(height: OomuTokens.s8),
              const Text('네트워크를 확인하고 다시 해주세요.',
                  style: TextStyle(
                      fontSize: OomuTokens.fs14,
                      color: OomuTokens.textSecondary)),
              const SizedBox(height: OomuTokens.s20),
              OomuButton.secondary(
                  label: '다시 시도', size: OomuButtonSize.small, onPressed: _load),
            ],
          ),
        ),
      );
    }
    if (_users.isEmpty) {
      return EmptyStateScreen(
        icon: Icons.bookmark_border_rounded,
        title: '아직 담은 친구가 없어요',
        message: '마음에 드는 동네친구의 프로필에서\n책갈피 버튼을 눌러 담아 두세요.',
        actionLabel: '동네 친구 둘러보기',
        onAction: () => _browse(context),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: OomuTokens.s8),
      itemCount: _users.length,
      separatorBuilder: (_, __) => const Divider(
          height: 1,
          thickness: 1,
          indent: OomuTokens.s20 + 48 + OomuTokens.s12,
          color: OomuTokens.border),
      itemBuilder: (context, i) {
        final u = _users[i];
        return Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _open(u),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(OomuTokens.s20,
                      OomuTokens.s12, OomuTokens.s8, OomuTokens.s12),
                  child: Row(
                    children: [
                      OomuAvatar(
                          imageUrl: u.avatarUrl, name: u.name, radius: 24),
                      const SizedBox(width: OomuTokens.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: OomuTokens.fs16,
                                    fontWeight: OomuTokens.w600,
                                    color: u.found
                                        ? OomuTokens.textPrimary
                                        : OomuTokens.textMuted)),
                            if (u.location.isNotEmpty) ...[
                              const SizedBox(height: OomuTokens.s4),
                              Text(u.location,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: OomuTokens.fs13,
                                      color: OomuTokens.textSecondary)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              excludeSemantics: true,
              label: '${u.name} 관심 동네친구에서 빼기',
              onTap: () => _remove(u),
              child: IconButton(
                constraints:
                    const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.bookmark, color: OomuTokens.coral),
                onPressed: () => _remove(u),
              ),
            ),
            const SizedBox(width: OomuTokens.s8),
          ],
        );
      },
    );
  }
}
