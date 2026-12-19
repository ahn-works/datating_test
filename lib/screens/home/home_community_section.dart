import 'dart:async';
import '../../services/community_like_service.dart';
import '../../services/r2_storage_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../ui/oomu_avatar.dart';
import '../../widgets/live_profile.dart';
import '../../ui/oomu_chip.dart';
import '../../ui/oomu_empty_state.dart';
import '../../ui/oomu_login_prompt.dart';
import '../../ui/oomu_skeleton.dart';
import '../../ui/oomu_tag.dart';
import '../../ui/oomu_sheet.dart';
import '../../ui/oomu_tokens.dart';
import '../../utils/app_image.dart';
import '../../utils/firestore_time.dart';
import '../../utils/global_data.dart';
import '../../utils/like_tap_guard.dart';
import '../../utils/oomu_ui_helpers.dart';
import '../../widgets/balanced_text.dart';
import '../../widgets/bouncy_tap.dart';
import '../../widgets/balanced_heading.dart';
import '../../widgets/ugc_action_sheets.dart';
import '../community_post_create_screen.dart';
import '../community_post_detail_screen.dart';
import '../login_screen.dart';
import '../user_profile_screen.dart';

/// 터치 영역 최소 44×44(보이는 크기는 그대로)
const double _kMinTap = 44;

/// 홈 화면 커뮤니티 대시보드 (탭 1) 섹션 컴포넌트
class HomeCommunitySection extends StatefulWidget {
  final String currentLocation;
  final List<Map<String, dynamic>> initialPosts;

  const HomeCommunitySection({
    super.key,
    required this.currentLocation,
    required this.initialPosts,
    this.likeWriter,
  });

  /// 테스트용 주입 지점. 비우면 실제 저장(setCommunityLike)을 쓴다.
  final Future<List<String>> Function(String postId, bool liked)? likeWriter;

  @override
  State<HomeCommunitySection> createState() => _HomeCommunitySectionState();
}

class _HomeCommunitySectionState extends State<HomeCommunitySection> {
  String _categoryFilter = '전체';
  String? _keywordFilter;
  late List<Map<String, dynamic>> _posts;
  // 하트 연타 잠금 + 즉시 반응(#77)
  final LikeTapGuard _likeGuard = LikeTapGuard();

  static const List<String> _topics = [
    '전체',
    '일상·수다',
    '공연·핫플',
    '맛집·카페',
    '동네질문',
  ];

  @override
  void initState() {
    super.initState();
    _posts = List<Map<String, dynamic>>.from(widget.initialPosts);
  }

