import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';
import 'package:oomu_app/ui/oomu_section_header.dart';
import 'package:oomu_app/utils/korean_text.dart';
import 'package:oomu_app/utils/meetup_schedule.dart';
import 'package:oomu_app/widgets/balanced_heading.dart';

// 12/11 피클 UI 지적 10건 중 코드로 확인할 수 있는 것들의 회귀 테스트.
void main() {
  group('지적 9번: 문구', () {
    test("'로/으로'를 받침에 맞게 붙인다", () {
      expect(KoreanText.withRo('마포구 서교동'), '마포구 서교동으로');
      expect(KoreanText.withRo('홍대'), '홍대로');
      expect(KoreanText.withRo('서울'), '서울로'); // ㄹ 받침은 '로'
      expect(KoreanText.withRo('GS25'), 'GS25(으)로');
    });

    test('시작과 끝이 같은 기간은 하루로 줄인다', () {
      expect(KoreanText.compactPeriod('2026.12.13~2026.12.13'), '2026.12.13');
      expect(KoreanText.compactPeriod(' 2026.12.13 ~ 2026.12.13 '), '2026.12.13');
      expect(KoreanText.compactPeriod('2026.12.13~2026.12.20'),
          '2026.12.13~2026.12.20');
      expect(KoreanText.compactPeriod('상시 운영'), '상시 운영');
    });
  });

  group('지적 5번: 다른 날 모임의 오늘 번개 라벨', () {
    final now = DateTime(2026, 12, 12, 10);
    test('오늘 시작이면 그대로, 다른 날이면 번개', () {
      expect(
          MeetupSchedule.displayCategory('오늘 번개',
              startsAt: DateTime(2026, 12, 12, 19), now: now),
          '오늘 번개');
      expect(
          MeetupSchedule.displayCategory('오늘 번개',
              startsAt: DateTime(2026, 12, 13, 19), now: now),
          '번개');
    });

    test('시작 시각을 모르거나 다른 분류면 그대로', () {
      expect(MeetupSchedule.displayCategory('오늘 번개', now: now), '오늘 번개');
      expect(
          MeetupSchedule.displayCategory('일상 & 푸드',
              startsAt: DateTime(2026, 12, 20), now: now),
          '일상 & 푸드');
    });
  });

  testWidgets("지적 4번: 리스트 카드 날짜는 '20일(일)' 순서", (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 360,
          child: OomuMeetupCard.list(
            title: '제목',
            location: '선소1공원',
            hostName: '호스트',
            members: '1/4',
            startsAt: DateTime(2026, 12, 20, 19, 30),
          ),
        ),
      ),
    ));
    await tester.pump();
    final texts =
        tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '');
    expect(texts.any((s) => s.startsWith('20일(일)')), isTrue,
        reason: texts.join(' | '));
    expect(texts.any((s) => s.contains('일 20일')), isFalse);
  });

  testWidgets('지적 3번: 2줄을 넘는 제목도 어절 중간에서 끊기지 않고, 글자는 원문 그대로다 (12/14 실측 회귀)', (tester) async {
    for (final title in [
      '홍대 코인노래방 같이 가실 분 구해요 저녁 먹고 바로 이동',
      '퇴근 후 신길동 코인노래방 & 보드게임 스트레스 탈출',
      '연남동 감성 카페에서 소금빵 & 커피 한 잔 하실 분',
    ]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 150,
              child: BalancedHeading(title,
                  style: const TextStyle(fontSize: 16),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
      ));
      await tester.pump();
      // 글자는 원문 그대로(줄바꿈·제어 문자를 끼워 넣지 않는다)
      // (제목의 '&' 앞뒤 공백은 기존 규칙(#82)대로 비분리 공백으로 바뀌므로 그것만 같게 본다)
      final shown = find.byWidgetPredicate((w) =>
          w is Text && (w.data ?? '').replaceAll('\u00A0', ' ') == title);
      expect(shown, findsOneWidget);
      // 실제 그려진 줄 바꿈: 첫 줄은 어절 경계에서 끝난다.
      final paragraph = tester.renderObject<RenderParagraph>(shown);
      double topOf(int i) => paragraph
          .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
          .first
          .top;
      var end = 1;
      while (end < title.length && topOf(end) == topOf(0)) {
        end++;
      }
      bool boundary(String c) => c == ' ' || c == '\u00A0';
      expect(end < title.length, isTrue, reason: '이 폭에서는 두 줄 이상이어야 한다');
      expect(boundary(title[end]) || boundary(title[end - 1]), isTrue,
          reason: '"$title" 첫 줄이 어절 중간에서 끊김: ...${title.substring((end - 3).clamp(0, end), end)}|${title.substring(end, (end + 3).clamp(end, title.length))}');
    }
  });

  testWidgets('지적 3번 회귀: 줄 수 제한이 없는 제목은 어절 보호 때문에 줄 수가 늘지 않는다 (12/14 상세 360px)', (tester) async {
    const titles = [
      '퇴근 후 신길동 코인노래방 & 보드게임 스트레스 탈출 팟',
      '신길역 퇴근 후 로컬 숙성고기 & 시원한 하이볼 번개',
      '신길동 로스터리 카페에서 퇴근 후 커피 & 디저트 토크',
    ];
    int linesOf(WidgetTester t, Finder f) =>
        t.renderObject<RenderParagraph>(f).getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: t.widget<Text>(f).data!.length))
            .map((b) => b.top.round())
            .toSet()
            .length;
    for (final title in titles) {
      for (var width = 120.0; width <= 320.0; width += 20) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: BalancedHeading(title, style: const TextStyle(fontSize: 16)),
              ),
            ),
          ),
        ));
        await tester.pump();
        final shown = find.byWidgetPredicate(
            (w) => w is Text && (w.data ?? '').replaceAll('\u00A0', ' ') == title);
        final balanced = linesOf(tester, shown);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: Text(title, style: const TextStyle(fontSize: 16)),
              ),
            ),
          ),
        ));
        final plainLines = linesOf(tester, find.text(title));
        expect(balanced, lessThanOrEqualTo(plainLines + 1),
            reason: '"$title" 폭 $width: BalancedHeading $balanced줄 > 기본 $plainLines줄+1');
      }
    }
  });

  testWidgets('지적 10번: 짧은 action 옆 섹션 제목이 한 줄로 남는다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320, // 360px 화면에서 좌우 여백 20 을 뺀 폭
            child: OomuSectionHeader(
              title: '모임 장소 & 지도',
              padding: EdgeInsets.zero,
              action: Text('1.2km'),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    final titleSize = tester.getSize(find.text('모임 장소 & 지도'));
    // 한 줄 높이(18 × 1.35)의 1.5배보다 작으면 꺾이지 않은 것.
    expect(titleSize.height, lessThan(18 * 1.35 * 1.5));
  });
}
