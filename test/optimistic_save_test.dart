import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/app_messenger.dart';
import 'package:oomu_app/utils/optimistic_save.dart';

/// #253: 동네·사진 저장 실패가 사라지지 않고, 화면 값을 되돌리고 알린다.
void main() {
  group('OptimisticSaver', () {
    test('성공하면 화면 값이 바로 바뀌고 그대로 남는다', () async {
      final n = ValueNotifier<String>('여수');
      final saver = OptimisticSaver<String>(n);
      final gate = Completer<void>();
      final f = saver.set('순천', (_) => gate.future);
      expect(n.value, '순천', reason: '저장이 끝나기 전에 이미 바뀌어 보여야 한다');
      expect(saver.pending, 1);
      gate.complete();
      expect(await f, true);
      expect(n.value, '순천');
      expect(saver.pending, 0);
    });

    test('저장이 실패하면 이전 값으로 돌아오고 false 를 돌려준다', () async {
      final n = ValueNotifier<String>('여수');
      final saver = OptimisticSaver<String>(n);
      final r = await saver.set('순천', (_) async => throw StateError('거절'));
      expect(r, false);
      expect(n.value, '여수');
    });

    test('동기로 던져도(Firebase 미초기화 등) 같은 방식으로 되돌린다', () async {
      final n = ValueNotifier<String>('여수');
      final saver = OptimisticSaver<String>(n);
      final r = await saver.set('순천', (_) => throw StateError('동기 실패'));
      expect(r, false);
      expect(n.value, '여수');
    });

    test('#263 계정이 바뀐 뒤 저장이 실패하면 새 계정 값으로 돌아온다(이전 계정 값이 아니다)', () async {
      final n = ValueNotifier<String>('가계정 동네');
      final saver = OptimisticSaver<String>(n);
      final gate = Completer<void>();
      final old = saver.set('가계정 새 동네', (_) => gate.future, owner: 'a');
      n.value = '나계정 동네'; // 저장이 끝나기 전에 다른 계정으로 로그인
      final r = await saver.set('나계정 새 동네', (_) async => throw StateError('거절'),
          owner: 'b');
      expect(r, false);
      expect(n.value, '나계정 동네');
      gate.complete();
      await old;
      expect(await saver.set('또 다른 동네', (_) async => throw StateError('거절'),
          owner: 'b'), false);
      expect(n.value, '나계정 동네', reason: '이전 계정의 늦은 성공이 기준값이 되면 안 된다');
    });

    test('연속 변경: B 는 성공, C 가 실패하면 B 로 돌아온다(A 가 아니다)', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      expect(await saver.set('B', (_) async {}), true);
      final r = await saver.set('C', (_) async => throw StateError('거절'));
      expect(r, false);
      expect(n.value, 'B');
    });

    test('연속 변경: 옛 요청(B)이 늦게 실패해도 새 값(C)을 덮지 않고 알리지도 않는다', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      final gateB = Completer<void>();
      final gateC = Completer<void>();
      final fb = saver.set('B', (_) => gateB.future);
      final fc = saver.set('C', (_) => gateC.future);
      expect(n.value, 'C');
      gateB.completeError(StateError('B 거절'));
      expect(await fb, isNull, reason: '더 새 요청이 있으면 알리지 않는다');
      expect(n.value, 'C');
      gateC.complete();
      expect(await fc, true);
      expect(n.value, 'C');
    });

    test('연속 변경: 마지막 요청이 실패하면 저장이 확인된 값으로 돌아온다', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      final gateB = Completer<void>();
      final fb = saver.set('B', (_) => gateB.future);
      final fc = saver.set('C', (_) async => throw StateError('C 거절'));
      expect(await fc, false);
      expect(n.value, 'A', reason: 'B 는 아직 확인 전이라 A 로 돌아온다');
      gateB.complete();
      await fb;
    });

    test('실패 뒤 다시 바꿔서 성공하면 그 값이 기준이 된다', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      expect(await saver.set('B', (_) async => throw StateError('x')), false);
      expect(n.value, 'A');
      expect(await saver.set('C', (_) async {}), true);
      expect(await saver.set('D', (_) async => throw StateError('x')), false);
      expect(n.value, 'C');
    });

    test('저장하는 동안 다른 곳이 값을 바꿨으면 되돌리지 않는다(false 는 돌려준다)', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      final gate = Completer<void>();
      final f = saver.set('B', (_) => gate.future);
      n.value = '다른 계정 값'; // 예: 로그인으로 프로필이 새로 불러와짐
      gate.completeError(StateError('x'));
      expect(await f, false);
      expect(n.value, '다른 계정 값');
    });

    test('canRollback 이 false(계정이 바뀜)면 되돌리지 않는다', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      final r = await saver.set('B', (_) async => throw StateError('x'),
          canRollback: () => false);
      expect(r, false);
      expect(n.value, 'B');
    });

    test('새로 불러온 값이 있어도 다음 저장은 그 값을 기준으로 삼는다', () async {
      final n = ValueNotifier<String>('A');
      final saver = OptimisticSaver<String>(n);
      expect(await saver.set('B', (_) async {}), true);
      n.value = 'Z'; // 다른 계정으로 로그인해 값이 새로 채워짐
      expect(await saver.set('Y', (_) async => throw StateError('x')), false);
      expect(n.value, 'Z');
    });
  });

  group('showSaveFailedToast', () {
    testWidgets('앱 메신저가 있으면 토스트가 뜬다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: appMessengerKey,
        home: const Scaffold(body: SizedBox.shrink()),
      ));
      showSaveFailedToast('동네를 저장하지 못했어요. 이전 동네로 돌려놨어요.');
      await tester.pump();
      expect(find.text('동네를 저장하지 못했어요. 이전 동네로 돌려놨어요.'), findsOneWidget);
    });

    testWidgets('앱 메신저가 없으면 조용히 지나간다', (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(() => showSaveFailedToast('x'), returnsNormally);
    });
  });
}
