import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/my_meetup_meta.dart';

const _longPlace = '전남 여수시 화장동 성산공원 장미원 앞 넓은 잔디 광장 입구';
const _longDate = '12월 27일(일) 오전 11시 30분';

// 카드 안쪽 폭 = 화면 폭 - 좌우 여백 48 - 카드 안 여백 40 - 테두리 2.
Future<void> _pump(WidgetTester tester, double screen, double scale,
    {String location = _longPlace, String date = _longDate}) {
  return tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: screen - 90,
            child: MyMeetupMeta(
                location: location, date: date, members: '3/6명 참여중'),
          ),
        ),
      ),
    ),
  ));
}

void main() {
  for (final screen in [360.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('폭 $screen, 글자 $scale 배에서 카드 밖으로 넘치지 않는다 (#172)',
          (tester) async {
        await _pump(tester, screen, scale);
        expect(tester.takeException(), isNull);
        for (final t in [_longPlace, _longDate, '3/6명 참여중']) {
          expect(tester.getRect(find.text(t)).right,
              lessThanOrEqualTo(screen - 90 + 0.01),
              reason: t);
        }
      });
    }
  }

  testWidgets('긴 장소는 한 줄로 줄인다', (tester) async {
    await _pump(tester, 360, 1.0);
    tester.takeException();
    final place = tester.widget<Text>(find.text(_longPlace));
    expect(place.maxLines, 1);
    expect(place.overflow, TextOverflow.ellipsis);
  });

  testWidgets('좁으면 인원을 다음 줄로 내려 시간이 잘리지 않는다', (tester) async {
    await _pump(tester, 360, 1.3);
    tester.takeException();
    final date = tester.getRect(find.text(_longDate));
    final members = tester.getRect(find.text('3/6명 참여중'));
    expect(members.top, greaterThanOrEqualTo(date.bottom));
  });

  testWidgets('짧으면 전처럼 시간은 왼쪽, 인원은 같은 줄 오른쪽 끝', (tester) async {
    await _pump(tester, 390, 1.0, location: '여수시 학동', date: '내일 7시');
    expect(tester.takeException(), isNull);
    final date = tester.getRect(find.text('내일 7시'));
    final members = tester.getRect(find.text('3/6명 참여중'));
    expect(members.center.dy, closeTo(date.center.dy, 1));
    expect(members.right, closeTo(300, 0.5));
    expect(date.left, closeTo(20, 0.5));
  });
}
