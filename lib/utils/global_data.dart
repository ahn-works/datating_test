import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'contact_block_sync.dart' show forgetContactBlocks;
import 'report_state.dart';
import 'app_messenger.dart' show showSaveFailedToast;
import 'optimistic_save.dart';

class GlobalData {
  static final GlobalData _instance = GlobalData._internal();
  factory GlobalData() => _instance;
  GlobalData._internal();

  // 사용자별 활동 지표 (미설정 초기값: 0.0 / 0 / 빈 리스트)
  final ValueNotifier<double> temperature = ValueNotifier<double>(0.0);
  final ValueNotifier<double> rating = ValueNotifier<double>(0.0);
  final ValueNotifier<int> reviewCount = ValueNotifier<int>(0);
  final ValueNotifier<List<Map<String, dynamic>>> recentReviews =
      ValueNotifier<List<Map<String, dynamic>>>([]);

  // 현재 활성 사용자 ID (미로그인/초기화 시 빈 문자열)
  final ValueNotifier<String> currentUserId = ValueNotifier<String>('');
  String get activeUserId => currentUserId.value;
  bool get isGuest => activeUserId.trim().isEmpty || activeUserId.trim() == 'guest';

  // 프로필 설정 건너뛰기 플래그 (온보딩 도중 '홈으로 이동' 선택 시 홈으로 직행)
  final ValueNotifier<bool> isProfileSetupSkipped = ValueNotifier<bool>(false);
  bool get skipProfileSetup => isProfileSetupSkipped.value;
  void setSkipProfileSetup(bool skip) {
    isProfileSetupSkipped.value = skip;
  }

  // 세션 세대 카운터 (로그아웃 후 동일 계정 재로그인 시에도 이전 세션 비동기 응답을 차단)
  int _sessionGeneration = 0;
  int get sessionGeneration => _sessionGeneration;

  // 비동기 프로필 응답 레이스 컨디션 차단용 세대 카운터 및 테스트용 주입 훅
  int _syncGeneration = 0;
  Future<Map<String, dynamic>?> Function(String uid)? debugProfileFetcher;

  bool isActiveSession(int sessionGen, String uid) {
    return uid.isNotEmpty &&
        uid != 'guest' &&
        _sessionGeneration == sessionGen &&
        currentUserId.value == uid;
  }

  void switchUser(String uid, {bool triggerFirestoreSync = true}) {
    final normalized = uid.trim();
    if (normalized.isEmpty) {
      resetSession();
      return;
    }
    if (normalized == 'guest') {
      resetSession();
      currentUserId.value = 'guest';
      return;
    }
    if (currentUserId.value == normalized) return;
    // 계정 전환 즉시 이전 계정의 모든 사용자별 상태를 미설정으로 초기화하고 이전 세션 응답 무효화
    resetSession();
    currentUserId.value = normalized;
    if (triggerFirestoreSync) {
      syncUserProfileFromFirestore(normalized);
    }
  }

  void resetSession() {
    _sessionGeneration++;
    _syncGeneration++;
    currentUserId.value = '';
    userAvatar.value = '';
    userLocation.value = '';
    userNickname.value = '';
    userRole.value = 'user';
    userName.value = '';
    userAge.value = 0;
    userGender.value = '';
    userBio.value = '';
    userJob.value = '';
    userMbti.value = '';
    userSmoking.value = '';
    userPet.value = '';
    userHobbies.value = [];
    userPersonalities.value = [];
    userDrinking.value = [];
    userPhotos.value = [];
    userPhone.value = '';
    isPhoneVerified.value = false;
    temperature.value = 0.0;
    rating.value = 0.0;
    reviewCount.value = 0;
    joinedMeetupsCount.value = 0;
    myPostsCount.value = 0;
    recentReviews.value = [];
    savedMeetups.value = [];
    blockedUsers.value = [];
    blockedUids.value = [];
    blockedAcquaintancePhones.value = [];
    hiddenPostIds.value = [];
    reportHistory.value = [];
    isProfileSetupSkipped.value = false;
  }

