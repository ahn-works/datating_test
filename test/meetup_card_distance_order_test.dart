import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_meetup_card.dart';

// #34: 홈 카드 한 줄(시간 · 거리 · 장소)에서 장소가 길어도 거리가 말줄임에 가려지면 안 된다.
// 말줄임은 줄 끝에서 생기므로 거리는 장소보다 앞에 둔다.
void main() {
  Future<String> metaText(WidgetTester tester, Widget card) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 360, child: card),
      ),
    ));
    await tester.pump();
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .where((s) => s.contains('도보 2분'))
        .toList();
    expect(texts, hasLength(1), reason: '거리가 들어간 한 줄을 찾지 못했다');
    return texts.single;
  }

  const place = '서울 마포구 서교동 홍대입구역 근처 아주 긴 장소 이름 카페';

  testWidgets('블록 카드: 거리가 장소보다 앞에 온다', (tester) async {
    final text = await metaText(
      tester,
      const OomuMeetupCard(
        title: '제목',
        date: '2026-12-20 19:30',
        location: place,
        hostName: '호스트',
        members: '1/4',
        infoBadge: '120m · 도보 2분',
      ),
    );
    expect(text.indexOf('120m · 도보 2분'), lessThan(text.indexOf('서교동')));
  });

  testWidgets('리스트 카드: 거리가 장소보다 앞에 온다', (tester) async {
    final text = await metaText(
      tester,
      const OomuMeetupCard.list(
        title: '제목',
        date: '2026-12-20 19:30',
        location: place,
        hostName: '호스트',
        members: '1/4',
        infoBadge: '120m · 도보 2분',
      ),
    );
    expect(text.indexOf('120m · 도보 2분'), lessThan(text.indexOf('서교동')));
  });

  // 360px 실측에서 리스트 카드 하트가 글 영역을 좁혀 거리가 `…`로 잘렸다(#31).
  // 하트가 있어도 시간·거리·장소 줄 너비는 하트가 없을 때와 같아야 한다.
  testWidgets('리스트 카드: 하트가 있어도 거리 줄 너비가 줄지 않는다', (tester) async {
    Future<double> metaWidth({required bool heart}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: OomuMeetupCard.list(
              title: '제목이 조금 긴 러닝 모임 제목 확인',
              date: '2026-12-20 09:00',
              location: place,
              hostName: '호스트',
              members: '1/4',
              infoBadge: '1.6km · 차량 약 4분',
              onFavoriteTap: heart ? () {} : null,
            ),
          ),
        ),
      ));
      await tester.pump();
      final f = find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').contains('차량 약 4분'));
      return tester.getSize(f).width;
    }

    final without = await metaWidth(heart: false);
    final withHeart = await metaWidth(heart: true);
    expect(withHeart, without);
  });
}
