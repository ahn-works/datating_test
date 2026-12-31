import '../widgets/balanced_text.dart';
import 'dart:async';
import '../services/auth_service.dart';
import 'package:flutter/material.dart';
import '../utils/firestore_time.dart';
import '../utils/global_data.dart';
import '../utils/oomu_ui_helpers.dart';
import '../utils/app_image.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'oomu_home_screen.dart';
import 'oomu_my_trips_screen.dart';
import 'oomu_chat_room_screen.dart' show oomuChatStore;
import '../utils/meetup_member_helper.dart';
import '../utils/my_comments_loader.dart';
import 'profile_edit_screen.dart';
import 'saved_meetups_screen.dart';
import 'bookmarked_users_screen.dart';
import '../utils/bookmark_store.dart';
import 'package:image_picker/image_picker.dart';
import '../services/r2_storage_service.dart';
import '../utils/server_config.dart';
import 'settings_screen.dart';
import 'my_page_sub_screens.dart';
import 'user_profile_screen.dart';
import 'community_post_detail_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../ui/oomu_tokens.dart';

/// MY 스크롤 맨 아래 여백: 하단 바 높이 + 안전 영역(둘 다 padding.bottom 에 들어 있음) + 16.
@visibleForTesting
double myPageBottomSpacerHeight(BuildContext context) =>
    MediaQuery.of(context).padding.bottom + OomuTokens.s16;

class MyPageScreen extends StatefulWidget {
  final bool isEmbedded;
  const MyPageScreen({super.key, this.isEmbedded = false});

  @override
  State<MyPageScreen> createState() => _MyPageScreenState();
}

class _MyPageScreenState extends State<MyPageScreen> {
  final Color textPrimary = OomuTokens.textPrimary;
  final Color textSecondary = OomuTokens.textSecondary;
  final Color surfaceColor = OomuTokens.surface;
  final Color accentColor = OomuTokens.coral;
  final Color coralAccent = OomuTokens.coral;

  // '참여한 모임' 숫자(참여 중인 남의 모임 + 내가 연 모임). users 문서의 joinedMeetupsCount 는
  // 아무도 갱신하지 않아 항상 0 이었다(이슈 #30). 모임 문서에서 직접 센다.
  int? _joinedLive;
  // 마지막으로 읽은 모임 문서. 나간 방·차단 목록이 늦게 들어오면 이걸로 다시 센다(#157).
  List<Map<String, dynamic>> _joinedSource = const [];
  bool _joinedSourceLoaded = false;

  @override
  void initState() {
    super.initState();
    globalData.currentUserId.addListener(_loadJoinedCount);
    // 나간 방·차단 목록은 늦게 도착할 수 있다. 도착하면 이미 읽은 모임으로 다시 센다.
    oomuChatStore.addListener(_recountJoined);
    globalData.blockedUids.addListener(_recountJoined);
    globalData.blockedUsers.addListener(_recountJoined);
    oomuChatStore.syncWithCurrentUser();
    _loadJoinedCount();
    // 배지 숫자용 선읽기: 실패해도 화면은 그대로 두고(0 으로 보임) 로그만 남긴다.
    bookmarkStore.ensureLoaded().catchError((Object e) {
      debugPrint('[MyPageScreen] 관심 동네친구 불러오기 실패: $e');
    });
  }

  @override
  void dispose() {
    globalData.currentUserId.removeListener(_loadJoinedCount);
    oomuChatStore.removeListener(_recountJoined);
    globalData.blockedUids.removeListener(_recountJoined);
    globalData.blockedUsers.removeListener(_recountJoined);
    super.dispose();
  }

  Future<void> _loadJoinedCount() async {
    final uid = globalData.activeUserId.trim();
    if (Firebase.apps.isEmpty || uid.isEmpty || uid == 'guest') {
      _joinedSource = const [];
      _joinedSourceLoaded = false;
      if (mounted && _joinedLive != null) setState(() => _joinedLive = null);
      return;
    }
    try {
      final col = FirebaseFirestore.instance.collection('meetups');
      final nick = globalData.userNickname.value.trim();
      final results = await Future.wait([
        col.where('participantIds', arrayContains: uid).get(),
        col.where('members', arrayContains: uid).get(),
        // 내가 연 모임: 참여자 목록에 방장이 없는 옛 문서까지 센다.
        col.where('hostUid', isEqualTo: uid).get(),
        col.where('creatorId', isEqualTo: uid).get(),
        if (nick.isNotEmpty) col.where('hostName', isEqualTo: nick).get(),
        if (nick.isNotEmpty) col.where('host', isEqualTo: nick).get(),
      ]);
      final meetups = <Map<String, dynamic>>[];
      for (final snap in results) {
        for (final d in snap.docs) {
          meetups.add({...d.data(), 'id': d.id});
        }
      }
      if (mounted && uid == globalData.activeUserId.trim()) {
        _joinedSource = meetups;
        _joinedSourceLoaded = true;
        _recountJoined();
      }
    } catch (e) {
      debugPrint('[MyPage] 참여한 모임 개수 조회 실패: $e');
    }
  }

  /// 읽어 둔 모임으로 '참여한 모임' 숫자를 다시 센다(나간 방·차단이 바뀌었을 때).
  void _recountJoined() {
    final uid = globalData.activeUserId.trim();
    // 아직 모임을 읽기 전이면(또는 로그아웃 상태면) 세지 않는다. 읽은 결과가 0건이면 0 으로 센다.
    if (!mounted || !_joinedSourceLoaded || uid.isEmpty || uid == 'guest') {
      return;
    }
    final count = MeetupMemberHelper.countJoinedMeetups(
      _joinedSource,
      uid: uid,
      nick: globalData.userNickname.value.trim(),
      isLeft: oomuChatStore.isRoomLeft,
      isHostBlocked: (hostUid, hostName) =>
          globalData.isTargetBlocked(uid: hostUid, nickname: hostName),
    );
    if (count != _joinedLive) setState(() => _joinedLive = count);
  }

