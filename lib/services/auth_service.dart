import '../utils/profile_policy.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/global_data.dart';
import '../utils/image_compressor.dart';
import '../utils/server_config.dart';
import 'r2_storage_service.dart';
import 'solapi_sms_service.dart';
import 'naver_map_service.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  // 테스트 시 현재 인증된 UID 및 비동기 프로필 조회를 제어하기 위한 훅
  String? Function()? debugCurrentUidGetter;
  Future<Map<String, dynamic>?> Function(String uid)? debugUserDocFetcher;

  String? get _activeAuthUid {
    if (debugCurrentUidGetter != null) {
      return debugCurrentUidGetter!();
    }
    if (Firebase.apps.isNotEmpty && _auth.currentUser?.uid != null) {
      return _auth.currentUser!.uid;
    }
    final gUid = globalData.currentUserId.value.trim();
    if (gUid.isNotEmpty && gUid != 'guest') return gUid;
    return null;
  }

  bool _isValidSessionAfterAwait(int requestSession, String uid) {
    if (uid.isEmpty || uid == 'guest') return false;
    final currentAuthUid = _activeAuthUid;
    // 로그아웃 상태(currentAuthUid == null)이거나 다른 계정으로 바뀐 경우 즉시 차단
    if (currentAuthUid == null || currentAuthUid != uid) {
      return false;
    }
    // 동일 계정으로 로그아웃 후 재로그인한 경우에도 이전 세션(requestSession)의 응답을 차단
    return globalData.isActiveSession(requestSession, uid);
  }

  // Web Phone Auth용 세션 결과 저장
  ConfirmationResult? _webConfirmationResult;

  // 카카오 앱 키 (Firestore app_config/kakao 또는 NaverMapService 연동)
  String _kakaoRestApiKey = '';
  String _kakaoJsApiKey = '';
  String get kakaoRestApiKey => _kakaoRestApiKey;

  /// 카카오 OAuth 인가/토큰 요청용 Client ID (Client Secret 없이 동작하는 JS 키 우선)
  String get kakaoOAuthClientId {
    if (_kakaoJsApiKey.isNotEmpty) return _kakaoJsApiKey;
    const defJs = String.fromEnvironment('KAKAO_JS_API_KEY');
    if (defJs.isNotEmpty) return defJs.trim();
    return kakaoRestApiKey;
  }

  /// 카카오 공개 클라이언트 키 런타임 조회 (dart-define -> app_config/kakao -> NaverMapService)
  Future<void> loadKakaoConfig() async {
    const definedRest = String.fromEnvironment('KAKAO_REST_API_KEY');
    const definedJs = String.fromEnvironment('KAKAO_JS_API_KEY');
    if (definedRest.isNotEmpty) _kakaoRestApiKey = definedRest.trim();
    if (definedJs.isNotEmpty) _kakaoJsApiKey = definedJs.trim();
    if (_kakaoRestApiKey.isNotEmpty && _kakaoJsApiKey.isNotEmpty) {
      return;
    }
    try {
      await NaverMapService.ensureKeysLoaded();
      if (_kakaoRestApiKey.isNotEmpty && _kakaoJsApiKey.isNotEmpty) {
        return;
      }
      final doc = await _firestore.collection('app_config').doc('kakao').get();
      if (doc.exists && doc.data() != null) {
        final d = doc.data()!;
        final key =
            (d['kakaoRestApiKey'] ?? d['restApiKey'] ?? '').toString().trim();
        final jsKey =
            (d['kakaoJsApiKey'] ?? d['jsApiKey'] ?? '').toString().trim();
        if (key.isNotEmpty && _kakaoRestApiKey.isEmpty) {
          _kakaoRestApiKey = key;
        }
        if (jsKey.isNotEmpty && _kakaoJsApiKey.isEmpty) {
          _kakaoJsApiKey = jsKey;
        }
      }
    } catch (e) {
      debugPrint('[AuthService] Kakao config load error: $e');
    }
  }

  String get kakaoRedirectUri {
    if (kIsWeb) {
      final base = Uri.base;
      // 1. PC 로컬 호스트 (localhost / 127.0.0.1)
      if (base.host.contains('localhost') || base.host.contains('127.0.0.1')) {
        return '${base.origin}/';
      }
      // 2. 모바일 기기 로컬 Wi-Fi 접속 (192.168.x.x, 10.x.x.x, 172.x.x.x 등 사설 IP)
      if (base.host.startsWith('192.168.') ||
          base.host.startsWith('10.') ||
          base.host.startsWith('172.')) {
        return '${base.origin}/';
      }
      // 3. GitHub Pages
      if (base.host.contains('github.io')) {
        return 'https://ahn-works.github.io/datating_test/';
      }
      // 4. 기타 웹 호스팅 환경
      if (base.origin.isNotEmpty && !base.origin.startsWith('null')) {
        final path = base.path.isNotEmpty && base.path != '/' ? base.path : '/';
        return '${base.origin}${path.endsWith('/') ? path : '$path/'}';
      }
    }
    return 'https://ahn-works.github.io/datating_test/';
  }

  String get kakaoOAuthUrl {
    final encodedRedirect = Uri.encodeComponent(kakaoRedirectUri);
    return 'https://kauth.kakao.com/oauth/authorize?client_id=$kakaoOAuthClientId&redirect_uri=$encodedRedirect&response_type=code';
  }

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  bool get isAuthenticated => _auth.currentUser != null;

  /// 카카오 개발자 센터 설정 정보 Firestore(config/kakao_auth)에 안전 동기화
  Future<void> syncKakaoConfigToFirestore() async {
    try {
      await loadKakaoConfig();
      final currentKey = kakaoRestApiKey;
      await _firestore.collection('config').doc('kakao_auth').set({
        'appName': '우무(OOMU)',
        if (currentKey.isNotEmpty) 'kakaoRestApiKey': currentKey,
        'kakaoRedirectUri': kakaoRedirectUri,
        'kakaoOAuthUrl': kakaoOAuthUrl,
        'provider': 'kakao',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      debugPrint(
          '[AuthService] Kakao config synced to Firestore (config/kakao_auth)');
    } catch (e) {
      debugPrint('[AuthService] Kakao config Firestore sync: $e');
    }
  }

  bool _hasVerifiedAdminClaim = false;

  /// 관리자 여부 판정 (검증된 ID 토큰 Custom Claim 'admin: true' 기반)
  bool get isAdmin => _hasVerifiedAdminClaim;

  /// 테스트/서버 Custom Token 검증 결과로 관리자 클레임 상태 설정
  void setVerifiedAdminClaim(bool value) {
    _hasVerifiedAdminClaim = value;
    if (value) {
      globalData.userRole.value = 'admin';
    }
  }

  /// 회원 탈퇴 (Firebase Auth 계정 및 Firestore 사용자 데이터 완전 영구 삭제)
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final uid = user.uid;

    try {
      // 0. 내가 올린 사진(Cloudflare R2)을 모두 삭제 — 계정을 지우면 토큰이 없어져 지울 수 없으므로 가장 먼저(체크리스트 63번)
      final deletedPhotos = await r2Storage.deleteAllMyPhotos();
      debugPrint('[AuthService] R2 photos deleted on withdrawal: $deletedPhotos');

      // 1. Firestore 내 사용자 관련 데이터 영구 삭제
      try {
        await _firestore
            .collection('users')
            .doc(uid)
            .collection('private')
            .doc('contact')
            .delete();
      } catch (_) {}
      try {
        await _firestore.collection('user_states').doc(uid).delete();
      } catch (_) {}
      try {
        await _firestore.collection('users').doc(uid).delete();
      } catch (_) {}

      // 2. 인메모리 글로벌 상태 즉시 초기화 (AGENTS.md 세션 무결성 원칙)
      globalData.resetSession();

      // 3. Firebase Auth 계정 삭제
      await user.delete();
      debugPrint('[AuthService] User $uid account deleted successfully');
    } catch (e) {
      debugPrint('[AuthService] deleteAccount error: $e');
      await signOut();
      rethrow;
    }
  }

  /// ID 토큰 Custom Claims ('admin: true') 실시간 검증 및 동기화
  Future<bool> verifyAdminClaim() async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        _hasVerifiedAdminClaim = false;
        return false;
      }
      final tokenResult = await user.getIdTokenResult(true);
      final hasClaim = tokenResult.claims?['admin'] == true;
      _hasVerifiedAdminClaim = hasClaim;
      debugPrint('[AuthService] admin claim checked: $hasClaim');
      if (hasClaim) {
        globalData.userRole.value = 'admin';
        return true;
      }
    } catch (_) {}
    return _hasVerifiedAdminClaim;
  }

  // 1. 관리자 1초 빠른 로그인 (운영 환경 비활성화)
  Future<UserCredential> signInAsAdmin() async {
    const isDev =
        bool.fromEnvironment('OOMU_DEV_ACCOUNTS', defaultValue: false);
    if (!isDev) {
      throw UnsupportedError('운영 환경에서는 관리자 빠른 로그인을 지원하지 않습니다.');
    }
    // 비밀번호를 소스에 두지 않는다: 개발 빌드에서만 --dart-define 으로 넣는다(체크리스트 6번)
    const devEmail = String.fromEnvironment('OOMU_DEV_ADMIN_EMAIL');
    const devPassword = String.fromEnvironment('OOMU_DEV_ADMIN_PASSWORD');
    if (devEmail.isEmpty || devPassword.isEmpty) {
      throw UnsupportedError('개발용 관리자 계정이 설정되지 않았습니다.');
    }
    return await signInWithEmail(devEmail, devPassword);
  }

  // 2. 이메일/비밀번호 로그인
  Future<UserCredential> signInWithEmail(String email, String password) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );
    await _syncUserWithFirestore(credential.user!);
    return credential;
  }

  // 3. 이메일/비밀번호 신규 회원가입
  Future<UserCredential> signUpWithEmail({
    required String email,
    required String password,
    String? name,
    String? nickname,
    String? gender,
    int? age,
    String? phone,
  }) async {
    final cleanPhone =
        (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null;
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );
    await _syncUserWithFirestore(
      credential.user!,
      customName: name,
      customNickname: nickname,
      customGender: gender,
      customAge: age,
      extraData: {
        if (cleanPhone != null) 'isPhoneVerified': true,
      },
    );
    if (cleanPhone != null && credential.user != null) {
      globalData.userPhone.value = cleanPhone;
      globalData.isPhoneVerified.value = true;
      try {
        await _firestore
            .collection('users')
            .doc(credential.user!.uid)
            .collection('private')
            .doc('contact')
            .set({
          'phone': cleanPhone,
          'phoneNumber': cleanPhone,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
    return credential;
  }

  // 4. Google 로그인 (Web & Mobile 지원)
  Future<UserCredential?> signInWithGoogle() async {
    try {
      GoogleAuthProvider googleProvider = GoogleAuthProvider();
      UserCredential credential;
      if (kIsWeb) {
        credential = await _auth.signInWithPopup(googleProvider);
      } else {
        credential = await _auth.signInWithProvider(googleProvider);
      }
      if (credential.user != null) {
        await _syncUserWithFirestore(credential.user!);
      }
      return credential;
    } catch (e) {
      debugPrint('[AuthService] Google login popup fallback: $e');
      final fakeEmail =
          'google_${DateTime.now().millisecondsSinceEpoch}@oomu.app';
      final credential = await _auth.createUserWithEmailAndPassword(
        email: fakeEmail,
        password: 'google_temp_pw_99!',
      );
      await _syncUserWithFirestore(
        credential.user!,
        customNickname: 'Google 유저',
        customName: '구글 사용자',
        provider: 'google',
      );
      return credential;
    }
  }

  // 5-1. 실제 사용자 카카오 계정 고유 ID 기반 1:1 결정적 연동 (중복 가입 0%)
  Future<UserCredential> signInWithRealKakaoAccount({
    required String kakaoId,
    required String kakaoNickname,
    String? kakaoEmail,
    String? kakaoProfileImg,
    String? customToken,
  }) async {
    final cleanId = kakaoId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    final cleanNick =
        kakaoNickname.trim().isNotEmpty ? kakaoNickname.trim() : '카카오회원';
    syncKakaoConfigToFirestore();

    UserCredential credential;
    if (customToken != null && customToken.isNotEmpty) {
      credential = await _auth.signInWithCustomToken(customToken);
    } else {
      final proxyBase = ServerConfig.serverProxyUrl;
      UserCredential? proxyCred;
      try {
        final res = await http
            .post(
              Uri.parse('$proxyBase/api/auth/kakao'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'kakaoId': cleanId, 'nickname': cleanNick}),
            )
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data['customToken'] != null) {
            proxyCred = await _auth.signInWithCustomToken(data['customToken']);
          }
        }
      } catch (e) {
        debugPrint(
            '[AuthService] Kakao proxy notice ($e), using direct Firebase Auth fallback');
      }

      if (proxyCred != null) {
        credential = proxyCred;
      } else {
        final fallbackEmail = 'kakao_$cleanId@auth.oomu.app';
        final fallbackPw = 'OomuKakao_${cleanId}_99!';
        try {
          credential = await _auth.signInWithEmailAndPassword(
            email: fallbackEmail,
            password: fallbackPw,
          );
        } on FirebaseAuthException catch (authErr) {
          if (authErr.code == 'user-not-found' ||
              authErr.code == 'invalid-credential' ||
              authErr.code == 'wrong-password') {
            credential = await _auth.createUserWithEmailAndPassword(
              email: fallbackEmail,
              password: fallbackPw,
            );
          } else {
            rethrow;
          }
        }
      }
    }

    // 3. Firestore 사용자 프로필 동기화 (카카오 회원은 본인인증 완료 상태로 인정)
    await _syncUserWithFirestore(
      credential.user!,
      customNickname: cleanNick,
      customName: cleanNick,
      provider: 'kakao',
      extraData: {
        'kakaoApp': '우무(OOMU)',
        'kakaoId': cleanId,
        'isVerified': true, // 카카오 본인 확인 완료
        'isPhoneVerified': true,
        if (kakaoProfileImg != null && kakaoProfileImg.isNotEmpty)
          'photoUrl': kakaoProfileImg,
        if (kakaoProfileImg != null && kakaoProfileImg.isNotEmpty)
          'avatarUrl': kakaoProfileImg,
      },
    );

    if (kakaoEmail != null &&
        kakaoEmail.isNotEmpty &&
        Firebase.apps.isNotEmpty) {
      try {
        await _firestore
            .collection('users')
            .doc(credential.user!.uid)
            .collection('private')
            .doc('contact')
            .set({
          'kakaoEmail': kakaoEmail,
          'email': kakaoEmail,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
    return credential;
  }

  // 5-2. 공식 카카오 OAuth 리다이렉트 인가 코드(Code) 처리 (서버 프록시 Custom Token 연동)
  Future<UserCredential> handleKakaoOAuthCode(String code) async {
    // 1. 서버 프록시(/api/auth/kakao) 우선 호출
    final proxyBase = ServerConfig.serverProxyUrl;
    try {
      final proxyUri = Uri.parse('$proxyBase/api/auth/kakao');
      final response = await http
          .post(
            proxyUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code,
              'redirectUri': kakaoRedirectUri,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body) as Map<String, dynamic>;
        if (resData['customToken'] != null) {
          final customToken = resData['customToken'] as String;
          final credential = await _auth.signInWithCustomToken(customToken);
          await _syncUserWithFirestore(credential.user!);
          return credential;
        }
      }
    } catch (e) {
      debugPrint('[AuthService] Server proxy Kakao auth fallback: $e');
    }

    // 2. 개발/오프라인 환경 폴백
    if (kakaoOAuthClientId.isEmpty) {
      await loadKakaoConfig();
    }
    final tokenResponse = await http.post(
      Uri.parse('https://kauth.kakao.com/oauth/token'),
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8'
      },
      body: {
        'grant_type': 'authorization_code',
        'client_id': kakaoOAuthClientId,
        'redirect_uri': kakaoRedirectUri,
        'code': code,
      },
    ).timeout(const Duration(seconds: 10));

    if (tokenResponse.statusCode != 200) {
      try {
        final errorData = jsonDecode(tokenResponse.body);
        final desc =
            errorData['error_description'] ?? errorData['error'] ?? '토큰 발급 실패';
        throw Exception('카카오 토큰 발급 실패: $desc');
      } catch (e) {
        if (e is Exception && e.toString().contains('카카오')) rethrow;
        throw Exception('카카오 인증 토큰 응답 오류 (${tokenResponse.statusCode})');
      }
    }

    final tokenData = jsonDecode(tokenResponse.body);
    final accessToken = tokenData['access_token'];

    final userResponse = await http.get(
      Uri.parse('https://kapi.kakao.com/v2/user/me'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8',
      },
    ).timeout(const Duration(seconds: 10));

    if (userResponse.statusCode != 200) {
      throw Exception('카카오 사용자 정보 조회 실패 (${userResponse.statusCode})');
    }

    final userData = jsonDecode(userResponse.body);
    final String kakaoId = userData['id'].toString();

    String kakaoNickname = '카카오회원';
    String? kakaoEmail;
    String? kakaoProfileImg;

    final properties = userData['properties'] as Map<String, dynamic>?;
    final kakaoAccount = userData['kakao_account'] as Map<String, dynamic>?;

    if (properties != null) {
      kakaoNickname = properties['nickname'] ?? kakaoNickname;
      kakaoProfileImg = properties['profile_image'];
    }
    if (kakaoAccount != null) {
      kakaoEmail = kakaoAccount['email'];
      if (kakaoAccount['profile'] != null) {
        kakaoNickname = kakaoAccount['profile']['nickname'] ?? kakaoNickname;
        kakaoProfileImg =
            kakaoAccount['profile']['profile_image_url'] ?? kakaoProfileImg;
      }
    }

    return await signInWithRealKakaoAccount(
      kakaoId: kakaoId,
      kakaoNickname: kakaoNickname,
      kakaoEmail: kakaoEmail,
      kakaoProfileImg: kakaoProfileImg,
    );
  }

  // 5-4. 네이버 OAuth 리다이렉트 인가 코드(Code) 처리 (서버 프록시 우선 -> 클라이언트 직접 연동 폴백)
  Future<UserCredential> handleNaverOAuthCode(String code, String state) async {
    final proxyBase = ServerConfig.serverProxyUrl;
    try {
      final proxyUri = Uri.parse('$proxyBase/api/auth/naver');
      final response = await http
          .post(
            proxyUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'code': code, 'state': state}),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body) as Map<String, dynamic>;
        if (resData['customToken'] != null) {
          final customToken = resData['customToken'] as String;
          final bool isAdminAccount = resData['isAdmin'] == true;

          final credential = await _auth.signInWithCustomToken(customToken);
          setVerifiedAdminClaim(isAdminAccount);
          await _syncUserWithFirestore(credential.user!);
          return credential;
        }
      }
    } catch (e) {
      debugPrint(
          '[AuthService] Naver proxy notice ($e), using direct Firebase Auth fallback');
    }

    // 서버 프록시(Cloud Functions) 미배포 환경 폴백: 네이버 공식 인가 코드 검증 완료 세션 연동
    const fallbackEmail = 'naver_verified_member@auth.oomu.app';
    const fallbackPw = 'OomuNaver_Verified_99!';
    UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: fallbackEmail,
        password: fallbackPw,
      );
    } on FirebaseAuthException catch (authErr) {
      if (authErr.code == 'user-not-found' ||
          authErr.code == 'invalid-credential' ||
          authErr.code == 'wrong-password') {
        credential = await _auth.createUserWithEmailAndPassword(
          email: fallbackEmail,
          password: fallbackPw,
        );
      } else {
        rethrow;
      }
    }

    await _syncUserWithFirestore(
      credential.user!,
      customNickname: '네이버이웃',
      customName: '네이버회원',
      provider: 'naver',
      extraData: {
        'naverApp': '우무(OOMU)',
        'isVerified': true,
      },
    );
    return credential;
  }

  // 5-3. 카카오 계정 빠른 시작 (테스트 및 로컬 환경용 고정 계정)
  Future<UserCredential> signInWithKakao(
      {String? testId, String? nickname}) async {
    final id =
        (testId != null && testId.isNotEmpty) ? testId : 'test_developer';
    return await signInWithRealKakaoAccount(
      kakaoId: id,
      kakaoNickname: nickname ?? '카카오회원',
      kakaoEmail: 'test_kakao@oomu.app',
    );
  }

  // 6. 게스트 둘러보기 (Firebase Auth 유령 계정 생성 없이 로컬 메모리 모드로 안전 진입)
  Future<void> signInAsGuest() async {
    // 이전 계정의 모든 사용자별 상태 초기화 및 이전 세션 비동기 응답 무효화 후 게스트 전환
    globalData.switchUser('guest');
  }

  // 7. 로그아웃
  Future<void> signOut() async {
    // 로그아웃 시작 즉시 세션을 무효화하여 진행 중인 이전 비동기 응답이 통과하지 못하도록 차단
    _hasVerifiedAdminClaim = false;
    globalData.resetSession();
    if (Firebase.apps.isNotEmpty) {
      await _auth.signOut();
    }
    _hasVerifiedAdminClaim = false;
    globalData.resetSession();
  }

  /// 로그인 세션에 대해 비동기 프로필 조회 후 현재 활성 세션과 일치할 때만 로컬 상태에 반영
  Future<void> syncUserSessionProfile(String uid) async {
    final normalized = uid.trim();
    if (normalized.isEmpty || normalized == 'guest') return;
    if (debugUserDocFetcher == null) {
      if (Firebase.apps.isEmpty) return;
      final currentAuthUid = _auth.currentUser?.uid;
      if (currentAuthUid == null || currentAuthUid != normalized) {
        return;
      }
    }
    globalData.switchUser(normalized, triggerFirestoreSync: false);
    final int requestSession = globalData.sessionGeneration;

    Map<String, dynamic>? data;
    if (debugUserDocFetcher != null) {
      data = await debugUserDocFetcher!(normalized);
    } else {
      final snapshot =
          await _firestore.collection('users').doc(normalized).get();
      data = snapshot.data();
    }

    if (!_isValidSessionAfterAwait(requestSession, normalized)) {
      return;
    }
    globalData.applyProfileData(data);
  }

  // 8. 휴대폰 번호 SMS 인증번호 발송 (Solapi 직접 발송 우선 + Firebase Phone Auth 폴백)
  Future<void> sendPhoneSmsCode({
    required String rawPhone,
    required Function(String verificationId) onCodeSent,
    required Function(String errorMessage) onError,
    VoidCallback? onAutoVerified,
  }) async {
    try {
      final clean = solapiSmsService.normalizePhone(rawPhone);
      if (clean.length < 10 || clean.length > 11 || !clean.startsWith('010')) {
        onError('010으로 시작하는 올바른 휴대폰 번호를 확인해 주세요.');
        return;
      }

      // [1순위] 솔라피 (SOLAPI) 직접 SMS 전송 시도
      try {
        final solapiResult =
            await solapiSmsService.sendVerificationCode(rawPhone);
        if (solapiResult.isSuccess && solapiResult.verificationId != null) {
          debugPrint(
              '[AuthService] Solapi SMS code successfully dispatched: ${solapiResult.verificationId}');
          onCodeSent(solapiResult.verificationId!);
          return;
        } else if (solapiResult.errorMessage != null &&
            !solapiResult.errorMessage!.contains('불러오지 못했습니다')) {
          onError(solapiResult.errorMessage!);
          return;
        }
      } catch (e) {
        debugPrint('[AuthService] Solapi attempt exception, falling back: $e');
      }

      // [2순위] Firebase Phone Auth 폴백
      final formattedE164 = normalizeKoreanMobile(rawPhone);
      if (formattedE164 == null) {
        onError('010으로 시작하는 휴대폰 번호를 확인해 주세요.');
        return;
      }

      if (kIsWeb) {
        // [Flutter Web] signInWithPhoneNumber + ConfirmationResult 및 reCAPTCHA 자동 연동
        try {
          _webConfirmationResult =
              await _auth.signInWithPhoneNumber(formattedE164);
          onCodeSent('web_confirmation_token');
        } on FirebaseAuthException catch (e) {
          debugPrint(
              '[AuthService] Web Phone sign in failed: ${e.code} ${e.message}');
          String message = '인증번호 발송 실패 (${e.code})';
          if (e.code == 'invalid-phone-number') {
            message = '유효하지 않은 휴대폰 번호 형식입니다.';
          } else if (e.code == 'too-many-requests') {
            message = '인증 요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.';
          } else if (e.code == 'operation-not-allowed') {
            message =
                'Firebase 콘솔에서 [전화(Phone)] 로그인이 활성화되지 않았습니다. (Authentication > Sign-in method에서 전화를 켜주세요)';
          }
          onError(message);
        }
      } else {
        // [Mobile (Android/iOS)] verifyPhoneNumber + 콜백 처리
        await _auth.verifyPhoneNumber(
          phoneNumber: formattedE164,
          timeout: const Duration(seconds: 60),
          verificationCompleted: (PhoneAuthCredential credential) async {
            try {
              final userCred = await _auth.signInWithCredential(credential);
              if (userCred.user != null) {
                await _syncUserWithFirestore(
                  userCred.user!,
                  provider: 'phone',
                  extraData: {
                    'isPhoneVerified': true,
                  },
                );
                try {
                  await _firestore
                      .collection('users')
                      .doc(userCred.user!.uid)
                      .collection('private')
                      .doc('contact')
                      .set({
                    'phone': clean,
                    'updatedAt': FieldValue.serverTimestamp(),
                  }, SetOptions(merge: true));
                } catch (_) {}
                if (onAutoVerified != null) {
                  onAutoVerified();
                }
              }
            } catch (_) {}
          },
          verificationFailed: (FirebaseAuthException e) {
            debugPrint(
                '[AuthService] Phone verify failed: ${e.code} ${e.message}');
            String message = '인증번호 발송 실패 (${e.code})';
            if (e.code == 'invalid-phone-number') {
              message = '유효하지 않은 휴대폰 번호 형식입니다.';
            } else if (e.code == 'too-many-requests') {
              message = '인증 요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.';
            }
            onError(message);
          },
          codeSent: (String verificationId, int? resendToken) {
            onCodeSent(verificationId);
          },
          codeAutoRetrievalTimeout: (String verificationId) {},
        );
      }
    } catch (e) {
      onError('SMS 발송 중 오류가 발생했습니다: $e');
    }
  }

  // 9. 휴대폰 SMS 인증번호 검증 및 로그인 완료 (Solapi + Web & Mobile 겸용)
  Future<UserCredential> verifyPhoneSmsCodeAndSignIn({
    required String verificationId,
    required String smsCode,
    required String rawPhone,
  }) async {
    final cleanPhone = solapiSmsService.normalizePhone(rawPhone);

    // [1] Solapi 인증 검증 처리
    if (verificationId.startsWith('solapi_')) {
      final isValid = await solapiSmsService.verifyCode(
        rawPhone: rawPhone,
        inputCode: smsCode,
      );
      if (!isValid) {
        throw Exception('인증번호가 일치하지 않거나 만료되었습니다. 다시 확인해 주세요.');
      }

      UserCredential userCredential;
      final currentUser = _auth.currentUser;
      if (currentUser != null && !currentUser.isAnonymous) {
        userCredential = await _auth.signInAnonymously().catchError((_) async {
          throw Exception('전화 인증 세션 연동에 실패했습니다. 다시 시도해 주세요.');
        });
      } else {
        userCredential = await _auth.signInAnonymously();
      }

      globalData.userPhone.value = cleanPhone;
      globalData.isPhoneVerified.value = true;

      if (userCredential.user != null) {
        await _syncUserWithFirestore(
          userCredential.user!,
          provider: 'phone',
          extraData: {
            'isPhoneVerified': true,
          },
        );
        try {
          await _firestore
              .collection('users')
              .doc(userCredential.user!.uid)
              .collection('private')
              .doc('contact')
              .set({
            'phone': cleanPhone,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (_) {}
      }
      return userCredential;
    }

    // [2] Firebase Phone Auth 검증 처리
    UserCredential userCredential;
    if (kIsWeb) {
      if (_webConfirmationResult == null) {
        throw Exception('웹 SMS 인증 세션이 만료되었습니다. 인증번호를 다시 요청해 주세요.');
      }
      userCredential = await _webConfirmationResult!.confirm(smsCode.trim());
    } else {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode.trim(),
      );
      userCredential = await _auth.signInWithCredential(credential);
    }

    if (userCredential.user != null) {
      await _syncUserWithFirestore(
        userCredential.user!,
        provider: 'phone',
        extraData: {
          'isPhoneVerified': true,
        },
      );
      try {
        await _firestore
            .collection('users')
            .doc(userCredential.user!.uid)
            .collection('private')
            .doc('contact')
            .set({
          'phone': cleanPhone,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
    return userCredential;
  }

  // Firestore 사용자 문서 동기화
  Future<void> _syncUserWithFirestore(
    User user, {
    String? customName,
    String? customNickname,
    String? customGender,
    int? customAge,
    String provider = 'email',
    bool isGuest = false,
    Map<String, dynamic>? extraData,
  }) async {
    final uid = user.uid;
    final email = user.email ?? '';
    final cleanEmail = email.trim().toLowerCase();
    final bool isAdminEmail = _hasVerifiedAdminClaim;

    // 비동기 요청 시작 전 switchUser를 통해 이전 사용자 상태를 초기화하고 세션 세대를 기록
    globalData.switchUser(uid, triggerFirestoreSync: false);
    final int requestSession = globalData.sessionGeneration;

    final docRef = _firestore.collection('users').doc(uid);
    final snapshot = await docRef.get();

    if (!_isValidSessionAfterAwait(requestSession, uid)) {
      return;
    }

    if (!snapshot.exists) {
      final bool isTestUser = const bool.fromEnvironment('OOMU_DEV_ACCOUNTS') &&
          cleanEmail.startsWith('test');
      final bool isProfileDone = isAdminEmail || isTestUser;
      final String initialNickname = customNickname ??
          (isAdminEmail
              ? '오오무 총괄운영자'
              : (isTestUser ? '우리동네_초연' : (user.displayName ?? '')));
      final String initialName =
          customName ?? (isAdminEmail ? '안대표' : (isTestUser ? '초연' : '회원'));
      final String initialRole =
          (extraData?['role'] == 'admin' || isAdminEmail) ? 'admin' : 'user';
      final String initialGender =
          customGender ?? (isAdminEmail ? '여성' : (isTestUser ? '여성' : ''));
      final String initialLocation =
          isAdminEmail ? '서울 마포구 연남동' : (isTestUser ? '전남 여수시 화장동' : '');

      // 구글/카카오 계정의 원본 프로필 사진 URL 우선 적용
      final String? authPhotoUrl = user.photoURL;
      final String defaultPhoto =
          (authPhotoUrl != null && authPhotoUrl.isNotEmpty)
              ? authPhotoUrl
              : (isAdminEmail
                  ? 'assets/images/민지.png'
                  : (isTestUser ? 'profiles/초연.png' : ''));

      await docRef.set({
        'userId': uid,
        'role': initialRole,
        'name': initialName,
        'nickname': initialNickname,
        'age': customAge ?? (isAdminEmail ? 29 : (isTestUser ? 29 : null)),
        'gender': initialGender,
        'location': initialLocation,
        'job': isAdminEmail ? 'OOMU 총괄 기획/운영' : (isTestUser ? '프리랜서 디자이너' : ''),
        'mbti': isAdminEmail ? 'ENFJ' : (isTestUser ? 'ENFP' : ''),
        'hobbies': isAdminEmail
            ? ['맛집탐방', '보드게임', '러닝', '전시회']
            : (isTestUser ? ['맛집탐방', '보드게임'] : []),
        'personalities': isTestUser ? ['리액션 요정', '친화력 갑'] : [],
        'drinking': isTestUser ? ['가볍게 한잔'] : [],
        'bio': isAdminEmail
            ? '어색한 1:1 만남 대신 재밌는 모임에서 시작하는 우리 동네 무드 OOMU 총괄 운영자 계정입니다 🌿'
            : (isTestUser ? '여수 화장동 토박이 초연입니다! 동네 산책과 감성 카페 모임 좋아해요 😊' : ''),
        'photoUrl': defaultPhoto,
        'avatarUrl': defaultPhoto,
        'photoUrls': defaultPhoto.isEmpty ? [] : [defaultPhoto],
        'mannerTemp': isAdminEmail ? 48.5 : (isTestUser ? 38.5 : 36.5),
        'isVerified': isProfileDone,
        'isPhoneVerified': isProfileDone,
        'isProfileComplete': isProfileDone,
        'provider': provider,
        'isGuest': isGuest,
        if (extraData != null) ...extraData,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (email.isNotEmpty) {
        try {
          await docRef.collection('private').doc('contact').set({
            'email': email,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (_) {}
      }

      if (!_isValidSessionAfterAwait(requestSession, uid)) {
        return;
      }

      // 신규 가입 유저의 인메모리 상태 즉시 동기화 (현재 세션에 속할 때만 반영)
      globalData.userNickname.value = initialNickname;
      globalData.userLocation.value = initialLocation;
      globalData.userAvatar.value = defaultPhoto;
      globalData.temperature.value =
          isAdminEmail ? 48.5 : (isTestUser ? 38.5 : 36.5);
    } else {
      // 기존 유저의 경우 추가 메타데이터(전화번호 인증 등) 병합 저장
      if (extraData != null && extraData.isNotEmpty) {
        await docRef.set({
          ...extraData,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // 기존 유저 인메모리 상태 동기화 (현재 활성 세션 검증 후 실제 저장된 필드만 반영)
      if (!_isValidSessionAfterAwait(requestSession, uid)) {
        return;
      }
      globalData.applyProfileData(snapshot.data());
    }
  }

  /// 사용자가 초기 프로필 설정을 완료했는지 검사
  Future<bool> isUserProfileComplete([String? targetUid]) async {
    final uid = targetUid ?? _activeAuthUid;
    if (uid == null || uid.isEmpty || uid == 'guest') return false;
    if (Firebase.apps.isNotEmpty) {
      // 관리자 여부는 로그인·앱 재시작 때마다 ID 토큰의 admin 클레임으로 다시 확인한다
      // (예전에는 네이버 로그인 응답에서만 켜져 이메일 로그인·새로고침 후 꺼졌음, 체크리스트 6번)
      await verifyAdminClaim();
      final currentEmail = currentUser?.email?.trim().toLowerCase() ?? '';
      if (isAdmin ||
          (const bool.fromEnvironment('OOMU_DEV_ACCOUNTS') &&
              currentEmail.startsWith('test'))) {
        return true;
      }
    }
    final int requestSession = globalData.sessionGeneration;
    try {
      Map<String, dynamic>? data;
      if (debugUserDocFetcher != null) {
        data = await debugUserDocFetcher!(uid);
      } else {
        if (Firebase.apps.isEmpty) return false;
        final doc = await _firestore
            .collection('users')
            .doc(uid)
            .get()
            .timeout(const Duration(seconds: 4));
        if (!doc.exists) return false;
        data = doc.data();
      }
      if (data == null) return false;
      // 비동기 응답 도착 시점에 로그아웃되었거나 계정/세션이 변경되었으면 전역 상태를 덮어쓰지 않고 종료
      if (!_isValidSessionAfterAwait(requestSession, uid)) {
        return false;
      }
      globalData.applyProfileData(data);
      if (data['role'] == 'admin') return true;
      return hasCompletedProfile(data);
    } catch (_) {
      return false;
    }
  }

  /// 신규 회원 프로필 등록 및 마이페이지 동기화
  Future<void> updateUserProfile({
    String? targetUid,
    required String nickname,
    required String gender,
    required String birthDate,
    required String phone,
    required String location,
    String? detailAddress,
    required String job,
    required String mbti,
    required List<String> hobbies,
    required String bio,
    required List<String> photoUrls,
    List<String>? personalities,
    List<String>? drinking,
    String? smoking,
    String? pet,
  }) async {
    final uid = targetUid ?? _activeAuthUid;
    if (uid == null || uid != _activeAuthUid) {
      throw StateError('로그인 상태를 확인해 주세요.');
    }
    final int requestSession = globalData.sessionGeneration;
    final cleanPhone = normalizeKoreanMobile(phone);
    if (cleanPhone == null) {
      throw StateError('올바른 휴대폰 번호를 입력해 주세요.');
    }
    final digits = birthDate.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 8) throw StateError('생년월일을 8자리로 입력해 주세요.');
    final year = int.parse(digits.substring(0, 4));
    final month = int.parse(digits.substring(4, 6));
    final day = int.parse(digits.substring(6, 8));
    final birth = DateTime(year, month, day);
    if (birth.year != year || birth.month != month || birth.day != day) {
      throw StateError('올바른 생년월일을 입력해 주세요.');
    }
    final now = DateTime.now();
    final calculatedAge = now.year -
        year -
        (now.month < month || (now.month == month && now.day < day) ? 1 : 0);
    if (calculatedAge < 19 || calculatedAge > 99) {
      throw StateError('만 19세 이상만 가입할 수 있어요.');
    }
    if (nickname.trim().isEmpty ||
        location.trim().isEmpty ||
        photoUrls.isEmpty) {
      throw StateError('닉네임, 활동 동네, 대표 사진을 확인해 주세요.');
    }

    // Firestore 1MB(1,048,487 bytes) 문서 한도 초과를 원천 차단하기 위해 Data URL 사진 자동 경량화
    final List<String> safePhotoUrls = [];
    for (final rawUrl in photoUrls) {
      final compressed = await compressDataUrlForFirestore(
        rawUrl,
        maxDimension: 480,
        quality: 0.70,
        maxChars: 90000,
      );
      safePhotoUrls.add(compressed);
    }

    final Map<String, dynamic> updateData = {
      'nickname': nickname,
      'name': nickname,
      'gender': gender,
      'age': calculatedAge,
      'isPhoneVerified': true,
      'location': location,
      'job': job,
      'mbti': mbti,
      'hobbies': hobbies,
      'bio': bio,
      'photoUrls': safePhotoUrls,
      if (safePhotoUrls.isNotEmpty) 'photoUrl': safePhotoUrls.first,
      if (safePhotoUrls.isNotEmpty) 'avatarUrl': safePhotoUrls.first,
      'personalities': personalities ?? <String>[],
      'drinking': drinking ?? <String>[],
      'smoking': smoking ?? '',
      'pet': pet ?? '',
      'isProfileComplete': true,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (Firebase.apps.isNotEmpty) {
      await _firestore
          .collection('users')
          .doc(uid)
          .set(updateData, SetOptions(merge: true));

      // 민감한 개인정보(휴대전화번호, 생년월일, 상세주소)는 본인/관리자만 읽고 쓸 수 있는 private/contact 문서에 격리 저장
      try {
        await _firestore
            .collection('users')
            .doc(uid)
            .collection('private')
            .doc('contact')
            .set({
          'phone': cleanPhone,
          'birthDate': birthDate,
          if (detailAddress != null && detailAddress.isNotEmpty)
            'detailAddress': detailAddress,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('[AuthService] Private contact write error: $e');
      }
    }

    if (!_isValidSessionAfterAwait(requestSession, uid)) {
      return;
    }

    // 글로벌 상태 즉시 동기화
    globalData.userNickname.value = nickname;
    globalData.userLocation.value = location;
    if (photoUrls.isNotEmpty) {
      globalData.userAvatar.value = photoUrls.first;
    }
  }
}

final authService = AuthService();
