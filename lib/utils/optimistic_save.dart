import 'package:flutter/foundation.dart';

/// #253: 화면 값은 바로 바꾸고, 서버 저장이 실패하면 저장된 마지막 값으로 되돌린다.
///
/// - 연속으로 바꿔도(A→B→C) 늦게 끝난 옛 요청이 새 값을 덮지 않는다.
///   되돌리는 건 "가장 마지막 요청"이 실패했고, 그 사이 화면 값이 그대로일 때만이다.
/// - 되돌릴 값은 직전 값이 아니라 **서버에 저장된 것으로 확인된 마지막 값**이다.
/// - 저장을 기다리는 동안 계정이 바뀌는 경우 등은 [canRollback] 으로 막는다.
/// - 오프라인이면 Firestore 가 쓰기를 대기열에 두고 돌아오면 보내므로, 여기서는 시간 제한을 두지 않는다.
class OptimisticSaver<T> {
  OptimisticSaver(this.notifier);

  final ValueNotifier<T> notifier;

  int _seq = 0;
  int _pending = 0;
  int _confirmedSeq = 0;
  late T _confirmed;
  Object? _owner;

  /// 저장이 아직 끝나지 않은 요청 수(시험·진단용).
  int get pending => _pending;

  /// [value] 를 화면에 바로 반영하고 [save] 로 저장한다.
  /// 돌려주는 값:
  /// - `true`: 저장 성공
  /// - `false`: 이 요청이 마지막이었고 저장이 실패했다(되돌렸다). 호출한 쪽이 알림을 띄운다.
  /// - `null`: 실패했지만 더 새 요청에 밀려 알릴 필요가 없다(새 요청의 결과가 최종).
  Future<bool?> set(
    T value,
    Future<void> Function(T value) save, {
    bool Function()? canRollback,
    Object? owner,
  }) async {
    // 저장을 기다리는 사이 계정([owner])이 바뀌면 기준값도 새 계정 것으로 다시 잡는다(#263).
    if (_pending == 0 || owner != _owner) _confirmed = notifier.value;
    _owner = owner;
    final mine = ++_seq;
    _pending++;
    notifier.value = value;
    try {
      await save(value);
      if (mine > _confirmedSeq && owner == _owner) {
        _confirmedSeq = mine;
        _confirmed = value;
      }
      return true;
    } catch (e) {
      debugPrint('[OptimisticSaver] 저장 실패: ${e.runtimeType}');
      if (mine != _seq) return null; // 더 새 요청이 있다. 그 결과가 최종이다.
      final allowed = canRollback?.call() ?? true;
      if (allowed && notifier.value == value) notifier.value = _confirmed;
      return false;
    } finally {
      _pending--;
    }
  }
}
