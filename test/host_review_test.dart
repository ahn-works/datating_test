import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/host_review.dart';

void main() {
  test('문서 ID 는 작성자uid_meetupId (규칙과 같은 모양)', () {
    expect(hostReviewDocId('bob', 'm1'), 'bob_m1');
  });

  test('규칙이 허용하는 필드만 담는다', () {
    final data = buildHostReviewData(
        reviewerUid: 'bob', meetupId: 'm1', stars: 5, text: ' 좋았어요 ');
    expect(data.keys.toSet(),
        {'reviewerUid', 'meetupId', 'stars', 'text', 'createdAt'});
    expect(data['text'], '좋았어요');
    expect(data['createdAt'], isA<FieldValue>());
  });

  test('별점은 1~5, 글은 200자까지로 맞춘다', () {
    expect(
        buildHostReviewData(
            reviewerUid: 'b', meetupId: 'm', stars: 0, text: 'a')['stars'],
        1);
    expect(
        buildHostReviewData(
            reviewerUid: 'b', meetupId: 'm', stars: 9, text: 'a')['stars'],
        5);
    final long = buildHostReviewData(
        reviewerUid: 'b', meetupId: 'm', stars: 3, text: 'ㅇ' * 250);
    expect((long['text'] as String).length, hostReviewMaxTextLength);
  });

  test('모임장 본인·빈 글·빈 ID 는 저장하지 않고 실패로 돌려준다', () async {
    for (final args in [
      ['a', 'a', 'm', '좋아요'],
      ['a', 'b', '', '좋아요'],
      ['', 'b', 'm', '좋아요'],
      ['a', 'b', 'm', '   '],
    ]) {
      expect(
          await saveHostReview(
              hostUid: args[0],
              reviewerUid: args[1],
              meetupId: args[2],
              stars: 5,
              text: args[3]),
          HostReviewResult.failed);
    }
  });
}