  int _calculateLocationRelevance(String loc) {
    return OomuUiHelpers.calculateLocationRelevanceScore(
        widget.currentLocation, loc);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: Firebase.apps.isNotEmpty
          ? FirebaseFirestore.instance.collection('community_posts').snapshots()
          : null,
      builder: (context, snapshot) {
        final Map<String, Map<String, dynamic>> postMap = {};

        for (final p in _posts) {
          final cloned = Map<String, dynamic>.from(p);
          final pid = cloned['id']?.toString() ?? '';
          if (cloned['commentList'] is List) {
            cloned['comments'] = (cloned['commentList'] as List).length;
          }
          postMap[pid] = cloned;
        }

        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          for (final doc in snapshot.data!.docs) {
            final data =
                Map<String, dynamic>.from(doc.data() as Map<String, dynamic>);
            final pid = doc.id;
            data['id'] = pid;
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
            final currentUid = globalData.activeUserId;
            data['isLiked'] =
                currentUid.isNotEmpty && likedUsers.contains(currentUid);
            data['likes'] = likedUsers.isNotEmpty
                ? likedUsers.length
                : (data['likes'] ?? 0);

            if (postMap.containsKey(pid)) {
              postMap[pid]!.addAll(data);
            } else {
              postMap[pid] = data;
            }
          }
        }

        final allPosts = postMap.values.toList();
        allPosts.sort((a, b) {
          final scoreA =
              _calculateLocationRelevance(a['location']?.toString() ?? '');
          final scoreB =
              _calculateLocationRelevance(b['location']?.toString() ?? '');
          if (scoreA != scoreB) {
            return scoreB.compareTo(scoreA);
          }
          return compareFirestoreTimes(a['createdAt'], b['createdAt']);
        });

        final hiddenPosts = globalData.hiddenPostIds.value;

        final filteredPosts = allPosts.where((post) {
          final author = (post['author'] ?? '').toString();
          final authorUid = (post['authorId'] ??
                  post['authorUid'] ??
                  post['userId'] ??
                  post['uid'] ??
                  '')
              .toString();
          final postId = (post['id'] ?? '').toString().trim();
          if (postId.isEmpty) return false;
          if (globalData.isTargetBlocked(uid: authorUid, nickname: author)) {
            return false;
          }
          if (hiddenPosts.contains(postId)) return false;
          final postLoc = (post['location'] ?? '').toString();
          if (!OomuUiHelpers.matchesRegionFilter(
              widget.currentLocation, postLoc)) {
            return false;
          }

          if (_categoryFilter != '전체') {
            final cat = post['category']?.toString() ?? '';
            if (_categoryFilter == '일상·수다' &&
                cat != '동네 토크' &&
                cat != '일상' &&
                !cat.contains('수다')) {
              return false;
            }
            if (_categoryFilter == '공연·핫플' &&
                cat != '공연/전시' &&
                cat != '공연' &&
                !cat.contains('핫플')) {
              return false;
            }
            if (_categoryFilter == '맛집·카페' &&
                cat != '맛집/카페' &&
                cat != '맛집' &&
                !cat.contains('카페')) {
              return false;
            }
            if (_categoryFilter == '동네질문' &&
                cat != '질문/추천' &&
                cat != '질문' &&
                !cat.contains('질문')) {
              return false;
            }
          }

          if (_keywordFilter != null &&
              post['tag'] != _keywordFilter!.replaceAll('#', '')) {
            return false;
          }
          return true;
        }).toList();

        // 첫 데이터가 오기 전에는 빈 화면 대신 스켈레톤을 보여준다(빈 상태가 잠깐 뜨던 문제).
        final bool isLoadingPosts = Firebase.apps.isNotEmpty &&
            !snapshot.hasData &&
            !snapshot.hasError;

        final dong = widget.currentLocation.split(' ').last;

        return ListView(
          padding: const EdgeInsets.only(bottom: 60),
          children: [
            // 1. 심플 원터치 글쓰기 바 (13년차 시니어 디자이너 표준: 화이트 표면 + 1px 초미세 보더)
            Container(
              margin: const EdgeInsets.fromLTRB(
                OomuTokens.spacingLg,
                OomuTokens.spacingMd,
                OomuTokens.spacingLg,
                OomuTokens.spacingSm,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: OomuTokens.spacingMd,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                border: Border.all(color: OomuTokens.border, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: InkWell(
                onTap: () async {
                  if (globalData.activeUserId == 'guest') {
                    final go = await OomuSheet.confirm(
                      context,
                      title: '로그인이 필요한 서비스예요',
                      message: '동네 이웃들과 자유롭게 이야기를 나누고 글을 작성하려면 먼저 로그인해 주세요.',
                      confirmLabel: '로그인하기',
                      cancelLabel: '둘러보기',
                      confirmColor: OomuTokens.coral,
                    );
                    if (go && context.mounted) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      );
                    }
                    return;
                  }

                  final newPost = await Navigator.push<Map<String, dynamic>>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CommunityPostCreateScreen(
                        currentLocation: widget.currentLocation,
                      ),
                    ),
                  );
                  if (newPost != null && mounted) {
                    setState(() {
                      _posts.insert(0, newPost);
                    });
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('글을 올렸어요.'),
                        ),
                      );
                    }
                  }
                },
                child: Row(
                  children: [
                    ValueListenableBuilder<String>(
                      valueListenable: globalData.userAvatar,
                      builder: (_, avatarUrl, __) => OomuAvatar.small(
                        imageUrl: avatarUrl,
                      ),
                    ),
                    const SizedBox(width: OomuTokens.spacingSm),
                    Expanded(
                      child: Text(
                        '$dong의 일상과 소식을 나눠보세요',
                        style: const TextStyle(
                          color: OomuTokens.textMuted,
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w500,
                          fontFamily: 'Pretendard',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: OomuTokens.spacingSm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: OomuTokens.coral,
                        borderRadius: BorderRadius.circular(OomuTokens.r20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_rounded,
                              size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            '글쓰기',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: OomuTokens.fs12,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Pretendard',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. 카테고리 칩 바 (13년차 시니어 디자이너 표준: OomuChip 36dp pill 체계로 전역 통일)
            Padding(
              padding: const EdgeInsets.only(
                top: 4,
                bottom: OomuTokens.spacingSm,
              ),
              child: SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.spacingLg,
                  ),
                  itemCount: _topics.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final topic = _topics[idx];
                    final isSelected = _categoryFilter == topic;
                    return Center(
                      child: OomuChip(
                        label: topic,
                        isSelected: isSelected,
                        onTap: () => setState(() => _categoryFilter = topic),
                      ),
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: OomuTokens.spacingXs),

            // 3. 게시글 목록
            if (filteredPosts.isEmpty && isLoadingPosts)
              const _CommunityListSkeleton()
            else if (filteredPosts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(OomuTokens.spacingXl),
                child: OomuEmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: '등록된 동네 이야기가 없어요',
                  subtitle: '첫 번째 이야기를 직접 나눠보세요!',
                  buttonLabel: '이야기 쓰기',
                  onButtonPressed: () async {
                    final newPost = await Navigator.push<Map<String, dynamic>>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommunityPostCreateScreen(
                          currentLocation: widget.currentLocation,
                        ),
                      ),
                    );
                    if (newPost != null && mounted) {
                      setState(() {
                        _posts.insert(0, newPost);
                      });
                    }
                  },
                ),
              )
            else
              ...filteredPosts.map((post) => _buildCommunityCard(post)),
            const Padding(
              padding: OomuInsets.listBottomWithTabs,
            ),
          ],
        );
      },
    );
  }

  /// 커뮤니티 글 한 줄 (카드 박스 없이 1px 구분선 + 오른쪽 작은 썸네일)
  Widget _buildCommunityCard(Map<String, dynamic> post) {
    final authorUid = (post['authorId'] ??
            post['authorUid'] ??
            post['userId'] ??
            post['uid'] ??
            '')
        .toString();
    // 내 글이면 최신 프로필(닉네임·사진)로 표시(프로필 바꾸면 과거 글에도 반영).
    final authorName = LiveProfile.name(authorUid, post['author'] ?? '동네주민');
    final authorAvatar = LiveProfile.avatar(authorUid, post['authorAvatar']);
    final authorManner = OomuUiHelpers.parseMannerTemp(post);
    final comments = (post['comments'] ?? 0) as int;
    final postId = (post['id'] ?? '').toString();
    // 누른 직후에는 서버 값이 오기 전에도 바로 보여준다(#77). 서버 값이 따라오면 서버 값.
    final likeView = _likeGuard.resolve(
      postId,
      liked: post['isLiked'] == true,
      count: (post['likes'] ?? 0) as int,
    );
    final isLiked = likeView.liked;
    final likes = likeView.count;
    final tag = (post['tag'] ?? '').toString();
    final title = (post['title'] ?? '').toString();
    final image = (post['image'] ?? '').toString();
    // 좁은 화면에서 시간이 잘리지 않게 목록에는 동 이름만(예: '전남 여수시 화장동' → '화장동')
    final shortLocation =
        (post['location'] ?? '').toString().trim().split(' ').last;
    final meta = [shortLocation, resolvePostTimeLabel(post)]
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .join(' · ');

    const metaStyle = TextStyle(
      fontSize: OomuTokens.fs13,
      color: OomuTokens.textMuted,
      fontFamily: OomuTokens.fontFamily,
      height: 1.5,
    );

    return BouncyTap(
      scaleDown: 0.98,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CommunityPostDetailScreen(post: post),
          ),
        ).then((res) {
          if (mounted) {
            if (res is Map && res['deleted'] == true) {
              setState(() {
                _posts.removeWhere((p) => (p['id'] ?? p['title']) == res['id']);
              });
            } else {
              setState(() {});
            }
          }
        });
      },
      child: Container(
        // 위는 ⋯ 버튼(44px)이 늘어난 만큼 줄여 말머리·제목 위치를 유지한다
        padding: const EdgeInsets.fromLTRB(
          OomuTokens.spacingLg,
          OomuTokens.s8,
          OomuTokens.spacingLg,
          OomuTokens.s16,
        ),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: OomuTokens.border, width: 1),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 말머리(회색 라벨 하나) + 더보기
                  Row(
                    children: [
                      if (tag.isNotEmpty) OomuTag(label: '#$tag'),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          final postId = (post['id'] ?? '').toString().trim();
                          if (postId.isEmpty) return;
                          final postAuthorUid = (post['authorId'] ??
                                  post['authorUid'] ??
                                  post['userId'] ??
                                  post['uid'] ??
                                  '')
                              .toString()
                              .trim();
                          final isMine = postAuthorUid.isNotEmpty &&
                              postAuthorUid == globalData.activeUserId;
                          if (isMine) {
                            UgcActionSheets.showOwnContentOptions(
                              context: context,
                              contentId: postId,
                              onEdit: () async {
                                final updated =
                                    await Navigator.push<Map<String, dynamic>>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CommunityPostCreateScreen(
                                      currentLocation: widget.currentLocation,
                                      initialPost: post,
                                    ),
                                  ),
                                );
                                if (updated != null && mounted) {
                                  setState(() {
                                    final idx = _posts
                                        .indexWhere((p) => p['id'] == postId);
                                    // #93: 수정 화면은 바뀐 필드만 돌려주므로 기존 글에 합친다
                                    // (통째로 바꾸면 작성자·좋아요·댓글 수가 카드에서 사라진다).
                                    if (idx >= 0) {
                                      _posts[idx] = {
                                        ..._posts[idx],
                                        for (final e in updated.entries)
                                          if (e.value is! FieldValue)
                                            e.key: e.value,
                                      };
                                    }
                                  });
                                }
                              },
                              onDelete: () async {
                                final confirm = await OomuSheet.confirm(
                                  context,
                                  title: '게시글을 삭제할까요?',
                                  message: '삭제한 글과 댓글은 되돌릴 수 없어요.',
                                );
                                if (confirm != true || !mounted) return;
                                final messenger = ScaffoldMessenger.of(context);
                                if (Firebase.apps.isNotEmpty) {
                                  try {
                                    await FirebaseFirestore.instance
                                        .collection('community_posts')
                                        .doc(postId)
                                        .delete();
                                    // 글에 붙은 내 사진도 Cloudflare 에서 지운다(남의 사진은 서버가 거절)
                                    unawaited(r2Storage.deleteOwnPhoto(
                                        (post['image'] ?? '').toString()));
                                    try {
                                      if (postAuthorUid.isNotEmpty &&
                                          postAuthorUid != 'guest') {
                                        final uRef = FirebaseFirestore.instance
                                            .collection('users')
                                            .doc(postAuthorUid);
                                        await FirebaseFirestore.instance
                                            .runTransaction((tx) async {
                                          final snap = await tx.get(uRef);
                                          final cur =
                                              (snap.data()?['myPostsCount']
                                                          as num?)
                                                      ?.toInt() ??
                                                  0;
                                          tx.set(
                                            uRef,
                                            {
                                              'myPostsCount':
                                                  cur > 0 ? cur - 1 : 0,
                                              'updatedAt':
                                                  FieldValue.serverTimestamp(),
                                            },
                                            SetOptions(merge: true),
                                          );
                                        });
                                        globalData.myPostsCount.value =
                                            (globalData.myPostsCount.value - 1)
                                                .clamp(0, 999999)
                                                .toInt();
                                      }
                                    } catch (cntErr) {
                                      debugPrint(
                                          '[HomeCommunitySection] myPostsCount decrement error: $cntErr');
                                    }
                                  } catch (e) {
                                    debugPrint(
                                        '[HomeCommunitySection] delete error: $e');
                                    messenger.showSnackBar(
                                      const SnackBar(
                                          content: Text('게시글을 삭제하지 못했어요.')),
                                    );
                                    return;
                                  }
                                }
                                if (mounted) {
                                  setState(() {
                                    _posts
                                        .removeWhere((p) => p['id'] == postId);
                                  });
                                  messenger.showSnackBar(
                                    const SnackBar(
                                        content: Text('글을 삭제했어요.')),
                                  );
                                }
                              },
                            );
                          } else {
                            UgcActionSheets.showContentOptions(
                              context: context,
                              contentType: '게시글',
                              contentId: postId,
                              author: authorName,
                              authorId: postAuthorUid.isNotEmpty
                                  ? postAuthorUid
                                  : null,
                              onContentHidden: () => setState(() {}),
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        // 보이는 아이콘(20)은 오른쪽 끝 그대로, 터치 영역만 44×44
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: _kMinTap,
                            minHeight: _kMinTap,
                          ),
                          child: const Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.more_horiz,
                                size: 20,
                                color: OomuTokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // 제목
                  if (title.isNotEmpty) ...[
                    const SizedBox(height: OomuTokens.spacingXs),
                    // 단어 중간 줄바꿈 방지: 어절 경계로 줄을 맞춘다.
                    BalancedHeading(
                      OomuUiHelpers.formatTitle(title),
                      style: const TextStyle(
                        fontSize: OomuTokens.fs17,
                        fontWeight: OomuTokens.w600,
                        color: OomuTokens.textPrimary,
                        fontFamily: OomuTokens.fontFamily,
                        height: 1.4,
                        letterSpacing: -0.25,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],

                  // 본문
                  const SizedBox(height: OomuTokens.spacingXs),
                  // 미리보기 본문도 어절 단위 줄바꿈("장/미원이" 방지, 표시 전용)
                  Text(
                    BalancedText.display((post['content'] ?? '').toString()),
                    style: const TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: OomuTokens.weightRegular,
                      color: OomuTokens.textBody,
                      fontFamily: OomuTokens.fontFamily,
                      height: 1.5,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),

                  const SizedBox(height: OomuTokens.s8),

                  // 작성자 · 장소 · 시간 + 좋아요/댓글
                  Row(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => UserProfileScreen(
                                userName: authorName,
                                userAvatar: authorAvatar,
                                userLocation: post['location']?.toString(),
                                userManner: authorManner,
                              ),
                            ),
                          );
                        },
                        // 보이는 크기(20)는 그대로, 터치 영역만 44×44
                        child: SizedBox(
                          width: _kMinTap,
                          height: _kMinTap,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: OomuAvatar(
                              imageUrl: authorAvatar,
                              name: authorName,
                              radius: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: OomuTokens.s4),
                      Expanded(
                        // 사진 글은 썸네일 옆이라 줄 폭이 좁다(360px에서 약 110px). 좁으면 매너온도 뱃지를 빼고
                        // 메타는 시간만 보여 이름·시간이 0폭으로 사라지지 않게 한다(체크리스트 49번).
                        child: LayoutBuilder(builder: (_, box) {
                          // 사진 글은 폭과 관계없이 좁은 모드(430px에서도 시간이 잘리던 문제, 체크리스트 56번)
                          final narrow = image.isNotEmpty || box.maxWidth < 170;
                          // 글자 크게(1.2배 초과)로 줄이 아주 좁으면 시간은 빼고 이름을 남긴다(360px·1.5배에서 '우…', 사진 4차 검수 3번)
                          final nameOnly = narrow &&
                              box.maxWidth < 130 &&
                              MediaQuery.textScalerOf(context).scale(10) > 12;
                          return Row(
                          children: [
                            // 좁은 화면에서 이름이 길면 말줄임(매너온도 뱃지가 하트에 붙지 않게, 체크리스트 49번)
                            Flexible(
                              child: Text(
                                authorName,
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs13,
                                  fontWeight: FontWeight.w600,
                                  color: OomuTokens.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (authorManner != null && !narrow)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: OomuTokens.primarySubtle,
                                  borderRadius: BorderRadius.circular(OomuTokens.r4),
                                  border: Border.all(
                                    color: OomuTokens.primaryBorder,
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.thermostat_rounded,
                                        size: 11, color: OomuTokens.coral),
                                    const SizedBox(width: 2),
                                    Text(
                                      '${authorManner.toStringAsFixed(1)}°C',
                                      style: const TextStyle(
                                        fontSize: OomuTokens.fs11,
                                        fontWeight: FontWeight.w700,
                                        color: OomuTokens.coral,
                                        fontFamily: 'Pretendard',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (meta.isNotEmpty && !nameOnly) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                // 좁은 모드의 시간은 짧으니 필요한 만큼만 쓰고 남는 폭은 이름에(flex 0 = 고정 폭)
                                flex: narrow ? 0 : 1,
                                child: Text(
                                  narrow
                                      ? resolvePostTimeLabel(post).trim()
                                      : meta,
                                  style: const TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    color: OomuTokens.textMuted,
                                    fontWeight: FontWeight.w400,
                                    fontFamily: 'Pretendard',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        );
                        }),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () async {
                          // 비로그인은 저장하지 않고 로그인 안내(#75)
                          if (globalData.isGuest) {
                            await promptLogin(context,
                                message: '좋아요를 누르려면 먼저 로그인해 주세요.');
                            return;
                          }
                          // 저장 중에 또 누르면 무시(연타해도 한 번만), 누르면 바로 반응(#77)
                          final next =
                              _likeGuard.begin(postId, liked: isLiked, count: likes);
                          if (next == null) return;
                          setState(() {});
                          final Future<List<String>> Function(String, bool) write =
                              widget.likeWriter ?? setCommunityLike;
                          try {
                            final ids = await write(postId, next.liked);
                            _likeGuard.succeed(postId, count: ids.length);
                          } catch (e) {
                            debugPrint('[HomeCommunitySection] like error: $e');
                            _likeGuard.fail(postId);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('좋아요를 저장하지 못했어요.')));
                            }
                          }
                          if (mounted) setState(() {});
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: _kMinTap,
                            minHeight: _kMinTap,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Icon(
                                isLiked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 16,
                                color: isLiked
                                    ? OomuTokens.coral
                                    : OomuTokens.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '$likes',
                                style: metaStyle.copyWith(
                                  color: isLiked
                                      ? OomuTokens.coralText
                                      : OomuTokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  CommunityPostDetailScreen(post: post),
                            ),
                          ).then((_) {
                            if (mounted) setState(() {});
                          });
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: _kMinTap,
                            minHeight: _kMinTap,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 15,
                                color: OomuTokens.textMuted,
                              ),
                              const SizedBox(width: 3),
                              if (Firebase.apps.isNotEmpty && postId.isNotEmpty)
                                StreamBuilder<
                                    QuerySnapshot<Map<String, dynamic>>>(
                                  // 목록 순서가 바뀌어도 다른 글의 댓글 수를 잠깐 물려받지 않게 글마다 고유 키.
                                  key: ValueKey('comment-count-$postId'),
                                  stream: FirebaseFirestore.instance
                                      .collection('community_posts')
                                      .doc(postId)
                                      .collection('comments')
                                      .snapshots(),
                                  builder: (context, snapshot) {
                                    // 실제 댓글 수가 오기 전에는 오래된 숫자(초기 목록·저장값)를
                                    // 잠깐 보여줬다가 바뀌는 문제가 있어 빈칸으로 둔다.
                                    // 조회가 실패했을 때만 아래 대체 값을 쓴다.
                                    if (!snapshot.hasData && !snapshot.hasError) {
                                      return const SizedBox(width: 8);
                                    }
                                    final count = snapshot.hasData
                                        ? snapshot.data!.docs.where((doc) {
                                            final data = doc.data();
                                            return !globalData.isTargetBlocked(
                                              uid: (data['authorId'] ??
                                                      data['authorUid'] ??
                                                      data['userId'] ??
                                                      '')
                                                  .toString(),
                                              nickname: (data['author'] ?? '')
                                                  .toString(),
                                            );
                                          }).length
                                        : post['commentList'] is List
                                            ? (post['commentList'] as List)
                                                .whereType<Map>()
                                                .where((raw) =>
                                                    !globalData.isTargetBlocked(
                                                      uid: (raw['authorId'] ??
                                                              raw['authorUid'] ??
                                                              raw['userId'] ??
                                                              '')
                                                          .toString(),
                                                      nickname:
                                                          (raw['author'] ?? '')
                                                              .toString(),
                                                    ))
                                                .length
                                            : comments;
                                    return Text('$count', style: metaStyle);
                                  },
                                )
                              else
                                Text('$comments', style: metaStyle),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 첨부 사진: 오른쪽 작은 썸네일
            if (image.isNotEmpty) ...[
              const SizedBox(width: OomuTokens.spacingMd - 2),
              Padding(
                padding: const EdgeInsets.only(top: OomuTokens.spacingLg + 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(OomuTokens.radiusCardSm),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: Image(
                      image: appImg(post['image']),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: OomuTokens.surfaceMuted,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.image_not_supported,
                          color: OomuTokens.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 커뮤니티 목록 로딩 스켈레톤 (태그·제목·본문 2줄·메타 줄, 3개)
class _CommunityListSkeleton extends StatelessWidget {
  const _CommunityListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s20),
      child: Column(
        children: List.generate(3, (_) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: OomuTokens.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OomuSkeleton(width: 56, height: 20, radius: 6),
                SizedBox(height: OomuTokens.s12),
                OomuSkeleton(width: 240, height: 18),
                SizedBox(height: OomuTokens.s8),
                OomuSkeleton(height: 14),
                SizedBox(height: OomuTokens.s4),
                OomuSkeleton(width: 200, height: 14),
                SizedBox(height: OomuTokens.s12),
                OomuSkeleton(width: 160, height: 14),
              ],
            ),
          );
        }),
      ),
    );
  }
}
