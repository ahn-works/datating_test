import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../ui/oomu_button.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import '../utils/meetup_schedule.dart';

/// 모임 일시 선택 시트가 돌려주는 값(#58 OA2 후속).
class MeetupScheduleChoice {
  const MeetupScheduleChoice(this.date, this.time);
  final DateTime date; // 연·월·일만 의미가 있다
  final TimeOfDay time;
}

/// 시트 안의 계산(화면과 분리해 테스트한다). 모두 한국 시각 벽시계 기준.
class MeetupScheduleMath {
  MeetupScheduleMath._();

  static const int stepMinutes = 30;
  static const int lastMinuteOfDay = 23 * 60 + 30;

  /// 오늘 0시(시각 없음).
  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 오늘 고를 수 있는 가장 이른 30분 단위 시각(분). 지금이 19:10 이면 19:30.
  /// 자정 직전이라 오늘 남은 시각이 없으면 null.
  static int? earliestStepToday(DateTime now) {
    final nowMin = now.hour * 60 + now.minute;
    final stepped = ((nowMin + stepMinutes - 1) ~/ stepMinutes) * stepMinutes;
    return stepped > lastMinuteOfDay ? null : stepped;
  }

  /// [date] 에 [stepMinutes] 단위로 고를 수 있는 가장 이른 시각(분).
  /// 오늘이 아니면 0시부터, 오늘이면 지금 이후. 고를 시각이 없으면 null.
  static int? minMinuteFor(DateTime date, DateTime now) {
    if (sameDay(date, now)) return earliestStepToday(now);
    return 0;
  }

  /// 직접 정하기 스테퍼: [current] 에서 [delta]분 옮긴 값을 [min]~23:30 안으로 맞춘다.
  static int stepped(int current, int delta, {required int min}) {
    final v = current + delta;
    if (v < min) return min;
    if (v > lastMinuteOfDay) return lastMinuteOfDay;
    return v;
  }

  /// 고를 수 있는 마지막 날(오늘 + 365일).
  static DateTime lastDay(DateTime now) =>
      dayOf(now).add(const Duration(days: 365));

  /// 달력에서 [date] 를 고를 수 있는지.
  static bool isSelectableDay(DateTime date, DateTime now) {
    final d = dayOf(date);
    return !d.isBefore(dayOf(now)) && !d.isAfter(lastDay(now));
  }

  /// '7월 8일 오후 7시 30분' 형태. 모임 목록과 같은 말투.
  static String label(DateTime d, int hour, int minute) {
    final amPm = hour < 12 ? '오전' : '오후';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final min = minute > 0 ? ' $minute분' : '';
    return '${d.month}월 ${d.day}일 $amPm $h12시$min';
  }

  static String timeLabel(int hour, int minute) {
    final amPm = hour < 12 ? '오전' : '오후';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$amPm $h12:${minute.toString().padLeft(2, '0')}';
  }
}

/// 모임 날짜·시각 고르기 바텀시트. 날짜 줄(14일) + "날짜 직접 정하기"(달력),
/// 자주 쓰는 시각 칩 + "시각 직접 정하기"(±30분).
/// 지난 시각은 고를 수 없다(한국 시각 기준).
class MeetupScheduleSheet extends StatefulWidget {
  const MeetupScheduleSheet({
    super.key,
    this.initialDate,
    this.initialTime,
    this.now,
  });

  final DateTime? initialDate;
  final TimeOfDay? initialTime;

  /// 테스트용. 비우면 지금(KST).
  final DateTime? now;

  static Future<MeetupScheduleChoice?> show(
    BuildContext context, {
    DateTime? initialDate,
    TimeOfDay? initialTime,
    @visibleForTesting DateTime? now,
  }) {
    return OomuSheet.show<MeetupScheduleChoice>(
      context: context,
      // 끌어서 닫기를 끈다: PC 마우스가 클릭 중 살짝 움직이면 끌기로 먹혀 날짜·시각 클릭이 사라졌다.
      // 닫기는 바깥 영역 탭·뒤로가기로 한다.
      enableDrag: false,
      tapOutsideToClose: true,
      // 뒤의 지도(iframe)가 시트와 겹친 칸의 클릭을 가로채던 문제(#74)
      shieldPlatformViews: true,
      builder: (ctx) => MeetupScheduleSheet(
        initialDate: initialDate,
        initialTime: initialTime,
        now: now,
      ),
    );
  }

