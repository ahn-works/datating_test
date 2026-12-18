import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/bookmark_store.dart';

void main() {
  test('불러오면 목록이 채워진다', () async {
    final s = BookmarkStore(
        uidProvider: () => 'me', loader: (_) async => ['a', 'b'], writer: (_, __, ___) async {});
    await s.ensureLoaded();
    expect(s.isMarked('a'), isTrue);
    expect(s.isMarked('z'), isFalse);
    expect(s.ids.value.length, 2);
  });

  test('토글은 바로 반영되고 저장한다', () async {
    final writes = <String>[];
    final s = BookmarkStore(
        uidProvider: () => 'me',
        loader: (_) async => [],
        writer: (me, t, on) async => writes.add('$me:$t:$on'));
    await s.ensureLoaded();
    expect(await s.toggle('a'), isTrue);
    expect(s.isMarked('a'), isTrue);
    expect(await s.toggle('a'), isFalse);
    expect(writes, ['me:a:true', 'me:a:false']);
  });

  test('저장이 실패하면 되돌리고 예외를 올린다', () async {
    final s = BookmarkStore(
        uidProvider: () => 'me',
        loader: (_) async => [],
        writer: (_, __, ___) async => throw StateError('x'));
    await s.ensureLoaded();
    await expectLater(s.toggle('a'), throwsA(isA<StateError>()));
    expect(s.isMarked('a'), isFalse);
  });

  test('저장 중에 또 누르면 무시한다(연타해도 한 번)', () async {
    final gate = Completer<void>();
    var writes = 0;
    final s = BookmarkStore(
        uidProvider: () => 'me',
        loader: (_) async => [],
        writer: (_, __, ___) async {
          writes++;
          await gate.future;
        });
    await s.ensureLoaded();
    final first = s.toggle('a');
    final second = await s.toggle('a');
    expect(second, isTrue, reason: '진행 중이면 현재(낙관) 상태를 그대로 돌려준다');
    gate.complete();
    await first;
    expect(writes, 1);
    expect(s.isMarked('a'), isTrue);
  });

  test('나 자신은 북마크할 수 없다', () async {
    final s = BookmarkStore(
        uidProvider: () => 'me', loader: (_) async => [], writer: (_, __, ___) async {});
    await s.ensureLoaded();
    await expectLater(s.toggle('me'), throwsA(isA<ArgumentError>()));
  });

  test('로그인 안 했으면 저장하지 않고 로그인 필요 예외', () async {
    final s = BookmarkStore(
        uidProvider: () => '', loader: (_) async => [], writer: (_, __, ___) async {});
    await s.ensureLoaded();
    await expectLater(s.toggle('a'), throwsA(isA<StateError>()));
  });

  test('계정이 바뀌면 다시 불러온다', () async {
    var uid = 'u1';
    final s = BookmarkStore(
        uidProvider: () => uid,
        loader: (u) async => u == 'u1' ? ['a'] : ['b'],
        writer: (_, __, ___) async {});
    await s.ensureLoaded();
    expect(s.isMarked('a'), isTrue);
    uid = 'u2';
    await s.ensureLoaded();
    expect(s.isMarked('a'), isFalse);
    expect(s.isMarked('b'), isTrue);
  });

  test('읽기가 실패하면 예외를 올리고, 빈 목록처럼 굳지 않아 다시 부르면 불러온다', () async {
    var calls = 0;
    final s = BookmarkStore(
        uidProvider: () => 'me',
        loader: (_) async {
          calls++;
          if (calls == 1) throw StateError('net');
          return ['a'];
        },
        writer: (_, __, ___) async {});
    await expectLater(s.ensureLoaded(), throwsA(isA<StateError>()));
    expect(s.ids.value, isEmpty);
    await s.ensureLoaded();
    expect(s.isMarked('a'), isTrue);
    expect(calls, 2);
  });
}
