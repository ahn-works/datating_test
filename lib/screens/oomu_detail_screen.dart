import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// ignore: unused_import
import 'package:latlong2/latlong.dart';

import '../services/naver_map_service.dart';
import '../services/meetup_application_service.dart';
import '../utils/meetup_member_helper.dart';
import '../utils/meetup_schedule.dart';
import '../ui/oomu_avatar.dart';
import '../ui/oomu_badge.dart';
import '../ui/oomu_button.dart';
import '../ui/oomu_info_row.dart';
import '../ui/oomu_section_header.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tag.dart';
import '../ui/oomu_tokens.dart';
import '../utils/app_image.dart';
import '../utils/global_data.dart';
import '../utils/location_helper.dart';
import '../utils/meetup_distance.dart';
import '../utils/oomu_ui_helpers.dart';
import '../widgets/balanced_text.dart';
import '../widgets/balanced_heading.dart';
import '../widgets/bouncy_tap.dart';
import '../widgets/ugc_action_sheets.dart';
// ignore: unused_import
import '../widgets/interactive_map_popup.dart';
import '../widgets/naver_map_view.dart';
import '../widgets/meetup_participation_action.dart';
import '../widgets/public_space_views.dart';
import 'login_screen.dart';
import '../ui/oomu_login_prompt.dart';
import 'user_profile_screen.dart';
import '../utils/oomu_nav.dart';

