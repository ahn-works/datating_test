import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/global_data.dart';

/// #263: 사진·동네는 한 번만 저장하고, 저장된 뒤에만 '바꿨어요' 라고 말한다.
/// Firestore 를 못 띄우는 시험 환경이라 화면 연결은 소스에서 확인한다.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('로그인 전·미리보기에서는 화면 값만 바꾸고 true 를 돌려준다', () async {
    final before = globalData.userAvatar.value;
    expect(await globalData.updateAvatar('assets/x.png'), isTrue);
    expect(globalData.userAvatar.value, 'assets/x.png');
    globalData.userAvatar.value = before;
  });

  test('홈 동네 선택은 users 문서를 따로 또 쓰지 않는다', () {
    final home = read('lib/screens/oomu_home_screen.dart');
    expect(home.contains("'location': detected"), isFalse);
    expect(home.contains("'location': dong"), isFalse);
  });

  test('사진 화면은 photoUrl 을 updateAvatar 와 한 번에 저장한다', () {
    for (final path in [
      'lib/screens/my_page_screen.dart',
      'lib/screens/profile_edit_screen.dart',
    ]) {
      final s = read(path);
      expect(RegExp(r"\.set\(\{\s*'photoUrl'").hasMatch(s), isFalse,
          reason: path);
    }
  });

  test("'바꿨어요' 는 저장 결과(saved)를 확인한 뒤에만 띄운다", () {
    final toast = RegExp(r"'프로필 사진을 바꿨어요\.'|동네를 바꿨어요'");
    for (final (path, calls) in [
      ('lib/screens/my_page_screen.dart', 3),
      ('lib/screens/profile_edit_screen.dart', 2),
      ('lib/screens/oomu_home_screen.dart', 1),
    ]) {
      final s = read(path);
      var guarded = 0;
      for (final m in RegExp(r'if \(mounted && saved\) \{').allMatches(s)) {
        final end = (m.end + 700).clamp(0, s.length);
        if (toast.hasMatch(s.substring(m.end, end))) guarded++;
      }
      expect(guarded, calls, reason: path);
      // 확인 없이 띄우는 곳이 남아 있지 않다.
      expect(RegExp(r'if \(mounted && saved\) \{').allMatches(s).length, calls,
          reason: path);
    }
  });
}
