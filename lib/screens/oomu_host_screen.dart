import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import '../services/naver_map_service.dart';
// 지도 미리보기는 뺐다(#110 B안). import 는 'UI 수정 때 import 를 지우지 않는다' 규칙에 따라 남긴다.
// ignore: unused_import
import '../widgets/naver_map_view.dart';
import '../widgets/balanced_text.dart';
import 'package:flutter/material.dart';
import '../data/oomu_categories.dart';
import '../utils/app_image.dart';
import '../ui/oomu_tokens.dart';
import '../ui/oomu_sheet.dart';
import '../widgets/place_search_map_modal.dart';
import '../widgets/meetup_schedule_sheet.dart';
import '../widgets/public_space_views.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../services/r2_storage_service.dart';
import '../utils/global_data.dart';
import '../utils/meetup_schedule.dart';
import '../utils/meetup_member_options.dart';
import '../utils/oomu_ui_helpers.dart';
import '../utils/public_spaces.dart';
import 'login_screen.dart';
import 'oomu_chat_room_screen.dart';

class OOMUHostScreen extends StatefulWidget {
  final String? sourceEventId;
  final String? sourceEventTitle;
  final String? initialTitle;
  final String? initialLocation;
  final String? initialMainCategory;
  final String? initialSubCategory;
  final String? initialCoverImageUrl;
  final String? initialVibe;
  final double? initialLat;
  final double? initialLng;
  final bool allowGuestFormPreview;

  const OOMUHostScreen({
    super.key,
    this.sourceEventId,
    this.sourceEventTitle,
    this.initialTitle,
    this.initialLocation,
    this.initialMainCategory,
    this.initialSubCategory,
    this.initialCoverImageUrl,
    this.initialVibe,
    this.initialLat,
    this.initialLng,
    this.allowGuestFormPreview = false,
  });

  @override
  State<OOMUHostScreen> createState() => _OOMUHostScreenState();
}

class _OOMUHostScreenState extends State<OOMUHostScreen> {
  final ScrollController _formScrollController = ScrollController();
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _locationFocusNode = FocusNode();
  final FocusNode _descFocusNode = FocusNode();

