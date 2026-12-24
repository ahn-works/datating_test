import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../constants/profile_taste_options.dart';
import '../ui/oomu_button.dart';
import '../ui/oomu_tokens.dart';
import '../utils/crowd_tags.dart';
import '../utils/global_data.dart';
import '../utils/gps_verify.dart';
import '../utils/location_helper.dart';
import '../utils/app_image.dart';
import '../utils/profile_presence.dart';
import '../utils/profile_taste.dart';
import '../widgets/keep_all_text.dart';
import 'oomu_home_screen.dart';

/// 프로필 설정 새 시안(5단계) — 이슈 #79.
/// 원본: docs/design_references/profile_taste_v1/HANDOFF.md §2.1
///
/// - 1화면 1주제, 위쪽 '건너뛰기'는 항상 보인다(그 단계에서 고른 것은 저장하지 않고 다음으로).
/// - '다음'을 누를 때마다 바뀐 게 있으면 users/{uid} 에 새 필드만 저장한다(보호구역 밖, 화면에서 직접).
/// - 사진 업로드는 건드리지 않는다(기능 고정). 가입 때 올린 사진을 그대로 쓴다.
class ProfileTasteSetupScreen extends StatefulWidget {
  const ProfileTasteSetupScreen({
    super.key,
    this.initialTaste = const ProfileTaste(),
    this.initialBio = '',
    this.location = '',
    this.phoneVerified = false,
    this.photoUrl = '',
    this.onboarding = false,
    this.gpsResolver,
    this.saveWriter,
    this.initialPresence = const ProfilePresence(),
    this.positionResolver,
    this.crowdTagSubmitter,
    this.crowdTagLoader,
    this.gpsVerifier,
  });

  final ProfileTaste initialTaste;
  final String initialBio;

  /// 프로필에 저장된 동네(예: '서울 성동구 성수동'). GPS 로 확인한 동과 맞춰 본다.
  final String location;
  final bool phoneVerified;
  final String photoUrl;

  /// 가입 직후에 열렸으면 끝나고 홈으로, 아니면 이전 화면으로 돌아간다.
  final bool onboarding;

  /// 테스트용: 현재 위치의 동 이름을 돌려주는 함수(기본은 [LocationHelper]).
  final Future<String?> Function()? gpsResolver;

  /// 테스트용: 저장 함수(기본은 users/{uid} 에 필드 단위로 덮어쓰기).
  final Future<void> Function(Map<String, dynamic> data)? saveWriter;

  /// 지금 저장돼 있는 '오늘 번개 가능'·대략 위치(#80).
  final ProfilePresence initialPresence;

  /// 테스트용: 현재 좌표(위도, 경도). 못 얻으면 null. 기본은 기기 위치(낮은 정확도).
  final Future<(double, double)?> Function()? positionResolver;

  /// 테스트용: 직접 추가한 태그를 서버로 보내는 함수(기본은 서버 API). 실패해도 화면은 계속된다.
  final Future<bool> Function(String tag, String pillar)? crowdTagSubmitter;

  /// 테스트용: 다른 분들이 추천한 태그를 가져오는 함수(기본은 서버 API). 실패하면 빈 목록.
  final Future<List<String>> Function(String pillar)? crowdTagLoader;

  /// 테스트용: 현재 좌표를 서버에 보내 동네 인증을 받는 함수(기본은 서버 API). 인증 여부는 서버가 정한다.
  final Future<GpsVerifyResult> Function(double lat, double lng)? gpsVerifier;

  @override
  State<ProfileTasteSetupScreen> createState() =>
      _ProfileTasteSetupScreenState();
}

class _ProfileTasteSetupScreenState extends State<ProfileTasteSetupScreen> {
  static const int _lastStep = 5;
  static const List<String> _titles = [
    '동네 인증 & 우무 안심 온기',
    '기본 소개 & 평소 옷스타일',
    '만남 리듬 & 약속 텐션',
    '술취향 & 식성·맵기',
    '활동 공간 & 놀거리 & 이상형',
  ];
  static const List<String> _subtitles = [
    '직장·학교 인증 없이 동네와 약속만으로 시작해요.',
    '한 줄 인사말과 평소 입는 스타일을 알려 주세요.',
    '언제, 어떤 템포로 만나는 걸 좋아하세요?',
    '술자리와 식사 취향을 골라 주세요.',
    '함께하고 싶은 활동과 바라는 친구 스타일이에요.',
  ];

  int _step = 1;
  late ProfileTaste _taste;
  late ProfileTaste _savedTaste;
  late ProfileTaste _stepTaste;
  late String _stepBio;
  late String _lastPayload;
  late ProfilePresence _presence;
  late ProfilePresence _savedPresence;
  late bool _blitzOn;
  late bool _stepBlitz;
  (double, double)? _geo;
  late final TextEditingController _bioController;
  final TextEditingController _customOutfitController = TextEditingController();
  final TextEditingController _customTagController = TextEditingController();
  final TextEditingController _leisureQueryController = TextEditingController();

  bool _saving = false;
  final Map<String, List<String>> _crowd = {};
  final Set<String> _crowdAsked = {};
  bool _gpsBusy = false;
  bool _showCustomOutfit = false;
  int _presetIndex = 0;
  String _activeFaction = '';
  String _activeWorkout = ProfileTasteOptions.workoutTabs.first.id;
  String _activePillar = ProfileTasteOptions.leisurePillars.first.id;

