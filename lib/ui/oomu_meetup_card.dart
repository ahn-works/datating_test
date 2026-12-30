import 'package:flutter/material.dart';

import '../utils/app_image.dart';
import '../utils/meetup_schedule.dart';
import 'oomu_avatar.dart';
import '../widgets/balanced_heading.dart';
import '../widgets/bouncy_tap.dart';
import 'oomu_tokens.dart';

enum OomuMeetupCardVariant {
  block,
  list,
}

/// OOMU 공통 모임 카드 컴포넌트 ("따뜻한 미니멀")
/// - block / list 두 가지 변형을 지원하는 단일 부품
/// - 시안 D(2026-12-01): 사진 → [날짜 칸 '토/6'] 제목(진한 검정) → 시간·장소(회색) → 참여자 얼굴·인원(연회색)
///   목록형은 왼쪽 사진 76 + 분류 아이콘(회색) + 제목 + '일 7일 오후 3시 · 장소' + 참여자
/// - 매너온도·연령·'모집중' 배지는 카드에서 뺀다(상세 화면에서). 코랄은 '1자리 남음'에만
class OomuMeetupCard extends StatelessWidget {
  final String title;
  final String? imageUrl;
  final String? date;
  final String? location;
  final String? category; // 분류 (예: "러닝·운동")
  final String? hostName;
  final String? hostAvatar;
  final double? mannerTemp;
  final String? ageLimit;
  final String? members; // 예: "2/4"
  final String? statusBadge; // 우측 상태 라벨 (예: "오늘 번개")
  final String? infoBadge; // 일정 옆 보조 정보 (예: "도보 180m")
  // #35: 거리를 못 잰 카드(infoBadge 없음)의 거리 자리에 칩으로 보일 문구(예: "거리 보기")와 누를 때 할 일.
  // 둘 다 있고 infoBadge 가 비어 있을 때만 칩이 보인다(눌러도 반응 없는 칩은 만들지 않는다).
  final String? distanceHint;
  final VoidCallback? onDistanceHintTap;
  final List<String>? memberAvatars; // 참여자 사진(겹쳐 보이기, 시안 D)
  final DateTime? startsAt; // 모임 시작 시각(MeetupSchedule.startOf). 있으면 날짜 칸을 이 값으로(체크리스트 82번)
  final VoidCallback? onTap;
  final bool isFavorite; // 찜 여부(상세의 찜과 같은 값). 블록 카드 하트에 표시(#31)
  final VoidCallback? onFavoriteTap; // 없으면 하트는 모양만(눌러도 카드 onTap)
  final OomuMeetupCardVariant variant;

  const OomuMeetupCard({
    super.key,
    required this.title,
    this.imageUrl,
    this.date,
    this.location,
    this.category,
    this.hostName,
    this.hostAvatar,
    this.mannerTemp,
    this.ageLimit,
    this.members,
    this.statusBadge,
    this.infoBadge,
    this.distanceHint,
    this.onDistanceHintTap,
    this.memberAvatars,
    this.startsAt,
    this.onTap,
    this.isFavorite = false,
    this.onFavoriteTap,
    this.variant = OomuMeetupCardVariant.block,
  });

  const OomuMeetupCard.list({
    super.key,
    required this.title,
    this.imageUrl,
    this.date,
    this.location,
    this.category,
    this.hostName,
    this.hostAvatar,
    this.mannerTemp,
    this.ageLimit,
    this.members,
    this.statusBadge,
    this.infoBadge,
    this.distanceHint,
    this.onDistanceHintTap,
    this.memberAvatars,
    this.startsAt,
    this.onTap,
    this.isFavorite = false,
    this.onFavoriteTap,
  }) : variant = OomuMeetupCardVariant.list;

  static const TextStyle _headline = TextStyle(
    fontFamily: OomuTokens.fontFamily,
    fontFamilyFallback: OomuTokens.fontFallback,
    fontSize: OomuTokens.fs17,
    fontWeight: OomuTokens.w600,
    color: OomuTokens.textPrimary,
    height: 1.4,
    letterSpacing: -0.25,
  );

