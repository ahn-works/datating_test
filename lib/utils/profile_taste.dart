import '../constants/profile_taste_options.dart';

/// 프로필 새 시안(이슈 #79)의 데이터 규칙. 화면 없이 단위 테스트로 지킨다.
/// 저장 위치: users/{uid} 문서의 새 필드(규칙·서비스 변경 없음, 대표님 승인 12/17).

/// 이름표 + 고른 항목들(미리보기 묶음 표시용).
class LabeledTags {
  const LabeledTags(this.label, this.tags);
  final String label;
  final List<String> tags;
}

/// 우무 안심 온기: 기본 36.5°C + 서약·인증 점수, 최대 50.0°C.
/// 휴대폰 인증은 문서의 isPhoneVerified 에서만 읽는다(스스로 적은 값은 믿지 않는다).
class TrustPledges {
  const TrustPledges({
    this.gps = false,
    this.phone = false,
    this.noShow = false,
    this.transparentSplit = false,
    this.cleanManner = false,
  });

  final bool gps;
  final bool phone;
  final bool noShow;
  final bool transparentSplit;
  final bool cleanManner;

  double get warmth {
    var t = ProfileTasteOptions.baseWarmth;
    if (gps) t += ProfileTasteOptions.gpsPoints;
    if (phone) t += ProfileTasteOptions.phonePoints;
    if (noShow) t += ProfileTasteOptions.noShowPoints;
    if (transparentSplit) t += ProfileTasteOptions.transparentSplitPoints;
    if (cleanManner) t += ProfileTasteOptions.cleanMannerPoints;
    return t > ProfileTasteOptions.maxWarmth ? ProfileTasteOptions.maxWarmth : t;
  }

  String get warmthText => warmth.toStringAsFixed(1);

  bool get isFull => warmth >= ProfileTasteOptions.maxWarmth;

  int get onCount => [gps, phone, noShow, transparentSplit, cleanManner]
      .where((v) => v)
      .length;

  /// 게이지 채움(0~100). 36.5 → 0, 50.0 → 100.
  int get gaugePercent {
    const span = ProfileTasteOptions.maxWarmth - ProfileTasteOptions.baseWarmth;
    return (((warmth - ProfileTasteOptions.baseWarmth) / span) * 100)
        .round()
        .clamp(0, 100);
  }

  TrustPledges copyWith({
    bool? gps,
    bool? phone,
    bool? noShow,
    bool? transparentSplit,
    bool? cleanManner,
  }) =>
      TrustPledges(
        gps: gps ?? this.gps,
        phone: phone ?? this.phone,
        noShow: noShow ?? this.noShow,
        transparentSplit: transparentSplit ?? this.transparentSplit,
        cleanManner: cleanManner ?? this.cleanManner,
      );
}

class ProfileTaste {
  const ProfileTaste({
    this.outfitStyles = const [],
    this.preferredDays = const [],
    this.preferredTimeSlots = const [],
    this.blitzStyle = '',
    this.contactTempo = '',
    this.groupAndSplit = const [],
    this.alcoholCapacity = '',
    this.alcoholTypes = const [],
    this.barAtmospheres = const [],
    this.spiceLevel = 0,
    this.foodDishesByFaction = const {},
    this.workoutVenues = const [],
    this.leisureTagsByPillar = const {},
    this.friendPreferences = const [],
    this.trust = const TrustPledges(),
  });

  final List<String> outfitStyles;
  final List<String> preferredDays;
  final List<String> preferredTimeSlots;
  final String blitzStyle;
  final String contactTempo;
  final List<String> groupAndSplit;
  final String alcoholCapacity;
  final List<String> alcoholTypes;
  final List<String> barAtmospheres;

  /// 0 = 미설정, 1~5 = 매운맛 단계
  final int spiceLevel;
  final Map<String, List<String>> foodDishesByFaction;
  final List<String> workoutVenues;
  final Map<String, List<String>> leisureTagsByPillar;
  final List<String> friendPreferences;
  final TrustPledges trust;

