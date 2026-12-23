import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/chat_screen.dart';
import 'package:oomu_app/screens/oomu_chat_room_screen.dart';
import 'package:oomu_app/services/chat_repository.dart';
import 'package:oomu_app/utils/meetup_schedule.dart';

import 'oomu_chat_navigation_test.dart' show FakeChatRepository;

/// #146 '다가오는 모임' 카드는 날짜와 상관없이 마지막에 대화한 방을 보여 줬다.
/// A안: 남은 모임 중 가장 가까운 것만 보여 주고, 없으면 카드를 숨긴다.
class _Rooms extends FakeChatRepository {
  _Rooms(this.list);
  final List<ChatData> list;

  @override
  Stream<List<ChatData>> rooms(String uid) => Stream.value(list);
}

ChatData _room(String id, String title) => {
      'id': id,
      'meetupId': id,
      'title': title,
      'participants': ['a', 'b'],
    };

/// 오늘부터 [offset]일 뒤(한국 시각 벽시계 값).
DateTime _day(int offset, int hour, [int minute = 0]) {
  final n = MeetupSchedule.kstNow();
  return DateTime(n.year, n.month, n.day + offset, hour, minute);
}

Future<void> _show(WidgetTester tester, List<ChatData> rooms,
    Future<DateTime?> Function(String id) meetupStart) async {
  await tester.pumpWidget(MaterialApp(
    home: ChatScreen(
        isEmbedded: true,
        repository: _Rooms(rooms),
        meetupStart: meetupStart),
  ));
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

void main() {
  final rooms = [
    _room('past', '지난 모임'),
    _room('far', '먼 모임'),
    _room('near', '가까운 모임'),
  ];

  testWidgets('가장 가까운 남은 모임을 날짜와 함께 보여 주고, 누르면 그 방이 열린다', (tester) async {
    final starts = {
      'past': _day(-1, 17),
      'far': _day(10, 17),
      'near': _day(3, 17),
    };
    await _show(tester, rooms, (id) async => starts[id]);

    final label = MeetupSchedule.formatLabel(_day(3, 17));
    expect(find.text(label), findsOneWidget);
    expect(find.text('가까운 모임 · 멤버 2명'), findsOneWidget);
    expect(find.text('다가오는 모임 · 실시간 모임톡'), findsNothing);

    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
        tester.widget<OOMUChatScreen>(find.byType(OOMUChatScreen)).chatRoomId,
        'near');
  });

  testWidgets('남은 모임이 없으면 카드가 없고 목록은 그대로다', (tester) async {
    final starts = {'past': _day(-1, 17), 'far': _day(-10, 17)};
    await _show(tester, rooms, (id) async => starts[id]);

    expect(find.byIcon(Icons.groups_rounded), findsNothing);
    expect(find.text('전체 대화'), findsOneWidget);
    for (final title in ['지난 모임', '먼 모임', '가까운 모임']) {
      expect(find.text(title), findsOneWidget);
    }
  });

  testWidgets('시각을 모르는 일정은 날짜만 보여 준다', (tester) async {
    final at = _day(2, 23, 59);
    await _show(tester, rooms, (id) async => id == 'near' ? at : null);

    expect(
        find.text(
            '${at.month}월 ${at.day}일(${MeetupSchedule.weekdays[at.weekday - 1]})'),
        findsOneWidget);
  });

  testWidgets('모임 정보를 못 읽어도 카드만 빠지고 목록은 보인다', (tester) async {
    await _show(tester, rooms, (id) async => throw StateError('offline'));

    expect(find.byIcon(Icons.groups_rounded), findsNothing);
    expect(find.text('전체 대화'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('오늘이라도 이미 지난 시각이면 안 보여 준다(한국 시각 기준)', (tester) async {
    final at = MeetupSchedule.kstNow().subtract(const Duration(hours: 1));
    await _show(tester, rooms, (id) async => id == 'near' ? at : null);

    expect(find.byIcon(Icons.groups_rounded), findsNothing);
  });

  testWidgets('방 번호와 모임 번호가 다르면 모임 번호로 읽는다', (tester) async {
    final room = {..._room('room-1', '번개 방'), 'meetupId': 'm-1'};
    await _show(
        tester, [room], (id) async => id == 'm-1' ? _day(2, 18) : null);

    expect(find.text(MeetupSchedule.formatLabel(_day(2, 18))), findsOneWidget);
  });

  testWidgets('화면을 다시 그려도 방마다 한 번만 읽는다', (tester) async {
    final asked = <String>[];
    await _show(tester, rooms, (id) {
      asked.add(id);
      return Completer<DateTime?>().future;
    });
    await tester.tap(find.text('대화방 이름 검색'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '모임');
    await tester.pump();

    expect(asked..sort(), ['far', 'near', 'past']);
  });

  testWidgets('다 읽기 전에는 카드를 띄우지 않는다(먼 모임이 떴다 바뀌지 않게)', (tester) async {
    final near = Completer<DateTime?>();
    await _show(
        tester,
        rooms,
        (id) => id == 'near'
            ? near.future
            : Future.value(id == 'far' ? _day(10, 17) : null));

    expect(find.byIcon(Icons.groups_rounded), findsNothing);

    near.complete(_day(3, 17));
    await tester.pump();
    await tester.pump();
    expect(find.text('가까운 모임 · 멤버 2명'), findsOneWidget);
  });

  testWidgets('한 방을 못 읽어도 다른 방의 모임은 카드에 뜬다', (tester) async {
    await _show(tester, rooms, (id) async {
      if (id == 'far') throw StateError('offline');
      return id == 'near' ? _day(3, 17) : null;
    });

    expect(find.text('가까운 모임 · 멤버 2명'), findsOneWidget);
  });
}
