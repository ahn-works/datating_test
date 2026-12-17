import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/community_post_detail_screen.dart';
import 'package:oomu_app/screens/home/home_community_section.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// #77 목록 하트 즉시 반응·연타 한 번만 / #75 게스트가 하트·댓글을 누르면 로그인 안내.
Map<String, dynamic> _post() => {
      'id': 'like_gate_post_1',
      'category': '동네질문',
      'tag': '산책',
      'title': '오늘 저녁 산책 같이 하실 분',
      'content': '산책하실 이웃분 환영합니다.',
      'author': '김민서',
      'location': '여수 화장동',
      'likes': 3,
      'comments': 1,
      'commentList': <Map<String, dynamic>>[
        {
          'id': 'like_gate_c1',
          'author': '이웃A',
          'content': '좋아요 저도 갈게요',
          'time': '5분 전',
          'likes': 0,
          'isLiked': false,
        },
      ],
    };

Widget _list({
  Future<List<String>> Function(String postId, bool liked)? likeWriter,
}) =>
    MaterialApp(
      theme: OomuUiHelpers.buildTheme(),
      home: Scaffold(
        body: HomeCommunitySection(
          currentLocation: '여수 화장동',
          initialPosts: [_post()],
          likeWriter: likeWriter,
        ),
      ),
    );

Widget _detail() => MaterialApp(
      theme: OomuUiHelpers.buildTheme(),
      home: CommunityPostDetailScreen(
        post: _post(),
        // 게스트면 이 쓰기가 호출되면 안 된다.
        debugLikeWriter: (liked, count, ids) async => fail('게스트인데 좋아요 쓰기가 나갔어요'),
      ),
    );

void main() {
  tearDown(() => globalData.currentUserId.value = '');

  group('#77 목록 하트', () {
    testWidgets('누르면 서버 응답 전에 바로 켜지고 숫자가 오른다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'user_like_gate';
        final pending = Completer<List<String>>();
        await tester.pumpWidget(_list(likeWriter: (id, liked) => pending.future));
        await tester.pump();

        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
        expect(find.text('3'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.favorite_border_rounded));
        await tester.pump();

        expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
        expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
        expect(find.text('4'), findsOneWidget);

        pending.complete(['user_like_gate']);
        await tester.pump();
        expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
      });
    });

    testWidgets('연타해도 저장은 한 번만 나가고 숫자는 한 번만 오른다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'user_like_gate';
        final calls = <bool>[];
        final pending = Completer<List<String>>();
        await tester.pumpWidget(_list(likeWriter: (id, liked) {
          calls.add(liked);
          return pending.future;
        }));
        await tester.pump();

        final heart = find.byIcon(Icons.favorite_border_rounded);
        await tester.tap(heart);
        await tester.pump();
        // 저장 중에 같은 자리를 계속 누른다
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.byIcon(Icons.favorite_rounded));
          await tester.pump();
        }

        expect(calls, [true]);
        expect(find.text('4'), findsOneWidget);
        pending.complete(['user_like_gate']);
        await tester.pump();
      });
    });

    testWidgets('저장에 실패하면 원래대로 돌아가고 안내가 뜬다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'user_like_gate';
        await tester.pumpWidget(
            _list(likeWriter: (id, liked) async => throw StateError('x')));
        await tester.pump();

        await tester.tap(find.byIcon(Icons.favorite_border_rounded));
        await tester.pump();
        await tester.pump();

        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('좋아요를 저장하지 못했어요.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
      });
    });

    testWidgets('게스트가 누르면 저장하지 않고 로그인 안내가 뜬다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'guest';
        var called = 0;
        await tester.pumpWidget(_list(likeWriter: (id, liked) async {
          called++;
          return <String>[];
        }));
        await tester.pump();

        await tester.tap(find.byIcon(Icons.favorite_border_rounded));
        await tester.pumpAndSettle();

        expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
        expect(called, 0);
        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
      });
    });
  });

  group('#75 상세 화면 게스트 안내', () {
    testWidgets('게스트가 글 하트를 누르면 로그인 안내가 뜨고 쓰기는 안 나간다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'guest';
        await tester.pumpWidget(_detail());
        await tester.pump();

        await tester.tap(find.byTooltip('게시글 좋아요'));
        await tester.pumpAndSettle();

        expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
      });
    });

    testWidgets('게스트가 댓글 하트를 누르면 로그인 안내가 뜬다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'guest';
        await tester.pumpWidget(_detail());
        await tester.pump();

        final heart = find.byTooltip('댓글 좋아요');
        await tester.ensureVisible(heart);
        await tester.tap(heart);
        await tester.pumpAndSettle();

        expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
      });
    });

    testWidgets('게스트가 댓글 전송을 누르면 로그인 안내가 뜬다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'guest';
        await tester.pumpWidget(_detail());
        await tester.pump();

        await tester.enterText(find.byType(TextField).last, '저도 갈게요');
        await tester.tap(find.byTooltip('댓글 전송'));
        await tester.pumpAndSettle();

        expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
      });
    });

    testWidgets('로그인한 사람의 글 하트는 기존처럼 저장하고 안내는 안 뜬다', (tester) async {
      await mockNetworkImagesFor(() async {
        globalData.currentUserId.value = 'user_like_gate';
        final written = <bool>[];
        await tester.pumpWidget(MaterialApp(
          theme: OomuUiHelpers.buildTheme(),
          home: CommunityPostDetailScreen(
            post: _post(),
            debugLikeWriter: (liked, count, ids) async => written.add(liked),
          ),
        ));
        await tester.pump();

        await tester.tap(find.byTooltip('게시글 좋아요'));
        await tester.pumpAndSettle();

        expect(find.text('로그인이 필요한 서비스예요'), findsNothing);
        expect(written, [true]);
      });
    });
  });
}
