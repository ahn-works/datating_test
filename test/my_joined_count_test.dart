import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_my_trips_screen.dart';
import 'package:oomu_app/utils/meetup_member_helper.dart';

// 이슈 #30: MY '참여한 모임' 숫자가 항상 0 / '내 모임' 뒤로가기 없음 + 하단 탭이 '동네모임'으로 표시
void main() {
  group('참여한 모임 개수(내 모임 > 참여 예정 탭과 같은 기준)', () {
    Map<String, dynamic> m(String id,
            {String host = 'h', List<String> members = const [],
            List<String> participantIds = const [], String? hostName}) =>
        {
          'id': id,
          'hostUid': host,
          'host': hostName ?? '호스트',
          'members': members,
          'participantIds': participantIds,
        };

    test('내가 멤버인 남의 모임만 센다', () {
      final list = [
        m('a', members: ['me', 'h'], participantIds: ['me', 'h']),
        m('b', participantIds: ['me', 'h']),
        m('c', members: ['x']),
      ];
      expect(MeetupMemberHelper.countJoinedAsGuest(list, uid: 'me'), 2);
    });

    test('내가 연 모임(호스트)은 참여한 모임에 넣지 않는다', () {
      final list = [m('a', host: 'me', members: ['me'], participantIds: ['me'])];
      expect(MeetupMemberHelper.countJoinedAsGuest(list, uid: 'me'), 0);
    });

    test('나간 방은 센다고 하지 않는다', () {
      final list = [m('a', participantIds: ['me']), m('b', participantIds: ['me'])];
      expect(
          MeetupMemberHelper.countJoinedAsGuest(list,
              uid: 'me', isLeft: (id) => id == 'b'),
          1);
    });

    test('같은 모임이 두 번 들어와도 한 번만 센다', () {
      final list = [m('a', participantIds: ['me']), m('a', members: ['me'])];
      expect(MeetupMemberHelper.countJoinedAsGuest(list, uid: 'me'), 1);
    });

    test('로그인 전(uid 비어 있음)은 0', () {
      expect(MeetupMemberHelper.countJoinedAsGuest([m('a', participantIds: ['x'])], uid: ''), 0);
    });
  });

  testWidgets('내 모임 화면에 뒤로가기 버튼이 있고 하단 탭은 마이페이지가 선택돼 있다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => Navigator.push(ctx,
                MaterialPageRoute(builder: (_) => const OOMUMyTripsScreen())),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('뒤로'), findsOneWidget);
    final nav = tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar));
    expect(nav.currentIndex, 4);

    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.text('열기'), findsOneWidget);
  });
}
