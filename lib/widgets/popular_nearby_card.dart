import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../screens/community_post_detail_screen.dart';
import '../screens/oomu_detail_screen.dart';
import '../ui/oomu_tokens.dart';
import '../utils/discovery_load.dart';
import '../utils/global_data.dart';
import '../utils/popular_nearby.dart';
import '../utils/trend_sheet_groups.dart';
import 'balanced_text.dart';
import 'discovery_failure_band.dart';

typedef PopularSources = ({
  List<Map<String, dynamic>> meetups,
  List<Map<String, dynamic>> posts
});

/// 발견 탭 '우리 동네 지금 인기'(#195 A안: 모임·글을 섞은 한 줄 순위).
/// 읽는 중이거나 3개가 안 되면 아무것도 그리지 않는다.
class PopularNearbyCard extends StatefulWidget {
  final String currentLocation;

  /// 시험용: 모임·글 읽기를 바꿔 끼운다.
  @visibleForTesting
  final Future<PopularSources> Function()? loader;

  const PopularNearbyCard({
    super.key,
    required this.currentLocation,
    this.loader,
  });

  @override
  State<PopularNearbyCard> createState() => _PopularNearbyCardState();
}

class _PopularNearbyCardState extends State<PopularNearbyCard> {
  static const int _collapsedCount = 5;

