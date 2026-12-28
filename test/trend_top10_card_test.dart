import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_tokens.dart';
import 'package:oomu_app/widgets/balanced_text.dart';
import 'package:oomu_app/widgets/oomu_discovery_lifestyle_hub.dart';
import 'package:oomu_app/widgets/popular_nearby_card.dart';
import 'package:oomu_app/widgets/trend_top10_card.dart';

/// 이슈 #195: 발견 탭 '2040 요즘 관심사' TOP 10.
/// app_config/trend_top10 의 실제 값만, 3일 안에 갱신된 것만 보인다.

const _title = '2040 요즘 관심사';
const _subtitle = '구글 급상승어와 모임 낱말 중 20~40대가 네이버에서 많이 찾은 순';
const _longWord = '골든스테이트 워리어스 대 미네소타 팀버울브스';

String _ago(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();

List<Map<String, dynamic>> _items(int count) => [
      for (var i = 0; i < count; i++)
        {
          'rank': i + 1,
          'keyword': '낱말 ${i + 1}',
          'ratio': 100.0 - i * 9,
          'source': i.isEven ? 'meetup' : 'google',
        },
    ];

Map<String, dynamic> _doc(int count, {Object? updatedAt = 'fresh'}) => {
      'items': _items(count),
      'updatedAt':
          updatedAt == 'fresh' ? _ago(const Duration(hours: 5)) : updatedAt,
    };

String _plain(Widget w) =>
    BalancedText.restore((w as Text).data ?? '').replaceAll('\n', ' ');

Finder _shown(String text) =>
    find.byWidgetPredicate((w) => w is Text && _plain(w) == text);

Future<void> _pumpCard(
  WidgetTester tester, {
  required Future<Map<String, dynamic>?> Function() loader,
  double width = 390,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(child: TrendTop10Card(loader: loader)),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

void _expectHidden(WidgetTester tester) {
  expect(_shown(_title), findsNothing);
  expect(_shown('낱말 1'), findsNothing);
  expect(tester.getSize(find.byType(TrendTop10Card)).height, 0);
}

List<double> _barFactors(WidgetTester tester) => tester
    .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
    .map((box) => box.widthFactor!)
    .toList();

void main() {
  group('아무것도 그리지 않는 경우', () {
    testWidgets('읽는 중', (tester) async {
      final pending = Completer<Map<String, dynamic>?>();
      await _pumpCard(tester, loader: () => pending.future);
      _expectHidden(tester);
      pending.complete(_doc(3));
      await tester.pump();
      await tester.pump();
      expect(_shown(_title), findsOneWidget);
    });

    testWidgets('문서 없음', (tester) async {
      await _pumpCard(tester, loader: () async => null);
      _expectHidden(tester);
    });

    testWidgets('낱말 3개 미만', (tester) async {
      await _pumpCard(tester, loader: () async => _doc(2));
      _expectHidden(tester);
    });

    testWidgets('낱말이나 값이 빠진 줄은 지어내지 않고 빼며, 남은 게 3개 미만이면 숨긴다', (tester) async {
      await _pumpCard(tester,
          loader: () async => {
                ..._doc(0),
                'items': [
                  ..._items(2),
                  {'rank': 3, 'keyword': '  ', 'ratio': 50},
                  {'rank': 4, 'keyword': '값 없음'},
                  '글자',
                ],
              });
      _expectHidden(tester);
    });

    testWidgets('items 가 목록이 아님', (tester) async {
      await _pumpCard(tester, loader: () async => {..._doc(0), 'items': '없음'});
      _expectHidden(tester);
      expect(tester.takeException(), isNull);
    });

    final stale = <String, Object?>{
      '3일 넘게 지남': _ago(const Duration(days: 3, minutes: 5)),
      '못 읽는 글자': '어제',
      '값 없음': null,
      '글자가 아님': 1766900000,
    };
    for (final entry in stale.entries) {
      testWidgets('updatedAt ${entry.key}', (tester) async {
        await _pumpCard(tester,
            loader: () async => _doc(5, updatedAt: entry.value));
        _expectHidden(tester);
      });
    }
  });

  testWidgets('3일이 안 지났으면 보인다(수집 스크립트가 쓰는 +00:00 형식)', (tester) async {
    final at = _ago(const Duration(days: 2, hours: 23))
        .replaceFirst(RegExp(r'Z$'), '+00:00');
    await _pumpCard(tester, loader: () async => _doc(3, updatedAt: at));
    expect(_shown(_title), findsOneWidget);
    expect(_shown(_subtitle), findsOneWidget);
    expect(_shown('낱말 3'), findsOneWidget);
    expect(_shown('더보기'), findsNothing);
  });

  testWidgets('5개만 보이고 더보기로 10개까지, 접기로 되돌린다', (tester) async {
    await _pumpCard(tester, loader: () async => _doc(12));
    expect(_shown('낱말 5'), findsOneWidget);
    expect(_shown('낱말 6'), findsNothing);
    await tester.tap(_shown('더보기'));
    await tester.pump();
    expect(_shown('낱말 10'), findsOneWidget);
    expect(_shown('낱말 11'), findsNothing);
    await tester.tap(_shown('접기'));
    await tester.pump();
    expect(_shown('낱말 6'), findsNothing);
  });

  testWidgets('순위대로 세우고 막대 길이는 ratio/100 (검정, 바탕 테두리색, 높이 8)', (tester) async {
    await _pumpCard(tester,
        loader: () async => {
              ..._doc(0),
              'items': [
                {'rank': 2, 'keyword': '전시', 'ratio': 40},
                {'rank': 1, 'keyword': '러닝', 'ratio': 100},
                {'rank': 3, 'keyword': '등산', 'ratio': 12.5},
              ],
            });
    expect(tester.getTopLeft(_shown('러닝')).dy,
        lessThan(tester.getTopLeft(_shown('전시')).dy));
    expect(_barFactors(tester), [1.0, 0.4, 0.125]);

    final fill = find.byType(FractionallySizedBox).at(1);
    final track =
        find.ancestor(of: fill, matching: find.byType(Container)).first;
    final fillBox =
        find.descendant(of: fill, matching: find.byType(DecoratedBox));
    expect(tester.getSize(track).height, 8);
    expect(tester.getSize(fillBox).height, 8);
    expect(tester.getSize(fillBox).width,
        closeTo(tester.getSize(track).width * 0.4, 0.5));
    BoxDecoration decoration(Finder f) =>
        tester.widget<Container>(f).decoration! as BoxDecoration;
    expect(decoration(track).color, OomuTokens.border);
    expect(
        decoration(track).borderRadius, BorderRadius.circular(OomuTokens.r6));
    final fillDecoration =
        tester.widget<DecoratedBox>(fillBox).decoration as BoxDecoration;
    expect(fillDecoration.color, OomuTokens.textPrimary);
  });

  testWidgets('보기 전용: 누를 수 있는 것은 더보기뿐', (tester) async {
    await _pumpCard(tester, loader: () async => _doc(10));
    final card = find.byType(TrendTop10Card);
    expect(find.descendant(of: card, matching: find.byType(InkWell)),
        findsOneWidget);
    expect(find.descendant(of: card, matching: find.byType(GestureDetector)),
        findsOneWidget); // InkWell 안의 것
    expect(
        find.descendant(of: card, matching: find.byType(Icon)), findsNothing);
  });

  testWidgets('읽기에 실패하면 안내와 다시 시도가 뜨고, 다시 읽는다', (tester) async {
    var calls = 0;
    await _pumpCard(tester, loader: () async {
      calls++;
      if (calls == 1) throw StateError('offline');
      return _doc(3);
    });
    expect(find.text('관심사를 불러오지 못했어요'), findsOneWidget);
    expect(_shown(_title), findsNothing);
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('관심사를 불러오지 못했어요'), findsNothing);
    expect(_shown('낱말 1'), findsOneWidget);
  });

  testWidgets('8초 안에 못 읽으면 실패로 안내한다', (tester) async {
    await _pumpCard(tester,
        loader: () => Completer<Map<String, dynamic>?>().future);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('관심사를 불러오지 못했어요'), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('폭 320 글자 $scale배: 긴 낱말은 2줄 …, 넘침 없음', (tester) async {
      await _pumpCard(
        tester,
        width: 320,
        textScale: scale,
        loader: () async => {
          ..._doc(0),
          'items': [
            {'rank': 1, 'keyword': _longWord, 'ratio': 100},
            for (var i = 2; i <= 10; i++)
              {'rank': i, 'keyword': '원데이클래스$i', 'ratio': 100 - i * 9},
          ],
        },
      );
      await tester.tap(_shown('더보기'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final word = find.byWidgetPredicate(
          (w) => w is Text && _plain(w).startsWith('골든스테이트'));
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: word, matching: find.byType(RichText)));
      expect(paragraph.maxLines, 2);
      expect(tester.widget<Text>(word).overflow, TextOverflow.ellipsis);
      // 10 이라는 순위 글자도 한 줄이어야 한다.
      final rank = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text('10'), matching: find.byType(RichText)));
      expect(rank.size.height, lessThan(15 * scale * 2));
      expect(tester.getSize(find.byType(FractionallySizedBox).first).width,
          greaterThan(0));
    });
  }

  testWidgets('발견 탭에서 우리 동네 지금 인기 바로 아래에 붙는다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OomuDiscoveryLifestyleHub(currentLocation: '전남 여수시 화장동'),
        ),
      ),
    ));
    await tester.pump();
    final column = tester.widget<Column>(find
        .ancestor(
            of: find.byType(PopularNearbyCard), matching: find.byType(Column))
        .first);
    final index =
        column.children.indexWhere((child) => child is PopularNearbyCard);
    expect(column.children[index + 1], isA<TrendTop10Card>());
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
