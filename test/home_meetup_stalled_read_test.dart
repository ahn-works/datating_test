import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #152 — 서버에 못 닿으면 Firestore 가 빈 캐시 응답을 먼저 보낸다. 홈은 그것을
/// '모임 없음'으로 받아 12초 타이머를 꺼 버려, '다시 시도하기' 대신
/// "아직 등록된 모임이 없어요"가 떴다. 판정 함수 자체의 시험은
/// trend_sheet_period_text_test.dart 에 있다.
void main() {
  test('모임 구독은 빈 캐시 응답을 타이머를 끄기 전에 걸러낸다', () {
    final src = File('lib/screens/oomu_home_screen.dart').readAsStringSync();
    final start = src.indexOf('void _subscribeMeetups()');
    final listener = src.substring(
        src.indexOf('.listen(', start), src.indexOf('onError:', start));

    final guard = listener.indexOf('isFailedEmptyRead(');
    expect(guard, isNonNegative, reason: '빈 캐시 응답 판정이 없다');
    expect(listener.indexOf('_meetupsTimeout?.cancel()'), greaterThan(guard));
  });
}