  PopularSources? _sources;
  bool _failed = false;
  bool _retrying = false;
  bool _expanded = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PopularNearbyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentLocation != widget.currentLocation) _expanded = false;
  }

  Future<void> _load() async {
    final request = ++_request;
    if (_failed) setState(() => _retrying = true);
    final result = await loadWithTimeout(widget.loader ?? _readFromFirestore);
    if (!mounted || request != _request) return;
    setState(() {
      _retrying = false;
      if (result.failed) {
        // 이미 보여 준 순위가 있으면 다시 읽기 실패로 지우지 않는다.
        _failed = _sources == null;
      } else {
        _failed = false;
        _sources = result.data;
      }
    });
  }

  static Future<PopularSources> _readFromFirestore() async {
    if (Firebase.apps.isEmpty) return (meetups: _none(), posts: _none());
    final db = FirebaseFirestore.instance;
    Future<List<Map<String, dynamic>>> read(
        Query<Map<String, dynamic>> query) async {
      final snapshot = await query.limit(50).get();
      if (isFailedEmptyRead(
          empty: snapshot.docs.isEmpty,
          fromCache: snapshot.metadata.isFromCache)) {
        throw StateError('offline');
      }
      return [
        for (final doc in snapshot.docs) {...doc.data(), 'id': doc.id},
      ];
    }

    // 글은 시각(Timestamp) 조건을 건다. 조건 없이 정렬만 하면 createdAt 을
    // 글자로 저장한 예시 글이 앞을 다 차지해 앱에서 쓴 글이 안 읽힌다.
    final since =
        Timestamp.fromDate(DateTime.now().subtract(kPopularPostWindow));
    final results = await Future.wait([
      read(db.collection('meetups').orderBy('createdAt', descending: true)),
      read(db
          .collection('community_posts')
          .where('createdAt', isGreaterThanOrEqualTo: since)
          .orderBy('createdAt', descending: true)),
    ]);

    // 댓글을 달아도 글의 comments 는 안 올라가므로 실제 댓글 수를 센다.
    await Future.wait(results[1].map((post) async {
      try {
        final counted = await db
            .collection('community_posts')
            .doc(post['id'] as String)
            .collection('comments')
            .count()
            .get();
        post['comments'] = counted.count ?? post['comments'];
      } catch (error) {
        debugPrint('[popular_nearby_card] 댓글 수를 못 셈: $error');
      }
    }));
    return (meetups: results[0], posts: results[1]);
  }

  static List<Map<String, dynamic>> _none() => <Map<String, dynamic>>[];

  /// 커뮤니티 목록이 상세에 넘기는 것과 같은 모양으로 맞춘다.
  Map<String, dynamic> _postForDetail(Map<String, dynamic> post) {
    final data = Map<String, dynamic>.from(post);
    for (final key in [
      'title',
      'content',
      'author',
      'location',
      'category',
      'tag',
      'time'
    ]) {
      data[key] = data[key]?.toString() ?? '';
    }
    for (final key in ['comments', 'likes']) {
      data[key] = int.tryParse(data[key]?.toString() ?? '') ?? 0;
    }
    final likedUsers = data['likedUserIds'] is List
        ? List<dynamic>.from(data['likedUserIds'])
        : <dynamic>[];
    final uid = globalData.activeUserId;
    data['isLiked'] = uid.isNotEmpty && likedUsers.contains(uid);
    if (likedUsers.isNotEmpty) data['likes'] = likedUsers.length;
    return data;
  }

  Future<void> _open(PopularItem item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => item.isMeetup
            ? OOMUDetailScreen(meetup: item.data)
            : CommunityPostDetailScreen(post: _postForDetail(item.data)),
      ),
    );
    // 상세에서 참여·하트·댓글이 바뀌었을 수 있다.
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // 차단·숨김은 곧바로 순위에서 빠져야 한다.
      listenable: Listenable.merge([
        globalData.blockedUids,
        globalData.blockedUsers,
        globalData.hiddenPostIds,
      ]),
      builder: (context, _) {
        if (_failed) {
          return _framed(DiscoveryFailureBand(
            message: '동네 인기를 불러오지 못했어요',
            onRetry: _load,
            retrying: _retrying,
          ));
        }
        final sources = _sources;
        if (sources == null) return const SizedBox.shrink();
        final items = rankPopularNearby(
          meetups: sources.meetups,
          posts: sources.posts,
          location: widget.currentLocation,
          hiddenPostIds: globalData.hiddenPostIds.value.toSet(),
          isBlocked: (uid, nickname) =>
              globalData.isTargetBlocked(uid: uid, nickname: nickname),
        );
        if (items.length < kPopularMinItems) return const SizedBox.shrink();
        return _framed(_card(items));
      },
    );
  }

  Widget _framed(Widget child) => Padding(
        padding: const EdgeInsets.fromLTRB(
            OomuTokens.s20, OomuTokens.s12, OomuTokens.s20, 0),
        child: child,
      );

  Widget _card(List<PopularItem> items) {
    final visible =
        _expanded ? items : items.take(_collapsedCount).toList(growable: false);
    return Material(
      color: OomuTokens.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OomuTokens.r16),
        side: const BorderSide(color: OomuTokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OomuTokens.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(showToggle: items.length > _collapsedCount),
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  indent: OomuTokens.s16,
                  endIndent: OomuTokens.s16,
                  color: OomuTokens.border,
                ),
              _row(i + 1, visible[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header({required bool showToggle}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: OomuTokens.touchTarget),
      child: Row(
        children: [
          const SizedBox(width: OomuTokens.s16),
          Expanded(
            child: _keepAllText(
              '우리 동네 지금 인기',
              const TextStyle(
                fontSize: OomuTokens.fs17,
                fontWeight: OomuTokens.w700,
                color: OomuTokens.textPrimary,
              ),
            ),
          ),
          if (showToggle)
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: OomuTokens.touchTarget,
                  minHeight: OomuTokens.touchTarget,
                ),
                alignment: Alignment.center,
                padding:
                    const EdgeInsets.symmetric(horizontal: OomuTokens.s16),
                child: Text(
                  _expanded ? '접기' : '더보기',
                  style: const TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.textMuted,
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: OomuTokens.s16),
        ],
      ),
    );
  }

  /// 띄어쓰기에서만 줄을 바꾼다('1 / 월' 같은 끊김 방지).
  /// [maxLines] 를 넘는 글은 원문을 넘겨 끝에 '…' 가 붙게 한다.
  Widget _keepAllText(String text, TextStyle style, {int? maxLines}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final merged = DefaultTextStyle.of(context).style.merge(style);
        final kept = BalancedText.keepAll(text, merged,
            MediaQuery.textScalerOf(context), constraints.maxWidth);
        final fits = maxLines == null || '\n'.allMatches(kept).length < maxLines;
        return Text(
          fits ? kept : text,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }

  Widget _row(int rank, PopularItem item) {
    return InkWell(
      onTap: () => _open(item),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: OomuTokens.s16, vertical: OomuTokens.s12),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: OomuTokens.s20),
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: OomuTokens.fs15,
                  fontWeight: OomuTokens.w700,
                  color: OomuTokens.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: OomuTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _keepAllText(
                    item.title,
                    const TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.textPrimary,
                    ),
                    // 글자를 크게 하면 한 줄에는 몇 글자 안 남는다.
                    maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.2
                        ? 3
                        : 1,
                  ),
                  const SizedBox(height: OomuTokens.s4),
                  _keepAllText(
                    item.detail,
                    const TextStyle(
                      fontSize: OomuTokens.fs12,
                      color: OomuTokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OomuTokens.s8),
            const Icon(Icons.chevron_right,
                size: OomuTokens.s20, color: OomuTokens.textMuted),
          ],
        ),
      ),
    );
  }
}
