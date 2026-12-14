import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/my_page_screen.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/screens/oomu_my_trips_screen.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';
import 'package:oomu_app/utils/global_data.dart';

// #50 마감된 모임 상세의 하단 버튼 / #54 '내 모임' 탭 밑줄 색, MY 맨 아래 여백
Map<String, dynamic> _closedMeetup() => {
      'id': 'meetup_closed_test_01',
      'title': '마감된 테스트 모임',
      'location': '전남 여수시 화장동',
      'schedule': '이번 주말 오후 2시',
      'category': '카페·디저트',
      'imageUrl': 'assets/images/cover_salt_bread.jpg',
      'host': '화장동베이커',
      'members': 4,
      'maxMembers': 4,
      'memberList': ['초연', '지연'],
      'isClosed': true,
      'description': '마감 확인용',
    };

void main() {
  tearDown(() => globalData.currentUserId.value = 'guest');

  for (final uid in ['guest', 'user_closed_test']) {
    testWidgets('마감 모임($uid): 버튼 문구가 마감으로 보이고 누르면 안내가 뜬다', (tester) async {
      globalData.currentUserId.value = uid;
      await tester.pumpWidget(
          MaterialApp(home: OOMUDetailScreen(meetup: _closedMeetup())));
      await tester.pumpAndSettle();

      expect(find.text('참여 신청하기'), findsNothing);
      final closed = find.text('모집이 마감됐어요');
      expect(closed, findsOneWidget);

      await tester.tap(closed);
      await tester.pump();

      // 안내 토스트(스낵바) 가 뜨고, 로그인 안내·신청 시트는 뜨지 않는다.
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('로그인이 필요한 서비스예요'), findsNothing);
      expect(find.text('참여 신청 메시지'), findsNothing);
    });
  }

  testWidgets("'내 모임' 탭 밑줄은 주황(warning)이 아니라 브랜드 색이다", (tester) async {
    await tester.pumpWidget(const MaterialApp(home: OOMUMyTripsScreen()));
    await tester.pump();
    final bar = tester.widget<TabBar>(find.byType(TabBar));
    expect(bar.indicatorColor, OomuTokens.coral);
    expect(bar.indicatorColor, isNot(OomuTokens.warning));
  });

  testWidgets('MY 맨 아래 여백 = 하단 바 높이 + 안전 영역 + 16', (tester) async {
    late double h;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        // 하단 바(떠 있는 메뉴바) + 안전 영역이 padding.bottom 에 합쳐진 상태
        data: const MediaQueryData(padding: EdgeInsets.only(bottom: 100)),
        child: Builder(builder: (context) {
          h = myPageBottomSpacerHeight(context);
          return const SizedBox();
        }),
      ),
    ));
    expect(h, 116);
  });
}
