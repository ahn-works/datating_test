import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/chat_screen.dart';
import 'package:oomu_app/services/chat_repository.dart';

import 'oomu_chat_navigation_test.dart' show FakeChatRepository;

/// #149 — 제목 뒤의 Spacer 가 남는 폭을 반씩 가져가 제목이 일찍 잘리고
/// 시간이 줄마다 다른 자리에 놓였다.
class _Rooms extends FakeChatRepository {
  _Rooms(this.list);
  final List<ChatData> list;

  @override
  Stream<List<ChatData>> rooms(String uid) => Stream.value(list);
}

ChatData _room(String id, String title, String time) => {
      'id': id,
      'title': title,
      'lastTime': time,
      'participants': ['a', 'b'],
    };

const _long = '연남 보드게임 같이 할 사람 모여요 이번 주말 저녁';

Future<void> _show(WidgetTester tester, Size size, {double scale = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: ChatScreen(
      isEmbedded: true,
      repository: _Rooms([
        _room('a', '러닝', '어제'),
        _room('b', _long, '오전 9:00'),
      ]),
      meetupStart: (_) async => null,
    ),
  ));
  await tester.pump();
  await tester.pump();
}

void main() {
  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets('$width: 시간은 오른쪽 끝에 맞고 제목은 시간 앞까지 쓴다', (tester) async {
      await _show(tester, Size(width, 844));

      for (final time in ['어제', '오전 9:00']) {
        expect(tester.getTopRight(find.text(time)).dx,
            moreOrLessEquals(width - 20, epsilon: 0.5),
            reason: time);
      }
      // 긴 제목: 제목 → 인원 → 시간 사이에 빈자리가 남지 않는다.
      final count = find.text('2').last;
      final gap = tester.getTopLeft(find.text('오전 9:00')).dx -
          tester.getTopRight(count).dx;
      expect(gap, lessThanOrEqualTo(12));
      // 짧은 제목: 인원 수는 제목 바로 뒤에 붙는다.
      final shortGap = tester.getTopLeft(find.text('2').first).dx -
          tester.getTopRight(find.text('러닝')).dx;
      expect(shortGap, lessThanOrEqualTo(4.5));
    });
  }

  testWidgets('360 큰 글자(1.4배)에서도 넘치지 않는다', (tester) async {
    await _show(tester, const Size(360, 844), scale: 1.4);
    expect(tester.takeException(), isNull);
    expect(tester.getTopRight(find.text('오전 9:00')).dx,
        moreOrLessEquals(340, epsilon: 0.5));
  });
}
