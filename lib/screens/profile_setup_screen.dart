import 'dart:async';
import '../ui/oomu_tokens.dart';
import '../ui/oomu_sheet.dart';
import '../widgets/phone_verification_field.dart';
import '../widgets/birth_date_sheet.dart';
import '../utils/birth_date.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kpostal/kpostal.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../services/auth_service.dart';
import '../services/r2_storage_service.dart';
import '../utils/server_config.dart';
import '../utils/app_image.dart';
import '../utils/global_data.dart';
import '../constants/profile_options.dart';
import 'oomu_home_screen.dart';
import 'profile_taste_setup_screen.dart';

/// 대기업(위피·글램·틴더·문토) 온보딩 UX/UI 규격을 적용한
/// 신규 회원 프로필 등록 및 수정 화면
class ProfileSetupScreen extends StatefulWidget {
  final bool isEditing;

  /// 시작할 단계(1~4). 화면 시험에서 2~4단계로 바로 들어갈 때만 쓴다.
  @visibleForTesting
  final int initialStep;
  const ProfileSetupScreen(
      {super.key, this.isEditing = false, this.initialStep = 1});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  // OOMU 브랜드 테마 색상 (docs/OOMU_DESIGN_SYSTEM.md 및 OomuTokens 준수)
  static const Color primaryColor = OomuTokens.coral;
  static const Color primaryLight = OomuTokens.surfaceMuted;
  static const Color textTitle = OomuTokens.textPrimary;
  static const Color textBody = OomuTokens.textBody;
  static const Color textCaption = OomuTokens.textMuted;
  static const Color surfaceSub = OomuTokens.background;
  static const Color borderLight = OomuTokens.border;

  int _currentStep = 1;
  bool _isLoading = false;
  bool _isUploadingPhoto = false;

  // Step 1: 사진 슬롯 (최대 4장, 1번 슬롯 = 대표 정면 사진)
  final List<String> _photoUrls = [];
  // 이 화면에서 R2에 올렸지만 아직 프로필로 저장 안 된 사진. 건너뛰기·교체·빼기 때 지운다(사진 4차 검수 5번).
  final Set<String> _uploadedThisScreen = <String>{};

  // Step 2: 기본 인적사항 & 본인 인증
  final TextEditingController _nicknameController = TextEditingController();
  String _selectedGender = '여성';
  final TextEditingController _birthDateController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  bool _isPhoneVerified = false;

  // Step 3: 활동 동네 설정 (다음 주소 API)
  String _selectedAddress = '';
  String _selectedDong = '';
  final TextEditingController _detailAddressController =
      TextEditingController();

  // Step 4: 취향, 직업, MBTI, 한줄 소개
  final TextEditingController _jobController = TextEditingController();
  String _selectedMbti = '';
  final List<String> _selectedHobbies = [];
  final List<String> _selectedPersonalities = [];
  final List<String> _selectedDrinking = [];
  String _selectedSmoking = '';
  String _selectedPet = '';
  final TextEditingController _bioController = TextEditingController(
    text: '',
  );

  // 라이프스타일 선택 목록 (ProfileOptions SSOT)
  final List<String> _personalitiesList = ProfileOptions.personalityOptions;
  final List<String> _drinkingList = ProfileOptions.drinkingOptions;
  final List<String> _smokingList = ProfileOptions.smokingOptions;
  final List<String> _petList = ProfileOptions.petOptions;

  // 16가지 MBTI 목록
  final List<String> _mbtiList = ProfileOptions.mbtiOptions;

  // 추천 취미/관심사 태그
  final List<String> _hobbiesList = ProfileOptions.hobbiesOptions;

