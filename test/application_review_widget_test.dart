import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/application_review_sheet.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  final items = [
    const ReviewItem('u1', {'nickname': '카카오회원', 'partySize': 1, 'message': ''}),
    const ReviewItem('u2', {
      'nickname': '동네이웃',
      'partySize': 2,
      'message': '친구랑 같이 가고 싶어요.'
    }),
  ];
  final meetup = {
    'title': '50번 이슈 테스트모임',
    'location': '메낙골 근린공원',
    'date': '12월 15일 오후 6시',
  };

  testWidgets('모임·신청자·지역을 함께 보여주고 한 명씩 넘긴다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    await tester.pumpWidget(_wrap(ApplicationReviewBody(
      meetupId: 'm1',
      meetup: meetup,
      previewItems: items,
      previewProfiles: const {
        'u1': {'location': '영등포구 신길동', 'age': '27', 'job': '개발자'},
        'u2': null,
      },
    )));
    await tester.pump();
    expect(find.text('50번 이슈 테스트모임'), findsOneWidget);
    expect(find.text('메낙골 근린공원 · 12월 15일 오후 6시'), findsOneWidget);
    expect(find.text('참여 신청 2건'), findsOneWidget);
    expect(find.text('카카오회원'), findsOneWidget);
    expect(find.text('영등포구 신길동'), findsOneWidget);
    expect(find.text('27세 · 개발자'), findsOneWidget);
    expect(find.text('인사말 없이 신청했어요'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.text('다음'));
    await tester.pump();
    expect(find.text('동네이웃'), findsOneWidget);
    expect(find.text('친구랑 같이 가고 싶어요.'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('승인하고 단톡방 열기'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('신청이 없으면 빈 상태 문구', (tester) async {
    await tester.pumpWidget(_wrap(ApplicationReviewBody(
        meetupId: 'm1', meetup: meetup, previewItems: const [])));
    await tester.pump();
    expect(find.text('대기 중인 신청이 없어요'), findsOneWidget);
  });
}
