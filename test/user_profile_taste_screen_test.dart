import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/constants/profile_options.dart';
import 'package:oomu_app/constants/profile_taste_options.dart';
import 'package:oomu_app/screens/user_profile_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/profile_taste.dart';

Future<void> _pump(WidgetTester tester, UserProfileScreen screen) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => globalData.resetSession());

  group('프로필 미리보기 시안 A', () {
    testWidgets('아무것도 안 채운 프로필: 시안의 기본 문구가 뜨고 미설정은 안 뜬다',
        (tester) async {
      await _pump(
          tester, const UserProfileScreen(userName: '새친구', isSelf: true));
      expect(find.text('새친구'), findsOneWidget);
      // 한줄 소개는 어절 단위 줄바꿈(KeepAllText)이 들어가므로 앞부분으로 찾는다.
      expect(find.textContaining('아직 취향 태그를 고르는 중이에요'), findsOneWidget);
      expect(find.text('우무 온기'), findsOneWidget);
      expect(find.text('서약 전'), findsOneWidget);
      expect(find.text(ProfileTasteOptions.fallbackOutfit), findsOneWidget);
      expect(find.text(ProfileOptions.unsetValue), findsNothing);
      expect(find.text('36.5°C'), findsNothing);
    });

    testWidgets('나이는 이름 옆에 숫자로 보인다', (tester) async {
      await _pump(
          tester,
          const UserProfileScreen(
              userName: '초연', userAge: '29', isSelf: true));
      expect(find.text('초연'), findsOneWidget);
      expect(find.text('29'), findsOneWidget);
    });

    testWidgets('새 취향 값이 있으면 그 값이 보인다', (tester) async {
      await _pump(
          tester,
          const UserProfileScreen(
            userName: '민지',
            isSelf: true,
            userTaste: ProfileTaste(
              outfitStyles: ['미니멀·깔끔'],
              blitzStyle: '번개 환영',
              spiceLevel: 2,
            ),
          ));
      expect(find.text('번개 환영'), findsOneWidget);
      expect(find.text('미니멀·깔끔'), findsOneWidget);
      expect(find.text(ProfileTasteOptions.fallbackOutfit), findsNothing);
    });

    testWidgets('본인 인증된 계정은 본인 인증 점수만큼 온기가 오른다', (tester) async {
      await _pump(
          tester,
          const UserProfileScreen(
              userName: '민지', userVerified: true, isSelf: false));
      expect(find.text('39.5°C'), findsOneWidget);
    });

    testWidgets('기본 정보는 채운 항목만 보인다', (tester) async {
      await _pump(
          tester,
          const UserProfileScreen(
              userName: '초연', userJob: '디자이너', userMbti: 'ENFJ', isSelf: true));
      expect(find.text(ProfileOptions.jobLabel), findsOneWidget);
      expect(find.text('디자이너'), findsOneWidget);
      expect(find.text(ProfileOptions.mbtiLabel), findsOneWidget);
      expect(find.text('ENFJ'), findsOneWidget);
      expect(find.text(ProfileOptions.petLabel), findsNothing);
      expect(find.text(ProfileOptions.smokingLabel), findsNothing);
    });

    testWidgets('안심 서약 줄을 누르면 검증 내역 시트가 열린다', (tester) async {
      await _pump(
          tester, const UserProfileScreen(userName: '민지', isSelf: true));
      final row = find.text('안심 서약 및 검증 내역 보기');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('휴대폰 본인 인증'), findsOneWidget);
      expect(find.textContaining('민지님의 우무 온기'), findsOneWidget);
    });

    testWidgets('남의 프로필: 더보기와 대화 시작하기, 내 프로필: 닫기만', (tester) async {
      await _pump(tester, const UserProfileScreen(userName: '민지'));
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(find.text('대화 시작하기'), findsOneWidget);
    });

    testWidgets('내 프로필에는 더보기가 없고 프로필 닫기가 있다', (tester) async {
      await _pump(
          tester, const UserProfileScreen(userName: '민지', isSelf: true));
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text('프로필 닫기'), findsOneWidget);
    });

    testWidgets('360px 폭 · 큰 글씨에서도 넘침 오류가 없다', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
              size: Size(360, 740), textScaler: TextScaler.linear(1.4)),
          child: UserProfileScreen(
            userName: '아주아주긴이름의동네친구',
            userAge: '29',
            userLocation: '서울 성동구 성수동 1가',
            userBio: '안녕하세요. 동네에서 가볍게 한잔하면서 이야기 나누는 걸 좋아해요.',
            userJob: '프로덕트 디자이너',
            userDrinking: ['가볍게 한잔', '소주', '맥주'],
            isSelf: true,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
