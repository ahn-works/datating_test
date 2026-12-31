import '../ui/oomu_tokens.dart';
import '../ui/oomu_sheet.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/foundation.dart' as foundation;
import 'package:flutter/material.dart';
import '../utils/profile_check.dart';
import '../services/auth_service.dart';
import '../services/solapi_sms_service.dart';
import '../utils/global_data.dart';
import '../utils/login_options.dart';
import '../utils/naver_app_login.dart';
import '../utils/web_redirect_helper.dart';
import '../widgets/balanced_text.dart';
import '../widgets/bouncy_tap.dart';
import '../widgets/oomu_intro_illustrations.dart';
import '../widgets/profile_check_failed.dart';
import 'profile_setup_screen.dart';
import 'oomu_home_screen.dart';

/// OOMU 앱 스플래시 · 인트로 온보딩 · 로그인 · 회원가입 · 이메일 찾기 화면
/// 'store_assets/OOMU 앱 UI 디자인.html'을 토대로 실제 동네 모임(러닝, 공연·전시, 핫플, 채팅)
/// 애니메이션 쇼케이스와 인증 플로우를 1:1 구현합니다.
class LoginScreen extends StatefulWidget {
  final int initialStage; // 0: 스플래시, 1: 인트로, 2: 로그인, 3: 회원가입, 4: 이메일 찾기

  /// true 면 로그인 성공 뒤 홈으로 가지 않고 이 화면만 닫아 직전 화면으로 돌아간다(#33).
  final bool popOnSuccess;

  const LoginScreen({
    super.key,
    this.initialStage = 2,
    this.popOnSuccess = false,
    @foundation.visibleForTesting this.debugProfileCheck,
  });

  /// 시험에서 프로필 확인 결과를 흉내 내기 위한 훅. 앱에서는 쓰지 않는다.
  final Future<ProfileCheck> Function(String uid)? debugProfileCheck;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  // OOMU 단일 디자인 테마 컬러 (docs/OOMU_DESIGN_SYSTEM.md 및 OomuTokens 준수)
  static const Color colorBg = OomuTokens.background;
  static const Color colorAppBg = OomuTokens.background;
  static const Color colorSplashDark = OomuTokens.textPrimary;
  static const Color colorText = OomuTokens.textPrimary;
  static const Color colorTextMuted = OomuTokens.textSecondary;
  static const Color colorTextFaint = OomuTokens.textMuted;
  static const Color colorPrimary = OomuTokens.coral;
  static const Color colorPrimarySoft = OomuTokens.surfaceMuted;
  static const Color colorTeal = OomuTokens.coral;

  late int _currentStage; // 0: 스플래시, 1: 인트로, 2: 로그인, 3: 회원가입, 4: 이메일 찾기
  Timer? _splashTimer;

  // 온보딩 슬라이드 제어
  final PageController _pageController = PageController();

  bool _isLoading = false;
  bool _hasProcessedOAuthCode = false;

  // 로그인은 됐는데 내 프로필을 읽지 못했다 → 다시 시도 화면(#265)
  bool _profileCheckFailed = false;
  bool _checkingProfile = false;

  // 안드로이드 앱에서 네이버 로그인을 마치고 oomu://naver/callback 으로 돌아오는 길(#175)
  late final NaverAppLoginFlow _naverApp = NaverAppLoginFlow(
    exchange: (code, state) async {
      _showLoading('네이버 공식 인증 정보 확인 중...');
      await authService.handleNaverOAuthCode(code, state);
    },
  );
  StreamSubscription<Uri>? _appLinkSub;
  bool get _isAndroidApp =>
      !kIsWeb &&
      foundation.defaultTargetPlatform == foundation.TargetPlatform.android;

  // 스플래시 진입 및 프로그레스 바 컨트롤러
  late AnimationController _splashAnimController;

  // 로그인 폼 컨트롤러
  final TextEditingController _loginEmailCtrl = TextEditingController();
  final TextEditingController _loginPwCtrl = TextEditingController();
  bool _obscureLoginPw = true;

  // 회원가입 폼 컨트롤러
  final TextEditingController _suEmailCtrl = TextEditingController();
  final TextEditingController _suPwCtrl = TextEditingController();
  final TextEditingController _suPwConfirmCtrl = TextEditingController();
  final TextEditingController _suNickCtrl = TextEditingController();
  final TextEditingController _suPhoneCtrl = TextEditingController();
  final TextEditingController _suPhoneCodeCtrl = TextEditingController();
  bool _suPhoneCodeSent = false;
  bool _suPhoneVerified = false;
  bool _obscureSuPw = true;
  bool _agreeTerms = false;
  bool _agreePrivacy = false;
  bool _agreeMarketing = false;

  // 이메일 찾기 폼 컨트롤러
  final TextEditingController _feNameCtrl = TextEditingController();
  final TextEditingController _fePhoneCtrl = TextEditingController();
  final TextEditingController _feCodeCtrl = TextEditingController();
  Timer? _feCountdownTimer;
  int _feSecondsRemaining = 0;
  bool _feShowResult = false;
  // 서버가 인증번호를 확인한 뒤 돌려준 가린 이메일(여러 개면 줄바꿈). 비어 있으면 소셜 가입 또는 계정 없음(#55).
  String _feFoundEmail = '';
  Set<String> _feSocialProviders = {};
  bool _feNoAccount = false;