  String? _titleError;
  String? _locationError;
  String? _descError;
  String? _scheduleError;

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isScheduleFlexible = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _titleController.text = widget.initialTitle!;
    }
    if (widget.initialLocation != null && widget.initialLocation!.isNotEmpty) {
      _locationController.text = widget.initialLocation!;
    }
    if (widget.initialMainCategory != null &&
        widget.initialMainCategory!.isNotEmpty) {
      _selectedMainCategory = widget.initialMainCategory!;
    }
    if (widget.initialSubCategory != null &&
        widget.initialSubCategory!.isNotEmpty) {
      _selectedSubCategory = widget.initialSubCategory!;
    }
    if (widget.initialCoverImageUrl != null &&
        widget.initialCoverImageUrl!.isNotEmpty) {
      _coverImageUrl = widget.initialCoverImageUrl!;
    }
    if (widget.initialVibe != null && widget.initialVibe!.isNotEmpty) {
      _selectedVibe = widget.initialVibe!;
    }
    if (widget.initialLat != null && widget.initialLng != null) {
      _selectedPlaceLat = widget.initialLat;
      _selectedPlaceLng = widget.initialLng;
      _selectedPlaceResolvedName = widget.initialLocation?.trim();
      _selectedPlaceDistanceLabel =
          NaverMapService.formatDistanceFromNeighborhood(
        widget.initialLat!,
        widget.initialLng!,
      );
    } else if (widget.initialLocation != null &&
        widget.initialLocation!.isNotEmpty) {
      _autoResolveLocation(widget.initialLocation!);
    }
  }

  @override
  void dispose() {
    if (!_meetupSaved &&
        _coverImageUrl.isNotEmpty &&
        _coverImageUrl != (widget.initialCoverImageUrl ?? '')) {
      r2Storage.deleteOwnPhoto(_coverImageUrl);
    }
    _placeDebounce?.cancel();
    _formScrollController.dispose();
    _titleFocusNode.dispose();
    _locationFocusNode.dispose();
    _descFocusNode.dispose();
    _titleController.dispose();
    _descController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _autoResolveLocation(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    try {
      final resolved = await NaverMapService.resolveVerifiedPlace(clean);
      if (resolved != null &&
          mounted &&
          _locationController.text.trim() == clean) {
        setState(() {
          _selectedPlaceLat = resolved.lat;
          _selectedPlaceLng = resolved.lng;
          _selectedPlaceResolvedName = clean;
          _selectedPlaceAddress = resolved.roadAddress.isNotEmpty
              ? resolved.roadAddress
              : resolved.address;
          _selectedPlaceDistanceLabel =
              NaverMapService.formatDistanceFromNeighborhood(
            resolved.lat,
            resolved.lng,
          );
        });
      }
    } catch (err) {
      debugPrint('[oomu_host_screen] 실패를 무시했음: $err');
    }
  }

  Timer? _placeDebounce;
  double? _selectedPlaceLat;
  double? _selectedPlaceLng;
  String? _selectedPlaceResolvedName;
  String _selectedPlaceAddress = '';
  String _selectedPlaceDistanceLabel = '';
  PublicSpace? _pickedPublicSpace; // 공유누리 목록에서 고른 장소(#165)
  final Color textPrimary = OomuTokens.textPrimary;
  final Color textSecondary = OomuTokens.textSecondary;
  final Color surfaceColor = OomuTokens.surfaceMuted;
  final Color accentColor = OomuTokens.primary;
  final Color destructiveColor = OomuTokens.error;

  String _selectedMainCategory = '일상 & 푸드';
  String _selectedSubCategory = '동네 맛집 & 소셜 다이닝';
  String _selectedVibe = '소소하게';
  final List<String> _selectedCustomTags = [];

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();

  String _memberCount = '2~4명 (2:2 소셜)';
  String _genderLimit = '성별 무관';
  String _ageLimit = '20대~30대';
  String _depositOption = '각자 결제';

  bool _isSaving = false;

  void _showBottomSheetPicker(String title, List<String> options,
      String currentValue, Function(String) onSelected) {
    _dropFocus();
    showModalBottomSheet(
        context: context,
        backgroundColor: OomuTokens.surface,
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(OomuTokens.r24))),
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
                Text(title,
                    style: TextStyle(
                        fontSize: OomuTokens.fs18,
                        fontWeight: FontWeight.bold,
                        color: textPrimary)),
                const SizedBox(height: 16),
                // 글자를 크게 하면 항목이 화면보다 길어질 수 있어 항목만 시트 안에서 스크롤한다(#197).
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ...options.map((opt) {
                          final isSelected = opt == currentValue;
                          return ListTile(
                            title: Text(opt,
                                style: TextStyle(
                                    fontSize: OomuTokens.fs16,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? accentColor
                                        : textPrimary)),
                            trailing: isSelected
                                ? Icon(Icons.check_circle, color: accentColor)
                                : null,
                            onTap: () {
                              onSelected(opt);
                              Navigator.pop(ctx);
                            },
                          );
                        }).toList(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        });
  }

  String _coverImageUrl = '';
  // 모임을 저장했는지: 저장 안 하고 나가면 올려 둔 커버 사진을 R2 에서 지운다(체크리스트 48번)
  bool _meetupSaved = false;

  int _parseMaxMembers() => parseMaxMembers(_memberCount);

  String _formattedScheduleLabel() {
    if (_isScheduleFlexible) return '일정 협의';
    if (_selectedDate == null || _selectedTime == null) return '';
    final d = _selectedDate!;
    final t = _selectedTime!;
    final amPm = t.hour < 12 ? '오전' : '오후';
    final hour12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minStr = t.minute > 0 ? ' ${t.minute}분' : '';
    return '${d.month}월 ${d.day}일 $amPm $hour12시$minStr';
  }

  // 오늘 날짜에 이미 지난 시각을 고른 상태인지(#58 OA2). 한국 시각 기준.
  bool _isPickedScheduleInPast() {
    final d = _selectedDate;
    final t = _selectedTime;
    if (d == null || t == null) return false;
    return MeetupSchedule.isBeforeNow(d, t.hour, t.minute);
  }

  static const String _pastScheduleMessage = '지난 시각은 고를 수 없어요. 지금 이후로 골라 주세요.';

  /// 시트를 열기 전에 커서를 완전히 뗀다. 그냥 두면 시트를 닫을 때 키보드가 다시 올라오고
  /// 화면이 그 입력칸으로 튄다.
  void _dropFocus() => FocusManager.instance.primaryFocus?.unfocus();

  // 날짜·시각을 한 시트에서 고른다(#58 OA2 후속). 날짜 칸·시간 칸 어느 쪽을 눌러도 같은 시트.
  Future<void> _openScheduleSheet() async {
    _dropFocus();
    final picked = await MeetupScheduleSheet.show(
      context,
      initialDate: _selectedDate,
      initialTime: _selectedTime,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked.date;
        _selectedTime = picked.time;
        _isScheduleFlexible = false;
        _scheduleError =
            _isPickedScheduleInPast() ? _pastScheduleMessage : null;
      });
    }
  }

  Future<void> _pickDate() => _openScheduleSheet();

  Future<void> _pickTime() => _openScheduleSheet();

  void _showCoverImagePickerBottomSheet() {
    _dropFocus();
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: OomuTokens.surface,
      shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(OomuTokens.r24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pickAndSetCover(ImageSource source) async {
            try {
              final picker = ImagePicker();
              final XFile? file = await picker.pickImage(
                source: source,
                maxWidth: 1280,
                maxHeight: 720,
                imageQuality: 85,
              );
              if (file == null) return;

              if (!R2StorageService.isImageFile(file.name)) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('사진 파일만 올릴 수 있어요.')),
                  );
                }
                return;
              }

              setSheetState(() => isUploading = true);
              final bytes = await file.readAsBytes();

              String uploadedUrl = '';
              try {
                uploadedUrl = await r2Storage.uploadImageBytes(
                  bytes: bytes,
                  fileName: file.name,
                  category: R2UploadCategory.meetupCover,
                );
              } catch (e) {
                // 규칙(대표 지시): 사진은 Cloudflare(R2)에만 올리고 Firestore에는
                // 경로(URL)만 저장한다. 업로드 실패 시 로컬 경로·base64로 대체
                // 저장하지 않고 그대로 실패 처리해 아래 catch가 안내하게 둔다.
                rethrow;
              }

              // Cloudflare 업로드 성공 URL(http)만 커버로 사용한다.
              // (Firestore에 사진 원본/base64 Data URL 저장 금지)
              if (uploadedUrl.isEmpty || !uploadedUrl.startsWith('http')) {
                throw R2UploadFailedException();
              }
              final String finalCover = uploadedUrl;
              if (mounted) {
                // 커버를 다른 사진으로 바꾸면 앞서 올린 사진은 지운다(체크리스트 48번)
                final previousCover = _coverImageUrl;
                setState(() => _coverImageUrl = finalCover);
                if (previousCover.isNotEmpty &&
                    previousCover != finalCover &&
                    previousCover != (widget.initialCoverImageUrl ?? '')) {
                  r2Storage.deleteOwnPhoto(previousCover);
                }
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(source == ImageSource.camera
                        ? '카메라로 촬영한 모임 커버 사진이 등록됐어요.'
                        : '갤러리에서 선택한 모임 커버 사진이 등록됐어요.'),
                    backgroundColor: OomuTokens.primary,
                  ),
                );
              }
            } catch (e) {
              setSheetState(() => isUploading = false);
              // 실패 안내가 사진 선택 창 뒤에 가려지지 않도록 창을 먼저 닫는다(체크리스트 7·37번)
              if (ctx.mounted && Navigator.of(ctx).canPop())
                Navigator.of(ctx).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(R2StorageService.userMessage(e))),
                );
              }
            }
          }

          return Padding(
            padding:
                EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('커버 사진 등록',
                            style: TextStyle(
                                fontSize: OomuTokens.fs18,
                                fontWeight: FontWeight.w700,
                                color: textPrimary)),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(Icons.close_rounded, color: textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: isUploading
                                ? null
                                : () => pickAndSetCover(ImageSource.camera),
                            borderRadius: BorderRadius.circular(OomuTokens.r16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 14, horizontal: 10),
                              decoration: BoxDecoration(
                                color: OomuTokens.surfaceElevated,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r16),
                                border: Border.all(
                                    color: OomuTokens.primary
                                        .withValues(alpha: 0.35)),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.photo_camera_rounded,
                                      color: OomuTokens.primary, size: 24),
                                  const SizedBox(height: 6),
                                  Text('사진 찍기',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: OomuTokens.fs13,
                                          color: textPrimary)),
                                  Text('카메라 촬영',
                                      style: TextStyle(
                                          fontSize: OomuTokens.fs11,
                                          color: textSecondary)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: isUploading
                                ? null
                                : () => pickAndSetCover(ImageSource.gallery),
                            borderRadius: BorderRadius.circular(OomuTokens.r16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 14, horizontal: 10),
                              decoration: BoxDecoration(
                                color: OomuTokens.surfaceElevated,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r16),
                                border: Border.all(
                                    color: OomuTokens.primary
                                        .withValues(alpha: 0.35)),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.photo_library_rounded,
                                      color: OomuTokens.primary, size: 24),
                                  const SizedBox(height: 6),
                                  Text('사진 불러오기',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: OomuTokens.fs13,
                                          color: textPrimary)),
                                  Text('갤러리 / 앨범',
                                      style: TextStyle(
                                          fontSize: OomuTokens.fs11,
                                          color: textSecondary)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (isUploading) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 10, horizontal: 14),
                        decoration: BoxDecoration(
                          color: OomuTokens.primarySubtle,
                          borderRadius: BorderRadius.circular(OomuTokens.r12),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: OomuTokens.primary)),
                            const SizedBox(width: 10),
                            Text('사진 업로드 중...',
                                style: TextStyle(
                                    color: OomuTokens.primary,
                                    fontSize: OomuTokens.fs12,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _submitMeetup() async {
    final title = _titleController.text.trim();
    final locText = _locationController.text.trim();
    final descText = _descController.text.trim();
    final scheduleOk =
        _isScheduleFlexible || (_selectedDate != null && _selectedTime != null);

    setState(() {
      _titleError = title.isEmpty ? '모임 제목을 입력해 주세요.' : null;
      _locationError = locText.isEmpty ? '모임 장소를 입력해 주세요.' : null;
      _descError = descText.isEmpty ? '상세 소개를 입력해 주세요.' : null;
      _scheduleError = !scheduleOk
          ? '모임 날짜와 시간을 선택하거나 일정 협의를 체크해 주세요.'
          : (!_isScheduleFlexible && _isPickedScheduleInPast()
              ? _pastScheduleMessage
              : null);
    });

    if (_titleError != null ||
        _locationError != null ||
        _descError != null ||
        _scheduleError != null) {
      // 화면에서 가장 위에 있는 오류를 보여 준다(제목 → 일시 → 장소 → 소개).
      final onlyDesc = _titleError == null &&
          _scheduleError == null &&
          _locationError == null;
      if (_titleError != null) {
        _titleFocusNode.requestFocus();
      } else if (_scheduleError != null) {
        // 일시는 입력칸이 아니라 커서가 가지 않는다. 키보드만 내린다.
        FocusScope.of(context).unfocus();
      } else if (_locationError != null) {
        _locationFocusNode.requestFocus();
      } else if (_descError != null) {
        _descFocusNode.requestFocus();
      }
      if (_formScrollController.hasClients) {
        _formScrollController.animateTo(
          onlyDesc ? _formScrollController.position.maxScrollExtent : 0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      double? saveLat = _selectedPlaceLat;
      double? saveLng = _selectedPlaceLng;
      if (saveLat == null ||
          saveLng == null ||
          _selectedPlaceResolvedName != locText) {
        try {
          final verified = await NaverMapService.resolveVerifiedPlace(locText);
          if (verified != null) {
            saveLat = verified.lat;
            saveLng = verified.lng;
          } else {
            saveLat = null;
            saveLng = null;
          }
        } catch (e) {
          debugPrint('[OOMUHostScreen] verify place error: $e');
          saveLat = null;
          saveLng = null;
        }
      }
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw StateError('로그인 후 모임을 열 수 있어요.');
      final db = FirebaseFirestore.instance;
      final docRef = db.collection('meetups').doc();
      final batch = db.batch();
      final maxMembersInt = _parseMaxMembers();
      final scheduleLabel = _formattedScheduleLabel();
      DateTime? scheduledDateTime;
      if (!_isScheduleFlexible &&
          _selectedDate != null &&
          _selectedTime != null) {
        scheduledDateTime = DateTime(
          _selectedDate!.year,
          _selectedDate!.month,
          _selectedDate!.day,
          _selectedTime!.hour,
          _selectedTime!.minute,
        );
      }
      assert(maxMembersInt >= 2);
      batch.set(docRef, {
        'title': title,
        'hostUid': user.uid,
        'participantIds': [user.uid],
        if (widget.sourceEventId != null) 'sourceEventId': widget.sourceEventId,
        if (widget.sourceEventTitle != null)
          'sourceEventTitle': widget.sourceEventTitle,
        'description': descText,
        'location': locText,
        'lat': saveLat,
        'lng': saveLng,
        ...OomuUiHelpers.meetupHostRegion(
            saveLat, saveLng, globalData.userLocation.value),
        'category': _selectedSubCategory,
        'mainCategory': _selectedMainCategory,
        'vibe': _selectedVibe,
        'tags': [
          _selectedMainCategory,
          _selectedSubCategory,
          _selectedVibe,
          ..._selectedCustomTags,
        ],
        'capacityLabel': _memberCount,
        'maxMembers': maxMembersInt,
        'genderLimit': _genderLimit,
        'ageLimit': _ageLimit,
        'host': globalData.userNickname.value.isNotEmpty
            ? globalData.userNickname.value
            : '모임 호스트',
        'hostAvatar': globalData.userAvatar.value,
        'imageUrl': _coverImageUrl,
        'photos': _coverImageUrl.isNotEmpty ? [_coverImageUrl] : <String>[],
        'members': [user.uid],
        'memberAvatars': globalData.userAvatar.value.isNotEmpty
            ? [globalData.userAvatar.value]
            : <String>[],
        'deadline': MeetupSchedule.fromKstWall(
                MeetupSchedule.applicationDeadline(scheduledDateTime))
            .toIso8601String(),
        'closedByHost': false,
        'status': 'open',
        'manner': globalData.temperature.value,
        'mannerTemp': globalData.temperature.value,
        'price': _depositOption,
        'transport': '각자 이동',
        'isFemaleOnly': _genderLimit.toString().contains('여'),
        'date': scheduleLabel,
        if (scheduledDateTime != null)
          'scheduledAt':
              Timestamp.fromDate(MeetupSchedule.fromKstWall(scheduledDateTime)),
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 모임과 채팅방이 함께 저장되어야 개설 직후 실제 대화방에 들어갈 수 있다.
      batch.set(db.collection('chatRooms').doc(docRef.id), {
        'id': docRef.id,
        'title': title,
        'lastMessage': '',
        'hostUid': user.uid,
        'participants': [user.uid],
        'meetupId': docRef.id,
        'location': locText,
        'date': scheduleLabel,
        'lastMessageTime': '방금',
        'time': '방금',
        'members': 1,
        'imageUrl': _coverImageUrl,
        'isGroup': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      _meetupSaved = true;

      if (mounted) {
        // 개설 성공 안내 — 기본 Dialog·이모지 대신 OOMU 바텀시트(구어체).
        OomuSheet.show<void>(
          context: context,
          builder: (ctx) => OomuSheet(
            title: '모임을 열었어요',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(OomuTokens.pagePadding,
                  OomuTokens.s16, OomuTokens.pagePadding, OomuTokens.s20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '이제 모임 채팅방에서 이웃들과 이야기 나눠보세요.',
                    style: TextStyle(
                      fontSize: OomuTokens.fs14,
                      height: 1.5,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: OomuTokens.s20),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: accentColor,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r12))),
                      onPressed: () {
                        Navigator.pop(ctx); // close sheet
                        Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                                builder: (_) => OOMUChatScreen(
                                      title: title,
                                      memberCount: 1,
                                      chatRoomId: docRef.id,
                                    )));
                      },
                      child: Text('채팅방으로 이동',
                          style: TextStyle(
                              color: OomuTokens.surface,
                              fontWeight: FontWeight.bold)),
                    ),
                  )
                ],
              ),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint("Error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('모임을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        ));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  bool get _isGuestSession {
    final activeUid = globalData.currentUserId.value.trim();
    if (activeUid.isNotEmpty && activeUid != 'guest') return false;
    try {
      final authUid = FirebaseAuth.instance.currentUser?.uid;
      if (authUid != null && authUid.isNotEmpty) return false;
    } catch (err) {
      debugPrint('[oomu_host_screen] 실패를 무시했음: $err');
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.allowGuestFormPreview && _isGuestSession) {
      return Scaffold(
        backgroundColor: OomuTokens.surface,
        appBar: AppBar(
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          title: Text('새 모임 열기',
              style: TextStyle(
                  color: textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: OomuTokens.fs18)),
          leading: IconButton(
            icon: Icon(Icons.close, color: textPrimary),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 48, color: textSecondary),
                const SizedBox(height: 16),
                Text(
                  '로그인 후 모임을 열 수 있어요',
                  style: TextStyle(
                    fontSize: OomuTokens.fs18,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '이웃들과 안전하게 모임을 진행하려면 먼저 로그인해 주세요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    color: textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const LoginScreen(initialStage: 2)),
                      );
                    },
                    child: Text(
                      '로그인하러 가기',
                      style: TextStyle(
                        color: OomuTokens.surface,
                        fontSize: OomuTokens.fs16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        title: Text('새 모임 열기',
            style: TextStyle(
                color: textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: OomuTokens.fs18)),
        leading: IconButton(
          icon: Icon(Icons.close, color: textPrimary),
          // X는 홈을 새로 쌓지 않고 이전 화면으로 돌아간다(체크리스트 #51).
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: SingleChildScrollView(
        controller: _formScrollController,
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 순서(#110 B안): 제목 → 언제 → 어디서 → 모임 종류 → 참여 조건 → 소개 → 사진
            _buildTextField(
              '제목',
              _titleController,
              '예) 퇴근 후 동네에서 커피 한잔 하실 분!',
              bottom: 12,
              focusNode: _titleFocusNode,
              errorText: _titleError,
              onChanged: (v) {
                if (_titleError != null && v.trim().isNotEmpty) {
                  setState(() => _titleError = null);
                }
              },
            ),
            _buildScheduleSection(),
            _buildLocationField(context),

            // 취향·분위기·태그는 한 줄로 접고, 눌러서 고른다
            _buildSectionLabel('모임 종류'),
            _buildRowCard([
              _buildSettingRow(
                  '취향',
                  '$_selectedMainCategory · $_selectedSubCategory',
                  _openTasteSheet),
              _buildSettingRow('분위기·태그', _moodSummary(), _openMoodSheet),
            ]),
            const SizedBox(height: 24),

            _buildSectionLabel('참여 조건'),
            _buildRowCard([
              _buildSettingRow('참여 인원', _memberCount, () {
                _showBottomSheetPicker('참여 인원', kMeetupMemberOptions,
                    _memberCount, (val) => setState(() => _memberCount = val));
              }),
              _buildSettingRow('성별 제한', _genderLimit, () {
                _showBottomSheetPicker('성별 제한', ['성별 무관', '여성만', '남성만'],
                    _genderLimit, (val) => setState(() => _genderLimit = val));
              }),
              _buildSettingRow('연령대', _ageLimit, () {
                _showBottomSheetPicker(
                    '연령대',
                    ['연령 무관', '20대만', '30대만', '20대~30대', '30대~40대'],
                    _ageLimit,
                    (val) => setState(() => _ageLimit = val));
              }),
              _buildSettingRow('비용 안내', _depositOption, () {
                _showBottomSheetPicker(
                    '비용 안내',
                    [
                      '각자 결제',
                      '참가비 없음',
                      '실비 별도 안내',
                    ],
                    _depositOption,
                    (val) => setState(() => _depositOption = val));
              }),
            ]),
            const SizedBox(height: 24),

            _buildTextField(
              '소개',
              _descController,
              '어떤 모임인지 편하게 적어주세요',
              maxLines: 4,
              // 아래 버튼이 화면을 덮으므로, 커서를 그만큼 위에 보여야 칸과 오류가 가리지 않는다.
              scrollPadding: EdgeInsets.fromLTRB(20, 20, 20,
                  100 + MediaQuery.textScalerOf(context).scale(100)),
              focusNode: _descFocusNode,
              errorText: _descError,
              onChanged: (v) {
                if (_descError != null && v.trim().isNotEmpty) {
                  setState(() => _descError = null);
                }
              },
            ),
            _buildCoverPicker(),

            const SizedBox(height: 100),
          ],
        ),
      ),
      bottomSheet: SafeArea(
        top: false,
        child: Container(
          color: OomuTokens.surface,
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _submitMeetup,
              style: _primaryButtonStyle(),
              child: _isSaving
                  ? SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          color: OomuTokens.surface, strokeWidth: 2))
                  : Text('모임 열기',
                      style: TextStyle(
                          fontSize: OomuTokens.fs16,
                          fontWeight: FontWeight.bold,
                          color: OomuTokens.surface)),
            ),
          ),
        ),
      ),
    );
  }

  ButtonStyle _primaryButtonStyle() => ElevatedButton.styleFrom(
        backgroundColor: accentColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r12)),
      );

  Widget _buildSectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: OomuTokens.fs14,
                fontWeight: FontWeight.w600,
                color: textSecondary)),
      );

  /// 눌러서 고르는 줄들을 테두리 대신 배경색 한 덩어리로 묶는다.
  Widget _buildRowCard(List<Widget> rows) => Material(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 16,
                    endIndent: 16,
                    color: OomuTokens.divider),
              rows[i],
            ],
          ],
        ),
      );

  /// 대표 사진(선택) — 고르기 전에는 한 줄, 고르면 미리보기.
  /// 스톡 기본 이미지 없이 사용자 직접 업로드만 지원한다.
  Widget _buildCoverPicker() {
    final hasImage = _coverImageUrl.isNotEmpty;
    return GestureDetector(
      onTap: _showCoverImagePickerBottomSheet,
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: hasImage ? 180 : 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius:
              BorderRadius.circular(hasImage ? OomuTokens.r16 : OomuTokens.r12),
          image: hasImage
              ? DecorationImage(
                  image: appImg(_coverImageUrl, fallback: ''),
                  fit: BoxFit.cover,
                  colorFilter:
                      const ColorFilter.mode(Colors.black26, BlendMode.darken),
                )
              : null,
        ),
        child: Row(
          mainAxisAlignment:
              hasImage ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Icon(Icons.add_a_photo_outlined,
                color: hasImage ? OomuTokens.surface : textSecondary, size: 20),
            const SizedBox(width: 12),
            Flexible(
              child: _keepAllText(
                hasImage ? '커버 사진 변경' : '대표 사진 추가 (선택)',
                TextStyle(
                  color: hasImage ? OomuTokens.surface : textSecondary,
                  fontWeight: hasImage ? FontWeight.w700 : FontWeight.w500,
                  fontSize: OomuTokens.fs15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// '분위기·태그' 줄에 보이는 요약.
  String _moodSummary() {
    final parts = [
      if (OOMUCategoryData.vibes.any((v) => v.title == _selectedVibe))
        _selectedVibe,
      if (_selectedCustomTags.isNotEmpty) '태그 ${_selectedCustomTags.length}개',
    ];
    return parts.isEmpty ? '선택 안 함' : parts.join(' · ');
  }

  /// 접어 둔 선택지를 고르는 시트.
  /// 시트는 화면의 setState 로 다시 그려지지 않아, 고를 때마다 refresh 로 시트도 새로 그린다.
  Future<void> _openChoiceSheet(
      String title, List<Widget> Function(VoidCallback refresh) choices) {
    _dropFocus();
    return OomuSheet.show<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheet) => OomuSheet(
          title: title,
          scrollable: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...choices(() => setSheet(() {})),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: _primaryButtonStyle(),
                    child: const Text('다 골랐어요',
                        style: TextStyle(
                            fontSize: OomuTokens.fs16,
                            fontWeight: FontWeight.w700,
                            color: OomuTokens.surface)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openTasteSheet() {
    _openChoiceSheet(
        '어떤 취향의 모임인가요?',
        (refresh) => [
              _buildHostMainCategoryCards(refresh),
              const SizedBox(height: 20),
              _buildSectionLabel('세부 종류'),
              _buildHostSubCategoryChips(refresh),
            ]);
  }

  void _openMoodSheet() {
    _openChoiceSheet(
        '분위기·태그',
        (refresh) => [
              _buildSectionLabel('분위기'),
              _buildHostVibeChips(refresh),
              const SizedBox(height: 20),
              _buildSectionLabel('추천 태그'),
              _buildHostExampleTagChips(refresh),
            ]);
  }

  /// 대분류 카드. 가로로 밀지 않고 여섯 개를 한눈에 보인다. 글자가 크면 두 칸씩.
  Widget _buildHostMainCategoryCards(VoidCallback refresh) {
    final columns =
        MediaQuery.textScalerOf(context).scale(OomuTokens.fs12) > 14 ? 2 : 3;
    final sheetWidth = math.min(
        MediaQuery.sizeOf(context).width, OomuTokens.appFrameMaxWidth);
    // 카드 안에서 이름이 쓸 수 있는 폭: 시트 좌우 40, 카드 사이 8, 카드 안쪽 16 을 뺀다.
    final labelWidth = (sheetWidth - 40 - 8 * (columns - 1)) / columns - 16;
    final cats = OOMUCategoryData.mainCategories;
    return Column(
      children: [
        for (var i = 0; i < cats.length; i += columns)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            // 같은 줄의 카드는 높이를 맞춘다. 높이는 글자 크기를 따라 늘어난다.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + columns; j++) ...[
                    if (j > i) const SizedBox(width: 8),
                    Expanded(
                      child: j < cats.length
                          ? _buildHostMainCategoryCard(
                              cats[j], labelWidth, refresh)
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHostMainCategoryCard(
      OOMUMainCategory cat, double labelWidth, VoidCallback refresh) {
    final isSelected = _selectedMainCategory == cat.name;
    return GestureDetector(
      key: ValueKey('mainCat:${cat.name}'),
      onTap: () {
        setState(() {
          _selectedMainCategory = cat.name;
          _selectedSubCategory = cat.subCategories.first.name;
        });
        refresh();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: const BoxConstraints(minHeight: 96),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? textPrimary : surfaceColor,
          borderRadius: BorderRadius.circular(OomuTokens.r16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 장식 이모지 대신 같은 의미의 Material 아이콘(iconData) 사용
            Icon(cat.iconData,
                size: OomuTokens.fs22,
                color: isSelected ? OomuTokens.surface : textSecondary),
            const SizedBox(height: 6),
            Builder(builder: (labelContext) {
              final labelStyle = TextStyle(
                color: isSelected ? OomuTokens.surface : textPrimary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                fontSize: OomuTokens.fs12,
              );
              return Text(
                // 어절 중간에서 끊기지 않게('스포/츠') 띄어쓰기에서만 줄을 나눈다(#58 OA1).
                BalancedText.keepAll(
                  cat.name,
                  DefaultTextStyle.of(labelContext).style.merge(labelStyle),
                  MediaQuery.textScalerOf(labelContext),
                  labelWidth,
                ),
                textAlign: TextAlign.center,
                style: labelStyle,
                // '액티비티 & 스포츠'가 잘리지 않게 세 줄까지 허용
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              );
            }),
          ],
        ),
      ),
    );
  }

  /// 분위기 (지금 내 상황 Vibe)
  Widget _buildHostVibeChips(VoidCallback refresh) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: OOMUCategoryData.vibes.map((v) {
        final isSelected = _selectedVibe == v.title;
        return ChoiceChip(
          label: Text(v.title),
          selected: isSelected,
          showCheckmark: false,
          side: BorderSide.none,
          backgroundColor: surfaceColor,
          selectedColor: textPrimary,
          labelStyle: TextStyle(
            color: isSelected ? OomuTokens.surface : textPrimary,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            fontSize: OomuTokens.fs14,
          ),
          onSelected: (val) {
            if (val) setState(() => _selectedVibe = v.title);
            refresh();
          },
        );
      }).toList(),
    );
  }

  Widget _buildScheduleSection() {
    final dateText = _selectedDate != null
        ? '${_selectedDate!.month}월 ${_selectedDate!.day}일'
        : '날짜 선택';
    final timeText = _selectedTime != null
        ? '${_selectedTime!.hour < 12 ? "오전" : "오후"} ${_selectedTime!.hourOfPeriod == 0 ? 12 : _selectedTime!.hourOfPeriod}:${_selectedTime!.minute.toString().padLeft(2, '0')}'
        : '시간 선택';

    // 아래 '어디서' 라벨 줄(44)이 여백을 더해 주므로 바닥 여백은 12.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 라벨 줄 높이 44 = '일정 협의' 터치영역. 제목 칸 아래 여백(12)과 합쳐 간격 24.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '언제',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: OomuTokens.fs14,
                    color: textSecondary,
                  ),
                ),
                FilterChip(
                  label: const Text('일정 협의'),
                  labelStyle: TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: FontWeight.w700,
                      color: _isScheduleFlexible ? textPrimary : textSecondary),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  selected: _isScheduleFlexible,
                  side: BorderSide.none,
                  backgroundColor: OomuTokens.surface,
                  selectedColor: surfaceColor,
                  onSelected: (val) {
                    setState(() {
                      _isScheduleFlexible = val;
                      if (val) _scheduleError = null;
                    });
                  },
                ),
              ],
            ),
          ),
          // 글자가 커서 반 칸에 안 들어가면 날짜·시각을 두 줄로 놓는다.
          LayoutBuilder(builder: (boxContext, constraints) {
            // 반 칸에서 글자가 쓸 수 있는 폭: 안쪽 여백 32, 아이콘 18, 사이 8 을 뺀다.
            final room = (constraints.maxWidth - 8) / 2 - 58;
            final stacked = _scheduleTextWidth(boxContext, dateText) > room ||
                _scheduleTextWidth(boxContext, timeText) > room;
            final dateBox = InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              child: _buildScheduleBox(Icons.calendar_today_rounded, dateText,
                  _selectedDate != null),
            );
            final timeBox = InkWell(
              onTap: _pickTime,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              child: _buildScheduleBox(
                  Icons.schedule_rounded, timeText, _selectedTime != null),
            );
            if (stacked) {
              return Column(
                  children: [dateBox, const SizedBox(height: 8), timeBox]);
            }
            return Row(
              children: [
                Expanded(child: dateBox),
                const SizedBox(width: 8),
                Expanded(child: timeBox),
              ],
            );
          }),
          if (_scheduleError != null) ...[
            const SizedBox(height: 6),
            Text(
              _scheduleError!,
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  TextStyle _scheduleTextStyle(bool picked) => TextStyle(
        fontSize: OomuTokens.fs16,
        fontWeight: FontWeight.w500,
        color: picked ? textPrimary : OomuTokens.textMuted,
      );

  double _scheduleTextWidth(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context)
              .style
              .merge(_scheduleTextStyle(true))),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _buildScheduleBox(IconData icon, String text, bool picked) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
        border: _scheduleError != null
            ? Border.all(color: OomuTokens.error)
            : null,
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: textSecondary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _scheduleTextStyle(picked),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPlaceSearchModal() async {
    _dropFocus();
    final result = await showModalBottomSheet<PlaceSearchResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PlaceSearchMapModal(
        initialQuery: _locationController.text.trim(),
      ),
    );

    if (result != null && mounted) {
      final lat = result.latLng.latitude;
      final lng = result.latLng.longitude;
      setState(() {
        _locationController.text = result.name;
        _locationError = null;
        _selectedPlaceLat = lat;
        _selectedPlaceLng = lng;
        _selectedPlaceResolvedName = result.name;
        _selectedPlaceAddress = result.address;
        _selectedPlaceDistanceLabel =
            NaverMapService.formatDistanceFromNeighborhood(lat, lng);
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text("'${result.name}' 네이버 지도 위치가 지정됐어요."),
        backgroundColor: OomuTokens.primary,
        duration: const Duration(seconds: 2),
      ));
    }
  }

  void _pickPublicSpace(PublicSpace space) {
    _placeDebounce?.cancel();
    setState(() {
      _pickedPublicSpace = space;
      _locationController.text = space.placeLabel;
      _locationError = null;
      _selectedPlaceLat = space.lat;
      _selectedPlaceLng = space.lng;
      _selectedPlaceResolvedName = space.placeLabel;
      _selectedPlaceAddress = space.shortAddress;
      _selectedPlaceDistanceLabel =
          NaverMapService.formatDistanceFromNeighborhood(space.lat, space.lng);
    });
  }

  /// 스터디·회의·미팅 모임일 때 장소 아래에 공공 회의실을 권한다(#165 A안).
  /// 다른 장소를 이미 고른 뒤에는 가리지 않게 숨긴다.
  Widget _buildPublicSpacePicker() {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _titleController,
      builder: (context, title, _) {
        // 글자를 고치면 좌표가 지워지므로, 저장될 좌표가 그 공간의 것일 때만 고른 상태다.
        final space = _pickedPublicSpace;
        final picked = space != null &&
                space.lat == _selectedPlaceLat &&
                space.lng == _selectedPlaceLng
            ? space
            : null;
        // 홈 [+] 는 내 동네 이름을, 지도 '현재 위치'는 빈 이름을 좌표와 함께 넘긴다.
        // 그것만으로는 장소를 고른 게 아니다.
        final place = _locationController.text.trim();
        final notChosenYet = _selectedPlaceLat == null ||
            place.isEmpty ||
            place == globalData.userLocation.value.trim();
        final show = picked != null ||
            (notChosenYet &&
                suggestsMeetingRoom(
                  subCategory: _selectedSubCategory,
                  title: title.text,
                  tags: _selectedCustomTags,
                ));
        if (!show) return const SizedBox.shrink();
        return PublicSpacePicker(
          region: globalData.userLocation.value,
          selected: picked,
          onSelect: _pickPublicSpace,
        );
      },
    );
  }

  Widget _buildLocationField(BuildContext context) {
    final hasError = _locationError != null;
    // '지도에서 고르기'는 라벨 줄에 둔다. 입력칸 안에 두면 장소 이름이 잘린다.
    final mapButton = GestureDetector(
      onTap: _openPlaceSearchModal,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            // 오른쪽 8 = '일정 협의' 칩 안쪽 여백. 두 글자의 오른쪽 끝을 맞춘다.
            padding: const EdgeInsets.only(left: 16, right: 8),
            child: Text('지도에서 고르기',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: FontWeight.w700,
                    color: textSecondary)),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('어디서',
                  style: TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: FontWeight.w600,
                      color: textSecondary)),
              Flexible(child: mapButton),
            ],
          ),
          Container(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              border: hasError ? Border.all(color: OomuTokens.error) : null,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _locationController,
                    focusNode: _locationFocusNode,
                    style: TextStyle(
                        fontSize: OomuTokens.fs16,
                        fontWeight: FontWeight.w500,
                        color: textPrimary),
                    decoration: InputDecoration(
                      // 바탕색은 바깥 Container 가 칠한다
                      filled: false,
                      hintText: '장소 이름이나 주소',
                      hintStyle: TextStyle(
                          fontSize: OomuTokens.fs16,
                          fontWeight: FontWeight.w400,
                          color: OomuTokens.textMuted),
                      prefixIcon: Icon(Icons.location_on_outlined,
                          color: textSecondary, size: 20),
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      suffixIcon: _locationController.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.clear,
                                  size: 18, color: OomuTokens.textMuted),
                              onPressed: () => setState(() {
                                _locationController.clear();
                                _selectedPlaceLat = null;
                                _selectedPlaceLng = null;
                                _selectedPlaceResolvedName = null;
                              }),
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 16),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _selectedPlaceLat = null;
                        _selectedPlaceLng = null;
                        _selectedPlaceResolvedName = null;
                        _selectedPlaceAddress = '';
                        if (_locationError != null && val.trim().isNotEmpty) {
                          _locationError = null;
                        }
                      });
                      _placeDebounce?.cancel();
                      if (val.trim().length >= 2) {
                        _placeDebounce = Timer(
                          const Duration(milliseconds: 420),
                          () => _autoResolveLocation(val),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 6),
            Text(
              _locationError!,
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_locationController.text.trim().isNotEmpty &&
              (_selectedPlaceLat == null || _selectedPlaceLng == null)) ...[
            const SizedBox(height: 6),
            Text(
              '장소를 확인하지 못하면 지도와 거리는 표시되지 않아요.',
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.textSecondary,
              ),
            ),
          ],
          // 지도 미리보기는 뺐다(#110 B안). 고른 곳이 맞는지는 주소·거리 글로 확인한다.
          if (_selectedPlaceLat != null &&
              _selectedPlaceLng != null &&
              (_selectedPlaceAddress.isNotEmpty ||
                  _selectedPlaceDistanceLabel.isNotEmpty)) ...[
            const SizedBox(height: 8),
            Text(
              [_selectedPlaceAddress, _selectedPlaceDistanceLabel]
                  .where((s) => s.isNotEmpty)
                  .join(' · '),
              key: const ValueKey('placeCaption'),
              style: TextStyle(
                fontSize: OomuTokens.fs13,
                color: textSecondary,
              ),
            ),
          ],
          _buildPublicSpacePicker(),
        ],
      ),
    );
  }

  /// 입력칸 테두리. 평소에는 없고(바탕색으로 구분), 쓰는 중·오류에만 1px.
  OutlineInputBorder _fieldBorder(Color? color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(OomuTokens.r12),
        borderSide: color == null ? BorderSide.none : BorderSide(color: color),
      );

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    String hint, {
    int maxLines = 1,
    FocusNode? focusNode,
    String? errorText,
    ValueChanged<String>? onChanged,
    double bottom = 24,
    EdgeInsets scrollPadding = const EdgeInsets.all(20),
  }) {
    final hasError = errorText != null;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionLabel(label),
          TextField(
            controller: controller,
            focusNode: focusNode,
            maxLines: maxLines,
            onChanged: onChanged,
            scrollPadding: scrollPadding,
            style: TextStyle(
                color: textPrimary,
                fontSize: OomuTokens.fs16,
                fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                  color: OomuTokens.textMuted,
                  fontSize: OomuTokens.fs16,
                  fontWeight: FontWeight.w400),
              fillColor: surfaceColor,
              filled: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              enabledBorder: _fieldBorder(hasError ? OomuTokens.error : null),
              border: _fieldBorder(hasError ? OomuTokens.error : null),
              focusedBorder:
                  _fieldBorder(hasError ? OomuTokens.error : textPrimary),
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 6),
            Text(
              errorText,
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 띄어쓰기에서만 줄을 나눈다(글자가 클 때 '무/관'처럼 끊기지 않게).
  Widget _keepAllText(String text, TextStyle style) => LayoutBuilder(
        builder: (context, constraints) => Text(
          BalancedText.keepAll(
              text,
              DefaultTextStyle.of(context).style.merge(style),
              MediaQuery.textScalerOf(context),
              constraints.maxWidth),
          style: style,
        ),
      );

  Widget _buildSettingRow(String title, String value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            // 한 줄에 안 들어가면(긴 값·글자 크게) 값이 제목 아래로 내려간다. 잘라 내지 않는다.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: FontWeight.w600,
                          color: textPrimary)),
                  _keepAllText(
                      value,
                      TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: FontWeight.w500,
                          color: textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right,
                color: OomuTokens.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildHostSubCategoryChips([VoidCallback? refresh]) {
    final mainCat = OOMUCategoryData.mainCategories.firstWhere(
      (m) => m.name == _selectedMainCategory,
      orElse: () => OOMUCategoryData.mainCategories.first,
    );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: mainCat.subCategories.map((sub) {
        final isSelected = _selectedSubCategory == sub.name;
        return ChoiceChip(
          label: Text(sub.name),
          selected: isSelected,
          showCheckmark: false,
          side: BorderSide.none,
          backgroundColor: surfaceColor,
          selectedColor: textPrimary,
          labelStyle: TextStyle(
            color: isSelected ? OomuTokens.surface : textPrimary,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            fontSize: OomuTokens.fs13,
          ),
          onSelected: (val) {
            if (val) setState(() => _selectedSubCategory = sub.name);
            refresh?.call();
          },
        );
      }).toList(),
    );
  }

  Widget _buildHostExampleTagChips([VoidCallback? refresh]) {
    final mainCat = OOMUCategoryData.mainCategories.firstWhere(
      (m) => m.name == _selectedMainCategory,
      orElse: () => OOMUCategoryData.mainCategories.first,
    );

    final currentSub = mainCat.subCategories.firstWhere(
      (s) => s.name == _selectedSubCategory,
      orElse: () => mainCat.subCategories.first,
    );

    // 다른 종류에서 고른 태그도 보여야 여기서 뺄 수 있다.
    final tags = [
      ...currentSub.exampleTags,
      ..._selectedCustomTags
          .where((t) => !currentSub.exampleTags.contains(t)),
    ];

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: tags.map((tag) {
        final isAdded = _selectedCustomTags.contains(tag);
        return ActionChip(
          avatar: Icon(
            isAdded ? Icons.check : Icons.add,
            size: 14,
            color: isAdded ? OomuTokens.surface : textSecondary,
          ),
          label: Text(tag),
          backgroundColor: isAdded ? OomuTokens.textPrimary : surfaceColor,
          side: BorderSide.none,
          labelStyle: TextStyle(
            color: isAdded ? OomuTokens.surface : textPrimary,
            fontSize: OomuTokens.fs13,
            fontWeight: isAdded ? FontWeight.bold : FontWeight.w500,
          ),
          onPressed: () {
            setState(() {
              if (isAdded) {
                _selectedCustomTags.remove(tag);
              } else {
                _selectedCustomTags.add(tag);
              }
            });
            refresh?.call();
          },
        );
      }).toList(),
    );
  }
}