  /// 바꾼 칸만 새로 만든다(설정 화면에서 한 칸씩 바꿀 때 쓴다).
  ProfileTaste copyWith({
    List<String>? outfitStyles,
    List<String>? preferredDays,
    List<String>? preferredTimeSlots,
    String? blitzStyle,
    String? contactTempo,
    List<String>? groupAndSplit,
    String? alcoholCapacity,
    List<String>? alcoholTypes,
    List<String>? barAtmospheres,
    int? spiceLevel,
    Map<String, List<String>>? foodDishesByFaction,
    List<String>? workoutVenues,
    Map<String, List<String>>? leisureTagsByPillar,
    List<String>? friendPreferences,
    TrustPledges? trust,
  }) =>
      ProfileTaste(
        outfitStyles: outfitStyles ?? this.outfitStyles,
        preferredDays: preferredDays ?? this.preferredDays,
        preferredTimeSlots: preferredTimeSlots ?? this.preferredTimeSlots,
        blitzStyle: blitzStyle ?? this.blitzStyle,
        contactTempo: contactTempo ?? this.contactTempo,
        groupAndSplit: groupAndSplit ?? this.groupAndSplit,
        alcoholCapacity: alcoholCapacity ?? this.alcoholCapacity,
        alcoholTypes: alcoholTypes ?? this.alcoholTypes,
        barAtmospheres: barAtmospheres ?? this.barAtmospheres,
        spiceLevel: spiceLevel ?? this.spiceLevel,
        foodDishesByFaction: foodDishesByFaction ?? this.foodDishesByFaction,
        workoutVenues: workoutVenues ?? this.workoutVenues,
        leisureTagsByPillar: leisureTagsByPillar ?? this.leisureTagsByPillar,
        friendPreferences: friendPreferences ?? this.friendPreferences,
        trust: trust ?? this.trust,
      );

  /// users 문서(Map)에서 읽는다. 없거나 타입이 틀려도 빈 값으로 안전하게.
  factory ProfileTaste.fromUserDoc(Map<String, dynamic>? doc) {
    final d = doc ?? const <String, dynamic>{};
    final pledgesRaw = d['trustPledges'];
    final pledges =
        pledgesRaw is Map ? Map<String, dynamic>.from(pledgesRaw) : const <String, dynamic>{};
    return ProfileTaste(
      outfitStyles: _strList(d['outfitStyles']),
      preferredDays: _strList(d['preferredDays']),
      preferredTimeSlots: _strList(d['preferredTimeSlots']),
      blitzStyle: _str(d['blitzStyle']),
      contactTempo: _str(d['contactTempo']),
      groupAndSplit: _strList(d['groupAndSplit']),
      alcoholCapacity: _str(d['alcoholCapacity']),
      alcoholTypes: _strList(d['alcoholTypes']),
      barAtmospheres: _strList(d['barAtmospheres']),
      spiceLevel: _spice(d['spiceLevel']),
      foodDishesByFaction: _grouped(
          d['foodDishesByFaction'], ProfileTasteOptions.foodFactions),
      workoutVenues: _strList(d['workoutVenues']),
      leisureTagsByPillar: _grouped(
          d['leisureTagsByPillar'], ProfileTasteOptions.leisurePillars),
      friendPreferences: _strList(d['friendPreferences']),
      trust: TrustPledges(
        // 동네 인증은 서버가 적는 gpsVerifiedAt 만 믿는다(스스로 적은 값은 무시, #82).
        gps: d['gpsVerifiedAt'] != null && d['gpsVerifiedAt'] != false,
        // 휴대폰 인증만은 실제 인증 결과(isPhoneVerified)에서 읽는다.
        phone: d['isPhoneVerified'] == true,
        noShow: pledges['noShowPledge'] == true,
        transparentSplit: pledges['transparentSplit'] == true,
        cleanManner: pledges['cleanManner'] == true,
      ),
    );
  }

  /// users 문서에 merge 로 쓸 새 필드만. 온도·전화·이메일·권한은 절대 담지 않는다.
  /// 동네 인증(gpsVerifiedAt)·대략 위치(geoCell)도 서버만 쓰므로 담지 않는다.
  Map<String, dynamic> toMap() => {
        'outfitStyles': outfitStyles,
        'preferredDays': preferredDays,
        'preferredTimeSlots': preferredTimeSlots,
        'blitzStyle': blitzStyle,
        'contactTempo': contactTempo,
        'groupAndSplit': groupAndSplit,
        'alcoholCapacity': alcoholCapacity,
        'alcoholTypes': alcoholTypes,
        'barAtmospheres': barAtmospheres,
        'spiceLevel': spiceLevel,
        'foodDishesByFaction': foodDishesByFaction,
        'workoutVenues': workoutVenues,
        'leisureTagsByPillar': leisureTagsByPillar,
        'friendPreferences': friendPreferences,
        'trustPledges': {
          'noShowPledge': trust.noShow,
          'transparentSplit': trust.transparentSplit,
          'cleanManner': trust.cleanManner,
        },
      };

