import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/community_post_detail_screen.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

// #47 — 360px 폰에서 댓글 입력칸 안내 글이 "댓글을 입..."처럼 어절 중간에서 잘렸다.
// 테스트 글꼴(Ahem)은 실제 글꼴보다 넓어, 여기서 다 보이면 폰에서도 다 보인다.
void main() {
  testWidgets('댓글 입력칸 안내 글은 360px 에서 잘리지 않는다', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(MaterialApp(
        theme: OomuUiHelpers.buildTheme(),
        home: CommunityPostDetailScreen(post: {
          'id': 'comment_hint_post_1',
          'title': '오늘 저녁 산책 같이 하실 분',
          'content': '산책하실 이웃분 환영합니다.',
          'author': '작성자',
          'commentList': <Map<String, dynamic>>[],
        }),
      ));
      await tester.pump();

      final hint = tester
          .widget<TextField>(find.byType(TextField).last)
          .decoration!
          .hintText!;
      expect(
        tester.renderObject<RenderParagraph>(find.text(hint)).didExceedMaxLines,
        isFalse,
        reason: '"$hint" 가 입력칸에서 잘린다',
      );
    });
  });
}
