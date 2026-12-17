import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/constants/profile_taste_options.dart';
import 'package:oomu_app/screens/profile_edit_screen.dart';
import 'package:oomu_app/screens/profile_taste_setup_screen.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/profile_presence.dart';
import 'package:oomu_app/utils/profile_taste.dart';

class _Harness {
  _Harness(this.tester);
  final WidgetTester tester;
  final List<Map<String, dynamic>> saved = [];
  bool throwOnSave = false;
  ProfileSetupResult? result;
  bool closed = false;

  Future<void> pump({
    ProfileTaste initial = const ProfileTaste(),
    String bio = '',
    String location = '서울 성동구 성수동',
    bool phoneVerified = false,
    Future<String?> Function()? gps,
    Future<(double, double)?> Function()? position,
    ProfilePresence presence = const ProfilePresence(),
    Future<bool> Function(String tag, String pillar)? crowdSubmit,
    Future<List<String>> Function(String pillar)? crowdLoad,
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await Navigator.of(ctx).push<ProfileSetupResult>(
                  MaterialPageRoute(
                    builder: (_) => MediaQuery(
                      data: MediaQuery.of(ctx)
                          .copyWith(textScaler: TextScaler.linear(textScale)),
                      child: ProfileTasteSetupScreen(
                        initialTaste: initial,
                        initialBio: bio,
                        location: location,
                        phoneVerified: phoneVerified,
                        gpsResolver: gps,
                        // 테스트가 기기 위치 플러그인을 건드리지 않게 기본은 '못 얻음'.
                        positionResolver: position ?? () async => null,
                        initialPresence: presence,
                        // 테스트가 서버를 건드리지 않게 기본은 '아무것도 안 함'.
                        crowdTagSubmitter: crowdSubmit ?? (_, __) async => true,
                        crowdTagLoader: crowdLoad ?? (_) async => const [],
                        saveWriter: (data) async {
                          if (throwOnSave) throw StateError('boom');
                          saved.add(data);
                        },
                      ),
                    ),
                  ),
                );
                closed = true;
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(String t) async {
    final f = find.text(t);
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> next() => tapText('다음');
}

void main() {
  setUp(() => globalData.resetSession());

  testWidgets('1단계: 제목·건너뛰기·다섯 서약 줄이 보인다', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    expect(find.text('동네 인증 & 우무 안심 온기'), findsOneWidget);
    expect(find.text('건너뛰기'), findsOneWidget);
    expect(find.text('동네 GPS 인증'), findsWidgets);
    expect(find.text('노쇼 ZERO 약속 서약'), findsOneWidget);
    expect(find.text('금액·정산 투명 서약'), findsOneWidget);
    expect(find.text('클린 매너 가이드 동의'), findsOneWidget);
  });

  testWidgets('서약을 누르면 온기 미리보기가 그 점수만큼 오른다', (tester) async {
    final h = _Harness(tester);
    await h.pump(phoneVerified: true);
    expect(find.text('39.5°C'), findsOneWidget); // 36.5 + 휴대폰 3.0
    await h.tapText('노쇼 ZERO 약속 서약');
    expect(find.text('42.0°C'), findsOneWidget);
    await h.tapText('노쇼 ZERO 약속 서약');
    expect(find.text('39.5°C'), findsOneWidget);
  });

  testWidgets('GPS: 설정한 동네와 같은 동이면 인증되고 +3.5', (tester) async {
    final h = _Harness(tester);
    await h.pump(gps: () async => '성수동');
    await h.tapText('현재 위치로 인증');
    expect(find.text('40.0°C'), findsOneWidget);
    expect(find.text('동네 인증을 마쳤어요.'), findsOneWidget);
  });

  testWidgets('GPS: 다른 동이면 인증하지 않고 이유를 알려준다', (tester) async {
    final h = _Harness(tester);
    await h.pump(gps: () async => '여천동');
    await h.tapText('현재 위치로 인증');
    expect(find.textContaining('설정한 동네'), findsOneWidget);
    expect(find.text('40.0°C'), findsNothing);
  });

  testWidgets('GPS: 위치를 못 얻으면 인증하지 않는다', (tester) async {
    final h = _Harness(tester);
    await h.pump(gps: () async => null);
    await h.tapText('현재 위치로 인증');
    expect(find.textContaining('현재 위치를 확인하지 못했어요'), findsOneWidget);
  });

  testWidgets('GPS: 동네가 비어 있으면 먼저 설정하라고 안내', (tester) async {
    final h = _Harness(tester);
    await h.pump(location: '', gps: () async => '성수동');
    await h.tapText('현재 위치로 인증');
    expect(find.textContaining('동네를 설정'), findsOneWidget);
  });

  testWidgets('2단계: 옷스타일은 4개까지, 5번째는 안내만', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    await h.next();
    expect(find.text('기본 소개 & 평소 옷스타일'), findsOneWidget);
    for (final s in ProfileTasteOptions.outfitStyles.take(5)) {
      await h.tapText(s);
    }
    expect(find.text('옷스타일은 최대 4개까지 고를 수 있어요.'), findsOneWidget);
    await h.next();
    await h.tapText('건너뛰기'); // 3
    await h.tapText('건너뛰기'); // 4
    await h.tapText('건너뛰기'); // 5 -> 마무리
    final last = h.saved.last;
    expect((last['outfitStyles'] as List).length, 4);
    expect(last['outfitStyles'], ProfileTasteOptions.outfitStyles.take(4).toList());
  });

  testWidgets('2단계: 문구 추천은 시안 4종을 돌아가며 넣고 80자를 넘기지 않는다', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    await h.next();
    await h.tapText('문구 추천');
    expect(find.text(ProfileTasteOptions.bioPresets[0]), findsOneWidget);
    await h.tapText('문구 추천');
    expect(find.text(ProfileTasteOptions.bioPresets[1]), findsOneWidget);
    for (final p in ProfileTasteOptions.bioPresets) {
      expect(p.length <= ProfileTasteOptions.maxBioLength, isTrue, reason: p);
    }
    await tester.enterText(find.byType(TextField), 'ㄱ' * 120);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text.length, ProfileTasteOptions.maxBioLength);
  });

  testWidgets('3단계: 평일만·주말만·전체 프리셋과 FIFO 두 개', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    await h.next();
    await h.next();
    expect(find.text('만남 리듬 & 약속 텐션'), findsWidgets);
    await h.tapText('평일만');
    await h.tapText('1:1 편하게');
    await h.tapText('3~4인 소규모');
    await h.tapText('1/N 깔끔 정산');
    await h.tapText('당일 번개 OK');
    await h.tapText('평일 저녁 식사');
    await h.next();
    await h.tapText('건너뛰기');
    await h.tapText('건너뛰기');
    final last = h.saved.last;
    expect(last['preferredDays'], ['월', '화', '수', '목', '금']);
    expect(last['groupAndSplit'], ['3~4인 소규모', '1/N 깔끔 정산']);
    expect(last['blitzStyle'], '당일 번개 OK');
    expect(last['preferredTimeSlots'], ['평일 저녁 식사']);
  });

  testWidgets('4단계: 주량 하나만, 맵기 단계, 파벌 세부 메뉴와 개수 배지', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    await h.next();
    await h.next();
    await h.next();
    expect(find.text('술취향 & 식성·맵기'), findsOneWidget);
    await h.tapText(ProfileTasteOptions.alcoholCapacities[1]);
    await h.tapText(ProfileTasteOptions.alcoholCapacities[2]);
    await tester.ensureVisible(find.byKey(const ValueKey('spice_pick_3')));
    await tester.tap(find.byKey(const ValueKey('spice_pick_3')));
    await tester.pumpAndSettle();
    final korean = ProfileTasteOptions.foodFactions.first;
    await h.tapText(korean.label);
    await h.tapText(korean.items.first);
    await h.tapText(korean.items[1]);
    expect(find.byKey(const ValueKey('faction_count_korean')), findsOneWidget);
    expect(
        tester
            .widget<Text>(find.descendant(
                of: find.byKey(const ValueKey('faction_count_korean')),
                matching: find.byType(Text)))
            .data,
        '2');
    await h.next();
    await h.tapText('건너뛰기');
    final last = h.saved.last;
    expect(last['alcoholCapacity'], ProfileTasteOptions.alcoholCapacities[2]);
    expect(last['spiceLevel'], 3);
    expect(last['foodDishesByFaction'], {
      'korean': [korean.items[0], korean.items[1]]
    });
  });

  testWidgets('5단계: 놀거리 직접 추가는 20자까지, 중복은 거절, 마지막에 저장·닫힘', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    for (var i = 0; i < 4; i++) {
      await h.next();
    }
    expect(find.text('활동 공간 & 놀거리 & 이상형'), findsOneWidget);
    expect(find.text('완료'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('custom_tag_field')), '보드게임 카페 탐방');
    await h.tapText('추천 태그 추가');
    await tester.enterText(find.byKey(const ValueKey('custom_tag_field')), '보드게임 카페 탐방');
    await h.tapText('추천 태그 추가');
    expect(find.text('이미 있는 태그예요.'), findsOneWidget);
    await h.tapText(ProfileTasteOptions.friendPreferences.first);
    await h.tapText('완료');
    final last = h.saved.last;
    final pillar = ProfileTasteOptions.leisurePillars.first.id;
    expect((last['leisureTagsByPillar'] as Map)[pillar], ['보드게임 카페 탐방']);
    expect(last['friendPreferences'], [ProfileTasteOptions.friendPreferences.first]);
    expect(h.closed, isTrue);
    expect(h.result, isNotNull);
    expect(h.result!.taste.leisureTagsByPillar[pillar], ['보드게임 카페 탐방']);
  });

  testWidgets('건너뛰기: 그 단계에서 고른 것은 저장하지 않고 다음으로', (tester) async {
    final h = _Harness(tester);
    await h.pump();
    await h.tapText('노쇼 ZERO 약속 서약');
    await h.tapText('건너뛰기');
    expect(find.text('기본 소개 & 평소 옷스타일'), findsOneWidget);
    await h.tapText('건너뛰기');
    await h.tapText('건너뛰기');
    await h.tapText('건너뛰기');
    await h.tapText('건너뛰기');
    expect(h.saved, isEmpty);
    expect(h.closed, isTrue);
  });

  testWidgets('저장 payload 에는 새 필드와 한줄 소개만, 전화·온도·권한은 없다', (tester) async {
    final h = _Harness(tester);
    await h.pump(phoneVerified: true);
    await h.tapText('클린 매너 가이드 동의');
    await h.next();
    await tester.enterText(find.byType(TextField), '안녕하세요');
    await tester.pumpAndSettle();
    await h.next();
    final p = h.saved.last;
    expect(p['bio'], '안녕하세요');
    expect((p['trustPledges'] as Map)['cleanManner'], true);
    for (final banned in ['phone', 'phoneNumber', 'email', 'role', 'mannerTemp', 'isPhoneVerified']) {
      expect(p.containsKey(banned), isFalse, reason: banned);
    }
    expect(
        p.keys.toSet(),
        {...const ProfileTaste().toMap().keys, 'bio', 'blitzTodayDate'});
  });

  testWidgets('저장 실패하면 같은 단계에 남고 다시 해달라고 알린다', (tester) async {
    final h = _Harness(tester)..throwOnSave = true;
    await h.pump();
    await h.tapText('노쇼 ZERO 약속 서약');
    await h.next();
    expect(find.text('동네 인증 & 우무 안심 온기'), findsOneWidget);
    expect(find.text('저장하지 못했어요. 잠시 후 다시 해주세요.'), findsOneWidget);
    expect(h.closed, isFalse);
  });

  testWidgets('뒤로가기: 2단계에서는 1단계로, 값은 그대로', (tester) async {
    final h = _Harness(tester);
    await h.pump(phoneVerified: true);
    await h.tapText('노쇼 ZERO 약속 서약');
    await h.next();
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(find.text('동네 인증 & 우무 안심 온기'), findsOneWidget);
    expect(find.text('42.0°C'), findsOneWidget);
  });

  for (final w in [360.0, 430.0]) {
    testWidgets('${w.toInt()}px · 글자 크게: 다섯 단계 모두 넘침 없음', (tester) async {
      final h = _Harness(tester);
      await h.pump(size: Size(w, 740), textScale: 1.4);
      for (var i = 0; i < 5; i++) {
        expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
        if (i < 4) await h.next();
      }
    });
  }

  testWidgets('프로필 수정 화면에 취향 설정 입구가 있고, 열었다가 건너뛰면 돌아온다', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: OomuUiHelpers.buildTheme(),
      home: const ProfileEditScreen(),
    ));
    await tester.pumpAndSettle();
    final entry = find.text('취향·우무 온기 설정');
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileTasteSetupScreen), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('건너뛰기'));
      await tester.pumpAndSettle();
    }
    expect(find.byType(ProfileTasteSetupScreen), findsNothing);
    expect(find.byType(ProfileEditScreen), findsOneWidget);
  });

  group('오늘 번개 가능 · 대략 위치 (#80)', () {
    final today = ProfilePresence.dayKey(DateTime.now());

    testWidgets('3단계에서 켜고 다음을 누르면 오늘 날짜가 저장된다', (tester) async {
      final h = _Harness(tester);
      await h.pump();
      await h.next();
      await h.next();
      expect(find.text('만남 리듬 & 약속 텐션'), findsOneWidget);
      await h.tapText('오늘 번개 가능');
      await h.next();
      expect(h.saved.last['blitzTodayDate'], today);
    });

    testWidgets('끄면 빈 값이 저장된다(어제 켜 둔 채로 남지 않는다)', (tester) async {
      final h = _Harness(tester);
      await h.pump(presence: ProfilePresence(blitzTodayDate: today));
      await h.next();
      await h.next();
      await h.tapText('오늘 번개 가능');
      await h.next();
      expect(h.saved.last['blitzTodayDate'], '');
    });

    testWidgets('이 단계를 건너뛰면 번개 토글도 저장하지 않는다', (tester) async {
      final h = _Harness(tester);
      await h.pump();
      await h.next();
      await h.next();
      await h.tapText('오늘 번개 가능');
      await h.tapText('건너뛰기');
      expect(h.saved, isEmpty);
    });

    testWidgets('GPS 인증이 되면 약 1km 격자로 뭉갠 좌표가 같이 저장된다', (tester) async {
      final h = _Harness(tester);
      await h.pump(
          gps: () async => '성수동', position: () async => (37.54449, 127.05611));
      await h.tapText('현재 위치로 인증');
      await h.next();
      final cell = h.saved.last['geoCell'] as Map;
      expect(cell['lat'], 37.54);
      expect(cell['lng'], 127.06);
    });

    testWidgets('위치를 못 얻으면 좌표는 저장하지 않고 인증만 된다', (tester) async {
      final h = _Harness(tester);
      await h.pump(gps: () async => '성수동', position: () async => null);
      await h.tapText('현재 위치로 인증');
      await h.next();
      expect(h.saved.last.containsKey('geoCell'), isFalse);
      expect((h.saved.last['trustPledges'] as Map)['gpsVerified'], true);
    });

    testWidgets('동네가 다르면 인증도 좌표도 저장하지 않는다', (tester) async {
      final h = _Harness(tester);
      await h.pump(
          gps: () async => '강남동', position: () async => (37.5, 127.0));
      await h.tapText('현재 위치로 인증');
      await h.tapText('노쇼 ZERO 약속 서약');
      await h.next();
      expect(h.saved.last.containsKey('geoCell'), isFalse);
    });

    testWidgets('끝나면 저장된 번개 상태가 결과에 담겨 돌아간다', (tester) async {
      final h = _Harness(tester);
      await h.pump();
      await h.next();
      await h.next();
      await h.tapText('오늘 번개 가능');
      await h.next();
      await h.next();
      await h.tapText('완료');
      expect(h.closed, isTrue);
      expect(h.result!.presence.blitzOn(DateTime.now()), isTrue);
    });

    testWidgets('저장하기 전 안내: 대략 위치가 어떻게 쓰이는지 적혀 있다', (tester) async {
      final h = _Harness(tester);
      await h.pump();
      expect(find.textContaining('약 1km'), findsOneWidget);
    });
  });

  group('직접 추가 태그 모으기 (#81)', () {
    Future<void> toStep5(_Harness h) async {
      for (var i = 0; i < 4; i++) {
        await h.next();
      }
    }

    Future<void> addCustom(WidgetTester tester, _Harness h, String v) async {
      await tester.enterText(find.byKey(const ValueKey('custom_tag_field')), v);
      await h.tapText('추천 태그 추가');
    }

    testWidgets('새로 직접 추가한 태그만, 저장이 된 뒤에 구역과 함께 서버로 보낸다', (tester) async {
      final sent = <String>[];
      final h = _Harness(tester);
      await h.pump(crowdSubmit: (t, p) async {
        sent.add('$p:$t');
        return true;
      });
      await toStep5(h);
      await h.tapText(ProfileTasteOptions.leisurePillars.first.items.first);
      await addCustom(tester, h, '보드게임 카페 탐방');
      expect(sent, isEmpty, reason: '추가만 해서는 보내지 않는다(건너뛰면 취소되므로)');
      await h.tapText('완료');
      expect(sent, ['${ProfileTasteOptions.leisurePillars.first.id}:보드게임 카페 탐방']);
    });

    testWidgets('이미 가지고 있던 직접 추가 태그는 다시 보내지 않는다', (tester) async {
      final sent = <String>[];
      final id = ProfileTasteOptions.leisurePillars.first.id;
      final h = _Harness(tester);
      await h.pump(
        initial: ProfileTaste(leisureTagsByPillar: {
          id: const ['예전에 쓴 태그']
        }),
        crowdSubmit: (t, p) async {
          sent.add(t);
          return true;
        },
      );
      await toStep5(h);
      await h.tapText(ProfileTasteOptions.leisurePillars.first.items.first);
      await h.tapText('완료');
      expect(sent, isEmpty);
    });

    testWidgets('건너뛰면 그 단계에서 추가한 태그는 보내지 않는다', (tester) async {
      final sent = <String>[];
      final h = _Harness(tester);
      await h.pump(crowdSubmit: (t, p) async {
        sent.add(t);
        return true;
      });
      await toStep5(h);
      await addCustom(tester, h, '건너뛸 태그');
      await h.tapText('건너뛰기');
      expect(sent, isEmpty);
    });

    testWidgets('서버 전송이 실패해도 프로필 저장과 마무리는 그대로 된다', (tester) async {
      final h = _Harness(tester);
      await h.pump(crowdSubmit: (t, p) async => throw StateError('down'));
      await toStep5(h);
      await addCustom(tester, h, '실패해도 저장');
      await h.tapText('완료');
      expect(h.closed, isTrue);
      final id = ProfileTasteOptions.leisurePillars.first.id;
      expect((h.saved.last['leisureTagsByPillar'] as Map)[id], ['실패해도 저장']);
    });

    testWidgets('다른 분들이 추천한 태그가 보이고, 누르면 내 태그로 선택된다', (tester) async {
      final asked = <String>[];
      final h = _Harness(tester);
      await h.pump(crowdLoad: (p) async {
        asked.add(p);
        return ['레고 조립 모임', ProfileTasteOptions.leisurePillars.first.items.first];
      });
      await toStep5(h);
      expect(asked, [ProfileTasteOptions.leisurePillars.first.id]);
      expect(find.text('다른 분들이 추천한 태그'), findsOneWidget);
      // 이미 기본 목록에 있는 태그는 추천 구역에 또 나오지 않는다 → 기본 목록 1개 + 추천 0개
      expect(find.text(ProfileTasteOptions.leisurePillars.first.items.first),
          findsOneWidget);
      await h.tapText('레고 조립 모임');
      await h.tapText('완료');
      final id = ProfileTasteOptions.leisurePillars.first.id;
      expect((h.saved.last['leisureTagsByPillar'] as Map)[id], ['레고 조립 모임']);
    });

    testWidgets('추천이 없으면 구역이 아예 안 보인다', (tester) async {
      final h = _Harness(tester);
      await h.pump();
      await toStep5(h);
      expect(find.text('다른 분들이 추천한 태그'), findsNothing);
    });

    testWidgets('추천을 못 불러와도 화면은 정상이다', (tester) async {
      final h = _Harness(tester);
      await h.pump(crowdLoad: (p) async => throw StateError('down'));
      await toStep5(h);
      expect(find.text('다른 분들이 추천한 태그'), findsNothing);
      expect(find.text('추천 태그 추가'), findsOneWidget);
    });
  });
}