  @override
  void initState() {
    super.initState();
    _taste = widget.initialTaste.copyWith(
        trust: widget.initialTaste.trust.copyWith(phone: widget.phoneVerified));
    _savedTaste = _taste;
    _presence = widget.initialPresence;
    _savedPresence = _presence;
    _blitzOn = _presence.blitzOn(DateTime.now());
    _stepBlitz = _blitzOn;
    _bioController = TextEditingController(text: widget.initialBio.trim());
    _stepTaste = _taste;
    _stepBio = _bioController.text;
    _lastPayload = jsonEncode(_payload());
  }

  @override
  void dispose() {
    _bioController.dispose();
    _customOutfitController.dispose();
    _customTagController.dispose();
    _leisureQueryController.dispose();
    super.dispose();
  }

  // ── 저장 ─────────────────────────────────────────────

  Map<String, dynamic> _payload() => {
        ..._taste.toMap(),
        'bio': _bioController.text.trim(),
        ...ProfilePresence.blitzPayload(_blitzOn, DateTime.now()),
      };

  bool get _dirty => jsonEncode(_payload()) != _lastPayload;

  static Future<void> _defaultSave(Map<String, dynamic> data) async {
    final uid = globalData.activeUserId.trim();
    if (Firebase.apps.isEmpty || uid.isEmpty || uid == 'guest') {
      throw StateError('로그인이 필요해요.');
    }
    // 묶음 필드(음식·놀거리)는 지운 항목이 남지 않게 필드 단위로 통째로 덮어쓴다.
    await FirebaseFirestore.instance.collection('users').doc(uid).set(
      {...data, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(mergeFields: [...data.keys, 'updatedAt']),
    );
  }

  /// 바뀐 게 있으면 저장. 성공(또는 저장할 게 없음)이면 true.
  Future<bool> _saveIfDirty() async {
    if (!_dirty) return true;
    final data = _payload();
    setState(() => _saving = true);
    try {
      await (widget.saveWriter ?? _defaultSave)(data);
    } catch (e) {
      debugPrint('프로필 취향 저장 실패: $e');
      if (!mounted) return false;
      setState(() => _saving = false);
      _toast('저장하지 못했어요. 잠시 후 다시 해주세요.');
      return false;
    }
    if (!mounted) return true;
    _lastPayload = jsonEncode(data);
    _submitNewCustomTags(before: _savedTaste, after: _taste);
    _savedTaste = _taste;
    _savedPresence = ProfilePresence(
      blitzTodayDate: data['blitzTodayDate'] as String,
      geoLat: _presence.geoLat,
      geoLng: _presence.geoLng,
    );
    final bio = data['bio'] as String;
    if (globalData.userBio.value != bio) globalData.userBio.value = bio;
    setState(() => _saving = false);
    return true;
  }

  // ── 직접 추가 태그 모으기 (#81) ─────────────────────────

  /// 이번 저장으로 새로 생긴 '직접 추가' 태그(기본 목록에 없는 것)만 서버에 알린다.
  /// 서버가 실패해도 내 프로필 저장은 이미 끝났으므로 조용히 로그만 남긴다.
  void _submitNewCustomTags(
      {required ProfileTaste before, required ProfileTaste after}) {
    final submit = widget.crowdTagSubmitter ?? submitCrowdTag;
    for (final pillar in ProfileTasteOptions.leisurePillars) {
      final now = after.leisureTagsByPillar[pillar.id] ?? const <String>[];
      final old = before.leisureTagsByPillar[pillar.id] ?? const <String>[];
      for (final tag in now) {
        if (pillar.items.contains(tag) || old.contains(tag)) continue;
        () async {
          try {
            await submit(tag, pillar.id);
          } catch (e) {
            debugPrint('추천 태그 보내기 실패: $e');
          }
        }();
      }
    }
  }

  Future<void> _ensureCrowd(String pillarId) async {
    if (!_crowdAsked.add(pillarId)) return;
    List<String> tags = const [];
    try {
      tags = await (widget.crowdTagLoader ?? fetchCrowdTags)(pillarId);
    } catch (e) {
      debugPrint('추천 태그 불러오기 실패: $e');
    }
    if (!mounted || tags.isEmpty) return;
    setState(() => _crowd[pillarId] = tags);
  }

  // ── 이동 ─────────────────────────────────────────────

  void _enterStep(int n) {
    setState(() {
      _step = n;
      _stepTaste = _taste;
      _stepBio = _bioController.text;
      _stepBlitz = _blitzOn;
    });
    if (n == _lastStep) _ensureCrowd(_activePillar);
  }

  Future<void> _onNext() async {
    if (_saving) return;
    if (!await _saveIfDirty()) return;
    if (!mounted) return;
    if (_step >= _lastStep) {
      _finish();
    } else {
      _enterStep(_step + 1);
    }
  }

  void _onSkip() {
    if (_saving) return;
    // 이 단계에서 고른 건 저장하지 않고 되돌린 뒤 넘어간다.
    setState(() {
      // 동네 인증은 서버가 이미 기록한 사실이라 건너뛰어도 되돌리지 않는다.
      _taste = _stepTaste.copyWith(
          trust: _stepTaste.trust.copyWith(gps: _taste.trust.gps));
      _bioController.text = _stepBio;
      _blitzOn = _stepBlitz;
    });
    if (_step >= _lastStep) {
      _finish();
    } else {
      _enterStep(_step + 1);
    }
  }

  void _onBack() {
    if (_saving) return;
    if (_step > 1) {
      _enterStep(_step - 1);
    } else {
      _finish();
    }
  }

  void _finish() {
    if (widget.onboarding) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const OOMUHomeScreen()),
        (_) => false,
      );
    } else {
      Navigator.of(context).pop(ProfileSetupResult(
        taste: _savedTaste.copyWith(
            trust: _savedTaste.trust.copyWith(gps: _taste.trust.gps)),
        // 대략 위치는 서버가 기록한 값(방금 인증했다면 그 값)을 돌려준다.
        presence: ProfilePresence(
          blitzTodayDate: _savedPresence.blitzTodayDate,
          geoLat: _geo?.$1 ?? _savedPresence.geoLat,
          geoLng: _geo?.$2 ?? _savedPresence.geoLng,
        ),
      ));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _update(ProfileTaste t) => setState(() => _taste = t);

  // ── 1단계: 동네 GPS ──────────────────────────────────

  static Future<(double, double)?> _defaultPosition() async {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 5),
      ),
    ).timeout(const Duration(seconds: 6));
    return (p.latitude, p.longitude);
  }

  Future<void> _verifyGps() async {
    if (_gpsBusy) return;
    final saved = widget.location.trim();
    if (saved.isEmpty) {
      _toast('먼저 프로필에서 동네를 설정해 주세요.');
      return;
    }
    setState(() => _gpsBusy = true);
    String? dong;
    try {
      dong = await (widget.gpsResolver ?? LocationHelper.getCurrentDongName)();
    } catch (e) {
      debugPrint('동네 GPS 확인 실패: $e');
    }
    if (!mounted) return;
    setState(() => _gpsBusy = false);
    final now = (dong ?? '').trim();
    if (now.isEmpty) {
      _toast('현재 위치를 확인하지 못했어요. 위치 권한을 켜고 다시 해주세요.');
      return;
    }
    if (saved.contains(now)) {
      // 같은 동이면 현재 좌표를 서버에 보내 확인받는다. 인증 시각·대략 위치는 서버가 기록한다(#82).
      (double, double)? pos;
      try {
        pos = await (widget.positionResolver ?? _defaultPosition)();
      } catch (e) {
        debugPrint('현재 좌표 확인 실패: $e');
      }
      if (!mounted) return;
      if (pos == null) {
        _toast('현재 위치를 확인하지 못했어요. 위치 권한을 켜고 다시 해주세요.');
        return;
      }
      setState(() => _gpsBusy = true);
      final result =
          await (widget.gpsVerifier ?? verifyGpsOnServer)(pos.$1, pos.$2);
      if (!mounted) return;
      setState(() => _gpsBusy = false);
      if (result.status != GpsVerifyStatus.ok) {
        _toast(result.message);
        return;
      }
      setState(() {
        _taste = _taste.copyWith(trust: _taste.trust.copyWith(gps: true));
        if (result.geoLat != null && result.geoLng != null) {
          _geo = (result.geoLat!, result.geoLng!);
        }
      });
      _toast('동네 인증을 마쳤어요.');
    } else {
      _toast('지금 위치($now)가 설정한 동네($saved)와 달라요.');
    }
  }

  void _togglePledge(String key) {
    final t = _taste.trust;
    final next = switch (key) {
      'noShow' => t.copyWith(noShow: !t.noShow),
      'split' => t.copyWith(transparentSplit: !t.transparentSplit),
      _ => t.copyWith(cleanManner: !t.cleanManner),
    };
    _update(_taste.copyWith(trust: next));
  }

  // ── 목록 편집 도우미 ─────────────────────────────────

  List<String> _toggle(List<String> list, String item) => list.contains(item)
      ? [
          for (final e in list)
            if (e != item) e
        ]
      : [...list, item];

  void _setDays(List<String> days) {
    final sorted = [...days]..sort((a, b) =>
        ProfileTasteOptions.weekDays
            .indexOf(a)
            .compareTo(ProfileTasteOptions.weekDays.indexOf(b)));
    _update(_taste.copyWith(preferredDays: sorted));
  }

  void _toggleOutfit(String item) {
    final next = toggleLimited(_taste.outfitStyles, item,
        max: ProfileTasteOptions.maxOutfits);
    if (next == null) {
      _toast('옷스타일은 최대 ${ProfileTasteOptions.maxOutfits}개까지 고를 수 있어요.');
      return;
    }
    _update(_taste.copyWith(outfitStyles: next));
  }

  String _customTagError(String raw, List<String> existing) {
    final v = raw.trim();
    if (v.isEmpty) return '태그를 입력해 주세요.';
    if (v.length > ProfileTasteOptions.maxCustomTagLength) {
      return '태그는 ${ProfileTasteOptions.maxCustomTagLength}자까지 쓸 수 있어요.';
    }
    return '이미 있는 태그예요.';
  }

  void _addCustomOutfit() {
    final raw = _customOutfitController.text;
    final v = normalizeCustomTag(raw, [
      ...ProfileTasteOptions.outfitStyles,
      ..._taste.outfitStyles,
    ]);
    if (v == null) {
      _toast(_customTagError(raw, [
        ...ProfileTasteOptions.outfitStyles,
        ..._taste.outfitStyles,
      ]));
      return;
    }
    final next = toggleLimited(_taste.outfitStyles, v,
        max: ProfileTasteOptions.maxOutfits);
    if (next == null) {
      _toast('옷스타일은 최대 ${ProfileTasteOptions.maxOutfits}개까지 고를 수 있어요.');
      return;
    }
    _customOutfitController.clear();
    _update(_taste.copyWith(outfitStyles: next));
  }

  Map<String, List<String>> _withGroup(
      Map<String, List<String>> map, String id, List<String> items) {
    final out = {...map};
    if (items.isEmpty) {
      out.remove(id);
    } else {
      out[id] = items;
    }
    return out;
  }

  void _addCustomLeisure() {
    final pillar = ProfileTasteOptions.leisurePillars
        .firstWhere((p) => p.id == _activePillar);
    final selected = _taste.leisureTagsByPillar[_activePillar] ?? const [];
    final existing = [...pillar.items, ...selected];
    final raw = _customTagController.text;
    final v = normalizeCustomTag(raw, existing);
    if (v == null) {
      _toast(_customTagError(raw, existing));
      return;
    }
    _customTagController.clear();
    _update(_taste.copyWith(
        leisureTagsByPillar: _withGroup(
            _taste.leisureTagsByPillar, _activePillar, [...selected, v])));
  }

  // ── 화면 ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: OomuTokens.surface,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _topBar(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                      OomuTokens.s20, OomuTokens.s16, OomuTokens.s20, OomuTokens.s24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_titles[_step - 1],
                          style: const TextStyle(
                              fontSize: OomuTokens.fs20,
                              fontWeight: OomuTokens.w700,
                              color: OomuTokens.textPrimary,
                              height: 1.3)),
                      const SizedBox(height: OomuTokens.s8),
                      KeepAllText(_subtitles[_step - 1],
                          style: const TextStyle(
                              fontSize: OomuTokens.fs14,
                              color: OomuTokens.textSecondary,
                              height: 1.5)),
                      const SizedBox(height: OomuTokens.s24),
                      _stepBody(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // 토스트가 버튼을 가리지 않도록 바텀바는 Scaffold 의 하단 영역에 둔다.
        bottomNavigationBar: SafeArea(child: _bottomBar()),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          OomuTokens.s8, OomuTokens.s8, OomuTokens.s12, 0),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  tooltip: '뒤로가기',
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 20, color: OomuTokens.textPrimary),
                  onPressed: _onBack,
                ),
              ),
              Expanded(
                child: Center(
                  child: Text('$_step / $_lastStep',
                      style: const TextStyle(
                          fontSize: OomuTokens.fs13,
                          fontWeight: OomuTokens.w600,
                          color: OomuTokens.textSecondary)),
                ),
              ),
              TextButton(
                onPressed: _saving ? null : _onSkip,
                style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s8)),
                child: const Text('건너뛰기',
                    style: TextStyle(
                        fontSize: OomuTokens.fs14,
                        fontWeight: OomuTokens.w600,
                        color: OomuTokens.textSecondary)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: OomuTokens.s12),
            child: Row(
              children: [
                for (var i = 1; i <= _lastStep; i++) ...[
                  if (i > 1) const SizedBox(width: OomuTokens.s4),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= _step
                            ? OomuTokens.textPrimary
                            : OomuTokens.border,
                        borderRadius: BorderRadius.circular(OomuTokens.rPill),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          OomuTokens.s20, OomuTokens.s8, OomuTokens.s20, OomuTokens.s12),
      child: OomuButton(
        label: _step >= _lastStep ? '완료' : '다음',
        isLoading: _saving,
        onPressed: _saving ? null : _onNext,
      ),
    );
  }

  Widget _stepBody() => switch (_step) {
        1 => _step1(),
        2 => _step2(),
        3 => _step3(),
        4 => _step4(),
        _ => _step5(),
      };

  // ── 공용 조각 ────────────────────────────────────────

  Widget _label(String text, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: OomuTokens.s8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: OomuTokens.s8,
          children: [
            Text(text,
                style: const TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.textPrimary)),
            if (hint != null)
              Text(hint,
                  style: const TextStyle(
                      fontSize: OomuTokens.fs12, color: OomuTokens.textMuted)),
          ],
        ),
      );

  Widget _chips(List<String> items, bool Function(String) isOn,
      void Function(String) onTap) {
    return Wrap(
      spacing: OomuTokens.s8,
      children: [
        for (final e in items)
          _PickChip(label: e, selected: isOn(e), onTap: () => onTap(e)),
      ],
    );
  }

  Widget _gap([double h = OomuTokens.s24]) => SizedBox(height: h);

  // ── 1단계 ────────────────────────────────────────────

  Widget _step1() {
    final t = _taste.trust;
    final full = t.isFull;
    final accent = full ? OomuTokens.verified : OomuTokens.coralText;
    final place =
        widget.location.trim().isEmpty ? '동네 미설정' : widget.location.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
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
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: OomuTokens.s8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.device_thermostat_rounded,
                              size: 18, color: accent),
                          const SizedBox(width: OomuTokens.s4),
                          const Text('우무 온기',
                              style: TextStyle(
                                  fontSize: OomuTokens.fs14,
                                  fontWeight: OomuTokens.w700,
                                  color: OomuTokens.textPrimary)),
                        ],
                      ),
                      Text('${t.warmthText}°C',
                          style: TextStyle(
                              fontSize: OomuTokens.fs20,
                              fontWeight: OomuTokens.w700,
                              color: accent)),
                    ],
                  ),
                  if (full)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                      decoration: BoxDecoration(
                          color: OomuTokens.successBg,
                          borderRadius: BorderRadius.circular(OomuTokens.r6)),
                      child: const Text('안심 기본온기 달성',
                          style: TextStyle(
                              fontSize: OomuTokens.fs11,
                              fontWeight: OomuTokens.w700,
                              color: OomuTokens.verified)),
                    ),
                ],
              ),
              const SizedBox(height: OomuTokens.s12),
              ClipRRect(
                borderRadius: BorderRadius.circular(OomuTokens.rPill),
                child: LinearProgressIndicator(
                  value: t.gaugePercent / 100,
                  minHeight: 4,
                  backgroundColor: OomuTokens.border,
                  valueColor: AlwaysStoppedAnimation<Color>(
                      full ? OomuTokens.verified : OomuTokens.coral),
                ),
              ),
              const SizedBox(height: OomuTokens.s8),
              const Text('기본 36.5°C 에서 시작해, 인증과 서약마다 올라가요. 최대 50.0°C',
                  style: TextStyle(
                      fontSize: OomuTokens.fs12,
                      color: OomuTokens.textSecondary,
                      height: 1.5)),
            ],
          ),
        ),
        _gap(OomuTokens.s16),
        _pledgeRow(
          title: '동네 GPS 인증',
          desc: '$place · +${ProfileTasteOptions.gpsPoints}°C',
          on: t.gps,
          trailing: t.gps
              ? const _DoneMark(label: '인증 완료')
              : _ActionPill(
                  label: _gpsBusy ? '확인 중' : '현재 위치로 인증',
                  onTap: _gpsBusy ? null : _verifyGps,
                ),
        ),
        const Padding(
          padding: EdgeInsets.only(
              left: OomuTokens.s4, right: OomuTokens.s4, bottom: OomuTokens.s12),
          child: Text(
            '인증하면 대략적인 위치(약 1km 격자)만 저장돼요. 다른 친구에게는 거리로만 보여요.',
            style: TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.textSecondary,
                height: 1.5),
          ),
        ),
        _pledgeRow(
          title: '휴대폰 본인 인증',
          desc: '가입할 때 인증한 번호로 반영돼요 · +${ProfileTasteOptions.phonePoints}°C',
          on: t.phone,
          trailing: _DoneMark(label: t.phone ? '인증 완료' : '인증 전', on: t.phone),
        ),
        _pledgeRow(
          title: '노쇼 ZERO 약속 서약',
          desc: '당일 3시간 전 무단 취소 방지 원칙에 동의해요 · +${ProfileTasteOptions.noShowPoints}°C',
          on: t.noShow,
          onTap: () => _togglePledge('noShow'),
        ),
        _pledgeRow(
          title: '금액·정산 투명 서약',
          desc: '1/N 정산과 사전 비용 안내 원칙에 동의해요 · +${ProfileTasteOptions.transparentSplitPoints}°C',
          on: t.transparentSplit,
          onTap: () => _togglePledge('split'),
        ),
        _pledgeRow(
          title: '클린 매너 가이드 동의',
          desc: '불쾌한 언행·영업 행위 제로 서약 · +${ProfileTasteOptions.cleanMannerPoints}°C',
          on: t.cleanManner,
          onTap: () => _togglePledge('clean'),
        ),
      ],
    );
  }

  Widget _pledgeRow({
    required String title,
    required String desc,
    required bool on,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: OomuTokens.s8),
      child: Semantics(
        button: onTap != null,
        selected: on,
        label: title,
        child: InkWell(
          borderRadius: BorderRadius.circular(OomuTokens.r12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.all(OomuTokens.s12),
            decoration: BoxDecoration(
              color: on ? OomuTokens.successBg : OomuTokens.surfaceMuted,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
            ),
            child: Row(
              children: [
                Icon(
                  on ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                  size: 20,
                  color: on ? OomuTokens.verified : OomuTokens.textMuted,
                ),
                const SizedBox(width: OomuTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: OomuTokens.fs14,
                              fontWeight: OomuTokens.w600,
                              color: OomuTokens.textPrimary)),
                      const SizedBox(height: OomuTokens.s4),
                      Text(desc,
                          style: const TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary,
                              height: 1.4)),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: OomuTokens.s8),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── 2단계 ────────────────────────────────────────────

  Widget _step2() {
    final photo = widget.photoUrl.trim();
    final extras = [
      for (final e in _taste.outfitStyles)
        if (!ProfileTasteOptions.outfitStyles.contains(e)) e
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (photo.isNotEmpty) ...[
          Row(
            children: [
              ClipOval(
                child: SizedBox(
                    width: 48,
                    height: 48,
                    child: appNetImage(photo, fit: BoxFit.cover)),
              ),
              const SizedBox(width: OomuTokens.s12),
              const Expanded(
                child: Text('가입할 때 올린 사진을 그대로 쓰고 있어요.',
                    style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        color: OomuTokens.textSecondary,
                        height: 1.5)),
              ),
            ],
          ),
          _gap(),
        ],
        Row(
          children: [
            const Expanded(
              child: Text('한 줄 인사말',
                  style: TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.textPrimary)),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              onPressed: () {
                final p = ProfileTasteOptions.bioPresets[
                    _presetIndex % ProfileTasteOptions.bioPresets.length];
                _presetIndex++;
                setState(() => _bioController.text = p);
              },
              child: const Text('문구 추천',
                  style: TextStyle(
                      fontSize: OomuTokens.fs13,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.coralText)),
            ),
          ],
        ),
        TextField(
          controller: _bioController,
          minLines: 3,
          maxLines: 3,
          inputFormatters: [
            LengthLimitingTextInputFormatter(ProfileTasteOptions.maxBioLength),
          ],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(
              fontSize: OomuTokens.fs16, color: OomuTokens.textPrimary, height: 1.5),
          decoration: InputDecoration(
            hintText: '동네친구에게 건넬 첫인사를 적어 주세요',
            hintStyle: const TextStyle(color: OomuTokens.textMuted),
            filled: true,
            fillColor: OomuTokens.surfaceMuted,
            contentPadding: const EdgeInsets.all(OomuTokens.s16),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                borderSide: BorderSide.none),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(top: OomuTokens.s4),
            child: Text(
                '${_bioController.text.length} / ${ProfileTasteOptions.maxBioLength}',
                style: const TextStyle(
                    fontSize: OomuTokens.fs12, color: OomuTokens.textMuted)),
          ),
        ),
        _gap(),
        _label('평소 옷스타일',
            hint: '최대 ${ProfileTasteOptions.maxOutfits}개 · ${_taste.outfitStyles.length}개 선택'),
        _chips(
          [...ProfileTasteOptions.outfitStyles, ...extras],
          _taste.outfitStyles.contains,
          _toggleOutfit,
        ),
        if (_showCustomOutfit)
          _InlineAdd(
            fieldKey: const ValueKey('custom_outfit_field'),
            controller: _customOutfitController,
            hint: '직접 입력 (20자까지)',
            onAdd: _addCustomOutfit,
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              onPressed: () => setState(() => _showCustomOutfit = true),
              child: const Text('+ 직접 추가',
                  style: TextStyle(
                      fontSize: OomuTokens.fs13,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.textSecondary)),
            ),
          ),
      ],
    );
  }

  // ── 3단계 ────────────────────────────────────────────

  Widget _step3() {
    final days = _taste.preferredDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pledgeRow(
          title: '오늘 번개 가능',
          desc: '켜 두면 오늘 하루만 프로필에 배지가 떠요. 자정이 지나면 저절로 꺼져요.',
          on: _blitzOn,
          onTap: () => setState(() => _blitzOn = !_blitzOn),
        ),
        _gap(OomuTokens.s16),
        _label('선호 요일'),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final d in ProfileTasteOptions.weekDays)
              Semantics(
                button: true,
                selected: days.contains(d),
                label: '$d요일',
                child: InkWell(
                  key: ValueKey('day_pick_$d'),
                  customBorder: const CircleBorder(),
                  onTap: () => _setDays(_toggle(days, d)),
                  child: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: days.contains(d)
                          ? OomuTokens.textPrimary
                          : OomuTokens.surfaceMuted,
                    ),
                    child: Text(d,
                        style: TextStyle(
                            fontSize: OomuTokens.fs14,
                            fontWeight: OomuTokens.w600,
                            color: days.contains(d)
                                ? OomuTokens.surface
                                : OomuTokens.textSecondary)),
                  ),
                ),
              ),
          ],
        ),
        Row(
          children: [
            _PresetText('평일만',
                () => _setDays(List.of(ProfileTasteOptions.weekdayOnly))),
            _PresetText('주말만',
                () => _setDays(List.of(ProfileTasteOptions.weekendOnly))),
            _PresetText(
                '전체', () => _setDays(List.of(ProfileTasteOptions.weekDays))),
          ],
        ),
        _gap(OomuTokens.s16),
        _label('선호 시간대', hint: '여러 개 가능'),
        _chips(
          ProfileTasteOptions.timeSlots,
          _taste.preferredTimeSlots.contains,
          (e) => _update(_taste.copyWith(
              preferredTimeSlots: _toggle(_taste.preferredTimeSlots, e))),
        ),
        _gap(),
        _label('번개 스타일', hint: '하나만'),
        _chips(
          ProfileTasteOptions.blitzStyles,
          (e) => _taste.blitzStyle == e,
          (e) => _update(
              _taste.copyWith(blitzStyle: _taste.blitzStyle == e ? '' : e)),
        ),
        _gap(OomuTokens.s16),
        _label('연락 템포', hint: '하나만'),
        _chips(
          ProfileTasteOptions.contactTempos,
          (e) => _taste.contactTempo == e,
          (e) => _update(
              _taste.copyWith(contactTempo: _taste.contactTempo == e ? '' : e)),
        ),
        _gap(OomuTokens.s16),
        _label('인원 및 정산',
            hint: '최대 ${ProfileTasteOptions.maxGroupAndSplit}개 · 넘으면 먼저 고른 게 빠져요'),
        _chips(
          ProfileTasteOptions.groupAndSplitOptions,
          _taste.groupAndSplit.contains,
          (e) => _update(_taste.copyWith(
              groupAndSplit: toggleFifo(_taste.groupAndSplit, e,
                  max: ProfileTasteOptions.maxGroupAndSplit))),
        ),
      ],
    );
  }

  // ── 4단계 ────────────────────────────────────────────

  Widget _step4() {
    final level = _taste.spiceLevel;
    final step = (level >= 1 && level <= 5)
        ? ProfileTasteOptions.spiceSteps[level - 1]
        : null;
    final faction = ProfileTasteOptions.foodFactions
        .where((f) => f.id == _activeFaction)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('주량', hint: '하나만'),
        _chips(
          ProfileTasteOptions.alcoholCapacities,
          (e) => _taste.alcoholCapacity == e,
          (e) => _update(_taste.copyWith(
              alcoholCapacity: _taste.alcoholCapacity == e ? '' : e)),
        ),
        _gap(OomuTokens.s16),
        _label('선호 주종', hint: '여러 개 가능'),
        _chips(
          ProfileTasteOptions.alcoholTypes,
          _taste.alcoholTypes.contains,
          (e) => _update(
              _taste.copyWith(alcoholTypes: _toggle(_taste.alcoholTypes, e))),
        ),
        _gap(OomuTokens.s16),
        _label('선호 술집 분위기', hint: '여러 개 가능'),
        _chips(
          ProfileTasteOptions.barAtmospheres,
          _taste.barAtmospheres.contains,
          (e) => _update(_taste.copyWith(
              barAtmospheres: _toggle(_taste.barAtmospheres, e))),
        ),
        _gap(),
        _label('매운맛 단계'),
        Row(
          children: [
            for (var n = 1; n <= 5; n++) ...[
              if (n > 1) const SizedBox(width: OomuTokens.s4),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: n <= level,
                  label: ProfileTasteOptions.spiceSteps[n - 1].title,
                  child: InkWell(
                    key: ValueKey('spice_pick_$n'),
                    borderRadius: BorderRadius.circular(OomuTokens.r8),
                    onTap: () => _update(
                        _taste.copyWith(spiceLevel: level == n ? 0 : n)),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: n <= level
                            ? OomuTokens.coral
                            : OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r8),
                      ),
                      child: Text('$n',
                          style: TextStyle(
                              fontSize: OomuTokens.fs14,
                              fontWeight: OomuTokens.w700,
                              color: n <= level
                                  ? OomuTokens.surface
                                  : OomuTokens.textSecondary)),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: OomuTokens.s8),
        Text(
          step == null
              ? '단계를 눌러 골라 보세요. 다시 누르면 해제돼요.'
              : '${step.title} · ${step.reference}',
          style: TextStyle(
              fontSize: OomuTokens.fs12,
              fontWeight: step == null ? OomuTokens.w400 : OomuTokens.w600,
              color: step == null
                  ? OomuTokens.textMuted
                  : OomuTokens.coralText),
        ),
        _gap(),
        _label('음식 취향 파벌', hint: '파벌을 눌러 세부 메뉴를 골라요'),
        Wrap(
          spacing: OomuTokens.s8,
          children: [
            for (final f in ProfileTasteOptions.foodFactions)
              _PickChip(
                label: f.label,
                selected: _activeFaction == f.id,
                count: (_taste.foodDishesByFaction[f.id] ?? const []).length,
                countKey: ValueKey('faction_count_${f.id}'),
                onTap: () => setState(
                    () => _activeFaction = _activeFaction == f.id ? '' : f.id),
              ),
          ],
        ),
        if (faction != null) ...[
          const SizedBox(height: OomuTokens.s8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OomuTokens.s12),
            decoration: BoxDecoration(
              color: OomuTokens.surfaceMuted,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('${faction.label} 대표 메뉴', hint: '여러 개 가능'),
                _chips(
                  faction.items,
                  (e) =>
                      (_taste.foodDishesByFaction[faction.id] ?? const [])
                          .contains(e),
                  (e) => _update(_taste.copyWith(
                      foodDishesByFaction: _withGroup(
                          _taste.foodDishesByFaction,
                          faction.id,
                          _toggle(
                              _taste.foodDishesByFaction[faction.id] ??
                                  const [],
                              e)))),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── 5단계 ────────────────────────────────────────────

  Widget _step5() {
    final workout = ProfileTasteOptions.workoutTabs
        .firstWhere((w) => w.id == _activeWorkout);
    final pillar = ProfileTasteOptions.leisurePillars
        .firstWhere((p) => p.id == _activePillar);
    final selected = _taste.leisureTagsByPillar[_activePillar] ?? const [];
    final query = _leisureQueryController.text.trim();
    final extras = [
      for (final e in selected)
        if (!pillar.items.contains(e)) e
    ];
    final shown = [
      for (final e in [...pillar.items, ...extras])
        if (query.isEmpty || e.contains(query)) e
    ];
    final crowd = [
      for (final e in _crowd[_activePillar] ?? const <String>[])
        if (!pillar.items.contains(e) &&
            !selected.contains(e) &&
            (query.isEmpty || e.contains(query)))
          e
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('운동·활동 공간', hint: '여러 개 가능'),
        Wrap(
          spacing: OomuTokens.s8,
          children: [
            for (final w in ProfileTasteOptions.workoutTabs)
              _TabText(
                  label: w.label,
                  on: _activeWorkout == w.id,
                  onTap: () => setState(() => _activeWorkout = w.id)),
          ],
        ),
        _chips(
          workout.items,
          _taste.workoutVenues.contains,
          (e) => _update(
              _taste.copyWith(workoutVenues: _toggle(_taste.workoutVenues, e))),
        ),
        _gap(),
        _label('함께 즐길 일상 놀거리', hint: '여러 개 가능'),
        Row(
          children: [
            for (final p in ProfileTasteOptions.leisurePillars)
              Expanded(
                child: _TabText(
                    label: p.label,
                    on: _activePillar == p.id,
                    expand: true,
                    onTap: () => setState(() {
                          _activePillar = p.id;
                          _ensureCrowd(p.id);
                          _leisureQueryController.clear();
                        })),
              ),
          ],
        ),
        const SizedBox(height: OomuTokens.s8),
        _InlineField(
          fieldKey: const ValueKey('leisure_search'),
          controller: _leisureQueryController,
          hint: '${pillar.label} 태그 검색',
          icon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: OomuTokens.s8),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: OomuTokens.s12),
            child: Text('맞는 태그가 없어요. 아래에서 직접 추가해 보세요.',
                style: TextStyle(
                    fontSize: OomuTokens.fs13, color: OomuTokens.textMuted)),
          )
        else
          _chips(
            shown,
            selected.contains,
            (e) => _update(_taste.copyWith(
                leisureTagsByPillar: _withGroup(_taste.leisureTagsByPillar,
                    _activePillar, _toggle(selected, e)))),
          ),
        if (crowd.isNotEmpty) ...[
          _gap(OomuTokens.s16),
          _label('다른 분들이 추천한 태그', hint: '많이 추가된 순'),
          _chips(
            crowd,
            selected.contains,
            (e) => _update(_taste.copyWith(
                leisureTagsByPillar: _withGroup(_taste.leisureTagsByPillar,
                    _activePillar, _toggle(selected, e)))),
          ),
        ],
        const SizedBox(height: OomuTokens.s8),
        _InlineAdd(
          fieldKey: const ValueKey('custom_tag_field'),
          controller: _customTagController,
          hint: '새 태그 직접 입력 (${ProfileTasteOptions.maxCustomTagLength}자까지)',
          addLabel: '추천 태그 추가',
          onAdd: _addCustomLeisure,
        ),
        _gap(),
        _label('바라는 친구 스타일', hint: '여러 개 가능'),
        _chips(
          ProfileTasteOptions.friendPreferences,
          _taste.friendPreferences.contains,
          (e) => _update(_taste.copyWith(
              friendPreferences: _toggle(_taste.friendPreferences, e))),
        ),
      ],
    );
  }
}

// ── 작은 부품들 ──────────────────────────────────────────

/// 누르는 칩(터치 영역 44px). 고른 칩은 진한 바탕.
class _PickChip extends StatelessWidget {
  const _PickChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
    this.countKey,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;
  final Key? countKey;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(OomuTokens.r8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: OomuTokens.s12, vertical: OomuTokens.s8),
              decoration: BoxDecoration(
                color: selected
                    ? OomuTokens.textPrimary
                    : OomuTokens.surfaceMuted,
                borderRadius: BorderRadius.circular(OomuTokens.r8),
                border: selected ? null : Border.all(color: OomuTokens.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: OomuTokens.fs13,
                            fontWeight: OomuTokens.w600,
                            height: 1.3,
                            color: selected
                                ? OomuTokens.surface
                                : OomuTokens.textPrimary)),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: OomuTokens.s8),
                    Container(
                      key: countKey,
                      padding: const EdgeInsets.symmetric(
                          horizontal: OomuTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: OomuTokens.coral,
                        borderRadius: BorderRadius.circular(OomuTokens.rPill),
                      ),
                      child: Text('$count',
                          style: const TextStyle(
                              fontSize: OomuTokens.fs11,
                              fontWeight: OomuTokens.w700,
                              color: OomuTokens.surface)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DoneMark extends StatelessWidget {
  const _DoneMark({required this.label, this.on = true});
  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) => Text(label,
      style: TextStyle(
          fontSize: OomuTokens.fs12,
          fontWeight: OomuTokens.w600,
          color: on ? OomuTokens.verified : OomuTokens.textMuted));
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(OomuTokens.r8),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: OomuTokens.s12, vertical: OomuTokens.s8),
            decoration: BoxDecoration(
              color: OomuTokens.textPrimary,
              borderRadius: BorderRadius.circular(OomuTokens.r8),
            ),
            child: Text(label,
                style: const TextStyle(
                    fontSize: OomuTokens.fs12,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.surface)),
          ),
        ),
      ),
    );
  }
}

