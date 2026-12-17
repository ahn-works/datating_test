import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/constants/profile_taste_options.dart';
import 'package:oomu_app/utils/profile_taste.dart';

// 이슈 #79 프로필 새 시안(5단계 설정·시안 A 미리보기)의 데이터 규칙.
// 기준: docs/design_references/profile_taste_v1/HANDOFF.md
void main() {
  group('우무 온기 계산 (시안 §2.1 Step 1)', () {
    test('다섯 가지를 모두 채우면 50.0°C 이고 달성이다', () {
      const p = TrustPledges(
          gps: true, phone: true, noShow: true, transparentSplit: true, cleanManner: true);
      expect(p.warmth, 50.0);
      expect(p.warmthText, '50.0');
      expect(p.isFull, isTrue);
      expect(p.gaugePercent, 100);
    });

    test('아무것도 없으면 기본 36.5°C 이고 달성이 아니다', () {
      const p = TrustPledges();
      expect(p.warmth, 36.5);
      expect(p.warmthText, '36.5');
      expect(p.isFull, isFalse);
      expect(p.gaugePercent, 0);
    });

    test('GPS + 휴대폰만 있으면 43.0°C (시안의 미입력 예시와 같다)', () {
      const p = TrustPledges(gps: true, phone: true);
      expect(p.warmthText, '43.0');
      expect(p.isFull, isFalse);
    });

    test('항목마다 점수가 시안과 같다(+3.5 +3.0 +2.5 +2.5 +2.0)', () {
      expect(const TrustPledges(gps: true).warmth, 40.0);
      expect(const TrustPledges(phone: true).warmth, 39.5);
      expect(const TrustPledges(noShow: true).warmth, 39.0);
      expect(const TrustPledges(transparentSplit: true).warmth, 39.0);
      expect(const TrustPledges(cleanManner: true).warmth, 38.5);
    });

    test('연결된 개수를 센다', () {
      expect(const TrustPledges(gps: true, noShow: true).onCount, 2);
    });
  });

  group('users 문서 읽기 (fromUserDoc)', () {
    test('문서가 비었거나 null 이어도 빈 값으로 안전하게 만든다', () {
      for (final doc in <Map<String, dynamic>?>[null, <String, dynamic>{}]) {
        final t = ProfileTaste.fromUserDoc(doc);
        expect(t.outfitStyles, isEmpty);
        expect(t.preferredDays, isEmpty);
        expect(t.alcoholCapacity, '');
        expect(t.spiceLevel, 0);
        expect(t.foodDishesByFaction, isEmpty);
        expect(t.leisureTagsByPillar, isEmpty);
        expect(t.friendPreferences, isEmpty);
        expect(t.trust.warmth, 36.5);
        expect(t.hasAnyTaste, isFalse);
      }
    });

    test('타입이 틀린 값은 무시한다(앱이 죽지 않는다)', () {
      final t = ProfileTaste.fromUserDoc({
        'outfitStyles': '문자열',
        'preferredDays': 5,
        'spiceLevel': 'x',
        'foodDishesByFaction': ['a'],
        'leisureTagsByPillar': 3,
        'trustPledges': 'yes',
        'alcoholTypes': ['소주', 7, null],
      });
      expect(t.outfitStyles, isEmpty);
      expect(t.preferredDays, isEmpty);
      expect(t.spiceLevel, 0);
      expect(t.foodDishesByFaction, isEmpty);
      expect(t.leisureTagsByPillar, isEmpty);
      expect(t.alcoholTypes, ['소주']);
    });

    test('매운맛은 1~5 밖이면 미설정(0)으로 본다', () {
      expect(ProfileTaste.fromUserDoc({'spiceLevel': 3}).spiceLevel, 3);
      expect(ProfileTaste.fromUserDoc({'spiceLevel': 0}).spiceLevel, 0);
      expect(ProfileTaste.fromUserDoc({'spiceLevel': 9}).spiceLevel, 0);
      expect(ProfileTaste.fromUserDoc({'spiceLevel': -1}).spiceLevel, 0);
    });

    test('휴대폰 인증은 문서의 isPhoneVerified 만 믿는다(스스로 적은 값은 무시)', () {
      final selfClaimed = ProfileTaste.fromUserDoc({
        'trustPledges': {'phoneVerified': true, 'gpsVerified': true},
      });
      expect(selfClaimed.trust.phone, isFalse);
      // 동네 인증도 마찬가지: 서버가 적는 gpsVerifiedAt 만 믿는다(#82).
      expect(selfClaimed.trust.gps, isFalse);
      expect(ProfileTaste.fromUserDoc({'gpsVerifiedAt': 1700000000000}).trust.gps,
          isTrue);
      expect(ProfileTaste.fromUserDoc({'gpsVerifiedAt': null}).trust.gps,
          isFalse);

      final real = ProfileTaste.fromUserDoc({'isPhoneVerified': true});
      expect(real.trust.phone, isTrue);
      expect(real.trust.warmth, 39.5);
    });

    test('서약 세 가지는 저장된 값, GPS 는 서버 기록(gpsVerifiedAt)을 읽는다', () {
      final t = ProfileTaste.fromUserDoc({
        'gpsVerifiedAt': 1700000000000,
        'trustPledges': {
          'noShowPledge': true,
          'transparentSplit': false,
          'cleanManner': true,
        },
      });
      expect(t.trust.gps, isTrue);
      expect(t.trust.noShow, isTrue);
      expect(t.trust.transparentSplit, isFalse);
      expect(t.trust.cleanManner, isTrue);
    });

    test('음식·놀거리는 알려진 묶음만 읽고, 빈 목록은 버린다', () {
      final t = ProfileTaste.fromUserDoc({
        'foodDishesByFaction': {
          'korean': ['김치찌개'],
          'japanese': <String>[],
          'unknown_faction': ['아무거나'],
        },
        'leisureTagsByPillar': {
          'movie': ['SF·판타지'],
          'game': <String>[],
          'weird': ['x'],
        },
      });
      expect(t.foodDishesByFaction.keys, ['korean']);
      expect(t.leisureTagsByPillar.keys, ['movie']);
    });
  });

  group('users 문서에 쓰기 (toMap)', () {
    test('새 필드만 담고, 온도·전화·이메일은 절대 담지 않는다', () {
      final t = ProfileTaste.fromUserDoc({
        'outfitStyles': ['미니멀·모던'],
        'isPhoneVerified': true,
        'trustPledges': {'noShowPledge': true},
      });
      final m = t.toMap();
      expect(m.keys.toSet(), {
        'outfitStyles',
        'preferredDays',
        'preferredTimeSlots',
        'blitzStyle',
        'contactTempo',
        'groupAndSplit',
        'alcoholCapacity',
        'alcoholTypes',
        'barAtmospheres',
        'spiceLevel',
        'foodDishesByFaction',
        'workoutVenues',
        'leisureTagsByPillar',
        'friendPreferences',
        'trustPledges',
      });
      for (final banned in [
        'mannerTemp',
        'isPhoneVerified',
        'phone',
        'phoneNumber',
        'email',
        'role',
      ]) {
        expect(m.containsKey(banned), isFalse, reason: banned);
      }
      // 휴대폰 인증은 저장하지 않는다(문서의 실제 값에서 읽는다)
      final pledges = m['trustPledges'] as Map<String, dynamic>;
      expect(pledges.containsKey('phoneVerified'), isFalse);
      expect(pledges['noShowPledge'], isTrue);
    });

    test('쓰고 다시 읽어도 같은 값이다', () {
      final original = ProfileTaste.fromUserDoc({
        'outfitStyles': ['꾸안꾸 캐주얼', '올블랙'],
        'preferredDays': ['화', '목'],
        'blitzStyle': '당일 번개 OK',
        'alcoholCapacity': '1병 정도',
        'spiceLevel': 4,
        'foodDishesByFaction': {
          'korean': ['김치찌개', '제육볶음']
        },
        'leisureTagsByPillar': {
          'travel': ['야경 드라이브']
        },
        'trustPledges': {'cleanManner': true},
      });
      final again = ProfileTaste.fromUserDoc(original.toMap());
      expect(again.outfitStyles, original.outfitStyles);
      expect(again.preferredDays, original.preferredDays);
      expect(again.blitzStyle, original.blitzStyle);
      expect(again.alcoholCapacity, original.alcoholCapacity);
      expect(again.spiceLevel, 4);
      expect(again.foodDishesByFaction, original.foodDishesByFaction);
      expect(again.leisureTagsByPillar, original.leisureTagsByPillar);
      expect(again.trust.cleanManner, isTrue);
    });
  });

  group('고르기 규칙', () {
    test('옷스타일은 최대 4개, 5번째는 거절한다', () {
      var list = <String>[];
      for (final s in ['a', 'b', 'c', 'd']) {
        list = toggleLimited(list, s, max: 4)!;
      }
      expect(list.length, 4);
      expect(toggleLimited(list, 'e', max: 4), isNull);
      // 이미 고른 건 다시 누르면 빠진다
      expect(toggleLimited(list, 'b', max: 4), ['a', 'c', 'd']);
    });

    test('인원·정산은 최대 2개, 3번째를 고르면 가장 먼저 고른 것이 빠진다', () {
      var list = <String>[];
      list = toggleFifo(list, '1:1 편하게', max: 2);
      list = toggleFifo(list, '1/N 깔끔 정산', max: 2);
      list = toggleFifo(list, '3~4인 소규모', max: 2);
      expect(list, ['1/N 깔끔 정산', '3~4인 소규모']);
      expect(toggleFifo(list, '3~4인 소규모', max: 2), ['1/N 깔끔 정산']);
    });

    test('직접 추가 태그는 앞뒤 공백을 지우고, 빈 값·중복·너무 긴 값을 거절한다', () {
      expect(normalizeCustomTag('  동네 러닝  ', const []), '동네 러닝');
      expect(normalizeCustomTag('   ', const []), isNull);
      expect(normalizeCustomTag('동네 러닝', ['동네 러닝']), isNull);
      expect(normalizeCustomTag('가' * 21, const []), isNull);
      expect(normalizeCustomTag('가' * 20, const []), isNotNull);
    });
  });

  group('미리보기용 묶음·완성도', () {
    test('음식은 파벌 순서대로, 고른 것만 묶어서 준다', () {
      final t = ProfileTaste.fromUserDoc({
        'foodDishesByFaction': {
          'japanese': ['라멘'],
          'korean': ['김치찌개', '된장찌개'],
        },
      });
      final entries = t.foodEntries;
      expect(entries.map((e) => e.label), ['한식파', '일식파']);
      expect(entries.first.tags, ['김치찌개', '된장찌개']);
      expect(t.foodDishCount, 3);
    });

    test('놀거리는 영화·맛집·여행·게임 순서로 묶는다', () {
      final t = ProfileTaste.fromUserDoc({
        'leisureTagsByPillar': {
          'game': ['보드게임 카페'],
          'movie': ['SF·판타지'],
        },
      });
      expect(t.leisureEntries.map((e) => e.label), ['영화', '게임']);
      expect(t.leisureCount, 2);
    });

    test('완성도: 비어 있으면 35, 모두 채우면 100 (시안 계산식)', () {
      final empty = ProfileTaste.fromUserDoc(null);
      expect(empty.completeness, 35);
      final full = ProfileTaste.fromUserDoc({
        'isPhoneVerified': true,
        'gpsVerifiedAt': 1700000000000,
        'trustPledges': {
          'noShowPledge': true,
          'transparentSplit': true,
          'cleanManner': true,
        },
        'outfitStyles': ['올블랙'],
        'preferredDays': ['토'],
        'alcoholTypes': ['소주'],
        'foodDishesByFaction': {
          'korean': ['김치찌개']
        },
        'leisureTagsByPillar': {
          'movie': ['SF·판타지']
        },
      });
      expect(full.completeness, 100);
    });
  });

  group('태그 표시 다듬기', () {
    test('앞에 붙은 이모지·기호를 지우고 글자만 보여준다(시안은 이모지 없음)', () {
      expect(displayTag('☕ 카페투어'), '카페투어');
      expect(displayTag('🏃‍♀️ 한강러닝'), '한강러닝');
      expect(displayTag('🏕️ 주말캠핑'), '주말캠핑');
      expect(displayTag('  러닝 '), '러닝');
      expect(displayTag('SF·판타지'), 'SF·판타지');
    });

    test('이모지만 있으면 원래 글을 그대로 둔다', () {
      expect(displayTag('☕'), '☕');
    });
  });

  group('시안 목록(데이터) 규모', () {
    test('시안과 같은 개수다', () {
      expect(ProfileTasteOptions.outfitStyles.length, 14);
      expect(ProfileTasteOptions.alcoholCapacities.length, 5);
      expect(ProfileTasteOptions.alcoholTypes.length, 12);
      expect(ProfileTasteOptions.barAtmospheres.length, 12);
      expect(ProfileTasteOptions.spiceSteps.length, 5);
      expect(ProfileTasteOptions.foodFactions.length, 9);
      expect(ProfileTasteOptions.workoutTabs.length, 5);
      for (final w in ProfileTasteOptions.workoutTabs) {
        expect(w.items.length, 5, reason: w.label);
      }
      expect(ProfileTasteOptions.leisurePillars.length, 4);
      for (final p in ProfileTasteOptions.leisurePillars) {
        expect(p.items.length, 20, reason: p.label);
      }
      expect(ProfileTasteOptions.friendPreferences.length, 10);
      expect(ProfileTasteOptions.timeSlots.length, 7);
      expect(ProfileTasteOptions.weekDays, ['월', '화', '수', '목', '금', '토', '일']);
    });

    test('같은 목록 안에 중복 항목이 없다', () {
      for (final list in [
        ProfileTasteOptions.outfitStyles,
        ProfileTasteOptions.alcoholTypes,
        ProfileTasteOptions.barAtmospheres,
        ProfileTasteOptions.friendPreferences,
        ProfileTasteOptions.timeSlots,
        for (final f in ProfileTasteOptions.foodFactions) f.items,
        for (final w in ProfileTasteOptions.workoutTabs) w.items,
        for (final p in ProfileTasteOptions.leisurePillars) p.items,
      ]) {
        expect(list.toSet().length, list.length);
      }
    });

    test('이모지가 하나도 없다 (시안 QA 4번)', () {
      final emoji = RegExp(
          r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
          unicode: true);
      final all = <String>[
        ...ProfileTasteOptions.outfitStyles,
        ...ProfileTasteOptions.timeSlots,
        ...ProfileTasteOptions.alcoholCapacities,
        ...ProfileTasteOptions.alcoholTypes,
        ...ProfileTasteOptions.barAtmospheres,
        ...ProfileTasteOptions.friendPreferences,
        ...ProfileTasteOptions.bioPresets,
        for (final f in ProfileTasteOptions.foodFactions) ...f.items,
        for (final w in ProfileTasteOptions.workoutTabs) ...w.items,
        for (final p in ProfileTasteOptions.leisurePillars) ...p.items,
      ];
      for (final s in all) {
        expect(emoji.hasMatch(s), isFalse, reason: s);
      }
    });
  });

  group('ProfileTaste.copyWith', () {
    test('바꾼 칸만 바뀌고 나머지는 그대로', () {
      const base = ProfileTaste(
        outfitStyles: ['스트릿'],
        blitzStyle: '당일 번개 OK',
        spiceLevel: 2,
        trust: TrustPledges(phone: true),
      );
      final next = base.copyWith(spiceLevel: 4, alcoholCapacity: '반 병 이하');
      expect(next.spiceLevel, 4);
      expect(next.alcoholCapacity, '반 병 이하');
      expect(next.outfitStyles, ['스트릿']);
      expect(next.blitzStyle, '당일 번개 OK');
      expect(next.trust.phone, isTrue);
    });

    test('빈 값으로도 바꿀 수 있다(주량 해제 등)', () {
      const base = ProfileTaste(blitzStyle: '당일 번개 OK', outfitStyles: ['스트릿']);
      final next = base.copyWith(blitzStyle: '', outfitStyles: const []);
      expect(next.blitzStyle, '');
      expect(next.outfitStyles, isEmpty);
    });
  });

  test('저장할 값(toMap)에는 서버만 쓰는 동네 인증 값이 없다 (#82)', () {
    final m = const ProfileTaste(
            trust: TrustPledges(gps: true, noShow: true))
        .toMap();
    expect((m['trustPledges'] as Map).containsKey('gpsVerified'), isFalse);
    expect(m.containsKey('gpsVerifiedAt'), isFalse);
    expect(m.containsKey('geoCell'), isFalse);
    expect((m['trustPledges'] as Map)['noShowPledge'], true);
  });
}
