import 'firestore_time.dart';

/// 모임 일정(언제 만나는지) 단일 기준. (체크리스트 82번, 2026-12-01)
///
/// 1) DB `scheduledAt`(모임 개설 화면이 저장하는 실제 일정 값)이 있으면 그것을 쓴다.
/// 2) 없으면 화면 날짜 글자(`date`)에서 계산한다.
///    - '12월 5일(토) 오후 5시' 같은 정확한 날짜는 그대로,
///    - '이번 주 토요일 오후 2시', '오늘 저녁 8시' 같은 상대 날짜는 글을 올린 날(`createdAt`) 기준.
///      올린 날을 모르면 계산하지 않는다(null → 숨기지도 마감하지도 않음).
/// DB 필드 이름은 바꾸지 않는다.
class MeetupSchedule {
  MeetupSchedule._();

  static const List<String> weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  /// 한국 시각(KST)의 '벽시계' 값. 기기 시간대와 상관없이 같은 값이 나온다(#57:
  /// UTC 브라우저에서 홈은 오전 11시, 상세는 오후 8시로 9시간 어긋났다).
  /// 연·월·일·시·분만 의미가 있고, 서로 비교할 때는 둘 다 이 값끼리 비교한다.
  static DateTime toKstWall(DateTime dt) {
    final k = dt.toUtc().add(const Duration(hours: 9));
    return DateTime(k.year, k.month, k.day, k.hour, k.minute, k.second);
  }

  /// 지금 시각의 KST 벽시계 값.
  static DateTime kstNow() => toKstWall(DateTime.now());

  /// [toKstWall] 의 반대. 화면에서 고른 한국 시각(벽시계 값)을 저장할 실제 순간(UTC)으로 바꾼다.
  /// 기기 시간대의 DateTime 을 그대로 저장하면 해외 기기에서 시각이 어긋난다(#91).
  static DateTime fromKstWall(DateTime wall) => DateTime.utc(wall.year,
          wall.month, wall.day, wall.hour, wall.minute, wall.second)
      .subtract(const Duration(hours: 9));

  /// 모임 열기에서 고른 날짜·시각([date] 의 연월일 + [hour]:[minute])이 지금(KST)보다 이전인지(#58 OA2).
  /// 같은 분이면 지난 것으로 보지 않는다(지금 시각 그대로 고르는 건 허용).
  static bool isBeforeNow(DateTime date, int hour, int minute, {DateTime? now}) {
    final n = now ?? kstNow();
    final picked = DateTime(date.year, date.month, date.day, hour, minute);
    final nowMinute = DateTime(n.year, n.month, n.day, n.hour, n.minute);
    return picked.isBefore(nowMinute);
  }

  /// 모임 시작 시각(한국 시각 벽시계 값). 알 수 없으면 null.
  static DateTime? startOf(Map<String, dynamic>? data) {
    if (data == null) return null;
    final scheduled = parseFirestoreDateTime(data['scheduledAt']);
    if (scheduled != null) return toKstWall(scheduled);
    final created = parseFirestoreDateTime(data['createdAt']);
    final anchor = created == null ? null : toKstWall(created);
    return parseLabel((data['date'] ?? '').toString(), anchor: anchor);
  }

  /// 참여 신청 마감 시각. 보통은 모임 하루 전이다.
  /// 모임이 24시간 안이라 "하루 전"이 이미 지났다면, 열자마자 마감되지 않도록
  /// 모임 시작 시각을 마감으로 쓴다(이슈 #25). 일시가 없으면(일정 협의) 6일 뒤.
  static DateTime applicationDeadline(DateTime? start, {DateTime? now}) {
    final base = now ?? kstNow();
    // 벽시계 값이라 '달력으로' 더하고 뺀다. Duration 으로 하면 서머타임 기기에서 1시간 밀린다(#91).
    if (start == null) return _addDays(base, 6);
    final dayBefore = _addDays(start, -1);
    return dayBefore.isAfter(base) ? dayBefore : start;
  }

  static DateTime _addDays(DateTime d, int days) => DateTime(
      d.year, d.month, d.day + days, d.hour, d.minute, d.second, d.millisecond);

  /// 화면에 보일 분류 이름. 대분류 '오늘 번개'를 오늘이 아닌 모임에 그대로 쓰면
  /// 일정과 어긋나므로(지적 5번) 시작 시각이 오늘이 아니면 '번개'로 보여 준다.
  /// 저장된 분류 값은 바꾸지 않는다. 시작 시각을 모르면 원래 이름 그대로.
  static String displayCategory(String category,
      {DateTime? startsAt, DateTime? now}) {
    final c = category.trim();
    if (!c.contains('오늘') || !c.contains('번개')) return c;
    if (startsAt == null) return c;
    final base = now ?? kstNow();
    final isToday = startsAt.year == base.year &&
        startsAt.month == base.month &&
        startsAt.day == base.day;
    return isToday ? c : '번개';
  }

