import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../utils/app_image.dart';
import '../utils/global_data.dart';
import '../utils/oomu_ui_helpers.dart';
import '../ui/oomu_tokens.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_button.dart';
import '../ui/oomu_tag.dart';
import '../constants/profile_options.dart';
import '../constants/profile_taste_options.dart';
import '../utils/profile_taste.dart';
import '../utils/profile_presence.dart';
import '../utils/bookmark_store.dart';
import '../utils/meetup_distance.dart';
import '../ui/oomu_login_prompt.dart';
import '../widgets/keep_all_text.dart';
import '../widgets/profile_taste_view.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import '../utils/oomu_nav.dart';

class UserProfileScreen extends StatefulWidget {
  final String? userId;
  final String userName;
  final String? userAge;
  final String? userLocation;
  final String? userBio;
  final String? userAvatar;
  final double? userManner;
  final List<String>? userTags;
  final List<String>? userPersonalities;
  final List<String>? userHobbies;
  final String? userJob;
  final String? userMbti;
  final List<String>? userDrinking;
  final List<String>? userPhotos;
  final String? userGender;
  final String? userSmoking;
  final String? userPet;
  final bool? userVerified;
  final bool isSelf;
  final bool previewDraft;

  /// 새 시안(이슈 #79)의 취향·서약 항목. 미리보기(초안)에서만 직접 넘기고, 보통은 users 문서에서 읽는다.
  final ProfileTaste? userTaste;

  /// 오늘 번개 가능 · 뭉갠 위치(이슈 #80). 미리보기(초안)에서만 직접 넘기고, 보통은 users 문서에서 읽는다.
  final ProfilePresence? userPresence;

  /// 상대 위치(뭉갠 좌표)까지의 거리. 테스트에서 바꿔 끼운다(기본: 기기 위치 → 동네 중심).
  final Future<MeetupDistance?> Function(double lat, double lng)?
      distanceResolver;

  /// 관심 동네친구(북마크). 테스트에서 바꿔 끼운다(기본: 앱 전체 하나).
  final BookmarkStore? bookmarks;

