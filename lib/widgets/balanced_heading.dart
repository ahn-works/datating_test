import 'package:flutter/material.dart';


/// 어절 중간 줄바꿈 방지(12/14 실측 회귀: "코인노래 / 방").
/// Flutter 는 한글을 글자 사이에서도 줄바꿈하므로, 글자(원문)는 그대로 두고 **글이 놓이는 폭**을 골라서 막는다.
/// 그릴 때와 같은 설정(글꼴·크기·언어·글자 크게)으로 실제 줄바꿈 결과를 보고,
/// 처음 [boundaries]개의 줄 끝이 모두 띄어쓰기 경계인 가장 넓은 폭을 돌려준다.
/// 후보 폭: 최대 폭, 그리고 앞쪽 어절들을 이어 붙인 길이(+2). 맞는 폭이 없으면 null.
bool _breaksAtWords(TextPainter painter, String text, int boundaries) {
  var offset = 0;
  bool boundary(String c) => c == ' ' || c == '\n' || c == '\u00A0';
  for (var i = 0; i < boundaries && offset < text.length; i++) {
    final end = painter.getLineBoundary(TextPosition(offset: offset)).end;
    if (end <= offset || end >= text.length) return true;
    if (!boundary(text[end]) && !boundary(text[end - 1])) return false;
    offset = end;
  }
  return true;
}

double? wordSafeWidth(String text, TextStyle style, TextScaler scaler,
    Locale? locale, TextDirection dir, double maxWidth, int boundaries,
    {double? startWidth, int? allowedLines, double minFraction = 0}) {
  TextPainter make() => TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: dir,
        textScaler: scaler,
        locale: locale,
      );
  final candidates = <double>[];
  if (startWidth != null) candidates.add(startWidth);
  candidates.add(maxWidth);
  final words = text.split(' ');
  final probe = make();
  // 어절들을 이어 붙인 모든 구간(i..j)의 폭이 '한 줄에 딱 맞는 폭' 후보다.
  // 앞쪽 어절만 보면 '&' 앞뒤처럼 비분리 공백으로 묶인 덩어리 하나의 폭을 놓친다.
  for (var i = 0; i < words.length; i++) {
    for (var j = i + 1; j <= words.length; j++) {
      probe.text = TextSpan(text: words.sublist(i, j).join(' '), style: style);
      probe.layout();
      final w = probe.width + 2;
      // 줄 수 제한이 없는 제목(상세)은 너무 좁은 폭을 고르면 줄이 늘어 오히려 나빠진다 → minFraction 이상만.
      if (w < maxWidth && w >= maxWidth * minFraction) candidates.add(w);
    }
  }
  probe.dispose();
  final seen = <double>{};
  final ordered = candidates.where(seen.add).toList();
  // 시작 폭이 있으면 그것을 먼저, 나머지는 넓은 순서로 시험한다.
  final first = startWidth != null ? [startWidth] : <double>[];
  final rest = ordered.where((w) => w != startWidth).toList()
    ..sort((a, b) => b.compareTo(a));
  final painter = make();
  try {
    for (final w in [...first, ...rest]) {
      painter.layout(maxWidth: w);
      // 줄 수가 허용보다 늘어나는 폭은 쓰지 않는다.
      if (allowedLines != null &&
          painter.computeLineMetrics().length > allowedLines) {
        continue;
      }
      if (_breaksAtWords(painter, text, boundaries)) return w;
    }
  } finally {
    painter.dispose();
  }
  return null;
}

