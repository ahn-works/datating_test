import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #8: 오류를 아무 흔적 없이 삼키는 빈 catch 를 새로 만들지 않는다.
/// 실패가 의미 있으면 로그를, 넘어가도 되면 이유를 주석으로 남긴다.
void main() {
  // 보호구역(lib/services)과 고정 파일은 대표님 승인 뒤에 따로 고친다.
  const exempt = [
    'lib/services/',
    'lib/utils/image_compressor_web.dart',
    'lib/widgets/naver_map_view_android.dart', // 지도 페이지에 넣는 JS 문자열
  ];

  test('화면·도우미 코드에 빈 catch 가 없다', () {
    final empty = RegExp(r'catch\s*\([^)]*\)\s*\{\s*\}');
    final found = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final path = file.path.replaceAll(r'\', '/');
      if (exempt.any(path.startsWith)) continue;
      final source = file.readAsStringSync();
      for (final m in empty.allMatches(source)) {
        final line = '\n'.allMatches(source.substring(0, m.start)).length + 1;
        found.add('$path:$line');
      }
    }
    expect(found, isEmpty);
  });
}
