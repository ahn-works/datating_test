import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/community_post_detail_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// #128 댓글을 보내면 서버 확인을 기다리지 않고 입력창이 비워진다. 저장이 실패하면 글자가 돌아온다.
Map<String, dynamic> _post() => {
      'id': 'comment_clear_post_1',
      'category': '동네질문',
      'tag': '산책',
      'title': '오늘 저녁 산책 같이 하실 분',
      'content': '산책하실 이웃분 환영합니다.',
      'author': '김민서',
      'location': '여수 화장동',
      'likes': 3,
      'comments': 0,
      'commentList': <Map<String, dynamic>>[],
    };

Widget _detail(Future<String> Function(String text) writer) => MaterialApp(
      theme: OomuUiHelpers.buildTheme(),
      home: CommunityPostDetailScreen(
        post: _post(),
        debugCommentWriter: writer,
      ),
    );

String _inputText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).last).controller!.text;

void main() {
  tearDown(() => globalData.currentUserId.value = '');

  testWidgets('보내자마자 저장 응답 전에 입력창이 비워진다', (tester) async {
    await mockNetworkImagesFor(() async {
      globalData.currentUserId.value = 'user_comment_clear';
      final pending = Completer<String>();
      await tester.pumpWidget(_detail((text) => pending.future));
      await tester.pump();

      await tester.enterText(find.byType(TextField).last, '안녕하세요 댓글이에요');
      await tester.pump();
      expect(_inputText(tester), '안녕하세요 댓글이에요');

      await tester.tap(find.byTooltip('댓글 전송'));
      await tester.pump();

      expect(_inputText(tester), isEmpty);

      pending.complete('new_comment_1');
      await tester.pump(const Duration(seconds: 1));
      expect(_inputText(tester), isEmpty);
      expect(find.text('안녕하세요 댓글이에요'), findsOneWidget);
    });
  });

  testWidgets('저장이 실패하면 쓰던 글자가 돌아온다', (tester) async {
    await mockNetworkImagesFor(() async {
      globalData.currentUserId.value = 'user_comment_clear';
      await tester.pumpWidget(_detail((text) async => throw StateError('저장 실패')));
      await tester.pump();

      await tester.enterText(find.byType(TextField).last, '실패할 댓글');
      await tester.pump();
      await tester.tap(find.byTooltip('댓글 전송'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(_inputText(tester), '실패할 댓글');
    });
  });

  testWidgets('전송 중에 새로 친 글자는 저장에 성공해도 지워지지 않는다', (tester) async {
    await mockNetworkImagesFor(() async {
      globalData.currentUserId.value = 'user_comment_clear';
      final pending = Completer<String>();
      await tester.pumpWidget(_detail((text) => pending.future));
      await tester.pump();

      await tester.enterText(find.byType(TextField).last, '첫 댓글');
      await tester.pump();
      await tester.tap(find.byTooltip('댓글 전송'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).last, '다음 댓글 쓰는 중');

      pending.complete('new_comment_2');
      await tester.pump(const Duration(seconds: 1));

      expect(_inputText(tester), '다음 댓글 쓰는 중');
    });
  });

  testWidgets('전송 중에 새 글자를 쳤는데 저장이 실패하면 둘 다 남는다', (tester) async {
    await mockNetworkImagesFor(() async {
      globalData.currentUserId.value = 'user_comment_clear';
      final pending = Completer<String>();
      await tester.pumpWidget(_detail((text) => pending.future));
      await tester.pump();

      await tester.enterText(find.byType(TextField).last, '실패할 첫 댓글');
      await tester.pump();
      await tester.tap(find.byTooltip('댓글 전송'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).last, '새 글자');

      pending.completeError(StateError('저장 실패'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(_inputText(tester), '실패할 첫 댓글 새 글자');
    });
  });
}