/// Balances a short heading by measuring its display width. The actual Text
/// retains the original string, including emoji, spaces and accessibility text.
class BalancedHeading extends StatelessWidget {
  final String text;
  final TextStyle style;
  // 카드 제목처럼 줄 수를 제한할 때만 쓴다(없으면 기존과 동일).
  final int? maxLines;
  final TextOverflow? overflow;
  const BalancedHeading(this.text,
      {super.key, required this.style, this.maxLines, this.overflow});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: PaintingBinding.instance.systemFonts,
    builder: (context, _) => LayoutBuilder(builder: (context, bounds) {
    // 제목 둘째 줄이 '&' 로 시작하는 외톨이 방지(체크리스트 #82):
    // '&' 앞뒤를 비분리 공백으로 묶어 줄바꿈이 '&' 에서 일어나지 않게 한다.
    final text = this.text.replaceAll(RegExp(r'\s*&\s*'), ' & ');
    if (!bounds.maxWidth.isFinite || text.isEmpty) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    painter.layout(maxWidth: bounds.maxWidth);
    final lines = painter.computeLineMetrics().length;
    var width = bounds.maxWidth;
    // 줄 수 제한(예: 카드 제목 2줄)을 넘는 긴 제목은 아래 균형 맞추기를 건너뛰므로
    // Flutter 기본 줄바꿈이 한글을 글자 단위로 끊는다("코인노래 / 방").
    // 글자는 그대로 두고, 어절 경계에서 줄이 바뀌는 폭을 골라 그 폭에 놓는다(wordSafeWidth).
    final limit = maxLines;
    if (limit != null && limit >= 2 && lines > limit) {
      final merged = DefaultTextStyle.of(context).style.merge(style);
      final safe = wordSafeWidth(text, merged, MediaQuery.textScalerOf(context),
              Localizations.maybeLocaleOf(context), Directionality.of(context),
              bounds.maxWidth, limit - 1) ??
          bounds.maxWidth;
      painter.dispose();
      return Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(
              width: safe,
              child: Text(text,
                  style: style, maxLines: limit, overflow: overflow)));
    }
    if (lines == 2) {
      double measure(String value) {
        painter.text = TextSpan(text: value, style: DefaultTextStyle.of(context).style.merge(style));
        painter.layout();
        return painter.width;
      }
      double? preferred;
      // 첫 줄이 더 짧아지는 자리(둘째 줄 폭에 맞춘다). 고른 자리가 외톨이를 남길 때만 쓴다(#274).
      double? shortFirst;
      var tail = '';
      // '&' 앞뒤의 비분리 공백(U+00A0)에서는 줄이 바뀌지 않으므로 후보에서 뺀다(#274).
      for (final space in RegExp(r'[^\S\u00A0]+').allMatches(text)) {
        final first = measure(text.substring(0, space.start));
        final second = measure(text.substring(space.end));
        // Choose an existing word boundary. A character-balanced midpoint can
        // otherwise turn "카페" into "카 / 페" on Korean screens.
        if (first >= second && first + 2 <= bounds.maxWidth &&
            (preferred == null || first < preferred)) {
          preferred = first;
          tail = text.substring(space.end);
        }
        if (first < second && second + 2 <= bounds.maxWidth) {
          // 이 폭에 다음 어절까지 들어가면 다른 자리에서 줄이 바뀌므로 후보가 아니다.
          final next = text.indexOf(' ', space.end);
          final reach =
              measure(next < 0 ? text : text.substring(0, next));
          if (second + 2 < reach) shortFirst = second;
        }
      }
      // 둘째 줄에 1~2글자만 남으면("드립커피 / 투어") 앞쪽 띄어쓰기에서 줄을 바꾼다.
      if (shortFirst != null &&
          (preferred == null || tail.characters.length <= 2)) {
        preferred = shortFirst;
      }
      if (preferred != null) width = preferred + 2;
    }
    if (lines >= 2) {
      // 균형 맞추려고 고른 폭에서도 어절 중간에서 줄이 바뀌면, 어절 경계에서 바뀌는 폭으로 바꾼다.
      final merged = DefaultTextStyle.of(context).style.merge(style);
      final boundariesToCheck = (maxLines ?? 3) - 1;
      final safe = wordSafeWidth(text, merged, MediaQuery.textScalerOf(context),
          Localizations.maybeLocaleOf(context), Directionality.of(context),
          bounds.maxWidth, boundariesToCheck < 1 ? 1 : boundariesToCheck,
          startWidth: width,
          // 줄 수 제한이 없는 제목(상세)만: 줄 수를 늘리지 않는 폭 안에서 어절 경계를 찾는다.
          // (12/14 실측: 줄 수를 늘리는 좁은 폭은 쓰지 않고, 같은 줄 수 안에서는 좁혀도 된다 → '코인노래 / 방' 방지)
          allowedLines: maxLines == null ? lines + 1 : null);
      // 맞는 폭이 없으면, 균형용으로 좁힌 폭(어절을 깨는 폭일 수 있다)을 버리고 가용 폭을 쓴다.
      width = safe ?? bounds.maxWidth;
    }
    painter.dispose();
    return Align(alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
          width: width,
          child: Text(text,
              style: style, maxLines: maxLines, overflow: overflow)));
  }));
}
