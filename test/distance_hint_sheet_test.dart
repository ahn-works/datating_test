import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_button.dart';
import 'package:oomu_app/widgets/distance_hint_sheet.dart';

/// #35 — '거리 보기' 칩을 누르면 올라오는 안내 시트.
void main() {
  Future<void> open(
    WidgetTester tester, {
    required Future<String?> Function() onAllow,
    required VoidCallback onPick,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => DistanceHintSheet.show(context,
                  onAllow: onAllow, onPickNeighborhood: onPick),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('안내 문구와 두 버튼이 보인다', (tester) async {
    await open(tester, onAllow: () async => null, onPick: () {});
    expect(find.text('위치가 꺼져 있어요'), findsOneWidget);
    expect(find.textContaining('거리를 보여 드려요'), findsOneWidget);
    expect(find.text('위치 허용하기'), findsOneWidget);
    expect(find.text('동네 직접 선택'), findsOneWidget);
  });

  testWidgets('허용에 성공하면(null) 시트가 닫힌다', (tester) async {
    var asked = 0;
    await open(tester, onAllow: () async {
      asked++;
      return null;
    }, onPick: () {});
    await tester.tap(find.text('위치 허용하기'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('위치가 꺼져 있어요'), findsNothing);
  });

  testWidgets('허용하지 못하면 이유를 시트 안에 보이고 닫지 않는다', (tester) async {
    await open(tester,
        onAllow: () async => '설정에서 위치 권한을 허용해 주세요', onPick: () {});
    await tester.tap(find.text('위치 허용하기'));
    await tester.pumpAndSettle();
    expect(find.text('설정에서 위치 권한을 허용해 주세요'), findsOneWidget);
    expect(find.text('위치가 꺼져 있어요'), findsOneWidget);
  });

  testWidgets('허용 요청 중에는 버튼을 다시 눌러도 한 번만 요청한다', (tester) async {
    var asked = 0;
    await open(tester, onAllow: () async {
      asked++;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return '잠시 후 다시 시도해 주세요';
    }, onPick: () {});
    await tester.tap(find.text('위치 허용하기'));
    await tester.pump();
    await tester.tap(find.byType(OomuButton).first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(asked, 1);
  });

  testWidgets('동네 직접 선택을 누르면 시트가 닫히고 선택 화면을 연다', (tester) async {
    var picked = 0;
    await open(tester, onAllow: () async => null, onPick: () => picked++);
    await tester.tap(find.text('동네 직접 선택'));
    await tester.pumpAndSettle();
    expect(picked, 1);
    expect(find.text('위치가 꺼져 있어요'), findsNothing);
  });

  testWidgets('허용 요청이 예외로 끝나도 안내를 보이고 시트가 멈추지 않는다', (tester) async {
    await open(tester, onAllow: () async => throw StateError('plugin'), onPick: () {});
    await tester.tap(find.text('위치 허용하기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('다시 시도'), findsOneWidget);
    expect(find.text('위치가 꺼져 있어요'), findsOneWidget);
  });
}
