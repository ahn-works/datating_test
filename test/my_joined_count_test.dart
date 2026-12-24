import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_my_trips_screen.dart';
import 'package:oomu_app/utils/meetup_member_helper.dart';

// 이슈 #30: MY '참여한 모임' 숫자가 항상 0 / '내 모임' 뒤로가기 없음 + 하단 탭이 '동네모임'으로 표시
void main() {
  group('MY 참여한 모임 개수(남의 모임 참여 + 내가 연 모임)', () {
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
      expect(MeetupMemberHelper.countJoinedMeetups(list, uid: 'me'), 2);
    });

    // 대표님 결정 2026-12-24: 직접 연 모임도 '참여한 모임' 숫자에 합산한다.
    test('내가 연 모임(호스트)도 합산하고, 참여와 겹치면 한 번만 센다', () {
      final list = [
        m('a', host: 'me', members: ['me'], participantIds: ['me']),
        m('b', host: 'me'), // 참여자 목록에 호스트가 없는 옛 문서
        m('c', participantIds: ['me', 'h']),
        m('a', host: 'me'),
      ];
      expect(MeetupMemberHelper.countJoinedMeetups(list, uid: 'me'), 3);
    });

    test('uid 가 없는 옛 문서는 방장 닉네임으로 내 모임을 알아본다', () {
      final list = [m('a', host: '', hostName: '나')];
      expect(
          MeetupMemberHelper.countJoinedMeetups(list, uid: 'me', nick: '나'), 1);
    });

    test('참여 예정 탭 기준(isGuestMember)은 그대로 내가 연 모임을 뺀다', () {
      final mine = m('a', host: 'me', participantIds: ['me']);
      expect(MeetupMemberHelper.isGuestMember(mine, uid: 'me'), isFalse);
    });

    test('나간 방은 센다고 하지 않는다', () {
      final list = [m('a', participantIds: ['me']), m('b', participantIds: ['me'])];
      expect(
          MeetupMemberHelper.countJoinedMeetups(list,
              uid: 'me', isLeft: (id) => id == 'b'),
          1);
    });

    test('같은 모임이 두 번 들어와도 한 번만 센다', () {
      final list = [m('a', participantIds: ['me']), m('a', members: ['me'])];
      expect(MeetupMemberHelper.countJoinedMeetups(list, uid: 'me'), 1);
    });

    test('로그인 전(uid 비어 있음)은 0', () {
      expect(MeetupMemberHelper.countJoinedMeetups([m('a', participantIds: ['x'])], uid: ''), 0);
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