  Widget _buildImagePlaceholder() {
    return Container(
      color: OomuTokens.surfaceMuted,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        size: 28,
        color: OomuTokens.textTertiary,
      ),
    );
  }

  Widget _buildImageContent() {
    final url = imageUrl?.trim() ?? '';
    if (url.isEmpty) {
      return _buildImagePlaceholder();
    }
    return Image(
      image: appImg(url, fallback: 'assets/images/cover_food.jpg'),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
    );
  }

  // ───────────── 시안 D (2026-12-01 대표 선택): 회색 3단계 + 날짜 칸 + 참여자 얼굴 ─────────────
  static const List<String> _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  /// 화면에 보이는 날짜 글자('12월 5일(토) 오후 5시', '이번주 토요일 오후 2시', '오늘 저녁 8시')에서
  /// 요일·날짜·시간을 뽑는다. 날짜를 알 수 없으면 null(날짜 칸 없이 원래 글자 그대로).
  /// [startsAt](모임 시작 시각)이 없을 때만 쓴다(체크리스트 82번, 2026-12-01).
  static ({String weekday, int day, String time})? parseDateLabel(
      String? text, DateTime now) {
    final t = (text ?? '').trim();
    if (t.isEmpty) return null;
    final timeMatch =
        RegExp(r'(오전|오후|아침|낮|저녁|밤)\s*\d{1,2}시(\s*\d{1,2}분)?').firstMatch(t);
    final time = timeMatch?.group(0)?.replaceAll(RegExp(r'\s+'), ' ') ?? '';
    final md = RegExp(r'(\d{1,2})월\s*(\d{1,2})일').firstMatch(t);
    if (md != null) {
      final month = int.parse(md.group(1)!);
      final day = int.parse(md.group(2)!);
      final wdText = RegExp(r'\(([월화수목금토일])\)').firstMatch(t)?.group(1);
      final wd = wdText ??
          _weekdays[DateTime(now.year, month, day).weekday - 1];
      return (weekday: wd, day: day, time: time);
    }
    int? offset;
    if (t.contains('오늘')) offset = 0;
    if (t.contains('내일')) offset = 1;
    if (t.contains('모레')) offset = 2;
    final wdMatch = RegExp(r'([월화수목금토일])요일').firstMatch(t);
    if (offset == null && wdMatch != null) {
      final target = _weekdays.indexOf(wdMatch.group(1)!) + 1;
      offset = (target - now.weekday) % 7;
      if (t.contains('다음주') || t.contains('다음 주')) offset += 7;
    }
    if (offset == null) return null;
    final d = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
    return (weekday: _weekdays[d.weekday - 1], day: d.day, time: time);
  }

  /// 시작 시각 → 날짜 칸 값 (토 / 5 / 오후 5시, 오후 7시 30분)
  static ({String weekday, int day, String time}) partsFromDateTime(
      DateTime dt) {
    final l = dt.toLocal();
    final amPm = l.hour < 12 ? '오전' : '오후';
    final h12 = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final minStr = l.minute > 0 ? ' ${l.minute}분' : '';
    return (weekday: _weekdays[l.weekday - 1], day: l.day, time: '$amPm $h12시$minStr');
  }

  ({String weekday, int day, String time})? _dateParts() {
    final s = startsAt;
    if (s != null) return partsFromDateTime(s);
    return parseDateLabel(date, DateTime.now());
  }

  /// '빵그읏 (전남 여수시 화장동)' → '화장동 빵그읏', '홍대입구역 9번 출구 (서울 마포구 양화로)' → '홍대입구역 9번 출구'
  static String shortPlace(String? location) {
    final l = (location ?? '').trim();
    if (l.isEmpty) return '';
    final m = RegExp(r'^(.*?)\s*\(([^)]*)\)\s*$').firstMatch(l);
    if (m == null) return l;
    final place = m.group(1)!.trim();
    final area = m.group(2)!.trim().split(RegExp(r'\s+')).last;
    final isDong = RegExp(r'(동|읍|면|리)$').hasMatch(area);
    if (place.isEmpty) return area;
    return isDong ? '$area $place' : place;
  }

  ({int att, int cap})? get _attendance {
    final m = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(members ?? '');
    if (m == null) return null;
    return (att: int.parse(m.group(1)!), cap: int.parse(m.group(2)!));
  }

  bool get _showDistanceHint =>
      (infoBadge ?? '').trim().isEmpty &&
      (distanceHint ?? '').trim().isNotEmpty &&
      onDistanceHintTap != null;

  /// #35: 시간·거리 한 줄. 거리를 못 쟀으면 끝에 '거리 보기' 칩을 붙인다(누르는 영역 44 이상).
  Widget _metaLine(String base) {
    if (!_showDistanceHint) {
      return Text(base,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: _metaD);
    }
    // 칩은 항상 보이게 두고, 앞의 시간 글자가 길면 그쪽이 말줄임으로 줄어든다.
    return Row(
      children: [
        if (base.isNotEmpty)
          Flexible(
            child: Text('$base · ',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: _metaD),
          ),
        GestureDetector(
          key: const ValueKey('distance-hint-tap'),
          behavior: HitTestBehavior.opaque,
          onTap: onDistanceHintTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                decoration: BoxDecoration(
                  color: OomuTokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(OomuTokens.r6),
                ),
                child: Text(
                  distanceHint!.trim(),
                  style: _metaD.copyWith(
                      fontSize: OomuTokens.fs12, fontWeight: OomuTokens.w500),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static const TextStyle _metaD = TextStyle(
    fontFamily: OomuTokens.fontFamily,
    fontFamilyFallback: OomuTokens.fontFallback,
    fontSize: OomuTokens.fs13,
    fontWeight: OomuTokens.w400,
    color: OomuTokens.textSecondary, // 2단계 회색: 시간·장소
    height: 1.45,
  );

  static const TextStyle _peopleD = TextStyle(
    fontFamily: OomuTokens.fontFamily,
    fontFamilyFallback: OomuTokens.fontFallback,
    fontSize: OomuTokens.fs13,
    fontWeight: OomuTokens.w400,
    color: OomuTokens.textTertiary, // 3단계 회색: 인원
    height: 1.4,
  );

  /// 제목 왼쪽 '토 / 6' 날짜 칸
  Widget _buildDateTile(String weekday, int day) {
    return Container(
      width: 46,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: OomuTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(weekday,
              style: const TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs11,
                  fontWeight: FontWeight.w600,
                  color: OomuTokens.textSecondary,
                  height: 1.2)),
          Text('$day',
              style: const TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs20,
                  fontWeight: FontWeight.w700,
                  color: OomuTokens.textPrimary,
                  height: 1.15)),
        ],
      ),
    );
  }

  /// 참여자 얼굴(최대 2명 겹침 + 나머지 '+N') · 'n/m명 참여' · 마감 임박/마감
  Widget _buildPeopleLine() {
    final a = _attendance;
    final faces = <String>[
      ...?memberAvatars?.where((e) => e.trim().isNotEmpty),
    ];
    if (faces.isEmpty && (hostAvatar ?? '').isNotEmpty) faces.add(hostAvatar!);
    final shown = faces.take(2).toList();
    // '+N'은 실제로 가진 얼굴이 3개 이상 겹칠 때만. 인원 수는 'n/m명 참여' 글자가 전하므로
    // 얼굴 수를 att 로 부풀리지 않는다(2명인데 얼굴 1개+ '+1'로 접혀 보이던 문제, 디자인 비평 P1).
    final rest = faces.length - shown.length;
    final bool closed = statusBadge != null &&
        (statusBadge!.contains('마감') || statusBadge!.contains('종료'));
    final bool lastSeat = !closed && a != null && a.cap > 0 && a.cap - a.att == 1;

    final stackWidgets = <Widget>[];
    for (var i = 0; i < shown.length; i++) {
      stackWidgets.add(Positioned(
        left: i * 14.0,
        child: Container(
          padding: const EdgeInsets.all(1.5),
          decoration: const BoxDecoration(
              color: OomuTokens.surface, shape: BoxShape.circle),
          child: OomuAvatar(imageUrl: shown[i], name: hostName, radius: 10),
        ),
      ));
    }
    if (rest > 0) {
      stackWidgets.add(Positioned(
        left: shown.length * 14.0,
        child: Container(
          width: 23,
          height: 23,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: OomuTokens.surfaceMuted,
            shape: BoxShape.circle,
            border: Border.all(color: OomuTokens.surface, width: 1.5),
          ),
          child: Text('+$rest',
              style: const TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs11,
                  fontWeight: FontWeight.w600,
                  color: OomuTokens.textSecondary)),
        ),
      ));
    }
    final faceCount = shown.length + (rest > 0 ? 1 : 0);

    return Row(
      children: [
        if (faceCount > 0) ...[
          SizedBox(
            width: 23 + (faceCount - 1) * 14.0,
            height: 23,
            child: Stack(clipBehavior: Clip.none, children: stackWidgets),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text.rich(
            TextSpan(children: [
              if (a != null)
                TextSpan(text: lastSeat ? '${a.att}/${a.cap}명' : '${a.att}/${a.cap}명 참여'),
              if (lastSeat) ...[
                const TextSpan(text: ' · '),
                const TextSpan(
                    text: '1자리 남음',
                    // 코랄은 꼭 봐야 할 정보에만(마감 임박)
                    style: TextStyle(
                        color: OomuTokens.coral, fontWeight: FontWeight.w600)),
              ],
              if (closed) ...[
                if (a != null) const TextSpan(text: ' · '),
                TextSpan(
                    text: statusBadge!,
                    style: const TextStyle(
                        color: OomuTokens.textSecondary,
                        fontWeight: FontWeight.w600)),
              ],
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _peopleD,
          ),
        ),
      ],
    );
  }

  /// 목록 카드 맨 위 분류(회색 아이콘 + 글자)
  Widget? _buildCategoryLabel() {
    final c = (category ?? '').trim();
    if (c.isEmpty) return null;
    IconData icon = Icons.groups_outlined;
    if (RegExp(r'카페|디저트|커피|빵').hasMatch(c)) icon = Icons.local_cafe_outlined;
    if (RegExp(r'러닝|운동|산책|등산|헬스|요가').hasMatch(c)) icon = Icons.directions_run_rounded;
    if (RegExp(r'보드게임|게임|e스포츠').hasMatch(c)) icon = Icons.extension_outlined;
    if (RegExp(r'술|와인|맥주|바').hasMatch(c)) icon = Icons.wine_bar_outlined;
    if (RegExp(r'맛집|음식|식사|푸드|다이닝').hasMatch(c)) icon = Icons.restaurant_outlined;
    if (RegExp(r'음악|노래|공연|전시|문화').hasMatch(c)) icon = Icons.music_note_outlined;
    final label = MeetupSchedule.displayCategory(
        c.split(RegExp(r'\s*[&·]\s*')).first,
        startsAt: startsAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 분류 아이콘·글자를 조금 키우고 진하게 해 목록 카드에서 또렷하게(체크리스트 #84).
          Icon(icon, size: 16, color: OomuTokens.textBody),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs12,
                  fontWeight: FontWeight.w700,
                  color: OomuTokens.textBody)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (variant == OomuMeetupCardVariant.list) {
      return _buildListCard();
    }
    return _buildBlockCard();
  }

  Widget _buildBlockCard() {
    final parsed = _dateParts();
    final place = shortPlace(location);
    // 시간·거리 한 줄 + 장소는 따로 둔다: 거리(#34)도 장소도 말줄임에 가려지지 않게.
    final metaBlock = [
      parsed != null ? parsed.time : (date ?? '').trim(),
      (infoBadge ?? '').trim(),
    ].where((e) => e.isNotEmpty).join(' · ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OomuTokens.radiusCard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(OomuTokens.radiusCard),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _buildImageContent(),
                ),
              ),
              if (onFavoriteTap == null)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(
                        isFavorite
                            ? Icons.favorite
                            : Icons.favorite_border_rounded,
                        color: isFavorite ? OomuTokens.coral : Colors.white,
                        size: 19,
                      ),
                    ),
                  ),
                )
              else
                // 보이는 원은 32, 터치 영역은 44x44(#31). 원 중심은 기존 위치 그대로.
                Positioned(
                  top: 2,
                  right: 2,
                  child: Semantics(
                    button: true,
                    label: isFavorite ? '찜 해제' : '찜하기',
                    child: BouncyTap(
                      key: const ValueKey('meetup_card_heart'),
                      scaleDown: 0.82, // #48 누르는 동안 하트가 눈에 띄게 작아졌다 돌아온다
                      onTap: onFavoriteTap,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Icon(
                                isFavorite
                                    ? Icons.favorite
                                    : Icons.favorite_border_rounded,
                                color: isFavorite
                                    ? OomuTokens.coral
                                    : Colors.white,
                                size: 19,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: OomuTokens.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (parsed != null) ...[
                _buildDateTile(parsed.weekday, parsed.day),
                const SizedBox(width: OomuTokens.s12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 단어 중간 줄바꿈("하/이볼") 방지: 어절 경계로 줄을 맞춘다.
                    BalancedHeading(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _headline,
                    ),
                    if (metaBlock.isNotEmpty || _showDistanceHint) ...[
                      const SizedBox(height: 3),
                      _metaLine(metaBlock),
                    ],
                    if (place.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(place,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _metaD),
                    ],
                    const SizedBox(height: OomuTokens.s8),
                    _buildPeopleLine(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildListCard() {
    final parsed = _dateParts();
    final place = shortPlace(location);
    final whenShort = parsed != null
        // '일 13일'처럼 요일과 날짜가 붙어 읽히지 않게 '13일(일)' 순서로 쓴다(지적 4번).
        ? '${parsed.day}일(${parsed.weekday})${parsed.time.isNotEmpty ? ' ${parsed.time}' : ''}'
        : (date ?? '').trim();
    final metaList = [whenShort, (infoBadge ?? '').trim()]
        .where((e) => e.isNotEmpty)
        .join(' · ');
    final categoryLabel = _buildCategoryLabel();
    // 하트는 '참여 인원' 줄 오른쪽 빈자리에 둔다(#31). 제목·분류·시간·장소가 하트 때문에
    // 좁아지지 않아야 해서(12/14 대표님 지적: 제목 줄바꿈·장소 잘림) 위쪽 줄은 전체 폭을 쓴다.
    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
      Container(
        padding: const EdgeInsets.symmetric(vertical: OomuTokens.s16),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: OomuTokens.border, width: 1),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              child: SizedBox(
                width: 76,
                height: 76,
                child: _buildImageContent(),
              ),
            ),
            const SizedBox(width: OomuTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (categoryLabel != null) categoryLabel,
                  BalancedHeading(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _headline.copyWith(fontSize: OomuTokens.fs16),
                  ),
                  if (metaList.isNotEmpty || _showDistanceHint) ...[
                    const SizedBox(height: 3),
                    _metaLine(metaList),
                  ],
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(place,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _metaD),
                  ],
                  const SizedBox(height: OomuTokens.s8),
                  Row(
                    children: [
                      Expanded(child: _buildPeopleLine()),
                      if (onFavoriteTap != null)
                        Semantics(
                          button: true,
                          label: isFavorite ? '찜 해제' : '찜하기',
                          child: BouncyTap(
                            key: const ValueKey('meetup_card_heart'),
                            scaleDown: 0.82, // #48 누르는 동안 하트가 눈에 띄게 작아졌다 돌아온다
                            onTap: onFavoriteTap,
                            // 44x44 터치 영역을 인원 줄 안에 실제로 차지하게 둔다(장소 글자와 겹치지 않게).
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: Icon(
                                  isFavorite
                                      ? Icons.favorite
                                      : Icons.favorite_border_rounded,
                                  color: isFavorite
                                      ? OomuTokens.coral
                                      : OomuTokens.textTertiary,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }
}
