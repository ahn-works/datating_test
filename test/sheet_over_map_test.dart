import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/ui/oomu_sheet.dart';
import 'package:oomu_app/utils/platform_view_shield.dart';

/// #276: 웹에서 모임 상세의 시트를 열어도 밑에 있는 지도(iframe)가 클릭을 먼저 받아,
/// 지도와 겹친 신고 사유가 눌리지 않았다. 지도 위로 뜨는 시트는 지도를 막고 닫으면 되돌린다.
void main() {
  setUp(PlatformViewShield.resetForTest);
  tearDown(PlatformViewShield.resetForTest);

  testWidgets('확인 시트가 떠 있는 동안 지도를 막고, 어떻게 닫아도 되돌린다', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const Scaffold();
    })));

    for (final close in ['취소', '삭제']) {
      final result =
          OomuSheet.confirm(context, title: '제목', message: '내용');
      await tester.pumpAndSettle();
      expect(PlatformViewShield.depth, 1, reason: close);
      await tester.tap(find.text(close));
      await tester.pumpAndSettle();
      expect(await result, close == '삭제');
      expect(PlatformViewShield.depth, 0, reason: close);
    }

    // 뒤로가기로 닫기
    OomuSheet.confirm(context, title: '제목', message: '내용');
    await tester.pumpAndSettle();
    expect(PlatformViewShield.depth, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(PlatformViewShield.depth, 0);
  });

  test('모임 상세의 시트는 모두 지도를 막는다', () {
    final s = File('lib/screens/oomu_detail_screen.dart').readAsStringSync();
    final calls = RegExp(r'OomuSheet\.show(?:<[^(]*>)?\(').allMatches(s).toList();
    expect(calls, hasLength(3));
    for (final m in calls) {
      final args = s.substring(m.end, s.indexOf('builder:', m.end));
      expect(args, contains('shieldPlatformViews: true'));
    }
  });

  test('탐색 화면의 필터 시트도 지도를 막고, 닫히면 되돌린다', () {
    final s = File('lib/screens/explore_map_screen.dart').readAsStringSync();
    final i = s.indexOf('void _showFilterModal(');
    final seg = s.substring(i, s.indexOf('\n  }\n', i));
    expect(seg.indexOf('PlatformViewShield.acquire()'), isNonNegative);
    expect(seg, contains('.whenComplete(PlatformViewShield.release)'));
  });
}
