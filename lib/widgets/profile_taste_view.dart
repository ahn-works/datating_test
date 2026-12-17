import 'package:flutter/material.dart';

import '../constants/profile_taste_options.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import '../utils/profile_taste.dart';
import 'keep_all_text.dart';

/// 프로필 미리보기 시안 A 의 구성 요소(이슈 #79).
/// 원본: docs/design_references/profile_taste_v1/HANDOFF.md

enum TasteTone { neutral, brand, trust, plain, dark }

/// 둥근 네모 칩. 보기 전용(누르는 칩이 아니다).
class TasteChip extends StatelessWidget {
  const TasteChip(this.label, {super.key, this.tone = TasteTone.neutral});

  final String label;
  final TasteTone tone;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final bool outlined;
    final double radius;
    var weight = OomuTokens.w600;
    var size = OomuTokens.fs12;
    switch (tone) {
      case TasteTone.neutral:
        bg = OomuTokens.surfaceMuted;
        fg = OomuTokens.textPrimary;
        outlined = true;
        radius = OomuTokens.r8;
      case TasteTone.brand:
        bg = OomuTokens.primarySubtle;
        fg = OomuTokens.coralText;
        outlined = false;
        radius = OomuTokens.r8;
      case TasteTone.trust:
        bg = OomuTokens.successBg;
        fg = OomuTokens.verified;
        outlined = false;
        radius = OomuTokens.r8;
      case TasteTone.plain:
        bg = OomuTokens.surfaceMuted;
        fg = OomuTokens.textSecondary;
        outlined = false;
        radius = OomuTokens.r8;
        weight = OomuTokens.w400;
      case TasteTone.dark:
        bg = OomuTokens.textPrimary;
        fg = OomuTokens.surface;
        outlined = false;
        radius = OomuTokens.r6;
        weight = OomuTokens.w700;
        size = OomuTokens.fs11;
    }
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: OomuTokens.s12, vertical: OomuTokens.s4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: outlined ? Border.all(color: OomuTokens.border) : null,
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: size, fontWeight: weight, color: fg, height: 1.4),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
          fontSize: OomuTokens.fs15,
          fontWeight: OomuTokens.w700,
          color: OomuTokens.textPrimary,
        ),
      );
}

class _SubLabel extends StatelessWidget {
  const _SubLabel(this.text, {this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: OomuTokens.textMuted),
            const SizedBox(width: OomuTokens.s4),
          ],
          Text(
            text,
            style: const TextStyle(
              fontSize: OomuTokens.fs12,
              fontWeight: OomuTokens.w600,
              color: OomuTokens.textMuted,
            ),
          ),
        ],
      );
}

class _Gap extends StatelessWidget {
  const _Gap();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: OomuTokens.s24),
        child: Divider(height: 1, thickness: 1, color: OomuTokens.border),
      );
}

Widget _chips(List<String> items, TasteTone tone, String fallback) {
  if (items.isEmpty) return TasteChip(fallback, tone: TasteTone.plain);
  return Wrap(
    spacing: OomuTokens.s8,
    runSpacing: OomuTokens.s8,
    children: [for (final i in items) TasteChip(i, tone: tone)],
  );
}

Widget _labeledRows(List<LabeledTags> entries, TasteTone labelTone, TasteTone tagTone) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < entries.length; i++) ...[
        if (i > 0) const SizedBox(height: OomuTokens.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: OomuTokens.s4),
              child: TasteChip(entries[i].label, tone: labelTone),
            ),
            const SizedBox(width: OomuTokens.s8),
            Expanded(
              child: Wrap(
                spacing: OomuTokens.s8,
                runSpacing: OomuTokens.s8,
                children: [
                  for (final t in entries[i].tags) TasteChip(t, tone: tagTone),
                ],
              ),
            ),
          ],
        ),
      ],
    ],
  );
}

/// 우무 온기 카드: 온도 · 게이지 · 5가지 배지 · 상세 보기.
class WarmthCard extends StatelessWidget {
  const WarmthCard({
    super.key,
    required this.trust,
    required this.mannerText,
    required this.onOpenDetail,
  });

  final TrustPledges trust;

