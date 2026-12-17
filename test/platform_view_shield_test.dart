import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/platform_view_shield.dart';

void main() {
  late int applied;
  late int restored;
  late void Function() oldApply;
  late void Function() oldRestore;

  setUp(() {
    applied = 0;
    restored = 0;
    oldApply = PlatformViewShield.applyHook;
    oldRestore = PlatformViewShield.restoreHook;
    PlatformViewShield.applyHook = () => applied++;
    PlatformViewShield.restoreHook = () => restored++;
  });

  tearDown(() {
    while (PlatformViewShield.depth > 0) {
      PlatformViewShield.release();
    }
    PlatformViewShield.applyHook = oldApply;
    PlatformViewShield.restoreHook = oldRestore;
  });

  test('처음 열 때 한 번 막고, 마지막으로 닫을 때 한 번 푼다', () {
    PlatformViewShield.acquire();
    expect(applied, 1);
    expect(restored, 0);
    PlatformViewShield.release();
    expect(restored, 1);
    expect(PlatformViewShield.depth, 0);
  });

  test('겹쳐 열려도 막기·풀기는 각각 한 번, 안쪽 시트를 닫아도 풀리지 않는다', () {
    PlatformViewShield.acquire();
    PlatformViewShield.acquire();
    expect(applied, 1);
    PlatformViewShield.release();
    expect(restored, 0);
    PlatformViewShield.release();
    expect(restored, 1);
  });

  test('연 적 없이 release 해도 깊이가 음수가 되지 않는다', () {
    PlatformViewShield.release();
    expect(PlatformViewShield.depth, 0);
    expect(restored, 0);
    PlatformViewShield.acquire();
    expect(applied, 1);
  });
}
