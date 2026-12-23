import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/chat_screen.dart';
import 'package:oomu_app/services/chat_repository.dart';
import 'package:oomu_app/utils/oomu_ui_helpers.dart';

import 'oomu_chat_navigation_test.dart' show FakeChatRepository;

/// #131 — 채팅 탭 검색을 검색창 하나로(A안), 대소문자 무시, 마지막 방이 하단 바에 안 가리게.
class _Rooms extends FakeChatRepository {
  _Rooms(this.titles);
  final List<String> titles;

  @override
  Stream<List<ChatData>> rooms(String uid) => Stream.value([
        for (var i = 0; i < titles.length; i++)
          {
            'id': 'r$i',
            'title': titles[i],
            'participants': ['a', 'b'],
          }
      ]);
}

const _hint = '대화방 이름 검색';

Future<void> _show(WidgetTester tester, List<String> titles,
    {double bottom = 0, double width = 390, double scale = 1}) async {
  await tester.binding.setSurfaceSize(Size(width, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    theme: OomuUiHelpers.buildTheme(),
    home: MediaQuery(
      data: MediaQueryData(
          size: Size(width, 844),
          textScaler: TextScaler.linear(scale),
          padding: EdgeInsets.only(bottom: bottom)),
      child: ChatScreen(isEmbedded: true, repository: _Rooms(titles)),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

Size _boxAround(WidgetTester tester, Finder inner) => tester
    .getSize(find.ancestor(of: inner, matching: find.byType(Container)).first);

void main() {
  testWidgets('검색 여는 곳은 검색창 하나', (tester) async {
    await _show(tester, ['보드게임 모임']);
    expect(find.byTooltip('대화방 검색'), findsNothing);
    expect(tester.widget<AppBar>(find.byType(AppBar)).actions ?? const [],
        isEmpty);
    expect(find.text(_hint), findsOneWidget);
    expect(_boxAround(tester, find.text(_hint)).height, 48);
  });

  testWidgets('검색창을 눌러 찾고, × 로 지우고 닫는다', (tester) async {
    await _show(tester, ['보드게임 모임', '러닝 크루']);
    await tester.tap(find.text(_hint));
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.style!.fontSize, 16);
    expect(_boxAround(tester, find.byType(TextField)).height, 48);

    await tester.enterText(find.byType(TextField), '러닝');
    await tester.pump();
    expect(find.text('러닝 크루'), findsOneWidget);
    expect(find.text('보드게임 모임'), findsNothing);

    final close = find.byTooltip('검색 닫기');
    expect(tester.getSize(close).width, greaterThanOrEqualTo(44));
    await tester.tap(close);
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('보드게임 모임'), findsOneWidget);
    expect(find.text(_hint), findsOneWidget);
  });

  testWidgets('영문은 대소문자를 가리지 않는다', (tester) async {
    await _show(tester, ['[codex QA] 모임', '러닝 크루']);
    await tester.tap(find.text(_hint));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'CODEX');
    await tester.pump();
    expect(find.text('[codex QA] 모임'), findsOneWidget);
    expect(find.text('러닝 크루'), findsNothing);
  });

  testWidgets('하단 바가 있으면 목록 끝에 그만큼 여백', (tester) async {
    await _show(tester, ['보드게임 모임'], bottom: 120);
    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.padding!.resolve(TextDirection.ltr).bottom,
        greaterThanOrEqualTo(136));
  });

  testWidgets('글자를 3배로 키워도 검색창이 안 넘친다', (tester) async {
    await _show(tester, const [], width: 360, scale: 3);
    expect(tester.takeException(), isNull);
  });
}