/// OOMU 모임 상세 화면 - 디자인 시스템 토큰 및 공통 컴포넌트 100% 적용
/// 상세 호스트 카드의 소개·취미(#38). 호스트 프로필 화면(`users` 문서의
/// `bio`·`hobbies`)과 같은 값을 쓴다. 내가 호스트면 방금 고친 내 프로필 값을
/// 먼저 쓴다. `users.bio` 가 비었을 때만 모임 문서의 `hostBio` 로 넘어간다.
({String bio, List<String> hobbies}) resolveHostIntro({
  Map<String, dynamic>? hostUserDoc,
  Map<String, dynamic>? meetup,
  bool isSelfHost = false,
  String selfBio = '',
  List<String> selfHobbies = const [],
}) {
  String bio = isSelfHost ? selfBio.trim() : '';
  if (bio.isEmpty) bio = (hostUserDoc?['bio'] ?? '').toString().trim();
  if (bio.isEmpty) bio = (meetup?['hostBio'] ?? '').toString().trim();

  List<String> hobbies = isSelfHost
      ? selfHobbies.map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
      : <String>[];
  final rawHobbies = hostUserDoc?['hobbies'];
  if (hobbies.isEmpty && rawHobbies is List) {
    hobbies = rawHobbies
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  return (bio: bio, hobbies: hobbies);
}

class OOMUDetailScreen extends StatefulWidget {
  final Map<String, dynamic>? meetup;
  const OOMUDetailScreen({super.key, this.meetup});

  @override
  State<OOMUDetailScreen> createState() => _OOMUDetailScreenState();
}

class _OOMUDetailScreenState extends State<OOMUDetailScreen> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _meetupChanges;
  bool _isApplying = false;
  final TextEditingController _applyMsgController = TextEditingController();

  bool _isFavorite = false;
  Map<String, dynamic>? _fetchedMeetup;
  bool _isLoadingDoc = false;
  bool _isNotFound = false;

  Map<String, dynamic>? get _effectiveMeetup => _fetchedMeetup ?? widget.meetup;

  // 네이버 지도 좌표 및 실시간 거리
  double? _targetLat;
  double? _targetLng;
  bool _isResolvingLocation = true;
  String _distanceText = '거리 계산 중...';
  int _locationReqId = 0;
  Map<String, dynamic>? _hostUserDoc;
  String? _resolvedHostUid;
  final Map<String, Map<String, dynamic>> _memberUserDocs = {};

  String _formatTitleKeepWords(String? title) {
    return OomuUiHelpers.formatTitle(title, fallback: '취향 모임');
  }

  String _calcRemainingSeats(dynamic memberRaw) {
    return MeetupMemberHelper.calcRemainingSeats(_effectiveMeetup);
  }

  int _getMemberCount(dynamic raw) {
    return MeetupMemberHelper.parseAttendance(_effectiveMeetup);
  }

  @override
  void initState() {
    super.initState();
    final m = widget.meetup;
    final docId = m?['id']?.toString() ?? m?['docId']?.toString();
    final bool hasContent = m != null &&
        (m['title'] != null ||
            m['content'] != null ||
            m['description'] != null);

    if (m == null) {
      _isNotFound = true;
    } else if (docId != null && docId.isNotEmpty && (Firebase.apps.isNotEmpty || !hasContent)) {
      _fetchMeetup(docId);
    } else {
      _isFavorite = globalData.isFavorite(m['id'] ?? m['title']);
      _initLocationState();
      _fetchHostUserDoc();
      _fetchMemberUserDocs();
    }
  }

  Future<void> _fetchMemberUserDocs() async {
    final m = _effectiveMeetup;
    if (m == null || Firebase.apps.isEmpty) return;
    final hostUid =
        (m['hostUid'] ?? m['hostId'] ?? m['creatorId'] ?? '').toString().trim();
    final rawList = (m['members'] is List)
        ? (m['members'] as List)
        : ((m['participantIds'] is List) ? (m['participantIds'] as List) : const []);
    final uids = rawList
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty && s != hostUid)
        .toSet()
        .toList();
    if (uids.isEmpty) return;
    for (final uid in uids) {
      if (_memberUserDocs.containsKey(uid)) continue;
      try {
        final resolved = await OomuUiHelpers.fetchUserOrBotProfile(uid: uid);
        if (resolved != null && mounted) {
          setState(() {
            _memberUserDocs[uid] = resolved.value;
          });
        }
      } catch (err) { debugPrint('[oomu_detail_screen] 실패를 무시했음: $err'); }
    }
  }

  Future<void> _fetchHostUserDoc() async {
    final m = _effectiveMeetup;
    if (m == null || Firebase.apps.isEmpty) return;
    final rawUid =
        (m['hostUid'] ?? m['hostId'] ?? m['creatorId'] ?? '').toString().trim();
    final rawName = (m['host'] ?? m['hostName'] ?? '').toString().trim();
    try {
      final resolved = await OomuUiHelpers.fetchUserOrBotProfile(
        uid: rawUid,
        nickname: rawName,
      );
      if (resolved != null && mounted) {
        setState(() {
          _hostUserDoc = resolved.value;
          _resolvedHostUid = resolved.key;
        });
      }
    } catch (e) {
      debugPrint('[OOMUDetailScreen] host user doc fetch error: $e');
    }
  }

  void _fetchMeetup(String docId) {
    _meetupChanges?.cancel();
    _isLoadingDoc = true;
    _isNotFound = false;
    void unavailable() {
      if (mounted) setState(() { _isLoadingDoc = false; _isNotFound = true; });
    }
    if (Firebase.apps.isEmpty) { unavailable(); return; }
    _meetupChanges = FirebaseFirestore.instance.collection('meetups').doc(docId).snapshots().listen((doc) {
      if (!mounted) return;
      final data = doc.data();
      if (data == null) { unavailable(); return; }
      final previous = _fetchedMeetup;
      setState(() {
        _fetchedMeetup = {...data, 'id': doc.id};
        _isLoadingDoc = false;
        _isNotFound = false;
        _isFavorite = globalData.isFavorite(doc.id);
      });
      if (previous == null || previous['id'] != doc.id || previous['location'] != data['location'] || previous['lat'] != data['lat'] || previous['lng'] != data['lng']) _initLocationState();
      if (previous == null || previous['id'] != doc.id || previous['hostUid'] != data['hostUid']) _fetchHostUserDoc();
      _fetchMemberUserDocs();
    }, onError: (Object e) { debugPrint('모임 조회 실패: $e'); unavailable(); });
  }

  @override
  void didUpdateWidget(covariant OOMUDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.meetup != widget.meetup) {
      _meetupChanges?.cancel();
      final m = widget.meetup;
      final docId = m?['id']?.toString() ?? m?['docId']?.toString();
      final bool hasContent = m != null &&
          (m['title'] != null ||
              m['content'] != null ||
              m['description'] != null);
      if (m == null) {
        setState(() {
          _isNotFound = true;
          _fetchedMeetup = null;
        });
      } else if (docId != null && docId.isNotEmpty && (Firebase.apps.isNotEmpty || !hasContent)) {
        _fetchMeetup(docId);
      } else {
        _fetchedMeetup = null;
        _hostUserDoc = null;
        _resolvedHostUid = null;
        _isLoadingDoc = false;
        _isNotFound = false;
        _isFavorite = globalData.isFavorite(m['id'] ?? m['title']);
        _initLocationState();
        _fetchHostUserDoc();
        _fetchMemberUserDocs();
      }
    }
  }

  @override
  void dispose() {
    _meetupChanges?.cancel();
    _applyMsgController.dispose();
    super.dispose();
  }

  Future<void> _initLocationState() async {
    final int reqId = ++_locationReqId;
    final meetupId = (_effectiveMeetup?['id'] ?? '').toString();
    final isUnverifiedBot = meetupId.startsWith('bot_auto_') || meetupId.startsWith('spot_');
    final saved = isUnverifiedBot
        ? null
        : OomuUiHelpers.extractValidCoords(_effectiveMeetup);

    if (saved != null) {
      if (mounted) {
        setState(() {
          _targetLat = saved.lat;
          _targetLng = saved.lng;
          _isResolvingLocation = false;
          _distanceText = '거리 계산 중...';
        });
      }
      final dist = await MeetupDistance.textFromCurrent(
          saved.lat, saved.lng);
      if (!mounted || reqId != _locationReqId) return;
      setState(() {
        _distanceText = dist;
      });
      unawaited(_askLocationThenRefresh(saved.lat, saved.lng, reqId));
      return;
    }

    if (mounted) {
      setState(() {
        _targetLat = null;
        _targetLng = null;
        _isResolvingLocation = true;
        _distanceText = '거리 계산 중...';
      });
    }

    final loc = (_effectiveMeetup?['location'] ?? '').toString().trim();
    if (loc.isEmpty) {
      if (!mounted || reqId != _locationReqId) return;
      setState(() {
        _targetLat = null;
        _targetLng = null;
        _isResolvingLocation = false;
        _distanceText = '거리 정보 없음';
      });
      return;
    }

    try {
      final verified = await NaverMapService.resolveVerifiedPlace(loc);
      if (!mounted || reqId != _locationReqId) return;

      final finalLat = verified?.hasValidCoords == true ? verified!.lat : null;
      final finalLng = verified?.hasValidCoords == true ? verified!.lng : null;

      if (finalLat != null && finalLng != null) {
        setState(() {
          _targetLat = finalLat;
          _targetLng = finalLng;
          _isResolvingLocation = false;
        });
        final dist = await MeetupDistance.textFromCurrent(
            finalLat, finalLng);
        if (!mounted || reqId != _locationReqId) return;
        setState(() {
          _distanceText = dist;
        });
        unawaited(_askLocationThenRefresh(finalLat, finalLng, reqId));
      } else {
        setState(() {
          _targetLat = null;
          _targetLng = null;
          _isResolvingLocation = false;
          _distanceText = '거리 정보 없음';
        });
      }
    } catch (_) {
      if (!mounted || reqId != _locationReqId) return;
      setState(() {
        _targetLat = null;
        _targetLng = null;
        _isResolvingLocation = false;
        _distanceText = '거리 정보 없음';
      });
    }
  }

  /// 위치 권한이 아직 정해지지 않았으면 한 번 요청하고, 허용되면 내 위치 기준 거리로 다시 계산한다.
  /// 먼저 동네 기준 거리를 보여 준 뒤 요청하므로, 권한 창이 떠 있는 동안에도 화면이 멈추지 않는다.
  Future<void> _askLocationThenRefresh(double lat, double lng, int reqId) async {
    final granted = await LocationHelper.requestPermissionIfUndecided();
    if (!granted || !mounted || reqId != _locationReqId) return;
    final dist = await MeetupDistance.textFromCurrent(lat, lng);
    if (!mounted || reqId != _locationReqId) return;
    setState(() {
      _distanceText = dist;
    });
  }

  /// 비로그인 상태에서 참여 신청을 눌렀을 때: 로그인 안내 시트 → 로그인 화면.
  /// 이메일 로그인에 성공하면 이 상세 화면으로 돌아온다. 소셜 로그인(페이지를 벗어나는 방식)은 확인 전.
  Future<void> _promptLoginForApply(BuildContext context) async {
    final go = await OomuSheet.confirm(
      context,
      title: '로그인이 필요한 서비스예요',
      message: '모임에 참여 신청을 하려면 먼저 로그인해 주세요.',
      confirmLabel: '로그인하기',
      cancelLabel: '둘러보기',
      confirmColor: OomuTokens.coral,
    );
    if (!go || !context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const LoginScreen(popOnSuccess: true),
      ),
    );
  }

  Future<void> _promptLoginForFavorite() =>
      promptLogin(context, message: '모임을 찜하려면 먼저 로그인해 주세요.');

  // 찜 저장이 거절되면 하트를 원래대로 돌리고 알린다(#31).
  Future<void> _syncFavoriteResult(Future<bool> saving) async {
    final ok = await saving;
    if (ok || !mounted) return;
    setState(() {
      _isFavorite = globalData
          .isFavorite((_effectiveMeetup?['id'] ?? _effectiveMeetup?['title'])?.toString());
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('저장하지 못했어요. 잠시 후 다시 해 주세요.'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  // 참여 신청 바텀시트 (OomuSheet 표준 컴포넌트 적용)
  void _showApplicationBottomSheet(BuildContext context) {
    // 마감 안내가 로그인 안내보다 먼저다(#50). 조용히 return 하면 눌러도 반응이 없어 보인다.
    if (MeetupMemberHelper.isClosed(_effectiveMeetup)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('모집이 마감됐어요'),
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    // 비로그인이면 신청 시트 대신 로그인 안내 (#33)
    if (globalData.isGuest) {
      _promptLoginForApply(context);
      return;
    }
    HapticFeedback.lightImpact();
    bool withFriend = false;
    OomuSheet.show(
      context: context,
      shieldPlatformViews: true, // 밑의 지도가 클릭을 가로채지 않게(#276)
      builder: (ctx) {
        String? applyError;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return OomuSheet(
              scrollable: true,
              title: '참여 신청 메시지',
              subtitle: '모임장에게 간단한 자기소개나 인사말을 남겨주세요!',
              trailing: IconButton(
                icon: const Icon(Icons.close,
                    color: OomuTokens.textSecondary, size: 20),
                onPressed: () => Navigator.pop(ctx),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    OomuTokens.s20, OomuTokens.s16, OomuTokens.s20, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (applyError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(OomuTokens.s12),
                        decoration: BoxDecoration(
                          color: OomuTokens.error.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(OomuTokens.r8),
                        ),
                        child: Text(
                          applyError!,
                          style: const TextStyle(
                            color: OomuTokens.error,
                            fontSize: OomuTokens.fs13,
                            fontWeight: OomuTokens.w600,
                            fontFamily: OomuTokens.fontFamily,
                          ),
                        ),
                      ),
                      const SizedBox(height: OomuTokens.s12),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: OomuTokens.s16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: TextField(
                        controller: _applyMsgController,
                        maxLines: 4,
                        style: const TextStyle(
                          color: OomuTokens.textPrimary,
                          fontSize: OomuTokens.fs14,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                        decoration: const InputDecoration(
                          hintText:
                              '예) 안녕하세요! 주말에 가볍게 이야기 나누며 함께하고 싶어 신청합니다 :)',
                          hintStyle: TextStyle(
                            color: OomuTokens.textMuted,
                            fontSize: OomuTokens.fs14,
                            fontFamily: OomuTokens.fontFamily,
                          ),
                          border: InputBorder.none,
                          contentPadding:
                              EdgeInsets.symmetric(vertical: OomuTokens.s12),
                        ),
                      ),
                    ),
                    const SizedBox(height: OomuTokens.s12),

                    // 여성 안심 동반 참석(+1) 옵션
                    InkWell(
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                      onTap: () =>
                          setModalState(() => withFriend = !withFriend),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: OomuTokens.s12,
                            vertical: OomuTokens.s12),
                        decoration: BoxDecoration(
                          color: withFriend
                              ? OomuTokens.surface
                              : OomuTokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(OomuTokens.r12),
                          border: Border.all(
                              color: withFriend
                                  ? OomuTokens.coral
                                  : OomuTokens.border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.group_add_rounded,
                              color: withFriend
                                  ? OomuTokens.coral
                                  : OomuTokens.textSecondary,
                              size: 20,
                            ),
                            const SizedBox(width: OomuTokens.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '지인 1명과 함께 가기 (+1 동반)',
                                    style: TextStyle(
                                      fontWeight: OomuTokens.w700,
                                      fontSize: OomuTokens.fs14,
                                      color: OomuTokens.textPrimary,
                                      fontFamily: OomuTokens.fontFamily,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    withFriend
                                        ? '동반 참석(+1)으로 신청됩니다'
                                        : '낯선 모임이 처음이라면 지인과 함께 참석해 보세요!',
                                    style: TextStyle(
                                      color: withFriend
                                          ? OomuTokens.coral
                                          : OomuTokens.textSecondary,
                                      fontSize: OomuTokens.fs12,
                                      fontWeight: withFriend
                                          ? OomuTokens.w700
                                          : OomuTokens.w400,
                                      fontFamily: OomuTokens.fontFamily,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Checkbox(
                              value: withFriend,
                              onChanged: (val) => setModalState(
                                  () => withFriend = val ?? false),
                              activeColor: OomuTokens.coral,
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(OomuTokens.r8 / 2)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: OomuTokens.s20),

                    OomuButton(
                      label: '신청서 전송하기',
                      size: OomuButtonSize.medium,
                      variant: OomuButtonVariant.primary,
                      isLoading: _isApplying,
                      onPressed: () async {
                        final id = _effectiveMeetup?['id']?.toString();
                        if (id == null || id.isEmpty || Firebase.apps.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('실제 모임 정보를 확인한 뒤 신청할 수 있어요.')),
                          );
                          return;
                        }
                        setState(() => _isApplying = true);
                        setModalState(() => applyError = null);
                        try {
                          await MeetupApplicationService.request(
                              id, _applyMsgController.text,
                              withFriend: withFriend);
                          if (!mounted) return;
                          if (ctx.mounted) Navigator.pop(ctx);
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                                content: Text('신청이 저장됐어요. 모임장의 승인을 기다려 주세요.')),
                          );
                        } catch (e) {
                          final msg = e is StateError
                              ? e.message.toString()
                              : '신청을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.';
                          if (ctx.mounted) {
                            setModalState(() => applyError = msg);
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(msg)),
                            );
                          } else if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text(msg)),
                            );
                          }
                        } finally {
                          if (mounted) setState(() => _isApplying = false);
                          if (ctx.mounted) setModalState(() {});
                        }
                      },
                    ),
                    const SizedBox(height: OomuTokens.s12),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 모임 신고 바텀시트
  void _showMeetupReportBottomSheet(BuildContext context) {
    OomuSheet.show(
      context: context,
      shieldPlatformViews: true, // 밑의 지도가 클릭을 가로채지 않게(#276)
      builder: (ctx) {
        return OomuSheet(
          scrollable: true,
          title: '모임 신고 및 안심 센터',
          subtitle: '부적절한 목적이나 스팸성 모임을 신고합니다',
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: OomuTokens.s16, vertical: OomuTokens.s8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.report_problem_outlined,
                        color: OomuTokens.error),
                    title: const Text('이 모임 신고하기',
                        style: TextStyle(
                            fontWeight: OomuTokens.w700,
                            fontFamily: OomuTokens.fontFamily)),
                    subtitle: const Text('허위 정보, 부적절한 만남 유도 등을 신고합니다',
                        style: TextStyle(
                            fontSize: OomuTokens.fs12,
                            color: OomuTokens.textSecondary,
                            fontFamily: OomuTokens.fontFamily)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showReportReasonDialog(context);
                    },
                  ),
                  if (_blockableHost() != null)
                    ListTile(
                      leading: const Icon(Icons.block_rounded,
                          color: OomuTokens.error),
                      title: const Text('이 모임장 차단하기',
                          style: TextStyle(
                              fontWeight: OomuTokens.w700,
                              fontFamily: OomuTokens.fontFamily)),
                      subtitle: const Text('이 모임장의 모임과 대화가 숨겨져요',
                          style: TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary,
                              fontFamily: OomuTokens.fontFamily)),
                      onTap: () {
                        Navigator.pop(ctx);
                        final host = _blockableHost()!;
                        UgcActionSheets.showBlockConfirmDialog(
                          context: context,
                          userName: host.name,
                          userId: host.uid,
                          onUserBlocked: () {
                            if (context.mounted) oomuBack(context);
                          },
                        );
                      },
                    ),
                  const SizedBox(height: OomuTokens.s16),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 차단할 수 있는 모임장(내가 모임장이 아니고, 이름이나 계정 번호를 알 때). 없으면 null.
  ({String uid, String name})? _blockableHost() {
    final m = _effectiveMeetup;
    if (m == null) return null;
    final uid = (m['hostUid'] ?? m['hostId'] ?? m['creatorId'] ?? m['userId'] ?? '')
        .toString()
        .trim();
    final name = (m['host'] ?? m['hostName'] ?? '').toString().trim();
    if (uid.isNotEmpty && uid == globalData.activeUserId) return null;
    if (uid.isEmpty && name.isEmpty) return null;
    return (uid: uid == 'guest' ? '' : uid, name: name.isEmpty ? '모임장' : name);
  }

  void _showReportReasonDialog(BuildContext context) {
    final reasons = ['부적절한 만남 유도', '스팸 및 상업적 홍보', '위험 및 불법적인 내용', '허위 정보 / 사칭'];
    OomuSheet.show(
      context: context,
      shieldPlatformViews: true, // 밑의 지도가 클릭을 가로채지 않게(#276)
      builder: (ctx) => OomuSheet(
        scrollable: true,
        title: '신고 사유를 선택해 주세요',
        child: Padding(
          padding: const EdgeInsets.only(bottom: OomuTokens.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons
                .map((r) => ListTile(
                      title: Text(r,
                          style: const TextStyle(
                              fontSize: OomuTokens.fs14,
                              fontFamily: OomuTokens.fontFamily,
                              color: OomuTokens.textPrimary)),
                      trailing: const Icon(Icons.chevron_right_rounded,
                          size: 20, color: OomuTokens.textMuted),
                      onTap: () async {
                        Navigator.pop(ctx);
                        final m = _effectiveMeetup ?? const <String, dynamic>{};
                        final sent = await globalData.submitReport(
                          targetType: '모임',
                          targetId: (m['id'] ?? m['title'] ?? '').toString(),
                          targetUser: (m['host'] ?? m['hostName'] ?? '').toString(),
                          reason: r,
                          detail: (m['title'] ?? '').toString(),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(sent
                                ? '운영진에게 접수됐어요. 24시간 내 검토 후 조치할게요.'
                                : '신고를 보내지 못했어요. 잠시 후 다시 해주세요.'),
                            backgroundColor:
                                sent ? OomuTokens.verified : OomuTokens.error,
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

  List<String> _extractHostPraiseTags(Map<String, dynamic>? m) {
    if (m == null) return const [];
    final raw = m['praiseTags'] ?? m['hostBadges'];
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingDoc) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: OomuTokens.textPrimary),
            onPressed: () => oomuBack(context),
          ),
          title: const Text('모임 상세',
              style: TextStyle(
                  color: OomuTokens.textPrimary,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.bold)),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: OomuTokens.coral),
        ),
      );
    }

    if (_isNotFound || _effectiveMeetup == null) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: OomuTokens.textPrimary),
            onPressed: () => oomuBack(context),
          ),
          title: const Text('모임 상세',
              style: TextStyle(
                  color: OomuTokens.textPrimary,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.bold)),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.search_off_rounded,
                  size: 64,
                  color: OomuTokens.textSecondary.withValues(alpha: 0.5)),
              const SizedBox(height: 16),
              const Text(
                '모임을 찾을 수 없어요',
                style: TextStyle(
                    fontSize: OomuTokens.fs16,
                    fontWeight: FontWeight.bold,
                    color: OomuTokens.textPrimary),
              ),
              const SizedBox(height: 8),
              const Text(
                '삭제되었거나 존재하지 않는 모임입니다.',
                style: TextStyle(fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final meetup = _effectiveMeetup!;
    final hostUid = (meetup['hostId'] ??
            meetup['hostUid'] ??
            meetup['creatorId'] ??
            meetup['userId'] ??
            '')
        .toString();
    final hostName = (meetup['host'] ?? meetup['hostName'] ?? '').toString();
    if (globalData.isTargetBlocked(uid: hostUid, nickname: hostName)) {
      return Scaffold(
        backgroundColor: OomuTokens.background,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: OomuTokens.textPrimary),
            onPressed: () => oomuBack(context),
          ),
          title: const Text('모임 상세',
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
              const SizedBox(height: 16),
              const Text(
                '차단한 사용자의 모임입니다.',
                style: TextStyle(
                    fontSize: OomuTokens.fs16,
                    fontWeight: FontWeight.bold,
                    color: OomuTokens.textPrimary),
              ),
              const SizedBox(height: 8),
              const Text(
                '차단 관리 메뉴에서 언제든지 차단을 해제할 수 있습니다.',
                style: TextStyle(fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final locName = (meetup['location'] ?? '장소 정보 없음').toString();
    final bool isSelfHost = hostUid.isNotEmpty &&
        hostUid != 'guest' &&
        hostUid == globalData.activeUserId;
    final double? hostManner = isSelfHost
        ? (OomuUiHelpers.parseMannerValue(globalData.temperature.value) ??
            (_hostUserDoc != null
                ? OomuUiHelpers.parseMannerTemp(_hostUserDoc!)
                : null) ??
            OomuUiHelpers.parseMannerTemp(meetup))
        : (_hostUserDoc != null
            ? (OomuUiHelpers.parseMannerTemp(_hostUserDoc!) ??
                OomuUiHelpers.parseMannerTemp(meetup))
            : OomuUiHelpers.parseMannerTemp(meetup));
    final bool isHostVerified = OomuUiHelpers.resolveVerified(
      _hostUserDoc,
      meetup,
      isSelf: isSelfHost,
    );
    final List<String> praiseTags = _extractHostPraiseTags(meetup);
    final bool hasResolvedCoords = _targetLat != null && _targetLng != null;
    final bool isDistanceUnknown = _distanceText == '거리 정보 없음' ||
        _distanceText == '거리 확인 불가' ||
        _distanceText == '거리 계산 중...';
    final costLabel = OomuUiHelpers.formatMeetupCost(
      meetup['fee'] ?? meetup['cost'] ?? meetup['price'],
    );
    final categoryLabel =
        (meetup['category'] ?? meetup['mainCategory'] ?? '일상 & 푸드').toString();
    // 다른 날 모임에 '오늘 번개'가 붙어 보이지 않게 표시용 이름만 바꾼다(지적 5번).
    final categoryDisplay = MeetupSchedule.displayCategory(categoryLabel,
        startsAt: MeetupSchedule.startOf(meetup));
    final dateStr =
        (meetup['date'] ?? meetup['schedule'] ?? '').toString().trim();
    final memberCount = _getMemberCount(meetup['members']);
    final maxCapacity = MeetupMemberHelper.parseCapacity(meetup);

    return Scaffold(
      backgroundColor: OomuTokens.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 1. 커버 이미지 (높이 240, 하단 스크림, 상단 반투명 원형 40dp 버튼 / 48dp 터치 타깃)
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            stretch: true,
            backgroundColor: OomuTokens.surface,
            surfaceTintColor: OomuTokens.surface,
            elevation: 0,
            leading: Center(
              child: BouncyTap(
                scaleDown: 0.90,
                onTap: () => oomuBack(context),
                child: Container(
                  width: 40,
                  height: 40,
                  constraints: const BoxConstraints(
                      minWidth: OomuTokens.touchTargetMin,
                      minHeight: OomuTokens.touchTargetMin),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.arrow_back,
                      color: Colors.white, size: 20),
                ),
              ),
            ),
            actions: [
              Center(
                child: BouncyTap(
                  scaleDown: 0.88,
                  onHaptic: OomuHaptics.light,
                  onTap: () {
                    // 비로그인이면 찜하지 않고 로그인 안내(#31)
                    if (globalData.isGuest) {
                      _promptLoginForFavorite();
                      return;
                    }
                    setState(() => _isFavorite = !_isFavorite);
                    if (_effectiveMeetup != null) {
                      _syncFavoriteResult(globalData.toggleFavorite(_effectiveMeetup!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(_isFavorite
                              ? '찜한 모임에 추가됐어요'
                              : '찜한 모임에서 제거됐어요'),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    }
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    constraints: const BoxConstraints(
                        minWidth: OomuTokens.touchTargetMin,
                        minHeight: OomuTokens.touchTargetMin),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: _isFavorite ? OomuTokens.coral : Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: OomuTokens.s8),
              Center(
                child: Tooltip(
                  message: '모임 신고',
                  child: BouncyTap(
                    scaleDown: 0.90,
                    onTap: () => _showMeetupReportBottomSheet(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      constraints: const BoxConstraints(
                          minWidth: OomuTokens.touchTargetMin,
                          minHeight: OomuTokens.touchTargetMin),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.more_vert_rounded,
                          color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: OomuTokens.s12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [StretchMode.zoomBackground],
              background: Stack(
                fit: StackFit.expand,
                children: [
                  appNetImage(
                    (_effectiveMeetup != null &&
                            _effectiveMeetup!['imageUrl'] != null)
                        ? _effectiveMeetup!['imageUrl']
                        : 'assets/images/cover_food.jpg',
                    fit: BoxFit.cover,
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.35),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. 메인 컨텐츠 시트 (방향 1: 따뜻한 미니멀 소셜 표준)
          SliverToBoxAdapter(
            child: Container(
              transform: Matrix4.translationValues(0, -24, 0),
              decoration: const BoxDecoration(
                color: OomuTokens.surface,
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(OomuTokens.r24)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.s20, vertical: OomuTokens.s24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A. 키커 (카테고리 · 지역) & 뱃지
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: OomuTokens.s8,
                      runSpacing: OomuTokens.s6,
                      children: [
                        Text(
                          '$categoryDisplay${locName.isNotEmpty && locName != "장소 정보 없음" ? " · $locName" : ""}',
                          style: const TextStyle(
                            fontSize: OomuTokens.fs13,
                            color: OomuTokens.textTertiary,
                            fontWeight: OomuTokens.w500,
                            fontFamily: OomuTokens.fontFamily,
                          ),
                        ),
                        if (_effectiveMeetup?['isFemaleOnly'] == true)
                          const OomuBadge.coral(
                            label: '여성 전용',
                          ),
                        OomuUiHelpers.buildStatusBadge(
                          isClosed:
                              MeetupMemberHelper.isClosed(_effectiveMeetup),
                        ),
                      ],
                    ),
                    const SizedBox(height: OomuTokens.s8),

                    // B. 제목 (22sp w700 ink) — 어절 경계 줄바꿈("카/페 투어" 방지)
                    BalancedHeading(
                      _formatTitleKeepWords(
                          _effectiveMeetup?['title']?.toString()),
                      style: const TextStyle(
                        color: OomuTokens.textPrimary,
                        fontSize: OomuTokens.fs22,
                        fontWeight: OomuTokens.w700,
                        height: 1.35,
                        fontFamily: OomuTokens.fontFamily,
                      ),
                    ),
                    const SizedBox(height: OomuTokens.s20),

                    // C. 핵심 정보 (13년차 시니어 디자이너 표준 카드형 정보 렌더링)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: Column(
                        children: [
                          if (dateStr.isNotEmpty)
                            OomuInfoRow(
                              icon: Icons.calendar_today_rounded,
                              label: '일시',
                              value: dateStr,
                            ),
                          if (locName.isNotEmpty && locName != '장소 정보 없음')
                            OomuInfoRow(
                              icon: Icons.location_on_rounded,
                              label: '장소',
                              value: locName,
                            ),
                          if (_targetLat != null && _targetLng != null)
                            NearbyParkingRow(
                                lat: _targetLat!, lng: _targetLng!),
                          if (maxCapacity > 0 || memberCount > 0)
                            OomuInfoRow(
                              icon: Icons.group_outlined,
                              label: '인원',
                              value:
                                  '${MeetupMemberHelper.formatMembersLabel(_effectiveMeetup)}명',
                            ),
                          if (costLabel.isNotEmpty &&
                              costLabel != '비용 안내 확인 필요')
                            OomuInfoRow(
                              icon: Icons.payments_outlined,
                              label: '비용',
                              value: costLabel,
                            ),
                        ],
                      ),
                    ),
                    const Divider(
                        color: OomuTokens.border, height: 36, thickness: 1),

                    // D. 호스트 카드 (박스 안 박스 없이 평면 직접 배치)
                    _buildHostCard(hostManner, isHostVerified, praiseTags),
                    const Divider(
                        color: OomuTokens.border, height: 36, thickness: 1),

                    // E. 모임 소개 (상자 테두리 없이 클린 바디 텍스트)
                    const OomuSectionHeader(
                        title: '모임 소개', padding: EdgeInsets.zero),
                    const SizedBox(height: OomuTokens.s12),
                    Text(
                      (_effectiveMeetup?['description']
                                  ?.toString()
                                  .trim()
                                  .isNotEmpty ==
                              true)
                          ? _effectiveMeetup!['description'].toString()
                          : '아직 모임 소개가 없어요. 참여 전 모임장에게 내용을 확인해 주세요.',
                      style: const TextStyle(
                        fontSize: OomuTokens.fs15,
                        height: 1.6,
                        color: OomuTokens.textBody,
                        fontFamily: OomuTokens.fontFamily,
                      ),
                    ),
                    const Divider(
                        color: OomuTokens.border, height: 36, thickness: 1),

                    // F. 지도·길찾기 (중립 아웃라인 보조 버튼 + 중립 회색 한 줄 위치 안내)
                    OomuSectionHeader(
                      title: '모임 장소 & 지도',
                      padding: EdgeInsets.zero,
                      action: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                        decoration: BoxDecoration(
                          color: OomuTokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(OomuTokens.r8),
                          // 녹색은 인증 표시에만 쓴다. 거리는 회색 정보 배지로 둔다(지적 2번).
                          border: Border.all(color: OomuTokens.border),
                        ),
                        child: Text(
                          _distanceText,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: OomuTokens.fs12,
                            fontWeight: OomuTokens.w600,
                            color: isDistanceUnknown
                                ? OomuTokens.textMuted
                                : OomuTokens.textSecondary,
                            fontFamily: OomuTokens.fontFamily,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: OomuTokens.s12),
                    _buildMapSection(hasResolvedCoords, locName),
                    const SizedBox(height: OomuTokens.s32),

                    // G. 참여 멤버 (고품격 헤더 배지 + 아바타 스택 + 신뢰 인디케이터)
                    OomuSectionHeader(
                      title: '참여 멤버',
                      padding: EdgeInsets.zero,
                      action: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            memberCount > 0
                                ? '$memberCount명 참여 중'
                                : '참여 인원 확인 필요',
                            style: const TextStyle(
                              fontSize: OomuTokens.fs13,
                              color: OomuTokens.textPrimary,
                              fontWeight: OomuTokens.w700,
                              fontFamily: OomuTokens.fontFamily,
                            ),
                          ),
                          if (maxCapacity > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                // 남은 자리 표시는 중립색(코랄 남용 방지)
                                color: OomuTokens.surfaceMuted,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.rPill),
                                border: Border.all(
                                    color: OomuTokens.border),
                              ),
                              child: Text(
                                '${_calcRemainingSeats(_effectiveMeetup?['members'])} · 정원 $maxCapacity명',
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  color: OomuTokens.textBody,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: OomuTokens.fontFamily,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OomuTokens.s12),
                    Column(
                      children: () {
                        final List<Widget> cards = [];
                        final hostName =
                            (_effectiveMeetup?['host'] ?? '호스트').toString();
                        // 호스트가 members 배열에도 들어 있어 중복 표시되는 것을 막기 위해
                        // 실제 해석된 호스트 uid와 표시 이름을 함께 기준으로 쓴다(백엔드 불변).
                        final String hostResolvedUid =
                            (_resolvedHostUid ?? '').toString().trim();
                        final String hostDisplayName = (_hostUserDoc?['nickname'] ??
                                _hostUserDoc?['name'] ??
                                hostName)
                            .toString()
                            .trim();
                        // 대표님 결정(12/08): '참여 멤버' 목록에 호스트도 맨 위에 같이 보인다
                        // (헤더의 'N명 참여 중' 과 목록 수가 맞는다). 아래 반복문은 호스트를 뺀 참여자만 그린다.
                        // 사람별로 uid·사진·이름을 짝지어 받는다(#16). members·memberAvatars 는
                        // 호스트가 0번이라 번호끼리 그대로 쓰면 호스트 사진이 참여자 카드에 쓰이고
                        // 사진 배열 길이로 카드 수를 정하면 같은 사람 카드가 하나 더 생긴다.
                        final nonHostMembers = MeetupMemberHelper.nonHostMembers(
                            _effectiveMeetup,
                            hostResolvedUid: hostResolvedUid);

                        final int expectedNonHost =
                            memberCount > 1 ? memberCount - 1 : 0;
                        int targetNonHostCount = nonHostMembers.length;
                        if (expectedNonHost > targetNonHostCount) {
                          targetNonHostCount = expectedNonHost;
                        }

                        final hostEntry = MeetupMemberHelper.hostMember(
                            _effectiveMeetup,
                            hostResolvedUid: hostResolvedUid);
                        if (hostEntry != null) {
                          final hostDoc = _hostUserDoc;
                          cards.add(Padding(
                            padding: const EdgeInsets.only(top: OomuTokens.s8),
                            child: _buildMemberProfileCard(
                              isHost: true,
                              name: hostDisplayName,
                              avatarUrl: (hostDoc?['avatarUrl'] ??
                                      hostDoc?['photoUrl'] ??
                                      hostEntry.avatar)
                                  .toString()
                                  .trim(),
                              userId: hostEntry.uid,
                              manner: hostDoc != null
                                  ? OomuUiHelpers.parseMannerTemp(hostDoc)
                                  : null,
                              age: hostDoc?['age']?.toString(),
                              job: hostDoc?['job']?.toString(),
                              dong: (hostDoc?['location'] ?? hostDoc?['address'])
                                  ?.toString(),
                              bio: hostDoc?['bio']?.toString(),
                              verified: hostDoc != null
                                  ? OomuUiHelpers.resolveVerified(hostDoc, null)
                                  : false,
                            ),
                          ));
                        }

                        final Set<String> seenMemberKeys = {};
                        for (int i = 0;
                            i < targetNonHostCount && i < 8;
                            i++) {
                          final nonHost =
                              i < nonHostMembers.length ? nonHostMembers[i] : null;
                          final memberUid = nonHost?.uid;
                          final memberDoc = memberUid != null
                              ? _memberUserDocs[memberUid]
                              : null;
                          final resolvedAvatar = (memberDoc?['avatarUrl'] ??
                                  memberDoc?['photoUrl'] ??
                                  nonHost?.avatar ??
                                  '')
                              .toString()
                              .trim();
                          final String fallbackName = (nonHost?.name ?? '').trim();
                          final resolvedName = (memberDoc?['nickname'] ??
                                  memberDoc?['name'] ??
                                  (fallbackName.isNotEmpty
                                      ? fallbackName
                                      : '참여 이웃 ${i + 1}'))
                              .toString()
                              .trim();
                          // 호스트가 members 에 섞여 중복되거나, 같은 멤버가 두 번
                          // 들어온 경우 카드로 다시 그리지 않는다(백엔드 불변, 표시만 정정).
                          if (hostDisplayName.isNotEmpty &&
                              resolvedName == hostDisplayName) {
                            continue;
                          }
                          final String dedupeKey = (memberUid != null &&
                                  memberUid.isNotEmpty)
                              ? 'uid:$memberUid'
                              : 'name:$resolvedName';
                          if (!seenMemberKeys.add(dedupeKey)) continue;
                          cards.add(Padding(
                            padding: const EdgeInsets.only(top: OomuTokens.s8),
                            child: _buildMemberProfileCard(
                              isHost: false,
                              name: resolvedName,
                              avatarUrl: resolvedAvatar,
                              userId: memberUid,
                              manner: memberDoc != null
                                  ? OomuUiHelpers.parseMannerTemp(memberDoc)
                                  : null,
                              age: memberDoc?['age']?.toString(),
                              job: memberDoc?['job']?.toString(),
                              dong: (memberDoc?['location'] ??
                                      memberDoc?['address'])
                                  ?.toString(),
                              bio: memberDoc?['bio']?.toString(),
                              verified: memberDoc != null
                                  ? OomuUiHelpers.resolveVerified(
                                      memberDoc, null)
                                  : false,
                            ),
                          ));
                        }
                        if (cards.length <= (hostEntry != null ? 1 : 0)) {
                          cards.add(
                            Container(
                              width: double.infinity,
                              margin:
                                  const EdgeInsets.only(top: OomuTokens.s8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: OomuTokens.s16,
                                  vertical: OomuTokens.s16),
                              decoration: BoxDecoration(
                                color: OomuTokens.surfaceMuted,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r16),
                              ),
                              child: const Text(
                                '아직 호스트 외 참여자가 없어요. 첫 참여자가 되어보세요.',
                                style: TextStyle(
                                  fontSize: OomuTokens.fs13,
                                  fontWeight: OomuTokens.w500,
                                  color: OomuTokens.textSecondary,
                                  fontFamily: OomuTokens.fontFamily,
                                ),
                              ),
                            ),
                          );
                        }
                        return cards;
                      }(),
                    ),
                    const SizedBox(height: OomuTokens.s8),
                    const Row(
                      children: [
                        Icon(Icons.check_circle_rounded,
                            size: 14, color: OomuTokens.verified),
                        SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '호스트 승인 후 단톡방 입장 · 매너온도 36.5°C 이상 이웃',
                            style: TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary,
                              fontWeight: OomuTokens.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),

                    // H. 안심 클린 모임 준수 가이드 및 신고 (1px 초미세 테두리 프리미엄 카드)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r14),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.verified_user_rounded,
                              size: 18, color: OomuTokens.textSecondary),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '2030 클린 모임 안전 수칙 준수',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs13,
                                    fontWeight: FontWeight.w700,
                                    color: OomuTokens.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  '부적절한 언행이나 연락처 요구 시 즉시 제재됩니다.',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs11,
                                    color: OomuTokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              _showMeetupReportBottomSheet(context);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(OomuTokens.r8),
                                border: Border.all(color: OomuTokens.border),
                              ),
                              child: const Text(
                                '신고·차단',
                                style: TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  color: OomuTokens.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OomuTokens.s24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),

      // 3. 하단 고정 CTA 바 (방향 1: 플랫 서피스 + 1px 디바이더)
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: OomuTokens.s16, vertical: OomuTokens.s12),
        decoration: const BoxDecoration(
          color: OomuTokens.surface,
          border: Border(top: BorderSide(color: OomuTokens.border, width: 1.0)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            // 참여 버튼 아래에 '신청 취소·모임 나가기' 글자 버튼이 붙어도 찜 버튼은 버튼 높이에 맞춰 위쪽에 둔다(#258)
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 52x52 찜 버튼
              BouncyTap(
                scaleDown: 0.90,
                onHaptic: OomuHaptics.light,
                onTap: () {
                  // 비로그인이면 찜하지 않고 로그인 안내(#31)
                  if (globalData.isGuest) {
                    _promptLoginForFavorite();
                    return;
                  }
                  setState(() => _isFavorite = !_isFavorite);
                  if (_effectiveMeetup != null) {
                    _syncFavoriteResult(globalData.toggleFavorite(_effectiveMeetup!));
                  }
                },
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: OomuTokens.surface,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                    border: Border.all(color: OomuTokens.lineStrong),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    _isFavorite
                        ? Icons.favorite
                        : Icons.favorite_border_rounded,
                    color: _isFavorite
                        ? OomuTokens.coral
                        : OomuTokens.textSecondary,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: OomuTokens.s12),

              // 52dp 신청 액션 버튼 (정원 마감, 신청 완료, 호스트 상태 대응)
              Expanded(
                child: MeetupParticipationAction(
                  meetup: _effectiveMeetup,
                  onApply: _isApplying
                      ? null
                      : () => _showApplicationBottomSheet(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 한 겹 호스트 카드 위젯 (방향 1: 박스 테두리 없는 깔끔한 인라인 프로필)
  Widget _buildHostCard(
      double? hostManner, bool isHostVerified, List<String> praiseTags) {
    final rawHostUid = (_resolvedHostUid ??
            _effectiveMeetup?['hostUid'] ??
            _effectiveMeetup?['hostId'] ??
            _effectiveMeetup?['creatorId'] ??
            '')
        .toString()
        .trim();
    final bool isSelfHost = rawHostUid.isNotEmpty &&
        rawHostUid != 'guest' &&
        rawHostUid == globalData.activeUserId;

    final String hostName =
        (isSelfHost && globalData.userNickname.value.trim().isNotEmpty)
            ? globalData.userNickname.value.trim()
            : ((_hostUserDoc != null &&
                    (_hostUserDoc!['nickname'] ?? _hostUserDoc!['name'])
                            ?.toString()
                            .trim()
                            .isNotEmpty ==
                        true)
                ? (_hostUserDoc!['nickname'] ?? _hostUserDoc!['name'])
                    .toString()
                    .trim()
                : (_effectiveMeetup != null
                        ? (_effectiveMeetup!['host'] ??
                            _effectiveMeetup!['hostName'] ??
                            '모임 호스트')
                        : '모임 호스트')
                    .toString());
    final String hostAvatar =
        (isSelfHost && globalData.userAvatar.value.trim().isNotEmpty)
            ? globalData.userAvatar.value.trim()
            : ((_hostUserDoc != null &&
                    (_hostUserDoc!['avatarUrl'] ?? _hostUserDoc!['photoUrl'])
                            ?.toString()
                            .trim()
                            .isNotEmpty ==
                        true)
                ? (_hostUserDoc!['avatarUrl'] ?? _hostUserDoc!['photoUrl'])
                    .toString()
                    .trim()
                : ((_effectiveMeetup != null &&
                        _effectiveMeetup!['hostAvatar'] != null)
                    ? _effectiveMeetup!['hostAvatar'].toString()
                    : ''));

    final hostIntro = resolveHostIntro(
      hostUserDoc: _hostUserDoc,
      meetup: _effectiveMeetup,
      isSelfHost: isSelfHost,
      selfBio: globalData.userBio.value,
      selfHobbies: globalData.userHobbies.value,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            OomuAvatar(
              radius: 22,
              imageUrl: hostAvatar,
              name: hostName,
            ),
            const SizedBox(width: OomuTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '호스트',
                    style: TextStyle(
                      fontSize: OomuTokens.fs12,
                      color: OomuTokens.textSecondary,
                      fontFamily: OomuTokens.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    runSpacing: 2,
                    children: [
                      Text(
                        hostName,
                        style: const TextStyle(
                          fontSize: OomuTokens.fs16,
                          fontWeight: OomuTokens.w700,
                          color: OomuTokens.textPrimary,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isHostVerified)
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified,
                                size: 14, color: OomuTokens.verified),
                            SizedBox(width: 2),
                            Text(
                              '본인인증',
                              style: TextStyle(
                                fontSize: OomuTokens.fs12,
                                color: OomuTokens.textSecondary,
                                fontFamily: OomuTokens.fontFamily,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: OomuTokens.s8),
            // 매너온도 숫자 (OOMU 전역 단일 표준: 15px bold coral + 11px muted label)
            if (hostManner != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${hostManner.toStringAsFixed(1)}°C',
                    style: const TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.w700,
                      color: OomuTokens.coralText,
                      fontFamily: OomuTokens.fontFamily,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    '매너온도',
                    style: TextStyle(
                      fontSize: OomuTokens.fs11,
                      color: OomuTokens.textMuted,
                      fontWeight: FontWeight.w500,
                      fontFamily: OomuTokens.fontFamily,
                    ),
                  ),
                ],
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                decoration: BoxDecoration(
                  color: OomuTokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(OomuTokens.r8),
                ),
                child: const Text(
                  '매너온도 정보 없음',
                  style: TextStyle(
                    fontSize: OomuTokens.fs12,
                    fontWeight: OomuTokens.w500,
                    color: OomuTokens.textTertiary,
                    fontFamily: OomuTokens.fontFamily,
                  ),
                ),
              ),
          ],
        ),
        // 소개·취미는 호스트 프로필 화면과 같은 users 문서 값을 먼저 쓴다(#38).
        // users.bio 가 없을 때만 예전처럼 모임 문서의 hostBio 를 쓴다.
        if (hostIntro.bio.isNotEmpty) ...[
          const SizedBox(height: OomuTokens.s12),
          Text(
            hostIntro.bio,
            style: const TextStyle(
              fontSize: OomuTokens.fs14,
              height: 1.5,
              color: OomuTokens.textSecondary,
              fontFamily: OomuTokens.fontFamily,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (hostIntro.hobbies.isNotEmpty) ...[
          const SizedBox(height: OomuTokens.s12),
          Wrap(
            key: const ValueKey('host_card_hobbies'),
            spacing: OomuTokens.s8,
            runSpacing: OomuTokens.s8,
            children: hostIntro.hobbies
                .take(3)
                .map((h) => OomuTag(label: '#$h'))
                .toList(),
          ),
        ],
        if (hostIntro.bio.isEmpty && hostIntro.hobbies.isEmpty) ...[
          const SizedBox(height: OomuTokens.s12),
          const Text(
            '호스트가 아직 소개와 취미를 적지 않았어요',
            key: ValueKey('host_card_intro_empty'),
            style: TextStyle(
              fontSize: OomuTokens.fs14,
              color: OomuTokens.textMuted,
              fontFamily: OomuTokens.fontFamily,
            ),
          ),
        ],
        if (praiseTags.isNotEmpty) ...[
          const SizedBox(height: OomuTokens.s12),
          Wrap(
            spacing: OomuTokens.s8,
            runSpacing: OomuTokens.s8,
            children: praiseTags
                .take(3)
                .map((tag) => OomuTag(
                      label: tag,
                    ))
                .toList(),
          ),
        ],
        const SizedBox(height: OomuTokens.s12),
        OomuButton(
          label: '호스트 프로필 보기',
          variant: OomuButtonVariant.secondary,
          size: OomuButtonSize.medium,
          icon: Icons.person_outline_rounded,
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => UserProfileScreen(
                  userId: rawHostUid,
                  userName: hostName,
                  userAvatar: hostAvatar,
                  userManner: hostManner,
                  userVerified: isHostVerified,
                  isSelf: isSelfHost,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // 지도 섹션 위젯
  Widget _buildMapSection(bool hasResolvedCoords, String locName) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: OomuTokens.surface,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
        border: Border.all(color: OomuTokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasResolvedCoords)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(OomuTokens.r16 - 1)),
              child: SizedBox(
                height: 200,
                width: double.infinity,
                child: Stack(
                  children: [
                    NaverMapView(
                      key: ValueKey('naver-detail-$_targetLat-$_targetLng'),
                      lat: _targetLat!,
                      lng: _targetLng!,
                      locationName: locName,
                      height: 200,
                      hideActions: true,
                    ),
                    // 전체화면 지도 버튼 삭제(대표 지시 2026-11-28, 사용 안 함)
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(OomuTokens.s16),
              child: Row(
                children: [
                  const Icon(Icons.location_searching_rounded,
                      color: OomuTokens.textSecondary, size: 18),
                  const SizedBox(width: OomuTokens.s8),
                  Expanded(
                    child: Text(
                      _isResolvingLocation
                          ? '장소 좌표를 확인하고 있어요...'
                          : '정확한 위치를 확인할 수 없어요',
                      style: const TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: OomuTokens.textSecondary,
                        fontFamily: OomuTokens.fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(OomuTokens.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.place_outlined,
                        size: 18, color: OomuTokens.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      // 장소명 어절 단위 줄바꿈("카페거/리" 방지, 표시 전용)
                      child: Text(
                        BalancedText.display(locName),
                        style: const TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: OomuTokens.w700,
                          color: OomuTokens.textPrimary,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // 네이버 지도·길찾기: 원래 색 유지, 크기만 줄임(대표 지시 2026-11-28)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _mapLinkButton(
                        icon: Icons.my_location_rounded,
                        label: '네이버 지도',
                        background: OomuTokens.naverGreen,
                        onPressed: () => NaverMapService.launchNaverMap(
                          locName,
                          lat: _targetLat,
                          lng: _targetLng,
                        ),
                      ),
                    _mapLinkButton(
                        icon: Icons.directions_outlined,
                        label: '네이버 길찾기',
                        background: OomuTokens.naverNavy,
                        onPressed: () => NaverMapService.launchNaverDirections(
                            locName,
                            lat: _targetLat,
                            lng: _targetLng),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapLinkButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required Color background,
  }) {
    // 색은 원래(네이버 초록·검정) 유지, 크기만 작게(대표 지시 2026-11-28)
    return SizedBox(
      height: 30,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: background,
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OomuTokens.r10)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon, size: 14),
        label: Text(label,
            style: const TextStyle(
                fontSize: OomuTokens.fs12, fontWeight: FontWeight.w600)),
        onPressed: onPressed,
      ),
    );
  }

  // 참여 멤버 프로필 카드 (DP 시안 §6 '참여 중인 멤버 프로필' 반영 · OOMU 토큰 깔끔)
  // 실데이터(이름·매너온도·나이·직업·동네·한줄소개)만 노출하고, 없는 값은 생략한다.
  Widget _buildMemberProfileCard({
    required bool isHost,
    required String name,
    required String avatarUrl,
    String? userId,
    double? manner,
    String? age,
    String? job,
    String? dong,
    String? bio,
    bool verified = false,
  }) {
    final List<String> subParts = [];
    if (age != null && age.trim().isNotEmpty) subParts.add('${age.trim()}세');
    if (job != null && job.trim().isNotEmpty) subParts.add(job.trim());
    if (dong != null && dong.trim().isNotEmpty) subParts.add(dong.trim());
    final String sub = subParts.join(' · ');
    final bool hasBio = bio != null && bio.trim().isNotEmpty;

    return GestureDetector(
      onTap: () {
        if (name.isNotEmpty) {
          final effectiveUid = userId ??
              (isHost
                  ? (_effectiveMeetup?['hostUid'] ??
                          _effectiveMeetup?['hostId'] ??
                          _effectiveMeetup?['creatorId'] ??
                          '')
                      .toString()
                  : null);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => UserProfileScreen(
                userId: effectiveUid,
                userName: name,
                userAvatar: avatarUrl,
              ),
            ),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.all(OomuTokens.s12),
        decoration: BoxDecoration(
          color: OomuTokens.surface,
          borderRadius: BorderRadius.circular(OomuTokens.r16),
          border: Border.all(color: OomuTokens.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OomuAvatar(radius: 24, imageUrl: avatarUrl, name: name),
            const SizedBox(width: OomuTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: OomuTokens.w700,
                          color: OomuTokens.textPrimary,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: OomuTokens.s8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isHost
                              ? OomuTokens.primarySubtle
                              : OomuTokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(OomuTokens.r6),
                        ),
                        child: Text(
                          isHost ? '모임장' : '멤버',
                          style: TextStyle(
                            fontSize: OomuTokens.fs11,
                            fontWeight: OomuTokens.w700,
                            color: isHost
                                ? OomuTokens.coralText
                                : OomuTokens.textSecondary,
                            fontFamily: OomuTokens.fontFamily,
                          ),
                        ),
                      ),
                      if (verified)
                        const Icon(Icons.verified,
                            size: 14, color: OomuTokens.verified),
                      if (manner != null)
                        Text(
                          '${manner.toStringAsFixed(1)}°C',
                          style: const TextStyle(
                            fontSize: OomuTokens.fs12,
                            fontWeight: OomuTokens.w700,
                            color: OomuTokens.coralText,
                            fontFamily: OomuTokens.fontFamily,
                            letterSpacing: -0.3,
                          ),
                        ),
                    ],
                  ),
                  if (sub.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        sub,
                        style: const TextStyle(
                          fontSize: OomuTokens.fs12,
                          fontWeight: OomuTokens.w500,
                          color: OomuTokens.textSecondary,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (hasBio)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: OomuTokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(OomuTokens.r8),
                        ),
                        child: Text(
                          bio.trim(),
                          style: const TextStyle(
                            fontSize: OomuTokens.fs13,
                            fontWeight: OomuTokens.w500,
                            color: OomuTokens.textBody,
                            height: 1.4,
                            fontFamily: OomuTokens.fontFamily,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

}
