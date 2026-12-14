import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oomu_app/screens/oomu_home_screen.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/guest_location_store.dart';

// 게스트 동네가 새로고침 뒤 서교동으로 돌아가던 문제와 동네 시트 GPS 버튼 디자인의 회귀 테스트.
void main() {
  late Map<String, String> storage;

  setUp(() {
    storage = <String, String>{};
    GuestLocationStore.debugStorage = storage;
    globalData.resetSession();
  });

  tearDown(() {
    GuestLocationStore.debugStorage = null;
    globalData.resetSession();
    globalData.currentUserId.value = 'guest';
  });

  group('GuestLocationStore', () {
    test('공백·빈 값·너무 긴 값·줄바꿈은 버린다', () {
      expect(GuestLocationStore.sanitize('  부산 해운대구 우동 '), '부산 해운대구 우동');
      expect(GuestLocationStore.sanitize('   '), isNull);
      expect(GuestLocationStore.sanitize(null), isNull);
      expect(GuestLocationStore.sanitize('가' * 41), isNull);
      expect(GuestLocationStore.sanitize('서교동\n합정동'), isNull);
    });

    test('저장한 값을 다시 읽고, 지우면 사라진다', () {
      GuestLocationStore.save('마포구 망원동');
      expect(GuestLocationStore.load(), '마포구 망원동');
      GuestLocationStore.clear();
      expect(GuestLocationStore.load(), isNull);
    });
  });

  group('게스트 동네 유지', () {
    test('게스트가 고른 동네는 새로고침(게스트 재시작) 뒤에도 남는다', () {
      globalData.switchUser('guest');
      globalData.updateLocation('부산 해운대구 우동');
      expect(storage[GuestLocationStore.storageKey], '부산 해운대구 우동');

      // 새로고침: 메모리 상태가 모두 비고 main.dart 가 다시 게스트로 시작한다.
      globalData.resetSession();
      expect(globalData.userLocation.value, '');
      globalData.switchUser('guest');
      expect(globalData.userLocation.value, '부산 해운대구 우동');
    });

    test('저장한 적 없으면 비워 둔다(홈이 기본 동네를 보여 준다)', () {
      globalData.switchUser('guest');
      expect(globalData.userLocation.value, '');
    });

    test('로그인한 사용자의 동네는 기기 게스트 저장소에 쓰지 않는다', () {
      globalData.switchUser('user_location_test', triggerFirestoreSync: false);
      globalData.updateLocation('성동구 성수동');
      expect(storage.containsKey(GuestLocationStore.storageKey), isFalse);
    });

    test('계정 전환은 게스트 동네를 로그인 사용자에게 넘기지 않는다', () {
      globalData.switchUser('guest');
      globalData.updateLocation('부산 해운대구 우동');
      globalData.switchUser('user_location_test', triggerFirestoreSync: false);
      expect(globalData.userLocation.value, '');
    });

    testWidgets('저장된 게스트 동네가 홈 헤더에 보인다', (tester) async {
      storage[GuestLocationStore.storageKey] = '부산 해운대구 우동';
      globalData.switchUser('guest');
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(const MaterialApp(home: OOMUHomeScreen()));
        await tester.pump();
        expect(find.text('부산 해운대구 우동'), findsWidgets);
        expect(find.text('마포구 서교동'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  });

  testWidgets('동네 시트 GPS 버튼: 그라데이션·테두리·코랄 없이 48 이상', (tester) async {
    globalData.switchUser('guest');
    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(const MaterialApp(home: OOMUHomeScreen()));
      await tester.pump();
      await tester.tap(find.text('마포구 서교동').first);
      await tester.pumpAndSettle();

      final label = find.text('현재 위치로 동네 찾기');
      expect(label, findsOneWidget);
      expect(find.textContaining('GPS 연동'), findsNothing);

      final box = find
          .ancestor(of: label, matching: find.byType(Container))
          .first;
      final container = tester.widget<Container>(box);
      final deco = container.decoration! as BoxDecoration;
      expect(deco.gradient, isNull);
      expect(deco.border, isNull);
      expect(deco.color, OomuTokens.surfaceMuted);
      expect(deco.borderRadius, BorderRadius.circular(OomuTokens.r12));
      expect(tester.getSize(box).height,
          greaterThanOrEqualTo(OomuTokens.touchTarget));

      final text = tester.widget<Text>(label);
      expect(text.style?.color, isNot(OomuTokens.coral));
      final icon = tester.widget<Icon>(find.byIcon(Icons.my_location_rounded));
      expect(icon.color, isNot(OomuTokens.coral));
      expect(tester.takeException(), isNull);
    });
  });
}
