import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/my_comments_loader.dart';

/// #246 — 마이페이지 '내가 쓴 댓글' 탭이 항상 비어 있던 문제.
/// 글 문서의 comments 는 숫자이고 실제 댓글은 하위 컬렉션에 있다.
void main() {
  Map<String, dynamic> post(String id, {Object? comments = 0, Object? createdAt}) =>
      {'id': id, 'title': '글 $id', 'comments': comments, 'createdAt': createdAt};

  group('isMyAuthor', () {
    test('authorId 가 있으면 uid 로만 가린다(같은 닉네임인 남의 글은 내 글이 아니다)', () {
      expect(
        isMyAuthor(
            authorId: 'u2', author: '민지', uids: {'u1'}, nicks: {'민지'}),
        isFalse,
      );
      expect(
        isMyAuthor(authorId: 'u1', author: '다른이름', uids: {'u1'}, nicks: {'민지'}),
        isTrue,
      );
    });

    test('authorId 가 없는 옛 글은 닉네임으로 가린다', () {
      expect(
        isMyAuthor(authorId: '', author: '민지', uids: {'u1'}, nicks: {'민지'}),
        isTrue,
      );
      expect(
        isMyAuthor(authorId: '', author: '철수', uids: {'u1'}, nicks: {'민지'}),
        isFalse,
      );
    });

    test('아무 정보도 없으면 내 것이 아니다', () {
      expect(
        isMyAuthor(authorId: '', author: '', uids: {'u1'}, nicks: {'민지'}),
        isFalse,
      );
      expect(
        isMyAuthor(authorId: 'u1', author: '', uids: <String>{}, nicks: <String>{}),
        isFalse,
      );
    });
  });

  group('collectMyComments', () {
    test('글 문서의 comments 가 숫자여도 하위 컬렉션에서 내 댓글을 모은다', () async {
      final asked = <String>[];
      final result = await collectMyComments(
        posts: [post('a', comments: 3), post('b', comments: 0)],
        uids: {'u1'},
        loadMine: (postId, uids) async {
          asked.add(postId);
          return postId == 'a'
              ? [
                  {'id': 'c1', 'authorId': 'u1', 'content': '첫 댓글'}
                ]
              : <Map<String, dynamic>>[];
        },
      );
      expect(asked, containsAll(['a', 'b'])); // comments 숫자 0 이어도 건너뛰지 않는다
      expect(result.comments, hasLength(1));
      expect(result.comments.single['content'], '첫 댓글');
      expect(result.comments.single['postTitle'], '글 a');
      expect((result.comments.single['post'] as Map)['id'], 'a');
      expect(result.failedPosts, 0);
      expect(result.truncated, isFalse);
    });

    test('남의 댓글이 섞여 와도 내 것만 남긴다', () async {
      final result = await collectMyComments(
        posts: [post('a')],
        uids: {'u1'},
        loadMine: (postId, uids) async => [
          {'id': 'c1', 'authorId': 'u1', 'content': '내 것'},
          {'id': 'c2', 'authorId': 'u2', 'content': '남의 것'},
        ],
      );
      expect(result.comments.map((c) => c['id']), ['c1']);
    });

    test('한 글이 실패해도 나머지는 모으고 실패 수를 알려 준다', () async {
      final result = await collectMyComments(
        posts: [post('a'), post('b'), post('c')],
        uids: {'u1'},
        loadMine: (postId, uids) async {
          if (postId == 'b') throw StateError('network');
          return [
            {'id': 'c-$postId', 'authorId': 'u1', 'content': postId}
          ];
        },
      );
      expect(result.comments.map((c) => c['id']).toSet(), {'c-a', 'c-c'});
      expect(result.failedPosts, 1);
    });

    test('내 uid 가 없으면(비로그인) 조회하지 않고 빈 결과', () async {
      var calls = 0;
      final result = await collectMyComments(
        posts: [post('a')],
        uids: <String>{},
        loadMine: (postId, uids) async {
          calls++;
          return [];
        },
      );
      expect(calls, 0);
      expect(result.comments, isEmpty);
      expect(result.failedPosts, 0);
    });

    test('최근 글 maxPosts 개까지만 조회하고 넘치면 truncated', () async {
      final asked = <String>[];
      final result = await collectMyComments(
        posts: [
          post('old', createdAt: DateTime.utc(2026, 1, 1)),
          post('new', createdAt: DateTime.utc(2026, 12, 1)),
          post('mid', createdAt: DateTime.utc(2026, 6, 1)),
        ],
        uids: {'u1'},
        maxPosts: 2,
        loadMine: (postId, uids) async {
          asked.add(postId);
          return [];
        },
      );
      expect(asked.toSet(), {'new', 'mid'});
      expect(result.truncated, isTrue);
    });

    test('댓글은 최신순으로 정렬한다', () async {
      final result = await collectMyComments(
        posts: [post('a'), post('b')],
        uids: {'u1'},
        loadMine: (postId, uids) async => [
          {
            'id': 'c-$postId',
            'authorId': 'u1',
            'content': postId,
            'createdAt': DateTime.utc(2026, postId == 'a' ? 3 : 9, 1),
          }
        ],
      );
      expect(result.comments.map((c) => c['id']), ['c-b', 'c-a']);
    });

    test('같은 댓글이 두 번 와도 한 번만 담는다', () async {
      final result = await collectMyComments(
        posts: [post('a')],
        uids: {'u1', 'u1b'},
        loadMine: (postId, uids) async => [
          {'id': 'c1', 'authorId': 'u1', 'content': 'x'},
          {'id': 'c1', 'authorId': 'u1', 'content': 'x'},
        ],
      );
      expect(result.comments, hasLength(1));
    });
  });

  group('postsSignature', () {
    test('글 목록이 같으면 같은 값, 하나라도 다르면 다른 값(다시 조회할지 판단)', () {
      expect(postsSignature([post('a'), post('b')]),
          postsSignature([post('a'), post('b')]));
      expect(postsSignature([post('a')]),
          isNot(postsSignature([post('a'), post('b')])));
    });
  });
}
