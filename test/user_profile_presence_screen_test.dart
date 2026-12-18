import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/user_profile_screen.dart';
import 'package:oomu_app/utils/bookmark_store.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/meetup_distance.dart';
import 'package:oomu_app/utils/profile_presence.dart';

Future<void> _pump(WidgetTester tester, UserProfileScreen screen) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

BookmarkStore _store({
  List<String> initial = const [],
  Future<void> Function(String, String, bool)? writer,
  String uid = 'me',
}) =>
    BookmarkStore(
      uidProvider: () => uid,
      loader: (_) async => initial,
      writer: writer ?? (_, __, ___) async {},
    );

void main() {
  setUp(() => globalData.resetSession());

  final today = ProfilePresence.dayKey(DateTime.now());
  final yesterday =
      ProfilePresence.dayKey(DateTime.now().subtract(const Duration(days: 1)));

  group('오늘 번개 가능 배지', () {
    testWidgets('오늘 날짜가 켜져 있으면 배지가 보인다', (tester) async {
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지',
              userPresence: ProfilePresence(blitzTodayDate: today)));
      expect(find.text('오늘 번개 가능'), findsOneWidget);
    });

    testWidgets('어제 날짜면 저절로 꺼져서 안 보인다', (tester) async {
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지',
              userPresence: ProfilePresence(blitzTodayDate: yesterday)));
      expect(find.text('오늘 번개 가능'), findsNothing);
    });

    testWidgets('값이 없으면 안 보인다', (tester) async {
      await _pump(tester, const UserProfileScreen(userName: '민지'));
      expect(find.text('오늘 번개 가능'), findsNothing);
    });
  });

  group('거리 표시', () {
    final d = MeetupDistance.between(
        fromLat: 37.50,
        fromLng: 127.00,
        toLat: 37.5108,
        toLng: 127.00,
        fromDevice: true)!;

    testWidgets('상대 위치가 있고 거리를 구하면 동네 옆에 붙는다', (tester) async {
      double? gotLat;
      await _pump(
          tester,
          UserProfileScreen(
            userName: '민지',
            userLocation: '서울 영등포구 신길동',
            userPresence: const ProfilePresence(geoLat: 37.51, geoLng: 127.0),
            distanceResolver: (lat, lng) async {
              gotLat = lat;
              return d;
            },
          ));
      expect(gotLat, 37.51);
      expect(find.textContaining('1.2km'), findsOneWidget);
      expect(find.textContaining('신길동'), findsOneWidget);
    });

    testWidgets('상대 위치가 없으면 거리를 지어내지 않는다', (tester) async {
      var called = false;
      await _pump(
          tester,
          UserProfileScreen(
            userName: '민지',
            userLocation: '서울 영등포구 신길동',
            distanceResolver: (lat, lng) async {
              called = true;
              return d;
            },
          ));
      expect(called, isFalse);
      expect(find.textContaining('km'), findsNothing);
    });

    testWidgets('내 프로필에는 거리를 안 붙인다', (tester) async {
      await _pump(
          tester,
          UserProfileScreen(
            userName: '민지',
            isSelf: true,
            userLocation: '서울 영등포구 신길동',
            userPresence: const ProfilePresence(geoLat: 37.51, geoLng: 127.0),
            distanceResolver: (lat, lng) async => d,
          ));
      expect(find.textContaining('km'), findsNothing);
    });

    testWidgets('거리 계산이 실패해도 화면은 그대로다', (tester) async {
      await _pump(
          tester,
          UserProfileScreen(
            userName: '민지',
            userLocation: '서울 영등포구 신길동',
            userPresence: const ProfilePresence(geoLat: 37.51, geoLng: 127.0),
            distanceResolver: (lat, lng) async => throw StateError('gps'),
          ));
      expect(find.textContaining('신길동'), findsOneWidget);
      expect(find.textContaining('km'), findsNothing);
    });
  });

  group('관심 동네친구(북마크) 버튼', () {
    testWidgets('누르면 담기고 다시 누르면 빠진다', (tester) async {
      final writes = <String>[];
      final store = _store(writer: (me, t, on) async => writes.add('$t:$on'));
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지', userId: 'u1', bookmarks: store));
      await tester.tap(find.bySemanticsLabel('관심 동네친구로 담기'));
      await tester.pumpAndSettle();
      expect(store.isMarked('u1'), isTrue);
      expect(find.bySemanticsLabel('관심 동네친구에서 빼기'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('관심 동네친구에서 빼기'));
      await tester.pumpAndSettle();
      expect(store.isMarked('u1'), isFalse);
      expect(writes, ['u1:true', 'u1:false']);
    });

    testWidgets('이미 담은 친구는 처음부터 담긴 상태로 보인다', (tester) async {
      final store = _store(initial: ['u1']);
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지', userId: 'u1', bookmarks: store));
      expect(find.bySemanticsLabel('관심 동네친구에서 빼기'), findsOneWidget);
    });

    testWidgets('저장이 실패하면 되돌리고 알려준다', (tester) async {
      final store = _store(writer: (_, __, ___) async => throw StateError('x'));
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지', userId: 'u1', bookmarks: store));
      await tester.tap(find.bySemanticsLabel('관심 동네친구로 담기'));
      await tester.pumpAndSettle();
      expect(store.isMarked('u1'), isFalse);
      expect(find.textContaining('저장하지 못했어요'), findsOneWidget);
    });

    testWidgets('책갈피 목록 읽기가 실패해도 프로필은 오류 없이 열리고 버튼을 쓸 수 있다', (tester) async {
      final store = BookmarkStore(
        uidProvider: () => 'me',
        loader: (_) async => throw StateError('net'),
        writer: (_, __, ___) async {},
      );
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지', userId: 'u1', bookmarks: store));
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('관심 동네친구로 담기'), findsOneWidget);
    });

    testWidgets('내 프로필에는 버튼이 없다', (tester) async {
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지',
              userId: 'me',
              isSelf: true,
              bookmarks: _store()));
      expect(find.bySemanticsLabel('관심 동네친구로 담기'), findsNothing);
    });

    testWidgets('상대 계정을 모르면(미리보기 등) 버튼이 없다', (tester) async {
      await _pump(
          tester,
          UserProfileScreen(
              userName: '민지', previewDraft: true, bookmarks: _store()));
      expect(find.bySemanticsLabel('관심 동네친구로 담기'), findsNothing);
    });
  });
}
