import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/community_post_detail_screen.dart';
import 'package:oomu_app/screens/home/home_community_section.dart';
import 'package:oomu_app/ui/oomu_avatar.dart';
import 'package:oomu_app/utils/app_image.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';
import 'package:oomu_app/widgets/keep_all_text.dart';

// 이슈 #46(터치 영역 44×44 미만)·#47(한글 어절 중간 줄바꿈) 회귀 테스트.
// 테스트 글꼴(Ahem)은 모든 글자가 정사각형이라 폭 계산이 정확하다.
void main() {
  const style = TextStyle(fontSize: 10);

  // 화면에 실제로 그려진 줄 단위 글자를 돌려준다.
  List<String> renderedLines(WidgetTester tester, Finder f) {
    final rp = tester.renderObject<RenderParagraph>(f);
    final text = rp.text.toPlainText();
    final p = TextPainter(
        text: rp.text,
        textDirection: TextDirection.ltr,
        textAlign: rp.textAlign,
        textScaler: rp.textScaler)
      ..layout(maxWidth: rp.size.width);
    final lines = <String>[];
    var start = 0;
    while (start < text.length) {
      if (text[start] == '\n') {
        start++;
        continue;
      }
      final end = p.getLineBoundary(TextPosition(offset: start)).end;
      if (end <= start) break;
      lines.add(text.substring(start, end).replaceAll('\n', '').trimRight());
      start = end;
    }
    return lines;
  }

  group('#47 한글 어절 중간 줄바꿈', () {
    testWidgets('보통 Text 는 어절 중간에서 끊긴다(버그 재현)', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
              width: 100,
              child: Text('여러분 계획을 정하실까요 오늘도 즐거운 하루', style: style)),
        ),
      ));
      final words = '여러분 계획을 정하실까요 오늘도 즐거운 하루'.split(' ');
      final lines = renderedLines(tester, find.byType(Text));
      expect(lines.every((l) => l.split(' ').every(words.contains)), isFalse,
          reason: '이 폭에서는 기본 Text 가 어절을 자른다');
    });

    for (final width in [70.0, 100.0, 130.0, 160.0]) {
      testWidgets('KeepAllText 는 폭 $width 에서 줄 끝이 항상 띄어쓰기다', (tester) async {
        const body = '다음 주 토요일에 성수동에서 같이 보드게임 하실 분 계신가요 '
            '인원은 여섯 명이고 장소는 제가 예약해 둘게요';
        await tester.pumpWidget(MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: const KeepAllText(body, style: style)),
          ),
        ));
        final words = body.split(' ');
        final lines = renderedLines(tester, find.byType(Text));
        expect(lines.length, greaterThan(1));
        for (final line in lines) {
          for (final w in line.split(' ').where((w) => w.isNotEmpty)) {
            // 가장 긴 어절(7글자=70px)보다 좁은 폭은 어쩔 수 없이 자르므로 70 은 제외
            if (width >= 80) expect(words, contains(w), reason: '줄 "$line" 의 "$w"');
          }
        }
        // 원문 데이터는 그대로: 줄바꿈만 들어갔다
        final shown = tester.widget<Text>(find.byType(Text)).data!;
        expect(shown.replaceAll('\n', ' '), body);
      });
    }

    testWidgets('문단(\\n)을 유지하고 빈 글·한 어절도 안전하다', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Column(children: [
          SizedBox(width: 90, child: KeepAllText('첫째 문단입니다\n\n둘째 문단', style: style)),
          SizedBox(width: 90, child: KeepAllText('', style: style)),
          SizedBox(width: 90, child: KeepAllText('하나', style: style)),
        ]),
      ));
      final shown = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList();
      expect(shown[0]!.contains('\n\n'), isTrue);
      expect(shown[1], '');
      expect(shown[2], '하나');
      expect(tester.takeException(), isNull);
    });

    testWidgets('이미지 실패 문구가 "못했/어요" 로 끊기지 않는다', (tester) async {
      // 존재하지 않는 에셋 → appNetImage 의 실패 자리표시가 그려진다
      await tester.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: appNetImage('assets/images/__missing__.png',
              fallback: 'assets/images/__missing__.png', width: 100, height: 100),
        ),
      ));
      await tester.pump();
      await tester.pump();
      final f = find.byWidgetPredicate((w) =>
          w is Text &&
          w.data != null &&
          w.data!.replaceAll('\n', ' ') == '이미지를 불러오지 못했어요');
      expect(f, findsOneWidget);
      final words = ['이미지를', '불러오지', '못했어요'];
      final lines = renderedLines(tester, f);
      expect(lines.length, greaterThan(1));
      for (final l in lines) {
        for (final w in l.split(' ')) {
          expect(words, contains(w), reason: '줄 "$l"');
        }
      }
    });

    testWidgets('상세 화면의 본문·댓글이 360px 에서 어절 중간에 끊기지 않는다', (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        const content = '이번 주말에 한강에서 같이 러닝하고 브런치 먹으면서 다음 시즌 계획을 정하실까요 '
            '편하게 오세요';
        const comment = '저는 토요일 아침 8시 열한 시 사이면 언제든 괜찮아요 시즌 끝나면 같이 가요';
        await tester.pumpWidget(MaterialApp(
          theme: OomuUiHelpers.buildTheme(),
          home: const CommunityPostDetailScreen(post: {
            'id': 'wrap_test_post',
            'category': '동네질문',
            'title': '제목',
            'content': content,
            'author': '민서',
            'likes': 0,
            'commentList': [
              {'id': 'c1', 'author': '이웃', 'content': comment, 'time': '1분 전'}
            ],
          }),
        ));
        await tester.pump();
        for (final original in [content, comment]) {
          final f = find.byWidgetPredicate((w) =>
              w is Text &&
              w.data != null &&
              w.data!.replaceAll('\n', ' ') == original);
          expect(f, findsOneWidget);
          final words = original.split(' ');
          for (final line in renderedLines(tester, f)) {
            for (final w in line.split(' ').where((w) => w.isNotEmpty)) {
              expect(words, contains(w), reason: '줄 "$line"');
            }
          }
        }
        await tester.binding.setSurfaceSize(null);
      });
    });
  });

  group('#46 터치 영역 44×44', () {
    // 웹·데스크톱처럼 Material 이 탭 영역을 줄이는 환경(배포본 측정 40×40)을 그대로 재현한다.
    ThemeData shrink() => OomuUiHelpers.buildTheme()
        .copyWith(materialTapTargetSize: MaterialTapTargetSize.shrinkWrap);

    void expectTap(WidgetTester tester, Finder f, String name) {
      expect(f, findsWidgets, reason: name);
      final s = tester.getSize(f.first);
      expect(s.width, greaterThanOrEqualTo(44), reason: '$name 폭 $s');
      expect(s.height, greaterThanOrEqualTo(44), reason: '$name 높이 $s');
    }

    Finder tapAncestor(Finder of, Type type) =>
        find.ancestor(of: of, matching: find.byType(type));

    for (final size in [const Size(360, 800), const Size(390, 844), const Size(430, 932)]) {
      testWidgets('목록 카드 ⋯·아바타·좋아요·댓글이 ${size.width.toInt()}px 에서 44×44 이상',
          (tester) async {
        await mockNetworkImagesFor(() async {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpWidget(MaterialApp(
            theme: shrink(),
            home: const Scaffold(
              body: HomeCommunitySection(
                currentLocation: '여수 화장동',
                initialPosts: [
                  {
                    'id': 'touch_post_1',
                    'category': '동네질문',
                    'tag': '산책',
                    'title': '오늘 저녁 산책 같이 하실 분',
                    'content': '산책하실 이웃분 환영합니다.',
                    'author': '김민서',
                    'location': '여수 화장동',
                    'likes': 3,
                    'comments': 2,
                  }
                ],
              ),
            ),
          ));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expectTap(tester, tapAncestor(find.byIcon(Icons.more_horiz), InkWell), '⋯');
          // 가장 가까운 GestureDetector = 그 버튼 자신(카드 전체가 아님)
          final cardAvatar = find.byWidgetPredicate(
              (w) => w is OomuAvatar && w.radius == 10); // 카드 작성자(작성 칸 아바타 제외)
          final avatarTap = tapAncestor(cardAvatar, GestureDetector);
          expectTap(tester, avatarTap, '작성자 아바타');
          expect(tester.getSize(avatarTap.first).width, lessThan(100));
          final like = tapAncestor(find.byIcon(Icons.favorite_border_rounded), GestureDetector);
          expectTap(tester, like, '좋아요');
          expect(tester.getSize(like.first).width, lessThan(120));
          final cmt = tapAncestor(find.byIcon(Icons.chat_bubble_outline_rounded), GestureDetector);
          expectTap(tester, cmt, '댓글');
          expect(tester.getSize(cmt.first).width, lessThan(120));
          // 보이는 크기는 그대로
          expect(tester.getSize(cardAvatar), const Size(20, 20));
          expect(tester.getSize(find.byIcon(Icons.more_horiz)), const Size(20, 20));
          await tester.binding.setSurfaceSize(null);
        });
      });
    }

    testWidgets('상세 앱바 뒤로가기·⋮·공유, 작성자·댓글 아바타가 44×44 이상', (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        await tester.pumpWidget(MaterialApp(
          theme: shrink(),
          home: const CommunityPostDetailScreen(post: {
            'id': 'touch_post_2',
            'category': '동네질문',
            'title': '제목',
            'content': '본문',
            'author': '민서',
            'likes': 0,
            'commentList': [
              {'id': 'c1', 'author': '이웃', 'content': '댓글', 'time': '1분 전'}
            ],
          }),
        ));
        await tester.pump();
        expectTap(tester, find.byTooltip('뒤로가기'), '뒤로가기');
        expectTap(tester, find.byTooltip('게시글 더보기'), '⋮');
        expectTap(tester, find.byTooltip('게시글 공유'), '공유');
        final avatars = tapAncestor(find.byType(OomuAvatar), GestureDetector);
        expect(avatars, findsNWidgets(2));
        for (final e in avatars.evaluate()) {
          final s = tester.getSize(find.byWidget(e.widget));
          expect(s.width, greaterThanOrEqualTo(44));
          expect(s.height, greaterThanOrEqualTo(44));
        }
        expect(tester.getSize(find.byType(OomuAvatar).first), const Size(40, 40));
        expect(tester.getSize(find.byType(OomuAvatar).last), const Size(32, 32));
        await tester.binding.setSurfaceSize(null);
      });
    });
  });
}
