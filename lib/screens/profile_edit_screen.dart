import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../utils/global_data.dart';
import '../utils/oomu_ui_helpers.dart';
import '../utils/profile_policy.dart';
import '../utils/app_image.dart';
import '../services/r2_storage_service.dart';
import 'login_screen.dart';
import 'user_profile_screen.dart';
import '../ui/oomu_tokens.dart';
import '../ui/oomu_button.dart';
import '../constants/profile_options.dart';
import '../utils/oomu_nav.dart';
import '../utils/profile_taste.dart';
import '../utils/profile_presence.dart';
import 'profile_taste_setup_screen.dart';

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final Color textPrimary = OomuTokens.textPrimary;
  final Color textSecondary = OomuTokens.textSecondary;
  final Color surfaceColor = OomuTokens.surface;
  final Color accentColor = OomuTokens.coral;

  final TextEditingController _nicknameController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();
  final TextEditingController _jobController = TextEditingController();
  final TextEditingController _mbtiController = TextEditingController();

  String _gender = '';
  String _role = 'user';
  String _avatarUrl = '';

  final List<String> _availableHobbies = [
    '맛집탐방',
    '러닝',
    '전시회',
    '와인',
    '드라이브',
    '캠핑',
    '보드게임',
    '방탈출',
    '뮤지컬',
    '카페투어'
  ];
  List<String> _selectedHobbies = [];

  final List<String> _availablePersonalities =
      ProfileOptions.personalityOptions;
  List<String> _selectedPersonalities = [];

  final List<String> _availableDrinking = ProfileOptions.drinkingOptions;
  List<String> _selectedDrinking = [];

  final List<String> _availableSmoking = ProfileOptions.smokingOptions;
  List<String> _selectedSmoking = [];

  final List<String> _availablePet = ProfileOptions.petOptions;
  List<String> _selectedPet = [];
  List<String> _photoUrls = [];
  ProfileTaste _taste = const ProfileTaste();
  ProfilePresence _presence = const ProfilePresence();

  bool _isLoading = true;
  bool _isSaving = false;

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

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      _nicknameController.text = globalData.userNickname.value;
      _nameController.text = globalData.userName.value;
      _ageController.text =
          globalData.userAge.value > 0 ? '${globalData.userAge.value}' : '';
      _gender = globalData.userGender.value;
      _locationController.text = globalData.userLocation.value;
      _bioController.text = globalData.userBio.value;
      _jobController.text = globalData.userJob.value;
      _mbtiController.text = globalData.userMbti.value;
      _selectedHobbies = List<String>.from(globalData.userHobbies.value);
      _selectedPersonalities =
          List<String>.from(globalData.userPersonalities.value);
      _selectedDrinking = List<String>.from(globalData.userDrinking.value);
      _selectedSmoking = globalData.userSmoking.value.isNotEmpty
          ? [globalData.userSmoking.value]
          : <String>[];
      _selectedPet = globalData.userPet.value.isNotEmpty
          ? [globalData.userPet.value]
          : <String>[];
      _avatarUrl = globalData.userAvatar.value;
      _photoUrls = List<String>.from(globalData.userPhotos.value);

      final uid = globalData.activeUserId.trim();
      final session = globalData.sessionGeneration;
      if (Firebase.apps.isNotEmpty && uid.isNotEmpty && uid != 'guest') {
        final doc =
            await FirebaseFirestore.instance.collection('users').doc(uid).get();
        if (!mounted || !globalData.isActiveSession(session, uid)) return;
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          globalData.applyProfileData(data);
          _taste = ProfileTaste.fromUserDoc(data);
          _presence = ProfilePresence.fromUserDoc(data);
          _nicknameController.text =
              (data['nickname'] ?? _nicknameController.text).toString().trim();
          _nameController.text =
              (data['name'] ?? _nameController.text).toString().trim();
          final rawAge = data['age'];
          if (rawAge != null && rawAge.toString().trim().isNotEmpty) {
            _ageController.text = rawAge.toString().trim();
          }
          _gender = (data['gender'] ?? _gender).toString().trim();
          _role = (data['role'] ?? _role).toString().trim();
          _locationController.text =
              (data['location'] ?? _locationController.text).toString().trim();
          _bioController.text =
              (data['bio'] ?? _bioController.text).toString().trim();
          _jobController.text =
              (data['job'] ?? _jobController.text).toString().trim();
          _mbtiController.text =
              (data['mbti'] ?? _mbtiController.text).toString().trim();
          _selectedHobbies = _parseSafeList(
              data['hobbies'] ?? data['interests'], _selectedHobbies);
          _selectedPersonalities =
              _parseSafeList(data['personalities'], _selectedPersonalities);
          _selectedDrinking =
              _parseSafeList(data['drinking'], _selectedDrinking);
          _selectedSmoking = _parseSafeList(data['smoking'], _selectedSmoking);
          _selectedPet = _parseSafeList(data['pet'], _selectedPet);
          final loadedAvatar =
              (data['photoUrl'] ?? data['avatarUrl'])?.toString().trim();
          if (loadedAvatar != null && loadedAvatar.isNotEmpty) {
            _avatarUrl = loadedAvatar;
          }
          if (data['photoUrls'] is List) {
            _photoUrls = (data['photoUrls'] as List)
                .map((e) => e.toString().trim())
                .where((s) => s.isNotEmpty)
                .toList();
          } else if (_avatarUrl.isNotEmpty && _photoUrls.isEmpty) {
            _photoUrls = [_avatarUrl];
          }
        }
      }
    } catch (e) {
      debugPrint("Error loading profile: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveProfile() async {
    final uid = globalData.activeUserId.trim();
    final session = globalData.sessionGeneration;
    if (uid.isEmpty || uid == 'guest') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('로그인하면 프로필을 저장할 수 있어요'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen(initialStage: 2)),
      );
      return;
    }

    final nick = _nicknameController.text.trim();
    if (nick.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('닉네임을 1자 이상 입력해주세요.'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }

    int parsedAge = int.tryParse(_ageController.text.trim()) ?? 0;
    if (parsedAge < 19 || parsedAge > 99) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('올바른 나이를 입력해주세요 (만 19세 이상).'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });
    try {
      final updatedPhotos = List<String>.from(_photoUrls);
      if (_avatarUrl.isNotEmpty) {
        if (updatedPhotos.isEmpty) {
          updatedPhotos.add(_avatarUrl);
        } else if (!updatedPhotos.contains(_avatarUrl)) {
          updatedPhotos[0] = _avatarUrl;
        }
      }

      if (Firebase.apps.isNotEmpty && uid.isNotEmpty && uid != 'guest') {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'nickname': nick,
          'name': _nameController.text.trim(),
          'age': parsedAge,
          'gender': _gender,
          'isProfileComplete': hasAllRequiredProfileFields({
            'nickname': nick,
            'age': parsedAge,
            'gender': _gender,
            'location': _locationController.text.trim(),
          }),
          'photoUrls': updatedPhotos,
          'photoUrl': _avatarUrl,
          'avatarUrl': _avatarUrl,
          'location': _locationController.text.trim(),
          'bio': _bioController.text.trim(),
          'job': _jobController.text.trim(),
          'mbti': _mbtiController.text.trim(),
          'hobbies': _selectedHobbies,
          'interests': _selectedHobbies,
          'personalities': _selectedPersonalities,
          'drinking': _selectedDrinking,
          'smoking': _selectedSmoking.isNotEmpty ? _selectedSmoking.first : '',
          'pet': _selectedPet.isNotEmpty ? _selectedPet.first : '',
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (!mounted || !globalData.isActiveSession(session, uid)) return;

      globalData.userNickname.value = nick;
      globalData.userName.value = _nameController.text.trim();
      globalData.userAge.value = parsedAge;
      globalData.userGender.value = _gender;
      globalData.userLocation.value = _locationController.text.trim();
      globalData.userBio.value = _bioController.text.trim();
      globalData.userJob.value = _jobController.text.trim();
      globalData.userMbti.value = _mbtiController.text.trim();
      globalData.userHobbies.value = List<String>.from(_selectedHobbies);
      globalData.userPersonalities.value =
          List<String>.from(_selectedPersonalities);
      globalData.userDrinking.value = List<String>.from(_selectedDrinking);
      globalData.userSmoking.value =
          _selectedSmoking.isNotEmpty ? _selectedSmoking.first : '';
      globalData.userPet.value =
          _selectedPet.isNotEmpty ? _selectedPet.first : '';
      globalData.userAvatar.value = _avatarUrl;
      globalData.userPhotos.value = updatedPhotos;

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('프로필을 저장했어요.')),
        );
      }
    } catch (e) {
      debugPrint("Error saving profile: $e");
      if (mounted && globalData.isActiveSession(session, uid)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('프로필을 저장하지 못했어요. 입력 내용은 유지됩니다. 다시 시도해 주세요.'),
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

  bool _isUploadingPhoto = false;

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: source,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (file == null) return;

      setState(() => _isUploadingPhoto = true);
      final bytes = await file.readAsBytes();
      String uploadedUrl = '';
      try {
        uploadedUrl = await r2Storage.uploadImageBytes(
          bytes: bytes,
          fileName: file.name,
          category: R2UploadCategory.profile,
        );
      } catch (e) {
        // 사진 형식·크기 문제는 진짜 이유를 그대로 보여 준다(체크리스트 43번)
        if (e is R2InvalidFileTypeException || e is R2FileSizeExceededException) rethrow;
        debugPrint('[R2 Storage] Upload fallback: $e');
        uploadedUrl = file.path;
      }

      final String finalAvatar;
      if (uploadedUrl.isNotEmpty && !uploadedUrl.startsWith('blob:')) {
        finalAvatar =
            await R2StorageService.compressDataUrlIfOversized(uploadedUrl);
      } else {
        finalAvatar =
            await R2StorageService.toCompressedDataUrl(bytes, file.name);
      }
      final shownBefore = _avatarUrl;
      setState(() {
        _avatarUrl = finalAvatar;
        _isUploadingPhoto = false;
      });
      // 바꾸기 전 사진: DB 저장이 끝난 뒤, 다른 곳에 안 쓰이면 Cloudflare 에서 지운다
      final previousAvatar = globalData.userAvatar.value;

      // Immediately sync to active user doc (exclude guest)
      final uid = globalData.activeUserId.trim();
      bool saved;
      if (Firebase.apps.isNotEmpty && uid.isNotEmpty && uid != 'guest') {
        // 대표 사진과 사진 목록을 같이 맞춘다(체크리스트 44번)
        final photos = await R2StorageService.photoListWithNewAvatar(
            uid, finalAvatar, previousAvatar);
        saved = await globalData
            .updateAvatar(finalAvatar, alsoSave: {'photoUrls': photos});
        if (saved) {
          globalData.userPhotos.value = photos;
          if (mounted) setState(() => _photoUrls = List<String>.from(photos));
          unawaited(r2Storage.deleteReplacedAvatar(previousAvatar, finalAvatar));
        } else if (mounted && _avatarUrl == finalAvatar) {
          // 실패 안내는 updateAvatar 가 띄운다. 이 화면의 사진도 되돌린다(#263).
          setState(() => _avatarUrl = shownBefore);
        }
      } else {
        saved = await globalData.updateAvatar(finalAvatar);
      }

      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(source == ImageSource.camera
                ? '프로필 사진을 바꿨어요.'
                : '프로필 사진을 바꿨어요.'),
            backgroundColor: OomuTokens.coral,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(R2StorageService.userMessage(e))),
        );
      }
    }
  }

  void _showAvatarPickerModal(BuildContext context) {
    final presetAvatars = [
      'assets/images/민지.png',
      'assets/images/시연.png',
      'assets/images/지연.png',
      'assets/images/지훈.png',
      'assets/images/정재.png',
      'assets/images/지안.png',
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: OomuTokens.border,
                        borderRadius: BorderRadius.circular(OomuTokens.r2)),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('프로필 사진 변경',
                    style:
                        TextStyle(fontSize: OomuTokens.fs18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickAndUploadPhoto(ImageSource.camera);
                        },
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: OomuTokens.primarySubtle,
                            borderRadius: BorderRadius.circular(OomuTokens.r16),
                            border: Border.all(
                                color: OomuTokens.coral
                                    .withValues(alpha: 0.3)),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.photo_camera_rounded,
                                  color: OomuTokens.coral, size: 28),
                              SizedBox(height: 8),
                              Text('사진 찍기',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: OomuTokens.fs14)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickAndUploadPhoto(ImageSource.gallery);
                        },
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: OomuTokens.primarySubtle,
                            borderRadius: BorderRadius.circular(OomuTokens.r16),
                            border: Border.all(
                                color: OomuTokens.coral
                                    .withValues(alpha: 0.3)),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.photo_library_rounded,
                                  color: OomuTokens.coral, size: 28),
                              SizedBox(height: 8),
                              Text('앨범에서 선택',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: OomuTokens.fs14)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text('기본 캐릭터 아바타',
                    style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        fontWeight: FontWeight.bold,
                        color: OomuTokens.textSecondary)),
                const SizedBox(height: 10),
                SizedBox(
                  height: 60,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: presetAvatars.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, idx) {
                      final pAvatar = presetAvatars[idx];
                      final isSelected = _avatarUrl == pAvatar;
                      return GestureDetector(
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(ctx);
                          final shownBefore = _avatarUrl;
                          setState(() => _avatarUrl = pAvatar);
                          final saved = await globalData.updateAvatar(pAvatar);
                          if (!saved && mounted && _avatarUrl == pAvatar) {
                            setState(() => _avatarUrl = shownBefore);
                          }
                          // 고르는 창(ctx)은 이미 닫혔으므로 이 화면에 띄운다.
                          if (mounted && saved) {
                            messenger.showSnackBar(
                              const SnackBar(
                                  content: Text('프로필 사진을 바꿨어요.')),
                            );
                          }
                        },
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected
                                  ? OomuTokens.coral
                                  : OomuTokens.border,
                              width: isSelected ? 3 : 1.5,
                            ),
                            image: DecorationImage(
                                image: AssetImage(pAvatar), fit: BoxFit.cover),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTextField(String label, TextEditingController controller,
      {int maxLines = 1,
      String hint = '',
      TextInputType? keyboardType,
      TextInputAction? textInputAction}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontWeight: OomuTokens.w700,
                fontSize: OomuTokens.fs14,
                color: OomuTokens.textPrimary)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          textInputAction: textInputAction ??
              (maxLines > 1 ? TextInputAction.newline : TextInputAction.next),
          style: const TextStyle(
              fontSize: OomuTokens.fs16,
              color: OomuTokens.textPrimary,
              fontWeight: OomuTokens.w600),
          decoration: InputDecoration(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            hintText: hint,
            hintStyle: const TextStyle(
                color: OomuTokens.textMuted,
                fontSize: OomuTokens.fs14,
                fontWeight: OomuTokens.w400),
            fillColor: OomuTokens.surfaceMuted,
            filled: true,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                borderSide: const BorderSide(color: OomuTokens.border)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                borderSide: const BorderSide(color: OomuTokens.border)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                borderSide:
                    const BorderSide(color: OomuTokens.coral, width: 1.5)),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildGenderSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('성별',
            style: TextStyle(
                fontWeight: OomuTokens.w700,
                fontSize: OomuTokens.fs14,
                color: OomuTokens.textPrimary)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _gender = '여성');
                },
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: _gender == '여성'
                        ? OomuTokens.coral
                        : OomuTokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                    border: Border.all(
                        color: _gender == '여성'
                            ? OomuTokens.coral
                            : OomuTokens.border),
                  ),
                  child: Center(
                    child: Text(
                      '여성',
                      style: TextStyle(
                        color: _gender == '여성'
                            ? Colors.white
                            : OomuTokens.textPrimary,
                        fontWeight: OomuTokens.w700,
                        fontSize: OomuTokens.fs14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _gender = '남성');
                },
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: _gender == '남성'
                        ? OomuTokens.textPrimary
                        : OomuTokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                    border: Border.all(
                        color: _gender == '남성'
                            ? OomuTokens.textPrimary
                            : OomuTokens.border),
                  ),
                  child: Center(
                    child: Text(
                      '남성',
                      style: TextStyle(
                        color: _gender == '남성'
                            ? Colors.white
                            : OomuTokens.textPrimary,
                        fontWeight: OomuTokens.w700,
                        fontSize: OomuTokens.fs14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildChipSection(
      String title, List<String> available, List<String> selected,
      {bool isSingle = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontWeight: OomuTokens.w700,
                fontSize: OomuTokens.fs14,
                color: OomuTokens.textPrimary)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: available.map((item) {
            final isSelected = selected.contains(item);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSingle) {
                    selected.clear();
                    selected.add(item);
                  } else {
                    if (isSelected) {
                      selected.remove(item);
                    } else {
                      selected.add(item);
                    }
                  }
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color:
                      isSelected ? OomuTokens.coral : OomuTokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(OomuTokens.r12),
                  border: Border.all(
                      color: isSelected ? OomuTokens.coral : OomuTokens.border),
                ),
                child: Text(item,
                    style: TextStyle(
                        color:
                            isSelected ? Colors.white : OomuTokens.textPrimary,
                        fontWeight:
                            isSelected ? OomuTokens.w700 : OomuTokens.w600,
                        fontSize: OomuTokens.fs14)),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  void _openPreview(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          isSelf: true,
          previewDraft: true,
          userId: globalData.activeUserId,
          userName: _nicknameController.text.trim().isNotEmpty
              ? _nicknameController.text.trim()
              : '닉네임 미설정',
          userAge: _ageController.text.trim(),
          userLocation: _locationController.text.trim(),
          userBio: _bioController.text.trim(),
          userAvatar: _avatarUrl,
          userPhotos: _photoUrls.isNotEmpty
              ? _photoUrls
              : (_avatarUrl.isNotEmpty ? [_avatarUrl] : null),
          userManner:
              OomuUiHelpers.parseMannerValue(globalData.temperature.value),
          userJob: _jobController.text.trim(),
          userMbti: _mbtiController.text.trim(),
          userGender: _gender,
          userDrinking: _selectedDrinking,
          userSmoking:
              _selectedSmoking.isNotEmpty ? _selectedSmoking.first : '',
          userPet: _selectedPet.isNotEmpty ? _selectedPet.first : '',
          userPersonalities: _selectedPersonalities,
          userHobbies: _selectedHobbies,
          userTaste: _taste,
          userPresence: _presence,
        ),
      ),
    );
  }

  /// 새 시안(이슈 #79)의 5단계 취향·우무 온기 설정. 저장은 그 화면에서 users 문서에 바로 한다.
  Future<void> _openTasteSetup(BuildContext context) async {
    final result = await Navigator.push<ProfileSetupResult>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileTasteSetupScreen(
          initialTaste: _taste,
          initialPresence: _presence,
          initialBio: _bioController.text,
          location: _locationController.text.trim(),
          phoneVerified: globalData.isPhoneVerified.value,
          photoUrl: _avatarUrl,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _taste = result.taste;
      _presence = result.presence;
      _bioController.text = globalData.userBio.value;
    });
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: OomuTokens.fs16,
              fontWeight: OomuTokens.w700,
              color: OomuTokens.textPrimary,
              fontFamily: OomuTokens.fontFamily,
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.textMuted,
                fontFamily: OomuTokens.fontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        // 딥링크로 열려 루트 화면이면 자동 뒤로가기가 없으므로 직접 둔다(pop 할 곳 없으면 홈).
        leading: IconButton(
          tooltip: '뒤로가기',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => oomuBack(context, homeTab: 3),
        ),
        title: Text('내 프로필 수정',
            style: TextStyle(
                color: textPrimary, fontSize: OomuTokens.fs18, fontWeight: FontWeight.bold)),
        actions: [
          TextButton.icon(
            onPressed: () => _openPreview(context),
            icon: const Icon(Icons.remove_red_eye_outlined,
                size: 18, color: OomuTokens.coral),
            label: const Text(
              '미리보기',
              style: TextStyle(
                color: OomuTokens.coral,
                fontWeight: FontWeight.bold,
                fontSize: OomuTokens.fs14,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentColor))
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: _isUploadingPhoto
                          ? null
                          : () => _showAvatarPickerModal(context),
                      child: Stack(
                        children: [
                          Container(
                            width: 104,
                            height: 104,
                            decoration: BoxDecoration(
                              color: OomuTokens.surfaceMuted,
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: OomuTokens.border, width: 1),
                              image: _avatarUrl.trim().isNotEmpty
                                  ? DecorationImage(
                                      image: appImg(_avatarUrl),
                                      fit: BoxFit.cover)
                                  : null,
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4)),
                              ],
                            ),
                            child: _isUploadingPhoto
                                ? Container(
                                    decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.4),
                                        shape: BoxShape.circle),
                                    child: const Center(
                                        child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2)),
                                  )
                                : (_avatarUrl.trim().isEmpty
                                    ? const Center(
                                        child: Icon(
                                            Icons.person_outline_rounded,
                                            color: OomuTokens.textMuted,
                                            size: 46),
                                      )
                                    : null),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: accentColor,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(Icons.camera_alt_rounded,
                                  color: Colors.white, size: 16),
                            ),
                          ),
                          if (_role == 'admin')
                            Positioned(
                              top: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [
                                    OomuTokens.coral,
                                    OomuTokens.coral
                                  ]),
                                  borderRadius: BorderRadius.circular(OomuTokens.r10),
                                ),
                                child: const Text('Admin',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: OomuTokens.fs11,
                                        fontWeight: FontWeight.bold)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text('사진을 탭하여 변경',
                        style: TextStyle(
                            fontSize: OomuTokens.fs12,
                            color: textSecondary,
                            fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 28),

                  // 1. 기본 정보 (Basic Info)
                  _buildSectionHeader(
                      '기본 정보', '프로필 미리보기 및 이웃에게 표시되는 기본 정보입니다.'),
                  _buildTextField('닉네임 (활동명)', _nicknameController,
                      hint: '예: 오오무 운영팀 또는 닉네임'),
                  Row(
                    children: [
                      Expanded(
                          child: _buildTextField('이름 (실명)', _nameController,
                              hint: '예: 홍길동')),
                      const SizedBox(width: 16),
                      Expanded(
                          child: _buildTextField('나이', _ageController,
                              hint: '예: 29',
                              keyboardType: TextInputType.number)),
                    ],
                  ),
                  _buildGenderSelector(),
                  _buildTextField('활동 동네 / 지역', _locationController,
                      hint: '예: 서울 마포구 연남동'),
                  Row(
                    children: [
                      Expanded(
                          child: _buildTextField(
                              ProfileOptions.jobLabel, _jobController,
                              hint: '예: IT/개발')),
                      const SizedBox(width: 16),
                      Expanded(
                          child: _buildTextField(
                              ProfileOptions.mbtiLabel, _mbtiController,
                              hint: '예: ENFJ')),
                    ],
                  ),
                  _buildChipSection(ProfileOptions.drinkingLabel,
                      _availableDrinking, _selectedDrinking),
                  _buildChipSection(ProfileOptions.smokingLabel,
                      _availableSmoking, _selectedSmoking,
                      isSingle: true),
                  _buildChipSection(
                      ProfileOptions.petLabel, _availablePet, _selectedPet,
                      isSingle: true),
                  const Divider(height: 36),

                  // 2. 성격 및 매력 태그 (Personality Tags)
                  _buildSectionHeader(ProfileOptions.personalityLabel,
                      '나의 매력을 보여줄 수 있는 태그를 선택해주세요.'),
                  _buildChipSection(
                      '성격 태그', _availablePersonalities, _selectedPersonalities),
                  const Divider(height: 36),

                  // 3. 나의 이야기 (Bio / Intro)
                  _buildSectionHeader(
                      '나의 이야기 (한줄 소개)', '동네 이웃들에게 전하고 싶은 따뜻한 인사를 남겨주세요.'),
                  _buildTextField('한줄 소개', _bioController,
                      maxLines: 3,
                      hint: '예: 동네 친구들과 소소하고 따뜻하게 이야기 나누는 것을 좋아합니다'),
                  const Divider(height: 36),

                  // 4. 관심사 / 취향 (Interests & Hobbies)
                  _buildSectionHeader(
                      ProfileOptions.hobbiesLabel, '함께 즐기고 싶은 취미나 활동을 선택해주세요.'),
                  _buildChipSection(
                      '나의 관심사 / 취향', _availableHobbies, _selectedHobbies),
                  const SizedBox(height: 10),

                  // 취향·우무 온기 설정(5단계)
                  InkWell(
                    onTap: () => _openTasteSetup(context),
                    borderRadius: BorderRadius.circular(OomuTokens.r16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: OomuTokens.s20, vertical: OomuTokens.s16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '취향·우무 온기 설정',
                                  style: TextStyle(
                                    fontWeight: OomuTokens.w700,
                                    fontSize: OomuTokens.fs14,
                                    color: OomuTokens.textPrimary,
                                  ),
                                ),
                                SizedBox(height: OomuTokens.s4),
                                Text(
                                  '만남 리듬·술취향·식성·놀거리를 5단계로 채워요',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    color: OomuTokens.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.arrow_forward_ios_rounded,
                              size: 14, color: OomuTokens.textMuted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: OomuTokens.s12),

                  // 내 프로필 미리보기 카드 배너
                  InkWell(
                    onTap: () => _openPreview(context),
                    borderRadius: BorderRadius.circular(OomuTokens.r16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: OomuTokens.coral.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.remove_red_eye_rounded,
                                color: OomuTokens.coral, size: 20),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '내 프로필 미리보기',
                                  style: TextStyle(
                                    fontWeight: OomuTokens.w700,
                                    fontSize: OomuTokens.fs14,
                                    color: OomuTokens.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  '다른 동네 이웃에게 보여질 화면을 실시간 확인하세요',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    color: OomuTokens.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios_rounded,
                              size: 14, color: OomuTokens.textMuted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            OomuTokens.s20,
            OomuTokens.s8,
            OomuTokens.s20,
            MediaQuery.of(context).viewInsets.bottom + OomuTokens.s12,
          ),
          child: OomuButton(
            label: '저장하기',
            isLoading: _isSaving,
            onPressed: _isSaving ? null : _saveProfile,
          ),
        ),
      ),
    );
  }
}
