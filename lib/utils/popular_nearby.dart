import 'firestore_time.dart';
import 'meetup_member_helper.dart';
import 'meetup_schedule.dart';
import 'oomu_ui_helpers.dart';

/// 발견 탭 '우리 동네 지금 인기'(#195)의 순위 규칙. 화면과 따로 시험한다.
///
/// - 모임: 호스트 말고 참여한 사람 1명당 2점
/// - 글: 하트 1점, 댓글 1점
/// - 반응이 0점이면 '인기'로 치지 않는다(지어낸 인기를 만들지 않는다).
/// - 봇(예시) 모임은 뺀다. 데이터는 그대로 둔다.

/// 이보다 적으면 칸을 숨긴다.
const int kPopularMinItems = 3;

/// 글은 이 기간 안에 쓴 것만 '지금'으로 본다.
const Duration kPopularPostWindow = Duration(days: 30);

class PopularItem {
  final bool isMeetup;
  final Map<String, dynamic> data;
  final String title;

  /// 제목 아래 한 줄. 예: '글 · 하트 8 · 댓글 6'
  final String detail;
  final int score;

  const PopularItem({
    required this.isMeetup,
    required this.data,
    required this.title,
    required this.detail,
    required this.score,
  });
}

String _text(dynamic value) => (value ?? '').toString().trim();

int _count(dynamic value) => int.tryParse(_text(value)) ?? 0;

/// 홈의 '우리 동네 모임'과 같은 규칙으로 시험용 제목을 뺀다.
bool _isTestTitle(String title) =>
    title.contains('[QA테스트]') ||
    title.contains('테스트 모임') ||
    title.contains('[테스트]') ||
    title.contains('(테스트)');

PopularItem? _meetupItem(
  Map<String, dynamic> m,
  String location,
  bool Function(String uid, String nickname) isBlocked,
  DateTime? now,
) {
  final rawTitle = _text(m['title']);
  if (_text(m['id']).isEmpty || rawTitle.isEmpty || _isTestTitle(rawTitle)) {
    return null;
  }
  final hostUid = _text(m['hostUid'] ?? m['userId'] ?? m['creatorId']);
  if (isBlocked(hostUid, _text(m['host']))) return null;
  // 봇(예시) 모임은 '인기'로 치지 않는다(대표님 12/28 선택).
  if (m['isBot'] == true ||
      hostUid.startsWith('bot_') ||
      hostUid.startsWith('seed_')) {
    return null;
  }
  if (!OomuUiHelpers.matchesMeetupRegion(location, m)) return null;
  if (MeetupSchedule.isPast(m, now: now)) return null;

  final attendance = MeetupMemberHelper.parseAttendance(m);
  final score = (attendance - 1) * 2;
  if (score <= 0) return null;

  final date = _text(m['date']);
  return PopularItem(
    isMeetup: true,
    data: m,
    title: OomuUiHelpers.formatTitle(rawTitle),
    detail: ['모임', '참여 $attendance명', if (date.isNotEmpty) date].join(' · '),
    score: score,
  );
}

PopularItem? _postItem(
  Map<String, dynamic> p,
  String location,
  bool Function(String uid, String nickname) isBlocked,
  Set<String> hiddenPostIds,
  DateTime now,
) {
  final id = _text(p['id']);
  final title = _text(p['title']).isNotEmpty
      ? _text(p['title'])
      : _text(p['content']).split('\n').first;
  if (id.isEmpty || title.isEmpty || _isTestTitle(title)) return null;
  if (hiddenPostIds.contains(id)) return null;
  final authorUid =
      _text(p['authorId'] ?? p['authorUid'] ?? p['userId'] ?? p['uid']);
  if (isBlocked(authorUid, _text(p['author']))) return null;
  if (!OomuUiHelpers.matchesRegionFilter(location, _text(p['location']))) {
    return null;
  }
  final createdAt = parseFirestoreDateTime(p['createdAt']);
  if (createdAt != null && now.difference(createdAt) > kPopularPostWindow) {
    return null;
  }

  final likedUsers = p['likedUserIds'];
  final likes = likedUsers is List && likedUsers.isNotEmpty
      ? likedUsers.length
      : _count(p['likes']);
  final comments = _count(p['comments']);
  final score = likes + comments;
  if (score <= 0) return null;

  return PopularItem(
    isMeetup: false,
    data: p,
    title: title,
    detail: [
      '글',
      if (likes > 0) '하트 $likes',
      if (comments > 0) '댓글 $comments',
    ].join(' · '),
    score: score,
  );
}

/// 내 동네의 모임과 글을 섞어 점수가 높은 순(같으면 새것 먼저)으로 돌려준다.
List<PopularItem> rankPopularNearby({
  required Iterable<Map<String, dynamic>> meetups,
  required Iterable<Map<String, dynamic>> posts,
  required String location,
  required bool Function(String uid, String nickname) isBlocked,
  Set<String> hiddenPostIds = const {},
  DateTime? now,
  int limit = 10,
}) {
  final items = <PopularItem>[
    for (final m in meetups)
      if (_meetupItem(m, location, isBlocked, now) case final item?) item,
    for (final p in posts)
      if (_postItem(p, location, isBlocked, hiddenPostIds, now ?? DateTime.now())
          case final item?)
        item,
  ];
  items.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return compareFirestoreTimes(a.data['createdAt'], b.data['createdAt']);
  });
  return items.take(limit).toList();
}
