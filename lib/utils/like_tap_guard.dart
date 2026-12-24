/// 하트 한 칸의 화면 상태(켜짐 여부 + 숫자).
class LikeState {
  const LikeState(this.liked, this.count);
  final bool liked;
  final int count;
}

/// 좋아요 연타 잠금 + 즉시 반응(낙관적 표시). 목록 하트·댓글 하트 공용.
///
/// - 누르면 서버 응답을 기다리지 않고 바로 하트·숫자를 바꿔 보여준다.
/// - 저장 중에 또 누르면 무시한다(한 번만 저장, 숫자 꼬임 방지).
/// - 저장에 실패하면 원래 모습으로 되돌린다.
/// - 저장이 끝난 뒤에도 서버 값이 따라올 때까지는 누른 결과를 유지한다(깜빡임 방지).
/// 서버 쓰기 자체는 호출하는 쪽이 한다(이 클래스는 상태만 안다).
class LikeTapGuard {
  final Map<String, LikeState> _shown = {};
  final Set<String> _busy = {};

  bool isBusy(String key) => _busy.contains(key);

  /// 화면에 보여줄 값. 서버 값이 누른 결과와 같아지면 덮어쓰기를 푼다.
  LikeState resolve(String key, {required bool liked, required int count}) {
    final shown = _shown[key];
    if (shown == null) return LikeState(liked, count);
    if (!_busy.contains(key) && shown.liked == liked) {
      _shown.remove(key);
      return LikeState(liked, count);
    }
    return shown;
  }

  /// 탭 시작. 이미 저장 중이면 null(무시). 아니면 잠그고 다음 상태를 돌려준다.
  LikeState? begin(String key, {required bool liked, required int count}) {
    if (_busy.contains(key)) return null;
    _busy.add(key);
    final nextLiked = !liked;
    final nextCount = nextLiked ? count + 1 : (count > 0 ? count - 1 : 0);
    final next = LikeState(nextLiked, nextCount);
    _shown[key] = next;
    return next;
  }

  /// 저장 성공. 서버가 알려준 실제 숫자가 있으면 그 값으로 맞춘다.
  void succeed(String key, {int? count}) {
    _busy.remove(key);
    final shown = _shown[key];
    if (shown != null && count != null) {
      _shown[key] = LikeState(shown.liked, count);
    }
  }

  /// 저장 실패. 누르기 전 모습으로 되돌린다.
  void fail(String key) {
    _busy.remove(key);
    _shown.remove(key);
  }
}
