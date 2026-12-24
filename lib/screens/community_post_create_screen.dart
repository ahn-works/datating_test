import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';

import '../ui/oomu_tokens.dart';
import '../ui/oomu_button.dart';
import '../utils/app_image.dart';
import '../utils/global_data.dart';
import '../utils/community_post_edit.dart';
import '../services/r2_storage_service.dart';

class CommunityPostCreateScreen extends StatefulWidget {
  final String currentLocation;
  final Map<String, dynamic>? initialPost;

  const CommunityPostCreateScreen({
    super.key,
    this.currentLocation = '여수 화장동',
    this.initialPost,
  });

  @override
  State<CommunityPostCreateScreen> createState() =>
      _CommunityPostCreateScreenState();
}

class _CommunityPostCreateScreenState extends State<CommunityPostCreateScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();

  String _selectedCategory = '일상·수다';
  String _selectedTag = '동네토크';
  String? _selectedPhoto;
  // 이 화면에서 올린 사진들과 수정 전 원래 사진. 나갈 때 안 쓰게 된 사진을 R2에서 지운다(체크리스트 55번).
  final Set<String> _uploadedThisScreen = <String>{};
  String? _originalPhoto;
  bool _postSaved = false;

  @override
  void initState() {
    super.initState();
    final init = widget.initialPost;
    if (init != null) {
      _titleController.text = (init['title'] ?? '').toString();
      _contentController.text = (init['content'] ?? '').toString();
      final rawTag = (init['tag'] ?? '').toString().trim();
      if (rawTag.isNotEmpty) _selectedTag = rawTag;
      final rawPhoto = (init['image'] ?? '').toString().trim();
      if (rawPhoto.isNotEmpty) _selectedPhoto = rawPhoto;
      if (rawPhoto.isNotEmpty) _originalPhoto = rawPhoto;
    }
  }

  final List<String> _categories = [
    '일상·수다',
    '공연·핫플',
    '맛집·카페',
    '동네질문',
  ];

  final List<String> _tags = [
    '동네토크',
    '스위니토드',
    '두바이쫀득쿠키',
    'TXT월드투어',
    '성수팝업웨이팅',
    '을지로혼술바',
    '마라탕릴레이',
  ];

  String get _effectiveLocation {
    final loc = globalData.userLocation.value.trim();
    if (loc.isNotEmpty) return loc;
    final wLoc = widget.currentLocation.trim();
    if (wLoc.isNotEmpty) return wLoc;
    return '우리 동네';
  }

  bool _submitting = false;
  bool _isUploadingPhoto = false;

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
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
          category: R2UploadCategory.meetupCover,
        );
      } catch (e) {
        // 사진 형식·크기 문제는 진짜 이유를 그대로 보여 준다(체크리스트 43번)
        if (e is R2InvalidFileTypeException || e is R2FileSizeExceededException) rethrow;
        debugPrint('[R2 Storage] Community post photo upload error: $e');
        uploadedUrl = '';
      }

      final String finalPhotoUrl;
      if (uploadedUrl.isNotEmpty && !uploadedUrl.startsWith('blob:')) {
        finalPhotoUrl = uploadedUrl;
        _uploadedThisScreen.add(uploadedUrl);
      } else {
        // R2 업로드 실패/미설정 시에도 사용자가 올린 실제 사진이 기본 프리셋 사진으로 바뀌지 않도록 Data URL로 100% 보존
        finalPhotoUrl = R2StorageService.toDataUrl(bytes, file.name);
      }

      if (mounted) {
        setState(() {
          _selectedPhoto = finalPhotoUrl;
          _isUploadingPhoto = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('사진을 첨부했어요.')),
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

  @override
  void dispose() {
    // 저장했으면 최종 사진만 남기고, 이 화면에서 올렸다가 바꾸거나 뺀 사진과(수정 때) 바뀐 원래 사진을 지운다.
    // 저장 없이 나가면 이 화면에서 올린 사진을 모두 지운다. 원래 사진은 글에 그대로 있으므로 둔다.
    final keep = _postSaved ? (_selectedPhoto ?? '') : '';
    for (final url in _uploadedThisScreen) {
      if (url != keep) unawaited(r2Storage.deleteOwnPhoto(url));
    }
    final original = _originalPhoto ?? '';
    if (_postSaved && original.isNotEmpty && original != keep) {
      unawaited(r2Storage.deleteOwnPhoto(original));
    }
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final content = _contentController.text.trim();
    if (content.isEmpty) return;
    if (Firebase.apps.isEmpty ||
        (FirebaseAuth.instance.currentUser == null &&
            globalData.activeUserId.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('로그인 후 글을 등록할 수 있어요. 입력한 내용은 유지돼요.')),
      );
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ??
        (globalData.activeUserId.isNotEmpty
            ? globalData.activeUserId
            : 'user_${DateTime.now().millisecondsSinceEpoch}');
    final generation = globalData.sessionGeneration;
    final titleInput = _titleController.text.trim();
    final title = titleInput.isEmpty
        ? content.split('\n').first.characters.take(40).toString()
        : titleInput;
    final editId = (widget.initialPost?['id'] ?? '').toString().trim();
    if (editId.isNotEmpty) {
      setState(() => _submitting = true);
      try {
        // #93: 바꾼 필드만 보낸다(옛 좋아요·댓글 수를 되쓰지 않게).
        final changes = buildPostEditFields(
          title: title,
          content: content,
          tag: _selectedTag,
          image: _selectedPhoto,
          updatedAt: FieldValue.serverTimestamp(),
        );
        await FirebaseFirestore.instance
            .collection('community_posts')
            .doc(editId)
            .set(changes, SetOptions(merge: true));
        _postSaved = true;
        if (!mounted || generation != globalData.sessionGeneration) return;
        // 상세 화면이 원래 글에 합칠 수 있게 id 와 바뀐 값만 돌려준다.
        Navigator.pop(context, <String, dynamic>{'id': editId, ...changes});
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('글을 수정하지 못했어요. 입력한 내용을 유지했으니 다시 시도해 주세요.')),
          );
        }
      } finally {
        if (mounted) setState(() => _submitting = false);
      }
      return;
    }
    final ref = FirebaseFirestore.instance.collection('community_posts').doc();
    final post = <String, dynamic>{
      'id': ref.id,
      'authorId': uid,
      'title': title,
      'content': content,
      'category': _selectedCategory == '공연·핫플'
          ? '공연/전시'
          : _selectedCategory == '맛집·카페'
              ? '맛집/카페'
              : _selectedCategory == '동네질문'
                  ? '질문/추천'
                  : '동네 토크',
      'tag': _selectedTag,
      'author': globalData.userNickname.value.isEmpty
          ? '이웃'
          : globalData.userNickname.value,
      'authorAvatar': globalData.userAvatar.value,
      'location': _effectiveLocation,
      if (globalData.temperature.value > 0)
        'manner': globalData.temperature.value,
      'likes': 0,
      'likedUserIds': <String>[],
      'comments': 0,
      'image': _selectedPhoto,
      'createdAt': FieldValue.serverTimestamp(),
    };
    setState(() => _submitting = true);
    try {
      await ref.set(post);
      _postSaved = true;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'myPostsCount': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted || generation != globalData.sessionGeneration) {
        return;
      }
      Navigator.pop(context, {...post, 'time': '방금 전'});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('글을 저장하지 못했어요. 입력한 내용을 유지했으니 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canSubmit =
        !_submitting && _contentController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        // 글자 크게(1.5배)에서 '취/소'로 줄바꿈되던 문제: 왼쪽 칸을 넓히고 한 줄로
        leadingWidth: 72,
        leading: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            '취소',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: OomuTokens.textSecondary,
              fontSize: OomuTokens.fs14,
              fontWeight: OomuTokens.w600,
            ),
          ),
        ),
        title: Text(
          // 수정 모드면 '글 수정'(체크리스트 #65)
          widget.initialPost != null ? '글 수정' : '동네 커뮤니티 글쓰기',
          style: const TextStyle(
            color: OomuTokens.textPrimary,
            fontSize: OomuTokens.fs16,
            fontWeight: OomuTokens.w700,
          ),
        ),
        centerTitle: true,
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: EdgeInsets.fromLTRB(
            OomuTokens.s20,
            OomuTokens.s8,
            OomuTokens.s20,
            MediaQuery.of(context).viewInsets.bottom + OomuTokens.s12,
          ),
          decoration: const BoxDecoration(
            color: OomuTokens.surface,
            border: Border(
              top: BorderSide(color: OomuTokens.border),
            ),
          ),
          child: OomuButton(
            label: _submitting
                ? '저장 중'
                : (widget.initialPost != null ? '저장' : '등록'),
            isLoading: _submitting,
            onPressed: canSubmit
                ? () {
                    HapticFeedback.mediumImpact();
                    _submit();
                  }
                : null,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: OomuTokens.s20,
          vertical: OomuTokens.s16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Category selector (한 줄 수평 4분할 레이아웃 - 아이콘/이모지 배제, 전문성 있는 웜 미니멀 칩)
            const Text(
              '카테고리 선택',
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                fontWeight: OomuTokens.w700,
                color: OomuTokens.textSecondary,
              ),
            ),
            const SizedBox(height: OomuTokens.s8),
            Row(
              children: [
                Expanded(child: _buildCategoryItem(_categories[0])),
                const SizedBox(width: 6),
                Expanded(child: _buildCategoryItem(_categories[1])),
                const SizedBox(width: 6),
                Expanded(child: _buildCategoryItem(_categories[2])),
                const SizedBox(width: 6),
                Expanded(child: _buildCategoryItem(_categories[3])),
              ],
            ),

            const SizedBox(height: OomuTokens.s20),

            // Tag selector chips (Wrap 배치로 화면 밖 넘침 원천 차단)
            const Text(
              '트렌드 태그 선택',
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                fontWeight: OomuTokens.w700,
                color: OomuTokens.textSecondary,
              ),
            ),
            const SizedBox(height: OomuTokens.s8),
            Wrap(
              spacing: OomuTokens.s8,
              runSpacing: OomuTokens.s8,
              children: _tags.map((t) {
                final isSelected = _selectedTag == t;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedTag = t);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OomuTokens.s12,
                      vertical: OomuTokens.s8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? OomuTokens.coral
                          : OomuTokens.surfaceMuted,
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                    ),
                    child: Text(
                      '#$t',
                      style: TextStyle(
                        fontSize: OomuTokens.fs12,
                        fontWeight:
                            isSelected ? OomuTokens.w700 : OomuTokens.w600,
                        color: isSelected
                            ? OomuTokens.surface
                            : OomuTokens.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: OomuTokens.s16),
            const Divider(color: OomuTokens.border, height: 1),
            const SizedBox(height: OomuTokens.s12),

            // Title Input
            TextField(
              controller: _titleController,
              style: const TextStyle(
                fontSize: OomuTokens.fs16,
                fontWeight: OomuTokens.w700,
                color: OomuTokens.textPrimary,
              ),
              decoration: const InputDecoration(
                hintText: '제목을 입력하세요 (선택)',
                hintStyle: TextStyle(
                  color: OomuTokens.textMuted,
                  fontSize: OomuTokens.fs16,
                  fontWeight: OomuTokens.w600,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),

            const SizedBox(height: OomuTokens.s8),
            const Divider(color: OomuTokens.border, height: 1),
            const SizedBox(height: OomuTokens.s8),

            // Content Input
            TextField(
              controller: _contentController,
              maxLines: 8,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                fontSize: OomuTokens.fs14,
                color: OomuTokens.textPrimary,
                height: 1.5,
              ),
              decoration: InputDecoration(
                hintText:
                    '$_effectiveLocation 이웃들과 나누고 싶은 공연 후기, 맛집 추천, 동네 질문 등을 자유롭게 적어보세요 :)',
                hintStyle: const TextStyle(
                  color: OomuTokens.textMuted,
                  fontSize: OomuTokens.fs14,
                  height: 1.45,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),

            const SizedBox(height: OomuTokens.s16),

            // Photo Attachment Section
            const Text(
              '사진 첨부 (선택)',
              style: TextStyle(
                fontSize: OomuTokens.fs12,
                fontWeight: OomuTokens.w700,
                color: OomuTokens.textSecondary,
              ),
            ),
            const SizedBox(height: OomuTokens.s8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      setState(() => _selectedPhoto = null);
                    },
                    child: Container(
                      width: 68,
                      height: 68,
                      margin: const EdgeInsets.only(right: OomuTokens.s8),
                      decoration: BoxDecoration(
                        color: _selectedPhoto == null
                            ? OomuTokens.surfaceMuted
                            : OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(
                          color: _selectedPhoto == null
                              ? OomuTokens.coral
                              : OomuTokens.border,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.not_interested_rounded,
                            size: 20,
                            color: _selectedPhoto == null
                                ? OomuTokens.coral
                                : OomuTokens.textSecondary,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '사진 없음',
                            style: TextStyle(
                              fontSize: OomuTokens.fs11,
                              fontWeight: OomuTokens.w700,
                              color: _selectedPhoto == null
                                  ? OomuTokens.coral
                                  : OomuTokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Cloudflare R2 직접 사진 촬영/갤러리 선택 타일
                  GestureDetector(
                    onTap: _isUploadingPhoto
                        ? null
                        : () => _pickAndUploadPhoto(ImageSource.gallery),
                    child: Container(
                      width: 68,
                      height: 68,
                      margin: const EdgeInsets.only(right: OomuTokens.s8),
                      decoration: BoxDecoration(
                        color: OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(
                          color: _selectedPhoto != null
                              ? OomuTokens.coral
                              : OomuTokens.border,
                        ),
                      ),
                      child: _isUploadingPhoto
                          ? const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: OomuTokens.coral,
                                ),
                              ),
                            )
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.photo_library_outlined,
                                  size: 22,
                                  color: OomuTokens.coral,
                                ),
                                SizedBox(height: 2),
                                Text(
                                  '갤러리',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs11,
                                    fontWeight: OomuTokens.w700,
                                    color: OomuTokens.coral,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  // 카메라 촬영 타일
                  GestureDetector(
                    onTap: _isUploadingPhoto
                        ? null
                        : () => _pickAndUploadPhoto(ImageSource.camera),
                    child: Container(
                      width: 68,
                      height: 68,
                      margin: const EdgeInsets.only(right: OomuTokens.s8),
                      decoration: BoxDecoration(
                        color: OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.camera_alt_outlined,
                            size: 22,
                            color: OomuTokens.textSecondary,
                          ),
                          SizedBox(height: 2),
                          Text(
                            '카메라',
                            style: TextStyle(
                              fontSize: OomuTokens.fs11,
                              fontWeight: OomuTokens.w700,
                              color: OomuTokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // 업로드된 실사진 미리보기 타일
                  if (_selectedPhoto != null && _selectedPhoto!.isNotEmpty)
                    Container(
                      width: 68,
                      height: 68,
                      margin: const EdgeInsets.only(right: OomuTokens.s8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(
                          color: OomuTokens.coral,
                          width: 2,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(OomuTokens.r12 - 2),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image(
                              image: appImg(_selectedPhoto!),
                              fit: BoxFit.cover,
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedPhoto = null),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.close,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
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

  Widget _buildCategoryItem(String cat) {
    final isSelected = _selectedCategory == cat;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedCategory = cat);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(
          horizontal: 4,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: isSelected ? OomuTokens.coral : OomuTokens.surfaceMuted,
          borderRadius: BorderRadius.circular(OomuTokens.r12),
          border: Border.all(
            color: isSelected ? OomuTokens.coral : OomuTokens.border,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: OomuTokens.coral.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Text(
            cat,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: OomuTokens.fs13,
              fontWeight: isSelected ? OomuTokens.w700 : OomuTokens.w600,
              color: isSelected ? Colors.white : OomuTokens.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ),
    );
  }
}
