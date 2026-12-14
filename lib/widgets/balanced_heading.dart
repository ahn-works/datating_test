import 'package:flutter/material.dart';

import 'balanced_text.dart';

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
    // 첫 줄을 띄어쓰기에서 끊어 두고 나머지는 둘째 줄에서 말줄임한다(지적 3번).
    final limit = maxLines;
    if (limit != null && limit >= 2 && lines > limit) {
      final mergedStyle = DefaultTextStyle.of(context).style.merge(style);
      final wrapped = BalancedText.keepAll(text, mergedStyle,
              MediaQuery.textScalerOf(context), bounds.maxWidth)
          .split('\n');
      painter.dispose();
      if (wrapped.length >= 2) {
        final head = wrapped.take(limit - 1).join('\n');
        final tail = wrapped.skip(limit - 1).join(' ');
        return Text('$head\n$tail',
            style: style,
            maxLines: limit,
            overflow: overflow,
            semanticsLabel: text);
      }
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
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
    return Align(alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
          width: width,
          child: Text(text,
              style: style, maxLines: maxLines, overflow: overflow)));
  }));
}
