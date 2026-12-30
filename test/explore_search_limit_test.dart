import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/explore_search.dart';

/// #257: 지도 탐색 검색어가 20개 안에서만 찾던 한계.
void main() {
  group('exploreMeetupLimit', () {
    test('검색어가 없으면 지금과 같은 20개', () {
      expect(exploreMeetupLimit(''), 20);
      expect(exploreMeetupLimit('   '), 20);
    });

    test('검색어가 있으면 20개를 넘게 가져온다(읽기 한도 100)', () {
      expect(exploreMeetupLimit('순천'), 100);
      expect(exploreMeetupLimit(' 순천 '), 100);
      expect(exploreMeetupLimit('순천'), greaterThan(kExploreDefaultLimit));
    });

    test('한도 값은 정해 둔 대로(무료 읽기 한도 보호)', () {
      expect(kExploreDefaultLimit, 20);
      expect(kExploreSearchLimit, 100);
    });
  });

  group('explore_map_screen 연결', () {
    final src = File('lib/screens/explore_map_screen.dart').readAsStringSync();

    test('스트림은 검색어에 따른 개수를 쓰고, 개수가 바뀔 때만 새로 구독한다', () {
      expect(src.contains('stream: _meetupStreamFor(_searchController.text)'), isTrue);
      expect(src.contains('.limit(limit)'), isTrue);
      expect(src.contains('_meetupStreamLimit != limit'), isTrue);
      expect(src.contains('.limit(20)'), isFalse, reason: '20개로 못 박은 곳이 남으면 안 된다');
    });

    test('오류 안내의 다시 시도는 저장해 둔 스트림을 비워 다시 구독하게 한다', () {
      final i = src.indexOf("buttonLabel: '다시 시도'");
      expect(i, isNonNegative);
      final seg = src.substring(i, i + 400);
      expect(seg.contains('_meetupStream = null'), isTrue,
          reason: '스트림을 캐시하면서 다시 시도가 같은 스트림을 돌려주면 재구독이 안 된다');
    });

    test('기존 StreamBuilder·snapshots 는 그대로 하나씩', () {
      expect('StreamBuilder<QuerySnapshot>'.allMatches(src).length, 1);
      expect('.snapshots()'.allMatches(src).length, 1);
    });
  });
}
