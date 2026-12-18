import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/bookmarked_users_screen.dart';
import 'package:oomu_app/utils/bookmark_store.dart';
import 'package:oomu_app/utils/global_data.dart';

BookmarkStore _store(List<String> initial,
        {Future<void> Function(String, String, bool)? writer}) =>
    BookmarkStore(
      uidProvider: () => 'me',
      loader: (_) async => initial,
      writer: writer ?? (_, __, ___) async {},
    );

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: screen));
}

Future<List<BookmarkedUser>> _fakeLoader(List<String> ids) async => [
      for (final id in ids)
        if (id != 'gone')
          BookmarkedUser(uid: id, name: '친구$id', location: '서울 성동구 성수동')
        else
          BookmarkedUser.missing(id),
    ];

void main() {
  setUp(() => globalData.resetSession());

  testWidgets('불러오는 동안 스켈레톤이 보인다', (tester) async {
    final gate = Completer<List<BookmarkedUser>>();
    await _pump(
        tester,
        BookmarkedUsersScreen(
            store: _store(['a']), loader: (_) => gate.future));
    await tester.pump();
    expect(find.byKey(const ValueKey('bookmark_skeleton')), findsOneWidget);
    gate.complete([const BookmarkedUser(uid: 'a', name: '친구a')]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bookmark_skeleton')), findsNothing);
    expect(find.text('친구a'), findsOneWidget);
  });

  testWidgets('담은 친구가 없으면 안내와 버튼이 보인다', (tester) async {
    await _pump(
        tester, BookmarkedUsersScreen(store: _store([]), loader: _fakeLoader));
    await tester.pumpAndSettle();
    expect(find.text('아직 담은 친구가 없어요'), findsOneWidget);
    expect(find.text('동네 친구 둘러보기'), findsOneWidget);
  });

  testWidgets('담은 친구가 최근 순으로 보인다', (tester) async {
    await _pump(tester,
        BookmarkedUsersScreen(store: _store(['a', 'b']), loader: _fakeLoader));
    await tester.pumpAndSettle();
    final b = tester.getTopLeft(find.text('친구b')).dy;
    final a = tester.getTopLeft(find.text('친구a')).dy;
    expect(b, lessThan(a));
    expect(find.text('서울 성동구 성수동'), findsNWidgets(2));
  });

  testWidgets('빼기를 누르면 목록에서 바로 사라지고 저장한다', (tester) async {
    final writes = <String>[];
    final store =
        _store(['a', 'b'], writer: (me, t, on) async => writes.add('$t:$on'));
    await _pump(
        tester, BookmarkedUsersScreen(store: store, loader: _fakeLoader));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('친구a 관심 동네친구에서 빼기'));
    await tester.pumpAndSettle();
    expect(find.text('친구a'), findsNothing);
    expect(find.text('친구b'), findsOneWidget);
    expect(writes, ['a:false']);
  });

  testWidgets('빼기가 실패하면 그대로 두고 알려준다', (tester) async {
    final store = _store(['a'],
        writer: (_, __, ___) async => throw StateError('x'));
    await _pump(
        tester, BookmarkedUsersScreen(store: store, loader: _fakeLoader));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('친구a 관심 동네친구에서 빼기'));
    await tester.pumpAndSettle();
    expect(find.text('친구a'), findsOneWidget);
    expect(find.textContaining('저장하지 못했어요'), findsOneWidget);
  });

  testWidgets('더는 볼 수 없는 계정도 줄로 남고 뺄 수 있다', (tester) async {
    await _pump(tester,
        BookmarkedUsersScreen(store: _store(['gone']), loader: _fakeLoader));
    await tester.pumpAndSettle();
    expect(find.text('더 이상 볼 수 없는 친구'), findsOneWidget);
  });

  testWidgets('불러오기가 실패하면 다시 시도 버튼이 보이고 누르면 다시 불러온다', (tester) async {
    var calls = 0;
    await _pump(
        tester,
        BookmarkedUsersScreen(
          store: _store(['a']),
          loader: (ids) async {
            calls++;
            if (calls == 1) throw StateError('net');
            return _fakeLoader(ids);
          },
        ));
    await tester.pumpAndSettle();
    expect(find.text('불러오지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('친구a'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('줄을 누르면 그 친구의 프로필이 열린다', (tester) async {
    String? opened;
    await _pump(
        tester,
        BookmarkedUsersScreen(
          store: _store(['a']),
          loader: _fakeLoader,
          onOpenProfile: (ctx, u) => opened = u.uid,
        ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('친구a'));
    await tester.pumpAndSettle();
    expect(opened, 'a');
  });

  testWidgets('로그인하지 않았으면 로그인 안내가 보인다', (tester) async {
    final store = BookmarkStore(
        uidProvider: () => '',
        loader: (_) async => [],
        writer: (_, __, ___) async {});
    await _pump(
        tester, BookmarkedUsersScreen(store: store, loader: _fakeLoader));
    await tester.pumpAndSettle();
    expect(find.text('로그인이 필요해요'), findsOneWidget);
  });

  testWidgets('책갈피 목록 읽기가 예외를 던지면 오류 상태(다시 시도)가 보이고, 누르면 목록이 뜬다', (tester) async {
    var reads = 0;
    final store = BookmarkStore(
      uidProvider: () => 'me',
      loader: (_) async {
        reads++;
        if (reads == 1) throw StateError('net');
        return ['a'];
      },
      writer: (_, __, ___) async {},
    );
    await _pump(
        tester, BookmarkedUsersScreen(store: store, loader: _fakeLoader));
    await tester.pumpAndSettle();
    expect(find.text('불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.text('아직 담은 친구가 없어요'), findsNothing);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('불러오지 못했어요'), findsNothing);
    expect(find.text('친구a'), findsOneWidget);
    expect(reads, 2);
  });
}
