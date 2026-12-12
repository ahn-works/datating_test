import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_spot_screen.dart';

// 소소스팟(즉시 번개) 화면에 실제 Firestore 모임을 넘기면 카드가 0장 + 회색 영역이 되던 문제.
// 실데이터는 tags 가 List<dynamic>(값에 null 포함 가능)이고 distance 가 없으며,
// members 가 uid 배열이다. 예전 코드는 (spot['tags'] as List<String>) 와
// Text(spot['distance']) 에서 예외가 나 카드 전체가 오류 박스로 바뀌었다.
Map<String, dynamic> _firestoreShapedMeetup() => <String, dynamic>{
      'id': 'meetup_soso_real_01',
      'title': '화장동 소금빵 번개',
      'location': '전남 여수시 화장동',
      'category': '카페·디저트',
      'mainCategory': '오늘 번개',
      'tags': <dynamic>['오늘 번개', '카페·디저트', null, '소금빵'],
      'host': '화장동베이커',
      'hostUid': 'uid_test_host',
      'hostAvatar': '',
      'image': '',
      'members': <dynamic>['uid_test_host', 'uid_test_guest'],
      'maxMembers': 4,
      'manner': 36.5,
      'timeLeft': '오늘 번개',
    };

void main() {
  testWidgets('실데이터 모임이 넘어와도 소소스팟 카드가 오류 없이 그려진다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SoSoSpotScreen(initialSpots: [_firestoreShapedMeetup()]),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('화장동 소금빵 번개'), findsOneWidget);
    expect(find.text('#소금빵'), findsOneWidget);
    expect(find.text('#null'), findsNothing);
    expect(find.text('2/4 참여'), findsOneWidget);
    expect(find.textContaining('uid_test'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('샘플 데이터(List<String> tags)도 기존처럼 그려진다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SoSoSpotScreen()));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('#인생네컷'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