  @override
  void initState() {
    super.initState();
    _currentStep = widget.initialStep.clamp(1, 4);
    _loadInitialUserData();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _birthDateController.dispose();
    _phoneController.dispose();
    _detailAddressController.dispose();
    _jobController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialUserData() async {
    if (Firebase.apps.isEmpty) return;
    final uid = authService.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (!mounted || authService.currentUser?.uid != uid) return;
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data['nickname'] != null &&
            data['nickname'].toString().isNotEmpty) {
          _nicknameController.text = data['nickname'];
        } else if (data['name'] != null &&
            data['name'].toString().isNotEmpty &&
            data['name'] != '회원') {
          _nicknameController.text = data['name'];
        }
        if (data['gender'] != null &&
            (data['gender'] == '남성' || data['gender'] == '여성')) {
          _selectedGender = data['gender'];
        }
        if (data['birthDate'] != null) {
          _birthDateController.text = data['birthDate'];
        }
        final userDocPhone = (data['phone'] ?? '').toString().trim();
        final bool userDocVerified = data['isPhoneVerified'] == true;
        final authPhone = authService.currentUser?.phoneNumber ?? '';
        final effectivePhone =
            userDocPhone.isNotEmpty ? userDocPhone : authPhone;
        if (effectivePhone.isNotEmpty) {
          _phoneController.text = effectivePhone;
        }
        _isPhoneVerified = userDocVerified || globalData.isPhoneVerified.value;
        if (data['location'] != null &&
            data['location'].toString().isNotEmpty) {
          _selectedDong = data['location'];
        }
        if (data['address'] != null && data['address'].toString().isNotEmpty) {
          _selectedAddress = data['address'];
        }
        if (data['detailAddress'] != null) {
          _detailAddressController.text = data['detailAddress'];
        }
        if (data['job'] != null) {
          _jobController.text = data['job'];
        }
        if (data['mbti'] != null && _mbtiList.contains(data['mbti'])) {
          _selectedMbti = data['mbti'];
        }
        if (data['bio'] != null) {
          _bioController.text = data['bio'];
        }
        if (data['personalities'] is List) {
          _selectedPersonalities.clear();
          for (var p in data['personalities']) {
            _selectedPersonalities.add(p.toString());
          }
        }
        if (data['drinking'] is List) {
          _selectedDrinking.clear();
          for (var d in data['drinking']) {
            _selectedDrinking.add(d.toString());
          }
        }
        if (data['smoking'] != null && data['smoking'].toString().isNotEmpty) {
          _selectedSmoking = data['smoking'].toString();
        }
        if (data['pet'] != null && data['pet'].toString().isNotEmpty) {
          _selectedPet = data['pet'].toString();
        }
        if (data['photoUrls'] is List &&
            (data['photoUrls'] as List).isNotEmpty) {
          _photoUrls.clear();
          for (var p in data['photoUrls']) {
            _photoUrls.add(p.toString());
          }
        } else {
          final avatar = (data['photoUrl'] ?? data['avatarUrl'] ?? '').toString();
          if (avatar.isNotEmpty) _photoUrls.add(avatar);
        }

        // private/contact 서브컬렉션에서 PII(전화번호, 주소 등) 프리필 복구
        try {
          final contactDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .collection('private')
              .doc('contact')
              .get();
          if (contactDoc.exists && contactDoc.data() != null) {
            final cData = contactDoc.data()!;
            if (_birthDateController.text.isEmpty &&
                cData['birthDate'] != null) {
              _birthDateController.text = cData['birthDate'].toString();
            }
            final cPhone = (cData['phone'] ?? cData['phoneNumber'] ?? '')
                .toString()
                .trim();
            if (_phoneController.text.isEmpty && cPhone.isNotEmpty) {
              _phoneController.text = cPhone;
            }
            if (_selectedAddress.isEmpty && cData['address'] != null) {
              _selectedAddress = cData['address'].toString();
            }
            if (_detailAddressController.text.isEmpty &&
                cData['detailAddress'] != null) {
              _detailAddressController.text = cData['detailAddress'].toString();
            }
          }
        } catch (err) { debugPrint('[profile_setup_screen] 실패를 무시했음: $err'); }

        if (_nicknameController.text.isEmpty &&
            globalData.userNickname.value.trim().isNotEmpty) {
          _nicknameController.text = globalData.userNickname.value.trim();
        }
        if (_phoneController.text.isEmpty &&
            globalData.userPhone.value.trim().isNotEmpty) {
          _phoneController.text = globalData.userPhone.value.trim();
        }
        final hasValidPhone =
            _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '').length >=
                10;
        _isPhoneVerified =
            (userDocVerified || globalData.isPhoneVerified.value) &&
                hasValidPhone;