  const UserProfileScreen({
    super.key,
    this.userId,
    required this.userName,
    this.userAge,
    this.userLocation,
    this.userBio,
    this.userAvatar,
    this.userManner,
    this.userTags,
    this.userPersonalities,
    this.userHobbies,
    this.userJob,
    this.userMbti,
    this.userDrinking,
    this.userPhotos,
    this.userGender,
    this.userSmoking,
    this.userPet,
    this.userVerified,
    this.isSelf = false,
    this.previewDraft = false,
    this.userTaste,
    this.userPresence,
    this.distanceResolver,
    this.bookmarks,
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  String? _resolvedUid;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileChanges;
  late String _userName;
  late String _userAge;
  late String _userLocation;
  late String _userBio;
  String? _userAvatar;
  double? _userManner;
  late List<String> _userPersonalities;
  late List<String> _userHobbies;
  late String _userJob;
  late String _userMbti;
  late List<String> _userDrinking;
  late List<String> _userPhotos;
  late String _userGender;
  late String _userSmoking;
  late String _userPet;
  bool _isVerified = false;
  ProfileTaste _taste = const ProfileTaste();
  ProfilePresence _presence = const ProfilePresence();
  String _distanceText = '';
  int _distanceToken = 0;
  bool _bookmarkBusy = false;

  BookmarkStore get _bookmarks => widget.bookmarks ?? bookmarkStore;

  @override
  void initState() {
    super.initState();
    _initDefaults();
    if (!widget.previewDraft) _fetchUserData();
    if (!widget.isSelf && !widget.previewDraft) {
      // 책갈피 버튼 상태 선읽기: 실패해도 버튼은 쓸 수 있고(누르면 저장 결과를 알려 준다) 로그만 남긴다.
      _bookmarks.ensureLoaded().catchError((Object e) {
        debugPrint('[UserProfileScreen] 관심 동네친구 불러오기 실패: $e');
      });
    }
    _refreshDistance();
  }

  void _initDefaults() {
    final initUid = widget.userId?.trim() ?? '';
    _resolvedUid = (initUid.isNotEmpty && initUid != 'guest') ? initUid : null;
    _userName = widget.userName;
    _userAge = widget.userAge ?? '';
    _userLocation = widget.userLocation ?? '';
    _userBio = widget.userBio ?? '';
    _userAvatar = widget.userAvatar;
    _userManner = widget.userManner;
    _userPersonalities = widget.userPersonalities ?? widget.userTags ?? [];
    _userHobbies = widget.userHobbies ?? [];
    _userJob = widget.userJob ?? '';
    _userMbti = widget.userMbti ?? '';
    _userDrinking = widget.userDrinking ?? [];
    _userPhotos = widget.userPhotos ??
        (_userAvatar != null && _userAvatar!.isNotEmpty ? [_userAvatar!] : []);
    _userGender = widget.userGender ?? '';
    _userSmoking = widget.userSmoking ?? '';
    _userPet = widget.userPet ?? '';
    _taste = widget.userTaste ?? const ProfileTaste();
    _presence = widget.userPresence ?? const ProfilePresence();
    if (widget.isSelf) {
      _isVerified = globalData.isPhoneVerified.value;
    } else if (widget.userVerified != null) {
      _isVerified = widget.userVerified!;
    }
  }

  Future<void> _fetchUserData() async {
    final uid = widget.userId?.trim();
    if (uid == null || uid.isEmpty || uid == 'guest') {
      if (widget.isSelf) {
        _syncFromGlobalData();
        return;
      }
      if (Firebase.apps.isEmpty) return;
      final nick = widget.userName.trim();
      if (nick.isEmpty || nick == '닉네임 미설정') return;
      try {
        final resolved =
            await OomuUiHelpers.fetchUserOrBotProfile(nickname: nick);
        if (resolved == null || !mounted) return;
        _resolvedUid = resolved.key;
        _applyUserDoc(resolved.value);
        _watchProfile(resolved.key);
      } catch (e) {
        debugPrint('[UserProfileScreen] nickname fallback error: $e');
      }
      return;
    }

    if (Firebase.apps.isEmpty) return;

    try {
      final resolved = await OomuUiHelpers.fetchUserOrBotProfile(
        uid: uid,
        nickname: widget.userName,
      );
      if (resolved != null && mounted) {
        _resolvedUid = resolved.key;
        _applyUserDoc(resolved.value);
        _watchProfile(resolved.key);
      }
    } catch (e) {
      debugPrint('[UserProfileScreen] fetch error: $e');
    }
  }

  Future<void> _watchProfile(String uid) async {
    _profileChanges?.cancel();
    if (widget.previewDraft || uid.isEmpty) return;
    try {
      final db = FirebaseFirestore.instance;
      final collections =
          uid.startsWith('bot_') ? ['bots', 'users'] : ['users', 'bots'];
      for (final collection in collections) {
        final ref = db.collection(collection).doc(uid);
        final initial = await ref.get();
        if (!mounted || _resolvedUid != uid) return;
        if (!initial.exists) continue;
        _profileChanges = ref.snapshots().listen((doc) {
          if (mounted && _resolvedUid == uid && doc.exists) {
            _applyUserDoc(doc.data()!);
          }
        }, onError: (Object error) {
          debugPrint('프로필 갱신 실패: $error');
        });
        return;
      }
    } catch (e) {
      debugPrint('프로필 구독 실패: $e');
    }
  }

  /// 상대의 뭉갠 위치가 있을 때만 거리를 구한다. 없거나 실패하면 거리를 지어내지 않고 비워 둔다.
  Future<void> _refreshDistance() async {
    final token = ++_distanceToken;
    if (widget.isSelf || !_presence.hasGeo) {
      if (_distanceText.isNotEmpty && mounted) {
        setState(() => _distanceText = '');
      }
      return;
    }
    String text = '';
    try {
      final resolver = widget.distanceResolver ??
          (double lat, double lng) => MeetupDistance.fromCurrent(lat, lng);
      final d = await resolver(_presence.geoLat!, _presence.geoLng!);
      if (d != null) {
        final n = d.neighborhood?.trim() ?? '';
        text = d.fromDevice
            ? d.distanceText
            : '${n.isEmpty ? '동네' : n} 기준 ${d.distanceText}';
      }
    } catch (e) {
      debugPrint('[UserProfileScreen] 거리 계산 실패: $e');
    }
    if (!mounted || token != _distanceToken) return;
    setState(() => _distanceText = text);
  }

  Future<void> _toggleBookmark() async {
    final target = _resolvedUid;
    if (target == null || _bookmarkBusy) return;
    final store = _bookmarks;
    if (!store.loggedIn) {
      await promptLogin(context, message: '관심 동네친구를 담으려면 먼저 로그인해 주세요.');
      return;
    }
    _bookmarkBusy = true;
    try {
      await store.toggle(target);
    } catch (e) {
      debugPrint('[UserProfileScreen] 북마크 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장하지 못했어요. 잠시 후 다시 눌러 주세요.')),
        );
      }
    } finally {
      _bookmarkBusy = false;
    }
  }

  Widget _bookmarkButton(String target) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: _bookmarks.ids,
      builder: (context, ids, _) {
        final on = ids.contains(target);
        return Semantics(
          button: true,
          label: on ? '관심 동네친구에서 빼기' : '관심 동네친구로 담기',
          child: Material(
            color: on ? OomuTokens.primarySubtle : OomuTokens.surfaceMuted,
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            child: InkWell(
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              onTap: _toggleBookmark,
              child: SizedBox(
                width: 52,
                height: 52,
                child: Icon(
                  on ? Icons.bookmark : Icons.bookmark_border_rounded,
                  color: on ? OomuTokens.coral : OomuTokens.textSecondary,
                  size: 24,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _profileChanges?.cancel();
    super.dispose();
  }

  void _applyUserDoc(Map<String, dynamic> data) {
    setState(() {
      _userAge = '';
      _userLocation = '';
      _userBio = '';
      _userAvatar = null;
      _userManner = null;
      _userJob = '';
      _userMbti = '';
      _userGender = '';
      _userSmoking = '';
      _userPet = '';
      _userPersonalities = [];
      _userHobbies = [];
      _userDrinking = [];
      _userPhotos = [];
      _taste = ProfileTaste.fromUserDoc(data);
      _presence = ProfilePresence.fromUserDoc(data);
      _userName =
          (data['nickname'] ?? data['name'] ?? widget.userName).toString();
      final ageVal = data['age'];
      if (ageVal != null) {
        _userAge = ageVal.toString();
      }
      final loc = (data['location'] ?? data['address'])?.toString();
      if (loc != null && loc.isNotEmpty) {
        _userLocation = loc;
      }
      final bioVal = data['bio']?.toString();
      if (bioVal != null && bioVal.isNotEmpty) {
        _userBio = bioVal;
      }
      final av = (data['photoUrl'] ?? data['avatarUrl'])?.toString();
      if (av != null && av.isNotEmpty) {
        _userAvatar = av;
      }
      final mannerVal = OomuUiHelpers.parseMannerTemp(data);
      if (mannerVal != null) {
        _userManner = mannerVal;
      }
      _isVerified =
          OomuUiHelpers.resolveVerified(data, null, isSelf: widget.isSelf);
      final jobVal = data['job']?.toString();
      if (jobVal != null && jobVal.isNotEmpty) {
        _userJob = jobVal;
      }
      final mbtiVal = data['mbti']?.toString();
      if (mbtiVal != null && mbtiVal.isNotEmpty) {
        _userMbti = mbtiVal;
      }
      final genderVal = data['gender']?.toString();
      if (genderVal != null && genderVal.isNotEmpty) {
        _userGender = genderVal;
      }
      if (data['personalities'] is List) {
        _userPersonalities =
            (data['personalities'] as List).map((e) => e.toString()).toList();
      }
      if (data['hobbies'] is List) {
        _userHobbies =
            (data['hobbies'] as List).map((e) => e.toString()).toList();
      }
      if (data['drinking'] is List) {
        _userDrinking =
            (data['drinking'] as List).map((e) => e.toString()).toList();
      }
      final smokeVal = data['smoking']?.toString();
      if (smokeVal != null && smokeVal.isNotEmpty) {
        _userSmoking = smokeVal;
      }
      final petVal = data['pet']?.toString();
      if (petVal != null && petVal.isNotEmpty) {
        _userPet = petVal;
      }
      if (data['photoUrls'] is List && (data['photoUrls'] as List).isNotEmpty) {
        _userPhotos =
            (data['photoUrls'] as List).map((e) => e.toString()).toList();
      } else if (_userAvatar != null && _userAvatar!.isNotEmpty) {
        _userPhotos = [_userAvatar!];
      }
    });
    _refreshDistance();
  }

  void _syncFromGlobalData() {
    setState(() {
      if ((_userName.isEmpty || _userName == '닉네임 미설정') &&
          globalData.userNickname.value.isNotEmpty) {
        _userName = globalData.userNickname.value;
      }
      if ((_userLocation.isEmpty || _userLocation == '동네 미설정') &&
          globalData.userLocation.value.isNotEmpty) {
        _userLocation = globalData.userLocation.value;
      }
      if ((_userAvatar == null || _userAvatar!.isEmpty) &&
          globalData.userAvatar.value.isNotEmpty) {
        _userAvatar = globalData.userAvatar.value;
        if (_userPhotos.isEmpty) _userPhotos = [_userAvatar!];
      }
      if (_userManner == null && globalData.temperature.value > 0) {
        _userManner =
            OomuUiHelpers.parseMannerValue(globalData.temperature.value);
      }
      _isVerified = globalData.isPhoneVerified.value;
    });
  }

  void _showReportBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
              top: const Radius.circular(OomuTokens.r24))),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: OomuTokens.divider,
                      borderRadius: BorderRadius.circular(OomuTokens.r2))),
              const SizedBox(height: 24),
              ListTile(
                leading: const Icon(Icons.report_problem_outlined,
                    color: Colors.redAccent),
                title: const Text('이 사용자 신고하기',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showReportReasonDialog(context, '사용자');
                },
              ),
              ListTile(
                leading: const Icon(Icons.block, color: Colors.redAccent),
                title: const Text('이 사용자 차단 및 매칭 제외',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showBlockConfirmDialog(context);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showReportReasonDialog(BuildContext context, String targetType) {
    final reasons = [
      '음란물 / 선정적인 콘텐츠',
      '욕설 / 혐오 / 비방 발언',
      '스팸 및 불법 광고',
      '사기 / 금전 요구 / 계정 사칭',
      '만남 노쇼 / 비매너 행위',
      '기타 부적절한 사유'
    ];
    OomuSheet.show(
      context: context,
      builder: (ctx) => OomuSheet(
        scrollable: true,
        title: '$targetType 신고 사유 선택',
        child: Padding(
          padding: const EdgeInsets.only(bottom: OomuTokens.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons
                .map((r) => ListTile(
                      title: Text(r,
                          style: const TextStyle(
                              fontSize: OomuTokens.fs14,
                              fontWeight: FontWeight.w600,
                              color: OomuTokens.textPrimary)),
                      trailing: const Icon(Icons.chevron_right_rounded,
                          size: 20, color: OomuTokens.textMuted),
                      onTap: () async {
                        Navigator.pop(ctx);
                        final sent = await globalData.submitReport(
                          targetType: targetType,
                          targetId: _resolvedUid ?? widget.userId ?? _userName,
                          targetUser: _userName,
                          reason: r,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(sent
                                ? '신고가 접수됐어요. 24시간 내 운영팀이 조치할게요.'
                                : '신고를 보내지 못했어요. 잠시 후 다시 해주세요.'),
                            backgroundColor: OomuTokens.coral,
                          ),
                        );
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }

  void _showBlockConfirmDialog(BuildContext context) async {
    final ok = await OomuSheet.confirm(
      context,
      title: '사용자 차단',
      message: '$_userName님을 차단할까요?\n차단된 사용자의 모임과 대화가 즉시 숨김 처리돼요.',
      confirmLabel: '차단하기',
      confirmColor: OomuTokens.error,
    );
    if (!ok || !context.mounted) return;
    final targetUid = (_resolvedUid ?? widget.userId ?? '').trim();
    if (targetUid.isNotEmpty && targetUid != 'guest') {
      globalData.blockUid(targetUid);
    }
    if (_userName.trim().isNotEmpty) {
      globalData.blockUser(_userName.trim());
    }
    if (!context.mounted) return;
    oomuBack(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('사용자를 차단했어요.'),
        backgroundColor: OomuTokens.coral,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final targetUid = (_resolvedUid ?? widget.userId ?? '').trim();
    if (!widget.isSelf &&
        globalData.isTargetBlocked(uid: targetUid, nickname: _userName)) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: OomuTokens.textPrimary, size: 20),
            onPressed: () => oomuBack(context),
          ),
          title: const Text('프로필',
              style: TextStyle(
                  color: OomuTokens.textPrimary,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.bold)),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.block_rounded,
                  size: 64, color: Colors.redAccent.withValues(alpha: 0.7)),
              const SizedBox(height: OomuTokens.s16),
              const Text(
                '차단된 사용자의 프로필입니다.',
                style: TextStyle(
                    fontSize: OomuTokens.fs16,
                    fontWeight: FontWeight.bold,
                    color: OomuTokens.textPrimary),
              ),
              const SizedBox(height: OomuTokens.s8),
              const Text(
                '차단 관리 메뉴에서 언제든지 차단을 해제할 수 있습니다.',
                style: TextStyle(
                    fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final displayAge = _userAge.trim();
    final displayLocation =
        _userLocation.trim().isNotEmpty ? _userLocation.trim() : '동네 미설정';
    final cleanAvatar = (_userAvatar ?? '').trim();
    final double? displayManner = _userManner;
    final displayJob = _userJob.trim();
    final displayMbti = _userMbti.trim();
    final userPhotos =
        _userPhotos.map((e) => e.trim()).where((s) => s.isNotEmpty).toList();

    final effectivePersonalities = _userPersonalities
        .map((e) => e.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final effectiveHobbies =
        _userHobbies.map((e) => e.trim()).where((s) => s.isNotEmpty).toList();
    final effectiveDrinking =
        _userDrinking.map((e) => e.trim()).where((s) => s.isNotEmpty).toList();
    final cleanGender = _userGender.trim();
    final cleanSmoking = _userSmoking.trim();
    final cleanPet = _userPet.trim();

    final canGoBack = Navigator.canPop(context);
    final nameText = _userName.trim().isNotEmpty ? _userName.trim() : '닉네임 미설정';
    final bioText = _userBio.trim().isNotEmpty
        ? _userBio.trim()
        : ProfileTasteOptions.fallbackBio;
    final trust = _taste.trust.copyWith(phone: _isVerified);
    final mannerText =
        OomuUiHelpers.formatMannerTemp(displayManner, shortEmpty: false);
    final infoRows = <(IconData, String, String)>[
      (Icons.work_outline_rounded, ProfileOptions.jobLabel, displayJob),
      (Icons.person_outline_rounded, ProfileOptions.genderLabel, cleanGender),
      (Icons.psychology_outlined, ProfileOptions.mbtiLabel, displayMbti),
      (
        Icons.local_bar_outlined,
        ProfileOptions.drinkingLabel,
        effectiveDrinking.join(', ')
      ),
      (Icons.smoke_free_outlined, ProfileOptions.smokingLabel, cleanSmoking),
      (Icons.pets_outlined, ProfileOptions.petLabel, cleanPet),
    ].where((r) {
      final v = r.$3.trim();
      return v.isNotEmpty && v != ProfileOptions.unsetValue;
    }).toList();
    final hasBasic = infoRows.isNotEmpty ||
        effectivePersonalities.isNotEmpty ||
        effectiveHobbies.isNotEmpty;

    return Scaffold(
      backgroundColor: OomuTokens.surface,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    // 1) 히어로 사진 360px + 아래 스크림
                    SizedBox(
                      height: 360,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (userPhotos.isNotEmpty)
                            PageView(
                              children: userPhotos
                                  .map((p) => appNetImage(p, fit: BoxFit.cover))
                                  .toList(),
                            )
                          else if (cleanAvatar.isNotEmpty)
                            appNetImage(cleanAvatar, fit: BoxFit.cover)
                          else
                            Container(
                              color: OomuTokens.surfaceMuted,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.person_outline_rounded,
                                color: OomuTokens.textMuted,
                                size: 96,
                              ),
                            ),
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            height: 160,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      OomuTokens.textPrimary
                                          .withValues(alpha: 0),
                                      OomuTokens.textPrimary
                                          .withValues(alpha: 0.16),
                                      OomuTokens.textPrimary
                                          .withValues(alpha: 0.52),
                                      OomuTokens.textPrimary
                                          .withValues(alpha: 0.78),
                                    ],
                                    stops: const [0, 0.4, 0.75, 1],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: OomuTokens.s20,
                            right: OomuTokens.s20,
                            bottom: 40,
                            child: Row(
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: OomuTokens.s12,
                                        vertical: OomuTokens.s4),
                                    decoration: BoxDecoration(
                                      color: OomuTokens.textPrimary
                                          .withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(
                                          OomuTokens.rPill),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.location_on_outlined,
                                            color: OomuTokens.surface,
                                            size: 12),
                                        const SizedBox(width: OomuTokens.s4),
                                        Flexible(
                                          child: Text(
                                            _distanceText.isEmpty
                                                ? displayLocation
                                                : '$displayLocation · $_distanceText',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: OomuTokens.surface,
                                              fontSize: OomuTokens.fs12,
                                              fontWeight: OomuTokens.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_presence.blitzOn(DateTime.now())) ...[
                                  const SizedBox(width: OomuTokens.s8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: OomuTokens.s12,
                                        vertical: OomuTokens.s4),
                                    decoration: BoxDecoration(
                                      color: OomuTokens.verified,
                                      borderRadius: BorderRadius.circular(
                                          OomuTokens.rPill),
                                    ),
                                    child: const Text(
                                      '오늘 번개 가능',
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: OomuTokens.surface,
                                        fontSize: OomuTokens.fs12,
                                        fontWeight: OomuTokens.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 2) 사진 위로 24px 겹치는 흰 시트
                    Padding(
                      padding: const EdgeInsets.only(top: 336),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(OomuTokens.s20,
                            OomuTokens.s24, OomuTokens.s20, OomuTokens.s32),
                        decoration: const BoxDecoration(
                          color: OomuTokens.surface,
                          borderRadius: BorderRadius.vertical(
                              top: Radius.circular(OomuTokens.r24)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 이름 · 나이 · 인증 / 한줄 소개
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: OomuTokens.s8,
                              runSpacing: OomuTokens.s4,
                              children: [
                                Text(
                                  nameText,
                                  style: const TextStyle(
                                    fontSize: OomuTokens.fs22,
                                    fontWeight: OomuTokens.w700,
                                    color: OomuTokens.textPrimary,
                                    height: 1.3,
                                  ),
                                ),
                                if (displayAge.isNotEmpty)
                                  Text(
                                    displayAge,
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs18,
                                      fontWeight: OomuTokens.w400,
                                      color: OomuTokens.textSecondary,
                                    ),
                                  ),
                                if (_isVerified)
                                  const Icon(
                                    Icons.verified,
                                    color: OomuTokens.verified,
                                    size: 16,
                                  ),
                              ],
                            ),
                            const SizedBox(height: OomuTokens.s8),
                            KeepAllText(
                              bioText,
                              style: TextStyle(
                                fontSize: OomuTokens.fs14,
                                fontWeight: OomuTokens.w400,
                                color: _userBio.trim().isNotEmpty
                                    ? OomuTokens.textPrimary
                                    : OomuTokens.textSecondary,
                                height: 1.6,
                              ),
                            ),
                            const SizedBox(height: OomuTokens.s20),
                            // 우무 온기 카드
                            WarmthCard(
                              trust: trust,
                              mannerText: mannerText,
                              onOpenDetail: () => WarmthCard.showDetail(
                                context,
                                name: nameText,
                                location: _userLocation,
                                trust: trust,
                              ),
                            ),
                            const SizedBox(height: OomuTokens.s24),
                            const Divider(
                                height: 1,
                                thickness: 1,
                                color: OomuTokens.border),
                            const SizedBox(height: OomuTokens.s24),
                            // 취향 다섯 구역
                            ProfileTasteSections(taste: _taste),
                            // 기본 정보 · 성격 · 관심사 (채운 것만)
                            if (hasBasic) ...[
                              const SizedBox(height: OomuTokens.s24),
                              const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: OomuTokens.border),
                              const SizedBox(height: OomuTokens.s24),
                              if (infoRows.isNotEmpty) ...[
                                const Text('기본 정보',
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs16,
                                        fontWeight: OomuTokens.w600,
                                        color: OomuTokens.textPrimary)),
                                const SizedBox(height: OomuTokens.s12),
                                Container(
                                  decoration: BoxDecoration(
                                    color: OomuTokens.surfaceMuted,
                                    borderRadius:
                                        BorderRadius.circular(OomuTokens.r12),
                                  ),
                                  child: Column(
                                    children: [
                                      for (var k = 0; k < infoRows.length; k++)
                                        _buildProfileKeyValueRow(
                                          infoRows[k].$1,
                                          infoRows[k].$2,
                                          infoRows[k].$3,
                                          isLast: k == infoRows.length - 1,
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                              if (effectivePersonalities.isNotEmpty) ...[
                                const SizedBox(height: OomuTokens.s24),
                                const Text(ProfileOptions.personalityLabel,
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs16,
                                        fontWeight: OomuTokens.w600,
                                        color: OomuTokens.textPrimary)),
                                const SizedBox(height: OomuTokens.s12),
                                Wrap(
                                  spacing: OomuTokens.s8,
                                  runSpacing: OomuTokens.s8,
                                  children: effectivePersonalities
                                      .map((p) => OomuTag(label: displayTag(p)))
                                      .toList(),
                                ),
                              ],
                              if (effectiveHobbies.isNotEmpty) ...[
                                const SizedBox(height: OomuTokens.s24),
                                const Text(ProfileOptions.hobbiesLabel,
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs16,
                                        fontWeight: OomuTokens.w600,
                                        color: OomuTokens.textPrimary)),
                                const SizedBox(height: OomuTokens.s12),
                                Wrap(
                                  spacing: OomuTokens.s8,
                                  runSpacing: OomuTokens.s8,
                                  children: effectiveHobbies
                                      .map((hobby) =>
                                          OomuTag(label: '#${displayTag(hobby)}'))
                                      .toList(),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // 3) 사진 위에 떠 있는 뒤로가기 · 더보기
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (canGoBack)
                      _heroCircleButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        label: '뒤로가기',
                        onTap: () => oomuBack(context),
                      )
                    else
                      const SizedBox(width: 44, height: 44),
                    if (!widget.isSelf)
                      _heroCircleButton(
                        icon: Icons.more_vert,
                        label: '신고·차단',
                        onTap: () => _showReportBottomSheet(context),
                      )
                    else
                      const SizedBox(width: 44, height: 44),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      // Sticky Bottom Action Bar
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: OomuTokens.s20, vertical: OomuTokens.s12),
          child: widget.isSelf
              ? OomuButton.secondary(
                  label: '프로필 닫기',
                  onPressed: () => Navigator.pop(context),
                )
              : Row(
                  children: [
                    if (_resolvedUid != null && !widget.previewDraft) ...[
                      _bookmarkButton(_resolvedUid!),
                      const SizedBox(width: OomuTokens.s12),
                    ],
                    Expanded(
                      child: OomuButton(
                        label: '대화 시작하기',
                        icon: Icons.chat_bubble_outline,
                        onPressed: () {
                          final activeUid =
                              globalData.currentUserId.value.trim();
                          final isGuest =
                              activeUid.isEmpty || activeUid == 'guest';
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => isGuest
                                  ? const LoginScreen(initialStage: 2)
                                  : const ChatScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _heroCircleButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Material(
            color: OomuTokens.textPrimary.withValues(alpha: 0.35),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(icon, size: 18, color: OomuTokens.surface),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileKeyValueRow(IconData icon, String label, String value,
      {bool isLast = false}) {
    final cleanValue = value.trim();
    final isUnset =
        cleanValue.isEmpty || cleanValue == ProfileOptions.unsetValue;
    return Container(
      padding: const EdgeInsets.symmetric(
          vertical: OomuTokens.s12, horizontal: OomuTokens.s16),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: OomuTokens.border, width: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: OomuTokens.textSecondary),
              const SizedBox(width: OomuTokens.s8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: OomuTokens.fs13,
                  color: OomuTokens.textSecondary,
                  fontWeight: OomuTokens.w500,
                ),
              ),
            ],
          ),
          const SizedBox(width: OomuTokens.s16),
          Expanded(
            child: Text(
              isUnset ? ProfileOptions.unsetValue : cleanValue,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: OomuTokens.fs14,
                color: isUnset ? OomuTokens.textMuted : OomuTokens.textPrimary,
                fontWeight: isUnset ? FontWeight.normal : OomuTokens.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