  /// 후기로 쌓인 매너 온도 표시 문구(예: '41.2°C', '매너온도 정보 없음')
  final String mannerText;
  final VoidCallback onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final full = trust.isFull;
    final accent = full ? OomuTokens.verified : OomuTokens.coralText;
    final hasAny = trust.onCount > 0;
    final badges = <(String, bool)>[
      ('동네 GPS 인증', trust.gps),
      ('본인 인증', trust.phone),
      ('노쇼 ZERO', trust.noShow),
      ('금액 투명', trust.transparentSplit),
      ('클린 매너', trust.cleanManner),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(OomuTokens.s16),
      decoration: BoxDecoration(
        color: OomuTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
        border: Border.all(color: OomuTokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: OomuTokens.s8,
            runSpacing: OomuTokens.s8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.device_thermostat_rounded, size: 16, color: accent),
                  const SizedBox(width: OomuTokens.s4),
                  const Text('우무 온기',
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          fontWeight: OomuTokens.w700,
                          color: OomuTokens.textPrimary)),
                  const SizedBox(width: OomuTokens.s8),
                  Text(
                    // 서약이 하나도 없으면 기본값(36.5)을 측정값처럼 보여주지 않는다.
                    hasAny ? '${trust.warmthText}°C' : '서약 전',
                    style: TextStyle(
                      fontSize: hasAny ? OomuTokens.fs16 : OomuTokens.fs14,
                      fontWeight: OomuTokens.w700,
                      color: hasAny ? accent : OomuTokens.textMuted,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                decoration: BoxDecoration(
                  color: full ? OomuTokens.successBg : OomuTokens.primarySubtle,
                  borderRadius: BorderRadius.circular(OomuTokens.r6),
                ),
                child: Text(
                  full ? '안심 기본온기 달성' : '일부 서약 미연결',
                  style: TextStyle(
                      fontSize: OomuTokens.fs11,
                      fontWeight: OomuTokens.w700,
                      color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: OomuTokens.s8),
          ClipRRect(
            borderRadius: BorderRadius.circular(OomuTokens.rPill),
            child: LinearProgressIndicator(
              value: hasAny ? trust.gaugePercent / 100 : 0,
              minHeight: 4,
              backgroundColor: OomuTokens.border,
              valueColor: AlwaysStoppedAnimation<Color>(
                  full ? OomuTokens.verified : OomuTokens.coral),
            ),
          ),
          const SizedBox(height: OomuTokens.s12),
          const Divider(height: 1, thickness: 1, color: OomuTokens.border),
          const SizedBox(height: OomuTokens.s12),
          Wrap(
            spacing: OomuTokens.s8,
            runSpacing: OomuTokens.s8,
            children: [
              for (final b in badges)
                Opacity(
                  opacity: b.$2 ? 1 : 0.6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                    decoration: BoxDecoration(
                      color: b.$2 ? OomuTokens.surface : OomuTokens.border,
                      borderRadius: BorderRadius.circular(OomuTokens.r8),
                      border: b.$2 ? Border.all(color: OomuTokens.border) : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_user_outlined,
                            size: 12,
                            color: b.$2 ? OomuTokens.verified : OomuTokens.textMuted),
                        const SizedBox(width: OomuTokens.s4),
                        Text(b.$1,
                            style: TextStyle(
                                fontSize: OomuTokens.fs11,
                                fontWeight: OomuTokens.w600,
                                color: b.$2
                                    ? OomuTokens.textPrimary
                                    : OomuTokens.textMuted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          InkWell(
            onTap: onOpenDetail,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: const Row(
                children: [
                  Expanded(
                    child: Text('안심 서약 및 검증 내역 보기',
                        style: TextStyle(
                            fontSize: OomuTokens.fs12,
                            fontWeight: OomuTokens.w600,
                            color: OomuTokens.textSecondary)),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 16, color: OomuTokens.textSecondary),
                ],
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: OomuTokens.border),
          const SizedBox(height: OomuTokens.s12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: OomuTokens.s8,
            children: [
              const Text('후기로 쌓인 매너 온도',
                  style: TextStyle(
                      fontSize: OomuTokens.fs12,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.textSecondary)),
              Text(mannerText,
                  style: const TextStyle(
                      fontSize: OomuTokens.fs12,
                      fontWeight: OomuTokens.w700,
                      color: OomuTokens.textPrimary)),
            ],
          ),
        ],
      ),
    );
  }

  /// '안심 서약 및 검증 내역' 바텀시트.
  static Future<void> showDetail(
    BuildContext context, {
    required String name,
    required String location,
    required TrustPledges trust,
  }) {
    final place = location.trim().isEmpty ? '내 동네' : location.trim();
    final rows = <(String, bool, String, String)>[
      ('동네 GPS 인증', trust.gps, '인증 완료', '$place 동네 인증 (+3.5°C)'),
      ('휴대폰 본인 인증', trust.phone, '인증 완료', '휴대폰 본인확인 완료 (+3.0°C)'),
      ('노쇼 ZERO 약속 서약', trust.noShow, '서약 완료', '당일 3시간 전 무단 취소 방지 원칙 동의 (+2.5°C)'),
      ('금액·정산 투명 서약', trust.transparentSplit, '서약 완료', '1/N 정산 및 사전 비용 안내 원칙 동의 (+2.5°C)'),
      ('클린 매너 가이드 동의', trust.cleanManner, '서약 완료', '불쾌한 언행·영업 행위 제로 서약 (+2.0°C)'),
    ];
    final temp = trust.onCount > 0 ? '${trust.warmthText}°C' : '서약 전';
    return OomuSheet.show(
      context: context,
      builder: (ctx) => OomuSheet(
        title: '$name님의 우무 온기 $temp',
        subtitle: '직장·학교 인증 없이 동네와 행동 약속으로 쌓는 신뢰 지표예요.',
        child: Padding(
          padding: const EdgeInsets.only(bottom: OomuTokens.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in rows)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: OomuTokens.s8),
                  padding: const EdgeInsets.all(OomuTokens.s12),
                  decoration: BoxDecoration(
                    color: OomuTokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                    border: Border.all(color: OomuTokens.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(r.$1,
                                style: const TextStyle(
                                    fontSize: OomuTokens.fs13,
                                    fontWeight: OomuTokens.w700,
                                    color: OomuTokens.textPrimary)),
                          ),
                          Text(r.$2 ? r.$3 : '미연결',
                              style: TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: OomuTokens.w600,
                                  color: r.$2
                                      ? OomuTokens.verified
                                      : OomuTokens.textMuted)),
                        ],
                      ),
                      const SizedBox(height: OomuTokens.s4),
                      Text(r.$4,
                          style: const TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 시안 A 의 다섯 구역(만남 리듬 · 술취향 · 식성·맵기 · 운동·놀거리 · 옷·친구 스타일).
/// 값이 없으면 시안 §4 의 기본 문구가 뜬다.
class ProfileTasteSections extends StatelessWidget {
  const ProfileTasteSections({super.key, required this.taste});

  final ProfileTaste taste;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _rhythm(),
        const _Gap(),
        _drink(),
        const _Gap(),
        _food(),
        const _Gap(),
        _activity(),
        const _Gap(),
        _style(),
      ],
    );
  }

  Widget _rhythm() {
    final days = taste.preferredDays.toSet();
    final slots = taste.preferredTimeSlots;
    final group = taste.groupAndSplit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: OomuTokens.s8,
          runSpacing: OomuTokens.s8,
          children: [
            const _SectionTitle('만남 리듬 & 약속 텐션'),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final d in ProfileTasteOptions.weekDays)
                  Padding(
                    padding: const EdgeInsets.only(left: OomuTokens.s4),
                    child: Container(
                      key: ValueKey('day_$d'),
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: days.contains(d)
                            ? OomuTokens.textPrimary
                            : OomuTokens.surfaceMuted,
                      ),
                      child: Text(d,
                          style: TextStyle(
                              fontSize: OomuTokens.fs11,
                              fontWeight: OomuTokens.w700,
                              color: days.contains(d)
                                  ? OomuTokens.surface
                                  : OomuTokens.textMuted)),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: OomuTokens.s12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.schedule_rounded,
                  size: 14, color: OomuTokens.textSecondary),
            ),
            const SizedBox(width: OomuTokens.s4),
            Expanded(
              child: KeepAllText(
                slots.isNotEmpty
                    ? slots.join(' · ')
                    : ProfileTasteOptions.fallbackDays,
                style: const TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: OomuTokens.w500,
                    color: OomuTokens.textSecondary,
                    height: 1.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: OomuTokens.s12),
        Wrap(
          spacing: OomuTokens.s8,
          runSpacing: OomuTokens.s8,
          children: [
            TasteChip(taste.blitzStyle.isNotEmpty
                ? taste.blitzStyle
                : ProfileTasteOptions.fallbackBlitz),
            TasteChip(taste.contactTempo.isNotEmpty
                ? taste.contactTempo
                : ProfileTasteOptions.fallbackContact),
            if (group.isEmpty)
              const TasteChip(ProfileTasteOptions.fallbackGroupSplit)
            else
              for (final g in group) TasteChip(g),
          ],
        ),
      ],
    );
  }

  Widget _drink() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: OomuTokens.s8,
          runSpacing: OomuTokens.s8,
          children: [
            const _SectionTitle('술취향 & 술집 분위기'),
            if (taste.alcoholCapacity.isNotEmpty)
              TasteChip(taste.alcoholCapacity, tone: TasteTone.dark),
          ],
        ),
        const SizedBox(height: OomuTokens.s12),
        const _SubLabel('선호 주종'),
        const SizedBox(height: OomuTokens.s8),
        _chips(taste.alcoholTypes, TasteTone.brand,
            ProfileTasteOptions.fallbackAlcoholTypes),
        const SizedBox(height: OomuTokens.s16),
        const _SubLabel('선호 술집 분위기'),
        const SizedBox(height: OomuTokens.s8),
        _chips(taste.barAtmospheres, TasteTone.neutral,
            ProfileTasteOptions.fallbackBarAtmospheres),
      ],
    );
  }

