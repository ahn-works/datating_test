import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/home/home_community_section.dart';
import 'package:oomu_app/screens/user_profile_screen.dart';
import 'package:oomu_app/ui/oomu_avatar.dart';

/// #85 — 커뮤니티 목록에서 글쓴이 프로필을 열 때 글에 적힌 uid 를 넘기지 않아,
/// 프로필이 닉네임으로 사람을 찾다 실패하면 관심 동네친구(책갈피) 버튼이 사라졌다.
/// 글 상세 화면은 이미 uid 를 넘기고 있다. 목록 카드도 같은 값을 넘긴다.
Map<String, dynamic> _post(Map<String, dynamic> extra) => {
      'id': 'post_1',
      'category': '동네질문',
      'tag': '산책',
      'title': '오늘 저녁 산책 같이 하실 분',
      'content': '산책하실 이웃분 환영합니다.',
      'author': '김민서',
      'location': '여수 화장동',
      'likes': 3,
      'comments': 2,
      ...extra,
    };

Future<void> _openAuthorProfile(
    WidgetTester tester, Map<String, dynamic> post) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: HomeCommunitySection(
        currentLocation: '여수 화장동',
        initialPosts: [post],
      ),
    ),
  ));
  await tester.pump();
  // 카드 작성자 아바타(반지름 10). 글쓰기 칸의 아바타와 구분한다.
  final avatar = find.byWidgetPredicate((w) => w is OomuAvatar && w.radius == 10);
  expect(avatar, findsOneWidget);
  await tester.tap(avatar);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  for (final field in ['authorId', 'authorUid', 'userId', 'uid']) {
    testWidgets('글에 $field 가 있으면 프로필에 그 값을 넘긴다', (tester) async {
      await mockNetworkImagesFor(() async {
        await _openAuthorProfile(tester, _post({field: 'uid_minseo'}));
        final profile =
            tester.widget<UserProfileScreen>(find.byType(UserProfileScreen));
        expect(profile.userId, 'uid_minseo');
        expect(profile.userName, '김민서');
      });
    });
  }

  testWidgets('글에 uid 가 없으면 지금처럼 닉네임만으로 열린다', (tester) async {
    await mockNetworkImagesFor(() async {
      await _openAuthorProfile(tester, _post({}));
      final profile =
          tester.widget<UserProfileScreen>(find.byType(UserProfileScreen));
      // 빈 문자열이 아니라 null 이어야 신고 대상이 닉네임으로 떨어진다(user_profile_screen 의 targetId).
      expect(profile.userId, isNull);
      expect(profile.userName, '김민서');
    });
  });
}
