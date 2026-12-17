/// 생년월일 계산 모음. 저장 형식은 예전과 같은 'YYYY.MM.DD' 글자다.
/// (화면은 휠로 고르게 바꿨지만 DB·다른 화면이 읽는 값은 그대로)
class BirthDate {
  const BirthDate._();

  static const int minYear = 1940;
  static const int adultAge = 19;

  static String format(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  /// 'YYYY.MM.DD'(점·하이픈·슬래시 무엇이든) → 날짜. 없는 날짜면 null.
  static DateTime? tryParse(String text) {
    final m = RegExp(r'^\s*(\d{4})\D?(\d{1,2})\D?(\d{1,2})\s*$').firstMatch(text);
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    final date = DateTime(y, mo, d);
    if (date.year != y || date.month != mo || date.day != d) return null;
    return date;
  }

  static int ageOn(DateTime birth, DateTime today) {
    var age = today.year - birth.year;
    if (today.month < birth.month ||
        (today.month == birth.month && today.day < birth.day)) {
      age--;
    }
    return age;
  }

  static bool isAdult(DateTime birth, DateTime today) =>
      ageOn(birth, today) >= adultAge;

  /// 고를 수 있는 마지막 해(올해 - 19). 이 해 이후는 휠에 아예 안 나온다.
  static int maxYear(DateTime today) => today.year - adultAge;

  static int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  /// 칸 아래 안내 문구.
  static String hint(DateTime birth, DateTime today) => isAdult(birth, today)
      ? '만 ${ageOn(birth, today)}세예요'
      : '만 $adultAge세 이상만 가입할 수 있어요';
}
