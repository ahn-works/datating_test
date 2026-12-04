import 'package:flutter/material.dart';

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
