import 'package:flutter/cupertino.dart';
// ignore: unnecessary_import
import 'package:flutter/material.dart';

import '../ui/oomu_button.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import '../utils/birth_date.dart';

/// 생년월일을 년·월·일 휠로 고르는 바텀시트. 고르면 날짜, 닫으면 null.
/// 키보드로 'YYYY.MM.DD' 를 직접 치던 입력을 대신한다(#84).
Future<DateTime?> showBirthDateSheet(
  BuildContext context, {
  DateTime? initial,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  return OomuSheet.show<DateTime>(
    context: context,
    // 휠을 만지다 손이 미끄러져 시트가 닫히지 않게 끌어서 닫기는 끈다.
    enableDrag: false,
    tapOutsideToClose: true,
    builder: (ctx) => _BirthDateSheet(initial: initial, today: now),
  );
}

class _BirthDateSheet extends StatefulWidget {
  const _BirthDateSheet({required this.initial, required this.today});
  final DateTime? initial;
  final DateTime today;

  @override
  State<_BirthDateSheet> createState() => _BirthDateSheetState();
}

class _BirthDateSheetState extends State<_BirthDateSheet> {
  static const double _itemExtent = 44;
  static const double _wheelHeight = 176;

  late List<int> _years;
  late int _year;
  late int _month;
  late int _day;
  late final FixedExtentScrollController _yearCtrl;
  late final FixedExtentScrollController _monthCtrl;

  @override
  void initState() {
    super.initState();
    final maxYear = BirthDate.maxYear(widget.today);
    _years = [for (var y = maxYear; y >= BirthDate.minYear; y--) y];
    final start = widget.initial ?? DateTime(1999, 1, 1);
    _year = start.year.clamp(BirthDate.minYear, maxYear);
    _month = start.month;
    _day = start.day.clamp(1, BirthDate.daysInMonth(_year, _month));
    _yearCtrl = FixedExtentScrollController(initialItem: _years.indexOf(_year));
    _monthCtrl = FixedExtentScrollController(initialItem: _month - 1);
  }

  @override
  void dispose() {
    _yearCtrl.dispose();
    _monthCtrl.dispose();
    super.dispose();
  }

  void _clampDay() {
    final max = BirthDate.daysInMonth(_year, _month);
    if (_day > max) _day = max;
  }

  Widget _wheel({
    required Key key,
    required int count,
    required String Function(int index) label,
    required ValueChanged<int> onChanged,
    FixedExtentScrollController? controller,
    int initialItem = 0,
  }) {
    // 선택 줄 띠는 휠 '뒤'에 깐다. CupertinoPicker.selectionOverlay 는 항목 위에 그려져서
    // 불투명한 띠가 고른 글자를 덮어 버렸다(#122). 띠의 색·모양·곡률은 그대로다.
    return Stack(
      alignment: Alignment.center,
      children: [
        IgnorePointer(
          child: Container(
            height: _itemExtent,
            decoration: BoxDecoration(
              color: OomuTokens.surfaceMuted,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
            ),
          ),
        ),
        CupertinoPicker(
          key: key,
          scrollController: controller ??
              FixedExtentScrollController(initialItem: initialItem),
          itemExtent: _itemExtent,
          selectionOverlay: null,
          onSelectedItemChanged: onChanged,
          children: [
            for (var i = 0; i < count; i++)
              Center(
                child: Text(
                  label(i),
                  style: const TextStyle(
                    fontSize: OomuTokens.fs17,
                    fontWeight: FontWeight.w600,
                    color: OomuTokens.textPrimary,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dayCount = BirthDate.daysInMonth(_year, _month);
    return OomuSheet(
      title: '생년월일',
      subtitle: '만 ${BirthDate.adultAge}세 이상만 가입할 수 있어요',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            OomuTokens.pagePadding, 0, OomuTokens.pagePadding, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _wheelHeight,
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: _wheel(
                      key: const ValueKey('birth-year'),
                      controller: _yearCtrl,
                      count: _years.length,
                      label: (i) => '${_years[i]}년',
                      onChanged: (i) => setState(() {
                        _year = _years[i];
                        _clampDay();
                      }),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: _wheel(
                      key: const ValueKey('birth-month'),
                      controller: _monthCtrl,
                      count: 12,
                      label: (i) => '${i + 1}월',
                      onChanged: (i) => setState(() {
                        _month = i + 1;
                        _clampDay();
                      }),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    // 달이 바뀌어 날짜 수가 달라지면 휠을 새로 만들어 고른 날짜 근처로 맞춘다.
                    child: _wheel(
                      key: ValueKey('birth-day-$_year-$_month'),
                      count: dayCount,
                      initialItem: _day - 1,
                      label: (i) => '${i + 1}일',
                      onChanged: (i) => _day = i + 1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            OomuButton(
              label: '선택 완료',
              fullWidth: true,
              onPressed: () =>
                  Navigator.of(context).pop(DateTime(_year, _month, _day)),
            ),
          ],
        ),
      ),
    );
  }
}
