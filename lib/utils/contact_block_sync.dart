import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'server_config.dart';

/// 연락처에서 아는 사람을 찾아 내 차단 목록에 넣는다(이슈 #28, 안 B: 숫자 + 모두 해제).
///
/// 지키는 것
/// - 번호는 서버에 저장되지 않는다(서버가 가입자 여부만 확인하고 버린다). 이 파일도 번호를 저장·로그하지 않는다.
/// - 서버는 "몇 명"만 돌려준다. 누가 차단됐는지는 화면에 보여주지 않는다.
/// - '모두 해제'를 위해 이번에 새로 차단된 계정 번호표(uid)만 이 폰에 기억한다. 서버·DB 구조는 바꾸지 않는다.

/// 연락처 읽기 권한 결과.
enum ContactAccess { granted, denied, blocked, unsupported }

/// 번호를 읽어 주는 쪽(테스트에서는 가짜로 바꿔 끼운다).
abstract class ContactSource {
  Future<ContactAccess> requestAccess();
  Future<List<String>> readPhoneNumbers();

  /// 권한을 영구 거절했을 때 휴대폰의 앱 설정 화면을 연다.
  Future<void> openSettings();
}

/// 안드로이드 앱에서만 쓴다. 웹·아이폰은 아직 지원하지 않는다(권한 문구 등록 전이라 호출하면 안 된다).
bool get contactImportSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class DeviceContactSource implements ContactSource {
  const DeviceContactSource();

  @override
  Future<ContactAccess> requestAccess() async {
    if (!contactImportSupported) return ContactAccess.unsupported;
    final status =
        await FlutterContacts.permissions.request(PermissionType.read);
    switch (status) {
      case PermissionStatus.granted:
      case PermissionStatus.limited:
        return ContactAccess.granted;
      case PermissionStatus.permanentlyDenied:
      case PermissionStatus.restricted:
        return ContactAccess.blocked;
      default:
        return ContactAccess.denied;
    }
  }

  @override
  Future<void> openSettings() => FlutterContacts.permissions.openSettings();

  @override
  Future<List<String>> readPhoneNumbers() async {
    final contacts = await FlutterContacts.getAll(
        properties: const {ContactProperty.phone});
    return [
      for (final c in contacts)
        for (final p in c.phones) p.number,
    ];
  }
}

/// 서버와 같은 규칙으로 정리한다: 숫자만, 82 로 시작하면 0 으로, 010 + 8자리만 남기고 중복 제거.
List<String> normalizeContactNumbers(Iterable<String> raw) {
  final out = <String>{};
  for (final r in raw) {
    var d = r.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('82') && d.length >= 11) d = '0${d.substring(2)}';
    if (RegExp(r'^010\d{8}$').hasMatch(d)) out.add(d);
  }
  return out.toList();
}

/// 서버가 한 번에 받는 최대 개수(functions/app.js CONTACT_SYNC_MAX 와 같다).
const int contactSyncMax = 500;

/// 서버는 묶음(500개) 1개를 1회로 세고 하루 3회까지만 받는다(CONTACT_SYNC_DAILY).
/// 한 번 누를 때 보내는 최대 묶음 수. 번호가 1001개 이상이면 한 번에 하루 한도를 2~3회 쓴다.
/// 이보다 많은 번호는 이번에 보내지 않고, 다음에 누르면 이어서 확인한다(확인한 개수를 이 폰이 기억한다).
const int contactSyncMaxBatches = 3;

enum ContactSyncStatus { ok, limit, tooMany, needLogin, failed }

class ContactSyncResponse {
  final ContactSyncStatus status;
  final int matched;
  final int added;
  const ContactSyncResponse(this.status, {this.matched = 0, this.added = 0});
}

Future<String?> _defaultToken() async =>
    FirebaseAuth.instance.currentUser?.getIdToken();

