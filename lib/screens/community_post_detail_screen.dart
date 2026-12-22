import 'dart:async';
import '../services/r2_storage_service.dart';
import '../services/community_like_service.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../ui/oomu_avatar.dart';
import '../widgets/live_profile.dart';
import '../ui/oomu_empty_state.dart';
import '../ui/oomu_login_prompt.dart';
import '../ui/oomu_tag.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import '../utils/app_image.dart';
import '../utils/comment_order.dart';
import '../utils/firestore_time.dart';
import '../utils/global_data.dart';
import '../utils/like_tap_guard.dart';
import '../utils/oomu_ui_helpers.dart';
import '../widgets/balanced_heading.dart';
import '../widgets/bouncy_tap.dart';
import '../widgets/keep_all_text.dart';
import '../widgets/ugc_action_sheets.dart';
import 'chat/chat_modals.dart';
import 'community_post_create_screen.dart';
import 'user_profile_screen.dart';
import '../utils/oomu_nav.dart';

/// 수정 화면이 돌려준 값을 화면용 글에 합친다(#41). 서버 시간 자리표시
/// (`FieldValue`)는 화면에서 읽을 수 없어 빼고, 원래 값을 남긴다.
/// [inPlace] 가 true 면 [base] 자체를 고친다(목록과 같은 Map).
Map<String, dynamic> applyEditedPost(
    Map<String, dynamic> base, Map<String, dynamic> updated,
    {bool inPlace = false}) {
  final changes = <String, dynamic>{
    for (final e in updated.entries)
      if (e.value is! FieldValue) e.key: e.value,
  };
  if (inPlace) {
    base.addAll(changes);
    return base;
  }
  return {...base, ...changes};
}

/// 터치 영역 최소 44×44(보이는 아이콘 크기는 그대로). 데스크톱·웹에서는 Material 이 40×40 으로 줄여 버린다.
const double _kMinTap = 44;
final ButtonStyle _kIconBtnStyle = IconButton.styleFrom(
  minimumSize: const Size(_kMinTap, _kMinTap),
  tapTargetSize: MaterialTapTargetSize.padded,
);

class CommunityPostDetailScreen extends StatefulWidget {
  final Map<String, dynamic> post;
  final Future<void> Function(
      bool nextLiked, int nextCount, List<String> nextIds)? debugLikeWriter;

  /// 시험용: 댓글 저장을 대신한다(글자를 받아 댓글 id 를 돌려준다). 실제 앱에서는 null.
  final Future<String> Function(String text)? debugCommentWriter;

  const CommunityPostDetailScreen({
    super.key,
    required this.post,
    this.debugLikeWriter,
    this.debugCommentWriter,
  });

  @override
  State<CommunityPostDetailScreen> createState() =>
      _CommunityPostDetailScreenState();
}

class _CommunityPostDetailScreenState extends State<CommunityPostDetailScreen> {
  final TextEditingController _commentController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late bool _isLiked;
  late int _likeCount;
  bool _savingLike = false;
  // 댓글 하트 연타 잠금 + 즉시 반응(#77)
  final LikeTapGuard _commentLikeGuard = LikeTapGuard();
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _postChanges;
  late List<Map<String, dynamic>> _comments;
  bool _isSubmittingComment = false;
  Timer? _scrollTimer;
  Timer? _slowSaveTimer;
  Map<String, dynamic>? _fetchedPost;
  bool _isLoadingDoc = false;
  bool _isNotFound = false;

  Map<String, dynamic> get _effectivePost => _fetchedPost ?? widget.post;