class _PresetText extends StatelessWidget {
  const _PresetText(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s12)),
        onPressed: onTap,
        child: Text(label,
            style: const TextStyle(
                fontSize: OomuTokens.fs13,
                fontWeight: OomuTokens.w600,
                color: OomuTokens.textSecondary)),
      );
}

class _TabText extends StatelessWidget {
  const _TabText({
    required this.label,
    required this.on,
    required this.onTap,
    this.expand = false,
  });
  final String label;
  final bool on;
  final bool expand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Container(
          alignment: expand ? Alignment.center : null,
          padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                  color: on ? OomuTokens.textPrimary : Colors.transparent,
                  width: 2),
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(label,
                style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: on ? OomuTokens.w700 : OomuTokens.w400,
                    color:
                        on ? OomuTokens.textPrimary : OomuTokens.textSecondary)),
          ),
        ),
      ),
    );
  }
}

class _InlineField extends StatelessWidget {
  const _InlineField({
    required this.controller,
    required this.hint,
    this.fieldKey,
    this.icon,
    this.onChanged,
  });
  final TextEditingController controller;
  final String hint;
  final Key? fieldKey;
  final IconData? icon;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(fontSize: OomuTokens.fs16, color: OomuTokens.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: OomuTokens.textMuted),
        prefixIcon: icon == null
            ? null
            : Icon(icon, size: 20, color: OomuTokens.textMuted),
        filled: true,
        fillColor: OomuTokens.surfaceMuted,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: OomuTokens.s16, vertical: OomuTokens.s12),
        constraints: const BoxConstraints(minHeight: 48),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            borderSide: BorderSide.none),
      ),
    );
  }
}

class _InlineAdd extends StatelessWidget {
  const _InlineAdd({
    required this.controller,
    required this.hint,
    required this.onAdd,
    this.fieldKey,
    this.addLabel = '추가',
  });
  final TextEditingController controller;
  final String hint;
  final VoidCallback onAdd;
  final Key? fieldKey;
  final String addLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _InlineField(
              fieldKey: fieldKey, controller: controller, hint: hint),
        ),
        const SizedBox(width: OomuTokens.s8),
        OomuButton.secondary(
          label: addLabel,
          fullWidth: false,
          size: OomuButtonSize.small,
          onPressed: onAdd,
        ),
      ],
    );
  }
}
