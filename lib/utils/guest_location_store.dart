import 'package:flutter/foundation.dart';

import 'guest_location_store_stub.dart'
    if (dart.library.html) 'guest_location_store_web.dart' as impl;

/// 게스트가 고른 동네를 이 기기(웹은 localStorage)에만 기억한다.
/// 게스트는 users 문서가 없어서 서버에 쓰지 않는다(지적 1번). 그래서 예전에는
/// 새로고침하면 기본 동네(마포구 서교동)로 돌아갔다.
/// 저장 실패(사생활 보호 모드 등)는 동네 선택 자체를 막지 않는다.
class GuestLocationStore {
  GuestLocationStore._();

  static const String storageKey = 'oomu.guest_location';
  static const int maxLength = 40;

  /// 테스트용 저장소. null 이 아니면 기기 저장소 대신 이 맵을 쓴다.
  @visibleForTesting
  static Map<String, String>? debugStorage;

  /// 앞뒤 공백을 지우고, 비었거나 너무 길거나 줄바꿈이 있으면 null.
  static String? sanitize(String? raw) {
    if (raw == null) return null;
    final value = raw.trim();
    if (value.isEmpty || value.length > maxLength) return null;
    if (value.contains('\n') || value.contains('\r')) return null;
    return value;
  }

  static String? load() {
    try {
      final storage = debugStorage;
      final raw = storage != null ? storage[storageKey] : impl.readItem(storageKey);
      return sanitize(raw);
    } catch (e) {
      debugPrint('[GuestLocationStore] 읽기 실패: $e');
      return null;
    }
  }

  static void save(String location) {
    final value = sanitize(location);
    if (value == null) return;
    try {
      final storage = debugStorage;
      if (storage != null) {
        storage[storageKey] = value;
      } else {
        impl.writeItem(storageKey, value);
      }
    } catch (e) {
      debugPrint('[GuestLocationStore] 저장 실패: $e');
    }
  }

  static void clear() {
    try {
      final storage = debugStorage;
      if (storage != null) {
        storage.remove(storageKey);
      } else {
        impl.removeItem(storageKey);
      }
    } catch (e) {
      debugPrint('[GuestLocationStore] 지우기 실패: $e');
    }
  }
}
