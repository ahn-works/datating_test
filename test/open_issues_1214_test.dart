import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/community_post_detail_screen.dart';
import 'package:oomu_app/screens/home/home_header.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/utils/korean_text.dart';
import 'package:oomu_app/utils/location_helper.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// 12/14 열린 이슈 프론트 수정분 회귀 테스트(#40 #43 #41 #32 #38).
void main() {
  group('#40 발견 카드', () {
    test('되풀이된 장소명을 한 번만 남긴다', () {
      expect(KoreanText.dedupeRepeatedPhrase('고척스카이돔 고척스카이돔'), '고척스카이돔');
      expect(KoreanText.dedupeRepeatedPhrase('예술의전당 오페라극장 예술의전당 오페라극장'),
          '예술의전당 오페라극장');
      expect(KoreanText.dedupeRepeatedPhrase('서울 서울 마포구'), '서울 마포구');
      expect(KoreanText.dedupeRepeatedPhrase(' 고척스카이돔 '), '고척스카이돔');
      expect(KoreanText.dedupeRepeatedPhrase('마포구 서교동'), '마포구 서교동');
      expect(KoreanText.dedupeRepeatedPhrase(''), '');
    });

    test('매너온도 값이 없으면 36.5°C 를 지어내지 않는다', () {
      final src =
          File('lib/widgets/oomu_discovery_lifestyle_hub.dart').readAsStringSync();
      expect(src.contains(": '36.5°C'"), isFalse);
      expect(src.contains("if (item['mannerTemp'] != null)"), isTrue);
    });
  });

  group('#43 로그인 뒤로가기', () {
    testWidgets('돌아갈 화면이 있으면 뒤로가기가 보이고 누르면 돌아간다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const LoginScreen(initialStage: 2)),
                ),
                child: const Text('상세 화면'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('상세 화면'));
      await tester.pumpAndSettle();
      final back = find.byKey(const ValueKey('login_back_button'));
      expect(back, findsOneWidget);
      final size = tester.getSize(back);
      expect(size.width >= 44 && size.height >= 44, isTrue);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('상세 화면'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });

    testWidgets('앱을 처음 열었을 때(돌아갈 곳 없음)는 뒤로가기를 숨긴다', (tester) async {
      await tester.pumpWidget(
          const MaterialApp(home: LoginScreen(initialStage: 2)));
      await tester.pump();
      expect(find.byKey(const ValueKey('login_back_button')), findsNothing);
      expect(find.text('로그인'), findsOneWidget);
    });
  });

  group('#41 상세에서 글 수정', () {
    test('수정 값을 합치고 서버 시간 자리표시는 화면 값에서 뺀다', () {
      final base = <String, dynamic>{
        'id': 'p1',
        'title': '예전 제목',
        'content': '예전 내용',
        'updatedAt': 'old',
      };
      final updated = <String, dynamic>{
        ...base,
        'title': '새 제목',
        'content': '새 내용',
        'updatedAt': FieldValue.serverTimestamp(),
      };
      final shown = applyEditedPost(base, updated);
      expect(shown['title'], '새 제목');
      expect(shown['updatedAt'], 'old');
      expect(base['title'], '예전 제목'); // 복사본만 바뀐다

      applyEditedPost(base, updated, inPlace: true); // 목록과 같은 Map
      expect(base['title'], '새 제목');
      expect(base['content'], '새 내용');
    });

    test('내 글 시트에 수정하기가 삭제하기 앞에 있고 삭제는 그대로다', () {
      final src = File('lib/screens/community_post_detail_screen.dart')
          .readAsStringSync();
      final edit = src.indexOf("'수정하기'");
      final del = src.indexOf("'삭제하기'");
      expect(edit, greaterThan(0));
      expect(del, greaterThan(edit));
      expect(src.contains('_openEditPost()'), isTrue);
    });
  });

  group('#32 알림 벨 안 읽음 점', () {
    test('read 가 true 가 아닌 알림만 센다', () {
      expect(
          NotificationBellIcon.countUnread([
            {'read': true},
            {'read': false},
            {},
          ]),
          2);
      expect(NotificationBellIcon.countUnread([]), 0);
    });

    testWidgets('안 읽은 알림이 있으면 점, 다 읽으면 사라진다', (tester) async {
      final ctrl = StreamController<int>();
      addTearDown(ctrl.close);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          appBar: HomeHeaderAppBar(
            currentLocation: '마포구 서교동',
            onLocationTap: () {},
            debugUnreadCountStream: ctrl.stream,
          ),
        ),
      ));
      final dot = find.byKey(const ValueKey('notification_unread_dot'));
      expect(dot, findsNothing);
      ctrl.add(2);
      await tester.pump();
      await tester.pump();
      expect(dot, findsOneWidget);
      ctrl.add(0);
      await tester.pump();
      await tester.pump();
      expect(dot, findsNothing);
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
    });
  });

  group('#38 호스트 카드 소개·취미', () {
    test('users 문서의 bio·hobbies 를 먼저 쓴다', () {
      final r = resolveHostIntro(
        hostUserDoc: {
          'bio': '프로필 소개',
          'hobbies': ['러닝', '보드게임']
        },
        meetup: {'hostBio': '모임 문서 소개'},
      );
      expect(r.bio, '프로필 소개');
      expect(r.hobbies, ['러닝', '보드게임']);
    });

    test('users.bio 가 없으면 모임 문서 hostBio 로 넘어간다', () {
      final r = resolveHostIntro(
          hostUserDoc: {'bio': ' '}, meetup: {'hostBio': '모임 문서 소개'});
      expect(r.bio, '모임 문서 소개');
      expect(r.hobbies, isEmpty);
    });

    test('내가 호스트면 방금 고친 내 프로필 값을 쓴다', () {
      final r = resolveHostIntro(
        hostUserDoc: {
          'bio': '예전 소개',
          'hobbies': ['예전']
        },
        isSelfHost: true,
        selfBio: '새 소개',
        selfHobbies: ['클라이밍'],
      );
      expect(r.bio, '새 소개');
      expect(r.hobbies, ['클라이밍']);
    });

    test('둘 다 비면 빈 값(화면은 안내 문구)', () {
      final r = resolveHostIntro();
      expect(r.bio, isEmpty);
      expect(r.hobbies, isEmpty);
    });
  });

  group('#35 GPS 실패 이유 안내', () {
    test('상태마다 이유와 직접 고르기 안내를 보인다', () {
      String msg(bool on, LocationPermission p) =>
          LocationHelper.locateFailureMessage(serviceEnabled: on, permission: p);
      expect(msg(false, LocationPermission.whileInUse), contains('위치가 꺼져'));
      expect(msg(true, LocationPermission.deniedForever), contains('설정에서 허용'));
      expect(msg(true, LocationPermission.denied), contains('허용하지 않아'));
      expect(msg(true, LocationPermission.whileInUse), contains('못 찾았어요'));
      for (final p in LocationPermission.values) {
        expect(msg(true, p), contains('직접 골라'));
      }
    });
  });
}
