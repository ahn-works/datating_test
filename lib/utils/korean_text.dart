/// 화면 문구용 한국어 도우미. 데이터는 바꾸지 않고 보여 줄 글자만 다듬는다.
class KoreanText {
  KoreanText._();

  /// 낱말 뒤에 '로/으로'를 붙인다. 받침이 없거나 ㄹ 받침이면 '로', 그 밖은 '으로'.
  /// 마지막 글자가 한글이 아니면(숫자·영문) '(으)로'를 그대로 붙인다.
  /// '서교동(으)로' 같은 기계식 표기를 없애려고 만들었다(지적 9번).
  static String withRo(String word) {
    final w = word.trimRight();
    if (w.isEmpty) return w;
    final code = w.runes.last;
    if (code < 0xAC00 || code > 0xD7A3) return '$w(으)로';
    final jong = (code - 0xAC00) % 28;
    return (jong == 0 || jong == 8) ? '$w로' : '$w으로';
  }

  /// '2026.12.13~2026.12.13'처럼 시작과 끝이 같은 기간을 '2026.12.13' 하나로 줄인다.
  /// 다른 기간이나 '~'가 없는 글자는 그대로 둔다(지적 9번).
  static String compactPeriod(String raw) {
    final text = raw.trim();
    final parts = text.split('~');
    if (parts.length != 2) return text;
    final start = parts[0].trim();
    final end = parts[1].trim();
    if (start.isNotEmpty && start == end) return start;
    return text;
  }

  /// '고척스카이돔 고척스카이돔'처럼 같은 어절(또는 어절 묶음)이 되풀이된 글자를
  /// 한 번만 남긴다. 붙어 있는 같은 어절도 하나로 줄인다. 데이터는 바꾸지 않고
  /// 보여 줄 글자만 다듬는다(#40).
  static String dedupeRepeatedPhrase(String raw) {
    final words =
        raw.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length < 2) return raw.trim();
    final n = words.length;
    for (var size = 1; size <= n ~/ 2; size++) {
      if (n % size != 0) continue;
      var repeats = true;
      for (var i = size; i < n && repeats; i++) {
        if (words[i] != words[i % size]) repeats = false;
      }
      if (repeats) return words.sublist(0, size).join(' ');
    }
    final out = <String>[];
    for (final w in words) {
      if (out.isEmpty || out.last != w) out.add(w);
    }
    return out.join(' ');
  }
}