  Widget _food() {
    final level = taste.spiceLevel;
    final step = (level >= 1 && level <= 5)
        ? ProfileTasteOptions.spiceSteps[level - 1]
        : null;
    final entries = taste.foodEntries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('식성 & 맵기 스타일'),
        const SizedBox(height: OomuTokens.s12),
        if (step != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OomuTokens.s12),
            decoration: BoxDecoration(
              color: OomuTokens.surfaceMuted,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              border: Border.all(color: OomuTokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: OomuTokens.s8,
                  runSpacing: OomuTokens.s4,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_fire_department_outlined,
                            size: 14, color: OomuTokens.textSecondary),
                        SizedBox(width: OomuTokens.s4),
                        Text('매운맛 단계',
                            style: TextStyle(
                                fontSize: OomuTokens.fs12,
                                fontWeight: OomuTokens.w600,
                                color: OomuTokens.textSecondary)),
                      ],
                    ),
                    Text('${step.title} · ${step.reference}',
                        style: const TextStyle(
                            fontSize: OomuTokens.fs12,
                            fontWeight: OomuTokens.w700,
                            color: OomuTokens.coralText)),
                  ],
                ),
                const SizedBox(height: OomuTokens.s8),
                Row(
                  children: [
                    for (var n = 1; n <= 5; n++) ...[
                      if (n > 1) const SizedBox(width: OomuTokens.s4),
                      Expanded(
                        child: Container(
                          key: ValueKey('spice_$n'),
                          height: 4,
                          decoration: BoxDecoration(
                            color: n <= level
                                ? OomuTokens.coral
                                : OomuTokens.border,
                            borderRadius: BorderRadius.circular(OomuTokens.rPill),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OomuTokens.s12),
            decoration: BoxDecoration(
              color: OomuTokens.surfaceMuted,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              border: Border.all(color: OomuTokens.border),
            ),
            child: const Text(ProfileTasteOptions.fallbackSpice,
                style: TextStyle(
                    fontSize: OomuTokens.fs12, color: OomuTokens.textSecondary)),
          ),
        const SizedBox(height: OomuTokens.s16),
        const _SubLabel('음식 취향 파벌 & 세부 메뉴'),
        const SizedBox(height: OomuTokens.s8),
        if (entries.isNotEmpty)
          _labeledRows(entries, TasteTone.dark, TasteTone.neutral)
        else
          const TasteChip(ProfileTasteOptions.fallbackFood, tone: TasteTone.plain),
      ],
    );
  }

  Widget _activity() {
    final leisure = taste.leisureEntries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('운동 공간 & 4대 놀거리'),
        const SizedBox(height: OomuTokens.s12),
        const _SubLabel('운동 · 활동 공간', icon: Icons.directions_run_rounded),
        const SizedBox(height: OomuTokens.s8),
        _chips(taste.workoutVenues, TasteTone.trust,
            ProfileTasteOptions.fallbackWorkout),
        const SizedBox(height: OomuTokens.s16),
        const _SubLabel('함께 즐길 일상 놀거리'),
        const SizedBox(height: OomuTokens.s8),
        if (leisure.isNotEmpty)
          _labeledRows(leisure, TasteTone.neutral, TasteTone.brand)
        else
          const TasteChip(ProfileTasteOptions.fallbackLeisure, tone: TasteTone.plain),
      ],
    );
  }

  Widget _style() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('평소 옷스타일'),
        const SizedBox(height: OomuTokens.s8),
        _chips(taste.outfitStyles, TasteTone.neutral,
            ProfileTasteOptions.fallbackOutfit),
        const SizedBox(height: OomuTokens.s20),
        const _SectionTitle('바라는 친구 스타일'),
        const SizedBox(height: OomuTokens.s8),
        _chips(taste.friendPreferences, TasteTone.neutral,
            ProfileTasteOptions.fallbackFriend),
      ],
    );
  }
}
