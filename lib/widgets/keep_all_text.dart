import 'package:flutter/material.dart';

import 'balanced_text.dart';

/// 본문·댓글처럼 여러 줄이 되는 한글 글을 **어절 단위로** 줄바꿈하는 표시 전용 텍스트입니다.
///
/// Flutter 는 한글을 글자 사이에서도 줄바꿈해 "계/실까요", "8/열" 처럼 어절이 중간에서 끊깁니다.
/// U+2060(WORD JOINER)은 엔진이 줄바꿈 판단에서 무시하므로 쓰지 않고, 그릴 때와 같은 설정
/// (글꼴·크기·언어·글자 크게)으로 실제 글자 폭을 재서 띄어쓰기에서만 줄을 나눕니다
/// ([BalancedText.keepAll]을 문단마다 적용).
///
/// - 원문 데이터는 바꾸지 않습니다(표시 문자열만 줄바꿈이 들어갑니다).
/// - 문단(`\n`)은 그대로 유지합니다.
/// - 한 어절이 한 줄보다 길면 그 어절만 어쩔 수 없이 글자 단위로 나뉩니다.
/// - 폭을 알 수 없으면(무한 폭) 보통 [Text] 와 같습니다.
class KeepAllText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  const KeepAllText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  /// [text] 를 [maxWidth] 안에서 어절 경계에서만 줄바꿈한 표시용 문자열(테스트용으로 공개).
  static String wrap(String text, TextStyle style, TextScaler scaler,
      Locale? locale, double maxWidth) {
    if (text.isEmpty || !maxWidth.isFinite || maxWidth <= 0) return text;
    return text
        .split('\n')
        .map((paragraph) => paragraph.trim().isEmpty
            ? paragraph
            : BalancedText.keepAll(paragraph, style, scaler, maxWidth,
                locale: locale))
        .join('\n');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        // 글꼴이 늦게 로딩되면 글자 폭이 달라지므로 다시 잰다.
        listenable: PaintingBinding.instance.systemFonts,
        builder: (context, _) => LayoutBuilder(builder: (context, bounds) {
          final shown = wrap(
            text,
            DefaultTextStyle.of(context).style.merge(style),
            MediaQuery.textScalerOf(context),
            Localizations.maybeLocaleOf(context),
            bounds.maxWidth,
          );
          return Text(
            shown,
            style: style,
            textAlign: textAlign,
            maxLines: maxLines,
            overflow: overflow,
          );
        }),
      );
}