        setState(() {});
      }
    } catch (e) {
      debugPrint('[ProfileSetup] Load user data error: $e');
    }
  }

  // --- Step 1: 사진 등록 액션 ---
  Future<void> _pickAndUploadPhoto(int targetIndex) async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(OomuTokens.r24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: borderLight,
                      borderRadius: BorderRadius.circular(OomuTokens.r2))),
              const SizedBox(height: 16),
              Text(
                targetIndex == 0
                    ? '대표 정면 사진 등록'
                    : '${targetIndex + 1}번째 사진 등록',
                style: const TextStyle(
                    fontSize: OomuTokens.fs17,
                    fontWeight: FontWeight.bold,
                    color: textTitle),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                      color: primaryLight, shape: BoxShape.circle),
                  child: const Icon(Icons.photo_library, color: primaryColor),
                ),
                title: const Text('앨범(갤러리)에서 사진 선택',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('자연스러운 일상이나 선명한 정면 사진',
                    style: TextStyle(fontSize: OomuTokens.fs12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _executeImagePick(ImageSource.gallery, targetIndex);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                      color: surfaceSub, shape: BoxShape.circle),
                  child: const Icon(Icons.camera_alt, color: textTitle),
                ),
                title: const Text('카메라로 바로 촬영',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _executeImagePick(ImageSource.camera, targetIndex);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _executeImagePick(ImageSource source, int targetIndex) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (picked == null) return;

      setState(() => _isUploadingPhoto = true);

      final bytes = await picked.readAsBytes();
      String uploadedUrl = '';
      try {
        uploadedUrl = await r2Storage.uploadImageBytes(
          bytes: bytes,
          fileName: picked.name,
          category: R2UploadCategory.profile,
        );
      } catch (e) {
        // 사진 형식·크기 문제는 진짜 이유를 그대로 보여 준다(체크리스트 43번)
        if (e is R2InvalidFileTypeException || e is R2FileSizeExceededException) rethrow;
        debugPrint('[R2 Storage] Fallback to picked file path: $e');
        uploadedUrl = picked.path;
      }

      final String finalUrl;
      if (uploadedUrl.isNotEmpty && !uploadedUrl.startsWith('blob:')) {
        finalUrl =
            await R2StorageService.compressDataUrlIfOversized(uploadedUrl);
      } else {
        finalUrl =
            await R2StorageService.toCompressedDataUrl(bytes, picked.name);
      }

      if (finalUrl.startsWith('${ServerConfig.r2UploadBaseUrl}/f/')) {
        _uploadedThisScreen.add(finalUrl);
      }
      if (targetIndex < _photoUrls.length) {
        final replaced = _photoUrls[targetIndex];
        if (replaced != finalUrl && _uploadedThisScreen.remove(replaced)) {
          unawaited(r2Storage.deleteOwnPhoto(replaced));
        }
      }
      setState(() {
        if (targetIndex < _photoUrls.length) {
          _photoUrls[targetIndex] = finalUrl;
        } else {
          _photoUrls.add(finalUrl);
        }
        _isUploadingPhoto = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(targetIndex == 0
                ? '대표 사진을 등록했어요.'
                : '${targetIndex + 1}번째 사진을 등록했어요.'),
            backgroundColor: primaryColor,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      setState(() => _isUploadingPhoto = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(R2StorageService.userMessage(e))));
      }
    }
  }

  void _removePhoto(int index) {
    if (index < _photoUrls.length) {
      final removed = _photoUrls[index];
      if (_uploadedThisScreen.remove(removed)) {
        unawaited(r2Storage.deleteOwnPhoto(removed));
      }
      setState(() {
        _photoUrls.removeAt(index);
      });
    }
  }

  // --- Step 3: 다음 주소 검색 (kpostal 연동 + 안전 모달 폴백) ---
  Future<void> _openDaumAddressSearch() async {
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => KpostalView(
            useLocalServer: false,
            title: '활동 동네 주소 검색',
            callback: (Kpostal result) {
              setState(() {
                _selectedAddress = result.address;
                final dong = result.bname.isNotEmpty
                    ? '${result.sigungu} ${result.bname}'
                    : result.address;
                _selectedDong = dong;
              });
            },
          ),
        ),
      );
    } catch (e) {
      debugPrint('[Kpostal] Dialog fallback: $e');
      _showQuickNeighborhoodDialog();
    }
  }

  void _showQuickNeighborhoodDialog() {
    final searchCtrl = TextEditingController();
    final quickDongs = [
      '서울 마포구 연남동',
      '서울 마포구 서교동 (홍대)',
      '서울 성동구 성수동',
      '서울 용산구 한남동',
      '서울 강남구 신사동 (가로수길)',
      '서울 강남구 역삼동',
      '서울 종로구 삼청동',
      '서울 마포구 망원동',
      '서울 영등포구 여의도동',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(OomuTokens.r24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                    child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                            color: borderLight,
                            borderRadius:
                                BorderRadius.circular(OomuTokens.r2)))),
                const SizedBox(height: 16),
                const Text('활동 동네 선택 (다음 지도 연동)',
                    style: TextStyle(
                        fontSize: OomuTokens.fs18,
                        fontWeight: FontWeight.w700,
                        color: textTitle)),
                const SizedBox(height: 8),
                const Text('자주 모이거나 활동하는 동네를 선택해 주세요',
                    style: TextStyle(
                        fontSize: OomuTokens.fs13, color: textCaption)),
                const SizedBox(height: 16),
                TextField(
                  controller: searchCtrl,
                  decoration: InputDecoration(
                    hintText: '동·읍·면 검색 (예: 연남동, 성수동)',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: surfaceSub,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r14),
                        borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                  ),
                  onSubmitted: (val) {
                    if (val.trim().isNotEmpty) {
                      setState(() {
                        _selectedAddress = '서울특별시 ${val.trim()}';
                        _selectedDong = val.trim();
                      });
                      Navigator.pop(ctx);
                    }
                  },
                ),
                const SizedBox(height: 16),
                const Text('인기 활동 동네 바로 선택',
                    style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        fontWeight: FontWeight.bold,
                        color: textTitle)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: quickDongs.map((dong) {
                    final isSel = _selectedDong == dong;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedDong = dong;
                          _selectedAddress = dong;
                        });
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          color: isSel ? primaryLight : surfaceSub,
                          borderRadius: BorderRadius.circular(OomuTokens.rPill),
                          border: Border.all(
                              color: isSel ? primaryColor : Colors.transparent),
                        ),
                        child: Text(
                          dong,
                          style: TextStyle(
                            fontSize: OomuTokens.fs13,
                            fontWeight:
                                isSel ? FontWeight.bold : FontWeight.w600,
                            color: isSel ? primaryColor : textBody,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 단계 이동 및 유효성 검사 ---
  void _onNextStep() {
    if (_currentStep == 1) {
      if (_photoUrls.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('얼굴이 잘 나온 대표 사진을 최소 1장 이상 등록해 주세요.'),
            backgroundColor: OomuTokens.coral,
          ),
        );
        return;
      }
      setState(() => _currentStep = 2);
    } else if (_currentStep == 2) {
      if (_nicknameController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('동네 친구들에게 불릴 닉네임을 입력해 주세요.')),
        );
        return;
      }
      final birth = BirthDate.tryParse(_birthDateController.text);
      if (birth == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('생년월일을 선택해 주세요.')),
        );
        return;
      }
      if (!BirthDate.isAdult(birth, DateTime.now())) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('만 19세 이상만 가입할 수 있어요.')),
        );
        return;
      }
      final cleanNum = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (cleanNum.length < 10) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('010으로 시작하는 휴대폰 번호를 입력해 주세요.')),
        );
        return;
      }
      final bool isAlreadyVerified = _isPhoneVerified ||
          globalData.isPhoneVerified.value ||
          authService.isAdmin;
      if (!isAlreadyVerified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('안전한 모임 문화를 위해 휴대폰 번호 인증을 완료해 주세요.')),
        );
        return;
      }
      if (cleanNum.isNotEmpty) {
        globalData.userPhone.value = cleanNum;
      }
      setState(() => _currentStep = 3);
    } else if (_currentStep == 3) {
      if (_selectedDong.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('활동 동네 주소를 검색해 설정해 주세요.')),
        );
        return;
      }
      setState(() => _currentStep = 4);
    } else if (_currentStep == 4) {
      _submitProfile();
    }
  }

  void _onPrevStep() {
    if (_currentStep > 1) {
      setState(() => _currentStep--);
    } else {
      if (widget.isEditing || Navigator.canPop(context)) {
        Navigator.pop(context);
      } else {
        _showExitConfirmation();
      }
    }
  }

  // 프로필 등록 건너뛰기 확인: 기본 대화상자 대신 OOMU 바텀시트(체크리스트 74번)
  Future<void> _showExitConfirmation() async {
    final skip = await OomuSheet.confirm(
      context,
      title: '프로필 등록을 다음에 할까요?',
      message: '지금 올린 사진은 저장되지 않아요.\n마이페이지에서 언제든 이어서 할 수 있어요.',
      confirmLabel: '다음에 하기',
      cancelLabel: '계속 작성',
      confirmColor: OomuTokens.primary,
    );
    if (!skip || !mounted) return;
    // 건너뛰면 이 화면에서 올린 사진은 프로필로 저장되지 않으므로 R2에서 지운다
    for (final url in _uploadedThisScreen) {
      unawaited(r2Storage.deleteOwnPhoto(url));
    }
    _uploadedThisScreen.clear();
    globalData.setSkipProfileSetup(true);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OOMUHomeScreen()),
      (route) => false,
    );
  }

  // --- 최종 제출 (Firestore 저장 및 동기화) ---
  Future<void> _submitProfile() async {
    setState(() => _isLoading = true);

    try {
      await authService.updateUserProfile(
        nickname: _nicknameController.text.trim(),
        gender: _selectedGender,
        birthDate: _birthDateController.text.trim(),
        phone: _phoneController.text.trim(),
        location: _selectedDong,
        detailAddress: _detailAddressController.text.trim(),
        job: _jobController.text.trim(),
        mbti: _selectedMbti,
        hobbies: _selectedHobbies,
        bio: _bioController.text.trim(),
        photoUrls: _photoUrls,
        personalities: _selectedPersonalities,
        drinking: _selectedDrinking,
        smoking: _selectedSmoking,
        pet: _selectedPet,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('프로필을 등록했어요. 환영해요!'),
            backgroundColor: OomuTokens.coral,
            duration: Duration(seconds: 2),
          ),
        );

        if (widget.isEditing) {
          Navigator.pop(context);
        } else {
          // 가입 직후: 새 시안의 5단계 취향 설정(건너뛰기 가능)을 거쳐 홈으로 간다.
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (_) => ProfileTasteSetupScreen(
                onboarding: true,
                initialBio: _bioController.text.trim(),
                location: _selectedDong,
                phoneVerified:
                    _isPhoneVerified || globalData.isPhoneVerified.value,
                photoUrl: _photoUrls.isNotEmpty ? _photoUrls.first : '',
              ),
            ),
            (_) => false,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('저장 실패: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 안드로이드 뒤로 가기(#179): 화면 위쪽 뒤로 버튼과 똑같이 움직인다.
    // 2~4단계는 앞 단계로(입력값은 State 에 남는다), 1단계는 닫기·"다음에 할까요?" 확인.
    // 웹은 브라우저 뒤로 가기를 전과 같이 둔다.
    return PopScope(
      canPop: kIsWeb,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onPrevStep();
      },
      child: _buildSetupScaffold(context),
    );
  }

  Widget _buildSetupScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // 1. 상단 내비게이션 바 & 4단계 세그먼트 진행바
            _buildTopNavBar(),

            // 2. 스크롤 가능한 본문 영역 (단계별 컨텐츠)
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: _buildCurrentStepView(),
              ),
            ),

            // 3. 하단 고정 액션 버튼 (Full-width Pill Button)
            _buildBottomCta(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopNavBar() {
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 20, top: 8, bottom: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: OomuTokens.border)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                color: textTitle,
                onPressed: _onPrevStep,
              ),
              Text(
                widget.isEditing ? '프로필 수정' : '$_currentStep / 4',
                style: const TextStyle(
                  fontSize: OomuTokens.fs14,
                  fontWeight: FontWeight.w700,
                  color: textCaption,
                ),
              ),
              if (!widget.isEditing)
                TextButton(
                  onPressed: _showExitConfirmation,
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    '나중에 하기',
                    style: TextStyle(
                      fontSize: OomuTokens.fs13,
                      fontWeight: FontWeight.w600,
                      color: textCaption,
                    ),
                  ),
                )
              else
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  color: textTitle,
                  onPressed: () => Navigator.pop(context),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // 세그먼트 진행바 (인스타그램/틴더 표준)
          Row(
            children: List.generate(4, (index) {
              final isFilled = index < _currentStep;
              return Expanded(
                child: Container(
                  height: 3.5,
                  margin: EdgeInsets.only(right: index < 3 ? 6 : 0),
                  decoration: BoxDecoration(
                    color: isFilled ? primaryColor : OomuTokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(OomuTokens.r2),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentStepView() {
    switch (_currentStep) {
      case 1:
        return _buildStep1Photos();
      case 2:
        return _buildStep2BasicInfo();
      case 3:
        return _buildStep3Location();
      case 4:
        return _buildStep4Lifestyle();
      default:
        return _buildStep1Photos();
    }
  }

  // --- STEP 1: 사진 등록 (실제 1위 앱 표준 그리드) ---
  Widget _buildStep1Photos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '프로필 사진을 등록해 주세요',
          style: TextStyle(
              fontSize: OomuTokens.fs22,
              fontWeight: FontWeight.w700,
              color: textTitle,
              height: 1.35,
              letterSpacing: -0.4),
        ),
        const SizedBox(height: 8),
        const Text(
          '얼굴이 잘 나온 정면 사진을 포함해 3~4장을 등록해 주세요',
          style: TextStyle(
              fontSize: OomuTokens.fs14,
              fontWeight: FontWeight.w500,
              color: textCaption,
              height: 1.5,
              letterSpacing: -0.3),
        ),
        const SizedBox(height: 24),

        // 4-슬롯 그리드 레이아웃 (1번 대표 슬롯 2x2, 서브 3개 1x1)
        SizedBox(
          height: 340,
          child: Row(
            children: [
              // 1번 대표 사진 슬롯 (대형 정면 가이드 슬롯)
              Expanded(
                flex: 2,
                child: _buildPhotoSlot(
                  index: 0,
                  isMain: true,
                ),
              ),
              const SizedBox(width: 10),
              // 2, 3, 4번 서브 사진 슬롯들 (세로 배치)
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    Expanded(child: _buildPhotoSlot(index: 1)),
                    const SizedBox(height: 10),
                    Expanded(child: _buildPhotoSlot(index: 2)),
                    const SizedBox(height: 10),
                    Expanded(child: _buildPhotoSlot(index: 3)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 미니멀 하단 안내 (조잡한 노란 박스 제거)
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, size: 15, color: textCaption),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                '이목구비가 뚜렷하지 않거나 타인의 사진은 승인이 반려될 수 있어요.',
                style: TextStyle(
                    fontSize: OomuTokens.fs12, color: textCaption, height: 1.4),
              ),
            ),
          ],
        ),

        if (_isUploadingPhoto) ...[
          const SizedBox(height: 16),
          const Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: primaryColor)),
                SizedBox(width: 8),
                Text('사진을 올리는 중이에요…',
                    style: TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: primaryColor,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPhotoSlot({required int index, bool isMain = false}) {
    final hasPhoto = index < _photoUrls.length;
    final photoUrl = hasPhoto ? _photoUrls[index] : '';

    return GestureDetector(
      onTap: () => _pickAndUploadPhoto(index),
      child: Container(
        decoration: BoxDecoration(
          color: hasPhoto
              ? Colors.black87
              : (isMain ? OomuTokens.surface : surfaceSub),
          borderRadius: BorderRadius.circular(OomuTokens.r16),
          border: Border.all(
            color: hasPhoto ? Colors.transparent : OomuTokens.border,
            width: 1.5,
          ),
          image: hasPhoto
              ? DecorationImage(
                  image: appImg(photoUrl),
                  fit: BoxFit.cover,
                )
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (!hasPhoto)
              if (isMain)
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                          color: OomuTokens.surfaceMuted,
                          shape: BoxShape.circle),
                      child: const Icon(Icons.person,
                          size: 36, color: OomuTokens.textMuted),
                    ),
                    const SizedBox(height: 12),
                    const Text('정면 얼굴 사진 추가',
                        style: TextStyle(
                            fontSize: OomuTokens.fs14,
                            fontWeight: FontWeight.bold,
                            color: textTitle)),
                    const SizedBox(height: 4),
                    const Text('이목구비가 뚜렷한 정면 권장',
                        style: TextStyle(
                            fontSize: OomuTokens.fs11, color: textCaption)),
                  ],
                )
              else
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.add,
                          size: 18, color: OomuTokens.textMuted),
                    ),
                    const SizedBox(height: 4),
                    const Text('추가',
                        style: TextStyle(
                            fontSize: OomuTokens.fs11,
                            fontWeight: FontWeight.w600,
                            color: textCaption)),
                  ],
                ),

            // 대표 사진 뱃지
            if (isMain)
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: hasPhoto ? primaryColor : textTitle,
                    borderRadius: BorderRadius.circular(OomuTokens.r6),
                    boxShadow: hasPhoto
                        ? [
                            BoxShadow(
                                color: primaryColor.withValues(alpha: 0.4),
                                blurRadius: 6)
                          ]
                        : null,
                  ),
                  child: const Text('대표 사진',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: OomuTokens.fs11,
                          fontWeight: FontWeight.w700)),
                ),
              ),

            // 삭제 버튼
            if (hasPhoto)
              Positioned(
                top: 8,
                right: 8,
                child: GestureDetector(
                  onTap: () => _removePhoto(index),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                        color: Colors.black54, shape: BoxShape.circle),
                    child:
                        const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // --- STEP 2: 기본 인적사항 & SMS 본인인증 ---
  Widget _buildStep2BasicInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '기본 정보를 입력해 주세요',
          style: TextStyle(
              fontSize: OomuTokens.fs22,
              fontWeight: FontWeight.w700,
              color: textTitle,
              height: 1.35,
              letterSpacing: -0.4),
        ),
        const SizedBox(height: 8),
        const Text(
          '안전한 동네 커뮤니티를 위해 1인 1계정 휴대폰 본인확인이 필요합니다 (중복 가입 방지)',
          style: TextStyle(
              fontSize: OomuTokens.fs14,
              fontWeight: FontWeight.w500,
              color: textCaption,
              height: 1.5,
              letterSpacing: -0.3),
        ),
        const SizedBox(height: 24),

        // 1. 활동 닉네임 + 중복확인
        _buildSectionLabel('활동 닉네임'),
        _buildInputField(
            controller: _nicknameController, hintText: '모임에서 사용할 닉네임'),
        const SizedBox(height: 24),

        // 2. 성별 선택
        _buildSectionLabel(ProfileOptions.genderLabel),
        Row(
          children: [
            Expanded(
              child: _buildGenderCard(
                label: '여성',
                gender: '여성',
                isSelected: _selectedGender == '여성',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildGenderCard(
                label: '남성',
                gender: '남성',
                isSelected: _selectedGender == '남성',
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // 3. 생년월일 — 키보드로 'YYYY.MM.DD' 를 치던 입력을 년·월·일 휠로 바꿈(#84)
        _buildSectionLabel('생년월일 (만 19세 이상)'),
        _buildBirthDateField(),
        const SizedBox(height: 24),

        _buildSectionLabel('휴대폰 번호 인증 (1인 1계정 중복 방지)'),
        PhoneVerificationField(
          controller: _phoneController,
          onVerified: (value) {
            if (mounted) setState(() => _isPhoneVerified = value);
          },
        ),
      ],
    );
  }

  // --- STEP 3: 활동 동네 설정 (다음 API) ---
  Widget _buildStep3Location() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '활동 동네를 설정해 주세요',
          style: TextStyle(
              fontSize: OomuTokens.fs22,
              fontWeight: FontWeight.w700,
              color: textTitle,
              height: 1.35,
              letterSpacing: -0.4),
        ),
        const SizedBox(height: 8),
        const Text(
          '내 주변 동네 모임과 친구를 추천해 드려요',
          style: TextStyle(
              fontSize: OomuTokens.fs14,
              fontWeight: FontWeight.w500,
              color: textCaption,
              height: 1.5,
              letterSpacing: -0.3),
        ),
        const SizedBox(height: 24),

        // 다음 주소 검색 버튼 & 선택된 주소
        _buildSectionLabel('활동 지역 (다음 주소 검색)'),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.r14),
                ),
                child: Text(
                  _selectedAddress.isNotEmpty
                      ? _selectedAddress
                      : '주소 검색을 눌러주세요',
                  style: const TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: FontWeight.w600,
                      color: textTitle),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OomuTokens.r14)),
                  elevation: 0,
                ),
                onPressed: _openDaumAddressSearch,
                child: const Text('주소 검색',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: OomuTokens.fs14)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 인증 완료 동네 카드
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: OomuTokens.background,
            borderRadius: BorderRadius.circular(OomuTokens.r14),
            border: Border.all(color: borderLight),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(OomuTokens.r12),
                ),
                child: const Icon(Icons.location_on,
                    color: primaryColor, size: 20),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_selectedDong,
                      style: const TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: FontWeight.w700,
                          color: textTitle)),
                  const SizedBox(height: 2),
                  const Text('내 위치 기반 동네 인증 완료',
                      style: TextStyle(
                          fontSize: OomuTokens.fs12, color: textCaption)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // 상세 주소 (동, 호수) - 선택 입력사항
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionLabel('상세 주소 (동, 호수)'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: OomuTokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(OomuTokens.r4)),
              child: const Text('선택 사항',
                  style: TextStyle(
                      fontSize: OomuTokens.fs11,
                      fontWeight: FontWeight.w600,
                      color: textCaption)),
            ),
          ],
        ),
        _buildInputField(
          controller: _detailAddressController,
          hintText: '예: 102동 405호 (선택 입력)',
        ),
        const SizedBox(height: 12),

        // 프라이버시 안심 보호 안내 박스
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: OomuTokens.surfaceMuted,
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            border: Border.all(color: OomuTokens.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline, size: 16, color: OomuTokens.coral),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '동·호수 등 상세 주소는 엄격하게 암호화 보관되며 타 회원에게 절대 공개되지 않아요. 이웃들에게는 "$_selectedDong" 단위까지만 안전하게 표시됩니다.',
                  style: const TextStyle(
                      fontSize: OomuTokens.fs12, color: textBody, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- STEP 4: 취향 태그, 직업, MBTI, 자기소개 ---
  Widget _buildStep4Lifestyle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '취향과 관심사를 선택해 주세요',
          style: TextStyle(
              fontSize: OomuTokens.fs22,
              fontWeight: FontWeight.w700,
              color: textTitle,
              height: 1.35,
              letterSpacing: -0.4),
        ),
        const SizedBox(height: 8),
        const Text(
          '비슷한 취향을 가진 동네 친구와 대화할 수 있어요',
          style: TextStyle(
              fontSize: OomuTokens.fs14,
              fontWeight: FontWeight.w500,
              color: textCaption,
              height: 1.5,
              letterSpacing: -0.3),
        ),
        const SizedBox(height: 24),

        // 1. 직무/직업
        _buildSectionLabel(ProfileOptions.jobLabel),
        _buildInputField(
          controller: _jobController,
          hintText: '예: IT 서비스 기획자, 디자이너, 프리랜서 등',
        ),
        const SizedBox(height: 22),

        // 2. MBTI 성격 유형
        _buildSectionLabel(ProfileOptions.mbtiLabel),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _mbtiList.map((mbti) {
            final isSel = _selectedMbti == mbti;
            return GestureDetector(
              onTap: () => setState(() => _selectedMbti = mbti),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? primaryLight : surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  border: Border.all(
                      color: isSel ? primaryColor : Colors.transparent,
                      width: 1.5),
                ),
                child: Text(
                  mbti,
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                    color: isSel ? primaryColor : textBody,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        // 3. 취미 & 관심사 태그 (최대 5개)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionLabel(ProfileOptions.hobbiesLabel),
            Text('최대 5개 선택 (${_selectedHobbies.length}/5)',
                style: const TextStyle(
                    fontSize: OomuTokens.fs12,
                    fontWeight: FontWeight.bold,
                    color: primaryColor)),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _hobbiesList.map((hobby) {
            final isSel = _selectedHobbies.contains(hobby);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSel) {
                    _selectedHobbies.remove(hobby);
                  } else {
                    if (_selectedHobbies.length < 5) {
                      _selectedHobbies.add(hobby);
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('취미는 최대 5개까지만 선택할 수 있어요.')),
                      );
                    }
                  }
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? primaryLight : surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  border: Border.all(
                      color: isSel ? primaryColor : Colors.transparent,
                      width: 1.5),
                ),
                child: Text(
                  hobby,
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                    color: isSel ? primaryColor : textBody,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        // 4. 한줄 자기소개
        _buildSectionLabel('한줄 자기소개'),
        TextField(
          controller: _bioController,
          maxLines: 3,
          style: const TextStyle(
              fontSize: OomuTokens.fs14, color: textTitle, height: 1.5),
          decoration: InputDecoration(
            hintText: '어떤 동네 친구를 만나고 싶으신가요? 편하게 적어주세요',
            hintStyle:
                const TextStyle(color: textCaption, fontSize: OomuTokens.fs14),
            filled: true,
            fillColor: surfaceSub,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r14),
                borderSide: const BorderSide(color: primaryColor, width: 1.5)),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
        const SizedBox(height: 22),

        // 5. 음주 성향
        _buildSectionLabel(ProfileOptions.drinkingLabel),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _drinkingList.map((drink) {
            final isSel = _selectedDrinking.contains(drink);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSel) {
                    _selectedDrinking.remove(drink);
                  } else {
                    _selectedDrinking.add(drink);
                  }
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? primaryLight : surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  border: Border.all(
                      color: isSel ? primaryColor : Colors.transparent,
                      width: 1.5),
                ),
                child: Text(
                  drink,
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                    color: isSel ? primaryColor : textBody,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        // 6. 흡연 여부
        _buildSectionLabel(ProfileOptions.smokingLabel),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _smokingList.map((smoke) {
            final isSel = _selectedSmoking == smoke;
            return GestureDetector(
              onTap: () =>
                  setState(() => _selectedSmoking = isSel ? '' : smoke),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? primaryLight : surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  border: Border.all(
                      color: isSel ? primaryColor : Colors.transparent,
                      width: 1.5),
                ),
                child: Text(
                  smoke,
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                    color: isSel ? primaryColor : textBody,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        // 7. 반려동물
        _buildSectionLabel(ProfileOptions.petLabel),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _petList.map((pet) {
            final isSel = _selectedPet == pet;
            return GestureDetector(
              onTap: () => setState(() => _selectedPet = isSel ? '' : pet),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? primaryLight : surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  border: Border.all(
                      color: isSel ? primaryColor : Colors.transparent,
                      width: 1.5),
                ),
                child: Text(
                  pet,
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                    color: isSel ? primaryColor : textBody,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        // 8. 성격 및 매력 태그
        _buildSectionLabel(ProfileOptions.personalityLabel),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _personalitiesList.map((p) {
            final isSel = _selectedPersonalities.contains(p);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSel) {
                    _selectedPersonalities.remove(p);
                  } else {
                    _selectedPersonalities.add(p);
                  }
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? primaryLight : surfaceSub,
                  borderRadius: BorderRadius.circular(OomuTokens.rPill),
                  border: Border.all(
                      color: isSel ? primaryColor : Colors.transparent,
                      width: 1.5),
                ),
                child: Text(
                  p,
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                    color: isSel ? primaryColor : textBody,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // --- 하단 고정 CTA 버튼 ---
  Widget _buildBottomCta() {
    return Container(
      padding: const EdgeInsets.only(left: 24, right: 24, top: 14, bottom: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: OomuTokens.border)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r16)),
          ),
          onPressed: _isLoading ? null : _onNextStep,
          child: _isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5))
              : Text(
                  _currentStep == 4
                      ? (widget.isEditing ? '수정 완료' : 'OOMU 시작하기')
                      : '다음으로',
                  style: const TextStyle(
                      fontSize: OomuTokens.fs16, fontWeight: FontWeight.bold),
                ),
        ),
      ),
    );
  }

  // --- 공통 위젯 헬퍼 ---
  Widget _buildSectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
            fontSize: OomuTokens.fs14,
            fontWeight: FontWeight.w700,
            color: textTitle),
      ),
    );
  }

  Future<void> _pickBirthDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showBirthDateSheet(context,
        initial: BirthDate.tryParse(_birthDateController.text));
    if (!mounted || picked == null) return;
    setState(() => _birthDateController.text = BirthDate.format(picked));
  }

  /// 생년월일 칸: 누르면 년·월·일 휠이 올라온다(직접 타자 입력 없음). 저장 값은 예전과 같은 'YYYY.MM.DD'.
  Widget _buildBirthDateField() {
    return AnimatedBuilder(
      animation: _birthDateController,
      builder: (context, _) {
        final today = DateTime.now();
        final birth = BirthDate.tryParse(_birthDateController.text);
        final adult = birth != null && BirthDate.isAdult(birth, today);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              label: '생년월일 선택',
              child: Material(
                color: surfaceSub,
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(OomuTokens.r12),
                  onTap: _pickBirthDate,
                  child: Container(
                    height: 52,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      birth != null
                          ? BirthDate.format(birth)
                          : '생년월일을 선택해 주세요',
                      style: TextStyle(
                          fontSize: OomuTokens.fs16,
                          fontWeight:
                              birth != null ? FontWeight.w600 : FontWeight.w400,
                          color: birth != null ? textTitle : textCaption),
                    ),
                  ),
                ),
              ),
            ),
            if (birth != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  BirthDate.hint(birth, today),
                  style: TextStyle(
                      fontSize: OomuTokens.fs13,
                      color: adult ? OomuTokens.verified : OomuTokens.error),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hintText,
  }) {
    return TextField(
      controller: controller,
      style: const TextStyle(
          fontSize: OomuTokens.fs15,
          fontWeight: FontWeight.w600,
          color: textTitle),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(
            color: textCaption,
            fontWeight: FontWeight.normal,
            fontSize: OomuTokens.fs14),
        filled: true,
        fillColor: surfaceSub,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r14),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r14),
            borderSide: const BorderSide(color: primaryColor, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  Widget _buildGenderCard({
    required String label,
    required String gender,
    required bool isSelected,
  }) {
    return GestureDetector(
      onTap: () => setState(() => _selectedGender = gender),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: isSelected ? primaryLight : Colors.white,
          borderRadius: BorderRadius.circular(OomuTokens.r14),
          border: Border.all(
            color: isSelected ? primaryColor : borderLight,
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: OomuTokens.fs15,
            fontWeight: FontWeight.bold,
            color: isSelected ? primaryColor : textTitle,
          ),
        ),
      ),
    );
  }
}