  List<String> _parseSafeList(dynamic value, List<String> defaultValue) {
    if (value == null) return defaultValue;
    if (value is List) {
      return value
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (value is String && value.trim().isNotEmpty) {
      return [value.trim()];
    }
    return defaultValue;
  }

  void _showAvatarPickerBottomSheet() {
    final avatarList = [
      {'name': '민지 (따뜻함)', 'path': 'assets/images/민지.png'},
      {'name': '시연 (카페)', 'path': 'assets/images/시연.png'},
      {'name': '지연 (와인)', 'path': 'assets/images/지연.png'},
      {'name': '지훈 (러너)', 'path': 'assets/images/지훈.png'},
      {'name': '정재 (자켓)', 'path': 'assets/images/정재.png'},
      {'name': '지안 (블랙)', 'path': 'assets/images/지안.png'},
    ];

    final r2UrlController = TextEditingController();
    bool isUploading = false;

    Future<void> pickAndSetAvatar(
        ImageSource source, StateSetter setSheetState, BuildContext ctx) async {
      try {
        final picker = ImagePicker();
        final XFile? file = await picker.pickImage(
          source: source,
          maxWidth: 1080,
          maxHeight: 1080,
          imageQuality: 85,
        );
        if (file == null) return;

        if (!R2StorageService.isImageFile(file.name)) {
          // 안내가 사진 선택 창 뒤에 가려지지 않도록 창을 먼저 닫는다(체크리스트 45번)
          if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('사진 파일만 올릴 수 있어요.')),
            );
          }
          return;
        }

        setSheetState(() => isUploading = true);
        final bytes = await file.readAsBytes();

        String avatarUrl = '';
        try {
          avatarUrl = await r2Storage.uploadImageBytes(
            bytes: bytes,
            fileName: file.name,
            category: R2UploadCategory.profile,
          );
        } catch (e) {
          // 사진 형식·크기 문제는 진짜 이유를 그대로 보여 준다(체크리스트 43번)
          if (e is R2InvalidFileTypeException || e is R2FileSizeExceededException) rethrow;
          debugPrint('[R2 Storage] Upload fallback: $e');
          avatarUrl = file.path;
        }

        final String finalAvatar;
        if (avatarUrl.isNotEmpty && !avatarUrl.startsWith('blob:')) {
          finalAvatar =
              await R2StorageService.compressDataUrlIfOversized(avatarUrl);
        } else {
          finalAvatar =
              await R2StorageService.toCompressedDataUrl(bytes, file.name);
        }
        // 바꾸기 전 사진: DB 저장이 끝난 뒤, 다른 곳에 안 쓰이면 Cloudflare 에서 지운다
        final previousAvatar = globalData.userAvatar.value;
        globalData.updateAvatar(finalAvatar);

        try {
          // 대표 사진과 사진 목록을 같이 맞춘다(체크리스트 44번)
          final photos = await R2StorageService.photoListWithNewAvatar(
              globalData.activeUserId, finalAvatar, previousAvatar);
          globalData.userPhotos.value = photos;
          await FirebaseFirestore.instance
              .collection('users')
              .doc(globalData.activeUserId)
              .set({
            'photoUrl': finalAvatar,
            'avatarUrl': finalAvatar,
            'photoUrls': photos,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          unawaited(r2Storage.deleteReplacedAvatar(previousAvatar, finalAvatar));
        } catch (err) { debugPrint('[my_page_screen] 실패를 무시했음: $err'); }

        if (mounted) {
          if (ctx.mounted) Navigator.pop(ctx);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(source == ImageSource.camera
                  ? '프로필 사진을 바꿨어요.'
                  : '프로필 사진을 바꿨어요.'),
              backgroundColor: OomuTokens.primary,
            ),
          );
        }
      } catch (e) {
        setSheetState(() => isUploading = false);
        // 실패 안내가 사진 선택 창 뒤에 가려지지 않도록 창을 먼저 닫는다(체크리스트 7·37번)
        if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(R2StorageService.userMessage(e))),
          );
        }
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                          color: OomuTokens.border,
                          borderRadius: BorderRadius.circular(OomuTokens.r2)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text('프로필 사진 선택',
                          style: TextStyle(
                              fontSize: OomuTokens.fs20,
                              fontWeight: FontWeight.w700,
                              color: textPrimary)),
                      const Spacer(),
                      // 저장소 이름 뱃지는 개발 빌드에서만(사용자 화면에 개발자용 문구 금지, 체크리스트 35번)
                      if (const bool.fromEnvironment('OOMU_DEV_ACCOUNTS',
                          defaultValue: false))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                            color:
                                OomuTokens.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(OomuTokens.r6)),
                        child: const Text('R2 oomu-spot',
                            style: TextStyle(
                                color: OomuTokens.primary,
                                fontSize: OomuTokens.fs11,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(BalancedText.display('사진을 불러오거나 바로 찍어서 프로필 사진을 바꿀 수 있어요.'),
                      style: TextStyle(fontSize: OomuTokens.fs13, color: textSecondary)),
                  const SizedBox(height: 18),

                  // 1 & 2: Primary Action Cards (Camera & Gallery)
                  // 글자 크게에서 두 카드 높이가 달라지지 않게 같은 높이로(사진 4차 검수 2번)
                  IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: isUploading
                              ? null
                              : () => pickAndSetAvatar(
                                  ImageSource.camera, setSheetState, ctx),
                          borderRadius: BorderRadius.circular(OomuTokens.r16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 18, horizontal: 12),
                            decoration: BoxDecoration(
                              color: OomuTokens.primarySubtle,
                              borderRadius: BorderRadius.circular(OomuTokens.r16),
                              border: Border.all(
                                  color: coralAccent.withValues(alpha: 0.35)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: coralAccent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.photo_camera_rounded,
                                      color: Colors.white, size: 24),
                                ),
                                const SizedBox(height: 10),
                                const Text('사진 찍기',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: OomuTokens.fs15,
                                        color: OomuTokens.textPrimary)),
                                const SizedBox(height: 4),
                                Text(BalancedText.display('카메라로 촬영'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs12, color: textSecondary)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: isUploading
                              ? null
                              : () => pickAndSetAvatar(
                                  ImageSource.gallery, setSheetState, ctx),
                          borderRadius: BorderRadius.circular(OomuTokens.r16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 18, horizontal: 12),
                            decoration: BoxDecoration(
                              color: OomuTokens.primarySubtle,
                              borderRadius: BorderRadius.circular(OomuTokens.r16),
                              border: Border.all(
                                  color: OomuTokens.primary
                                      .withValues(alpha: 0.35)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: const BoxDecoration(
                                    color: OomuTokens.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.photo_library_rounded,
                                      color: Colors.white, size: 24),
                                ),
                                const SizedBox(height: 10),
                                const Text('사진 불러오기',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: OomuTokens.fs15,
                                        color: OomuTokens.textPrimary)),
                                const SizedBox(height: 4),
                                Text(BalancedText.display('앨범에서 선택'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs12, color: textSecondary)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),

                  if (isUploading) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 16),
                      decoration: BoxDecoration(
                        color: OomuTokens.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                      ),
                      child: const Row(
                        children: [
                          SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: OomuTokens.primary)),
                          SizedBox(width: 12),
                          Text('사진을 올리는 중이에요…',
                              style: TextStyle(
                                  color: OomuTokens.primary,
                                  fontSize: OomuTokens.fs13,
                                  fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 22),
                  Text('또는 2030 아바타 추천',
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: textSecondary,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 110,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: avatarList.length,
                      itemBuilder: (context, index) {
                        final item = avatarList[index];
                        final isSel =
                            globalData.userAvatar.value == item['path'];
                        return GestureDetector(
                          onTap: () async {
                            globalData.updateAvatar(item['path']!);
                            try {
                              await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(globalData.activeUserId)
                                  .set({
                                'photoUrl': item['path']!,
                                'updatedAt': FieldValue.serverTimestamp(),
                              }, SetOptions(merge: true));
                            } catch (err) { debugPrint('[my_page_screen] 실패를 무시했음: $err'); }
                            if (ctx.mounted) Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      '프로필 사진을 바꿨어요.')),
                            );
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 14),
                            child: Column(
                              children: [
                                Stack(
                                  children: [
                                    Container(
                                      width: 68,
                                      height: 68,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSel
                                              ? coralAccent
                                              : Colors.transparent,
                                          width: 3,
                                        ),
                                        image: DecorationImage(
                                          image: AssetImage(item['path']!),
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    if (isSel)
                                      Positioned(
                                        right: 0,
                                        bottom: 0,
                                        child: CircleAvatar(
                                          radius: 10,
                                          backgroundColor: coralAccent,
                                          child: const Icon(Icons.check,
                                              size: 12, color: Colors.white),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(item['name']!,
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs11,
                                        color:
                                            isSel ? coralAccent : textSecondary,
                                        fontWeight: isSel
                                            ? FontWeight.bold
                                            : FontWeight.w500)),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  // 사진 링크 직접 등록: 운영 앱에서는 숨김(개발 빌드 OOMU_DEV_ACCOUNTS 전용, 체크리스트 42번)
                  if (const bool.fromEnvironment('OOMU_DEV_ACCOUNTS',
                      defaultValue: false)) ...[
                  const SizedBox(height: 16),
                  Text('Cloudflare R2 사진 링크 직접 등록',
                      style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.bold,
                          color: textPrimary)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: r2UrlController,
                          decoration: InputDecoration(
                            hintText: 'https://pub-xxxx.r2.dev/photo.jpg',
                            hintStyle: const TextStyle(
                                color: OomuTokens.border, fontSize: OomuTokens.fs13),
                            filled: true,
                            fillColor: surfaceColor,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(OomuTokens.r12),
                                borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: coralAccent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(OomuTokens.r12)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                        ),
                        onPressed: () async {
                          final url = r2UrlController.text.trim();
                          // 우리 사진 서버(oomu-upload)의 주소만 받는다(체크리스트 42번)
                          if (url.isNotEmpty &&
                              !url.startsWith(
                                  '${ServerConfig.r2UploadBaseUrl}/f/')) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('우무에 올린 사진 주소만 등록할 수 있어요.')),
                            );
                            return;
                          }
                          if (url.isNotEmpty) {
                            globalData.updateAvatar(url);
                            try {
                              await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(globalData.activeUserId)
                                  .set({
                                'photoUrl': url,
                                'updatedAt': FieldValue.serverTimestamp(),
                              }, SetOptions(merge: true));
                            } catch (err) { debugPrint('[my_page_screen] 실패를 무시했음: $err'); }
                            if (ctx.mounted) Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      '프로필 사진을 바꿨어요.')),
                            );
                          }
                        },
                        child: const Text('적용',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showNotificationSettingsBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ValueListenableBuilder<Map<String, bool>>(
              valueListenable: globalData.notificationSettings,
              builder: (context, notifMap, _) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                            color: OomuTokens.border,
                            borderRadius: BorderRadius.circular(OomuTokens.r2)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Icon(Icons.notifications_active,
                            color: coralAccent, size: 24),
                        const SizedBox(width: 8),
                        Text('알림 설정',
                            style: TextStyle(
                                fontSize: OomuTokens.fs20,
                                fontWeight: FontWeight.w700,
                                color: textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('중요한 모임 알림과 실시간 채팅 알림을 관리하세요.',
                        style: TextStyle(fontSize: OomuTokens.fs13, color: textSecondary)),
                    const SizedBox(height: 20),
                    _buildSwitchTile(
                      '모임 참여 승인/반려 알림',
                      '내가 신청한 모임의 방장 수락 상태를 바로 알려드려요.',
                      notifMap['joinApproval'] ?? true,
                      () {
                        globalData.toggleNotification('joinApproval');
                        setSheetState(() {});
                      },
                    ),
                    _buildSwitchTile(
                      '새로운 채팅 메시지',
                      '참여 중인 모임의 실시간 단체 채팅 알림입니다.',
                      notifMap['newChat'] ?? true,
                      () {
                        globalData.toggleNotification('newChat');
                        setSheetState(() {});
                      },
                    ),
                    _buildSwitchTile(
                      '시크릿 프로필 매칭 알림',
                      '동네 취향이 딱 맞는 메이트가 접속했을 때 알림',
                      notifMap['secretMatch'] ?? true,
                      () {
                        globalData.toggleNotification('secretMatch');
                        setSheetState(() {});
                      },
                    ),
                    _buildSwitchTile(
                      '귀가 안심 폭탄 타이머 알림',
                      '모임 귀가 시 안전 확인 10분 전 푸시 알림',
                      notifMap['bombTimer'] ?? true,
                      () {
                        globalData.toggleNotification('bombTimer');
                        setSheetState(() {});
                      },
                    ),
                    _buildSwitchTile(
                      '이벤트 및 혜택 알림',
                      '주말 번개 스팟 및 할인 쿠폰 소식',
                      notifMap['marketing'] ?? false,
                      () {
                        globalData.toggleNotification('marketing');
                        setSheetState(() {});
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwitchTile(
      String title, String subtitle, bool value, VoidCallback onToggle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: OomuTokens.fs15,
                        fontWeight: FontWeight.w700,
                        color: textPrimary)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(fontSize: OomuTokens.fs12, color: textSecondary)),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: coralAccent,
            onChanged: (_) => onToggle(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        titleSpacing: OomuTokens.s20,
        title: const Text('마이페이지',
            style: TextStyle(
                color: OomuTokens.textPrimary,
                fontSize: OomuTokens.fs22,
                fontWeight: OomuTokens.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined,
                color: OomuTokens.textSecondary),
            tooltip: '설정',
            onPressed: () {
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
          ),
        ],
      ),
      body: ValueListenableBuilder<String>(
        valueListenable: globalData.currentUserId,
        builder: (context, activeUid, _) {
          final bool canQueryFirestore = Firebase.apps.isNotEmpty &&
              activeUid.isNotEmpty &&
              activeUid != 'guest';
          return StreamBuilder<DocumentSnapshot>(
            stream: canQueryFirestore
                ? FirebaseFirestore.instance
                    .collection('users')
                    .doc(activeUid)
                    .snapshots()
                : null,
            builder: (context, snapshot) {
              String role = activeUid == 'admin_user' ? 'admin' : 'user';
              String nickname = globalData.userNickname.value.isNotEmpty
                  ? globalData.userNickname.value
                  : '닉네임 미설정';
              String name = globalData.userName.value;
              int age = globalData.userAge.value;
              String gender = globalData.userGender.value;
              String location = globalData.userLocation.value.isNotEmpty
                  ? globalData.userLocation.value
                  : '동네 미설정';
              String bio = globalData.userBio.value;
              String job = globalData.userJob.value;
              String mbti = globalData.userMbti.value;
              String smoking = globalData.userSmoking.value;
              String pet = globalData.userPet.value;
              int joinedCount = globalData.joinedMeetupsCount.value;
              int myPostsCount = globalData.myPostsCount.value;
              int reviewCount = globalData.reviewCount.value;
              bool isVerified = globalData.isPhoneVerified.value;
              double? loadedManner;
              String? loadedAvatar;
              List<String> hobbies =
                  List<String>.from(globalData.userHobbies.value);
              List<String> closeFriendPersonalities = [];
              List<String> values = [];
              List<String> personalities =
                  List<String>.from(globalData.userPersonalities.value);
              List<String> drinking =
                  List<String>.from(globalData.userDrinking.value);
              List<String> userPhotos =
                  List<String>.from(globalData.userPhotos.value);

              try {
                if (snapshot.hasData &&
                    snapshot.data != null &&
                    snapshot.data!.exists) {
                  final rawData = snapshot.data!.data();
                  if (rawData is Map<String, dynamic>) {
                    final data = rawData;
                    role = data['role']?.toString() ?? role;
                    final loadedNick = data['nickname']?.toString().trim();
                    if (loadedNick != null && loadedNick.isNotEmpty) {
                      nickname = loadedNick;
                    }
                    name = data['name']?.toString() ?? name;
                    if (data['age'] != null) {
                      age = data['age'] is int
                          ? data['age']
                          : (int.tryParse(data['age'].toString()) ?? age);
                    }
                    gender = data['gender']?.toString() ?? gender;
                    final loadedLoc = data['location']?.toString().trim();
                    if (loadedLoc != null && loadedLoc.isNotEmpty) {
                      location = loadedLoc;
                    }
                    final loadedBio = data['bio']?.toString().trim();
                    if (loadedBio != null && loadedBio.isNotEmpty) {
                      bio = loadedBio;
                    }
                    job = data['job']?.toString().trim() ?? job;
                    mbti = data['mbti']?.toString().trim() ?? mbti;
                    final rawHobbies =
                        _parseSafeList(data['hobbies'], <String>[]);
                    final rawInterests =
                        _parseSafeList(data['interests'], <String>[]);
                    if (rawHobbies.isNotEmpty) {
                      hobbies = rawHobbies;
                    } else if (rawInterests.isNotEmpty) {
                      hobbies = rawInterests;
                    }
                    personalities =
                        _parseSafeList(data['personalities'], personalities);
                    drinking = _parseSafeList(data['drinking'], drinking);
                    closeFriendPersonalities = _parseSafeList(
                        data['closeFriendPersonalities'],
                        closeFriendPersonalities);
                    values = _parseSafeList(data['values'], values);
                    final rawSmoking = data['smoking']?.toString().trim();
                    if (rawSmoking != null && rawSmoking.isNotEmpty) {
                      smoking = rawSmoking;
                    }
                    final rawPet = data['pet']?.toString().trim();
                    if (rawPet != null && rawPet.isNotEmpty) {
                      pet = rawPet;
                    }

                    if (data['joinedMeetupsCount'] is num) {
                      joinedCount = (data['joinedMeetupsCount'] as num).toInt();
                    } else if (data['joinedMeetupIds'] is List) {
                      joinedCount = (data['joinedMeetupIds'] as List).length;
                    } else if (data['tripCount'] is num) {
                      joinedCount = (data['tripCount'] as num).toInt();
                    } else {
                      joinedCount = 0;
                    }

                    if (data['myPostsCount'] is num) {
                      myPostsCount = (data['myPostsCount'] as num).toInt();
                    } else if (data['postCount'] is num) {
                      myPostsCount = (data['postCount'] as num).toInt();
                    } else {
                      myPostsCount = 0;
                    }

                    if (data['reviewCount'] is num) {
                      reviewCount = (data['reviewCount'] as num).toInt();
                    } else if (data['reviewsCount'] is num) {
                      reviewCount = (data['reviewsCount'] as num).toInt();
                    } else if (data['reviews'] is List) {
                      reviewCount = (data['reviews'] as List).length;
                    } else {
                      reviewCount = 0;
                    }

                    if (data['isPhoneVerified'] is bool) {
                      isVerified = data['isPhoneVerified'] as bool;
                    } else if (data['isVerified'] is bool) {
                      isVerified = data['isVerified'] as bool;
                    }

                    loadedManner = OomuUiHelpers.parseMannerTemp(data);

                    if (data['photoUrls'] is List) {
                      userPhotos = List<String>.from(
                          (data['photoUrls'] as List).map((e) => e.toString()));
                    } else if (data['photoUrl'] != null &&
                        data['photoUrl'].toString().isNotEmpty) {
                      userPhotos = [data['photoUrl'].toString()];
                    }

                    loadedAvatar = (data['photoUrl'] ?? data['avatarUrl'])
                        ?.toString()
                        .trim();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && globalData.activeUserId == activeUid) {
                        globalData.applyProfileData(data);
                      }
                    });
                  }
                }
              } catch (e) {
                debugPrint('MyPage data parse error: $e');
              }

              final effectiveAvatar =
                  (loadedAvatar != null && loadedAvatar.isNotEmpty)
                      ? loadedAvatar
                      : globalData.userAvatar.value;

              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  // 계정 전환 바 (개발/테스트 플래그 명시 시에만 표시)
                  if (const bool.fromEnvironment('OOMU_DEV_ACCOUNTS',
                          defaultValue: false) &&
                      ((Firebase.apps.isNotEmpty && authService.isAdmin) ||
                          role == 'admin' ||
                          activeUid == 'admin_user'))
                    Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.switch_account_outlined,
                              size: 20, color: OomuTokens.textSecondary),
                          const SizedBox(width: 8),
                          Text('계정 모드: ',
                              style: TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.bold,
                                  color: textSecondary)),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _buildAccountBadge(
                                    context: context,
                                    uid: 'admin_user',
                                    label: '관리자 (운영팀)',
                                    isSelected: activeUid == 'admin_user',
                                  ),
                                  const SizedBox(width: 8),
                                  _buildAccountBadge(
                                    context: context,
                                    uid: 'test_user_1',
                                    label: '김민우 (호스트)',
                                    isSelected: activeUid == 'test_user_1',
                                  ),
                                  const SizedBox(width: 8),
                                  _buildAccountBadge(
                                    context: context,
                                    uid: 'test_user_2',
                                    label: '이지은 (참가자)',
                                    isSelected: activeUid == 'test_user_2',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // 1. 프로필 상단 헤더 영역 (Direction 1: 아바타 64x64 + 닉네임 + 본인인증 뱃지 + 프로필 수정 버튼)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Tooltip(
                          message: '내 프로필 보기',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(OomuTokens.rPill),
                            onLongPress: _showAvatarPickerBottomSheet,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => UserProfileScreen(
                                    userId: Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid,
                                    userName: nickname,
                                    userAge: age > 0 ? '$age' : '',
                                    userLocation: location,
                                    userBio: bio,
                                    userAvatar: effectiveAvatar,
                                    userManner: loadedManner ??
                                        OomuUiHelpers.parseMannerValue(
                                            globalData.temperature.value),
                                    userTags: hobbies.isNotEmpty
                                        ? hobbies
                                        : personalities,
                                    userPersonalities: personalities,
                                    userHobbies: hobbies,
                                    userJob: job,
                                    userMbti: mbti,
                                    userDrinking: drinking,
                                    userPhotos: userPhotos,
                                    userGender: gender,
                                    userSmoking: smoking,
                                    userPet: pet,
                                    userVerified: isVerified,
                                    isSelf: true,
                                  ),
                                ),
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(OomuTokens.rPill),
                              child: SizedBox(
                                width: 64,
                                height: 64,
                                child: ValueListenableBuilder<String>(
                                  valueListenable: globalData.userAvatar,
                                  builder: (context, avatarVal, _) {
                                    final currentAvatar =
                                        (loadedAvatar != null &&
                                                loadedAvatar.isNotEmpty)
                                            ? loadedAvatar
                                            : avatarVal;
                                    return _buildAvatarImage(currentAvatar);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                nickname,
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs18,
                                  fontWeight: FontWeight.w700,
                                  color: OomuTokens.textPrimary,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              // 동네 / 인증 표시를 항상 두 줄로(모든 폭에서 줄이 넘어가 '·'로 시작하던 문제)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    location,
                                    style: const TextStyle(
                                      color: OomuTokens.textSecondary,
                                      fontSize: OomuTokens.fs13,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  // 아주 좁은 화면·큰 글씨에서는 넘치지 않고 살짝 줄어든다.
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isVerified
                                              ? Icons.verified_user_rounded
                                              : Icons.info_outline_rounded,
                                          color: isVerified
                                              ? OomuTokens.verified
                                              : OomuTokens.textSecondary,
                                          size: 13,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          isVerified ? '본인인증 완료' : '본인인증 미완료',
                                          style: const TextStyle(
                                            color: OomuTokens.textSecondary,
                                            fontSize: OomuTokens.fs12,
                                          ),
                                          maxLines: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: '내 프로필 수정',
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Center(
                              child: OutlinedButton(
                                onPressed: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const ProfileEditScreen()),
                                  );
                                  if (mounted) setState(() {});
                                },
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                      color: OomuTokens.border),
                                  backgroundColor: Colors.white,
                                  foregroundColor: OomuTokens.textPrimary,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(OomuTokens.r8),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                ),
                                child: const Text(
                                  '프로필 수정',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs13,
                                    fontWeight: FontWeight.w600,
                                    color: OomuTokens.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. 매너온도 카드 (13년차 시니어 디자이너 표준: 초기값 0.0°C 설정, 화이트 카드 + 1px 테두리 + 코랄 프로그레스)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        border: Border.all(color: OomuTokens.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ValueListenableBuilder<double>(
                        valueListenable: globalData.temperature,
                        builder: (context, temp, _) {
                          final parsed = OomuUiHelpers.parseMannerValue(temp);
                          final manner = loadedManner ?? parsed;
                          final double displayTemp =
                              (manner != null && manner >= 0.0) ? manner : 0.0;
                          final double progress =
                              (displayTemp / 100.0).clamp(0.0, 1.0);
                          final bool hasManner = manner != null && manner > 0;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: OomuTokens.primarySubtle,
                                            borderRadius:
                                                BorderRadius.circular(OomuTokens.r8),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            Icons.thermostat_rounded,
                                            size: 16,
                                            color: OomuTokens.coral,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Flexible(
                                          child: Text(
                                            '매너온도',
                                            style: TextStyle(
                                              color: OomuTokens.textPrimary,
                                              fontSize: OomuTokens.fs14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    hasManner
                                        ? '${displayTemp.toStringAsFixed(1)}°C'
                                        : '정보 없음',
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs18,
                                      fontWeight: FontWeight.w700,
                                      color: OomuTokens.coral,
                                      letterSpacing: -0.3,
                                      fontFamily: OomuTokens.fontFamily,
                                    ),
                                    textAlign: TextAlign.end,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(OomuTokens.r3),
                                child: Container(
                                  height: 6,
                                  color: OomuTokens.surfaceMuted,
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: progress,
                                    child: Container(
                                      color: OomuTokens.coral,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                hasManner
                                    ? (reviewCount > 0
                                        ? '받은 후기 $reviewCount개'
                                        : '받은 후기 없음')
                                    : '매너온도가 아직 등록되지 않았어요',
                                style: const TextStyle(
                                  color: OomuTokens.textSecondary,
                                  fontSize: OomuTokens.fs12,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 3. 내 활동 메뉴 목록 (참여한 모임, 찜한 모임, 내가 쓴 글, 받은 후기)
                  _buildMenuItem(
                    icon: Icons.calendar_today_outlined,
                    title: '참여한 모임',
                    badge: '${_joinedLive ?? joinedCount}',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const OOMUMyTripsScreen()),
                      ).then((_) => _loadJoinedCount());
                    },
                  ),
                  ValueListenableBuilder<List<Map<String, dynamic>>>(
                    valueListenable: globalData.savedMeetups,
                    builder: (context, saved, _) {
                      return _buildMenuItem(
                        icon: Icons.favorite_border_rounded,
                        title: '찜한 모임',
                        badge: '${saved.length}',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const SavedMeetupsScreen()),
                          );
                        },
                      );
                    },
                  ),
                  ValueListenableBuilder<Set<String>>(
                    valueListenable: bookmarkStore.ids,
                    builder: (context, ids, _) {
                      return _buildMenuItem(
                        icon: Icons.bookmark_border_rounded,
                        title: '관심 동네친구',
                        badge: '${ids.length}',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const BookmarkedUsersScreen()),
                          );
                        },
                      );
                    },
                  ),
                  StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: canQueryFirestore
                        ? FirebaseFirestore.instance
                            .collection('community_posts')
                            .snapshots()
                        : null,
                    builder: (context, postsSnapshot) {
                      final authUid = canQueryFirestore
                          ? (FirebaseAuth.instance.currentUser?.uid ?? '')
                          : '';
                      final ids = <String>{activeUid, authUid}..remove('');
                      final nicknames = <String>{nickname}..remove('닉네임 미설정');
                      final count = postsSnapshot.hasData
                          ? postsSnapshot.data!.docs.where((doc) {
                              final post = doc.data();
                              final authorId =
                                  (post['authorId'] ?? '').toString();
                              final author = (post['author'] ?? '').toString();
                              return (authorId.isNotEmpty &&
                                      ids.contains(authorId)) ||
                                  (author.isNotEmpty &&
                                      nicknames.contains(author));
                            }).length
                          : myPostsCount;
                      return _buildMenuItem(
                        icon: Icons.edit_outlined,
                        title: '내가 쓴 글',
                        badge: '$count',
                        onTap: _showMyPostsModal,
                      );
                    },
                  ),
                  _buildMenuItem(
                    icon: Icons.star_outline_rounded,
                    title: '받은 후기',
                    badge: '$reviewCount',
                    onTap: _showReviewsModal,
                  ),

                  // 4. 간격 밴드 (Gap Band)
                  Container(
                    height: 8,
                    color: OomuTokens.surfaceMuted,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                  ),

                  // 5. 안전 및 설정 메뉴 목록 (연락처 지인 차단, 안전 센터, 알림 설정, 고객센터, 설정)
                  ValueListenableBuilder<List<Map<String, String>>>(
                    valueListenable: globalData.blockedAcquaintancePhones,
                    builder: (context, blockedPhones, _) {
                      return _buildMenuItem(
                        icon: Icons.contact_phone_outlined,
                        // 360px에서 "만/나지"로 끊겨 짧은 이름으로(설명은 들어간 화면에 있음)
                        title: '아는 사람 만나지 않기',
                        badge: blockedPhones.isEmpty
                            ? '설정'
                            : '${blockedPhones.length}명 차단',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const BlockManageScreen()),
                          );
                        },
                      );
                    },
                  ),
                  _buildMenuItem(
                    icon: Icons.shield_outlined,
                    title: '안전 센터',
                    onTap: _showSafetyCenterModal,
                  ),
                  _buildMenuItem(
                    icon: Icons.notifications_none_rounded,
                    title: '알림 설정',
                    onTap: _showNotificationSettingsBottomSheet,
                  ),
                  _buildMenuItem(
                    icon: Icons.help_outline_rounded,
                    title: '고객센터',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const CustomerCenterScreen()),
                    ),
                  ),
                  _buildMenuItem(
                    icon: Icons.settings_outlined,
                    title: '설정',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SettingsScreen()),
                      );
                    },
                  ),

                  // 하단 바(떠 있는 메뉴바)+기기 안전 영역+16. 본문이 바 아래까지 늘어나 있어
                  // MediaQuery.padding.bottom 이 바 높이를 이미 포함한다(#54 '설정' 행 가림).
                  SizedBox(height: myPageBottomSpacerHeight(context)),
                ],
              );
            },
          );
        },
      ),
      bottomNavigationBar: widget.isEmbedded ? null : _buildBottomNav(context),
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: 4,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: OomuTokens.textPrimary,
      unselectedItemColor: OomuTokens.textMuted,
      showUnselectedLabels: true,
      selectedLabelStyle:
          const TextStyle(fontWeight: OomuTokens.w700, fontSize: OomuTokens.fs11),
      unselectedLabelStyle:
          const TextStyle(fontWeight: OomuTokens.w400, fontSize: OomuTokens.fs11),
      elevation: 0,
      backgroundColor: OomuTokens.surface,
      onTap: (index) {
        if (index <= 2) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (_) => OOMUHomeScreen(initialTab: index)));
        } else if (index == 3) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (_) => const OOMUHomeScreen(initialTab: 3)));
        } else if (index == 4) {
          // current MY tab
        }
      },
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.home_outlined, size: 24),
          activeIcon: Icon(Icons.home, size: 24),
          label: '동네모임',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.group_outlined, size: 24),
          activeIcon: Icon(Icons.group, size: 24),
          label: '커뮤니티',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.explore_outlined, size: 24),
          activeIcon: Icon(Icons.explore, size: 24),
          label: '발견',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.chat_bubble_outline, size: 23),
          activeIcon: Icon(Icons.chat_bubble, size: 23),
          label: '채팅',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.person_outline, size: 24),
          activeIcon: Icon(Icons.person, size: 24),
          label: 'MY',
        ),
      ],
    );
  }

  Widget _buildAccountBadge({
    required BuildContext context,
    required String uid,
    required String label,
    required bool isSelected,
  }) {
    return GestureDetector(
      onTap: () {
        globalData.switchUser(uid);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('[$label] 계정으로 전환됐어요.'),
            duration: const Duration(seconds: 1),
            backgroundColor: isSelected ? coralAccent : OomuTokens.textPrimary,
          ),
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? coralAccent : Colors.white,
          borderRadius: BorderRadius.circular(OomuTokens.r20),
          border: Border.all(
              color: isSelected ? coralAccent : OomuTokens.border),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                      color: coralAccent.withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2))
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : OomuTokens.textBody,
            fontSize: OomuTokens.fs12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    String? badge,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Icon(icon, size: 21, color: OomuTokens.textBody),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: OomuTokens.fs15,
                  fontWeight: FontWeight.w500,
                  color: OomuTokens.textPrimary,
                ),
              ),
            ),
            if (badge != null && badge.isNotEmpty) ...[
              Text(
                badge,
                style: const TextStyle(
                  fontSize: OomuTokens.fs14,
                  color: OomuTokens.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
            ],
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: OomuTokens.border,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarImage(String? url) {
    final effectiveUrl = (url ?? '').trim();
    if (effectiveUrl.isEmpty) {
      return Container(
        color: OomuTokens.surfaceMuted,
        alignment: Alignment.center,
        child: const Icon(Icons.person_outline_rounded,
            color: OomuTokens.textMuted, size: 32),
      );
    }
    return Image(
      image: appImg(effectiveUrl),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        color: OomuTokens.surfaceMuted,
        alignment: Alignment.center,
        child: const Icon(Icons.person_outline_rounded,
            color: OomuTokens.textMuted, size: 32),
      ),
    );
  }

  void _showMyPostsModal() {
    final activeUid = globalData.activeUserId.trim();
    final authUid = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    final currentNick = globalData.userNickname.value.trim();

    final userIds = <String>{
      if (activeUid.isNotEmpty && activeUid != 'guest') activeUid,
      if (authUid.isNotEmpty) authUid,
    };
    final userNicks = <String>{
      if (currentNick.isNotEmpty && activeUid != 'guest') currentNick,
    };

    // #246: 댓글은 글 문서가 아니라 글의 하위 컬렉션에 있어서 따로 불러온다.
    var fetchedComments = <Map<String, dynamic>>[];
    var commentsSignature = '';
    var commentsLoading = false;
    var commentsFailed = false;
    var commentsPartial = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return DefaultTabController(
            length: 2,
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.75,
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: OomuTokens.border,
                      borderRadius: BorderRadius.circular(OomuTokens.r2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const TabBar(
                    labelColor: OomuTokens.coral,
                    unselectedLabelColor: OomuTokens.textSecondary,
                    indicatorColor: OomuTokens.coral,
                    indicatorWeight: 3,
                    labelStyle: TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.bold,
                      fontFamily: OomuTokens.fontFamily,
                    ),
                    tabs: [
                      Tab(text: '내가 쓴 글'),
                      Tab(text: '내가 쓴 댓글'),
                    ],
                  ),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('community_posts')
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                                color: OomuTokens.coral),
                          );
                        }
                        final docs = snapshot.data?.docs ?? [];
                        final List<Map<String, dynamic>> myPosts = [];
                        final List<Map<String, dynamic>> myComments = [];
                        final List<Map<String, dynamic>> allPosts = [];
                        final legacyCommentKeys = <String>{};

                        for (final doc in docs) {
                          final data =
                              Map<String, dynamic>.from(doc.data() as Map);
                          data['id'] = doc.id;
                          final authorId = (data['authorId'] ?? '').toString();
                          final author = (data['author'] ?? '').toString();

                          allPosts.add(data);
                          final isMyPost = isMyAuthor(
                            authorId: authorId,
                            author: author,
                            uids: userIds,
                            nicks: userNicks,
                          );
                          if (isMyPost) {
                            myPosts.add(data);
                          }

                          final comments = (data['comments'] is List)
                              ? (data['comments'] as List)
                              : [];
                          for (final c in comments) {
                            if (c is Map) {
                              final cMap = Map<String, dynamic>.from(c);
                              final cAuthorId =
                                  (cMap['authorId'] ?? '').toString();
                              final cAuthor = (cMap['author'] ?? '').toString();
                              final isMyComment = isMyAuthor(
                                authorId: cAuthorId,
                                author: cAuthor,
                                uids: userIds,
                                nicks: userNicks,
                              );
                              if (isMyComment) {
                                if (cMap['id'] != null) {
                                  legacyCommentKeys
                                      .add('${data['id']}/${cMap['id']}');
                                }
                                myComments.add({
                                  ...cMap,
                                  'post': data,
                                  'postTitle': data['title'] ?? '동네 커뮤니티 글',
                                });
                              }
                            }
                          }
                        }

                        // #246: 글 목록이 바뀔 때만 하위 컬렉션에서 내 댓글을 다시 모은다.
                        final signature = postsSignature(allPosts);
                        if (signature != commentsSignature) {
                          commentsSignature = signature;
                          commentsLoading = true;
                          commentsFailed = false;
                          commentsPartial = false;
                          final requested = signature;
                          Future<void>(() async {
                            MyCommentsResult? result;
                            try {
                              result = await collectMyComments(
                                posts: allPosts,
                                uids: userIds,
                                loadMine: (postId, uids) async {
                                  final snap = await FirebaseFirestore.instance
                                      .collection('community_posts')
                                      .doc(postId)
                                      .collection('comments')
                                      .where('authorId', whereIn: uids)
                                      .get();
                                  return snap.docs
                                      .map((d) => <String, dynamic>{
                                            ...d.data(),
                                            'id': d.id,
                                          })
                                      .toList();
                                },
                              );
                            } catch (e) {
                              debugPrint('[MyPage] 내가 쓴 댓글 불러오기 실패: $e');
                            }
                            // 그 사이 시트가 닫혔거나 글 목록이 또 바뀌었으면 버린다.
                            if (!ctx.mounted || requested != commentsSignature) {
                              return;
                            }
                            setModalState(() {
                              commentsLoading = false;
                              fetchedComments =
                                  result?.comments ?? <Map<String, dynamic>>[];
                              commentsFailed = result == null ||
                                  (result.failedPosts > 0 &&
                                      result.comments.isEmpty);
                              commentsPartial = result != null &&
                                  result.failedPosts > 0 &&
                                  result.comments.isNotEmpty;
                            });
                          });
                        }
                        for (final c in fetchedComments) {
                          final key = '${(c['post'] as Map)['id']}/${c['id']}';
                          if (!legacyCommentKeys.contains(key)) {
                            myComments.add(c);
                          }
                        }

                        return TabBarView(
                          children: [
                            // 1. 내가 쓴 글 목록
                            myPosts.isEmpty
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(
                                        '아직 작성한 동네 커뮤니티 글이 없습니다.',
                                        style: TextStyle(
                                            color: OomuTokens.textSecondary,
                                            fontSize: OomuTokens.fs14),
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.all(20),
                                    itemCount: myPosts.length,
                                    separatorBuilder: (_, __) =>
                                        const Divider(height: 24),
                                    itemBuilder: (context, index) {
                                      final post = myPosts[index];
                                      return InkWell(
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  CommunityPostDetailScreen(
                                                      post: post),
                                            ),
                                          );
                                        },
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8,
                                                      vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        OomuTokens.surfaceMuted,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: Text(
                                                    post['category']
                                                            ?.toString() ??
                                                        '동네소식',
                                                    style: const TextStyle(
                                                      fontSize: OomuTokens.fs11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: OomuTokens
                                                          .textSecondary,
                                                    ),
                                                  ),
                                                ),
                                                const Spacer(),
                                                Text(
                                                  resolvePostTimeLabel(post)
                                                          .isNotEmpty
                                                      ? resolvePostTimeLabel(post)
                                                      : (post['time']?.toString() ??
                                                          '최근'),
                                                  style: const TextStyle(
                                                    fontSize: OomuTokens.fs12,
                                                    color: OomuTokens
                                                        .textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              post['title']?.toString() ?? '',
                                              style: const TextStyle(
                                                fontSize: OomuTokens.fs15,
                                                fontWeight: FontWeight.bold,
                                                color: OomuTokens.textPrimary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              post['content']?.toString() ?? '',
                                              style: const TextStyle(
                                                fontSize: OomuTokens.fs13,
                                                color: OomuTokens.textSecondary,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),

                            // 2. 내가 쓴 댓글 목록
                            myComments.isEmpty && commentsLoading
                                ? const Center(
                                    child: Text(
                                      '댓글을 불러오고 있어요',
                                      style: TextStyle(
                                          color: OomuTokens.textSecondary,
                                          fontSize: OomuTokens.fs14),
                                    ),
                                  )
                                : myComments.isEmpty && commentsFailed
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          '댓글을 불러오지 못했어요',
                                          style: TextStyle(
                                              color: OomuTokens.textSecondary,
                                              fontSize: OomuTokens.fs14),
                                        ),
                                        const SizedBox(height: 8),
                                        TextButton(
                                          onPressed: () => setModalState(() {
                                            commentsSignature = '';
                                          }),
                                          style: TextButton.styleFrom(
                                              foregroundColor:
                                                  OomuTokens.textPrimary),
                                          child: const Text('다시 시도'),
                                        ),
                                      ],
                                    ),
                                  )
                                : myComments.isEmpty
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(
                                        '아직 작성한 댓글이 없습니다.',
                                        style: TextStyle(
                                            color: OomuTokens.textSecondary,
                                            fontSize: OomuTokens.fs14),
                                      ),
                                    ),
                                  )
                                : Column(
                                    children: [
                                      if (commentsPartial)
                                        const Padding(
                                          padding: EdgeInsets.fromLTRB(
                                              20, 12, 20, 0),
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              '일부 글의 댓글은 불러오지 못했어요',
                                              style: TextStyle(
                                                  color:
                                                      OomuTokens.textSecondary,
                                                  fontSize: OomuTokens.fs12),
                                            ),
                                          ),
                                        ),
                                      Expanded(
                                        child: ListView.separated(
                                    padding: const EdgeInsets.all(20),
                                    itemCount: myComments.length,
                                    separatorBuilder: (_, __) =>
                                        const Divider(height: 24),
                                    itemBuilder: (context, index) {
                                      final comment = myComments[index];
                                      final post = comment['post']
                                          as Map<String, dynamic>;
                                      return InkWell(
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  CommunityPostDetailScreen(
                                                      post: post),
                                            ),
                                          );
                                        },
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '원글: ${comment['postTitle']}',
                                              style: const TextStyle(
                                                fontSize: OomuTokens.fs12,
                                                fontWeight: FontWeight.bold,
                                                color: OomuTokens.coral,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              comment['content']?.toString() ??
                                                  '',
                                              style: const TextStyle(
                                                fontSize: OomuTokens.fs14,
                                                fontWeight: FontWeight.w600,
                                                color: OomuTokens.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              resolvePostTimeLabel(comment)
                                                      .isNotEmpty
                                                  ? resolvePostTimeLabel(comment)
                                                  : (comment['time']?.toString() ??
                                                      '방금 전'),
                                              style: const TextStyle(
                                                fontSize: OomuTokens.fs11,
                                                color: OomuTokens.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                      ),
                                    ],
                                  ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showReviewsModal() {
    final activeUid =
        (FirebaseAuth.instance.currentUser?.uid ?? globalData.activeUserId)
            .trim();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r24)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.75,
          ),
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(OomuTokens.r2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: (activeUid.isEmpty ||
                          activeUid == 'guest' ||
                          Firebase.apps.isEmpty)
                      ? null
                      : FirebaseFirestore.instance
                          .collection('users')
                          .doc(activeUid)
                          .collection('reviews')
                          .snapshots(),
                  builder: (context, snapshot) {
                    final docs = snapshot.data?.docs ?? [];
                    final int count = docs.length;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('받은 후기 ($count개)',
                                style: const TextStyle(
                                    fontSize: OomuTokens.fs18, fontWeight: FontWeight.bold)),
                            if (count > 0)
                              const Text('100% 만족',
                                  style: TextStyle(
                                      fontSize: OomuTokens.fs14,
                                      fontWeight: FontWeight.bold,
                                      color: OomuTokens.coral)),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (count == 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.star_outline_rounded,
                                      size: 48, color: Colors.grey.shade300),
                                  const SizedBox(height: 12),
                                  Text(
                                    '아직 받은 후기가 없어요',
                                    style: TextStyle(
                                      fontSize: OomuTokens.fs16,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '동네 모임에 참여하고 첫 후기를 받아보세요!',
                                    style: TextStyle(
                                      fontSize: OomuTokens.fs13,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: docs.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final rData = docs[index].data();
                              final content =
                                  (rData['content'] ?? rData['text'] ?? '')
                                      .toString();
                              final meetupTitle = (rData['meetupTitle'] ??
                                      rData['title'] ??
                                      '동네 모임')
                                  .toString();
                              final time = (rData['time'] ?? '최근').toString();
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const CircleAvatar(
                                  backgroundColor: OomuTokens.surfaceMuted,
                                  child: Icon(Icons.person,
                                      color: OomuTokens.textSecondary),
                                ),
                                title: Text(
                                  content,
                                  style: const TextStyle(
                                      fontSize: OomuTokens.fs14,
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  '$meetupTitle · $time',
                                  style: const TextStyle(
                                      fontSize: OomuTokens.fs12,
                                      color: OomuTokens.textSecondary),
                                ),
                              );
                            },
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSafetyCenterModal() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReportHistoryScreen()),
    );
  }
}
