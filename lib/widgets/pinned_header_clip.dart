import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 고정 상단바(`SliverAppBar(pinned: true)`) 뒤로 지나가는 부분을 잘라낸다(#275).
///
/// 웹에서 지도(iframe)는 Flutter 화면과 다른 DOM 층이라, 상단바에 가려 안 보여도 그 자리의 클릭을
/// 먼저 받는다. 잘라낸 자리는 클릭을 받지 않으므로 뒤로가기·찜·신고 버튼이 눌린다.
/// 상단바가 불투명해서 보이는 모습은 같다. 앱에는 iframe 이 없어 기본값은 웹에서만 켠다.
class PinnedHeaderClip extends StatelessWidget {
  const PinnedHeaderClip({
    super.key,
    required this.child,
    this.enabled = kIsWeb,
  });

  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return ClipRect(
      clipper: _BelowHeaderClipper(
        context: context,
        position: Scrollable.of(context).position,
        headerHeight: MediaQuery.paddingOf(context).top + kToolbarHeight,
      ),
      child: child,
    );
  }
}

class _BelowHeaderClipper extends CustomClipper<Rect> {
  _BelowHeaderClipper({
    required this.context,
    required this.position,
    required this.headerHeight,
  }) : super(reclip: position);

  final BuildContext context;
  final ScrollPosition position;
  final double headerHeight;

  @override
  Rect getClip(Size size) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return Offset.zero & size;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return Offset.zero & size;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final hidden = (headerHeight - top).clamp(0.0, size.height);
    return Rect.fromLTRB(0, hidden, size.width, size.height);
  }

  @override
  bool shouldReclip(_BelowHeaderClipper old) =>
      old.position != position || old.headerHeight != headerHeight;
}