  /// 홈 '오늘 번개'에 넣을 모임인가 (이슈 #27).
  /// - 시작 시각을 알면(scheduledAt 또는 날짜 글자) **오늘 시작하는 모임만** true.
  ///   (대분류가 '오늘 번개'라 태그에 '번개'가 있어도 내일 모임은 제외)
  /// - 시각을 모르면(일정 협의 등) 기존 글자 규칙: '오늘'·'당일'·'즉시'·isLightning·번개 표시.
  static bool isTodayLightning(Map<String, dynamic> item, {DateTime? now}) {
    final base = now ?? kstNow();
    final start = startOf(item);
    if (start != null) {
      return start.year == base.year &&
          start.month == base.month &&
          start.day == base.day;
    }
    final dateStr = (item['date'] ?? '').toString();
    if (dateStr.contains('오늘') ||
        dateStr.contains('당일') ||
        dateStr.contains('즉시') ||
        item['isLightning'] == true) {
      return true;
    }
    final tags = (item['tags'] as List?)?.map((t) => t.toString()) ?? const [];
    return (item['category'] ?? '').toString().contains('번개') ||
        (item['title'] ?? '').toString().contains('번개') ||
        tags.any((t) => t.contains('번개'));
  }

  /// 모임 시작 시각이 이미 지났는가. 시작 시각을 모르면 false.
  static bool isPast(Map<String, dynamic>? data, {DateTime? now}) {
    final start = startOf(data);
    if (start == null) return false;
    return start.isBefore(now ?? kstNow());
  }

  /// 날짜 글자를 시각으로 바꾼다. 정확한 날짜('12월 5일')는 [anchor] 없이도 계산하고
  /// (연도는 기준일과 가장 가까운 해), 상대 날짜('오늘', '이번 주 토요일')는 [anchor]가 있어야 계산한다.
  static DateTime? parseLabel(String? text, {DateTime? anchor}) {
    final t = (text ?? '').trim();
    if (t.isEmpty) return null;
    final base = anchor ?? kstNow();
    final hm = _parseTime(t);

    final md = RegExp(r'(\d{1,2})월\s*(\d{1,2})일').firstMatch(t);
    if (md != null) {
      final month = int.parse(md.group(1)!);
      final day = int.parse(md.group(2)!);
      if (month < 1 || month > 12 || day < 1 || day > 31) return null;
      // 기준일과 가장 가까운 해(12월에 만든 '1월 3일' 모임은 다음 해)
      DateTime best = DateTime(base.year, month, day);
      for (final y in [base.year - 1, base.year + 1]) {
        final c = DateTime(y, month, day);
        if (c.difference(base).abs() < best.difference(base).abs()) best = c;
      }
      return DateTime(best.year, best.month, best.day, hm?.$1 ?? 23, hm?.$2 ?? 59);
    }

    if (anchor == null) return null;
    int? offset;
    if (t.contains('오늘') || t.contains('당일') || t.contains('즉시')) offset = 0;
    if (t.contains('내일')) offset = 1;
    if (t.contains('모레')) offset = 2;
    final wdMatch = RegExp(r'([월화수목금토일])요일').firstMatch(t);
    if (offset == null && wdMatch != null) {
      final target = weekdays.indexOf(wdMatch.group(1)!) + 1;
      offset = (target - anchor.weekday) % 7;
      if (t.contains('다음주') || t.contains('다음 주')) offset += 7;
    }
    if (offset == null) return null;
    final d = DateTime(anchor.year, anchor.month, anchor.day)
        .add(Duration(days: offset));
    return DateTime(d.year, d.month, d.day, hm?.$1 ?? 23, hm?.$2 ?? 59);
  }

  /// '오후 7시 30분' → (19, 30), '낮 12시' → (12, 0), '오전 9시' → (9, 0), '19:30' → (19, 30)
  static (int, int)? _parseTime(String t) {
    final m = RegExp(r'(오전|오후|아침|낮|저녁|밤|새벽)?\s*(\d{1,2})시(?:\s*(\d{1,2})분|\s*반)?')
        .firstMatch(t);
    if (m != null) {
      var h = int.parse(m.group(2)!);
      final word = m.group(1) ?? '';
      var min = m.group(3) != null ? int.parse(m.group(3)!) : 0;
      if (m.group(0)!.endsWith('반')) min = 30;
      if ((word == '오후' || word == '저녁' || word == '밤') && h < 12) h += 12;
      if (word == '낮' && h < 6) h += 12;
      if ((word == '오전' || word == '새벽' || word == '아침') && h == 12) h = 0;
      if (h > 23 || min > 59) return null;
      return (h, min);
    }
    final c = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(t);
    if (c != null) {
      final h = int.parse(c.group(1)!);
      final min = int.parse(c.group(2)!);
      if (h > 23 || min > 59) return null;
      return (h, min);
    }
    return null;
  }

  /// 화면에 쓰는 날짜 글자: '12월 5일(토) 오후 5시', '12월 3일(목) 오후 7시 30분'
  static String formatLabel(DateTime dt) {
    final local = dt.toLocal();
    final amPm = local.hour < 12 ? '오전' : '오후';
    final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minStr = local.minute > 0 ? ' ${local.minute}분' : '';
    return '${local.month}월 ${local.day}일(${weekdays[local.weekday - 1]}) $amPm $h12시$minStr';
  }
}
