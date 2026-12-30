import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/profile_check.dart';

/// #252: '읽기 실패'와 '정말 프로필 미완료'를 가른다.
void main() {
  Future<ProfileCheck> run({
    required Future<bool> Function(String) isComplete,
    required Future<Map<String, dynamic>?> Function(String) read,
    void Function(Map<String, dynamic>)? onData,
  }) =>
      checkProfileState(
          uid: 'u1', isComplete: isComplete, readUserDoc: read, onProfileData: onData);

  test('서비스가 완료로 판정하면 문서를 다시 읽지 않는다', () async {
    var reads = 0;
    final r = await run(
      isComplete: (_) async => true,
      read: (_) async {
        reads++;
        return null;
      },
    );
    expect(r, ProfileCheck.complete);
    expect(reads, 0);
  });

  test('문서 읽기가 실패하면 readFailed (프로필 설정으로 보내지 않는다)', () async {
    final r = await run(
      isComplete: (_) async => false,
      read: (_) async => throw StateError('network'),
    );
    expect(r, ProfileCheck.readFailed);
  });

  test('문서 읽기가 시간 초과여도 readFailed', () async {
    final r = await run(
      isComplete: (_) async => false,
      read: (_) async => throw TimeoutException('4s'),
    );
    expect(r, ProfileCheck.readFailed);
  });

  test('문서가 없으면 incomplete (가입 프로필 설정으로)', () async {
    final r = await run(isComplete: (_) async => false, read: (_) async => null);
    expect(r, ProfileCheck.incomplete);
  });

  test('필수 항목이 비어 완료 표시가 없으면 incomplete', () async {
    final r = await run(
      isComplete: (_) async => false,
      read: (_) async => {'nickname': '하나', 'isProfileComplete': false},
    );
    expect(r, ProfileCheck.incomplete);
  });

  test('서비스 쪽 읽기만 실패했고 직접 읽어 보니 완료면 complete 이고 프로필을 넘겨 준다', () async {
    Map<String, dynamic>? got;
    final r = await run(
      isComplete: (_) async => false,
      read: (_) async => {'nickname': '하나', 'isProfileComplete': true},
      onData: (d) => got = d,
    );
    expect(r, ProfileCheck.complete);
    expect(got?['nickname'], '하나');
  });

  test('관리자 문서면 complete', () async {
    final r = await run(
      isComplete: (_) async => false,
      read: (_) async => {'role': 'admin'},
    );
    expect(r, ProfileCheck.complete);
  });

  test('미완료일 때는 프로필을 전역 상태로 넘기지 않는다', () async {
    var called = false;
    await run(
      isComplete: (_) async => false,
      read: (_) async => {'nickname': '하나'},
      onData: (_) => called = true,
    );
    expect(called, isFalse);
  });

  test('서비스 판정이 예외를 던져도 직접 읽기로 판정한다', () async {
    expect(
      await run(
          isComplete: (_) async => throw StateError('x'),
          read: (_) async => {'isProfileComplete': true}),
      ProfileCheck.complete,
    );
    expect(
      await run(
          isComplete: (_) async => throw StateError('x'),
          read: (_) async => throw StateError('y')),
      ProfileCheck.readFailed,
    );
  });
}
