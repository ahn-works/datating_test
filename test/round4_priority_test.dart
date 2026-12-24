import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/profile_setup_screen.dart';
import 'package:oomu_app/screens/user_profile_screen.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/constants/profile_options.dart';

void main() {
  setUp(() {
    globalData.resetSession();
  });

  group('Round 4 Priority Tasks Verification', () {
    testWidgets('1. ProfileSetupScreen step 1 provides "나중에 하기" escape route and dialog, tapping "홈으로 이동" navigates to OOMUHomeScreen', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileSetupScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Verify "나중에 하기" button exists in step 1 top nav bar
      expect(find.text('나중에 하기'), findsOneWidget);

      // Tap "나중에 하기"
      await tester.tap(find.text('나중에 하기'));
      await tester.pumpAndSettle();

      // Verify confirmation dialog appears
      expect(find.text('프로필 등록을 다음에 할까요?'), findsOneWidget);
      expect(find.text('계속 작성'), findsOneWidget);
      expect(find.text('다음에 하기'), findsOneWidget);

      // Tap "홈으로 이동"
      await tester.tap(find.text('다음에 하기'));
      await tester.pumpAndSettle();

      // Verify navigation to OOMUHomeScreen and exit from ProfileSetupScreen
      expect(find.byType(ProfileSetupScreen), findsNothing);
      expect(find.byType(OOMUHomeScreen), findsOneWidget);
      expect(globalData.skipProfileSetup, isTrue);
    });

    testWidgets('2. ProfileSetupScreen back button on step 1 triggers exit confirmation instead of being trapped', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileSetupScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap back button on step 1
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
      await tester.pumpAndSettle();

      // Verify exit confirmation dialog appears
      expect(find.text('프로필 등록을 다음에 할까요?'), findsOneWidget);
    });

    testWidgets('3. UserProfileScreen renders 2-column key-value rows with honest labels and answers', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: UserProfileScreen(
            userName: '초연',
            userAge: '29',
            userGender: '여성',
            userJob: '플루터 개발자',
            userMbti: 'ENFJ',
            userDrinking: ['가볍게 한잔'],
            userSmoking: '비흡연',
            userPet: '강아지',
            userPersonalities: ['친화력 갑', '긍정 에너지'],
            userHobbies: ['러닝', '카페투어'],
            userBio: '안녕하세요! 동네 이웃들과 친해지고 싶어요.',
            isSelf: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify question labels and unified icons in left column
      // 시안 A(이슈 #79): 나이는 이름 옆 헤더로 옮겼고, 기본 정보 표에는 채운 항목만 남는다.
      expect(find.text(ProfileOptions.jobLabel), findsOneWidget);
      expect(find.text(ProfileOptions.ageLabel), findsNothing);
      expect(find.text(ProfileOptions.genderLabel), findsOneWidget);
      expect(find.text(ProfileOptions.mbtiLabel), findsOneWidget);
      expect(find.text(ProfileOptions.drinkingLabel), findsOneWidget);
      expect(find.text(ProfileOptions.smokingLabel), findsOneWidget);
      expect(find.text(ProfileOptions.petLabel), findsOneWidget);
      expect(find.byIcon(Icons.work_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cake_outlined), findsNothing);
      expect(find.byIcon(Icons.psychology_outlined), findsOneWidget);

      // Verify answer values in right column
      expect(find.text('플루터 개발자'), findsOneWidget); // key-value row (헤더 직무는 7차 §4-6에 따라 제거됨)
      expect(find.text('29'), findsOneWidget); // 이름 옆 헤더의 나이(시안 A)
      expect(find.text('29세'), findsNothing);
      expect(find.text('여성'), findsOneWidget);
      expect(find.text('ENFJ'), findsOneWidget);
      expect(find.text('가볍게 한잔'), findsOneWidget);
      expect(find.text('비흡연'), findsOneWidget);
      expect(find.text('강아지'), findsOneWidget);
    });

    testWidgets('4. UserProfileScreen hides unset rows and shows the design fallback copy when fields are empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: UserProfileScreen(
            userName: '새친구',
            isSelf: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 시안 A(이슈 #79): 비어 있는 항목은 '미설정' 줄 대신 아예 보이지 않고,
      // 한줄 소개·취향 칸은 시안의 기본 문구가 대신한다.
      expect(find.text(ProfileOptions.unsetValue), findsNothing);
      expect(find.textContaining('아직 취향 태그를 고르는 중이에요'), findsOneWidget);
    });
  });
}