  /// 서약·인증을 뺀 취향 항목이 하나라도 있나.
  bool get hasAnyTaste =>
      outfitStyles.isNotEmpty ||
      preferredDays.isNotEmpty ||
      preferredTimeSlots.isNotEmpty ||
      blitzStyle.isNotEmpty ||
      contactTempo.isNotEmpty ||
      groupAndSplit.isNotEmpty ||
      alcoholCapacity.isNotEmpty ||
      alcoholTypes.isNotEmpty ||
      barAtmospheres.isNotEmpty ||
      spiceLevel > 0 ||
      foodDishCount > 0 ||
      workoutVenues.isNotEmpty ||
      leisureCount > 0 ||
      friendPreferences.isNotEmpty;

  int get foodDishCount =>
      foodDishesByFaction.values.fold(0, (n, l) => n + l.length);

  int get leisureCount =>
      leisureTagsByPillar.values.fold(0, (n, l) => n + l.length);

  /// 파벌 순서대로, 고른 것만.
  List<LabeledTags> get foodEntries => [
        for (final f in ProfileTasteOptions.foodFactions)
          if ((foodDishesByFaction[f.id] ?? const []).isNotEmpty)
            LabeledTags(f.label, foodDishesByFaction[f.id]!),
      ];

  /// 영화·맛집·여행·게임 순서대로, 고른 것만.
  List<LabeledTags> get leisureEntries => [
        for (final p in ProfileTasteOptions.leisurePillars)
          if ((leisureTagsByPillar[p.id] ?? const []).isNotEmpty)
            LabeledTags(p.label, leisureTagsByPillar[p.id]!),
      ];

  /// 시안의 완성도 계산식(0~100).
  int get completeness {
    var score = 35;
    if (trust.isFull) score += 15;
    if (outfitStyles.isNotEmpty) score += 10;
    if (preferredDays.isNotEmpty) score += 10;
    if (alcoholTypes.isNotEmpty) score += 10;
    if (foodDishCount > 0) score += 10;
    if (leisureCount > 0) score += 10;
    return score > 100 ? 100 : score;
  }

  static String _str(dynamic v) => v is String ? v.trim() : '';

  static List<String> _strList(dynamic v) {
    if (v is! List) return const [];
    return [
      for (final e in v)
        if (e is String && e.trim().isNotEmpty) e.trim(),
    ];
  }

  static int _spice(dynamic v) {
    if (v is! num) return 0;
    final n = v.toInt();
    return (n >= 1 && n <= 5) ? n : 0;
  }

  /// {묶음id: [항목…]} 에서 알려진 묶음만, 마스터 순서대로, 빈 목록은 버린다.
  static Map<String, List<String>> _grouped(dynamic v, List<TasteGroup> masters) {
    if (v is! Map) return const {};
    final out = <String, List<String>>{};
    for (final g in masters) {
      final list = _strList(v[g.id]);
      if (list.isNotEmpty) out[g.id] = list;
    }
    return out;
  }
}

/// 목록에서 항목을 켜고 끈다. 이미 있으면 빼고, 없으면 추가하되 [max] 를 넘으면 null(거절).
List<String>? toggleLimited(List<String> current, String item, {required int max}) {
  if (current.contains(item)) {
    return [
      for (final e in current)
        if (e != item) e,
    ];
  }
  if (current.length >= max) return null;
  return [...current, item];
}

/// 목록에서 항목을 켜고 끈다. [max] 를 넘으면 가장 먼저 고른 것이 빠진다(FIFO).
List<String> toggleFifo(List<String> current, String item, {required int max}) {
  if (current.contains(item)) {
    return [
      for (final e in current)
        if (e != item) e,
    ];
  }
  final next = [...current, item];
  while (next.length > max) {
    next.removeAt(0);
  }
  return next;
}

/// 직접 추가한 태그를 다듬는다. 비었거나 중복이거나 너무 길면 null.
String? normalizeCustomTag(String raw, List<String> existing) {
  final v = raw.trim();
  if (v.isEmpty) return null;
  if (v.length > ProfileTasteOptions.maxCustomTagLength) return null;
  if (existing.contains(v)) return null;
  return v;
}

/// 예전에 저장된 태그 앞의 이모지·기호를 지우고 글자부터 보여준다.
/// (예: '☕ 카페투어' → '카페투어'). 지우고 나면 비면 원래 글을 그대로 둔다.
String displayTag(String raw) {
  final v = raw.trim();
  final cleaned = v.replaceFirst(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), '');
  return cleaned.isEmpty ? v : cleaned;
}
