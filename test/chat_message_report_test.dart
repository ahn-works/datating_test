import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/global_data.dart';

import 'oomu_chat_navigation_test.dart' show FakeChatRepository, showRoom;

void main() {
  setUp(() => globalData.resetSession());

  testWidgets('채팅 메시지 신고는 사유를 고르고, 저장에 실패하면 접수됐다고 하지 않는다',
      (tester) async {
    final repo = FakeChatRepository()
      ..initial = [
        {
          'id': 'm1',
          'type': 'text',
          'text': '불편한 말',
          'sender': '상대이웃',
          'senderId': 'b',
        }
      ];
    await showRoom(tester, repo);

    await tester.longPress(find.textContaining('불편한 말'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 메시지 신고하기'));
    await tester.pumpAndSettle();

    // 게시글·댓글 신고와 같은 사유 선택 시트
    expect(find.text('채팅 메시지 신고 사유 선택'), findsOneWidget);
    expect(find.textContaining('접수됐어요'), findsNothing);

    await tester.tap(find.text('욕설 / 혐오 / 비방 발언'));
    await tester.pumpAndSettle();

    // 테스트에는 서버가 없어 저장이 실패한다 → 실패라고 말해야 한다
    expect(find.text('신고를 보내지 못했어요. 잠시 후 다시 해주세요.'), findsOneWidget);
    expect(find.textContaining('접수됐어요'), findsNothing);
    // 안내는 한 번만
    expect(find.byType(SnackBar), findsOneWidget);

    // 운영자가 찾을 수 있게 방과 메시지를 함께 남긴다
    final report = globalData.reportHistory.value.single;
    expect(report['targetType'], '채팅 메시지');
    expect(report['targetId'], 'r/m1');
    expect(report['targetUser'], '상대이웃');
    await repo.close();
  });
}
