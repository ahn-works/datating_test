import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'profile_policy.dart';

/// #252: 로그인한 사람의 프로필 확인 결과.
/// `AuthService.isUserProfileComplete` 는 읽기 실패·시간 초과도 `false` 로 삼켜서
/// '정말 프로필이 없음'과 구분할 수 없다. 화면 쪽에서 이 둘을 가른다.
enum ProfileCheck {
  /// 프로필 설정을 마쳤다 → 홈.
  complete,

  /// 문서가 없거나 필수 항목이 비었다 → 프로필 설정.
  incomplete,

  /// 문서를 읽지 못했다(네트워크·시간 초과 등) → 안내와 다시 시도. 프로필 설정으로 보내지 않는다.
  readFailed,
}

/// `users/{uid}` 를 한 번 읽는다. 문서가 없으면 `null`. 읽지 못하면 예외(시간 초과 포함).
/// Firebase 가 없는 환경(시험·개발)에서는 문서가 없는 것으로 본다(기존과 같은 결과).
Future<Map<String, dynamic>?> readUserDocForGate(String uid) async {
  if (Firebase.apps.isEmpty) return null;
  final doc = await FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .get()
      .timeout(const Duration(seconds: 4));
  return doc.exists ? doc.data() : null;
}

/// 서비스의 완료 판정([isComplete])을 먼저 쓰고(관리자 확인·프로필 반영 같은 부수 효과가 거기 있다),
/// `false` 가 나왔을 때만 문서를 직접 읽어 '미완료'와 '읽기 실패'를 가른다.
///
/// [onProfileData]: 서비스 판정이 false 였는데 직접 읽어 보니 완료였을 때(서비스 쪽 읽기만 느렸던 경우)
/// 읽은 프로필을 전역 상태에 반영하라고 넘겨 준다.
Future<ProfileCheck> checkProfileState({
  required String uid,
  required Future<bool> Function(String uid) isComplete,
  Future<Map<String, dynamic>?> Function(String uid) readUserDoc =
      readUserDocForGate,
  void Function(Map<String, dynamic> data)? onProfileData,
}) async {
  try {
    if (await isComplete(uid)) return ProfileCheck.complete;
  } catch (e) {
    debugPrint('[ProfileCheck] 서비스 판정 예외: ${e.runtimeType}');
  }
  try {
    final data = await readUserDoc(uid);
    if (data == null) return ProfileCheck.incomplete;
    if (data['role'] == 'admin' || hasCompletedProfile(data)) {
      onProfileData?.call(data);
      return ProfileCheck.complete;
    }
    return ProfileCheck.incomplete;
  } catch (e) {
    debugPrint('[ProfileCheck] 프로필 문서 읽기 실패: ${e.runtimeType}');
    return ProfileCheck.readFailed;
  }
}
