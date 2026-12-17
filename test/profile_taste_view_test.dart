import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/constants/profile_taste_options.dart';
import 'package:oomu_app/utils/profile_taste.dart';
import 'package:oomu_app/widgets/profile_taste_view.dart';

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('ProfileTasteSections 빈 값', () {
    testWidgets('아무것도 없으면 시안의 기본 문구가 뜬다', (tester) async {
      await tester.pumpWidget(
          _host(const ProfileTasteSections(taste: ProfileTaste())));
      for (final t in [
        ProfileTasteOptions.fallbackDays,
        ProfileTasteOptions.fallbackBlitz,
        ProfileTasteOptions.fallbackContact,
        ProfileTasteOptions.fallbackGroupSplit,
        ProfileTasteOptions.fallbackAlcoholTypes,
        ProfileTasteOptions.fallbackBarAtmospheres,
        ProfileTasteOptions.fallbackSpice,
        ProfileTasteOptions.fallbackFood,
        ProfileTasteOptions.fallbackWorkout,
        ProfileTasteOptions.fallbackLeisure,
        ProfileTasteOptions.fallbackOutfit,
        ProfileTasteOptions.fallbackFriend,
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });
  });

  group('ProfileTasteSections 값이 있을 때', () {
    testWidgets('고른 값은 보이고 기본 문구는 사라진다', (tester) async {
      const taste = ProfileTaste(
        outfitStyles: ['미니멀·깔끔'],
        preferredDays: ['금', '토'],
        preferredTimeSlots: ['저녁 식사'],
        blitzStyle: '번개 환영',
        spiceLevel: 3,
      );
      await tester.pumpWidget(_host(const ProfileTasteSections(taste: taste)));
      expect(find.text('저녁 식사'), findsOneWidget);
      expect(find.text('번개 환영'), findsOneWidget);
      expect(find.text('미니멀·깔끔'), findsOneWidget);
      expect(find.text(ProfileTasteOptions.fallbackOutfit), findsNothing);
      expect(find.text(ProfileTasteOptions.fallbackDays), findsNothing);
      expect(find.text(ProfileTasteOptions.fallbackBlitz), findsNothing);
      expect(find.text(ProfileTasteOptions.fallbackSpice), findsNothing);
    });

    testWidgets('맵기 단계만큼 세그먼트가 칠해진다', (tester) async {
      await tester.pumpWidget(_host(const ProfileTasteSections(
          taste: ProfileTaste(spiceLevel: 3))));
      Color? colorOf(int n) {
        final c = tester.widget<Container>(find.byKey(ValueKey('spice_$n')));
        return (c.decoration as BoxDecoration).color;
      }

      expect(colorOf(1), colorOf(3));
      expect(colorOf(3), isNot(colorOf(4)));
      expect(colorOf(4), colorOf(5));
    });

    testWidgets('고른 요일만 진하게 칠해진다', (tester) async {
      await tester.pumpWidget(_host(const ProfileTasteSections(
          taste: ProfileTaste(preferredDays: ['월']))));
      Color? colorOf(String d) {
        final c = tester.widget<Container>(find.byKey(ValueKey('day_$d')));
        return (c.decoration as BoxDecoration).color;
      }

      expect(colorOf('월'), isNot(colorOf('화')));
      expect(colorOf('화'), colorOf('일'));
    });
  });

  group('WarmthCard', () {
    Future<void> pumpCard(WidgetTester tester, TrustPledges trust,
        {String manner = '매너온도 정보 없음'}) async {
      await tester.pumpWidget(_host(WarmthCard(
        trust: trust,
        mannerText: manner,
        onOpenDetail: () {},
      )));
    }

    testWidgets('서약이 하나도 없으면 36.5°C 를 측정값처럼 보이지 않는다', (tester) async {
      await pumpCard(tester, const TrustPledges());
      expect(find.text('서약 전'), findsOneWidget);
      expect(find.textContaining('36.5'), findsNothing);
      expect(find.text('일부 서약 미연결'), findsOneWidget);
    });

    testWidgets('서약 일부만 있으면 그 점수만 더한 온기가 보인다', (tester) async {
      await pumpCard(tester, const TrustPledges(phone: true));
      expect(find.text('39.5°C'), findsOneWidget);
      expect(find.text('일부 서약 미연결'), findsOneWidget);
    });

    testWidgets('다섯 가지를 모두 서약하면 50.0°C 와 달성 문구', (tester) async {
      await pumpCard(
          tester,
          const TrustPledges(
              gps: true,
              phone: true,
              noShow: true,
              transparentSplit: true,
              cleanManner: true));
      expect(find.text('50.0°C'), findsOneWidget);
      expect(find.text('안심 기본온기 달성'), findsOneWidget);
    });

    testWidgets('후기 매너 온도 문구가 그대로 나온다', (tester) async {
      await pumpCard(tester, const TrustPledges(), manner: '41.2°C');
      expect(find.text('후기로 쌓인 매너 온도'), findsOneWidget);
      expect(find.text('41.2°C'), findsOneWidget);
    });

    testWidgets('상세 보기 줄을 누르면 콜백이 불린다', (tester) async {
      var opened = 0;
      await tester.pumpWidget(_host(WarmthCard(
        trust: const TrustPledges(),
        mannerText: '매너온도 정보 없음',
        onOpenDetail: () => opened++,
      )));
      await tester.tap(find.text('안심 서약 및 검증 내역 보기'));
      expect(opened, 1);
    });

    testWidgets('상세 시트에 다섯 항목과 미연결 표시', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => WarmthCard.showDetail(ctx,
                  name: '민지',
                  location: '성수동',
                  trust: const TrustPledges(phone: true)),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text('휴대폰 본인 인증'), findsOneWidget);
      expect(find.text('인증 완료'), findsOneWidget);
      expect(find.text('미연결'), findsNWidgets(4));
      expect(find.textContaining('민지님의 우무 온기 39.5°C'), findsOneWidget);
    });
  });
}