/// 서버에 번호 묶음을 보내고 "몇 명 찾았고 몇 명 새로 차단했는지"만 받는다.
Future<ContactSyncResponse> requestContactBlockSync(
  List<String> phones, {
  http.Client? client,
  Future<String?> Function()? idToken,
  String? baseUrl,
}) async {
  final c = client ?? http.Client();
  try {
    final token = await (idToken ?? _defaultToken)();
    if (token == null || token.isEmpty) {
      return const ContactSyncResponse(ContactSyncStatus.needLogin);
    }
    final res = await c
        .post(
          Uri.parse(
              '${baseUrl ?? ServerConfig.serverProxyUrl}/api/contacts/block-sync'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'phones': phones}),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode == 401) {
      return const ContactSyncResponse(ContactSyncStatus.needLogin);
    }
    if (res.statusCode == 429) {
      return const ContactSyncResponse(ContactSyncStatus.limit);
    }
    if (res.statusCode == 400) {
      return const ContactSyncResponse(ContactSyncStatus.tooMany);
    }
    if (res.statusCode != 200) {
      debugPrint('연락처 차단 확인 실패: ${res.statusCode}');
      return const ContactSyncResponse(ContactSyncStatus.failed);
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map || body['matched'] is! int || body['added'] is! int) {
      return const ContactSyncResponse(ContactSyncStatus.failed);
    }
    return ContactSyncResponse(ContactSyncStatus.ok,
        matched: body['matched'] as int, added: body['added'] as int);
  } catch (e) {
    // 번호가 로그에 남지 않도록 예외 종류만 적는다.
    debugPrint('연락처 차단 확인 실패: ${e.runtimeType}');
    return const ContactSyncResponse(ContactSyncStatus.failed);
  } finally {
    if (client == null) c.close();
  }
}

/// '이 연락처로 차단한 계정'의 번호표를 이 폰에 기억해 두는 곳. 계정마다 따로 둔다.
abstract class ContactBlockStore {
  Future<List<String>> load(String ownerUid);
  Future<void> save(String ownerUid, List<String> uids);

  /// 연락처 번호를 작은 번호부터 몇 개까지 확인했는지. 개수만 기억하고 번호는 기억하지 않는다.
  Future<int> loadChecked(String ownerUid);
  Future<void> saveChecked(String ownerUid, int count);
}

class PrefsContactBlockStore implements ContactBlockStore {
  const PrefsContactBlockStore();

  static String _key(String ownerUid) => 'contact_blocked_uids_$ownerUid';
  static String _checkedKey(String ownerUid) => 'contact_sync_checked_$ownerUid';

  @override
  Future<List<String>> load(String ownerUid) async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_key(ownerUid)) ?? const [];
  }

  @override
  Future<void> save(String ownerUid, List<String> uids) async {
    final p = await SharedPreferences.getInstance();
    if (uids.isEmpty) {
      await p.remove(_key(ownerUid));
    } else {
      await p.setStringList(_key(ownerUid), uids);
    }
  }

  @override
  Future<int> loadChecked(String ownerUid) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_checkedKey(ownerUid)) ?? 0;
  }

  @override
  Future<void> saveChecked(String ownerUid, int count) async {
    final p = await SharedPreferences.getInstance();
    if (count <= 0) {
      await p.remove(_checkedKey(ownerUid));
    } else {
      await p.setInt(_checkedKey(ownerUid), count);
    }
  }
}

enum ContactBlockStatus {
  done,
  noContacts,
  permissionDenied,
  permissionBlocked,
  unsupported,
  needLogin,
  limit,
  tooMany,
  failed,
}

class ContactBlockOutcome {
  final ContactBlockStatus status;

  /// 연락처 중 가입자 수(나 자신 제외, 이미 차단한 사람 포함).
  final int matched;

  /// 이번에 새로 차단된 수.
  final int added;

  /// 새로 차단된 계정을 이 폰에 기억했는지. false 면 '모두 해제'로 풀 수 없을 수 있다.
  final bool tracked;

  /// false 면 번호가 많아 일부만 확인했거나, 중간에 한 묶음이 실패했다. 다시 누르면 이어서 확인한다.
  final bool complete;