  static List<String> _parseList(dynamic v) {
    if (v is List) {
      return v
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (v is String && v.trim().isNotEmpty) {
      return [v.trim()];
    }
    return <String>[];
  }

  void applyProfileData(Map<String, dynamic>? data) {
    if (data == null) return;
    final loc = (data['location'] ?? data['address'])?.toString().trim();
    if (loc != null && loc.isNotEmpty) {
      userLocation.value = loc;
    }
    final nick = (data['nickname'] as String?)?.trim();
    if (nick != null && nick.isNotEmpty) {
      userNickname.value = nick;
    }
    final r = data['role']?.toString().trim();
    if (r != null && r.isNotEmpty) {
      userRole.value = r;
    }
    final nm = (data['name'] as String?)?.trim();
    if (nm != null && nm.isNotEmpty) {
      userName.value = nm;
    }
    final rawAge = data['age'];
    if (rawAge is int && rawAge > 0) {
      userAge.value = rawAge;
    } else if (rawAge != null) {
      final parsedAge = int.tryParse(rawAge.toString().trim());
      if (parsedAge != null && parsedAge > 0) {
        userAge.value = parsedAge;
      }
    }
    final g = data['gender']?.toString().trim();
    if (g != null && g.isNotEmpty) {
      userGender.value = g;
    }
    final b = data['bio']?.toString().trim();
    if (b != null && b.isNotEmpty) {
      userBio.value = b;
    }
    final j = data['job']?.toString().trim();
    if (j != null && j.isNotEmpty) {
      userJob.value = j;
    }
    final m = data['mbti']?.toString().trim();
    if (m != null && m.isNotEmpty) {
      userMbti.value = m;
    }
    final sm = data['smoking']?.toString().trim();
    if (sm != null && sm.isNotEmpty) {
      userSmoking.value = sm;
    }
    final pt = data['pet']?.toString().trim();
    if (pt != null && pt.isNotEmpty) {
      userPet.value = pt;
    }
    final hobbies = _parseList(data['hobbies'] ?? data['interests']);
    if (hobbies.isNotEmpty) {
      userHobbies.value = hobbies;
    }
    final personalities = _parseList(data['personalities']);
    if (personalities.isNotEmpty) {
      userPersonalities.value = personalities;
    }
    final drinking = _parseList(data['drinking']);
    if (drinking.isNotEmpty) {
      userDrinking.value = drinking;
    }
    final avatar = (data['photoUrl'] ??
            data['profileImage'] ??
            data['avatarUrl'] ??
            data['authorAvatar'])
        ?.toString()
        .trim();
    if (avatar != null && avatar.isNotEmpty) {
      userAvatar.value = avatar;
    }
    final photos = _parseList(data['photoUrls']);
    if (photos.isNotEmpty) {
      userPhotos.value = photos;
    } else if (avatar != null && avatar.isNotEmpty) {
      userPhotos.value = [avatar];
    }
    final rawTemp = data['mannerTemp'] ?? data['manner'] ?? data['temperature'];
    if (rawTemp is num && rawTemp.toDouble() > 0) {
      temperature.value = rawTemp.toDouble();
    } else if (rawTemp is String) {
      final parsed = double.tryParse(rawTemp);
      if (parsed != null && parsed > 0) {
        temperature.value = parsed;
      }
    }
    if (data['reviewCount'] is num) {
      reviewCount.value = (data['reviewCount'] as num).toInt();
    } else if (data['reviewsCount'] is num) {
      reviewCount.value = (data['reviewsCount'] as num).toInt();
    } else if (data['reviews'] is List) {
      reviewCount.value = (data['reviews'] as List).length;
    }
    if (data['joinedMeetupsCount'] is num) {
      joinedMeetupsCount.value = (data['joinedMeetupsCount'] as num).toInt();
    } else if (data['joinedMeetupIds'] is List) {
      joinedMeetupsCount.value = (data['joinedMeetupIds'] as List).length;
    } else if (data['tripCount'] is num) {
      joinedMeetupsCount.value = (data['tripCount'] as num).toInt();
    }
    if (data['myPostsCount'] is num) {
      myPostsCount.value = (data['myPostsCount'] as num).toInt();
    } else if (data['postCount'] is num) {
      myPostsCount.value = (data['postCount'] as num).toInt();
    }
    if (data['savedMeetups'] is List && (data['savedMeetups'] as List).isNotEmpty) {
      savedMeetups.value = dropRecentlyUnliked((data['savedMeetups'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((m) => (m['title'] ?? '').toString() != '찜한 모임')
          .toList());
    } else if (data['savedMeetupIds'] is List && (data['savedMeetupIds'] as List).isNotEmpty) {
      savedMeetups.value = dropRecentlyUnliked((data['savedMeetupIds'] as List)
          .map((id) => <String, dynamic>{'id': id.toString(), '_pending': true})
          .toList());
    }
    if (data['blockedUsers'] is List) {
      blockedUsers.value = (data['blockedUsers'] as List)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (data['blockedUids'] is List) {
      blockedUids.value = (data['blockedUids'] as List)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (data['blockedPhones'] is List) {
      blockedAcquaintancePhones.value = (data['blockedPhones'] as List)
          .whereType<Map>()
          .map((e) => <String, String>{
                'name': (e['name'] ?? '지인').toString(),
                'phone': (e['phone'] ?? '').toString(),
              })
          .where((m) => m['phone']!.isNotEmpty)
          .toList();
    }
    final phone = (data['phone'] ?? data['phoneNumber'] ?? data['contactPhone'])
        ?.toString()
        .trim();
    if (phone != null && phone.isNotEmpty) {
      userPhone.value = phone;
    }
    if (data['isPhoneVerified'] is bool) {
      isPhoneVerified.value = data['isPhoneVerified'] as bool;
    } else if (data['isVerified'] is bool) {
      isPhoneVerified.value = data['isVerified'] as bool;
    }
  }

  Future<void> syncUserProfileFromFirestore(String uid) async {
    if (uid.isEmpty || uid == 'guest') return;
    final int requestSession = _sessionGeneration;
    final int requestGeneration = ++_syncGeneration;
    try {
      Map<String, dynamic>? data;
      if (debugProfileFetcher != null) {
        data = await debugProfileFetcher!(uid);
      } else {
        if (Firebase.apps.isEmpty) return;
        final doc =
            await FirebaseFirestore.instance.collection('users').doc(uid).get();
        data = doc.data();
      }
      // 대기 중 로그아웃되었거나 다른 계정/새 세션으로 전환된 경우 이전 비동기 응답을 즉시 폐기
      if (!isActiveSession(requestSession, uid) ||
          requestGeneration != _syncGeneration) {
        return;
      }
      applyProfileData(data);
      if (debugProfileFetcher == null && Firebase.apps.isNotEmpty) {
        try {
          final stateDoc = await FirebaseFirestore.instance
              .collection('user_states')
              .doc(uid)
              .get();
          if (isActiveSession(requestSession, uid) &&
              requestGeneration == _syncGeneration &&
              stateDoc.exists) {
            final stateData = stateDoc.data();
            if (stateData?['blockedUids'] is List) {
              blockedUids.value = (stateData!['blockedUids'] as List)
                  .map((e) => e.toString())
                  .where((e) => e.isNotEmpty)
                  .toList();
            }
            if (stateData?['blockedPhones'] is List) {
              blockedAcquaintancePhones.value =
                  (stateData!['blockedPhones'] as List)
                      .whereType<Map>()
                      .map((e) => <String, String>{
                            'name': (e['name'] ?? '지인').toString(),
                            'phone': (e['phone'] ?? '').toString(),
                          })
                      .where((m) => m['phone']!.isNotEmpty)
                      .toList();
            }
            // #245: 신고로 숨긴 것·신고 내역도 같이 불러온다.
            applyReportState(stateData);
          }
        } catch (e) {
          debugPrint('[GlobalData] user_states 불러오기 실패: $e');
        }
      }
      final rawIds = data?['savedMeetupIds'];
      if (rawIds is List && rawIds.isNotEmpty) {
        final ids = rawIds
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .take(30)
            .toList();
        await _resolveSavedMeetupDocs(
          uid: uid,
          ids: ids,
          requestSession: requestSession,
          requestGeneration: requestGeneration,
        );
      }
    } catch (e) {
      debugPrint('[GlobalData] syncUserProfileFromFirestore error: $e');
    }
  }

  Future<void> refreshSavedMeetups({bool retried = false}) async {
    final uid = activeUserId.trim();
    if (!_canSyncUserDoc) return;
    final int requestSession = _sessionGeneration;
    try {
      final userDoc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (!isActiveSession(requestSession, uid)) return;
      final rawIds = userDoc.data()?['savedMeetupIds'];
      final ids = (rawIds is List)
          ? rawIds
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .take(30)
              .toList()
          : savedMeetups.value
              .map((m) => (m['id'] ?? '').toString())
              .where((id) => id.isNotEmpty)
              .toList();
      if (ids.isEmpty) {
        savedMeetups.value = [];
        return;
      }
      await _resolveSavedMeetupDocs(
        uid: uid,
        ids: ids,
        requestSession: requestSession,
      );
      if (!retried &&
          savedMeetups.value.any((m) => m['_pending'] == true)) {
        await refreshSavedMeetups(retried: true);
      }
    } catch (e) {
      debugPrint('[GlobalData] refreshSavedMeetups error: $e');
    }
  }

  Future<void> _resolveSavedMeetupDocs({
    required String uid,
    required List<String> ids,
    required int requestSession,
    int? requestGeneration,
  }) async {
    final List<Map<String, dynamic>> loadedMeetups = [];
    final List<String> orphanIds = [];
    for (final mId in ids) {
      try {
        final mDoc = await FirebaseFirestore.instance
            .collection('meetups')
            .doc(mId)
            .get();
        if (mDoc.exists && mDoc.data() != null) {
          loadedMeetups.add({...mDoc.data()!, 'id': mDoc.id});
        } else {
          orphanIds.add(mId);
        }
      } catch (_) {
        loadedMeetups.add({'id': mId, '_pending': true});
      }
    }
    if (!isActiveSession(requestSession, uid)) return;
    if (requestGeneration != null && requestGeneration != _syncGeneration) {
      return;
    }
    savedMeetups.value = dropRecentlyUnliked(loadedMeetups);
    if (orphanIds.isNotEmpty && _canSyncUserDoc) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'savedMeetupIds': FieldValue.arrayRemove(orphanIds),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

  // 사용자 프로필 및 위치 (미설정 상태: 빈 문자열 / 0 / 빈 리스트)
  final ValueNotifier<String> userAvatar = ValueNotifier<String>('');
  final ValueNotifier<String> userLocation = ValueNotifier<String>('');
  final ValueNotifier<String> userNickname = ValueNotifier<String>('');
  final ValueNotifier<String> userRole = ValueNotifier<String>('user');
  final ValueNotifier<String> userName = ValueNotifier<String>('');
  final ValueNotifier<int> userAge = ValueNotifier<int>(0);
  final ValueNotifier<String> userGender = ValueNotifier<String>('');
  final ValueNotifier<String> userBio = ValueNotifier<String>('');
  final ValueNotifier<String> userJob = ValueNotifier<String>('');
  final ValueNotifier<String> userMbti = ValueNotifier<String>('');
  final ValueNotifier<String> userSmoking = ValueNotifier<String>('');
  final ValueNotifier<String> userPet = ValueNotifier<String>('');
  final ValueNotifier<List<String>> userHobbies = ValueNotifier<List<String>>([]);
  final ValueNotifier<List<String>> userPersonalities = ValueNotifier<List<String>>([]);
  final ValueNotifier<List<String>> userDrinking = ValueNotifier<List<String>>([]);
  final ValueNotifier<List<String>> userPhotos = ValueNotifier<List<String>>([]);
  final ValueNotifier<String> userPhone = ValueNotifier<String>('');
  final ValueNotifier<bool> isPhoneVerified = ValueNotifier<bool>(false);
  final ValueNotifier<int> joinedMeetupsCount = ValueNotifier<int>(0);
  final ValueNotifier<int> myPostsCount = ValueNotifier<int>(0);

  // 내가 찜한 모임 (사용자별 상태)
  final ValueNotifier<List<Map<String, dynamic>>> savedMeetups =
      ValueNotifier<List<Map<String, dynamic>>>([]);

  // 알림 설정 상태 (앱 공통 설정 - 계정 전환 시 유지)
  final ValueNotifier<Map<String, bool>> notificationSettings =
      ValueNotifier<Map<String, bool>>({
    'joinApproval': true,
    'newChat': true,
    'secretMatch': true,
    'bombTimer': true,
    'marketing': false,
  });

  // UGC 차단 사용자 목록 (사용자별 상태 - 닉네임 기반)
  final ValueNotifier<List<String>> blockedUsers =
      ValueNotifier<List<String>>([]);

  // UGC 차단 사용자 목록 (사용자별 상태 - UID 기반 SSOT)
  final ValueNotifier<List<String>> blockedUids =
      ValueNotifier<List<String>>([]);

  // 연락처 지인 차단 목록 (사용자별 상태 - 이름 + 전화번호 해시/정규화)
  final ValueNotifier<List<Map<String, String>>> blockedAcquaintancePhones =
      ValueNotifier<List<Map<String, String>>>([]);

  static String normalizePhoneDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('82') && digits.length >= 11) {
      return '0${digits.substring(2)}';
    }
    return digits;
  }

  bool isPhoneBlocked(String? rawPhone) {
    if (rawPhone == null || rawPhone.trim().isEmpty) return false;
    final clean = normalizePhoneDigits(rawPhone);
    if (clean.isEmpty) return false;
    return blockedAcquaintancePhones.value
        .any((item) => normalizePhoneDigits(item['phone'] ?? '') == clean);
  }

  void addBlockedAcquaintancePhone({
    required String name,
    required String phone,
  }) {
    final cleanPhone = normalizePhoneDigits(phone);
    if (cleanPhone.length < 10) return;
    final cleanName = name.trim().isEmpty ? '연락처 지인' : name.trim();
    final current =
        List<Map<String, String>>.from(blockedAcquaintancePhones.value);
    if (current.any((e) => normalizePhoneDigits(e['phone'] ?? '') == cleanPhone)) {
      return;
    }
    current.insert(0, {'name': cleanName, 'phone': cleanPhone});
    blockedAcquaintancePhones.value = current;
    _syncBlockedPhonesToFirestore(current);
  }

  int addBulkBlockedAcquaintancePhones(List<Map<String, String>> items) {
    final current =
        List<Map<String, String>>.from(blockedAcquaintancePhones.value);
    int added = 0;
    for (final item in items) {
      final cleanPhone = normalizePhoneDigits(item['phone'] ?? '');
      if (cleanPhone.length < 10) continue;
      if (current.any((e) => normalizePhoneDigits(e['phone'] ?? '') == cleanPhone)) {
        continue;
      }
      final cleanName = (item['name'] ?? '').trim().isEmpty
          ? '연락처 지인'
          : item['name']!.trim();
      current.add({'name': cleanName, 'phone': cleanPhone});
      added++;
    }
    if (added > 0) {
      blockedAcquaintancePhones.value = current;
      _syncBlockedPhonesToFirestore(current);
    }
    return added;
  }

  void removeBlockedAcquaintancePhone(String phone) {
    final cleanPhone = normalizePhoneDigits(phone);
    final current =
        List<Map<String, String>>.from(blockedAcquaintancePhones.value);
    current.removeWhere(
        (e) => normalizePhoneDigits(e['phone'] ?? '') == cleanPhone);
    blockedAcquaintancePhones.value = current;
    _syncBlockedPhonesToFirestore(current);
  }

  void _syncBlockedPhonesToFirestore(List<Map<String, String>> list) {
    if (!_canSyncUserDoc) return;
    try {
      FirebaseFirestore.instance
          .collection('user_states')
          .doc(activeUserId)
          .set({
        'blockedPhones': list,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[GlobalData] _syncBlockedPhonesToFirestore error: $e');
    }
  }

  /// #245: `user_states/{uid}` 에 저장된 숨김 목록·신고 내역을 지금 값에 합친다.
  /// 문서가 없거나 필드가 없으면 아무것도 바꾸지 않는다.
  void applyReportState(Map<String, dynamic>? stateData) {
    if (stateData == null) return;
    if (stateData['hiddenPostIds'] is List) {
      hiddenPostIds.value =
          mergeHiddenIds(hiddenPostIds.value, stateData['hiddenPostIds']);
    }
    if (stateData['reportHistory'] is List) {
      reportHistory.value =
          mergeReportHistory(reportHistory.value, stateData['reportHistory']);
    }
  }

  /// 신고로 숨긴 id 와 신고 내역을 내 `user_states` 에 보탠다(arrayUnion).
  /// 저장이 실패해도 신고·숨김 자체에는 영향이 없고, 이번 실행 동안은 숨겨 둔다.
  void _persistReportState({
    required String owner,
    String? hiddenId,
    Map<String, dynamic>? entry,
  }) {
    if (owner.isEmpty || owner == 'guest' || Firebase.apps.isEmpty) return;
    if (activeUserId.trim() != owner) return; // 그 사이 다른 계정으로 바뀌면 쓰지 않는다
    final data = <String, dynamic>{};
    if (hiddenId != null && hiddenId.isNotEmpty) {
      data['hiddenPostIds'] = FieldValue.arrayUnion([hiddenId]);
    }
    if (entry != null) {
      data['reportHistory'] =
          FieldValue.arrayUnion([reportEntryForStorage(entry)]);
    }
    if (data.isEmpty) return;
    data['updatedAt'] = FieldValue.serverTimestamp();
    try {
      FirebaseFirestore.instance
          .collection('user_states')
          .doc(owner)
          .set(data, SetOptions(merge: true))
          .catchError((Object e) {
        debugPrint('[GlobalData] 신고 상태 저장 실패: $e');
      });
    } catch (e) {
      debugPrint('[GlobalData] 신고 상태 저장 실패: $e');
    }
  }

  // 신고 및 숨김 처리된 콘텐츠 ID 목록 (사용자별 상태)
  final ValueNotifier<List<String>> hiddenPostIds =
      ValueNotifier<List<String>>([]);

  // 내가 접수한 신고 내역 (사용자별 상태)
  final ValueNotifier<List<Map<String, dynamic>>> reportHistory =
      ValueNotifier<List<Map<String, dynamic>>>([]);

  bool isUserBlocked(String? nickname, {String? uid}) {
    if (uid != null && uid.isNotEmpty && blockedUids.value.contains(uid)) {
      return true;
    }
    if (nickname == null || nickname.isEmpty) return false;
    return blockedUsers.value.contains(nickname);
  }

  bool isUidBlocked(String? uid) {
    if (uid == null || uid.isEmpty) return false;
    return blockedUids.value.contains(uid);
  }

  bool isTargetBlocked({String? uid, String? nickname}) {
    if (uid != null && uid.isNotEmpty && blockedUids.value.contains(uid)) {
      return true;
    }
    if (nickname != null && nickname.isNotEmpty && blockedUsers.value.contains(nickname)) {
      return true;
    }
    return false;
  }

  bool get _canSyncUserDoc {
    final uid = activeUserId.trim();
    return uid.isNotEmpty && uid != 'guest' && Firebase.apps.isNotEmpty;
  }

  /// 직접 차단·해제한 사람은 '연락처로 차단한 사람' 기억에서 뺀다('모두 해제'가 건드리지 않게).
  /// 실패해도 차단·해제 자체에는 영향이 없다.
  void _forgetContactBlock(String uid) {
    final owner = activeUserId.trim();
    if (owner.isEmpty || owner == 'guest' || uid.isEmpty) return;
    unawaited(forgetContactBlocks(owner, [uid]).catchError((Object e) {
      debugPrint('[GlobalData] 연락처 차단 기억 정리 실패: ${e.runtimeType}');
    }));
  }

  void blockUid(String uid, {String? reason}) {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty || cleanUid == 'guest') return;
    _forgetContactBlock(cleanUid);
    final current = List<String>.from(blockedUids.value);
    if (!current.contains(cleanUid)) {
      current.add(cleanUid);
      blockedUids.value = current;

      if (_canSyncUserDoc) {
        try {
          FirebaseFirestore.instance.collection('user_states').doc(activeUserId).set({
            'blockedUids': FieldValue.arrayUnion([cleanUid]),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[GlobalData] Firestore blockUid sync error: $e');
        }
      }
    }
  }

  /// 연락처로 확인한 계정은 서버 저장이 성공한 뒤에만 차단 완료로 표시한다.
  Future<void> blockUidPersisted(String uid) async {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty || cleanUid == 'guest' || !_canSyncUserDoc) {
      throw StateError('로그인 상태를 확인해 주세요.');
    }
    await FirebaseFirestore.instance
        .collection('user_states')
        .doc(activeUserId)
        .set({
      'blockedUids': FieldValue.arrayUnion([cleanUid]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (!blockedUids.value.contains(cleanUid)) {
      blockedUids.value = [...blockedUids.value, cleanUid];
    }
  }

  void unblockUid(String uid) {
    final cleanUid = uid.trim();
    _forgetContactBlock(cleanUid);
    final current = List<String>.from(blockedUids.value);
    if (current.contains(cleanUid)) {
      current.remove(cleanUid);
      blockedUids.value = current;

      if (_canSyncUserDoc) {
        try {
          FirebaseFirestore.instance.collection('user_states').doc(activeUserId).set({
            'blockedUids': FieldValue.arrayRemove([cleanUid]),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[GlobalData] Firestore unblockUid sync error: $e');
        }
      }
    }
  }

  /// 여러 계정을 한 번에 푼다('연락처로 차단한 지인 모두 해제'). 서버에는 쓰기 한 번만 보낸다.
  /// 서버 저장이 실패하면 예외를 올리고 화면 목록도 바꾸지 않는다(풀린 척하지 않게).
  Future<void> unblockUids(Iterable<String> uids) async {
    final clean = uids.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    if (clean.isEmpty) return;
    if (_canSyncUserDoc) {
      await FirebaseFirestore.instance
          .collection('user_states')
          .doc(activeUserId)
          .set({
        'blockedUids': FieldValue.arrayRemove(clean.toList()),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    blockedUids.value =
        blockedUids.value.where((u) => !clean.contains(u)).toList();
  }

  void blockUser(String nickname, {String? reason}) {
    final cleanNick = nickname.trim();
    if (cleanNick.isEmpty) return;
    final current = List<String>.from(blockedUsers.value);
    if (!current.contains(cleanNick)) {
      current.add(cleanNick);
      blockedUsers.value = current;

      if (_canSyncUserDoc) {
        try {
          FirebaseFirestore.instance.collection('users').doc(activeUserId).set({
            'blockedUsers': FieldValue.arrayUnion([cleanNick]),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[GlobalData] Firestore blockUser sync error: $e');
        }
      }
    }
  }

  void unblockUser(String nickname) {
    final cleanNick = nickname.trim();
    final current = List<String>.from(blockedUsers.value);
    if (current.contains(cleanNick)) {
      current.remove(cleanNick);
      blockedUsers.value = current;

      if (_canSyncUserDoc) {
        try {
          FirebaseFirestore.instance.collection('users').doc(activeUserId).set({
            'blockedUsers': FieldValue.arrayRemove([cleanNick]),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[GlobalData] Firestore unblockUser sync error: $e');
        }
      }
    }
  }

  /// 신고를 기록한다. 서버 저장까지 성공하면 true, 실패하면 false(화면은 실패 안내를 띄운다).
  Future<bool> submitReport({
    required String targetType,
    required String targetId,
    required String targetUser,
    required String reason,
    String? detail,
  }) async {
    final owner = activeUserId.trim();
    if (targetId.isNotEmpty) {
      final hidden = List<String>.from(hiddenPostIds.value);
      if (!hidden.contains(targetId)) {
        hidden.add(targetId);
        hiddenPostIds.value = hidden;
      }
    }

    final history = List<Map<String, dynamic>>.from(reportHistory.value);
    final reportEntry = {
      'id': 'rep_${DateTime.now().millisecondsSinceEpoch}',
      'targetType': targetType,
      'targetId': targetId,
      'targetUser': targetUser,
      'reason': reason,
      'detail': detail ?? '',
      'status': '접수됨 (24시간 내 검토)',
      'date': '방금 전',
      'createdAt': Timestamp.now(),
    };
    history.insert(0, reportEntry);
    reportHistory.value = history;

    try {
      await FirebaseFirestore.instance.collection('reports').add({
        'targetType': targetType,
        'targetId': targetId,
        'targetUser': targetUser,
        'reporterUser': userNickname.value,
        'reason': reason,
        'detail': detail ?? '',
        'status': 'pending_review',
        'createdAt': FieldValue.serverTimestamp(),
      });
      _persistReportState(owner: owner, hiddenId: targetId, entry: reportEntry);
      return true;
    } catch (e) {
      debugPrint('[GlobalData] Firestore submitReport error: $e');
      // 신고는 못 보냈어도 내가 숨긴 것은 다시 열어도 숨겨 둔다.
      _persistReportState(owner: owner, hiddenId: targetId);
      // 서버에 못 보냈는데 "접수됨"으로 남지 않게 내역 상태를 바꾼다.
      final failed = List<Map<String, dynamic>>.from(reportHistory.value);
      final i = failed.indexWhere((r) => r['id'] == reportEntry['id']);
      if (i >= 0) {
        failed[i] = {...failed[i], 'status': '전송 안 됨 (다시 시도해 주세요)'};
        reportHistory.value = failed;
      }
      return false;
    }
  }

  bool isFavorite(String? id) {
    if (id == null) return false;
    return savedMeetups.value
        .any((m) => (m['id'] ?? m['title'])?.toString() == id);
  }

  /// 방금 해제한 찜(id → 해제 시각). 해제 직후 서버에서 늦게 도착한 옛 목록이
  /// 화면을 덮어써 '일부 모임을 불러오지 못했어요'가 뜨는 것을 막는다.
  final Map<String, DateTime> _recentlyUnliked = {};
  static const Duration _unlikeGrace = Duration(seconds: 30);

  /// 서버에서 받은 찜 목록에서 방금(30초 안) 해제한 모임을 뺀다.
  @visibleForTesting
  List<Map<String, dynamic>> dropRecentlyUnliked(
      List<Map<String, dynamic>> list,
      {DateTime? now}) {
    final at = now ?? DateTime.now();
    _recentlyUnliked.removeWhere((_, t) => at.difference(t) > _unlikeGrace);
    if (_recentlyUnliked.isEmpty) return list;
    return list
        .where((m) => !_recentlyUnliked.containsKey((m['id'] ?? m['title'])?.toString()))
        .toList();
  }

  /// 테스트에서 찜 저장(Firestore)을 대신하는 자리. 운영 코드에서는 항상 null.
  @visibleForTesting
  Future<void> Function(String uid, String id, bool isAdding, int count)?
      debugFavoriteWriter;

  /// 찜/해제. 화면(`savedMeetups`)은 바로 바꾸고, 서버 저장이 거절·실패하면
  /// 그 한 건만 원래대로 되돌리고 `false` 를 돌려준다(호출한 화면이 안내를 띄운다).
  /// 저장할 수 없는 상태(게스트·Firebase 없음)는 화면 상태만 바꾸고 `true`.
  Future<bool> toggleFavorite(Map<String, dynamic> meetup) async {
    final list = List<Map<String, dynamic>>.from(savedMeetups.value);
    final id = (meetup['id'] ?? meetup['title'])?.toString();
    if (id == null || id.isEmpty) return false;
    final index =
        list.indexWhere((m) => (m['id'] ?? m['title'])?.toString() == id);
    final bool isAdding = index < 0;
    final snapshot = Map<String, dynamic>.from(
        isAdding ? meetup : Map<String, dynamic>.from(list[index]));
    if (!isAdding) {
      list.removeAt(index);
    } else {
      list.insert(0, Map<String, dynamic>.from(meetup));
    }
    savedMeetups.value = list;
    if (isAdding) {
      _recentlyUnliked.remove(id);
    } else {
      _recentlyUnliked[id] = DateTime.now();
    }

    final writer = debugFavoriteWriter;
    if (writer == null && !_canSyncUserDoc) return true;
    final uid = activeUserId;
    final int requestSession = _sessionGeneration;
    try {
      if (writer != null) {
        await writer(uid, id, isAdding, list.length);
      } else {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'savedMeetupCount': list.length,
          'savedMeetupIds': isAdding
              ? FieldValue.arrayUnion([id])
              : FieldValue.arrayRemove([id]),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      return true;
    } catch (e) {
      debugPrint('[GlobalData] toggleFavorite 저장 실패($id): $e');
      // 그 사이 계정이 바뀌었으면 새 계정의 찜은 건드리지 않는다.
      if (isActiveSession(requestSession, uid)) {
        final current = List<Map<String, dynamic>>.from(savedMeetups.value);
        final at = current
            .indexWhere((m) => (m['id'] ?? m['title'])?.toString() == id);
        if (isAdding && at >= 0) {
          current.removeAt(at);
        } else if (!isAdding && at < 0) {
          current.insert(0, snapshot);
          _recentlyUnliked.remove(id);
        }
        savedMeetups.value = current;
      }
      return false;
    }
  }

  // #253: 화면 값은 바로 바꾸고, 저장이 실패하면 저장된 마지막 값으로 되돌리고 알린다.
  late final OptimisticSaver<String> _avatarSaver =
      OptimisticSaver<String>(userAvatar);
  late final OptimisticSaver<String> _locationSaver =
      OptimisticSaver<String>(userLocation);

  /// 저장까지 끝나면 `true`. 화면은 이 값을 보고 '바꿨어요' 를 띄운다(#263).
  /// 실패 안내는 여기서 띄우므로 화면에서 또 띄우지 않는다.
  /// [alsoSave] 는 같은 문서에 같이 저장할 값(예: 사진 목록)이다.
  Future<bool> updateAvatar(String newAvatar,
      {Map<String, Object?> alsoSave = const {}}) {
    return _saveProfileField(_avatarSaver, newAvatar, 'avatarUrl',
        '프로필 사진을 저장하지 못했어요. 이전 사진으로 돌려놨어요.',
        alsoSave: {'photoUrl': newAvatar, ...alsoSave});
  }

  Future<bool> updateLocation(String newLocation) {
    return _saveProfileField(_locationSaver, newLocation, 'location',
        '동네를 저장하지 못했어요. 이전 동네로 돌려놨어요.');
  }

  /// 내 `users` 문서의 [field] 하나를 저장한다. 로그인 전·게스트면 화면 값만 바꾼다.
  Future<bool> _saveProfileField(OptimisticSaver<String> saver, String value,
      String field, String failMessage,
      {Map<String, Object?> alsoSave = const {}}) async {
    if (!_canSyncUserDoc) {
      saver.notifier.value = value;
      return true;
    }
    final owner = activeUserId;
    final result = await saver.set(
      value,
      (v) => FirebaseFirestore.instance.collection('users').doc(owner).set({
        ...alsoSave,
        field: v,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      owner: owner,
      // 저장을 기다리는 사이 다른 계정으로 바뀌었으면 그 계정의 값을 건드리지 않는다.
      canRollback: () => activeUserId == owner,
    );
    if (result == false) showSaveFailedToast(failMessage);
    return result == true;
  }

  void toggleNotification(String key) {
    final map = Map<String, bool>.from(notificationSettings.value);
    map[key] = !(map[key] ?? false);
    notificationSettings.value = map;
  }

  void submitReview(double newRating, String text) {
    double currentTotal = rating.value * reviewCount.value;
    currentTotal += newRating;
    reviewCount.value += 1;
    rating.value = currentTotal / reviewCount.value;

    if (newRating >= 4.0) {
      temperature.value += (newRating - 3.0) * 0.5;
    } else if (newRating <= 3.0) {
      temperature.value -= (4.0 - newRating) * 0.5;
    }

    if (temperature.value > 99.0) temperature.value = 99.0;
    if (temperature.value < 0.0) temperature.value = 0.0;

    final currentReviews = List<Map<String, dynamic>>.from(recentReviews.value);
    currentReviews
        .insert(0, {'rating': newRating, 'text': text, 'time': '방금 전'});
    recentReviews.value = currentReviews;
  }
}

final globalData = GlobalData();
