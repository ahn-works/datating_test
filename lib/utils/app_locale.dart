import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// 앱 전체를 한국어로 고정한다(달력·시간 선택·기본 버튼 문구가 영어로 나오던 문제, #58 OA2).
const Locale kOomuLocale = Locale('ko', 'KR');
const List<Locale> kOomuSupportedLocales = [kOomuLocale];
const List<LocalizationsDelegate<dynamic>> kOomuLocalizationsDelegates =
    GlobalMaterialLocalizations.delegates;
