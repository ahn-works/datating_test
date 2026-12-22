import 'firestore_time.dart';

/// 방금 보낸 댓글은 서버 시각이 확정되기 전까지 createdAt 칸이 null 이다.
/// (createdAt 칸 자체가 없는 옛 댓글과는 다르다.)
bool isPendingComment(Map<String, dynamic> comment) =>
    comment.containsKey('createdAt') && comment['createdAt'] == null;

/// 댓글은 오래된 것부터, 저장 확인 전 댓글은 맨 아래(#133).
int compareCommentsOldestFirst(
    Map<String, dynamic> a, Map<String, dynamic> b) {
  final pendingA = isPendingComment(a);
  if (pendingA != isPendingComment(b)) return pendingA ? 1 : -1;
  return compareFirestoreTimes(a['createdAt'], b['createdAt'],
      descending: false);
}
