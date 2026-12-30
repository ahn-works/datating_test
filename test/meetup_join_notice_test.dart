import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/meetup_application_service.dart';

// #140: 승인하면 채팅 목록 미리보기에는 "합류했어요"가 뜨는데 방 안은 비어 있었다.
void main() {
  group('승인 합류 안내 메시지', () {
    test('안내는 system 메시지이고 모임장이 보낸 것으로 저장된다(규칙: senderId == 내 uid)', () {
      final data = MeetupApplicationService.joinNoticeData('하늘', 'host1');
      expect(data['type'], 'system');
      expect(data['senderId'], 'host1');
      expect(data['text'], '하늘님이 모임장 승인으로 단톡방에 합류했어요');
    });

    test('문서 번호는 신청자마다 고정이라 다시 시도해도 두 번 생기지 않는다', () {
      expect(MeetupApplicationService.joinNoticeId('u1'), 'join_u1');
      expect(MeetupApplicationService.joinNoticeId('u1'),
          MeetupApplicationService.joinNoticeId('u1'));
      expect(MeetupApplicationService.joinNoticeId('u1'),
          isNot(MeetupApplicationService.joinNoticeId('u2')));
    });

    test('decide 는 승인 거래가 끝난 뒤 방 안에 안내를 쓰고, 실패해도 승인을 되돌리지 않는다', () {
      final src =
          File('lib/services/meetup_application_service.dart').readAsStringSync();
      final decide = src.substring(src.indexOf('static Future<void> decide('));
      final tx = decide.indexOf('runTransaction');
      final notice = decide.indexOf('joinNoticeId(applicantUid)');
      expect(tx, greaterThanOrEqualTo(0));
      expect(notice, greaterThan(tx), reason: '안내는 거래 뒤에 써야 한다');
      expect(decide.contains(".collection('messages')"), isTrue);
      // 거래 안에서는 쓰지 않는다. 첫 승인 때 모임장이 아직 참여자가 아니면 규칙이 막아 승인 전체가 실패한다.
      final txEnd = decide.indexOf('\n    });', tx);
      expect(txEnd, greaterThan(tx));
      expect(decide.substring(tx, txEnd).contains("collection('messages')"),
          isFalse);
      expect(decide.contains('debugPrint('), isTrue, reason: '빈 catch 금지');
    });
  });
}