  /// 내 글 수정(#41). 기존 글쓰기 화면을 수정 모드로 열고, 저장된 값을 상세와
  /// 목록에 바로 반영한다. 목록은 같은 Map 을 쓰므로 그 Map 도 함께 고친다.
  Future<void> _openEditPost() async {
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => CommunityPostCreateScreen(
          currentLocation: (_effectivePost['location'] ?? '').toString(),
          initialPost: _effectivePost,
        ),
      ),
    );
    if (updated == null || !mounted) return;
    final shown = applyEditedPost(_effectivePost, updated);
    try {
      applyEditedPost(widget.post, updated, inPlace: true);
    } on UnsupportedError catch (err) {
      debugPrint('[CommunityPostDetail] 목록 글을 바로 못 고쳤어요: $err');
    }
    setState(() => _fetchedPost = shown);
  }


  String? get _postId {
    final raw = _effectivePost['id']?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  bool get _canUseFirestore {
    try {
      return Firebase.apps.isNotEmpty && _postId != null;
    } catch (_) {
      return false;
    }
  }

  void _initPostState() {
    final p = _effectivePost;
    final ids = p['likedUserIds'];
    _isLiked = Firebase.apps.isNotEmpty && ids is List
        ? ids.contains(FirebaseAuth.instance.currentUser?.uid)
        : p['isLiked'] == true;
    _likeCount = (p['likes'] is num) ? (p['likes'] as num).toInt() : 0;
    final rawList = p['commentList'];
    if (rawList is List) {
      _comments = rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } else {
      _comments = <Map<String, dynamic>>[];
    }
    _syncPostComments();
  }

  void _syncPostComments([int? count]) {
    try {
      _effectivePost['commentList'] = _comments;
      _effectivePost['comments'] = count ?? _comments.length;
    } catch (err) { debugPrint('[community_post_detail_screen] 실패를 무시했음: $err'); }
  }

  @override
  void initState() {
    super.initState();
    final p = widget.post;
    final pid = p['id']?.toString().trim() ?? p['docId']?.toString().trim();
    final bool hasContent = p['title'] != null || p['content'] != null;

    if (pid != null && pid.isNotEmpty && (Firebase.apps.isNotEmpty || !hasContent)) {
      _fetchPost(pid);
    } else {
      _initPostState();
    }
  }

  void _fetchPost(String docId) {
    _postChanges?.cancel();
    _isLoadingDoc = true;
    _isNotFound = false;
    void unavailable() {
      if (mounted) setState(() { _isLoadingDoc = false; _isNotFound = true; });
    }
    if (Firebase.apps.isEmpty) { unavailable(); return; }
    _postChanges = FirebaseFirestore.instance.collection('community_posts').doc(docId).snapshots().listen((doc) {
      if (!mounted) return;
      final data = doc.data();
      if (data == null) { unavailable(); return; }
      setState(() {
        _fetchedPost = {...data, 'id': doc.id};
        _isLoadingDoc = false;
        _isNotFound = false;
        _initPostState();
      });
    }, onError: (Object e) { debugPrint('게시글 조회 실패: $e'); unavailable(); });
  }

  @override
  void didUpdateWidget(covariant CommunityPostDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post ||
        oldWidget.post['id'] != widget.post['id']) {
      _postChanges?.cancel();
      _isSubmittingComment = false;
      _commentController.clear();
      final p = widget.post;
      final pid = p['id']?.toString().trim() ?? p['docId']?.toString().trim();
      final bool hasContent = p['title'] != null || p['content'] != null;
      if (pid != null && pid.isNotEmpty && (Firebase.apps.isNotEmpty || !hasContent)) {
        _fetchPost(pid);
      } else {
        _fetchedPost = null;
        _isLoadingDoc = false;
        _isNotFound = false;
        _initPostState();
      }
    }
  }

  @override
  void dispose() {
    _postChanges?.cancel();
    _scrollTimer?.cancel();
    _slowSaveTimer?.cancel();
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToLatestComment() {
    _scrollTimer?.cancel();
    _scrollTimer = Timer(const Duration(milliseconds: 150), () {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _addComment() async {
    // 비로그인은 저장하지 않고 로그인 안내(#75)
    if (globalData.isGuest) {
      await promptLogin(context, message: '댓글을 남기려면 먼저 로그인해 주세요.');
      return;
    }
    if (_isSubmittingComment) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('댓글 내용을 입력해 주세요.')),
      );
      return;
    }

    setState(() {
      _isSubmittingComment = true;
    });

    final myNick = globalData.userNickname.value.isNotEmpty
        ? globalData.userNickname.value
        : '이웃';
    final myAvatar = globalData.userAvatar.value;
    final postId = _postId;

    final newComm = <String, dynamic>{
      'id': 'local_${DateTime.now().microsecondsSinceEpoch}',
      'author': myNick,
      'authorAvatar': myAvatar,
      'content': text,
      'time': '방금 전',
      'likes': 0,
      'isLiked': false,
      'likedUserIds': <String>[],
    };

    final debugWriter = widget.debugCommentWriter;
    if (debugWriter == null && (!_canUseFirestore || postId == null)) {
      setState(() => _isSubmittingComment = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('실제 게시글에서 댓글을 작성할 수 있어요.')),
      );
      return;
    }
    // #128 — 서버 저장 확인(await)을 기다리지 않고 바로 입력창을 비운다.
    // 저장이 실패하면 아래 catch 에서 쓰던 글자를 되돌려 놓는다.
    _commentController.clear();
    // #133 — 확인 전 댓글은 맨 아래에 붙으므로 바로 그쪽으로 내려간다.
    _scrollToLatestComment();
    // 연결이 끊기면 저장 확인이 오지 않는다(실패로도 끝나지 않는다). 그때는 상태를 알려 준다.
    _slowSaveTimer?.cancel();
    _slowSaveTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('연결이 느려서 아직 저장 중이에요. 앱을 닫으면 사라질 수 있어요.'),
        ),
      );
    });
    try {
      final String commentId;
      if (debugWriter != null) {
        commentId = await debugWriter(text);
      } else {
        final db = FirebaseFirestore.instance;
        final authorUid = FirebaseAuth.instance.currentUser?.uid;
        if (authorUid == null) throw StateError('로그인 후 댓글을 남겨주세요.');
        final postRef = db.collection('community_posts').doc(postId);
        final commentRef = postRef.collection('comments').doc();
        await commentRef.set({
          'authorId': authorUid,
          'author': myNick,
          'authorAvatar': myAvatar,
          'content': text,
          'time': '방금 전',
          'likes': 0,
          'likedUserIds': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        });
        commentId = commentRef.id;
      }

      _slowSaveTimer?.cancel();
      if (!mounted) return;
      newComm['id'] = commentId;
      // 입력창은 위에서 이미 비웠다. 여기서 다시 비우면 전송 중에 새로 친 글자가 지워진다.
      if (_commentController.text.isEmpty) FocusScope.of(context).unfocus();
      setState(() {
        if (!_comments.any((comment) => comment['id'] == commentId)) {
          _comments.add(newComm);
        }
        _syncPostComments();
      });
    } catch (e) {
      debugPrint('[CommunityPostDetailScreen] comment save error: $e');
      _slowSaveTimer?.cancel();
      if (!mounted) return;
      // 실패한 글은 되돌리고, 그 사이에 새로 친 글자가 있으면 뒤에 이어 붙인다.
      if (_postId == postId) {
        final typed = _commentController.text;
        final restored = typed.isEmpty ? text : '$text $typed';
        _commentController.value = TextEditingValue(
          text: restored,
          selection: TextSelection.collapsed(offset: restored.length),
        );
      }
      setState(() => _isSubmittingComment = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('댓글을 저장하지 못했어요. 입력한 내용은 남겨두었어요. 다시 시도해 주세요.'),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _isSubmittingComment = false;
    });

    _scrollToLatestComment();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('댓글이 등록됐어요.')),
    );
  }

  Future<void> _addCommentWithSticker(Map<String, dynamic> sticker) async {
    final stickerUrl = (sticker['imageUrl'] ?? '').toString();
    final title = (sticker['title'] ?? '움짤').toString();
    if (stickerUrl.isEmpty) return;

    final myNick = globalData.userNickname.value.isNotEmpty
        ? globalData.userNickname.value
        : '이웃';
    final myAvatar = globalData.userAvatar.value;
    final postId = _postId;

    final newComm = <String, dynamic>{
      'id': 'local_${DateTime.now().microsecondsSinceEpoch}',
      'author': myNick,
      'authorAvatar': myAvatar,
      'content': '$title 움짤',
      'imageUrl': stickerUrl,
      'time': '방금 전',
      'likes': 0,
      'isLiked': false,
      'likedUserIds': <String>[],
    };

    if (!_canUseFirestore || postId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('실제 게시글에서 댓글을 작성할 수 있어요.')));
      return;
    }

    try {
      final db = FirebaseFirestore.instance;
      final authorUid = FirebaseAuth.instance.currentUser?.uid;
      if (authorUid == null) throw StateError('로그인 후 댓글을 남겨주세요.');
      final postRef = db.collection('community_posts').doc(postId);
      final commentRef = postRef.collection('comments').doc();

      await commentRef.set({
        'authorId': authorUid,
        'author': myNick,
        'authorAvatar': myAvatar,
        'content': '$title 움짤',
        'imageUrl': stickerUrl,
        'time': '방금 전',
        'likes': 0,
        'likedUserIds': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      newComm['id'] = commentRef.id;
      setState(() {
        _comments.add(newComm);
        _syncPostComments();
      });

      Future.delayed(const Duration(milliseconds: 150), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('움짤 스티커 댓글이 등록됐어요!')),
      );
    } catch (e) {
      debugPrint('[CommunityPostDetailScreen] sticker comment error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('스티커 댓글을 저장하지 못했어요.')),
        );
      }
    }
  }

  Future<void> _toggleLike() async {
    // 비로그인은 저장하지 않고 로그인 안내(#75)
    if (globalData.isGuest) {
      await promptLogin(context, message: '좋아요를 누르려면 먼저 로그인해 주세요.');
      return;
    }
    if (_savingLike) return;
    if (widget.debugLikeWriter == null && !_canUseFirestore) return;
    _savingLike = true;
    final prevLiked = _isLiked;
    final prevCount = _likeCount;
    final prevLikedUsers = (_effectivePost['likedUserIds'] is List)
        ? (_effectivePost['likedUserIds'] as List)
            .map((e) => e.toString())
            .toList()
        : <String>[];

    final myUserId = (Firebase.apps.isNotEmpty
            ? FirebaseAuth.instance.currentUser?.uid
            : null) ??
        (globalData.activeUserId.isNotEmpty
            ? globalData.activeUserId
            : 'user_me');

    final nextLiked = !prevLiked;
    final nextCount =
        nextLiked ? (prevCount + 1) : (prevCount > 0 ? prevCount - 1 : 0);
    final nextLikedUsers = List<String>.from(prevLikedUsers);
    if (nextLiked) {
      if (!nextLikedUsers.contains(myUserId)) {
        nextLikedUsers.add(myUserId);
      }
    } else {
      nextLikedUsers.remove(myUserId);
      nextLikedUsers.remove('user_me_01');
    }

    setState(() {
      _isLiked = nextLiked;
      _likeCount = nextCount;
      _effectivePost['likedUserIds'] = nextLikedUsers;
      _effectivePost['likes'] = nextCount;
      _effectivePost['isLiked'] = nextLiked;
    });

    try {
      if (widget.debugLikeWriter != null) {
        await widget.debugLikeWriter!(nextLiked, nextCount, nextLikedUsers);
        return;
      }
      final postId = _postId;
      if (_canUseFirestore && postId != null) {
        final ids = await setCommunityLike(postId, nextLiked);
        if (mounted && _postId == postId) setState(() {
          _likeCount = ids.length;
          _effectivePost['likedUserIds'] = ids;
          _effectivePost['likes'] = ids.length;
        });
      }
    } catch (e) {
      debugPrint('[CommunityPostDetailScreen] toggleLike error: $e');
      if (!mounted) return;
      setState(() {
        _isLiked = prevLiked;
        _likeCount = prevCount;
        _effectivePost['likedUserIds'] = prevLikedUsers;
        _effectivePost['likes'] = prevCount;
        _effectivePost['isLiked'] = prevLiked;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('좋아요를 저장하지 못했어요')),
      );
    } finally {
      _savingLike = false;
    }
  }

  String _formatRelativeTime(dynamic timeVal) {
    final dt = parseFirestoreDateTime(timeVal);
    if (dt == null) return '';

    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.isNegative) return '방금 전';
    if (diff.inSeconds < 60) return '방금 전';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    if (diff.inDays < 7) return '${diff.inDays}일 전';
    return '${dt.month}월 ${dt.day}일';
  }

  List<Map<String, dynamic>> _resolveDisplayComments(
      AsyncSnapshot<QuerySnapshot>? commentSnap) {
    if (commentSnap != null &&
        commentSnap.hasData) {
      final authUid = FirebaseAuth.instance.currentUser?.uid;
      final activeUid = globalData.activeUserId;

      final docs = commentSnap.data!.docs.map((d) {
        final data =
            Map<String, dynamic>.from(d.data() as Map<String, dynamic>);
        data['id'] = d.id;
        final likedUsers = List<dynamic>.from(data['likedUserIds'] ?? []);
        final bool isLiked =
            (authUid != null && likedUsers.contains(authUid)) ||
                (activeUid.isNotEmpty && likedUsers.contains(activeUid));
        data['isLiked'] = isLiked;
        data['likes'] =
            likedUsers.isNotEmpty ? likedUsers.length : (data['likes'] ?? 0);
        data['time'] = isPendingComment(data)
            ? '보내는 중'
            : _formatRelativeTime(data['createdAt']);
        return data;
      }).toList();

      docs.sort(compareCommentsOldestFirst);

      final filteredDocs = docs.where((comment) {
        final author = (comment['author'] ?? '').toString();
        final authorUid = (comment['authorId'] ??
                comment['authorUid'] ??
                comment['userId'] ??
                comment['uid'] ??
                '')
            .toString();
        return !globalData.isTargetBlocked(uid: authorUid, nickname: author);
      }).toList();

      _syncPostComments(filteredDocs.length);
      return filteredDocs;
    }
    final filteredLocal = _comments.where((comment) {
      final author = (comment['author'] ?? '').toString();
      final authorUid = (comment['authorId'] ??
              comment['authorUid'] ??
              comment['userId'] ??
              comment['uid'] ??
              '')
          .toString();
      return !globalData.isTargetBlocked(uid: authorUid, nickname: author);
    }).toList();
    _syncPostComments(filteredLocal.length);
    return filteredLocal;
  }

  Widget _buildBodyContent(List<Map<String, dynamic>> displayComments) {
    final post = _effectivePost;
    final authorUid = (post['authorId'] ??
            post['authorUid'] ??
            post['userId'] ??
            post['uid'] ??
            '')
        .toString();
    final isAuthorMe = LiveProfile.isMine(authorUid) ||
        (post['author'] ?? '').toString() == globalData.userNickname.value;
    // 내 글이면 최신 닉네임으로 표시(프로필 바꾸면 과거 글에도 반영).
    final author = LiveProfile.name(authorUid, post['author'] ?? '동네주민');
    final effectiveAuthorAvatar =
        (isAuthorMe && globalData.userAvatar.value.isNotEmpty)
            ? globalData.userAvatar.value
            : ((post['authorAvatar'] != null &&
                    post['authorAvatar'].toString().isNotEmpty)
                ? post['authorAvatar'].toString()
                : '');
    final location = (post['location'] ?? '').toString().trim();
    final rawTime = (post['time'] ?? '').toString().trim();
    // 저장된 'time' 글자("방금 전")는 시간이 지나도 바뀌지 않으므로 작성 시각을 먼저 쓴다.
    final createdAtTime = _formatRelativeTime(post['createdAt']);
    final time = createdAtTime.isNotEmpty ? createdAtTime : rawTime;
    final metaLine =
        [location, time].where((v) => v.trim().isNotEmpty).join(' · ');
    final double? authorManner = OomuUiHelpers.parseMannerTemp(post);
    final tag = post['tag'];
    final title = (post['title'] ?? '').toString();
    final content = (post['content'] ?? '').toString();
    final image = post['image'];
    final postId = _postId;

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: OomuTokens.s24),
      children: [
        // Main Post Content Card
        Container(
          color: OomuTokens.surface,
          padding: const EdgeInsets.fromLTRB(
            OomuTokens.s20,
            OomuTokens.s16,
            OomuTokens.s20,
            OomuTokens.s20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Author Row
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => UserProfileScreen(
                            userId: (post['authorId'] ??
                                    post['authorUid'] ??
                                    post['userId'] ??
                                    '')
                                .toString(),
                            userName: author,
                            userAvatar: effectiveAuthorAvatar,
                            userLocation: location,
                            userManner: authorManner,
                          ),
                        ),
                      );
                    },
                    // 보이는 크기(40)는 그대로, 터치 영역만 44×44 로
                    child: SizedBox(
                      width: _kMinTap,
                      height: _kMinTap,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: OomuAvatar(
                          imageUrl: effectiveAuthorAvatar,
                          name: author,
                          radius: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: OomuTokens.s8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => UserProfileScreen(
                                        userId: (post['authorId'] ??
                                                post['authorUid'] ??
                                                post['userId'] ??
                                                '')
                                            .toString(),
                                        userName: author,
                                        userAvatar:
                                            post['authorAvatar']?.toString(),
                                        userLocation: location,
                                        userManner: authorManner,
                                      ),
                                    ),
                                  );
                                },
                                child: Text(
                                  author,
                                  style: const TextStyle(
                                    fontSize: OomuTokens.fs14,
                                    fontWeight: OomuTokens.w700,
                                    color: OomuTokens.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            if (authorManner != null) ...[
                              const SizedBox(width: OomuTokens.s8),
                              OomuTag(
                                label: OomuUiHelpers.formatMannerTemp(
                                    authorManner),
                              ),
                            ],
                          ],
                        ),
                        if (metaLine.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            metaLine,
                            style: const TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (tag != null && tag.toString().trim().isNotEmpty)
                    OomuTag(
                      label: '#$tag',
                    ),
                ],
              ),

              const SizedBox(height: OomuTokens.s16),

              // Title
              if (title.isNotEmpty) ...[
                BalancedHeading(
                  OomuUiHelpers.formatTitle(title, fallback: ''),
                  style: const TextStyle(
                    fontSize: OomuTokens.fs18,
                    fontWeight: OomuTokens.w700,
                    color: OomuTokens.textPrimary,
                    height: 1.35,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: OomuTokens.s12),
              ],

              // Body Text
              // 어절 중간 줄바꿈 방지("계/실까요"), 원문은 그대로
              KeepAllText(
                content,
                style: const TextStyle(
                  fontSize: OomuTokens.fs14,
                  fontWeight: OomuTokens.w400,
                  height: 1.65,
                  color: OomuTokens.textBody,
                  letterSpacing: -0.15,
                ),
              ),

              // Attached Photo
              if (image != null && image.toString().trim().isNotEmpty) ...[
                const SizedBox(height: OomuTokens.s16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(OomuTokens.r16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: SizedBox(
                      width: double.infinity,
                      child: appNetImage(
                        image.toString().trim(),
                        fit: BoxFit.cover,
                        fallback: '',
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: OomuTokens.s16),

              // Interaction Row
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: OomuTokens.s12,
                      runSpacing: 4,
                      children: [
                        Tooltip(
                          message: '게시글 좋아요',
                          child: BouncyTap(
                            scaleDown: 0.90,
                            onHaptic: OomuHaptics.light,
                            onTap: _toggleLike,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OomuTokens.s12,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _isLiked
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      size: 19,
                                      color: _isLiked
                                          ? OomuTokens.coral
                                          : OomuTokens.textSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '좋아요 $_likeCount',
                                      style: TextStyle(
                                        fontSize: OomuTokens.fs12,
                                        fontWeight: OomuTokens.w700,
                                        color: _isLiked
                                            ? OomuTokens.coral
                                            : OomuTokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 18,
                                color: OomuTokens.textSecondary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '댓글 ${displayComments.length}',
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: OomuTokens.w700,
                                  color: OomuTokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '게시글 공유',
                    style: _kIconBtnStyle,
                    icon: const Icon(
                      Icons.share_outlined,
                      size: 19,
                      color: OomuTokens.textSecondary,
                    ),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('게시글 링크가 클립보드에 복사됐어요!'),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: OomuTokens.s8),

        // Comments Header (정돈된 '댓글 N' 단일 표기)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OomuTokens.s20,
            OomuTokens.s16,
            OomuTokens.s20,
            OomuTokens.s12,
          ),
          child: Text(
            '댓글 ${displayComments.length}',
            style: const TextStyle(
              fontSize: OomuTokens.fs14,
              fontWeight: OomuTokens.w700,
              color: OomuTokens.textPrimary,
            ),
          ),
        ),

        // Comments Empty State or List
        if (displayComments.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(
              horizontal: OomuTokens.s20,
              vertical: OomuTokens.s16,
            ),
            child: OomuEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: '첫 댓글을 남겨보세요',
              subtitle: '동네 이웃과 대화를 시작해 보세요',
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: displayComments.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: OomuTokens.border),
            itemBuilder: (context, index) {
              final comm = displayComments[index];
              final commId = comm['id']?.toString();
              // 누른 직후에는 서버 값이 오기 전에도 바로 보여준다(#77)
              final commView = commId == null
                  ? LikeState(
                      comm['isLiked'] == true,
                      (comm['likes'] is num)
                          ? (comm['likes'] as num).toInt()
                          : 0)
                  : _commentLikeGuard.resolve(
                      commId,
                      liked: comm['isLiked'] == true,
                      count: (comm['likes'] is num)
                          ? (comm['likes'] as num).toInt()
                          : 0,
                    );
              final isCommLiked = commView.liked;
              final commLikes = commView.count;

              final commUid = (comm['authorId'] ??
                      comm['authorUid'] ??
                      comm['userId'] ??
                      comm['uid'] ??
                      '')
                  .toString();
              final isCommMe = LiveProfile.isMine(commUid) ||
                  (comm['author'] ?? '').toString() ==
                      globalData.userNickname.value;
              // 내 댓글이면 최신 닉네임으로 표시(프로필 바꾸면 과거 댓글에도 반영).
              final commAuthor =
                  LiveProfile.name(commUid, comm['author'] ?? '이웃');
              final effectiveCommAvatar =
                  (isCommMe && globalData.userAvatar.value.isNotEmpty)
                      ? globalData.userAvatar.value
                      : ((comm['authorAvatar'] != null &&
                              comm['authorAvatar'].toString().isNotEmpty)
                          ? comm['authorAvatar'].toString()
                          : '');

              return Container(
                color: OomuTokens.surface,
                padding: const EdgeInsets.symmetric(
                  horizontal: OomuTokens.s20,
                  vertical: OomuTokens.s12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => UserProfileScreen(
                              userId: (comm['authorId'] ??
                                      comm['authorUid'] ??
                                      comm['userId'] ??
                                      '')
                                  .toString(),
                              userName: commAuthor,
                              userAvatar: effectiveCommAvatar,
                            ),
                          ),
                        );
                      },
                      // 보이는 크기(32)는 그대로, 터치 영역만 44×44 로
                      child: SizedBox(
                        width: _kMinTap,
                        height: _kMinTap,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: OomuAvatar(
                            imageUrl: effectiveCommAvatar,
                            name: commAuthor,
                            radius: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OomuTokens.s4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: GestureDetector(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => UserProfileScreen(
                                          userId: (comm['authorId'] ??
                                                  comm['authorUid'] ??
                                                  comm['userId'] ??
                                                  '')
                                              .toString(),
                                          userName: (comm['author'] ?? '이웃')
                                              .toString(),
                                          userAvatar:
                                              comm['authorAvatar']?.toString(),
                                        ),
                                      ),
                                    );
                                  },
                                  child: Text(
                                    (comm['author'] ?? '이웃').toString(),
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs12,
                                      fontWeight: OomuTokens.w700,
                                      color: OomuTokens.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: OomuTokens.s4),
                              Text(
                                (comm['time'] ?? '방금').toString(),
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  color: OomuTokens.textSecondary,
                                ),
                              ),
                              if ((comm['authorId']?.toString() ==
                                          globalData.activeUserId &&
                                      globalData.activeUserId.isNotEmpty) ||
                                  (comm['author']?.toString() ==
                                          globalData.userNickname.value &&
                                      globalData
                                          .userNickname.value.isNotEmpty)) ...[
                                const Spacer(),
                                GestureDetector(
                                  onTap: () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    final confirm = await OomuSheet.confirm(
                                      context,
                                      title: '댓글을 삭제할까요?',
                                      message: '삭제한 댓글은 되돌릴 수 없어요.',
                                    );
                                    if (confirm == true && mounted) {
                                      final cId = comm['id']?.toString();
                                      if (_canUseFirestore &&
                                          cId != null &&
                                          !cId.startsWith('local_') &&
                                          postId != null) {
                                        try {
                                          await FirebaseFirestore.instance
                                              .collection('community_posts')
                                              .doc(postId)
                                              .collection('comments')
                                              .doc(cId)
                                              .delete();
                                        } catch (e) {
                                          debugPrint(
                                              '[CommunityPostDetailScreen] comment delete error: $e');
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              content: Text('댓글을 삭제하지 못했어요.'),
                                            ),
                                          );
                                          return;
                                        }
                                      }
                                      setState(() {
                                        _comments.removeWhere(
                                            (item) => item['id'] == cId);
                                        _syncPostComments();
                                      });
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text('댓글이 삭제됐어요.'),
                                        ),
                                      );
                                    }
                                  },
                                  child: const Padding(
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 4),
                                    child: Icon(
                                      Icons.close,
                                      size: 14,
                                      color: OomuTokens.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          KeepAllText(
                            (comm['content'] ?? comm['text'] ?? '').toString(),
                            style: const TextStyle(
                              fontSize: OomuTokens.fs14,
                              height: 1.45,
                              color: OomuTokens.textPrimary,
                            ),
                          ),
                          if ((comm['imageUrl'] ?? comm['stickerUrl']) !=
                                  null &&
                              (comm['imageUrl'] ?? comm['stickerUrl'])
                                  .toString()
                                  .isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r12),
                              child: Container(
                                color: OomuTokens.surfaceMuted,
                                padding: const EdgeInsets.all(4),
                                child: appNetImage(
                                  (comm['imageUrl'] ?? comm['stickerUrl'])
                                      .toString(),
                                  width: 130,
                                  height: 130,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Comment like button
                    Tooltip(
                      message: '댓글 좋아요',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        onTap: () async {
                          // 비로그인은 저장하지 않고 로그인 안내(#75)
                          if (globalData.isGuest) {
                            await promptLogin(context,
                                message: '좋아요를 누르려면 먼저 로그인해 주세요.');
                            return;
                          }
                          if (!_canUseFirestore || commId == null || postId == null) return;
                          // 저장 중에 또 누르면 무시(연타해도 한 번만), 누르면 바로 반응(#77)
                          final next = _commentLikeGuard.begin(commId,
                              liked: isCommLiked, count: commLikes);
                          if (next == null) return;
                          setState(() {});
                          try {
                            final ids = await setCommunityLike(postId, next.liked, commentId: commId);
                            _commentLikeGuard.succeed(commId, count: ids.length);
                          } catch (e) {
                            debugPrint('[CommunityPostDetailScreen] comment like error: $e');
                            _commentLikeGuard.fail(commId);
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('댓글 좋아요를 저장하지 못했어요.')));
                          }
                          if (mounted) setState(() {});
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isCommLiked
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                size: 17,
                                color: isCommLiked
                                    ? OomuTokens.coral
                                    : OomuTokens.textSecondary,
                              ),
                              if (commLikes > 0) ...[
                                const SizedBox(height: 2),
                                Text(
                                  '$commLikes',
                                  style: const TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    fontWeight: OomuTokens.w600,
                                    color: OomuTokens.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingDoc) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            tooltip: '뒤로가기',
            style: _kIconBtnStyle,
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: OomuTokens.textPrimary, size: 20),
            onPressed: () => oomuBack(context, homeTab: 1),
          ),
          title: const Text('동네 이야기',
              style: TextStyle(
                  color: OomuTokens.textPrimary,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.bold)),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: OomuTokens.coral),
        ),
      );
    }

    if (_isNotFound) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            tooltip: '뒤로가기',
            style: _kIconBtnStyle,
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: OomuTokens.textPrimary, size: 20),
            onPressed: () => oomuBack(context, homeTab: 1),
          ),
          title: const Text('동네 이야기',
              style: TextStyle(
                  color: OomuTokens.textPrimary,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.bold)),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.article_outlined,
                  size: 64,
                  color: OomuTokens.textSecondary.withValues(alpha: 0.5)),
              const SizedBox(height: 16),
              const Text(
                '게시글을 찾을 수 없어요',
                style: TextStyle(
                    fontSize: OomuTokens.fs16,
                    fontWeight: FontWeight.bold,
                    color: OomuTokens.textPrimary),
              ),
              const SizedBox(height: 8),
              const Text(
                '삭제되었거나 존재하지 않는 게시글입니다.',
                style: TextStyle(fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final post = _effectivePost;
    final author = (post['author'] ?? '동네주민').toString();
    final authorUid = (post['authorId'] ??
            post['authorUid'] ??
            post['userId'] ??
            post['uid'] ??
            '')
        .toString();
    if (globalData.isTargetBlocked(uid: authorUid, nickname: author)) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            tooltip: '뒤로가기',
            style: _kIconBtnStyle,
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: OomuTokens.textPrimary, size: 20),
            onPressed: () => oomuBack(context, homeTab: 1),
          ),
          title: const Text('동네 이야기',
              style: TextStyle(
                  color: OomuTokens.textPrimary,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.bold)),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.block_rounded,
                  size: 64, color: Colors.redAccent.withValues(alpha: 0.7)),
              const SizedBox(height: 16),
              const Text(
                '차단된 사용자의 게시글입니다.',
                style: TextStyle(
                    fontSize: OomuTokens.fs16,
                    fontWeight: FontWeight.bold,
                    color: OomuTokens.textPrimary),
              ),
              const SizedBox(height: 8),
              const Text(
                '차단 관리 메뉴에서 언제든지 차단을 해제할 수 있습니다.',
                style: TextStyle(fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final category = (post['category'] ?? '동네 토크').toString();
    final title = (post['title'] ?? '').toString();
    final postId = _postId;

    return Scaffold(
      backgroundColor: OomuTokens.background,
      appBar: AppBar(
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: '뒤로가기',
          style: _kIconBtnStyle,
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: OomuTokens.textPrimary,
            size: 20,
          ),
          onPressed: () => oomuBack(context, homeTab: 1),
        ),
        title: Text(
          category,
          style: const TextStyle(
            color: OomuTokens.textPrimary,
            fontSize: OomuTokens.fs16,
            fontWeight: OomuTokens.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '게시글 더보기',
            style: _kIconBtnStyle,
            icon: const Icon(
              Icons.more_vert,
              color: OomuTokens.textPrimary,
            ),
            onPressed: () {
              final myUid = globalData.activeUserId;
              final myNick = globalData.userNickname.value;
              final postAuthor = (post['author'] ?? '').toString();
              final postAuthorId = (post['authorId'] ?? '').toString();
              final isMyPost = (myUid.isNotEmpty && postAuthorId == myUid) ||
                  (myNick.isNotEmpty && postAuthor == myNick);

              if (isMyPost) {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (bCtx) => Container(
                    decoration: const BoxDecoration(
                      color: OomuTokens.surface,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(OomuTokens.r24),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: OomuTokens.s20,
                      horizontal: OomuTokens.s16,
                    ),
                    child: SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: OomuTokens.border,
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r8),
                            ),
                          ),
                          const SizedBox(height: OomuTokens.s16),
                          ListTile(
                            // 내 글은 상세에서도 바로 고칠 수 있게 한다(#41).
                            // 저장은 기존 글쓰기 화면이 그대로 한다.
                            key: const ValueKey('post_detail_edit'),
                            leading: const Icon(
                              Icons.edit_outlined,
                              color: OomuTokens.textPrimary,
                              size: 22,
                            ),
                            title: const Text(
                              '수정하기',
                              style: TextStyle(
                                color: OomuTokens.textPrimary,
                                fontSize: OomuTokens.fs15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onTap: () async {
                              Navigator.pop(bCtx);
                              await _openEditPost();
                            },
                          ),
                          ListTile(
                            // 목록 화면 '내 게시글 관리' 시트와 같은 모양(아이콘 + 빨간 글자)
                            leading: const Icon(
                              Icons.delete_outline,
                              color: OomuTokens.error,
                              size: 22,
                            ),
                            title: const Text(
                              '삭제하기',
                              style: TextStyle(
                                color: OomuTokens.error,
                                fontSize: OomuTokens.fs15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onTap: () async {
                              final navigator = Navigator.of(context);
                              final messenger = ScaffoldMessenger.of(context);
                              Navigator.pop(bCtx);
                              final confirm = await OomuSheet.confirm(
                                context,
                                title: '게시글을 삭제할까요?',
                                message: '삭제한 글과 댓글은 되돌릴 수 없어요.',
                              );
                              if (confirm == true && mounted) {
                                if (_canUseFirestore && postId != null) {
                                  try {
                                    await FirebaseFirestore.instance
                                        .collection('community_posts')
                                        .doc(postId)
                                        .delete();
                                    // 글에 붙은 내 사진도 Cloudflare 에서 지운다(남의 사진은 서버가 거절)
                                    unawaited(r2Storage.deleteOwnPhoto(
                                        (_effectivePost['image'] ?? '').toString()));
                                    try {
                                      final authorUid =
                                          (_effectivePost['authorId'] ??
                                                  globalData.activeUserId)
                                              .toString();
                                      if (authorUid.isNotEmpty &&
                                          authorUid != 'guest') {
                                        final uRef = FirebaseFirestore.instance
                                            .collection('users')
                                            .doc(authorUid);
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
                                          '[CommunityPostDetailScreen] myPostsCount decrement error: $cntErr');
                                    }
                                  } catch (e) {
                                    debugPrint(
                                        '[CommunityPostDetailScreen] post delete error: $e');
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text('게시글을 삭제하지 못했어요.'),
                                      ),
                                    );
                                    return;
                                  }
                                }
                                navigator.pop({'deleted': true, 'id': postId});
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('글을 삭제했어요.'),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              } else {
                UgcActionSheets.showContentOptions(
                  context: context,
                  contentType: '게시글',
                  contentId: (post['id'] ?? title).toString(),
                  author: author,
                  authorId: authorUid.isNotEmpty ? authorUid : null,
                  onContentHidden: () => oomuBack(context, homeTab: 1),
                );
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: (_canUseFirestore && postId != null)
                ? StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('community_posts')
                        .doc(postId)
                        .collection('comments')
                        .snapshots(),
                    builder: (context, commentSnap) {
                      final displayComments =
                          _resolveDisplayComments(commentSnap);
                      return _buildBodyContent(displayComments);
                    },
                  )
                : _buildBodyContent(_resolveDisplayComments(null)),
          ),

          // Comment Input Field at Bottom (전송 버튼 48x48dp 터치 영역 보장)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OomuTokens.s16,
              vertical: OomuTokens.s8,
            ),
            decoration: const BoxDecoration(
              color: OomuTokens.surface,
              border: Border(
                top: BorderSide(color: OomuTokens.border),
              ),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(
                        horizontal: OomuTokens.s12,
                      ),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: Center(
                        child: TextField(
                          controller: _commentController,
                          style: const TextStyle(
                            fontSize: OomuTokens.fs14,
                            color: OomuTokens.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            hintText: '이웃들과 나눌 따뜻한 댓글을 입력하세요...',
                            hintStyle: TextStyle(
                              color: OomuTokens.textMuted,
                              fontSize: OomuTokens.fs14,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onSubmitted: (_) => _addComment(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: OomuTokens.s8),
                  Tooltip(
                    message: '인기 움짤 스티커 첨부',
                    child: BouncyTap(
                      scaleDown: 0.88,
                      onHaptic: OomuHaptics.light,
                      onTap: () {
                        if (globalData.isGuest) {
                          unawaited(promptLogin(context,
                              message: '댓글을 남기려면 먼저 로그인해 주세요.'));
                          return;
                        }
                        ChatModals.showStickerPicker(context,
                            onCreated: (sticker) {
                          _addCommentWithSticker(sticker);
                        });
                      },
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: OomuTokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(OomuTokens.r12),
                          border: Border.all(color: OomuTokens.border),
                        ),
                        child: const Center(
                          // 반짝이(AI티) 대신 움짤 버튼 의미 그대로의 GIF 아이콘, 중립색
                          child: Icon(
                            Icons.gif_box_outlined,
                            color: OomuTokens.textSecondary,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: OomuTokens.s8),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _commentController,
                    builder: (context, val, _) {
                      final hasText = val.text.trim().isNotEmpty;
                      return Tooltip(
                        message: '댓글 전송',
                        child: BouncyTap(
                          scaleDown: 0.88,
                          onHaptic: OomuHaptics.medium,
                          onTap: _isSubmittingComment ? null : _addComment,
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: hasText
                                    ? OomuTokens.coral
                                    : OomuTokens.coral.withValues(alpha: 0.4),
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r12),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.send_rounded,
                                  color: OomuTokens.surface,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
