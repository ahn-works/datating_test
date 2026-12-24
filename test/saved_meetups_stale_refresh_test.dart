import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/global_data.dart';

// 폰 검수(12/14): 찜을 해제한 직후 서버에서 늦게 온 옛 목록이 화면을 덮어써
// "일부 모임을 불러오지 못했어요" 바가 뜨던 문제. 방금 해제한 모임은 옛 서버 목록에서 걸러낸다.
Map<String, dynamic> _m(String id, {bool pending = false}) =>
    {'id': id, 'title': '모임 $id', if (pending) '_pending': true};

void main() {
  setUp(() {
    globalData.currentUserId.value = 'user_stale';
    globalData.savedMeetups.value = [];
    globalData.debugFavoriteWriter = (uid, id, isAdding, count) async {};
  });
  tearDown(() {
    globalData.debugFavoriteWriter = null;
    globalData.savedMeetups.value = [];
    globalData.currentUserId.value = 'guest';
  });

  test('방금 해제한 모임은 서버에서 늦게 온 목록에서 빠진다', () async {
    await globalData.toggleFavorite(_m('a'));
    await globalData.toggleFavorite(_m('a')); // 해제
    final stale = [_m('a', pending: true), _m('b')];
    final result = globalData.dropRecentlyUnliked(stale);
    expect(result.map((m) => m['id']), ['b']);
  });

  test('다시 찜하면 더 이상 걸러내지 않는다', () async {
    await globalData.toggleFavorite(_m('a'));
    await globalData.toggleFavorite(_m('a')); // 해제
    await globalData.toggleFavorite(_m('a')); // 다시 찜
    expect(globalData.dropRecentlyUnliked([_m('a')]).length, 1);
  });

  test('30초가 지나면 서버 목록을 그대로 믿는다', () async {
    await globalData.toggleFavorite(_m('a'));
    await globalData.toggleFavorite(_m('a'));
    final later = DateTime.now().add(const Duration(seconds: 31));
    expect(globalData.dropRecentlyUnliked([_m('a')], now: later).length, 1);
  });
}
