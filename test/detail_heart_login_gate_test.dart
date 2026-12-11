import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/utils/global_data.dart';

// #31 상세의 찜 하트도 비로그인이면 찜하지 않고 로그인 안내를 띄운다.
Map<String, dynamic> _meetup() => {
      'id': 'meetup_detail_heart_01',
      'title': '상세 하트 확인 번개',
      'location': '전남 여수시 화장동',
      'time': '일정 협의',
      'schedule': '이번 주말 오후 2시',
      'category': '카페·디저트',
      'imageUrl': 'assets/images/cover_salt_bread.jpg',
      'host': '화장동베이커',
      'hostAvatar': 'profiles/초연.png',
      'hostManner': 42.5,
      'members': 2,
      'maxMembers': 4,
      'memberList': ['초연', '지연'],
      'description': '하트 로그인 게이트 확인용',
      'fee': '각자 주문',
      'cost': '각자 주문 (1/N)',
    };

void main() {
  setUp(() => globalData.savedMeetups.value = []);
  tearDown(() {
    globalData.savedMeetups.value = [];
    globalData.currentUserId.value = 'guest';
  });

  testWidgets('비로그인이면 상세 하트(위·아래 모두)가 찜 대신 로그인 안내를 띄운다', (tester) async {
    globalData.currentUserId.value = 'guest';
    await tester.pumpWidget(MaterialApp(home: OOMUDetailScreen(meetup: _meetup())));
    await tester.pumpAndSettle();

    final hearts = find.byIcon(Icons.favorite_border_rounded);
    expect(hearts, findsWidgets);
    await tester.ensureVisible(hearts.last);
    await tester.tap(hearts.last);
    await tester.pumpAndSettle();
    expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
    expect(globalData.isFavorite('meetup_detail_heart_01'), isFalse);
    expect(find.byIcon(Icons.favorite), findsNothing);
  });

  testWidgets('로그인 상태면 상세 하트가 기존처럼 찜한다', (tester) async {
    globalData.currentUserId.value = 'user_detail_heart';
    await tester.pumpWidget(MaterialApp(home: OOMUDetailScreen(meetup: _meetup())));
    await tester.pumpAndSettle();
    final hearts = find.byIcon(Icons.favorite_border_rounded);
    await tester.ensureVisible(hearts.last);
    await tester.tap(hearts.last);
    await tester.pump();
    expect(globalData.isFavorite('meetup_detail_heart_01'), isTrue);
    await tester.pump(const Duration(seconds: 3));
  });
}
