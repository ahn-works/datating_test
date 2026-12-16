import 'package:cloud_firestore/cloud_firestore.dart';

/// 모임장 후기 저장 (users/{모임장uid}/reviews/{작성자uid}_{meetupId}).
/// 규칙(firestore.rules)이 문서 ID·필드·별점·글자 수를 다시 검사한다.
/// 한 사람이 한 모임에 후기 1개만 남길 수 있다(수정 불가).
const int hostReviewMaxTextLength = 200;

enum HostReviewResult { saved, alreadyReviewed, failed }

String hostReviewDocId(String reviewerUid, String meetupId) =>
    '${reviewerUid}_$meetupId';

/// 규칙이 허용하는 모양으로 후기 문서를 만든다. 별점은 1~5로 맞추고
/// 글은 앞뒤 공백을 지운 뒤 [hostReviewMaxTextLength]자까지만 남긴다.
Map<String, dynamic> buildHostReviewData({
  required String reviewerUid,
  required String meetupId,
  required int stars,
  required String text,
}) {
  final trimmed = text.trim();
  final limited = trimmed.length > hostReviewMaxTextLength
      ? trimmed.substring(0, hostReviewMaxTextLength)
      : trimmed;
  return {
    'reviewerUid': reviewerUid,
    'meetupId': meetupId,
    'stars': stars.clamp(1, 5),
    'text': limited,
    'createdAt': FieldValue.serverTimestamp(),
  };
}

Future<HostReviewResult> saveHostReview({
  FirebaseFirestore? db,
  required String hostUid,
  required String reviewerUid,
  required String meetupId,
  required int stars,
  required String text,
}) async {
  if (hostUid.isEmpty ||
      reviewerUid.isEmpty ||
      meetupId.isEmpty ||
      hostUid == reviewerUid ||
      text.trim().isEmpty) {
    return HostReviewResult.failed;
  }
  final ref = (db ?? FirebaseFirestore.instance)
      .collection('users')
      .doc(hostUid)
      .collection('reviews')
      .doc(hostReviewDocId(reviewerUid, meetupId));
  try {
    if ((await ref.get()).exists) return HostReviewResult.alreadyReviewed;
    await ref.set(buildHostReviewData(
      reviewerUid: reviewerUid,
      meetupId: meetupId,
      stars: stars,
      text: text,
    ));
    return HostReviewResult.saved;
  } catch (_) {
    return HostReviewResult.failed;
  }
}
