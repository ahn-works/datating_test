import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/community_post_edit.dart';

// #93: 내 글 수정 저장이 그 사이 다른 사람이 누른 좋아요·댓글 수를 옛 값으로 덮어쓰면 안 된다.
void main() {
  final stale = <String, dynamic>{
    'id': 'p1',
    'authorId': 'u1',
    'author': '이웃',
    'title': '옛 제목',
    'content': '옛 본문',
    'category': '동네 토크',
    'tag': '동네토크',
    'image': null,
    'likes': 3,
    'likedUserIds': <String>['a', 'b', 'c'],
    'comments': 2,
    'createdAt': 'ts',
    'location': '여수 화장동',
  };

  test('수정 저장 맵에는 서버가 관리하는 필드(좋아요·댓글·작성자·생성일)가 없다', () {
    final m = buildPostEditFields(
        title: '새 제목',
        content: '새 본문',
        tag: '맛집',
        image: 'https://r2.example/x.jpg',
        updatedAt: 'NOW');
    for (final k in [
      'likes',
      'likedUserIds',
      'comments',
      'likeCount',
      'commentCount',
      'likedBy',
      'authorId',
      'author',
      'createdAt',
      'category',
      'location',
      'id',
    ]) {
      expect(m.containsKey(k), isFalse, reason: '$k 는 수정 저장에 보내면 안 됨');
    }
    expect(m, {
      'title': '새 제목',
      'content': '새 본문',
      'tag': '맛집',
      'image': 'https://r2.example/x.jpg',
      'updatedAt': 'NOW',
    });
  });

  test('옛 글(좋아요·댓글 포함)이 있어도 결과 키는 수정 가능한 5개뿐이다', () {
    expect(stale['likes'], 3); // 옛 값이 있는 상황을 가정
    final m = buildPostEditFields(
        title: 't',
        content: 'c',
        tag: 'g',
        image: null,
        updatedAt: 'NOW');
    expect(m.keys.toSet(), {'title', 'content', 'tag', 'image', 'updatedAt'});
    expect(m['image'], isNull);
  });
}