  /// 휴대폰 번호 [total]개 중 앞에서부터 [checked]개까지 확인했다(개수만, 번호는 아니다).
  final int checked;
  final int total;

  /// 중간에 멈춘 이유(한도·실패 등). 한 번에 보내는 상한(1,500개) 때문에 끝난 것이면 null.
  final ContactBlockStatus? stoppedBy;
  const ContactBlockOutcome(this.status,
      {this.matched = 0,
      this.added = 0,
      this.tracked = true,
      this.complete = true,
      this.checked = 0,
      this.total = 0,
      this.stoppedBy});
}

/// 새로 들어온 번호표 = 서버 처리 뒤 목록 − 처리 전 목록. 내가 직접 차단했던 사람은 들어오지 않는다.
List<String> newlyBlockedUids(List<String> before, List<String> after) {
  final b = before.toSet();
  return after.where((u) => !b.contains(u)).toSet().toList();
}

/// 권한 요청 → 번호 읽기 → 서버 확인 → 새로 차단된 번호표를 이 폰에 기억.
Future<ContactBlockOutcome> runContactBlockSync({
  required String ownerUid,
  required ContactSource source,
  required ContactBlockStore store,
  required Future<List<String>> Function() readBlockedUids,
  required Future<ContactSyncResponse> Function(List<String> phones) send,
  required void Function(List<String> uids) applyBlockedUids,
  // 서버 값을 읽는 일이 끝나지 않아도 '찾는 중'에서 멈추지 않게 한다(오프라인 등).
  Duration readTimeout = const Duration(seconds: 15),
}) async {
  final access = await source.requestAccess();
  switch (access) {
    case ContactAccess.unsupported:
      return const ContactBlockOutcome(ContactBlockStatus.unsupported);
    case ContactAccess.denied:
      return const ContactBlockOutcome(ContactBlockStatus.permissionDenied);
    case ContactAccess.blocked:
      return const ContactBlockOutcome(ContactBlockStatus.permissionBlocked);
    case ContactAccess.granted:
      break;
  }

  // 연락처 순서가 바뀌어도 같은 순서로 나누도록 작은 번호부터 정렬한다.
  final all = normalizeContactNumbers(await source.readPhoneNumbers())..sort();
  if (all.isEmpty) {
    return const ContactBlockOutcome(ContactBlockStatus.noContacts);
  }
  const cap = contactSyncMax * contactSyncMaxBatches;
  // 지난번에 확인한 개수부터 이어서 보낸다. 끝까지 봤거나 연락처가 줄었으면 처음부터 다시 본다.
  var start = 0;
  try {
    start = await store.loadChecked(ownerUid);
  } catch (e) {
    debugPrint('확인한 위치 읽기 실패: ${e.runtimeType}');
  }
  if (start < 0 || start >= all.length) start = 0;
  final upTo = start + cap > all.length ? all.length : start + cap;
  final phones = all.sublist(start, upTo);

  // 처리 전 목록을 못 읽으면 보내지 않는다(무엇이 새로 들어왔는지 알 수 없게 된다).
  final List<String> before;
  try {
    before = await readBlockedUids().timeout(readTimeout);
  } catch (e) {
    debugPrint('차단 목록 읽기 실패: ${e.runtimeType}');
    return const ContactBlockOutcome(ContactBlockStatus.failed);
  }

  var matched = 0;
  var added = 0;
  var okBatches = 0;
  var sentOk = 0;
  ContactBlockStatus? stopped;
  for (var i = 0; i < phones.length; i += contactSyncMax) {
    final end =
        i + contactSyncMax > phones.length ? phones.length : i + contactSyncMax;
    final res = await send(phones.sublist(i, end));
    if (res.status != ContactSyncStatus.ok) {
      stopped = switch (res.status) {
        ContactSyncStatus.needLogin => ContactBlockStatus.needLogin,
        ContactSyncStatus.limit => ContactBlockStatus.limit,
        ContactSyncStatus.tooMany => ContactBlockStatus.tooMany,
        _ => ContactBlockStatus.failed,
      };
      break;
    }
    okBatches++;
    sentOk += end - i;
    matched += res.matched;
    added += res.added;
  }
  if (okBatches == 0) return ContactBlockOutcome(stopped!);
  final reached = start + sentOk;
  final complete = reached >= all.length;
  try {
    // 끝까지 봤으면 0 으로 돌려 다음에는 처음부터 본다(새로 가입한 지인을 찾기 위해).
    await store.saveChecked(ownerUid, complete ? 0 : reached);
  } catch (e) {
    debugPrint('확인한 위치 저장 실패: ${e.runtimeType}');
  }

  var tracked = true;
  try {
    final after = await readBlockedUids().timeout(readTimeout);
    final fresh = newlyBlockedUids(before, after);
    if (fresh.isNotEmpty) {
      final kept = await store.load(ownerUid);
      await store.save(ownerUid, {...kept, ...fresh}.toList());
    }
    applyBlockedUids(after);
  } catch (e) {
    // 차단은 서버에서 이미 끝났다. 다만 이 폰이 기억하지 못했으니 '모두 해제'가 안 될 수 있다.
    debugPrint('차단 결과 저장 실패: ${e.runtimeType}');
    tracked = false;
  }
  return ContactBlockOutcome(ContactBlockStatus.done,
      matched: matched,
      added: added,
      tracked: tracked,
      complete: complete,
      checked: reached,
      total: all.length,
      stoppedBy: stopped);
}

