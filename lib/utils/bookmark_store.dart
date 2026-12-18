import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'global_data.dart';

/// 관심 동네친구(북마크) — 내 users 문서의 `bookmarkedUsers`(uid 배열)에 저장한다(이슈 #80).
/// arrayUnion/arrayRemove 라 연타·동시 접속에도 중복이 생기지 않고, 보안 규칙 변경이 필요 없다.
class BookmarkStore {
  BookmarkStore({
    String Function()? uidProvider,
    Future<List<String>> Function(String uid)? loader,
    Future<void> Function(String me, String target, bool on)? writer,
  })  : _uidProvider = uidProvider ?? _defaultUid,
        _loader = loader ?? _defaultLoad,
        _writer = writer ?? _defaultWrite;

  final String Function() _uidProvider;
  final Future<List<String>> Function(String uid) _loader;
  final Future<void> Function(String me, String target, bool on) _writer;

  final ValueNotifier<Set<String>> ids = ValueNotifier<Set<String>>(<String>{});
  String _loadedFor = '';
  bool _busy = false;

  bool isMarked(String uid) => ids.value.contains(uid);

  /// 로그인한 계정이 있는지(비로그인이면 버튼을 눌러도 로그인 안내로 보낸다).
  bool get loggedIn => _uid.isNotEmpty;

  String get _uid {
    final u = _uidProvider().trim();
    return (u.isEmpty || u == 'guest') ? '' : u;
  }

  /// 로그인한 계정의 목록을 한 번 불러온다. 계정이 바뀌면 다시 불러온다.
  /// 읽기가 실패하면 예외를 그대로 올린다(빈 목록처럼 보이지 않게). 실패한 계정은 불러온 것으로
  /// 치지 않으므로 다시 부르면 다시 읽는다. 부르는 쪽이 오류 상태로 바꾸거나 로그를 남긴다.
  Future<void> ensureLoaded() async {
    final uid = _uid;
    if (uid.isEmpty) {
      _loadedFor = '';
      if (ids.value.isNotEmpty) ids.value = <String>{};
      return;
    }
    if (_loadedFor == uid) return;
    try {
      final list = await _loader(uid);
      _loadedFor = uid;
      ids.value = list.toSet();
    } catch (e) {
      debugPrint('북마크 불러오기 실패: $e');
      rethrow;
    }
  }

  /// 켜고 끈 뒤의 상태를 돌려준다. 저장이 실패하면 되돌리고 예외를 올린다.
  /// 저장 중에 또 부르면 아무것도 하지 않고 지금(낙관) 상태를 돌려준다.
  Future<bool> toggle(String target) async {
    final me = _uid;
    if (me.isEmpty) throw StateError('로그인이 필요해요.');
    if (target.trim().isEmpty || target == me) {
      throw ArgumentError('북마크할 수 없는 계정이에요.');
    }
    if (_busy) return isMarked(target);
    _busy = true;
    final before = ids.value;
    final on = !before.contains(target);
    ids.value = on ? {...before, target} : ({...before}..remove(target));
    try {
      await _writer(me, target, on);
      return on;
    } catch (e) {
      debugPrint('북마크 저장 실패: $e');
      ids.value = before;
      rethrow;
    } finally {
      _busy = false;
    }
  }

  void reset() {
    _loadedFor = '';
    ids.value = <String>{};
  }

  static String _defaultUid() => globalData.activeUserId;

  static Future<List<String>> _defaultLoad(String uid) async {
    if (Firebase.apps.isEmpty) return const [];
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final raw = doc.data()?['bookmarkedUsers'];
    if (raw is! List) return const [];
    return [for (final e in raw) if (e is String && e.isNotEmpty) e];
  }

  static Future<void> _defaultWrite(String me, String target, bool on) async {
    if (Firebase.apps.isEmpty) throw StateError('서버에 연결되지 않았어요.');
    await FirebaseFirestore.instance.collection('users').doc(me).set({
      'bookmarkedUsers':
          on ? FieldValue.arrayUnion([target]) : FieldValue.arrayRemove([target]),
    }, SetOptions(merge: true));
  }
}

final BookmarkStore bookmarkStore = BookmarkStore();
