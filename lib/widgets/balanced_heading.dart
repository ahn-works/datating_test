import 'package:flutter/material.dart';

/// 어절 중간 줄바꿈 제거(12/14 실측 회귀: "코인노래 / 방").
/// 글자 폭을 따로 추정하지 않고, 실제로 그릴 때와 같은 설정(글꼴·크기·언어·글자 크게)과 같은 폭으로
/// 줄을 나눠 보고, 둘째 줄 이후가 띄어쓰기 바로 뒤가 아닌 곳(=어절 중간)에서 시작하면
/// 그 어절 앞 띄어쓰기를 줄바꿈으로 바꿔 어절을 통째로 다음 줄로 보낸다. 한 어절이 한 줄보다 길면 그대로 둔다.
/// 돌려주는 글자는 원문에서 띄어쓰기 하나가 줄바꿈으로 바뀐 것뿐이다.
({String text, int lines}) wholeWordLines(
    String text, TextStyle style, TextScaler scaler, Locale? locale,
    TextDirection dir, double width, int maxLines) {
  var current = text;
  late TextPainter painter;
  int layoutLines() {
    painter = TextPainter(
      text: TextSpan(text: current, style: style),
      textDirection: dir,
      textScaler: scaler,
      locale: locale,
    )..layout(maxWidth: width);
    return painter.computeLineMetrics().length;
  }

  var lines = layoutLines();
  for (var guard = 0; guard < 12; guard++) {
    var fixed = false;
    var offset = 0;
    for (var line = 1; line < maxLines && offset < current.length; line++) {
      final end = painter.getLineBoundary(TextPosition(offset: offset)).end;
      if (end <= offset || end >= current.length) break;
      // 줄 끝 글자 바로 뒤가 띄어쓰기이거나, 앞 글자가 띄어쓰기·줄바꿈이면 어절 경계다.
      bool boundary(String c) => c == ' ' || c == '\n' || c == '\u00A0';
      if (!boundary(current[end]) && !boundary(current[end - 1])) {
        final sp = current.lastIndexOf(' ', end - 1);
        if (sp > offset) {
          current = current.replaceRange(sp, sp + 1, '\n');
          fixed = true;
          break;
        }
      }
      offset = end;
    }
    painter.dispose();
    lines = layoutLines();
    if (!fixed) break;
  }
  painter.dispose();
  return (text: current, lines: lines);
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
    // 어절 중간에서 시작하는 줄이 없도록 실제 줄바꿈 결과를 보고 어절째 넘긴다(wholeWordLines).
    final limit = maxLines;
    if (limit != null && limit >= 2 && lines > limit) {
      final merged = DefaultTextStyle.of(context).style.merge(style);
      final fixed = wholeWordLines(text, merged, MediaQuery.textScalerOf(context),
          Localizations.maybeLocaleOf(context), Directionality.of(context),
          bounds.maxWidth, limit);
      painter.dispose();
      return Text(fixed.text,
          style: style,
          maxLines: limit,
          overflow: overflow,
          semanticsLabel: text);
    }
    if (lines == 2) {
      double measure(String value) {
        painter.text = TextSpan(text: value, style: DefaultTextStyle.of(context).style.merge(style));
        painter.layout();
        return painter.width;
      }
      double? preferred;
      for (final space in RegExp(r'\s+').allMatches(text)) {
        final first = measure(text.substring(0, space.start));
        final second = measure(text.substring(space.end));
        // Choose an existing word boundary. A character-balanced midpoint can
        // otherwise turn "카페" into "카 / 페" on Korean screens.
        if (first >= second && first + 2 <= bounds.maxWidth &&
            (preferred == null || first < preferred)) {
          preferred = first;
        }
      }
      if (preferred != null) width = preferred + 2;
    }
    painter.dispose();
    final merged = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final dir = Directionality.of(context);
    final limitLines = maxLines ?? 2;
    var shown = text;
    if (lines >= 2) {
      var fixed = wholeWordLines(text, merged, scaler, locale, dir, width, limitLines);
      // 균형 맞추려고 좁힌 폭에서 어절을 지키다 줄 수가 넘치면 전체 폭으로 다시 맞춘다.
      if (width < bounds.maxWidth && fixed.lines > limitLines) {
        width = bounds.maxWidth;
        fixed = wholeWordLines(text, merged, scaler, locale, dir, width, limitLines);
      }
      shown = fixed.text;
    }
    return Align(alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
          width: width,
          child: Text(shown,
              style: style,
              maxLines: maxLines,
              overflow: overflow,
              semanticsLabel: text)));
  }));
}
