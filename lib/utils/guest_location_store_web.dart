// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

String? readItem(String key) => html.window.localStorage[key];

void writeItem(String key, String value) {
  html.window.localStorage[key] = value;
}

void removeItem(String key) {
  html.window.localStorage.remove(key);
}
