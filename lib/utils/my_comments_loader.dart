import 'package:flutter/foundation.dart';

import 'firestore_time.dart';

/// #246 — 마이페이지 '내가 쓴 글·댓글'.
///
/// 앱은 댓글을 글 문서가 아니라 `community_posts/{글}/comments/{댓글}` 하위 컬렉션에 쓴다.
/// 글 문서의 `comments` 는 숫자(개수)라서, 목록으로 읽으면 항상 비어 보였다.
/// 여기서는 글마다 하위 컬렉션에서 내 댓글만 가져와 모은다. 가져오는 일은 [loadMine] 으로
/// 넘겨받아 Firestore 없이도 시험할 수 있다.

/// 작성자가 나인지 가린다.
/// authorId 가 있으면 uid 로만 가린다(같은 닉네임을 쓰는 남의 글이 섞이지 않게).
/// authorId 가 없는 옛 글만 닉네임으로 가린다.
bool isMyAuthor({
  required String authorId,
  required String author,
  required Set<String> uids,
  required Set<String> nicks,
}) {
  if (authorId.isNotEmpty) return uids.contains(authorId);
  return author.isNotEmpty && nicks.contains(author);
}

/// 글 하나의 하위 컬렉션에서 [uids] 가 쓴 댓글을 가져오는 함수.
typedef LoadMyCommentsOfPost = Future<List<Map<String, dynamic>>> Function(
    String postId, List<String> uids);

class MyCommentsResult {
  const MyCommentsResult({
    required this.comments,
    required this.failedPosts,
    required this.truncated,
  });

  /// 최신순. 각 항목은 댓글 문서 + `post`(원글 맵) + `postTitle`.
  final List<Map<String, dynamic>> comments;

  /// 조회에 실패한 글 수(0 이면 전부 성공).
  final int failedPosts;

  /// 글이 너무 많아 최근 글만 조회했으면 true.
  final bool truncated;
}

/// 글 목록의 조회 대상이 바뀌었는지 판단하기 위한 값(글 id 들을 이어 붙인다).
String postsSignature(List<Map<String, dynamic>> posts) =>
    posts.map((p) => (p['id'] ?? '').toString()).join(',');

/// 최근 글 [maxPosts] 개의 하위 컬렉션에서 내 댓글을 모은다.
/// [batchSize] 개씩 동시에 조회한다. 한 글이 실패해도 나머지는 계속하고 실패 수를 센다.
Future<MyCommentsResult> collectMyComments({
  required List<Map<String, dynamic>> posts,
  required Set<String> uids,
  required LoadMyCommentsOfPost loadMine,
  int maxPosts = 100,
  int batchSize = 10,
}) async {
  if (uids.isEmpty || posts.isEmpty) {
    return const MyCommentsResult(
        comments: [], failedPosts: 0, truncated: false);
  }

  // 최근 글부터(작성 시각이 없는 글은 맨 뒤). 같은 시각이면 원래 순서를 지킨다.
  final indexed = <MapEntry<int, Map<String, dynamic>>>[
    for (var i = 0; i < posts.length; i++) MapEntry(i, posts[i]),
  ]..sort((a, b) {
      final byTime = parseFirestoreEpochMillis(b.value['createdAt'])
          .compareTo(parseFirestoreEpochMillis(a.value['createdAt']));
      return byTime != 0 ? byTime : a.key.compareTo(b.key);
    });
  final truncated = indexed.length > maxPosts;
  final targets = indexed.take(maxPosts).map((e) => e.value).toList();

  final uidList = uids.toList();
  final collected = <Map<String, dynamic>>[];
  final seen = <String>{};
  var failed = 0;

  for (var start = 0; start < targets.length; start += batchSize) {
    final batch = targets.skip(start).take(batchSize).toList();
    final results = await Future.wait(batch.map((post) async {
      final postId = (post['id'] ?? '').toString();
      if (postId.isEmpty) return const _PostOutcome(null, failed: false);
      try {
        return _PostOutcome(await loadMine(postId, uidList), failed: false);
      } catch (e) {
        debugPrint('[MyComments] 글 $postId 댓글 조회 실패: $e');
        return const _PostOutcome(null, failed: true);
      }
    }));
    for (var i = 0; i < batch.length; i++) {
      final outcome = results[i];
      if (outcome.failed) {
        failed++;
        continue;
      }
      final list = outcome.comments;
      if (list == null) continue;
      final post = batch[i];
      final postId = (post['id'] ?? '').toString();
      for (final c in list) {
        final authorId = (c['authorId'] ?? '').toString();
        if (!uids.contains(authorId)) continue; // 남의 댓글이 섞여 와도 거른다
        if (c['id'] != null && !seen.add('$postId/${c['id']}')) continue;
        collected.add({
          ...c,
          'post': post,
          'postTitle': post['title'] ?? '동네 커뮤니티 글',
        });
      }
    }
  }

  collected.sort((a, b) => parseFirestoreEpochMillis(b['createdAt'])
      .compareTo(parseFirestoreEpochMillis(a['createdAt'])));

  return MyCommentsResult(
    comments: collected,
    failedPosts: failed,
    truncated: truncated,
  );
}

class _PostOutcome {
  const _PostOutcome(this.comments, {required this.failed});
  final List<Map<String, dynamic>>? comments;
  final bool failed;
}
