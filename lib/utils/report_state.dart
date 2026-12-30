import 'firestore_time.dart';

/// #245 — 신고로 숨긴 글·모임 목록과 신고 내역을 `user_states/{내 uid}` 에 저장하고
/// 로그인 때 불러와 합치기 위한 순수 함수들. Firestore 없이 시험할 수 있다.

/// 저장된 숨김 목록 [stored] 를 지금 목록 [current] 에 합친다(중복은 한 번만, 지금 순서 유지).
/// [stored] 가 목록이 아니면 지금 목록을 그대로 돌려준다.
List<String> mergeHiddenIds(List<String> current, Object? stored) {
  final out = List<String>.from(current);
  if (stored is! List) return out;
  for (final raw in stored) {
    if (raw == null) continue;
    final id = raw.toString();
    if (id.isEmpty || out.contains(id)) continue;
    out.add(id);
  }
  return out;
}

/// 저장용 신고 항목: 화면용 문구(`date`)는 빼고 시각(`createdAt`)만 남긴다.
Map<String, dynamic> reportEntryForStorage(Map<String, dynamic> entry) {
  final copy = Map<String, dynamic>.from(entry)..remove('date');
  return copy;
}

/// 저장된 신고 내역 [stored] 를 지금 내역 [current] 에 합친다.
/// - 같은 id 는 한 번만, 지금 세션의 것이 이긴다.
/// - 이상한 항목(맵이 아니거나 id 가 없음)은 건너뛴다.
/// - 최신순으로 정렬하고 [max] 개까지만 남긴다.
/// - 저장된 항목에는 `createdAt` 으로 `date` 문구를 만들어 붙인다.
List<Map<String, dynamic>> mergeReportHistory(
  List<Map<String, dynamic>> current,
  Object? stored, {
  DateTime? now,
  int max = 50,
}) {
  final byId = <String, Map<String, dynamic>>{};
  for (final e in current) {
    final id = (e['id'] ?? '').toString();
    if (id.isEmpty) continue;
    byId[id] = e;
  }
  if (stored is List) {
    for (final raw in stored) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final id = (map['id'] ?? '').toString();
      if (id.isEmpty || byId.containsKey(id)) continue;
      map['date'] = formatRelativeTime(map['createdAt'], now: now);
      byId[id] = map;
    }
  }
  final list = byId.values.toList()
    ..sort((a, b) => parseFirestoreEpochMillis(b['createdAt'])
        .compareTo(parseFirestoreEpochMillis(a['createdAt'])));
  return list.length > max ? list.sublist(0, max) : list;
}
