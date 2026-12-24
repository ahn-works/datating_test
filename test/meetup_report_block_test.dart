import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/utils/global_data.dart';

// 이슈 #26: 모임 상세 신고가 저장 없이 "접수됐어요"만 띄우던 문제 + 차단 항목 없음
Map<String, dynamic> _meetup() => {
      'id': 'meetup_report_test_01',
      'title': '신고 테스트 모임',
      'location': '서울 광진구 자양동',
      'time': '일정 협의',
      'schedule': '이번 주말 오후 2시',
      'category': '카페·디저트',
      'imageUrl': 'assets/images/cover_salt_bread.jpg',
      'host': '테스트호스트',
      'hostUid': 'host_uid_report_test',
      'hostAvatar': 'profiles/초연.png',
      'members': 2,
      'maxMembers': 4,
      'description': '신고 테스트용',
    };

Future<void> _openReportSheet(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    home: OOMUDetailScreen(meetup: _meetup()),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('모임 신고'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('신고 사유를 고르면 신고가 실제로 기록된다(submitReport 호출)', (tester) async {
    final before = globalData.reportHistory.value.length;
    await _openReportSheet(tester);
    await tester.tap(find.text('이 모임 신고하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('스팸 및 상업적 홍보'));
    await tester.pumpAndSettle();

    final history = globalData.reportHistory.value;
    expect(history.length, before + 1);
    expect(history.first['targetType'], '모임');
    expect(history.first['targetId'], 'meetup_report_test_01');
    expect(history.first['reason'], '스팸 및 상업적 홍보');
  });

  testWidgets('서버 저장에 실패하면 "접수됐어요" 대신 실패 안내를 보여준다', (tester) async {
    // 테스트 환경에는 Firebase 가 없어 저장이 실패한다.
    await _openReportSheet(tester);
    await tester.tap(find.text('이 모임 신고하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('허위 정보 / 사칭'));
    await tester.pumpAndSettle();

    expect(find.textContaining('접수됐어요'), findsNothing);
    expect(find.textContaining('신고를 보내지 못했어요'), findsOneWidget);
  });

  testWidgets('신고·차단 시트에 모임장 차단 항목이 있다', (tester) async {
    await _openReportSheet(tester);
    expect(find.text('이 모임장 차단하기'), findsOneWidget);
  });
}
