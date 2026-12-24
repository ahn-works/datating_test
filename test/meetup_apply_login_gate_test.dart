import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/utils/global_data.dart';

// #33 비로그인 상태에서 '참여 신청하기' 를 누르면 신청 시트 대신 로그인 안내가 떠야 한다.
Map<String, dynamic> _meetup() => {
      'id': 'meetup_gate_test_01',
      'title': '로그인 게이트 테스트 모임',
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
      'description': '로그인 게이트 확인용',
      'fee': '각자 주문',
      'cost': '각자 주문 (1/N)',
    };

Future<void> _tapApply(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(home: OOMUDetailScreen(meetup: _meetup())));
  await tester.pumpAndSettle();
  final apply = find.text('참여 신청하기');
  expect(apply, findsOneWidget);
  await tester.ensureVisible(apply);
  await tester.tap(apply);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => globalData.currentUserId.value = 'guest');

  testWidgets('비로그인이면 신청 시트 대신 로그인 안내가 뜬다', (tester) async {
    globalData.currentUserId.value = 'guest';
    await _tapApply(tester);

    expect(find.text('로그인이 필요한 서비스예요'), findsOneWidget);
    expect(find.text('로그인하기'), findsOneWidget);
    expect(find.text('참여 신청 메시지'), findsNothing);
  });

  testWidgets('로그인 상태면 기존처럼 신청 시트가 뜬다', (tester) async {
    globalData.currentUserId.value = 'user_gate_test';
    await _tapApply(tester);

    expect(find.text('참여 신청 메시지'), findsOneWidget);
    expect(find.text('로그인이 필요한 서비스예요'), findsNothing);
  });
}
