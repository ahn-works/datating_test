import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/utils/global_data.dart';

const _testMeetup = <String, dynamic>{
  'title': '익명 샘플 모임',
  'category': '카페/수다',
  'host': '익명 호스트',
  'imageUrl': 'https://example.invalid/sample.png',
};

void main() {
  testWidgets(
    'OOMU 홈 화면이 Firebase 미연결 상태에서 빈 상태 뷰를 렌더링한다',
    (WidgetTester tester) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(const MaterialApp(home: OOMUHomeScreen()));
        await tester.pump();

        // #57: 내 동네가 정해지기 전에는 기본값(서교동)을 보이지 않는다.
        expect(find.text('동네 확인 중'), findsOneWidget);
        expect(find.text('마포구 서교동'), findsNothing);
        // 게스트(로그인 정보 없음)는 1초 뒤 기본 동네로 확정된다.
        await tester.pump(const Duration(milliseconds: 1600));

        expect(find.text('마포구 서교동'), findsOneWidget);
        expect(find.textContaining('아직 등록된 모임이 없어요'), findsOneWidget);
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -1200),
        );
        await tester.pumpAndSettle();
        expect(find.text('공연·전시와 동네 발견'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    },
  );

  testWidgets('참여 신청하기 버튼 탭 시 참여 신청 메시지 폼을 연다', (tester) async {
    // #33: 비로그인이면 로그인 안내가 먼저 뜨므로, 이 테스트는 로그인 상태에서 확인한다.
    globalData.currentUserId.value = 'user_widget_test';
    addTearDown(() => globalData.currentUserId.value = 'guest');
    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(
        const MaterialApp(home: OOMUDetailScreen(meetup: _testMeetup)),
      );
      await tester.pump();

      await tester.tap(find.text('참여 신청하기'));
      await tester.pumpAndSettle();

      expect(find.text('참여 신청 메시지'), findsOneWidget);
      expect(find.text('신청서 전송하기'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('모임 상세의 신고 메뉴에서 신고 사유를 표시한다', (tester) async {
    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(
        const MaterialApp(home: OOMUDetailScreen(meetup: _testMeetup)),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('모임 신고'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이 모임 신고하기'));
      await tester.pumpAndSettle();

      expect(find.text('신고 사유를 선택해 주세요'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
