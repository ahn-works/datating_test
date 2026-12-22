// #124 — 홈 '우리 동네 인기 트렌드 전체' 시트의 날짜별 묶음 계산.
// 화면(위젯)과 분리해 둔 순수 함수라 Firebase 없이 테스트할 수 있다.
// 데이터 조회·이동(onTap)은 건드리지 않고, 가져온 목록을 "어떻게 보여줄지"만 정한다.

/// 기간 글자에서 날짜를 읽고 화면용 글자로 바꾼다.
class TrendDates {
  const TrendDates._();

  static final RegExp _date = RegExp(r'(\d{4})\s*[.\-/]\s*(\d{1,2})\s*[.\-/]\s*(\d{1,2})');
  /// '~12.31' 처럼 끝 날짜에 연도가 없는 경우.
  static final RegExp _shortEnd =
      RegExp(r'~\s*(\d{1,2})\s*[.\-/]\s*(\d{1,2})(?!\d)');
  static const List<String> _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  /// '2027.01.01~2027.01.02', '개봉 2026-12-16 · 절찬 상영 중' 같은 글자에서
  /// 앞의 날짜(start)와 뒤의 날짜(end)를 읽는다. 날짜가 없으면 start 가 null.
  static ({DateTime? start, DateTime? end}) parse(String period) {
    final found = <DateTime>[];
    for (final m in _date.allMatches(period)) {
      final y = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final d = int.parse(m.group(3)!);
      if (mo < 1 || mo > 12 || d < 1 || d > 31) continue;
      found.add(DateTime(y, mo, d));
      if (found.length == 2) break;
    }
    if (found.isEmpty) return (start: null, end: null);
    if (found.length == 1) {
      final m = _shortEnd.firstMatch(period);
      if (m != null) {
        final mo = int.parse(m.group(1)!);
        final d = int.parse(m.group(2)!);
        if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
          var end = DateTime(found.first.year, mo, d);
          // '12.20~1.5' 는 해를 넘긴 것.
          if (end.isBefore(found.first)) {
            end = DateTime(found.first.year + 1, mo, d);
          }
          found.add(end);
        }
      }
    }
    return (start: found.first, end: found.length > 1 ? found[1] : null);
  }

  /// 하루짜리는 '5.8(토)', 이틀 이상은 '1.1(금)~1.2(토)'.
  static String label(DateTime start, DateTime? end) {
    String one(DateTime d) => '${d.month}.${d.day}(${_weekdays[d.weekday - 1]})';
    if (end == null || _sameDay(start, end)) return one(start);
    return '${one(start)}~${one(end)}';
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// 시트의 한 줄에 필요한 값. [raw] 는 눌렀을 때 상세 화면으로 넘기는 원본 문서.
class TrendEntry {
  const TrendEntry({
    required this.raw,
    required this.title,
    required this.location,
    required this.category,
    required this.dateLabel,
    required this.badge,
    required this.poster,
  });

  final Map<String, dynamic> raw;
  final String title;
  final String location;
  final String category;

  /// '1.1(금)~1.2(토)'. 날짜를 못 읽으면 원래 기간 글자(없으면 빈 글자).
  final String dateLabel;

  /// 'D-10' / '진행 중'. 날짜를 못 읽으면 빈 글자.
  final String badge;
  final String poster;
}

class TrendGroup {
  const TrendGroup(this.title, this.entries);
  final String title;
  final List<TrendEntry> entries;
}

const String kTrendGroupOngoing = '진행 중';
const String kTrendGroupUnknown = '일정 확인 필요';

/// 같은 말이 두 번 붙은 장소('고척스카이돔 고척스카이돔')를 한 번만.
String dedupeLocation(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  final tokens = text.split(RegExp(r'\s+'));
  if (tokens.length.isEven) {
    final half = tokens.length ~/ 2;
    final first = tokens.sublist(0, half).join(' ');
    final second = tokens.sublist(half).join(' ');
    if (first == second) return first;
  }
  return text;
}

/// '놀줄아는 > 공연·콘서트' → '공연·콘서트'.
String lastCategory(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  return text.split('>').last.trim();
}

/// 묶음 순서: 진행 중 → 시작이 가까운 달 순 → 일정 확인 필요.
/// 이미 끝난 행사는 뺀다(#118).
List<TrendGroup> groupTrendEvents(
    List<Map<String, dynamic>> events, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final ongoing = <_Dated>[];
  final months = <int, List<_Dated>>{};
  final unknown = <TrendEntry>[];

  for (final item in events) {
    final period = (item['period'] ?? '').toString();
    final dates = TrendDates.parse(period);
    final start = dates.start;
    final end = dates.end;

    final rawLoc =
        (item['location'] ?? item['place'] ?? item['region'] ?? '').toString();
    final category = lastCategory((item['category'] ?? item['tag'] ?? '').toString());
    final title = (item['title'] ?? '').toString().trim();
    final poster = (item['poster'] ?? '').toString().trim();

    // '2026.10.01~' 처럼 끝이 정해지지 않은 기간.
    final openEnded = start != null && end == null && period.contains('~');

    TrendEntry build(String badge) => TrendEntry(
          raw: item,
          title: title,
          location: dedupeLocation(rawLoc),
          category: category,
          // 날짜로 못 읽는 글자('상시 운영', '토요일 17:00')는 그대로 보여준다.
          dateLabel: start == null
              ? period.trim()
              : openEnded
                  ? '${TrendDates.label(start, null)}~'
                  : TrendDates.label(start, end),
          badge: badge,
          poster: poster,
        );

    if (start == null) {
      unknown.add(build(''));
      continue;
    }

    final last = end ?? start;
    if (last.isBefore(today) && !openEnded) {
      // 날짜가 하나뿐인 영화('개봉 … 상영 중')는 끝난 게 아니라 상영 중이다.
      final stillShowing =
          end == null && (period.contains('상영') || period.contains('개봉'));
      if (!stillShowing) continue; // 이미 끝난 행사
      ongoing.add(_Dated(start, build(kTrendGroupOngoing)));
      continue;
    }

    if (!start.isAfter(today)) {
      ongoing.add(_Dated(start, build(kTrendGroupOngoing)));
      continue;
    }

    final days = start.difference(today).inDays;
    final key = start.year * 100 + start.month;
    months.putIfAbsent(key, () => []).add(_Dated(start, build('D-$days')));
  }

  int byStart(_Dated a, _Dated b) => a.start.compareTo(b.start);

  final result = <TrendGroup>[];
  if (ongoing.isNotEmpty) {
    ongoing.sort(byStart);
    result.add(TrendGroup(kTrendGroupOngoing, [for (final d in ongoing) d.entry]));
  }
  final keys = months.keys.toList()..sort();
  for (final key in keys) {
    final list = months[key]!..sort(byStart);
    final year = key ~/ 100;
    final month = key % 100;
    final title = year == today.year ? '$month월' : '$year년 $month월';
    result.add(TrendGroup(title, [for (final d in list) d.entry]));
  }
  if (unknown.isNotEmpty) result.add(TrendGroup(kTrendGroupUnknown, unknown));
  return result;
}

class _Dated {
  const _Dated(this.start, this.entry);
  final DateTime start;
  final TrendEntry entry;
}
