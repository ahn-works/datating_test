import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/like_tap_guard.dart';

// #77 목록 하트·댓글 하트: 눌렀을 때 바로 반응하고, 연타해도 한 번만 저장하고, 숫자가 음수가 되지 않는다.
void main() {
  group('LikeTapGuard', () {
    test('누르면 바로 하트가 켜지고 숫자가 1 늘어난다', () {
      final g = LikeTapGuard();
      final next = g.begin('p1', liked: false, count: 3);
      expect(next, isNotNull);
      expect(next!.liked, isTrue);
      expect(next.count, 4);
      // 서버 값이 아직 옛날이어도 화면은 누른 결과를 보여준다
      final shown = g.resolve('p1', liked: false, count: 3);
      expect(shown.liked, isTrue);
      expect(shown.count, 4);
    });

    test('저장 중에 또 누르면 무시한다(연타해도 한 번만)', () {
      final g = LikeTapGuard();
      expect(g.begin('p1', liked: false, count: 3), isNotNull);
      expect(g.isBusy('p1'), isTrue);
      expect(g.begin('p1', liked: false, count: 3), isNull);
      expect(g.begin('p1', liked: true, count: 4), isNull);
    });

    test('하트를 끄면 1 줄고, 0 아래로 내려가지 않는다', () {
      final g = LikeTapGuard();
      final off = g.begin('p1', liked: true, count: 5);
      expect(off!.liked, isFalse);
      expect(off.count, 4);
      g.succeed('p1');
      final g2 = LikeTapGuard();
      final zero = g2.begin('p2', liked: true, count: 0);
      expect(zero!.liked, isFalse);
      expect(zero.count, 0);
    });

    test('저장에 실패하면 원래 모습으로 돌아가고 다시 누를 수 있다', () {
      final g = LikeTapGuard();
      g.begin('p1', liked: false, count: 3);
      g.fail('p1');
      expect(g.isBusy('p1'), isFalse);
      final shown = g.resolve('p1', liked: false, count: 3);
      expect(shown.liked, isFalse);
      expect(shown.count, 3);
      expect(g.begin('p1', liked: false, count: 3), isNotNull);
    });

    test('저장이 끝나면 다시 누를 수 있다', () {
      final g = LikeTapGuard();
      g.begin('p1', liked: false, count: 3);
      g.succeed('p1');
      expect(g.isBusy('p1'), isFalse);
      expect(g.begin('p1', liked: true, count: 4), isNotNull);
    });

    test('저장이 끝나도 서버 값이 따라올 때까지는 누른 결과를 유지한다(깜빡임 방지)', () {
      final g = LikeTapGuard();
      g.begin('p1', liked: false, count: 3);
      g.succeed('p1');
      // 서버 스트림이 아직 옛날 값
      var shown = g.resolve('p1', liked: false, count: 3);
      expect(shown.liked, isTrue);
      expect(shown.count, 4);
      // 서버 값이 따라오면 서버 값을 쓴다(다른 사람이 동시에 눌러 5가 됐다면 5)
      shown = g.resolve('p1', liked: true, count: 5);
      expect(shown.liked, isTrue);
      expect(shown.count, 5);
      // 그 뒤에는 덮어쓰기가 풀려 서버 값 그대로
      shown = g.resolve('p1', liked: true, count: 6);
      expect(shown.count, 6);
    });

    test('서버가 알려준 실제 숫자가 있으면 그 숫자로 맞춘다', () {
      final g = LikeTapGuard();
      g.begin('p1', liked: false, count: 3);
      g.succeed('p1', count: 7);
      final shown = g.resolve('p1', liked: false, count: 3);
      expect(shown.liked, isTrue);
      expect(shown.count, 7);
    });

    test('글과 댓글(다른 키)은 서로 잠그지 않는다', () {
      final g = LikeTapGuard();
      expect(g.begin('post:p1', liked: false, count: 1), isNotNull);
      expect(g.begin('comment:c1', liked: false, count: 0), isNotNull);
      expect(g.isBusy('post:p1'), isTrue);
      expect(g.isBusy('comment:c1'), isTrue);
      expect(g.isBusy('comment:c2'), isFalse);
    });

    test('누른 적 없는 키는 서버 값을 그대로 돌려준다', () {
      final g = LikeTapGuard();
      final shown = g.resolve('none', liked: true, count: 9);
      expect(shown.liked, isTrue);
      expect(shown.count, 9);
    });
  });
}
