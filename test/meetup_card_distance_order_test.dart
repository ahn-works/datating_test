import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';

// 홈 카드 글줄 계약(#34 + 12/14 대표님 지적: 제목 줄바꿈·장소 잘림)
// - 시간·거리는 한 줄, 장소는 따로 한 줄(길면 2줄까지)이라 거리도 장소도 가려지지 않는다.
// - 하트가 있어도 제목·시간·장소 줄 너비는 하트가 없을 때와 같다(하트는 인원 줄 빈자리에 둔다).
void main() {
  const place = '서울 마포구 서교동 홍대입구역 근처 아주 긴 장소 이름 카페';

  Future<void> pumpCard(WidgetTester tester, Widget card, {double width = 360}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(width: width, child: card)),
    ));
    await tester.pump();
  }

  Finder textContaining(String s) =>
      find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains(s));

  for (final list in [false, true]) {
    final name = list ? '리스트 카드' : '블록 카드';
    Widget build({VoidCallback? onFav, String loc = place}) => list
        ? OomuMeetupCard.list(
            title: '제목', date: '2026-12-20 19:30', location: loc, hostName: '호스트',
            members: '1/4', infoBadge: '120m · 도보 2분', onFavoriteTap: onFav)
        : OomuMeetupCard(
            title: '제목', date: '2026-12-20 19:30', location: loc, hostName: '호스트',
            members: '1/4', infoBadge: '120m · 도보 2분', onFavoriteTap: onFav);

    testWidgets('$name: 거리는 시간과 한 줄, 장소는 따로 한 줄이다', (tester) async {
      await pumpCard(tester, build());
      final when = tester.widget<Text>(textContaining('도보 2분')).data!;
      expect(when.contains('서교동'), isFalse, reason: '장소가 시간·거리 줄에 섞이면 말줄임에 가려진다');
      expect(when.contains('19:30') || when.contains('7시') || when.contains('오후'), isTrue);
      expect(textContaining('서교동'), findsOneWidget);
    });

    testWidgets('$name: 긴 장소도 한 줄에서 잘리지 않고 최대 2줄까지 보인다', (tester) async {
      await pumpCard(tester, build());
      final p = tester.renderObject<RenderParagraph>(textContaining('서교동'));
      expect(p.didExceedMaxLines, isFalse, reason: '이 길이의 장소는 2줄 안에 다 보여야 한다');
    });
  }

  // 하트가 제목·장소를 좁히던 문제(#31 → 12/14 지적) 회귀 방지.
  testWidgets('리스트 카드: 하트가 있어도 제목·시간·장소 줄 너비가 줄지 않는다', (tester) async {
    Future<List<double>> widths({required bool heart}) async {
      await pumpCard(
        tester,
        OomuMeetupCard.list(
          title: '신길동 로스터리 카페에서 퇴근 후 커피 & 디저트 토크',
          date: '2026-12-20 19:30',
          location: place,
          hostName: '호스트',
          members: '2/4',
          infoBadge: '1.2km · 도보 19분',
          onFavoriteTap: heart ? () {} : null,
        ),
      );
      return [
        tester.getSize(textContaining('도보 19분')).width,
        tester.getSize(textContaining('서교동')).width,
        tester.getSize(find.byType(OomuMeetupCard)).width,
      ];
    }

    expect(await widths(heart: true), await widths(heart: false));
  });

  testWidgets('리스트 카드: 하트 터치 영역(44x44)이 장소 글자와 겹치지 않는다', (tester) async {
    await pumpCard(
      tester,
      OomuMeetupCard.list(
        title: '제목', date: '2026-12-20 19:30', location: place, hostName: '호스트',
        members: '2/4', infoBadge: '1.2km · 도보 19분', onFavoriteTap: () {}),
    );
    final heart = tester.getRect(find.byKey(const ValueKey('meetup_card_heart')));
    final placeRect = tester.getRect(textContaining('서교동'));
    expect(heart.width, greaterThanOrEqualTo(44));
    expect(heart.height, greaterThanOrEqualTo(44));
    expect(heart.top >= placeRect.bottom - 0.5, isTrue,
        reason: '하트 영역이 장소 글자 위로 올라오면 글자를 눌러도 하트가 눌린다');
  });
}
