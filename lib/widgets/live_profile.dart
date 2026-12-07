import '../utils/global_data.dart';

/// 작성자/보낸이 표시 보정 헬퍼.
///
/// 글·댓글·채팅은 작성 시점에 닉네임·아바타를 '복사 저장'하므로, 나중에 프로필을
/// 바꿔도 과거 데이터에는 옛 값이 그대로 남는다. 이 헬퍼는 **그 작성자가 현재
/// 로그인한 나일 때만** 저장된 복사본 대신 내 최신 프로필(globalData)을 보여 준다.
/// 남의 글이면 저장값을 그대로 쓴다.
///
/// 추가 Firestore 조회가 전혀 없어 읽기 비용이 늘지 않는다(무료 요금제 안전).
/// "내 프로필을 바꾸면 내 과거 글·댓글·채팅에도 반영"을 해결한다.
class LiveProfile {
  LiveProfile._();

  /// 이 uid 가 현재 로그인한 나인지.
  static bool isMine(String? uid) {
    final u = (uid ?? '').trim();
    final me = globalData.currentUserId.value.trim();
    return u.isNotEmpty && me.isNotEmpty && u != 'guest' && u == me;
  }

  /// 표시용 닉네임(내 글이면 최신, 아니면 저장값).
  static String name(String? uid, Object? stored) {
    final fallback = (stored ?? '').toString();
    if (isMine(uid)) {
      final live = globalData.userNickname.value.trim();
      if (live.isNotEmpty) return live;
    }
    return fallback;
  }

  /// 표시용 아바타 URL(내 글이면 최신, 아니면 저장값).
  static String avatar(String? uid, Object? stored) {
    if (isMine(uid)) return globalData.userAvatar.value;
    return (stored ?? '').toString();
  }
}
