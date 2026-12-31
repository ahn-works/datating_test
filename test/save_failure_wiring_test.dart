import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #253: 실제 연결은 소스에서 확인한다(Firestore 를 못 띄우는 시험 환경이라).
void main() {
  final data = File('lib/utils/global_data.dart').readAsStringSync();
  final main = File('lib/main.dart').readAsStringSync();

  String body(String name) {
    final start = data.indexOf('Future<bool> $name(');
    expect(start, isNonNegative, reason: '$name 이 있어야 한다');
    return data.substring(start, data.indexOf('\n  }\n', start) + 4);
  }

  test('updateLocation·updateAvatar 는 저장 결과를 확인하는 경로를 쓴다', () {
    for (final name in ['updateLocation', 'updateAvatar']) {
      final b = body(name);
      expect(b.contains('_saveProfileField('), isTrue, reason: name);
      expect(b.contains('catch (_) {}'), isFalse, reason: '$name 에 빈 catch 가 남으면 안 된다');
    }
  });

  test('저장 경로는 실패(result == false)를 토스트로 알린다', () {
    final i = data.indexOf('Future<bool> _saveProfileField(');
    expect(i, isNonNegative);
    final b = data.substring(i, data.indexOf('\n  }\n', i));
    expect(b.contains('saver.set('), isTrue);
    expect(b.contains('canRollback'), isTrue, reason: '계정이 바뀌면 되돌리지 않아야 한다');
    expect(b.contains('showSaveFailedToast('), isTrue);
  });

  test('동네·사진은 각자 저장 도우미를 가진다', () {
    expect(data.contains('OptimisticSaver<String>(userAvatar)'), isTrue);
    expect(data.contains('OptimisticSaver<String>(userLocation)'), isTrue);
  });

  test('앱 루트가 토스트용 메신저 열쇠를 쓴다', () {
    expect(main.contains('scaffoldMessengerKey: appMessengerKey'), isTrue);
    expect(main.contains("import 'utils/app_messenger.dart';"), isTrue);
  });
}
