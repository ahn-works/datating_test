import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/meetup_application_service.dart';
import 'package:oomu_app/widgets/meetup_participation_action.dart';

// #258: 참여 신청자가 스스로 신청을 취소하거나(승인 전) 모임에서 나갈 수(승인 후) 있어야 한다.
void main() {
  group('신청 취소·모임 나가기 서비스', () {
    test('신청 알림 번호는 모임과 신청자마다 정해져 있다(규칙: req_모임_내uid)', () {
      expect(MeetupApplicationService.requestNoticeId('m1', 'u1'), 'req_m1_u1');
      expect(MeetupApplicationService.requestNoticeId('m1', 'u1'),
          isNot(MeetupApplicationService.requestNoticeId('m1', 'u2')));
      expect(MeetupApplicationService.requestNoticeId('m1', 'u1'),
          isNot(MeetupApplicationService.requestNoticeId('m2', 'u1')));
    });

    test('request 는 신청 알림을 정해진 번호로 저장한다(취소 때 같은 번호로 지우기 위해)', () {
      final src =
          File('lib/services/meetup_application_service.dart').readAsStringSync();
      final request = src.substring(
          src.indexOf('static Future<void> request('), src.indexOf('static Future<MeetupWithdrawKind> withdraw('));
      expect(request.contains('.doc(requestNoticeId(meetupId, user.uid))'), isTrue);
      expect(request.contains('catch (_) {}'), isFalse, reason: '빈 catch 금지');
    });

    test('withdraw: 승인 전은 신청서만 지우고, 승인 뒤는 한 거래로 모임·채팅방·신청서를 함께 정리한다', () {
      final src =
          File('lib/services/meetup_application_service.dart').readAsStringSync();
      final body = src.substring(src.indexOf('static Future<MeetupWithdrawKind> withdraw('),
          src.indexOf('static Future<void> decide('));
      // 한 거래 안에서 신청서 삭제 + 모임 문서 갱신 + 채팅방 참여자 정리
      final txStart = body.indexOf('runTransaction');
      final txEnd = body.indexOf('// 모임장 쪽에 남은 신청 알림 정리');
      expect(txStart, greaterThanOrEqualTo(0));
      expect(txEnd, greaterThan(txStart));
      final tx = body.substring(txStart, txEnd);
      expect(tx.contains("status == 'pending'"), isTrue);
      expect(tx.contains('tx.delete(request)'), isTrue);
      expect(tx.contains("'participantIds': FieldValue.arrayRemove([uid])"), isTrue);
      expect(tx.contains("'occupiedSeats': next"), isTrue);
      expect(tx.contains("'participants': FieldValue.arrayRemove([uid])"), isTrue);
      // 승인 뒤 경로: 읽기(tx.get)는 모두 쓰기(tx.update/delete)보다 먼저
      final approvedPath = tx.substring(tx.indexOf("status != 'approved'"));
      final lastGet = approvedPath.lastIndexOf('await tx.get(');
      final firstWrite = approvedPath.indexOf('tx.update(');
      expect(lastGet, greaterThanOrEqualTo(0));
      expect(firstWrite, greaterThan(lastGet), reason: 'Firestore 거래: 읽기를 먼저 끝낸다');
      // 신청 알림은 거래 밖에서, 번호로 지운다(남의 문서는 읽을 수 없어 거래 안에서 확인하지 않는다)
      expect(tx.contains('notifications'), isFalse);
      expect(body.substring(txEnd).contains('.delete()'), isTrue);
      expect(body.substring(txEnd).contains('debugPrint('), isTrue, reason: '빈 catch 금지');
    });

    test('withdraw: 인원 정보가 맞지 않으면 아무것도 바꾸지 않고 멈춘다', () {
      final src =
          File('lib/services/meetup_application_service.dart').readAsStringSync();
      expect(src.contains('rawSeats is! int || rawSeats < seats'), isTrue);
    });

    test('withdraw: 거절·없는 신청은 취소할 수 없다고 알린다', () {
      final src =
          File('lib/services/meetup_application_service.dart').readAsStringSync();
      expect(src.contains("status == 'rejected'"), isTrue);
      expect(src.contains("status != 'approved'"), isTrue);
    });
  });

  group('참여 버튼 아래 글자 버튼', () {
    test('문구: 승인 전은 신청 취소, 승인 뒤는 모임 나가기', () {
      expect(MeetupWithdrawLink.labelOf(false), '신청 취소');
      expect(MeetupWithdrawLink.labelOf(true), '모임 나가기');
      expect(MeetupWithdrawLink.doneMessageOf(MeetupWithdrawKind.cancelledRequest),
          '신청을 취소했어요');
      expect(MeetupWithdrawLink.doneMessageOf(MeetupWithdrawKind.leftMeetup),
          '모임에서 나왔어요');
    });

    testWidgets('글자 버튼은 44 높이 터치 영역이고, 누르면 확인 시트가 뜬다', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: MeetupWithdrawLink(meetupId: 'm1', approved: true)),
      ));
      expect(find.text('모임 나가기'), findsOneWidget);
      final size = tester.getSize(find.byType(TextButton));
      expect(size.height, greaterThanOrEqualTo(44));
      expect(size.width, greaterThanOrEqualTo(44));
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(find.text('모임에서 나갈까요?'), findsOneWidget);
      expect(find.text('돌아가기'), findsOneWidget);
      // 돌아가기를 누르면 아무 일도 없다(서비스 호출 없음 → 오류 토스트도 없음)
      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('모임 나가기'), findsOneWidget);
    });

    testWidgets('승인 전에는 신청 취소 문구의 확인 시트가 뜬다', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: MeetupWithdrawLink(meetupId: 'm1', approved: false)),
      ));
      await tester.tap(find.text('신청 취소'));
      await tester.pumpAndSettle();
      expect(find.text('신청을 취소할까요?'), findsOneWidget);
    });

    test('참여 버튼 아래에 붙는 곳은 승인 전·승인 뒤 두 경우뿐이고, 거절·마감에는 붙지 않는다', () {
      final src = File('lib/widgets/meetup_participation_action.dart')
          .readAsStringSync();
      expect(RegExp(r"_withStatusLink\(").allMatches(src).length, 3,
          reason: '정의 1 + 사용 2(pending, approved)');
      expect(src.contains("approved: false)"), isTrue);
      expect(src.contains("approved: true)"), isTrue);
      final rejected = src.substring(src.indexOf("case 'rejected':"));
      expect(rejected.substring(0, rejected.indexOf('default:')).contains('_withStatusLink'),
          isFalse);
    });
  });
}
