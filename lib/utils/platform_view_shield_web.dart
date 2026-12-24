// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

final Map<html.Element, String> _saved = <html.Element, String>{};

/// 페이지의 모든 iframe(지도)이 포인터를 받지 않게 한다. 원래 값은 기억해 둔다.
void shieldPlatformViews() {
  for (final e in html.document.querySelectorAll('iframe')) {
    _saved[e] = e.style.pointerEvents;
    e.style.pointerEvents = 'none';
  }
}

void restorePlatformViews() {
  _saved.forEach((e, previous) {
    e.style.pointerEvents = previous;
  });
  _saved.clear();
}
