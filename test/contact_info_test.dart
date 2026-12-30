import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/my_page_sub_screens.dart';

// 대표님 12/29 지시: 문의처를 가짜 도메인(@oomu.app) 대신 실제 정보로 보여 준다 (#181).
const _company = '코드앤무드';
const _contactEmail = 'codenmode@gmail.com';

void main() {
  group('웹 문서의 문의처', () {
    for (final name in [
      'privacy.html',
      'terms.html',
      'child_safety.html',
      'delete_account.html',
    ]) {
      test('$name 은 실제 문의 이메일을 쓰고 가짜 주소(@oomu.app)가 없다', () {
        final html = File('web/$name').readAsStringSync();
        expect(html, contains(_contactEmail));
        expect(html, isNot(contains('@oomu.app')));
      });
    }

    test('계정 삭제 요청 버튼은 실제 이메일로 메일을 연다', () {
      final html = File('web/delete_account.html').readAsStringSync();
      expect(html, contains('mailto:$_contactEmail?subject='));
    });

    test('개인정보 처리방침 8항은 담당자를 회사명으로 보여 주고 옛 팀 이름은 없다', () {
      final html = File('web/privacy.html').readAsStringSync();
      final start = html.indexOf('8. 개인정보 보호책임자');
      final section = html.substring(start, html.indexOf('</ul>', start));
      expect(section, contains(_company));
      expect(section, contains(_contactEmail));
      expect(section, isNot(contains('개인정보보호팀')));
      expect(section, isNot(contains('서비스 운영팀')));
    });

    test('방침 페이지는 문의처를 바꾼 날(12월 29일)과 최종 개정일을 함께 남긴다', () {
      final html = File('web/privacy.html').readAsStringSync();
      expect(html, contains('이전 개정: 2026년 12월 29일 (문의처 변경)'));
      expect(html, contains('최종 개정: 2026년 12월 30일 (실제 수집 항목에 맞게 정리)'));
    });
  });

  group('앱 안 화면의 문의처', () {
    Future<void> open(WidgetTester t, Widget screen) async {
      await t.pumpWidget(MaterialApp(home: screen));
      await t.pump();
    }

    testWidgets('개인정보 처리방침 화면: 담당자와 이메일이 실제 정보다', (t) async {
      await open(t, const PrivacyPolicyDetailScreen());
      expect(find.textContaining('개인정보 보호책임자: $_company'), findsOneWidget);
      expect(find.textContaining('문의 이메일: $_contactEmail'), findsOneWidget);
      expect(find.textContaining('@oomu.app'), findsNothing);
      expect(find.textContaining('개인정보보호팀'), findsNothing);
      expect(find.textContaining('서비스 운영팀'), findsNothing);
    });

    testWidgets('1:1 문의 화면의 고객지원 안내: 이메일이 실제 정보다', (t) async {
      await open(t, const InquiryDetailScreen());
      expect(find.text('• 문의 이메일: $_contactEmail'), findsOneWidget);
      expect(find.textContaining('@oomu.app'), findsNothing);
    });
  });
}
