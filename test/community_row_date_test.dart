import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_community_section.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

/// #78 — 커뮤니티 목록 작성자 줄에서 동네·시간이 '신길동 ·…' 로 잘렸다.
/// A안: 목록에서 매너온도를 빼고, 동네·시간을 먼저 다 보여준다(긴 이름은 말줄임).
void main() {
  // 기본 테스트 글꼴은 모든 글자가 정사각형이라 실제보다 훨씬 넓다. 앱 글꼴로 잰다.
  setUpAll(() async {
    final loader = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(File('assets/fonts/Pretendard-$weight.otf')
          .readAsBytes()
          .then((bytes) => ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  Future<void> show(WidgetTester tester, double width,
      {required String author,
      required String location,
      String image = ''}) async {
    await tester.binding.setSurfaceSize(Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: OomuUiHelpers.buildTheme(),
      home: Scaffold(
        body: HomeCommunitySection(
          currentLocation: location,
          initialPosts: [
            {
              'id': 'row_post_1',
              'category': '동네질문',
              'tag': '산책',
              'title': '퇴근길 산책 코스',
              'content': '가볍게 걸을 분 있을까요?',
              'author': author,
              'location': location,
              'image': image,
              'manner': 36.5,
              'time': '11시간 전',
              'likes': 3,
              'comments': 4,
            }
          ],
        ),
      ),
    ));
    await tester.pump();
  }

  bool cut(WidgetTester tester, String text) =>
      tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines;

  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets('#78 ${width.toInt()}폭: 동네·시간이 잘리지 않고 온도는 목록에 없다',
        (tester) async {
      await mockNetworkImagesFor(() async {
        await show(tester, width,
            author: '동네이웃_하늘', location: '서울 영등포구 신길동');
        expect(tester.takeException(), isNull);
        expect(find.text('36.5°C'), findsNothing);
        expect(cut(tester, '신길동 · 11시간 전'), isFalse);
      });
    });
  }

  testWidgets('#78 이름이 아주 길면 이름을 줄이고 시간은 남긴다', (tester) async {
    await mockNetworkImagesFor(() async {
      await show(tester, 360,
          author: '아주아주긴닉네임을쓰는우리동네이웃', location: '서울 영등포구 신길동');
      expect(tester.takeException(), isNull);
      expect(cut(tester, '신길동 · 11시간 전'), isFalse);
      expect(cut(tester, '아주아주긴닉네임을쓰는우리동네이웃'), isTrue);
    });
  });

  for (final image in ['', 'assets/images/cover_cafe.jpg']) {
    for (final scale in [1.3, 1.5, 2.0]) {
      testWidgets(
          '#78 360폭 글자 $scale배${image.isEmpty ? '' : ' 사진 글'}: 작성자 줄이 넘치지 않는다',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await mockNetworkImagesFor(() async {
          await show(tester, 360,
              author: '동네이웃_하늘', location: '서울 영등포구 신길동', image: image);
          expect(tester.takeException(), isNull);
          expect(find.text('동네이웃_하늘'), findsOneWidget);
        });
      });
    }
  }
}