/// 내가 직접 차단하거나 직접 푼 사람은 '연락처로 차단한 사람' 기억에서 뺀다.
/// 그래야 '모두 해제'가 내가 직접 고른 사람을 같이 풀지 않는다.
Future<void> forgetContactBlocks(
  String ownerUid,
  Iterable<String> uids, {
  ContactBlockStore store = const PrefsContactBlockStore(),
}) async {
  final gone = uids.toSet();
  final kept = await store.load(ownerUid);
  final next = kept.where((u) => !gone.contains(u)).toList();
  if (next.length != kept.length) await store.save(ownerUid, next);
}

/// '모두 해제': 이 폰이 기억한 계정만 푼다. 직접 차단한 사람은 건드리지 않는다.
/// 풀기에 성공하면 기억 목록을 비운다. 푼 계정 수를 돌려준다.
Future<int> releaseContactBlocks({
  required String ownerUid,
  required ContactBlockStore store,
  required Future<void> Function(List<String> uids) unblock,
}) async {
  final uids = await store.load(ownerUid);
  if (uids.isEmpty) return 0;
  await unblock(uids);
  await store.save(ownerUid, const []);
  return uids.length;
}

/// 서버에 저장된 내 차단 계정 목록(user_states/{uid}.blockedUids). 캐시가 아니라 서버 값을 읽는다.
Future<List<String>> readServerBlockedUids(String uid) async {
  final doc = await FirebaseFirestore.instance
      .collection('user_states')
      .doc(uid)
      .get(const GetOptions(source: Source.server));
  final raw = doc.data()?['blockedUids'];
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      if (e.toString().isNotEmpty) e.toString(),
  ];
}

/// 화면이 쓰는 부품 묶음. 기본값은 실제 폰·서버이고, 테스트에서는 가짜로 바꿔 끼운다.
class ContactBlockDeps {
  final ContactSource source;
  final ContactBlockStore store;
  final Future<ContactSyncResponse> Function(List<String> phones) send;
  final Future<List<String>> Function(String ownerUid) readBlockedUids;
  final bool supported;

  const ContactBlockDeps({
    required this.source,
    required this.store,
    required this.send,
    required this.readBlockedUids,
    required this.supported,
  });

  factory ContactBlockDeps.device() => ContactBlockDeps(
        source: const DeviceContactSource(),
        store: const PrefsContactBlockStore(),
        send: (phones) => requestContactBlockSync(phones),
        readBlockedUids: readServerBlockedUids,
        supported: contactImportSupported,
      );
}
