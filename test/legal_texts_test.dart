import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/login_screen.dart';
import 'package:oomu_app/screens/my_page_sub_screens.dart';
import 'package:oomu_app/screens/settings_screen.dart';
import 'package:oomu_app/utils/legal_texts.dart';

// #181: 방침·약관은 한 벌이다. 웹 문서(web/*.html)와 앱 안 문구가 한 글자라도 다르면 실패한다.
List<String> _htmlLines(String path) {
  final html = File(path).readAsStringSync();
  final body = html.substring(html.indexOf('</h1>') + 5);
  final block = RegExp(r'<(p|h2|li)>(.*?)</\1>|<div class="footer">(.*?)</div>',
      dotAll: true);
  return block.allMatches(body).map((m) {
    final raw = m.group(2) ?? m.group(3)!;
    final text = raw
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&gt;', '>')
        .replaceAll('&lt;', '<')
        .replaceAll('&mdash;', '—')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return m.group(1) == 'li' ? '• $text' : text;
  }).toList();
}

List<String> _appLines(String text) =>
    text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

void main() {
  group('웹 문서와 앱 안 문구가 같다', () {
    test('개인정보 처리방침', () {
      expect(_appLines(LegalTexts.privacyPolicy), _htmlLines('web/privacy.html'));
    });
    test('이용약관', () {
      expect(_appLines(LegalTexts.termsOfService), _htmlLines('web/terms.html'));
    });
  });

  group('방침에 실제로 저장하는 항목이 적혀 있다', () {
    for (final item in [
      '이메일', '생년월일', '휴대전화번호', '성별', '활동 동네', '프로필 사진', // 가입
      '상세 주소', '자기소개', '관심사', '음주', '흡연', '반려동물', 'MBTI', // 프로필
      '채팅', '지인의 이름과 전화번호', '신고', '문의', // 이용 중
      'Vercel', 'Cloudflare', 'Google', '네이버', '카카오', // 외부 업체
      '만 19세',
    ]) {
      test(item, () => expect(LegalTexts.privacyPolicy, contains(item)));
    }
  });

  group('앱의 모든 입구가 같은 문구를 쓴다', () {
    Future<void> open(WidgetTester t, Widget screen) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: screen));
      await t.pump();
    }

    testWidgets('고객센터 > 개인정보 처리방침', (t) async {
      await open(t, const PrivacyPolicyDetailScreen());
      expect(find.text(LegalTexts.privacyPolicy), findsOneWidget);
    });

    testWidgets('고객센터 > 이용 약관', (t) async {
      await open(t, const TermsDetailScreen());
      expect(find.text(LegalTexts.termsOfService), findsOneWidget);
    });

    testWidgets('설정 > 이용약관 및 개인정보 처리방침: 약관과 방침 본문이 모두 있다', (t) async {
      await open(t, const SettingsScreen());
      final tile = find.text('이용약관 및 개인정보 처리방침');
      await t.scrollUntilVisible(tile, 200,
          scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(tile);
      await t.pumpAndSettle();
      await t.tap(tile);
      await t.pumpAndSettle();
      expect(find.text(LegalTexts.termsOfService, skipOffstage: false),
          findsOneWidget);
      final privacy = find.text(LegalTexts.privacyPolicy, skipOffstage: false);
      await t.dragUntilVisible(
          privacy, find.byType(ListView).last, const Offset(0, -400));
      expect(privacy, findsOneWidget);
    });

    testWidgets('로그인 화면 아래의 약관·방침 링크', (t) async {
      await open(t, const LoginScreen(initialStage: 1));
      for (final (label, text) in [
        ('이용약관', LegalTexts.termsOfService),
        ('개인정보 처리방침', LegalTexts.privacyPolicy),
      ]) {
        final link = find.text(label).last;
        await t.ensureVisible(link);
        await t.tap(link);
        await t.pumpAndSettle();
        expect(find.text(text), findsOneWidget, reason: label);
        await t.tap(find.byIcon(Icons.close).last);
        await t.pumpAndSettle();
      }
    });
  });
}
