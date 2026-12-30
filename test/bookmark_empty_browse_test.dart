import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/bookmarked_users_screen.dart';
import 'package:oomu_app/utils/bookmark_store.dart';
import 'package:oomu_app/utils/global_data.dart';

/// #85 AC-01 — 담은 친구가 없을 때 '동네 친구 둘러보기' 는 화면을 닫기만 하지 않고
/// 동네모임 탭의 첫 화면(홈)으로 데려간다.
BookmarkStore _empty() => BookmarkStore(
      uidProvider: () => 'me',
      loader: (_) async => <String>[],
      writer: (_, __, ___) async {},
    );

void main() {
  setUp(() => globalData.resetSession());

  testWidgets('버튼을 누르면 둘러보기 동작이 한 번 불리고, 이 화면을 그냥 닫지 않는다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var browsed = 0;
    await tester.pumpWidget(MaterialApp(
      home: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (_) => BookmarkedUsersScreen(
            store: _empty(),
            loader: (_) async => const [],
            onBrowse: (context) => browsed++,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동네 친구 둘러보기'));
    await tester.pumpAndSettle();
    expect(browsed, 1);
    // 콜백이 화면을 닫지 않았으니 안내가 그대로 있다(기본 동작이 pop 만 하던 것과 구분)
    expect(find.text('아직 담은 친구가 없어요'), findsOneWidget);
  });

  test('기본 동작은 동네모임 탭(OOMUHomeScreen initialTab 0)으로 가고, 빈 상태 버튼이 pop 만 하지 않는다', () {
    final src = File('lib/screens/bookmarked_users_screen.dart').readAsStringSync();
    expect(src.contains('OOMUHomeScreen(initialTab: 0)'), isTrue);
    final i = src.indexOf("actionLabel: '동네 친구 둘러보기'");
    expect(i, greaterThan(0));
    final next = src.substring(i, i + 160);
    expect(next.contains('onAction: () => Navigator.pop(context)'), isFalse);
  });
}