  @override
  void initState() {
    super.initState();
    _currentStage = widget.initialStage;

    _splashAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..forward();

    // 0단계 스플래시일 경우 자동으로 로그인(2단계) 전환
    if (_currentStage == 0) {
      _splashTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted && _currentStage == 0) {
          setState(() => _currentStage = 2);
        }
      });
    }

    _checkOAuthRedirect();
    _listenNaverAppLink();
  }

  @override
  void dispose() {
    _appLinkSub?.cancel();
    _splashTimer?.cancel();
    _feCountdownTimer?.cancel();
    _splashAnimController.dispose();
    _pageController.dispose();
    _loginEmailCtrl.dispose();
    _loginPwCtrl.dispose();
    _suEmailCtrl.dispose();
    _suPwCtrl.dispose();
    _suPwConfirmCtrl.dispose();
    _suNickCtrl.dispose();
    _suPhoneCtrl.dispose();
    _suPhoneCodeCtrl.dispose();
    _feNameCtrl.dispose();
    _fePhoneCtrl.dispose();
    _feCodeCtrl.dispose();
    super.dispose();
  }

  /// 안드로이드 앱: 네이버 로그인을 마치고 oomu://naver/callback 으로 돌아온 링크를 받는다(#175).
  void _listenNaverAppLink() {
    if (!_isAndroidApp) return;
    try {
      _appLinkSub = AppLinks().uriLinkStream.listen(
        _onNaverAppLink,
        onError: (Object e) =>
            debugPrint('[LoginScreen] 앱 링크 수신 오류: ${e.runtimeType}'),
      );
    } catch (e) {
      debugPrint('[LoginScreen] 앱 링크 수신을 켜지 못함: ${e.runtimeType}');
    }
  }

  Future<void> _onNaverAppLink(Uri link) async {
    final result = await _naverApp.handle(link);
    if (!mounted || result == NaverAppLoginResult.ignored) return;
    _hideLoading();
    switch (result) {
      case NaverAppLoginResult.success:
        _showToast('네이버로 로그인했어요.');
        _navigateHome();
      case NaverAppLoginResult.cancelled:
        setState(() => _currentStage = 2);
        _showToast('네이버 로그인을 취소했어요.');
      case NaverAppLoginResult.stateMismatch:
        _showToast('네이버 로그인을 확인하지 못했어요. 버튼을 다시 눌러 주세요.');
      case NaverAppLoginResult.failed:
        final e = _naverApp.lastError;
        _showToast(e is NaverLoginException
            ? '$e'
            : '네이버 로그인이 잠시 안 돼요. 잠시 후 다시 해주세요.');
      case NaverAppLoginResult.ignored:
        break;
    }
  }

  // OAuth 리다이렉트 콜백 감지 (카카오/네이버)
  void _checkOAuthRedirect() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_hasProcessedOAuthCode) return;
      try {
        final uri = Uri.base;
        String? code = uri.queryParameters['code'];
        String? state = uri.queryParameters['state'];
        String? error = uri.queryParameters['error'];
        String? errorDesc = uri.queryParameters['error_description'];

        if ((code == null || code.isEmpty) && uri.fragment.isNotEmpty) {
          final fragmentStr = uri.fragment;
          final qIndex = fragmentStr.indexOf('?');
          if (qIndex != -1) {
            final queryPart = fragmentStr.substring(qIndex + 1);
            final params = Uri.splitQueryString(queryPart);
            code ??= params['code'];
            state ??= params['state'];
            error ??= params['error'];
            errorDesc ??= params['error_description'];
          }
        }

        if (error != null && error.isNotEmpty) {
          _hasProcessedOAuthCode = true;
          clearOAuthParamsFromUrl(); // 취소·실패한 뒤 로그인 화면이 같은 값을 다시 처리하지 않게
          if (mounted) {
            setState(() => _currentStage = 2);
            _hideLoading();
            _showToast(
                '간편인증 알림 [$error]: ${errorDesc ?? "인증이 취소되었거나 거절됐어요."}');
          }
          return;
        }

        if (code != null && code.isNotEmpty) {
          _hasProcessedOAuthCode = true;
          clearOAuthParamsFromUrl(); // 한 번 쓴 인가 코드는 주소창에서 지운다(로그아웃 뒤 재처리 방지, #22)
          setState(() => _currentStage = 2);

          if (state != null && state.startsWith('naver')) {
            _showLoading('네이버 공식 인증 정보 확인 중...');
            await authService.handleNaverOAuthCode(code, state);
            if (mounted) {
              _hideLoading();
              _showToast('네이버로 로그인했어요.');
              _navigateHome();
            }
          } else if (!isExpectedOAuthState(state, takeOAuthState())) {
            // 내가 누른 로그인에서 돌아온 것이 아니면 서버에 보내지 않는다(#184).
            _showToast('카카오 로그인을 확인하지 못했어요. 버튼을 다시 눌러 주세요.');
          } else {
            _showLoading('카카오 공식 인증 정보 확인 중...');
            await authService.handleKakaoOAuthCode(code);
            if (mounted) {
              _hideLoading();
              _showToast('카카오로 로그인했어요.');
              _navigateHome();
            }
          }
        }
      } catch (e) {
        if (mounted) {
          _hideLoading();
          _showToast(e is NaverLoginException || e is KakaoLoginException
              ? '$e'
              : '간편 인증 처리 실패: $e');
        }
      }
    });
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          BalancedText.display(message), // 한글이 낱말 중간에서 끊기지 않게(#184)
          style: const TextStyle(
            fontSize: OomuTokens.fs14,
            fontWeight: FontWeight.w600,
            color: OomuTokens.surface,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorText.withValues(alpha: 0.92),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showLoading(String message) {
    setState(() => _isLoading = true);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: colorPrimary,
      ),
    );
  }

  void _hideLoading() {
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _navigateHome({bool skipProfileCheck = false}) async {
    // 확인이 끝나기 전에 또 불려도 한 번만 확인한다(#265).
    if (!skipProfileCheck && _checkingProfile) return;
    _hideLoading();
    if (!mounted) return;

    if (!skipProfileCheck) {
      _checkingProfile = true;
      try {
        final activeEmail = Firebase.apps.isEmpty
            ? ''
            : authService.currentUser?.email?.trim().toLowerCase() ?? '';
        final activeUid = globalData.currentUserId.value.isNotEmpty
            ? globalData.currentUserId.value
            : authService.currentUser?.uid;
        final bool isTestAccount =
            const bool.fromEnvironment('OOMU_DEV_ACCOUNTS') &&
                activeEmail.startsWith('test');

        if (activeUid != null &&
            activeUid.isNotEmpty &&
            !authService.isAdmin &&
            !isTestAccount) {
          // #252: 읽기 실패는 프로필 설정으로 보내지 않는다(기존 회원이 다시 입력하게 되는 것을 막는다).
          setState(() => _isLoading = true); // 확인하는 동안 로그인 버튼을 막는다
          final check = await (widget.debugProfileCheck?.call(activeUid) ??
              checkProfileState(
                uid: activeUid,
                isComplete: authService.isUserProfileComplete,
                onProfileData: (data) {
                  if (globalData.activeUserId == activeUid) {
                    globalData.applyProfileData(data);
                  }
                },
              ));
          // 확인하는 사이 다른 계정(게스트 포함)이 됐으면 이 결과로 화면을 옮기지 않는다.
          final now = globalData.activeUserId;
          if (now.isNotEmpty && now != activeUid) return;
          if (check == ProfileCheck.readFailed) {
            if (mounted) setState(() => _profileCheckFailed = true);
            return;
          }
          if (check == ProfileCheck.incomplete && mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const ProfileSetupScreen()),
            );
            return;
          }
        }
      } catch (e) {
        debugPrint('[LoginScreen] Check profile fallback: $e');
      } finally {
        _checkingProfile = false;
        _hideLoading();
      }
    }

    if (mounted && widget.popOnSuccess && Navigator.canPop(context)) {
      Navigator.pop(context, true);
      return;
    }
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const OOMUHomeScreen()),
      );
    }
  }

  // 1. 이메일 로그인 제출
  Future<void> _handleEmailLoginSubmit() async {
    if (_isLoading) return;
    final email = _loginEmailCtrl.text.trim();
    final pw = _loginPwCtrl.text;
    if (email.isEmpty) {
      _showToast('아이디(이메일)를 입력해 주세요');
      return;
    }
    if (pw.isEmpty) {
      _showToast('비밀번호를 입력해 주세요');
      return;
    }
    _showLoading('로그인 확인 중…');
    try {
      await authService.signInWithEmail(email, pw);
      if (mounted) {
        _hideLoading();
        await _navigateHome();
      }
    } catch (e) {
      if (mounted) {
        _hideLoading();
        _showToast('이메일 또는 비밀번호를 다시 확인해 주세요.');
      }
    }
  }

  static const String _termsOfServiceText =
      '제1조 (목적)\n본 약관은 OOMU 서비스(동네 모임, 핫스팟, 문화예술 소모임, 소개팅 매칭)를 이용함에 있어 이용자와 당사 간의 권리, 의무 및 책임사항을 규정함을 목적으로 합니다.\n\n'
      '제2조 (UGC 및 불건전 콘텐츠 무관용 원칙)\nOOMU는 건전한 커뮤니티 문화를 지향합니다. 비방, 혐오 발언, 성희롱, 무단 광고성 게시물은 무관용 원칙으로 즉시 삭제되며 가해자는 영구 차단 조치할게요.\n\n'
      '제3조 (서비스의 제공 및 변경)\n회사는 연중무휴, 1일 24시간 안정적인 서비스를 제공하기 위해 노력합니다.\n\n'
      '제4조 (회원의 의무)\n회원은 타인의 정보를 도용하거나 허위 사실을 게시하여서는 안 됩니다.';

  static const String _privacyPolicyText =
      '1. 수집하는 개인정보 항목\n- 필수항목: 휴대전화 번호, 이메일, 닉네임, 성별, 나이, 동네(시·군·구·동)\n- 선택항목: 프로필 사진, 자기소개, 관심사 태그\n\n'
      '2. 개인정보의 수집 및 이용 목적\n- 회원 식별, 동네 기반 모임 및 커뮤니티 서비스 제공, 안전한 거래 및 신고 관리\n\n'
      '3. 개인정보의 보유 및 이용 기간\n- 회원 탈퇴 시까지 보유하며, 법령에 따른 보존 의무가 있는 경우 해당 기간 동안 보관합니다.\n\n'
      '4. 위치정보의 이용\n- 이용자의 현재 위치는 동네 인증 및 모임 거리 표시에만 활용되며, 정확한 좌표는 저장하지 않고 약 1km 단위로 뭉갠 좌표만 저장합니다.\n- 채팅에서 \'현재 위치 공유\'를 직접 누른 경우에만 그 시점의 좌표가 메시지로 전송되어 채팅방 참여자에게 보입니다.';

  void _showPasswordResetDialog() {
    final emailCtrl = TextEditingController(text: _loginEmailCtrl.text.trim());
    OomuSheet.show(
      context: context,
      builder: (ctx) => OomuSheet(
        scrollable: true,
        title: '비밀번호 재설정',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              OomuTokens.s20, OomuTokens.s16, OomuTokens.s20, OomuTokens.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '가입하신 이메일 주소를 입력하시면 비밀번호 재설정 링크를 보내드려요.',
                style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    color: OomuTokens.textSecondary,
                    height: 1.4),
              ),
              const SizedBox(height: OomuTokens.s16),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  hintText: 'example@email.com',
                  prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(OomuTokens.r10)),
                ),
              ),
              const SizedBox(height: OomuTokens.s20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: OomuTokens.coral,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r12)),
                  ),
                  onPressed: () async {
                    final email = emailCtrl.text.trim();
                    if (email.isEmpty || !email.contains('@')) {
                      _showToast('올바른 이메일 주소를 입력해 주세요');
                      return;
                    }
                    Navigator.pop(ctx);
                    try {
                      // 메일 문구를 한국어 기본 양식으로 보낸다.
                      await FirebaseAuth.instance.setLanguageCode('ko');
                      await FirebaseAuth.instance
                          .sendPasswordResetEmail(email: email);
                      _showToast('비밀번호 재설정 이메일을 발송했어요');
                    } catch (e) {
                      _showToast('이메일 발송에 실패했어요: $e');
                    }
                  },
                  child: const Text('이메일 발송',
                      style: TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPolicyModal(String title, String content) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: OomuTokens.border,
                  borderRadius: BorderRadius.circular(OomuTokens.r2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: OomuTokens.fs16,
                      fontWeight: FontWeight.bold,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    content,
                    style: const TextStyle(
                      fontSize: OomuTokens.fs14,
                      height: 1.6,
                      color: OomuTokens.textBody,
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

  // 회원가입 휴대폰 번호 인증 발송 (1인 1계정 중복가입 사전 체크 + Solapi SMS 발송)
  Future<void> _sendSignupPhoneCode() async {
    final rawPhone = _suPhoneCtrl.text.trim();
    final cleanPhone = solapiSmsService.normalizePhone(rawPhone);
    if (cleanPhone.length < 10 || !cleanPhone.startsWith('01')) {
      _showToast('010으로 시작하는 휴대폰 번호를 정확히 입력해 주세요');
      return;
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        final dupSnap = await FirebaseFirestore.instance
            .collection('users')
            .where('phone', isEqualTo: cleanPhone)
            .limit(1)
            .get();
        if (dupSnap.docs.isNotEmpty) {
          _showToast('이미 가입된 번호예요. 기존 계정으로 로그인해 주세요.');
          return;
        }
      } catch (_) {}
    }

    try {
      // 번호는 본인 외 못 읽는 private/contact 에 있어서 중복 확인은 서버가 한다(#56).
      final res = await solapiSmsService.sendVerificationCode(cleanPhone,
          checkDuplicate: true);
      if (res.isSuccess) {
        setState(() {
          _suPhoneCodeSent = true;
          _suPhoneVerified = false;
        });
        _showToast('인증번호 6자리를 문자로 발송했어요');
        return;
      }
      _showToast(res.errorMessage ?? '인증번호 발송에 실패했어요. 잠시 후 다시 시도해 주세요.');
    } catch (_) {
      _showToast('인증번호 발송 중 오류가 발생했어요. 잠시 후 다시 시도해 주세요.');
    }
  }

  Future<void> _verifySignupPhoneCode() async {
    final code = _suPhoneCodeCtrl.text.trim();
    if (code.length != 6) {
      _showToast('인증번호 6자리를 입력해 주세요');
      return;
    }
    final cleanPhone = solapiSmsService.normalizePhone(_suPhoneCtrl.text);
    bool verified = false;
    try {
      verified = await solapiSmsService.verifyCode(
        rawPhone: cleanPhone,
        inputCode: code,
      );
    } catch (_) {}
    if (verified) {
      setState(() => _suPhoneVerified = true);
      globalData.userPhone.value = cleanPhone;
      globalData.isPhoneVerified.value = true;
      _showToast('휴대폰 본인인증 및 중복가입 확인이 완료되었어요');
    } else {
      _showToast('인증번호가 일치하지 않아요. 다시 확인해 주세요.');
    }
  }

  // 2. 회원가입 제출
  Future<void> _handleSignupSubmit() async {
    if (_isLoading) return;
    final email = _suEmailCtrl.text.trim();
    final pw = _suPwCtrl.text;
    final pw2 = _suPwConfirmCtrl.text;
    final nick = _suNickCtrl.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      _showToast('올바른 이메일을 입력해 주세요');
      return;
    }
    if (pw.length < 8) {
      _showToast('비밀번호는 8자 이상으로 입력해 주세요');
      return;
    }
    if (pw != pw2) {
      _showToast('비밀번호가 일치하지 않아요');
      return;
    }
    if (nick.length < 2) {
      _showToast('닉네임은 2자 이상으로 입력해 주세요');
      return;
    }
    if (!_suPhoneVerified) {
      _showToast('중복가입 방지를 위해 휴대폰 번호 인증을 완료해 주세요');
      return;
    }
    if (!_agreeTerms || !_agreePrivacy) {
      _showToast('필수 약관에 동의해 주세요');
      return;
    }

    _showLoading('OOMU 계정 생성 중…');
    try {
      final cleanPhone = solapiSmsService.normalizePhone(_suPhoneCtrl.text);
      await authService.signUpWithEmail(
        email: email,
        password: pw,
        nickname: nick,
        phone: cleanPhone,
      );
      if (mounted) {
        _hideLoading();
        _showToast('가입 완료! 환영합니다');
        await _navigateHome();
      }
    } catch (e) {
      if (mounted) {
        _hideLoading();
        _showToast('회원가입 처리 중 알림: $e');
      }
    }
  }

  // 3. 카카오 로그인 (1초 즉시 시작 & 공식 OAuth 연동)
  // 카카오 확인 없이 바로 들어가던 시트는 없앴다(#23). 카카오 공식 화면으로만 간다.
  Future<void> _handleKakaoLogin() async {
    if (_isLoading) return;
    await authService.loadKakaoConfig();
    if (!mounted) return;
    final clientId = authService.kakaoRestApiKey.trim();
    if (clientId.isEmpty) {
      _showToast('카카오 로그인 설정 키를 확인해 주세요.');
      return;
    }
    final state = newOAuthState('kakao');
    saveOAuthState(state);
    _showLoading('카카오 로그인 페이지로 이동 중...');
    await redirectToExternalUrl(kakaoAuthorizeUri(
      clientId: clientId,
      redirectUri: authService.kakaoRedirectUri,
      state: state,
    ).toString());
  }

  // 4. 구글 로그인
  Future<void> _handleGoogleLogin() async {
    if (_isLoading) return;
    _showLoading('Google 계정 확인 중…');
    try {
      final credential = await authService.signInWithGoogle();
      if (!mounted) return;
      if (credential != null) await _navigateHome();
    } on FirebaseAuthException catch (e) {
      // 사용자가 스스로 닫은 것은 실패로 알리지 않는다(웹 팝업 · 안드로이드/아이폰 로그인 창).
      const canceled = {
        'popup-closed-by-user',
        'cancelled-popup-request',
        'web-context-canceled',
        'web-context-cancelled',
        'canceled',
      };
      if (mounted && !canceled.contains(e.code)) {
        _showToast('Google 로그인을 완료하지 못했어요. 다시 시도해 주세요.');
      }
    } catch (_) {
      if (mounted) _showToast('연결 상태를 확인하고 다시 시도해 주세요.');
    } finally {
      if (mounted) _hideLoading();
    }
  }

  // 5. 네이버 공식 로그인 연동
  void _handleNaverLogin() async {
    final currentUrl = Uri.base.toString().split('?').first.split('#').first;
    final redirectUri = Uri.encodeComponent(currentUrl);
    final state = 'naver_${DateTime.now().millisecondsSinceEpoch}';
    const clientId = '8GUg95zrKv0Cw6g4aTmi';
    if (_isAndroidApp) {
      // 앱에는 웹 주소가 없다. 네이버 -> 웹 콜백 -> oomu://naver/callback 으로 앱에 돌아온다(#175).
      final appState = _naverApp.begin();
      final opened = await redirectToExternalUrl(
          naverAppAuthorizeUri(clientId: clientId, state: appState).toString());
      if (!opened) _showToast('네이버 로그인 화면을 열지 못했어요. 잠시 후 다시 해주세요.');
      return;
    }
    final naverAuthUrl =
        'https://nid.naver.com/oauth2.0/authorize?response_type=code&client_id=$clientId&redirect_uri=$redirectUri&state=$state';

    _showLoading('네이버 공식 로그인 페이지로 이동 중...');
    await redirectToExternalUrl(naverAuthUrl);
  }

  // 6. 일단 둘러볼래요 (게스트 둘러보기 -> 바로 동네 모임 앱 진입)
  Future<void> _handleGuestLogin() async {
    _showLoading('동네 모임 둘러보기 입장 중...');
    try {
      await authService.signInAsGuest();
      _navigateHome(skipProfileCheck: true);
    } catch (_) {
      _navigateHome(skipProfileCheck: true);
    }
  }

  // 스테이지 수동 전환
  void _goToStage(int stage) {
    _splashTimer?.cancel();
    if (stage == 0) {
      _splashAnimController.forward(from: 0.0);
      _splashTimer = Timer(const Duration(milliseconds: 3200), () {
        if (mounted && _currentStage == 0) {
          setState(() => _currentStage = 1);
        }
      });
    }
    setState(() => _currentStage = stage);
  }

  @override
  Widget build(BuildContext context) {
    // 안드로이드 뒤로 가기(#179): 회원가입(3)·이메일 찾기(4)에서는 앱을 닫지 않고 로그인(2)으로 돌아간다.
    // 입력값은 State 의 컨트롤러에 있어서 단계만 바뀌고 남는다. 웹은 브라우저 뒤로 가기를 전과 같이 둔다.
    final backToLogin = _currentStage == 3 || _currentStage == 4;
    return PopScope(
      canPop: kIsWeb || (!backToLogin && !_profileCheckFailed),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (mounted && _profileCheckFailed) {
          setState(() => _profileCheckFailed = false);
          return;
        }
        if (mounted && backToLogin) _goToStage(2);
      },
      child: _profileCheckFailed
          ? Scaffold(
              backgroundColor: colorBg,
              body: SafeArea(
                child: _withLoginBackButton(
                    ProfileCheckFailed(onRetry: () => _navigateHome())),
              ),
            )
          : _buildLoginScaffold(context),
    );
  }

  Widget _buildLoginScaffold(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 540;
    final isSplash = _currentStage == 0;

    Widget screenContent;
    switch (_currentStage) {
      case 0:
        screenContent = _buildSplashScreen();
        break;
      case 1:
        screenContent = _buildOnboardingScreen();
        break;
      case 3:
        screenContent = _buildSignupScreen();
        break;
      case 4:
        screenContent = _buildFindEmailScreen();
        break;
      case 2:
      default:
        // 안내 시트·상세에서 들어왔을 때만 뒤로가기를 겹쳐 보인다(#43).
        screenContent = _withLoginBackButton(_buildLoginScreen());
        break;
    }

    if (!isDesktop) {
      return Scaffold(
        backgroundColor: isSplash ? colorSplashDark : colorAppBg,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            child: KeyedSubtree(
              key: ValueKey<int>(_currentStage),
              child: screenContent,
            ),
          ),
        ),
      );
    }

    // 데스크톱 뷰: store_assets/OOMU 앱 UI 디자인.html 과 동일한 폰 프레임 & 하단 화면 선택 칩
    return Scaffold(
      backgroundColor: colorBg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 데스크톱 헤더
              const Text(
                'OOMU · APP UI DESIGN',
                style: TextStyle(
                  fontSize: OomuTokens.fs12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                  color: colorPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '우리 동네 모임, OOMU',
                style: TextStyle(
                  fontSize: OomuTokens.fs26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: colorText,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '스플래시 · 인트로 · 로그인 · 회원가입 · 동네모임 · 채팅 화면 디자인',
                style:
                    TextStyle(fontSize: OomuTokens.fs14, color: colorTextMuted),
              ),
              const SizedBox(height: 24),

              // 폰 프레임 (390 x 812 기준)
              Container(
                width: 390,
                height: 812,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(OomuTokens.r24),
                  color: OomuTokens.textPrimary,
                ),
                padding: const EdgeInsets.all(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(OomuTokens.r16),
                  child: Container(
                    color: isSplash ? colorSplashDark : colorAppBg,
                    child: Stack(
                      children: [
                        // 실제 화면 전환 뷰
                        Positioned.fill(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 360),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeOutCubic,
                            child: KeyedSubtree(
                              key: ValueKey<int>(_currentStage),
                              child: Padding(
                                padding:
                                    const EdgeInsets.only(top: 52, bottom: 20),
                                child: screenContent,
                              ),
                            ),
                          ),
                        ),
                        // 다이나믹 아일랜드
                        Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            margin: const EdgeInsets.only(top: 11),
                            width: 108,
                            height: 30,
                            decoration: BoxDecoration(
                              color: OomuTokens.textPrimary,
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.rPill),
                            ),
                          ),
                        ),
                        // 상태바 (9:41 + 우측 시그널/배터리 아이콘)
                        Positioned(
                          top: 16,
                          left: 28,
                          right: 28,
                          child: IgnorePointer(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '9:41',
                                  style: TextStyle(
                                    fontSize: OomuTokens.fs14,
                                    fontWeight: FontWeight.w700,
                                    color: isSplash ? colorAppBg : colorText,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.signal_cellular_alt_rounded,
                                      size: 16,
                                      color: isSplash ? colorAppBg : colorText,
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.wifi_rounded,
                                      size: 16,
                                      color: isSplash ? colorAppBg : colorText,
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.battery_full_rounded,
                                      size: 17,
                                      color: isSplash ? colorAppBg : colorText,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        // 하단 홈 인디케이터 바
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 9),
                            width: 134,
                            height: 5,
                            decoration: BoxDecoration(
                              color: isSplash
                                  ? colorAppBg.withValues(alpha: 0.45)
                                  : colorText.withValues(alpha: 0.28),
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 1. 스플래시 화면 (Screen 1: 다크 에스프레소 + 실시간 모임 애니메이션)
  // ==========================================
  Widget _buildSplashScreen() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _goToStage(1),
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          color: colorSplashDark,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 하단 코랄 방사형 글로우
            Positioned(
              bottom: -140,
              left: -60,
              right: -60,
              child: Container(
                height: 380,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colorPrimary.withValues(alpha: 0.34),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            // 우상단 틸 방사형 글로우
            Positioned(
              top: -90,
              right: -70,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colorTeal.withValues(alpha: 0.15),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // 메인 스플래시 콘텐츠 (FittedBox 반응형 스케일링으로 어떤 화면에서도 잘림 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 340,
                      child: AnimatedBuilder(
                        animation: _splashAnimController,
                        builder: (context, _) {
                          final logoProgress = CurvedAnimation(
                            parent: _splashAnimController,
                            curve: const Interval(0.0, 0.30,
                                curve: Curves.easeOutCubic),
                          ).value;
                          final wordProgress = CurvedAnimation(
                            parent: _splashAnimController,
                            curve: const Interval(0.08, 0.38,
                                curve: Curves.easeOutCubic),
                          ).value;
                          final cardsProgress = CurvedAnimation(
                            parent: _splashAnimController,
                            curve: const Interval(0.12, 0.45,
                                curve: Curves.easeOutCubic),
                          ).value;
                          final loaderProgress = CurvedAnimation(
                            parent: _splashAnimController,
                            curve: const Interval(0.15, 0.96,
                                curve: Curves.easeInOutCubic),
                          ).value;

                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 1) 로고 마크 (scale 0.92 -> 1.0 + fade-in)
                              Opacity(
                                opacity: logoProgress,
                                child: Transform.scale(
                                  scale: 0.92 + (0.08 * logoProgress),
                                  child: Transform.translate(
                                    offset: Offset(0, 10 * (1 - logoProgress)),
                                    child: const OomuLogoMark(
                                      size: 92,
                                      glowShadow: true,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),

                              // 2) OOMU 워드마크 & 태그라인
                              Opacity(
                                opacity: wordProgress,
                                child: Transform.translate(
                                  offset: Offset(0, 10 * (1 - wordProgress)),
                                  child: Column(
                                    children: [
                                      RichText(
                                        textAlign: TextAlign.center,
                                        text: const TextSpan(
                                          style: TextStyle(
                                            fontSize: OomuTokens.fs36,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 7.0,
                                          ),
                                          children: [
                                            TextSpan(
                                              text: 'OO',
                                              style: TextStyle(
                                                  color: OomuTokens.coral),
                                            ),
                                            TextSpan(
                                              text: 'MU',
                                              style: TextStyle(
                                                  color: OomuTokens.surface),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '우리 동네 모임',
                                        style: TextStyle(
                                          fontSize: OomuTokens.fs12,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 3.8,
                                          color: OomuTokens.surface
                                              .withValues(alpha: 0.72),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 26),

                              // 3) 실시간 동네 모임 (실사 모임 카드 티커)
                              Opacity(
                                opacity: cardsProgress,
                                child: Transform.scale(
                                  scale: 0.96 + (0.04 * cardsProgress),
                                  child: Transform.translate(
                                    offset: Offset(0, 12 * (1 - cardsProgress)),
                                    child: const OomuSplashLiveMeetupPreview(),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),

                              // 4) 스플래시 로더 바
                              Container(
                                width: 64,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: OomuTokens.surface
                                      .withValues(alpha: 0.15),
                                  borderRadius:
                                      BorderRadius.circular(OomuTokens.r4),
                                ),
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: loaderProgress.clamp(0.08, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: OomuTokens.coral,
                                      borderRadius:
                                          BorderRadius.circular(OomuTokens.r4),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 2. 인트로 온보딩 화면 (방향 1: screens_a.jsx 1:1 따뜻한 미니멀 소셜 표준)
  // ==========================================
  Widget _buildOnboardingScreen() {
    return Container(
      color: OomuTokens.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              // 로고
              const Row(
                children: [
                  OomuLogoMark(size: 32),
                  SizedBox(width: 8),
                  Text(
                    'OOMU',
                    style: TextStyle(
                      fontFamily: OomuTokens.fontFamily,
                      fontSize: OomuTokens.fs20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // 큰 타이틀: 우리 동네에서 취향 맞는 이웃 만나기
              const Text(
                '우리 동네에서\n취향 맞는 이웃 만나기',
                style: TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs26,
                  fontWeight: FontWeight.w700,
                  height: 1.34,
                  letterSpacing: -0.5,
                  color: OomuTokens.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              // 본문
              const Text(
                '빵집 오픈런부터 퇴근 후 러닝까지,\n가볍게 모이고 편하게 헤어져요.',
                style: TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs15,
                  height: 1.5,
                  color: OomuTokens.textSecondary,
                ),
              ),
              const SizedBox(height: 20),

              // 3장 사진 콜라주 (방향 1 screens_a.jsx 레이아웃)
              Expanded(
                child: Row(
                  children: [
                    // 좌측 메인 사진
                    Expanded(
                      flex: 5,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                        child: Image.asset(
                          'assets/images/cover_cafe.jpg',
                          fit: BoxFit.cover,
                          height: double.infinity,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 우측 2장 스택
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r16),
                              child: Image.asset(
                                'assets/images/cover_salt_bread.jpg',
                                fit: BoxFit.cover,
                                width: double.infinity,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r16),
                              child: Image.asset(
                                'assets/images/cover_running.jpg',
                                fit: BoxFit.cover,
                                width: double.infinity,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 로그인 & 둘러보기 액션 버튼들
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 카카오로 시작하기 (kakaoLoginEnabled 가 꺼져 있으면 숨긴다, #23)
                  if (kakaoLoginEnabled) BouncyTap(
                    onTap: _handleKakaoLogin,
                    child: Container(
                      width: double.infinity,
                      height: 50,
                      decoration: BoxDecoration(
                        color: OomuTokens.kakaoYellow,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(18, 18),
                            painter: _KakaoSymbolPainter(),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '카카오로 시작하기',
                            style: TextStyle(
                              fontSize: OomuTokens.fs15,
                              fontWeight: FontWeight.w700,
                              color: OomuTokens.kakaoText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (kakaoLoginEnabled) const SizedBox(height: 8),

                  // Google로 시작하기
                  BouncyTap(
                    onTap: _handleGoogleLogin,
                    child: Container(
                      width: double.infinity,
                      height: 50,
                      decoration: BoxDecoration(
                        color: OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(color: OomuTokens.lineStrong),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(18, 18),
                            painter: _GoogleLogoPainter(),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Google로 시작하기',
                            style: TextStyle(
                              fontSize: OomuTokens.fs15,
                              fontWeight: FontWeight.w600,
                              color: OomuTokens.googleText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // 둘러보기 (게스트 즉시 탐색) & 이메일 로그인
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: _handleGuestLogin,
                          style: TextButton.styleFrom(
                            foregroundColor: OomuTokens.textBody,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: const Text(
                            '둘러보기 (게스트)',
                            style: TextStyle(
                              fontSize: OomuTokens.fs14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 14,
                        color: OomuTokens.border,
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: () => _goToStage(2),
                          style: TextButton.styleFrom(
                            foregroundColor: OomuTokens.textSecondary,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: const Text(
                            '이메일 로그인',
                            style: TextStyle(
                              fontSize: OomuTokens.fs14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // 약관 안내 문구 (클릭 시 전문 모달)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 8),
                child: Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        '시작하면 ',
                        style: TextStyle(
                          fontSize: OomuTokens.fs11,
                          color: OomuTokens.textTertiary,
                        ),
                      ),
                      GestureDetector(
                        onTap: () =>
                            _showPolicyModal('이용약관', _termsOfServiceText),
                        child: const Text(
                          '이용약관',
                          style: TextStyle(
                            fontSize: OomuTokens.fs11,
                            color: OomuTokens.textSecondary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      const Text(
                        ' 및 ',
                        style: TextStyle(
                          fontSize: OomuTokens.fs11,
                          color: OomuTokens.textTertiary,
                        ),
                      ),
                      GestureDetector(
                        onTap: () =>
                            _showPolicyModal('개인정보 처리방침', _privacyPolicyText),
                        child: const Text(
                          '개인정보 처리방침',
                          style: TextStyle(
                            fontSize: OomuTokens.fs11,
                            color: OomuTokens.textSecondary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      const Text(
                        '에 동의하게 됩니다.',
                        style: TextStyle(
                          fontSize: OomuTokens.fs11,
                          color: OomuTokens.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 3. 로그인 화면 (Screen 3: store_assets/OOMU 앱 UI 디자인.html #login 1:1 재현 + 상하 균형 배치)
  // ==========================================
  /// 돌아갈 화면이 있을 때(둘러보기·상세에서 push 로 열렸을 때)만 왼쪽 위에
  /// 뒤로가기를 보인다. 앱을 처음 열었을 때나 로그아웃 뒤처럼 돌아갈 곳이 없으면
  /// 아무것도 더하지 않는다. 로그인 동작·소셜 로그인은 그대로 둔다(#43).
  Widget _withLoginBackButton(Widget loginBody) {
    final canGoBack = Navigator.maybeOf(context)?.canPop() ?? false;
    if (!canGoBack) return loginBody;
    return Stack(
      fit: StackFit.expand,
      children: [
        loginBody,
        Positioned(
          top: OomuTokens.s4,
          left: OomuTokens.s4,
          child: IconButton(
            key: const ValueKey('login_back_button'),
            tooltip: '뒤로가기',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                size: 20, color: OomuTokens.textPrimary),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginScreen() {
    return Container(
      color: OomuTokens.background,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
              horizontal: OomuTokens.s24, vertical: OomuTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 상단 로고 & 타이틀 히어로 (여유 있는 간격으로 붙음 현상 완전 제거)
              const OomuLogoMark(size: 64, showShadow: false),
              const SizedBox(height: OomuTokens.s16),
              RichText(
                text: const TextSpan(
                  style: TextStyle(
                    fontFamily: OomuTokens.fontFamily,
                    fontSize: OomuTokens.fs22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                  children: [
                    TextSpan(
                        text: 'OO', style: TextStyle(color: OomuTokens.coral)),
                    TextSpan(
                        text: 'MU',
                        style: TextStyle(color: OomuTokens.textPrimary)),
                  ],
                ),
              ),
              const SizedBox(height: OomuTokens.s8),
              const Text(
                '우리 동네에서\n새로운 이웃을 만나요',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: OomuTokens.fontFamily,
                  fontSize: OomuTokens.fs20,
                  fontWeight: FontWeight.w700,
                  color: OomuTokens.textPrimary,
                  height: 1.38,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: OomuTokens.s24),

              // 아이디 (이메일) 입력 필드
              _buildInputField(
                controller: _loginEmailCtrl,
                hintText: '아이디 (이메일)',
                prefixIcon: Icons.person_outline_rounded,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: OomuTokens.s8),

              // 비밀번호 입력 필드
              _buildInputField(
                controller: _loginPwCtrl,
                hintText: '비밀번호',
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: _obscureLoginPw,
                onSubmitted: (_) => _handleEmailLoginSubmit(),
                suffix: IconButton(
                  onPressed: () =>
                      setState(() => _obscureLoginPw = !_obscureLoginPw),
                  icon: Icon(
                    _obscureLoginPw
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: OomuTokens.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s16),

              // 로그인 버튼
              BouncyTap(
                onTap: _handleEmailLoginSubmit,
                child: Container(
                  width: double.infinity,
                  height: 52,
                  decoration: BoxDecoration(
                    color: OomuTokens.coral,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                  ),
                  child: const Center(
                    child: Text(
                      '로그인',
                      style: TextStyle(
                        fontSize: OomuTokens.fs16,
                        fontWeight: FontWeight.w700,
                        color: OomuTokens.surface,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s16),

              // 회원가입 · 이메일 찾기 · 비밀번호 재설정 링크
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  InkWell(
                    onTap: () => _goToStage(3),
                    borderRadius: BorderRadius.circular(OomuTokens.r8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                      child: Text(
                        '회원가입',
                        style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w600,
                          color: OomuTokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const Text('·',
                      style: TextStyle(
                          fontSize: OomuTokens.fs14, color: OomuTokens.border)),
                  InkWell(
                    onTap: () => _goToStage(4),
                    borderRadius: BorderRadius.circular(OomuTokens.r8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                      child: Text(
                        '이메일 찾기',
                        style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w600,
                          color: OomuTokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const Text('·',
                      style: TextStyle(
                          fontSize: OomuTokens.fs14, color: OomuTokens.border)),
                  InkWell(
                    onTap: _showPasswordResetDialog,
                    borderRadius: BorderRadius.circular(OomuTokens.r8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: OomuTokens.s8, vertical: OomuTokens.s4),
                      child: Text(
                        '비밀번호 재설정',
                        style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w600,
                          color: OomuTokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // 구분선 "간편 로그인"
              const Padding(
                padding: EdgeInsets.symmetric(vertical: OomuTokens.s16),
                child: Row(
                  children: [
                    Expanded(
                        child: Divider(color: OomuTokens.border, height: 1)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: OomuTokens.s12),
                      child: Text(
                        '간편 로그인',
                        style: TextStyle(
                            fontSize: OomuTokens.fs12,
                            color: OomuTokens.textMuted),
                      ),
                    ),
                    Expanded(
                        child: Divider(color: OomuTokens.border, height: 1)),
                  ],
                ),
              ),

              // 1. 카카오톡으로 시작하기 (kakaoLoginEnabled 가 꺼져 있으면 숨긴다, #23)
              if (kakaoLoginEnabled) BouncyTap(
                onTap: _handleKakaoLogin,
                child: Container(
                  width: double.infinity,
                  height: 52,
                  padding: const EdgeInsets.symmetric(
                      horizontal: OomuTokens.s12, vertical: OomuTokens.s8),
                  decoration: BoxDecoration(
                    color: OomuTokens.kakaoYellow,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(20, 20),
                        painter: _KakaoSymbolPainter(),
                      ),
                      const SizedBox(width: OomuTokens.s8),
                      const Flexible(
                        child: Text(
                          '카카오톡으로 시작하기',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: OomuTokens.fs14,
                            fontWeight: FontWeight.w700,
                            color: OomuTokens.kakaoText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (kakaoLoginEnabled) const SizedBox(height: OomuTokens.s8),

              // 2. 네이버로 시작하기
              BouncyTap(
                onTap: _handleNaverLogin,
                child: Container(
                  width: double.infinity,
                  height: 52,
                  padding: const EdgeInsets.symmetric(
                      horizontal: OomuTokens.s12, vertical: OomuTokens.s8),
                  decoration: BoxDecoration(
                    color: OomuTokens.naverGreen,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'N',
                        style: TextStyle(
                          fontSize: OomuTokens.fs16,
                          fontWeight: FontWeight.w700,
                          color: OomuTokens.surface,
                        ),
                      ),
                      SizedBox(width: OomuTokens.s8),
                      Flexible(
                        child: Text(
                          '네이버로 시작하기',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: OomuTokens.fs14,
                            fontWeight: FontWeight.w700,
                            color: OomuTokens.surface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s8),

              // 3. Google로 시작하기
              BouncyTap(
                onTap: _handleGoogleLogin,
                child: Container(
                  width: double.infinity,
                  height: 52,
                  padding: const EdgeInsets.symmetric(
                      horizontal: OomuTokens.s12, vertical: OomuTokens.s8),
                  decoration: BoxDecoration(
                    color: OomuTokens.surface,
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                    border: Border.all(color: OomuTokens.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(18, 18),
                        painter: _GoogleLogoPainter(),
                      ),
                      const SizedBox(width: OomuTokens.s8),
                      const Flexible(
                        child: Text(
                          'Google로 시작하기',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: OomuTokens.fs14,
                            fontWeight: FontWeight.w700,
                            color: OomuTokens.googleText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s20),
              const Text(
                '가입하면 OOMU 이용약관과 개인정보 처리방침에 동의하게 됩니다',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: OomuTokens.fs11,
                  color: OomuTokens.textMuted,
                ),
              ),
              const SizedBox(height: OomuTokens.s12),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 4. 회원가입 화면 (Screen 4: store_assets/OOMU 앱 UI 디자인.html #signup 1:1 재현)
  // ==========================================
  Widget _buildSignupScreen() {
    final allAgreed = _agreeTerms && _agreePrivacy && _agreeMarketing;
    final pwMatched = _suPwConfirmCtrl.text.isNotEmpty &&
        _suPwCtrl.text == _suPwConfirmCtrl.text;

    return Container(
      color: colorAppBg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 상단 바
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => _goToStage(2),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 20, color: colorText),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const Text(
                  '회원가입',
                  style: TextStyle(
                    fontSize: OomuTokens.fs18,
                    fontWeight: FontWeight.w700,
                    color: colorText,
                  ),
                ),
                const SizedBox(width: 24),
              ],
            ),
            const SizedBox(height: 18),

            // 이메일 + 중복확인
            _buildInputField(
              controller: _suEmailCtrl,
              hintText: '이메일',
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              suffix: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () {
                    if (_suEmailCtrl.text.trim().isEmpty) {
                      _showToast('이메일을 먼저 입력해 주세요');
                    } else {
                      _showToast('사용 가능한 이메일이에요');
                    }
                  },
                  borderRadius: BorderRadius.circular(OomuTokens.r9),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: colorPrimarySoft,
                      borderRadius: BorderRadius.circular(OomuTokens.r9),
                    ),
                    child: const Text(
                      '중복확인',
                      style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        fontWeight: FontWeight.w700,
                        color: colorPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // 비밀번호
            _buildInputField(
              controller: _suPwCtrl,
              hintText: '비밀번호',
              prefixIcon: Icons.lock_outline_rounded,
              obscureText: _obscureSuPw,
              onChanged: (_) => setState(() {}),
              suffix: IconButton(
                onPressed: () => setState(() => _obscureSuPw = !_obscureSuPw),
                icon: Icon(
                  _obscureSuPw
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: OomuTokens.textMuted,
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 4, top: 5, bottom: 8),
              child: Text(
                '영문, 숫자를 조합해 8자 이상으로 입력해 주세요',
                style:
                    TextStyle(fontSize: OomuTokens.fs12, color: colorTextFaint),
              ),
            ),

            // 비밀번호 확인
            _buildInputField(
              controller: _suPwConfirmCtrl,
              hintText: '비밀번호 확인',
              prefixIcon: Icons.verified_user_outlined,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              suffix: pwMatched
                  ? const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child:
                          Icon(Icons.check_rounded, color: colorTeal, size: 22),
                    )
                  : null,
            ),
            const SizedBox(height: 8),

            // 닉네임 + 중복확인
            _buildInputField(
              controller: _suNickCtrl,
              hintText: '닉네임 (2~10자)',
              prefixIcon: Icons.person_outline_rounded,
              suffix: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () {
                    if (_suNickCtrl.text.trim().isEmpty) {
                      _showToast('닉네임을 먼저 입력해 주세요');
                    } else {
                      _showToast('사용 가능한 닉네임이에요');
                    }
                  },
                  borderRadius: BorderRadius.circular(OomuTokens.r9),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: colorPrimarySoft,
                      borderRadius: BorderRadius.circular(OomuTokens.r9),
                    ),
                    child: const Text(
                      '중복확인',
                      style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        fontWeight: FontWeight.w700,
                        color: colorPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // 휴대폰 번호 + 인증번호 받기 (1인 1계정 중복가입 방지)
            _buildInputField(
              controller: _suPhoneCtrl,
              hintText: '휴대폰 번호 (- 없이, 중복가입 확인)',
              prefixIcon: Icons.smartphone_rounded,
              keyboardType: TextInputType.phone,
              suffix: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: _sendSignupPhoneCode,
                  borderRadius: BorderRadius.circular(OomuTokens.r9),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: _suPhoneVerified
                          ? OomuTokens.surfaceMuted
                          : colorPrimarySoft,
                      borderRadius: BorderRadius.circular(OomuTokens.r9),
                    ),
                    child: Text(
                      _suPhoneVerified
                          ? '인증완료'
                          : (_suPhoneCodeSent ? '재발송' : '인증번호 받기'),
                      style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        fontWeight: FontWeight.w700,
                        color: _suPhoneVerified ? colorTeal : colorPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_suPhoneCodeSent && !_suPhoneVerified) ...[
              const SizedBox(height: 8),
              _buildInputField(
                controller: _suPhoneCodeCtrl,
                hintText: '문자로 받은 인증번호 6자리',
                prefixIcon: Icons.shield_outlined,
                keyboardType: TextInputType.number,
                suffix: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: _verifySignupPhoneCode,
                    borderRadius: BorderRadius.circular(OomuTokens.r9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: colorPrimary,
                        borderRadius: BorderRadius.circular(OomuTokens.r9),
                      ),
                      child: const Text(
                        '인증확인',
                        style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // 약관 동의 카드 (.agree-card)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(OomuTokens.r14),
                border: Border.all(color: OomuTokens.border, width: 1),
              ),
              child: Column(
                children: [
                  _buildAgreeRow(
                    title: '전체 동의',
                    isBold: true,
                    value: allAgreed,
                    onChanged: (v) {
                      setState(() {
                        _agreeTerms = v;
                        _agreePrivacy = v;
                        _agreeMarketing = v;
                      });
                    },
                  ),
                  const Divider(height: 1, color: OomuTokens.border),
                  _buildAgreeRow(
                    title: '이용약관',
                    tag: '(필수)',
                    value: _agreeTerms,
                    onChanged: (v) => setState(() => _agreeTerms = v),
                    onDetail: () =>
                        _showPolicyModal('이용약관', _termsOfServiceText),
                  ),
                  _buildAgreeRow(
                    title: '개인정보 수집·이용',
                    tag: '(필수)',
                    value: _agreePrivacy,
                    onChanged: (v) => setState(() => _agreePrivacy = v),
                    onDetail: () =>
                        _showPolicyModal('개인정보 처리방침', _privacyPolicyText),
                  ),
                  _buildAgreeRow(
                    title: '마케팅 정보 수신',
                    tag: '(선택)',
                    value: _agreeMarketing,
                    onChanged: (v) => setState(() => _agreeMarketing = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 가입하기 버튼
            BouncyTap(
              onTap: _handleSignupSubmit,
              child: Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  color: colorPrimary,
                  borderRadius: BorderRadius.circular(OomuTokens.r16),
                  boxShadow: [
                    BoxShadow(
                      color: colorPrimary.withValues(alpha: 0.30),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Center(
                  child: Text(
                    '가입하기',
                    style: TextStyle(
                      fontSize: OomuTokens.fs16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 이미 계정이 있나요? 로그인
            Center(
              child: GestureDetector(
                onTap: () => _goToStage(2),
                child: RichText(
                  text: const TextSpan(
                    style: TextStyle(
                        fontSize: OomuTokens.fs14, color: colorTextMuted),
                    children: [
                      TextSpan(text: '이미 계정이 있나요? '),
                      TextSpan(
                        text: '로그인',
                        style: TextStyle(
                          color: colorPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgreeRow({
    required String title,
    String? tag,
    bool isBold = false,
    required bool value,
    required ValueChanged<bool> onChanged,
    VoidCallback? onDetail,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: isBold ? 12 : 10),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? colorPrimary : Colors.white,
                borderRadius: BorderRadius.circular(OomuTokens.r6),
                border: Border.all(
                  color: value ? colorPrimary : OomuTokens.border,
                  width: 1.5,
                ),
              ),
              child: value
                  ? const Icon(Icons.check_rounded,
                      size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: isBold ? OomuTokens.fs15 : OomuTokens.fs14,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: colorText,
              ),
            ),
            if (tag != null) ...[
              const SizedBox(width: 4),
              Text(
                tag,
                style: const TextStyle(
                  fontSize: OomuTokens.fs12,
                  color: colorTextMuted,
                ),
              ),
            ],
            const Spacer(),
            if (!isBold)
              GestureDetector(
                onTap: onDetail ?? () => onChanged(!value),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '보기',
                        style: TextStyle(
                          fontSize: OomuTokens.fs12,
                          color: OomuTokens.textMuted,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded,
                          size: 16, color: OomuTokens.textMuted),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 5. 이메일 찾기 화면 (Screen 5: store_assets/OOMU 앱 UI 디자인.html #findemail 1:1 재현)
  // ==========================================
  Widget _buildFindEmailScreen() {
    return Container(
      color: colorAppBg,
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 상단 바
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () => _goToStage(2),
                icon: const Icon(Icons.arrow_back_ios_new_rounded,
                    size: 20, color: colorText),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const Text(
                '이메일 찾기',
                style: TextStyle(
                  fontSize: OomuTokens.fs18,
                  fontWeight: FontWeight.w700,
                  color: colorText,
                ),
              ),
              const SizedBox(width: 24),
            ],
          ),
          const SizedBox(height: 16),

          if (!_feShowResult) ...[
            const Text(
              '가입할 때 사용한 이름과 휴대폰 번호로\n가입된 이메일을 찾을 수 있어요',
              style: TextStyle(
                fontSize: OomuTokens.fs14,
                color: colorTextMuted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 18),
            _buildInputField(
              controller: _feNameCtrl,
              hintText: '이름',
              prefixIcon: Icons.person_outline_rounded,
            ),
            const SizedBox(height: 8),
            _buildInputField(
              controller: _fePhoneCtrl,
              hintText: '휴대폰 번호 (- 없이)',
              prefixIcon: Icons.smartphone_rounded,
              keyboardType: TextInputType.phone,
              suffix: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: _startFindEmailTimer,
                  borderRadius: BorderRadius.circular(OomuTokens.r9),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: colorPrimarySoft,
                      borderRadius: BorderRadius.circular(OomuTokens.r9),
                    ),
                    child: const Text(
                      '인증번호 받기',
                      style: TextStyle(
                        fontSize: OomuTokens.fs13,
                        fontWeight: FontWeight.w700,
                        color: colorPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildInputField(
              controller: _feCodeCtrl,
              hintText: '인증번호 6자리',
              prefixIcon: Icons.shield_outlined,
              keyboardType: TextInputType.number,
              suffix: _feSecondsRemaining > 0
                  ? Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Text(
                        '${_feSecondsRemaining ~/ 60}:${(_feSecondsRemaining % 60).toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontSize: OomuTokens.fs13,
                          fontWeight: FontWeight.w700,
                          color: colorPrimary,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 14),
            BouncyTap(
              onTap: () async {
                if (_feNameCtrl.text.trim().isEmpty) {
                  _showToast('이름을 입력해 주세요');
                  return;
                }
                if (_fePhoneCtrl.text.trim().isEmpty) {
                  _showToast('휴대폰 번호를 입력해 주세요');
                  return;
                }
                if (_feCodeCtrl.text.trim().isEmpty) {
                  _showToast('인증번호를 입력해 주세요');
                  return;
                }
                // 인증번호 확인과 이메일 조회를 서버가 한 번에 한다(이메일은 가려서 온다, #55).
                final found = await solapiSmsService.findEmailByPhone(
                  rawPhone: _fePhoneCtrl.text,
                  inputCode: _feCodeCtrl.text,
                );
                if (!mounted) return;
                final accounts = found.accounts;
                if (accounts == null) {
                  _showToast(found.errorMessage ?? '인증번호가 맞지 않거나 시간이 지났어요');
                  return;
                }
                _feCountdownTimer?.cancel();
                setState(() {
                  _feFoundEmail = accounts
                      .where((a) => a.maskedEmail.isNotEmpty)
                      .map((a) => a.maskedEmail)
                      .join('\n');
                  _feSocialProviders = accounts
                      .where((a) => a.maskedEmail.isEmpty)
                      .map((a) => a.provider)
                      .toSet();
                  _feNoAccount = accounts.isEmpty;
                  _feShowResult = true;
                });
              },
              child: Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  color: colorPrimary,
                  borderRadius: BorderRadius.circular(OomuTokens.r16),
                  boxShadow: [
                    BoxShadow(
                      color: colorPrimary.withValues(alpha: 0.30),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Center(
                  child: Text(
                    '이메일 찾기',
                    style: TextStyle(
                      fontSize: OomuTokens.fs16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: GestureDetector(
                onTap: () => _goToStage(3),
                child: RichText(
                  text: const TextSpan(
                    style: TextStyle(
                        fontSize: OomuTokens.fs14, color: colorTextMuted),
                    children: [
                      TextSpan(text: '아직 계정이 없나요? '),
                      TextSpan(
                        text: '회원가입',
                        style: TextStyle(
                          color: colorPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                      color: colorPrimarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 38,
                      color: colorPrimary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _feFoundEmail.isNotEmpty
                        ? '가입된 이메일을 찾았어요'
                        : (_feNoAccount ? '가입된 계정이 없어요' : '소셜 계정으로 가입하셨어요'),
                    style: const TextStyle(
                      fontSize: OomuTokens.fs20,
                      fontWeight: FontWeight.w700,
                      color: colorText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _feFoundEmail.isNotEmpty
                        ? '고객님의 OOMU 계정 이메일이에요\n(개인정보 보호를 위해 일부를 가렸어요)'
                        : (_feNoAccount
                            ? '이 번호로 가입한 계정을 찾지 못했어요.\n다른 번호로 시도하거나 새로 가입해 주세요.'
                            : socialAccountGuide(_feSocialProviders)),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: OomuTokens.fs14, color: colorTextMuted),
                  ),
                  const SizedBox(height: 22),
                  if (_feFoundEmail.isNotEmpty) Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(OomuTokens.r14),
                      border: Border.all(color: OomuTokens.border, width: 1),
                    ),
                    child: Center(
                      child: Text(
                        _feFoundEmail,
                        style: const TextStyle(
                          fontSize: OomuTokens.fs17,
                          fontWeight: FontWeight.w700,
                          color: colorText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  BouncyTap(
                    onTap: () => _goToStage(2),
                    child: Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        color: colorPrimary,
                        borderRadius: BorderRadius.circular(OomuTokens.r16),
                      ),
                      child: const Center(
                        child: Text(
                          '로그인 하러 가기',
                          style: TextStyle(
                            fontSize: OomuTokens.fs16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _feShowResult = false;
                        _feCodeCtrl.clear();
                      });
                    },
                    child: const Text(
                      '다른 정보로 다시 찾기',
                      style: TextStyle(
                        fontSize: OomuTokens.fs14,
                        fontWeight: FontWeight.w600,
                        color: colorTextMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _startFindEmailTimer() async {
    final rawPhone = _fePhoneCtrl.text.trim();
    if (rawPhone.isEmpty) {
      _showToast('휴대폰 번호를 먼저 입력해 주세요');
      return;
    }
    try {
      final res = await solapiSmsService.sendVerificationCode(rawPhone);
      if (!res.isSuccess) {
        _showToast(res.errorMessage ?? '인증번호 발송에 실패했어요. 잠시 후 다시 시도해 주세요.');
        return;
      }
    } catch (_) {
      _showToast('인증번호 발송 중 오류가 발생했어요.');
      return;
    }
    _showToast('인증번호가 발송되었어요');
    _feCountdownTimer?.cancel();
    setState(() {
      _feSecondsRemaining = 180; // 서버 인증번호 유효시간과 같게(#55)
    });
    _feCountdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_feSecondsRemaining <= 1) {
        timer.cancel();
        setState(() => _feSecondsRemaining = 0);
      } else {
        setState(() => _feSecondsRemaining--);
      }
    });
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hintText,
    required IconData prefixIcon,
    bool obscureText = false,
    TextInputType? keyboardType,
    Widget? suffix,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: OomuTokens.surface,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
        border: Border.all(color: OomuTokens.border, width: 1.0),
      ),
      child: Row(
        children: [
          const SizedBox(width: OomuTokens.s12),
          Icon(prefixIcon, size: 20, color: OomuTokens.textMuted),
          const SizedBox(width: OomuTokens.s8),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscureText,
              keyboardType: keyboardType,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              style: const TextStyle(
                fontSize: OomuTokens.fs14,
                fontWeight: FontWeight.w500,
                color: OomuTokens.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(
                  fontSize: OomuTokens.fs14,
                  color: OomuTokens.textMuted,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (suffix != null) suffix,
        ],
      ),
    );
  }
}

/// 카카오톡 말풍선 심볼 페인터
class _KakaoSymbolPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale);

    final paint = Paint()
      ..color = OomuTokens.kakaoText
      ..style = PaintingStyle.fill;

    canvas.drawOval(const Rect.fromLTWH(2, 3, 20, 15.5), paint);

    final tail = Path()
      ..moveTo(6.5, 16.5)
      ..lineTo(4.2, 21.2)
      ..lineTo(10.5, 17.8)
      ..close();
    canvas.drawPath(tail, paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Google 4색 공식 G 로고 페인터
class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.42;
    final strokeW = size.width * 0.19;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    paint.color = OomuTokens.googleRed;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -2.35,
      1.55,
      false,
      paint,
    );

    paint.color = OomuTokens.googleYellow;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      2.35,
      1.55,
      false,
      paint,
    );

    paint.color = OomuTokens.googleGreen;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      0.80,
      1.55,
      false,
      paint,
    );

    paint.color = OomuTokens.googleBlue;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -0.15,
      0.95,
      false,
      paint,
    );

    canvas.drawRect(
      Rect.fromLTWH(
        center.dx,
        center.dy - strokeW * 0.48,
        radius + strokeW * 0.45,
        strokeW * 0.95,
      ),
      Paint()..color = OomuTokens.googleBlue,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
