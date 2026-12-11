import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/global_data.dart';

// #31 찜 저장 실패를 조용히 넘기지 않는다: 저장이 거절되면 화면 상태를 되돌리고 false 를 돌려준다.
Map<String, dynamic> _m(String id) => {'id': id, 'title': '모임 $id'};

void main() {
  setUp(() {
    globalData.currentUserId.value = 'user_fav_sync';
    globalData.savedMeetups.value = [];
  });
  tearDown(() {
    globalData.debugFavoriteWriter = null;
    globalData.savedMeetups.value = [];
    globalData.currentUserId.value = 'guest';
  });

  test('저장이 성공하면 true 이고 찜이 남는다', () async {
    final writes = <String>[];
    globalData.debugFavoriteWriter = (uid, id, isAdding, count) async {
      writes.add('$uid:$id:${isAdding ? 'add' : 'remove'}:$count');
    };
    expect(await globalData.toggleFavorite(_m('a')), isTrue);
    expect(globalData.isFavorite('a'), isTrue);
    expect(await globalData.toggleFavorite(_m('a')), isTrue);
    expect(globalData.isFavorite('a'), isFalse);
    expect(writes, ['user_fav_sync:a:add:1', 'user_fav_sync:a:remove:0']);
  });

  test('저장이 거절되면 false 이고 추가했던 찜을 되돌린다', () async {
    globalData.debugFavoriteWriter =
        (uid, id, isAdding, count) async => throw StateError('permission-denied');
    expect(await globalData.toggleFavorite(_m('b')), isFalse);
    expect(globalData.isFavorite('b'), isFalse);
    expect(globalData.savedMeetups.value, isEmpty);
  });

  test('해제 저장이 거절되면 해제했던 찜을 다시 살린다', () async {
    globalData.debugFavoriteWriter = (uid, id, isAdding, count) async {};
    await globalData.toggleFavorite(_m('c'));
    globalData.debugFavoriteWriter =
        (uid, id, isAdding, count) async => throw StateError('unavailable');
    expect(await globalData.toggleFavorite(_m('c')), isFalse);
    expect(globalData.isFavorite('c'), isTrue);
  });

  test('실패한 한 건만 되돌리고 그 사이 다른 찜은 건드리지 않는다', () async {
    final gate = Completer<void>();
    globalData.debugFavoriteWriter = (uid, id, isAdding, count) async {
      if (id == 'slow') {
        await gate.future;
        throw StateError('network');
      }
    };
    final slow = globalData.toggleFavorite(_m('slow'));
    expect(globalData.isFavorite('slow'), isTrue); // 화면은 바로 반영
    expect(await globalData.toggleFavorite(_m('fast')), isTrue);
    gate.complete();
    expect(await slow, isFalse);
    expect(globalData.isFavorite('slow'), isFalse);
    expect(globalData.isFavorite('fast'), isTrue);
    expect(globalData.savedMeetups.value.length, 1);
  });

  test('저장 도중 계정이 바뀌면 새 계정의 찜을 건드리지 않는다', () async {
    final gate = Completer<void>();
    globalData.debugFavoriteWriter = (uid, id, isAdding, count) async {
      await gate.future;
      throw StateError('late');
    };
    final pending = globalData.toggleFavorite(_m('d'));
    globalData.currentUserId.value = 'another_user';
    globalData.savedMeetups.value = [_m('d')]; // 다른 계정의 같은 모임 찜
    gate.complete();
    expect(await pending, isFalse);
    expect(globalData.isFavorite('d'), isTrue);
  });
}
