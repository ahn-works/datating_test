import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/my_meetups.dart';
import 'package:oomu_app/widgets/my_past_meetups.dart';

/// 이슈 #153·#132: '참여 예정'은 다가오는 모임을 가까운 순으로, 지난 모임은 아래에 작게.
void main() {
  final now = DateTime(2026, 12, 24, 12);
  Map<String, dynamic> meetup(String id, String? kst, {String host = 'h'}) => {
        'id': id,
        'title': id,
        'hostUid': host,
        if (kst != null) 'scheduledAt': '$kst+09:00',
      };

  group('splitMyMeetups', () {
    test('시작한 모임은 지난 쪽, 나머지는 가까운 날짜부터', () {
      final r = splitMyMeetups([
        meetup('어제', '2026-12-23T19:00:00'),
        meetup('다음주', '2026-12-30T19:00:00'),
        meetup('방금 시작', '2026-12-24T11:59:00'),
        meetup('일정 협의', null),
        meetup('내일', '2026-12-25T11:00:00'),
        meetup('지난주', '2026-12-17T19:00:00'),
      ], now: now);
      expect(r.upcoming.map((m) => m['id']), ['내일', '다음주', '일정 협의']);
      expect(r.past.map((m) => m['id']), ['방금 시작', '어제', '지난주']);
    });

    test('일시가 없는 모임은 지난 모임으로 보지 않는다', () {
      final r = splitMyMeetups([meetup('a', null), meetup('b', null)], now: now);
      expect(r.past, isEmpty);
      expect(r.upcoming.map((m) => m['id']), ['a', 'b']);
    });
  });

  group('pendingCandidates', () {
    test('남이 열었고 아직 안 지났고 내가 멤버가 아닌 모임만 확인한다', () {
      final all = [
        meetup('후보', '2026-12-30T19:00:00'),
        meetup('지남', '2026-12-20T19:00:00'),
        meetup('내가 연', '2026-12-30T19:00:00', host: 'me'),
        meetup('방장 모름', '2026-12-30T19:00:00', host: ''),
        {
          ...meetup('참여 중', '2026-12-30T19:00:00'),
          'participantIds': ['me']
        },
      ];
      expect(
          pendingCandidates(all, uid: 'me', now: now).map((m) => m['id']),
          ['후보']);
    });
  });

  group('findPending', () {
    test('대기 중인 것만 고르고, 하나가 실패해도 나머지는 보여 준다', () async {
      final found = await findPending(['a', 'b', 'c', 'd'], (id) async {
        if (id == 'c') throw StateError('읽기 실패');
        return {'a': 'pending', 'b': 'approved', 'd': 'pending'}[id];
      });
      expect(found, {'a', 'd'});
    });

    testWidgets('응답이 없는 한 건 때문에 계속 기다리지 않는다', (tester) async {
      Set<String>? found;
      findPending(
          ['멈춤', 'a'],
          (id) => id == 'a'
              ? Future.value('pending')
              : Completer<String?>().future).then((v) => found = v);
      await tester.pump(const Duration(seconds: 10));
      expect(found, {'a'});
    });
  });

  testWidgets('지난 모임 줄: 개수와 이름을 보이고 누르면 그 모임을 돌려준다', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? got;
    final past = [
      {
        'title': '퇴근 후 아주 길고 긴 이름의 보드게임 모임입니다 여러분 모두 환영해요',
        'date': '12월 23일 저녁 7시',
        'location': '여수시 학동 어느 골목의 아주 긴 이름을 가진 카페',
        'imageUrl': 'assets/images/cover_food.jpg'
      },
      {'title': '주말 영화', 'date': '12월 20일', 'location': '여수시 화장동'},
    ];
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
            size: Size(360, 800), textScaler: TextScaler.linear(1.6)),
        child: Scaffold(
            body: MyPastMeetups(meetups: past, onTap: (m) => got = m)),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('지난 모임 2'), findsOneWidget);
    expect(find.text('12월 20일 · 여수시 화장동'), findsOneWidget);
    await tester.tap(find.text('주말 영화'));
    expect(got, past[1]);
  });
}
