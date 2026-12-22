import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/comment_order.dart';

// #133 — 막 보낸 댓글은 서버 시각이 확정되기 전(createdAt == null)에도 맨 아래에 있어야 한다.
void main() {
  List<String> order(List<Map<String, dynamic>> comments) =>
      (comments..sort(compareCommentsOldestFirst))
          .map((c) => c['id'] as String)
          .toList();

  test('저장 확인 전 댓글은 맨 아래에 온다', () {
    expect(
      order([
        {'id': 'new', 'createdAt': null},
        {'id': 'old', 'createdAt': DateTime(2026, 11, 26)},
        {'id': 'recent', 'createdAt': DateTime(2026, 12, 22)},
      ]),
      ['old', 'recent', 'new'],
    );
  });

  test('createdAt 칸이 없는 옛 댓글은 지금처럼 위에 둔다', () {
    expect(
      order([
        {'id': 'recent', 'createdAt': DateTime(2026, 12, 22)},
        {'id': 'legacy'},
        {'id': 'new', 'createdAt': null},
      ]),
      ['legacy', 'recent', 'new'],
    );
  });
}
