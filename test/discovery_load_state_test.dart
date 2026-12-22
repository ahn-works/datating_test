import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:oomu_app/utils/discovery_load.dart';
import 'package:oomu_app/widgets/discovery_failure_band.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';

void main() {
  group('loadWithTimeout (이슈 #98 AC-01)', () {
    test('제한 안에 오면 데이터를 돌려준다', () async {
      final r = await loadWithTimeout<List<int>>(() async => [1, 2]);
      expect(r.failed, isFalse);
      expect(r.data, [1, 2]);
    });

    test('예외가 나면 실패로 돌려준다(빈 목록과 구분)', () async {
      final r = await loadWithTimeout<List<int>>(() async => throw StateError('x'));
      expect(r.failed, isTrue);
      expect(r.data, isNull);
    });

    test('빈 목록은 실패가 아니다', () async {
      final r = await loadWithTimeout<List<int>>(() async => <int>[]);
      expect(r.failed, isFalse);
      expect(r.data, isEmpty);
    });

    testWidgets('8초가 지나면 실패로 돌려준다', (tester) async {
      DiscoveryLoad<int>? result;
      loadWithTimeout<int>(() => Completer<int>().future)
          .then((v) => result = v);
      await tester.pump(const Duration(seconds: 7));
      expect(result, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(result, isNotNull);
      expect(result!.failed, isTrue);
    });

    test('기본 제한 시간은 8초', () {
      expect(kDiscoveryLoadTimeout, const Duration(seconds: 8));
    });
  });

  group('discoveryStatus', () {
    test('실패와 빈 결과를 구분한다', () {
      expect(discoveryStatus(loading: true, failed: false, count: 0),
          DiscoveryLoadStatus.loading);
      expect(discoveryStatus(loading: false, failed: true, count: 0),
          DiscoveryLoadStatus.failed);
      expect(discoveryStatus(loading: false, failed: false, count: 0),
          DiscoveryLoadStatus.empty);
      expect(discoveryStatus(loading: false, failed: false, count: 3),
          DiscoveryLoadStatus.ready);
    });
  });

  group('영화 표시 (AC-04)', () {
    test('period 가 있으면 날짜 자리에 period, 평점 없으면 숨김', () {
      expect(
        movieMetaText(period: '2026.12.10 ~ 2026.12.31', genre: '박스오피스'),
        '2026.12.10 ~ 2026.12.31 · 박스오피스',
      );
    });

    test('평점이 있으면 보인다', () {
      expect(movieMetaText(period: '12.10', rating: 8.4, genre: '드라마'),
          '12.10 · 8.4 · 드라마');
    });

    test('가짜 기본값 9.2 는 만들어 내지 않는다', () {
      final t = movieMetaText(period: '12.10', genre: '드라마');
      expect(t.contains('9.2'), isFalse);
    });

    test('period 가 없으면 date, 둘 다 없으면 날짜 자리는 비운다', () {
      expect(movieMetaText(date: '2026-12-01', genre: '드라마'), '2026-12-01 · 드라마');
      expect(movieMetaText(genre: '드라마'), '드라마');
      expect(movieMetaText(period: '  ', date: '', genre: ''), '');
    });
  });

  group('실패 안내 문구 (시안 B)', () {
    test('섹션별 문구', () {
      expect(discoveryFailureMessage(DiscoverySection.movies), '영화를 불러오지 못했어요');
      expect(discoveryFailureMessage(DiscoverySection.trends), '트렌드를 불러오지 못했어요');
      expect(discoveryFailureMessage(DiscoverySection.travel), '여행지를 불러오지 못했어요');
    });
  });

  group('DiscoveryFailureBand', () {
    testWidgets('문구·다시 시도·44px 터치영역·토큰 모양', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DiscoveryFailureBand(
            message: '영화를 불러오지 못했어요',
            onRetry: () => taps++,
          ),
        ),
      ));
      expect(find.text('영화를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
      final btn = find.ancestor(
          of: find.text('다시 시도'), matching: find.byType(InkWell));
      expect(tester.getSize(btn.first).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(btn.first).width, greaterThanOrEqualTo(44));
      final box = tester.widget<Container>(find.descendant(
          of: find.byType(DiscoveryFailureBand),
          matching: find.byType(Container)).first);
      final deco = box.decoration as BoxDecoration;
      expect(deco.color, OomuTokens.surfaceMuted);
      expect(deco.borderRadius, BorderRadius.circular(OomuTokens.r12));
      final label = tester.widget<Text>(find.text('다시 시도'));
      expect(label.style!.color, OomuTokens.coralText);
      expect(label.style!.fontWeight, FontWeight.w600);
      await tester.tap(find.text('다시 시도'));
      expect(taps, 1);
    });

    testWidgets('다시 읽는 중에는 \'불러오는 중…\' 이 보이고 누를 수 없다', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DiscoveryFailureBand(
            message: '영화를 불러오지 못했어요',
            onRetry: () => taps++,
            retrying: true,
          ),
        ),
      ));
      expect(find.text('불러오는 중…'), findsOneWidget);
      expect(find.text('다시 시도'), findsNothing);
      expect(find.text('영화를 불러오지 못했어요'), findsOneWidget);
      await tester.tap(find.text('불러오는 중…'));
      expect(taps, 0);
    });
  });
}