  @override
  State<MeetupScheduleSheet> createState() => _MeetupScheduleSheetState();
}

class _MeetupScheduleSheetState extends State<MeetupScheduleSheet> {
  static const List<List<int>> _quickTimes = [
    [12, 0],
    [18, 30],
    [19, 30],
    [21, 0],
  ];
  static const List<String> _dow = ['일', '월', '화', '수', '목', '금', '토'];

  late final DateTime _now;
  DateTime? _date;
  int? _minute; // 하루 중 분(0~1410). 시각 칩·스테퍼가 같이 쓴다.
  bool _custom = false;
  bool _calendarOpen = false;
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    _now = widget.now ?? MeetupSchedule.kstNow();
    final today = MeetupScheduleMath.dayOf(_now);
    final init = widget.initialDate;
    if (init != null && MeetupScheduleMath.isSelectableDay(init, _now)) {
      _date = MeetupScheduleMath.dayOf(init);
    }
    final t = widget.initialTime;
    if (t != null) {
      _minute = t.hour * 60 + t.minute;
      _custom = !_quickTimes.any((q) => q[0] == t.hour && q[1] == t.minute);
    }
    _month = DateTime((_date ?? today).year, (_date ?? today).month, 1);
    _dropPastTime();
  }

  bool get _isToday =>
      _date != null && MeetupScheduleMath.sameDay(_date!, _now);

  bool _isPast(int minute) =>
      _date != null &&
      MeetupSchedule.isBeforeNow(_date!, minute ~/ 60, minute % 60, now: _now);

  /// 날짜를 바꿨더니 고른 시각이 지난 시각이 되면 시각을 비운다.
  void _dropPastTime() {
    if (_minute != null && _isPast(_minute!)) _minute = null;
  }

  void _pickDate(DateTime d) {
    setState(() {
      _date = MeetupScheduleMath.dayOf(d);
      _dropPastTime();
    });
  }

  void _pickQuick(int hour, int minute) {
    setState(() {
      _minute = hour * 60 + minute;
      _custom = false;
    });
  }

  void _openCustomTime() {
    setState(() {
      _custom = true;
      if (_minute == null || _isPast(_minute!)) {
        final min = _date == null
            ? 0
            : (MeetupScheduleMath.minMinuteFor(_date!, _now) ?? 0);
        _minute = _date == null ? 19 * 60 : (19 * 60 < min ? min : 19 * 60);
      }
    });
  }

  void _stepTime(int delta) {
    final min = _date == null
        ? 0
        : (MeetupScheduleMath.minMinuteFor(_date!, _now) ?? 0);
    setState(() {
      _minute = MeetupScheduleMath.stepped(_minute ?? 19 * 60, delta, min: min);
    });
  }

  void _submit() {
    final d = _date;
    final m = _minute;
    if (d == null || m == null || _isPast(m)) return;
    Navigator.of(context)
        .pop(MeetupScheduleChoice(d, TimeOfDay(hour: m ~/ 60, minute: m % 60)));
  }

  // ---------- 화면 ----------

  @override
  Widget build(BuildContext context) {
    final canSubmit = _date != null && _minute != null && !_isPast(_minute!);
    final ctaLabel = canSubmit
        ? '${MeetupScheduleMath.label(_date!, _minute! ~/ 60, _minute! % 60)}${_minute! % 60 > 0 ? '으로' : '로'} 정하기'
        : (_date == null ? '날짜를 골라 주세요' : '시간을 골라 주세요');

    return OomuSheet(
      title: '언제 만날까요?',
      // 끌어서 닫기를 껐으니 눈에 보이는 닫기 버튼을 둔다
      trailing: IconButton(
        key: const ValueKey('sheet_close'),
        tooltip: '닫기',
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: const Icon(Icons.close_rounded,
            size: 24, color: OomuTokens.textPrimary),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      child: ConstrainedBox(
        // 키가 작은 화면·글자 크게에서도 넘치지 않게 시트 안에서 스크롤
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        // 앱은 마우스 끌기로도 스크롤되게 해 두었는데(main.dart), 그러면 PC 에서 클릭 중
        // 살짝 움직인 클릭이 스크롤로 먹힌다. 시트 안에서는 마우스 끌기만 끈다(휠·터치는 그대로).
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: const {
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.invertedStylus,
              PointerDeviceKind.trackpad,
            },
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              OomuTokens.pagePadding,
              0,
              OomuTokens.pagePadding,
              OomuTokens.s20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _sectionLabel(
                  '날짜',
                  action: _calendarOpen ? '달력 닫기' : '날짜 직접 정하기',
                  onAction: () =>
                      setState(() => _calendarOpen = !_calendarOpen),
                ),
                const SizedBox(height: OomuTokens.s8),
                _dayStrip(),
                if (_calendarOpen) ...[
                  const SizedBox(height: OomuTokens.s12),
                  _calendar(),
                ],
                const SizedBox(height: OomuTokens.s20),
                _sectionLabel('시간'),
                const SizedBox(height: OomuTokens.s8),
                _timeChips(),
                if (_custom) ...[
                  const SizedBox(height: OomuTokens.s12),
                  _stepper(),
                ],
                // 오늘을 고를 때만 보이지만 자리는 늘 잡아 둔다. 시트가 아래에 붙어 있어서 줄이 생기면
                // 위의 날짜 줄이 26px 튀어 올라 눌러야 할 칸이 움직인다.
                const SizedBox(height: OomuTokens.s8),
                Visibility(
                  visible: _isToday,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Text(
                    '오늘은 지금(${MeetupScheduleMath.timeLabel(_now.hour, _now.minute)}) 이후 시각만 고를 수 있어요.',
                    style: const TextStyle(
                      fontSize: OomuTokens.fs12,
                      color: OomuTokens.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: OomuTokens.s20),
                OomuButton(
                  label: ctaLabel,
                  onPressed: canSubmit ? _submit : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, {String? action, VoidCallback? onAction}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          text,
          style: const TextStyle(
            fontSize: OomuTokens.fs14,
            fontWeight: OomuTokens.w600,
            color: OomuTokens.textSecondary,
          ),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(OomuTokens.r8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s8),
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1,
                  child: Text(
                    action,
                    style: const TextStyle(
                      fontSize: OomuTokens.fs13,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.coralText,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 오늘부터 14일을 7칸 x 2줄로 깐다. 가로 스크롤(ListView)로 두면 PC 마우스가 클릭 중
  /// 살짝만 움직여도(앱이 마우스 끌기 스크롤을 켜 둠) 스크롤로 인식돼 클릭이 사라진다.
  Widget _dayStrip() {
    final today = MeetupScheduleMath.dayOf(_now);
    return LayoutBuilder(builder: (context, c) {
      // 360px 에서도 한 칸이 44px 이상이 되게 좁은 화면은 간격을 줄인다.
      final gap = c.maxWidth >= 332 ? OomuTokens.s4 : 2.0;
      Widget cell(int i) {
        final d = today.add(Duration(days: i));
        final selected = _date != null && MeetupScheduleMath.sameDay(_date!, d);
        final name = i == 0
            ? '오늘'
            : i == 1
                ? '내일'
                : _dow[d.weekday % 7];
        final sunday = d.weekday == DateTime.sunday;
        return _selectable(
          key: ValueKey('day_$i'),
          selected: selected,
          minHeight: 64,
          semanticsLabel: '${d.month}월 ${d.day}일 $name',
          onTap: () => _pickDate(d),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: OomuTokens.fs12,
                  color: selected || sunday
                      ? OomuTokens.coralText
                      : OomuTokens.textMuted,
                ),
              ),
              const SizedBox(height: OomuTokens.s4),
              Text(
                '${d.day}',
                style: TextStyle(
                  fontSize: OomuTokens.fs16,
                  fontWeight: OomuTokens.w700,
                  color:
                      selected ? OomuTokens.coralText : OomuTokens.textPrimary,
                ),
              ),
            ],
          ),
        );
      }

      Widget weekRow(int from) => Row(
            children: [
              for (var k = 0; k < 7; k++) ...[
                if (k > 0) SizedBox(width: gap),
                Expanded(child: cell(from + k)),
              ],
            ],
          );

      return Column(
        children: [
          weekRow(0),
          SizedBox(height: gap),
          weekRow(7),
        ],
      );
    });
  }

  Widget _calendar() {
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = first.weekday % 7; // 일요일 시작
    final cells = <Widget>[];
    for (final n in _dow) {
      cells.add(Center(
        child: Text(n,
            style: const TextStyle(
                fontSize: OomuTokens.fs12, color: OomuTokens.textMuted)),
      ));
    }
    for (var i = 0; i < lead; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(_month.year, _month.month, day);
      final ok = MeetupScheduleMath.isSelectableDay(date, _now);
      final selected =
          _date != null && MeetupScheduleMath.sameDay(_date!, date);
      final today = MeetupScheduleMath.sameDay(date, _now);
      cells.add(_selectable(
        key: ValueKey('cal_${date.month}_${date.day}'),
        selected: selected,
        enabled: ok,
        plain: true,
        semanticsLabel: '${date.month}월 ${date.day}일',
        onTap: () => _pickDate(date),
        child: Text(
          '$day',
          style: TextStyle(
            fontSize: OomuTokens.fs14,
            fontWeight: today ? OomuTokens.w700 : OomuTokens.w500,
            color: !ok
                ? OomuTokens.textTertiary
                : (selected || today
                    ? OomuTokens.coralText
                    : OomuTokens.textPrimary),
          ),
        ),
      ));
    }

    final nowMonth = DateTime(_now.year, _now.month, 1);
    final canPrev = _month.isAfter(nowMonth);
    final canNext = DateTime(_month.year, _month.month + 1, 1)
        .isBefore(MeetupScheduleMath.lastDay(_now));

    return Container(
      // 좌우를 좁혀 360px 에서도 날짜 칸이 44px 이상(7칸)
      padding: const EdgeInsets.symmetric(
          horizontal: OomuTokens.s4, vertical: OomuTokens.s12),
      decoration: BoxDecoration(
        color: OomuTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _iconStep(
                key: const ValueKey('cal_prev'),
                icon: Icons.chevron_left_rounded,
                label: '이전 달',
                onTap: canPrev
                    ? () => setState(() =>
                        _month = DateTime(_month.year, _month.month - 1, 1))
                    : null,
              ),
              Text(
                '${_month.year}년 ${_month.month}월',
                style: const TextStyle(
                  fontSize: OomuTokens.fs15,
                  fontWeight: OomuTokens.w600,
                  color: OomuTokens.textPrimary,
                ),
              ),
              _iconStep(
                key: const ValueKey('cal_next'),
                icon: Icons.chevron_right_rounded,
                label: '다음 달',
                onTap: canNext
                    ? () => setState(() =>
                        _month = DateTime(_month.year, _month.month + 1, 1))
                    : null,
              ),
            ],
          ),
          const SizedBox(height: OomuTokens.s8),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 44,
            ),
            children: cells,
          ),
        ],
      ),
    );
  }

  Widget _timeChips() {
    final chips = <Widget>[];
    for (var i = 0; i < _quickTimes.length; i++) {
      final h = _quickTimes[i][0];
      final m = _quickTimes[i][1];
      final minute = h * 60 + m;
      final past = _isPast(minute);
      final selected = !_custom && _minute == minute && !past;
      chips.add(Expanded(
        child: Padding(
          padding: EdgeInsets.only(left: i == 0 ? 0 : OomuTokens.s8),
          child: _selectable(
            key: ValueKey('time_${h}_$m'),
            selected: selected,
            enabled: !past,
            height: 48,
            semanticsLabel: MeetupScheduleMath.timeLabel(h, m),
            onTap: () => _pickQuick(h, m),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  MeetupScheduleMath.timeLabel(h, m),
                  style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: OomuTokens.w600,
                    color: past
                        ? OomuTokens.textTertiary
                        : (selected
                            ? OomuTokens.coralText
                            : OomuTokens.textPrimary),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: chips),
        const SizedBox(height: OomuTokens.s8),
        _selectable(
          key: const ValueKey('time_custom'),
          selected: _custom,
          height: 48,
          semanticsLabel: '시각 직접 정하기',
          onTap: _openCustomTime,
          child: Text(
            '시각 직접 정하기',
            style: TextStyle(
              fontSize: OomuTokens.fs14,
              fontWeight: OomuTokens.w600,
              color: _custom ? OomuTokens.coralText : OomuTokens.textBody,
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepper() {
    final minute = _minute ?? 19 * 60;
    final min = _date == null
        ? 0
        : (MeetupScheduleMath.minMinuteFor(_date!, _now) ?? 0);
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: OomuTokens.s12, vertical: OomuTokens.s8),
      decoration: BoxDecoration(
        color: OomuTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _iconStep(
            key: const ValueKey('step_minus'),
            icon: Icons.remove_rounded,
            label: '30분 빠르게',
            onTap: minute - MeetupScheduleMath.stepMinutes >= min
                ? () => _stepTime(-MeetupScheduleMath.stepMinutes)
                : null,
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                MeetupScheduleMath.timeLabel(minute ~/ 60, minute % 60),
                key: const ValueKey('step_value'),
                style: const TextStyle(
                  fontSize: OomuTokens.fs24,
                  fontWeight: OomuTokens.w700,
                  color: OomuTokens.textPrimary,
                ),
              ),
              const SizedBox(height: OomuTokens.s4),
              const Text(
                '30분 단위로 바꿔요',
                style: TextStyle(
                    fontSize: OomuTokens.fs12, color: OomuTokens.textMuted),
              ),
            ],
          ),
          _iconStep(
            key: const ValueKey('step_plus'),
            icon: Icons.add_rounded,
            label: '30분 늦게',
            onTap: minute + MeetupScheduleMath.stepMinutes <=
                    MeetupScheduleMath.lastMinuteOfDay
                ? () => _stepTime(MeetupScheduleMath.stepMinutes)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _iconStep({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      enabled: onTap != null,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            icon,
            size: 24,
            color: onTap == null
                ? OomuTokens.textTertiary
                : OomuTokens.textPrimary,
          ),
        ),
      ),
    );
  }

  /// 선택 칸. 고른 상태는 코랄 옅은 면 + 코랄 1px 테두리, 아니면 옅은 회색 면.
  Widget _selectable({
    required Key key,
    required bool selected,
    required Widget child,
    required VoidCallback onTap,
    required String semanticsLabel,
    bool enabled = true,
    bool plain = false, // 달력 칸: 고르기 전엔 면·테두리 없이
    double? width,
    double? height,
    // 글자를 크게 해도 내용이 칸 밖으로 넘치지 않게, 최소 높이만 정하고 내용이 늘면 같이 커진다(#197).
    double? minHeight,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: semanticsLabel,
      excludeSemantics: true,
      child: InkWell(
        key: key,
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
        child: Container(
          width: width,
          height: height,
          constraints:
              minHeight == null ? null : BoxConstraints(minHeight: minHeight),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? OomuTokens.primarySubtle
                : (plain ? Colors.transparent : OomuTokens.surface),
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            border: Border.all(
              color: selected
                  ? OomuTokens.primaryBorder
                  : (plain ? Colors.transparent : OomuTokens.lineStrong),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
