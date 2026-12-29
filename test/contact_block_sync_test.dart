import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oomu_app/screens/my_page_sub_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oomu_app/utils/contact_block_sync.dart';
import 'package:oomu_app/utils/global_data.dart';

// 시험용 번호는 허용된 예시 번호 하나에서 만든다(실제 번호가 아니다).
const _base = '01012345678';
String _num(int i) => '${_base.substring(0, 3)}${(10000000 + i).toString()}';
String _dash(String n) => '${n.substring(0, 3)}-${n.substring(3, 7)}-${n.substring(7)}';

class _FakeSource implements ContactSource {
  ContactAccess access;
  List<String> numbers;
  int asked = 0;
  int read = 0;
  int openedSettings = 0;
  bool openFails = false;
  _FakeSource(this.access, this.numbers);

  @override
  Future<void> openSettings() async {
    openedSettings++;
    if (openFails) throw Exception('no settings app');
  }

  @override
  Future<ContactAccess> requestAccess() async {
    asked++;
    return access;
  }

  @override
  Future<List<String>> readPhoneNumbers() async {
    read++;
    return numbers;
  }
}

class _MemStore implements ContactBlockStore {
  final Map<String, List<String>> data = {};
  final Map<String, int> checked = {};
  int saves = 0;
  int checkedSaves = 0;
  bool failChecked = false;
  bool failLoadChecked = false;
  @override
  Future<int> loadChecked(String ownerUid) async {
    if (failLoadChecked) throw Exception('disk');
    return checked[ownerUid] ?? 0;
  }
  @override
  Future<void> saveChecked(String ownerUid, int count) async {
    if (failChecked) throw Exception('disk');
    checkedSaves++;
    checked[ownerUid] = count;
  }
  @override
  Future<List<String>> load(String ownerUid) async =>
      List<String>.from(data[ownerUid] ?? const []);
  @override
  Future<void> save(String ownerUid, List<String> uids) async {
    saves++;
    data[ownerUid] = List<String>.from(uids);
  }
}

void main() {
  group('번호 정리', () {
    test('숫자만 남기고 82 는 0 으로, 010 + 8자리만, 중복은 한 번', () {
      final a = _num(1);
      final out = normalizeContactNumbers([
        _dash(a),
        '+82${a.substring(1)}',
        a,
        '02-123-4567',
        '0101234',
        '',
        _num(2),
      ]);
      expect(out, [a, _num(2)]);
    });
  });

  group('새로 들어온 번호표', () {
    test('처리 뒤 − 처리 전, 직접 차단한 사람은 빠진다', () {
      expect(newlyBlockedUids(['m1'], ['m1', 'a', 'b', 'a']), ['a', 'b']);
      expect(newlyBlockedUids(['m1'], ['m1']), isEmpty);
    });
  });

  group('서버 호출', () {
    Future<ContactSyncResponse> call(http.Client c,
            {Future<String?> Function()? token}) =>
        requestContactBlockSync([_num(1)],
            client: c,
            idToken: token ?? () async => 'tkn',
            baseUrl: 'https://example.test');

    test('성공: 인원 수만 받고, 번호는 본문에, 토큰은 헤더에', () async {
      late http.Request seen;
      final r = await call(MockClient((req) async {
        seen = req;
        return http.Response(jsonEncode({'matched': 3, 'added': 2}), 200);
      }));
      expect(r.status, ContactSyncStatus.ok);
      expect(r.matched, 3);
      expect(r.added, 2);
      expect(seen.url.path, '/api/contacts/block-sync');
      expect(seen.headers['Authorization'], 'Bearer tkn');
      expect(jsonDecode(seen.body)['phones'], [_num(1)]);
    });

    test('상태 코드를 화면용 결과로 바꾼다', () async {
      Future<ContactSyncStatus> st(int code) async => (await call(
              MockClient((_) async => http.Response('{}', code))))
          .status;
      expect(await st(401), ContactSyncStatus.needLogin);
      expect(await st(429), ContactSyncStatus.limit);
      expect(await st(400), ContactSyncStatus.tooMany);
      expect(await st(503), ContactSyncStatus.failed);
    });

    test('로그인 토큰이 없으면 보내지 않는다', () async {
      var sent = false;
      final r = await call(MockClient((_) async {
        sent = true;
        return http.Response('{}', 200);
      }), token: () async => null);
      expect(r.status, ContactSyncStatus.needLogin);
      expect(sent, isFalse);
    });

    test('모양이 다른 응답·네트워크 오류는 실패로 처리하고 예외를 올리지 않는다', () async {
      final bad = await call(
          MockClient((_) async => http.Response('{"matched":"x"}', 200)));
      expect(bad.status, ContactSyncStatus.failed);
      final boom = await call(MockClient((_) async => throw Exception('x')));
      expect(boom.status, ContactSyncStatus.failed);
    });
  });


  group('이 폰 기억 저장소', () {
    test('계정마다 따로 저장하고, 빈 목록을 저장하면 지운다', () async {
      SharedPreferences.setMockInitialValues({});
      const s = PrefsContactBlockStore();
      await s.save('a', ['x', 'y']);
      await s.save('b', ['z']);
      expect(await s.load('a'), ['x', 'y']);
      expect(await s.load('b'), ['z']);
      await s.save('a', const []);
      expect(await s.load('a'), isEmpty);
      expect(await s.load('b'), ['z']);
    });

    test('확인한 위치는 개수로만, 계정마다 따로 저장하고 0 이면 지운다 (#212)', () async {
      SharedPreferences.setMockInitialValues({});
      const s = PrefsContactBlockStore();
      expect(await s.loadChecked('a'), 0);
      await s.saveChecked('a', 1500);
      await s.saveChecked('b', 200);
      expect(await s.loadChecked('a'), 1500);
      expect(await s.loadChecked('b'), 200);
      await s.saveChecked('a', 0);
      expect(await s.loadChecked('a'), 0);
      expect(await s.loadChecked('b'), 200);
      final p = await SharedPreferences.getInstance();
      expect(p.getKeys().where((k) => k.startsWith('contact_sync_checked_')),
          ['contact_sync_checked_b']);
    });
  });

  group('GlobalData.unblockUids', () {
    test('지정한 계정만 목록에서 빼고, 빈 입력은 아무것도 하지 않는다', () async {
      globalData.blockedUids.value = ['manual', 'u1', 'u2'];
      await globalData.unblockUids(const []);
      expect(globalData.blockedUids.value, ['manual', 'u1', 'u2']);
      await globalData.unblockUids(['u1', 'u2', 'none']);
      expect(globalData.blockedUids.value, ['manual']);
      globalData.blockedUids.value = [];
    });
  });

  group('직접 차단·해제하면 연락처로 차단한 기억에서 뺀다 (#213)', () {
    late String savedUser;
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'contact_blocked_uids_me': ['a', 'b'],
      });
      savedUser = globalData.currentUserId.value;
      globalData.currentUserId.value = 'me';
      globalData.blockedUids.value = ['a', 'b'];
    });
    tearDown(() {
      globalData.currentUserId.value = savedUser;
      globalData.blockedUids.value = [];
    });

    Future<List<String>> remembered([String owner = 'me']) async {
      await pumpEventQueue();
      return const PrefsContactBlockStore().load(owner);
    }

    test('직접 푼 사람은 기억에서 빠진다', () async {
      globalData.unblockUid('a');
      expect(await remembered(), ['b']);
    });

    test('이미 차단된 사람을 직접 차단해도 기억에서 빠진다(내가 고른 사람이 된다)', () async {
      globalData.blockUid('b');
      expect(await remembered(), ['a']);
    });

    test('기억에 없는 사람을 차단·해제해도 기억은 그대로다', () async {
      globalData.blockUid('c');
      globalData.unblockUid('c');
      expect(await remembered(), ['a', 'b']);
    });

    test('다른 계정의 기억은 건드리지 않는다', () async {
      SharedPreferences.setMockInitialValues({
        'contact_blocked_uids_me': ['a'],
        'contact_blocked_uids_other': ['a'],
      });
      globalData.unblockUid('a');
      expect(await remembered(), isEmpty);
      expect(await remembered('other'), ['a']);
    });

    test('로그인하지 않은 상태에서는 아무것도 저장하지 않고 예외도 없다', () async {
      globalData.currentUserId.value = 'guest';
      globalData.blockUid('a');
      globalData.unblockUid('b');
      expect(await remembered(), ['a', 'b']);
    });

    test('forgetContactBlocks 는 지정한 번호표만 뺀다', () async {
      await forgetContactBlocks('me', ['a', 'zzz']);
      expect(await const PrefsContactBlockStore().load('me'), ['b']);
    });
  });

  group('연락처 불러오기 흐름', () {
    late _MemStore store;
    late List<String> server; // 서버에 저장된 내 차단 목록(가짜)
    late int sends;
    late List<int> batchSizes;
    late List<List<String>> sentBatches;
    late List<String> applied;
    ContactSyncResponse Function(int call) reply = (_) =>
        const ContactSyncResponse(ContactSyncStatus.ok, matched: 2, added: 2);

    setUp(() {
      store = _MemStore();
      server = ['manual'];
      sends = 0;
      batchSizes = [];
      sentBatches = [];
      applied = [];
      reply = (_) =>
          const ContactSyncResponse(ContactSyncStatus.ok, matched: 2, added: 2);
    });

    Future<ContactBlockOutcome> run(_FakeSource src,
        {Future<List<String>> Function()? read, Duration? readTimeout}) {
      return runContactBlockSync(
        ownerUid: 'me',
        source: src,
        store: store,
        readBlockedUids: read ?? () async => List<String>.from(server),
        readTimeout: readTimeout ?? const Duration(seconds: 15),
        send: (phones) async {
          sends++;
          batchSizes.add(phones.length);
          sentBatches.add(List<String>.from(phones));
          final r = reply(sends);
          if (r.status == ContactSyncStatus.ok && r.added > 0) {
            server.addAll([for (var i = 0; i < r.added; i++) 'n$sends$i']);
          }
          return r;
        },
        applyBlockedUids: (u) => applied = u,
      );
    }

    test('새로 차단된 계정만 이 폰에 기억하고 화면 목록을 새로 고친다', () async {
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(o.status, ContactBlockStatus.done);
      expect(o.matched, 2);
      expect(o.added, 2);
      expect(o.tracked, isTrue);
      expect(o.complete, isTrue);
      expect(store.data['me'], ['n10', 'n11']); // 'manual' 은 기억하지 않는다
      expect(applied, ['manual', 'n10', 'n11']);
    });

    test('이미 기억한 번호표는 유지하고 합친다', () async {
      store.data['me'] = ['old'];
      await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(store.data['me'], ['old', 'n10', 'n11']);
    });

    test('새로 차단된 사람이 없으면 저장을 건드리지 않는다', () async {
      reply = (_) =>
          const ContactSyncResponse(ContactSyncStatus.ok, matched: 1, added: 0);
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(o.status, ContactBlockStatus.done);
      expect(o.added, 0);
      expect(store.saves, 0);
    });

    test('권한 거절·영구 거절·미지원이면 번호를 읽지도 보내지도 않는다', () async {
      for (final a in [
        ContactAccess.denied,
        ContactAccess.blocked,
        ContactAccess.unsupported
      ]) {
        final src = _FakeSource(a, [_num(1)]);
        final o = await run(src);
        expect(o.status, {
          ContactAccess.denied: ContactBlockStatus.permissionDenied,
          ContactAccess.blocked: ContactBlockStatus.permissionBlocked,
          ContactAccess.unsupported: ContactBlockStatus.unsupported,
        }[a]);
        expect(src.read, 0);
      }
      expect(sends, 0);
    });

    test('유효한 번호가 하나도 없으면 서버를 부르지 않는다(하루 한도를 쓰지 않는다)', () async {
      final o = await run(_FakeSource(ContactAccess.granted, ['02-1', 'abc']));
      expect(o.status, ContactBlockStatus.noContacts);
      expect(sends, 0);
    });

    test('처리 전 목록을 못 읽으면 보내지 않는다', () async {
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]),
          read: () async => throw Exception('offline'));
      expect(o.status, ContactBlockStatus.failed);
      expect(sends, 0);
    });

    test('처리 전 목록 읽기가 끝나지 않으면 제한 시간 뒤 실패로 돌려주고 보내지 않는다', () async {
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]),
          read: () => Completer<List<String>>().future,
          readTimeout: const Duration(milliseconds: 20));
      expect(o.status, ContactBlockStatus.failed);
      expect(sends, 0);
    });

    test('처리 뒤 목록 읽기가 끝나지 않으면 차단은 끝났고 기억만 못 했다고 알린다', () async {
      var reads = 0;
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]),
          read: () {
            reads++;
            return reads == 1
                ? Future.value(<String>['manual'])
                : Completer<List<String>>().future;
          },
          readTimeout: const Duration(milliseconds: 20));
      expect(o.status, ContactBlockStatus.done);
      expect(o.tracked, isFalse);
      expect(sends, 1);
      expect(store.saves, 0);
    });

    test('한도 초과·실패는 저장을 바꾸지 않는다', () async {
      reply = (_) => const ContactSyncResponse(ContactSyncStatus.limit);
      var o = await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(o.status, ContactBlockStatus.limit);
      reply = (_) => const ContactSyncResponse(ContactSyncStatus.failed);
      o = await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(o.status, ContactBlockStatus.failed);
      expect(store.saves, 0);
    });

    test('500개씩 나눠 보내고, 중간에 막히면 일부만 확인했다고 알린다', () async {
      final nums = [for (var i = 0; i < 1100; i++) _num(i)];
      reply = (n) => n == 2
          ? const ContactSyncResponse(ContactSyncStatus.limit)
          : const ContactSyncResponse(ContactSyncStatus.ok, matched: 1, added: 1);
      final o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [500, 500]);
      expect(o.status, ContactBlockStatus.done);
      expect(o.complete, isFalse);
      expect(o.added, 1);
      expect(store.data['me'], ['n10']); // 끝난 묶음의 결과는 남긴다
    });

    test('1500개를 넘으면 앞 1500개만 보내고 일부만 확인했다고 알린다', () async {
      final nums = [for (var i = 0; i < 1700; i++) _num(i)];
      reply = (_) =>
          const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      final o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [500, 500, 500]);
      expect(o.complete, isFalse);
    });

    test('1600개: 첫 번째는 1500개까지, 두 번째는 이어서 100개, 세 번째는 처음부터 (#212)', () async {
      final nums = [for (var i = 0; i < 1600; i++) _num(i)];
      reply = (_) =>
          const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      var o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [500, 500, 500]);
      expect(o.complete, isFalse);
      expect(o.checked, 1500);
      expect(o.total, 1600);
      expect(store.checked['me'], 1500);

      batchSizes.clear();
      o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [100]);
      expect(sentBatches.last.first, _num(1500)); // 1501번째부터
      expect(o.complete, isTrue);
      expect(o.checked, 1600);
      expect(store.checked['me'], 0); // 끝까지 봤으니 다음에는 처음부터

      batchSizes.clear();
      o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [500, 500, 500]);
      expect(sentBatches.last.first, _num(1000));
    });

    test('멈춘 이유를 알려 준다: 한도, 실패, 1500개 상한은 이유 없음 (#218)', () async {
      final nums = [for (var i = 0; i < 1100; i++) _num(i)];
      reply = (n) => n == 2
          ? const ContactSyncResponse(ContactSyncStatus.limit)
          : const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      var o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(o.complete, isFalse);
      expect(o.stoppedBy, ContactBlockStatus.limit);

      store.checked.clear();
      sends = 0; // reply 의 n 은 누적 호출 횟수라서 실행마다 되돌린다
      reply = (n) => n == 2
          ? const ContactSyncResponse(ContactSyncStatus.failed)
          : const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(o.stoppedBy, ContactBlockStatus.failed);

      store.checked.clear();
      reply = (_) =>
          const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      o = await run(_FakeSource(ContactAccess.granted,
          [for (var i = 0; i < 1700; i++) _num(i)]));
      expect(o.complete, isFalse);
      expect(o.stoppedBy, isNull); // 한 번에 보내는 상한이라 오류가 아니다

      store.checked.clear();
      o = await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(o.complete, isTrue);
      expect(o.stoppedBy, isNull);
    });

    test('연락처 순서가 바뀌어도 번호는 같은 순서(작은 번호부터)로 나눠 보낸다 (#212)', () async {
      final nums = [for (var i = 0; i < 700; i++) _num(i)].reversed.toList();
      await run(_FakeSource(ContactAccess.granted, nums));
      expect(sentBatches[0].first, _num(0));
      expect(sentBatches[0].last, _num(499));
      expect(sentBatches[1].first, _num(500));
    });

    test('중간에 한도에 걸리면 끝난 묶음까지만 기억하고 다음에 이어서 보낸다 (#212)', () async {
      final nums = [for (var i = 0; i < 1100; i++) _num(i)];
      reply = (n) => n == 2
          ? const ContactSyncResponse(ContactSyncStatus.limit)
          : const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      var o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(o.complete, isFalse);
      expect(o.checked, 500);
      expect(store.checked['me'], 500);

      reply = (_) =>
          const ContactSyncResponse(ContactSyncStatus.ok, matched: 0, added: 0);
      batchSizes.clear();
      o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [500, 100]);
      expect(o.complete, isTrue);
      expect(store.checked['me'], 0);
    });

    test('첫 묶음부터 실패하면 확인한 위치를 바꾸지 않는다 (#212)', () async {
      store.checked['me'] = 700;
      reply = (_) => const ContactSyncResponse(ContactSyncStatus.failed);
      final nums = [for (var i = 0; i < 1600; i++) _num(i)];
      final o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(o.status, ContactBlockStatus.failed);
      expect(store.checked['me'], 700);
      expect(store.checkedSaves, 0);
    });

    test('연락처가 줄어 저장된 위치가 목록보다 크면 처음부터 확인한다 (#212)', () async {
      store.checked['me'] = 5000;
      final nums = [for (var i = 0; i < 10; i++) _num(i)];
      final o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [10]);
      expect(o.complete, isTrue);
    });

    test('확인한 위치를 읽지 못하면 처음부터 확인하고 결과는 막히지 않는다 (#223)', () async {
      store.checked['me'] = 3; // 읽을 수 있었다면 3번째부터 시작했을 위치
      store.failLoadChecked = true;
      final nums = [for (var i = 0; i < 10; i++) _num(i)];
      final o = await run(_FakeSource(ContactAccess.granted, nums));
      expect(batchSizes, [10], reason: '처음부터 열 개를 모두 보낸다');
      expect(o.status, ContactBlockStatus.done);
      expect(o.complete, isTrue);
      expect(o.checked, 10);
    });

    test('확인한 위치를 저장하지 못해도 결과는 그대로 보여 준다 (#212)', () async {
      store.failChecked = true;
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]));
      expect(o.status, ContactBlockStatus.done);
      expect(o.added, 2);
      expect(o.tracked, isTrue);
    });

    test('서버 처리는 끝났는데 결과를 못 읽으면 기억 못 했다고 알린다', () async {
      var reads = 0;
      final o = await run(_FakeSource(ContactAccess.granted, [_num(1)]),
          read: () async {
        reads++;
        if (reads == 2) throw Exception('offline');
        return List<String>.from(server);
      });
      expect(o.status, ContactBlockStatus.done);
      expect(o.tracked, isFalse);
    });

    test('모두 해제: 기억한 계정만 풀고 기억 목록을 비운다', () async {
      store.data['me'] = ['a', 'b'];
      List<String>? unblocked;
      final n = await releaseContactBlocks(
        ownerUid: 'me',
        store: store,
        unblock: (u) async => unblocked = u,
      );
      expect(n, 2);
      expect(unblocked, ['a', 'b']);
      expect(store.data['me'], isEmpty);
    });

    test('모두 해제가 서버에서 실패하면 기억 목록을 남긴다', () async {
      store.data['me'] = ['a'];
      await expectLater(
        releaseContactBlocks(
          ownerUid: 'me',
          store: store,
          unblock: (_) async => throw Exception('offline'),
        ),
        throwsException,
      );
      expect(store.data['me'], ['a']);
    });

    test('기억한 계정이 없으면 아무것도 하지 않는다', () async {
      var called = false;
      final n = await releaseContactBlocks(
        ownerUid: 'me',
        store: store,
        unblock: (_) async => called = true,
      );
      expect(n, 0);
      expect(called, isFalse);
    });
  });

  group('차단 관리 화면', () {
    // 글자 폭이 실제와 같아야 넘침을 잡을 수 있어서 Pretendard 를 읽어 들인다.
    setUpAll(() async {
      final loader = FontLoader('Pretendard');
      for (final weight in ['Regular', 'SemiBold', 'Bold']) {
        final bytes =
            File('assets/fonts/Pretendard-$weight.otf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      }
      await loader.load();
    });

    late _MemStore store;
    late List<String> server;
    late _FakeSource source;

    ContactBlockDeps deps(
            {bool supported = true,
            Future<ContactSyncResponse> Function(List<String>)? send}) =>
        ContactBlockDeps(
          source: source,
          store: store,
          supported: supported,
          readBlockedUids: (_) async => List<String>.from(server),
          send: send ??
              (_) async {
                server.addAll(['u1', 'u2']);
                return const ContactSyncResponse(ContactSyncStatus.ok,
                    matched: 2, added: 2);
              },
        );

    Future<void> open(WidgetTester t, ContactBlockDeps d) async {
      await t.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Pretendard'),
        home: BlockManageScreen(contactDeps: d),
      ));
      await t.pumpAndSettle();
    }

    setUp(() {
      store = _MemStore();
      server = ['manual'];
      source = _FakeSource(ContactAccess.granted, [_num(1)]);
      globalData.currentUserId.value = 'me';
      globalData.blockedUids.value = ['manual'];
    });

    tearDown(() {
      globalData.currentUserId.value = 'guest';
      globalData.blockedUids.value = [];
    });

    testWidgets('안드로이드가 아니면 버튼이 꺼져 있고 이유를 알려 준다', (t) async {
      await open(t, deps(supported: false));
      final btn = t.widget<ElevatedButton>(find.byType(ElevatedButton).first);
      expect(btn.onPressed, isNull);
      expect(find.text('연락처 불러오기는 안드로이드 앱에서 쓸 수 있어요.'), findsOneWidget);
      // 번호를 평문으로 저장하던 직접 입력 줄과 옛 목록은 화면에서 감춘다(대표님 12/28)
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('내 화면에서 숨김'), findsNothing);
    });

    testWidgets('안내 시트에서 "나중에"를 누르면 연락처를 읽지 않는다', (t) async {
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      expect(find.text('연락처에서 아는 사람을 찾을까요?'), findsOneWidget);
      await t.tap(find.text('나중에'));
      await t.pumpAndSettle();
      expect(source.asked, 0);
      expect(find.byKey(const ValueKey('contact-result')), findsNothing);
    });

    testWidgets('허용하면 결과가 보이고, 모두 해제로 풀면 직접 차단한 사람은 남는다', (t) async {
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();

      expect(find.text('연락처에서 2명을 차단했어요'), findsOneWidget);
      expect(find.text('연락처로 차단한 지인 2명'), findsOneWidget);
      expect(globalData.blockedUids.value, ['manual', 'u1', 'u2']);
      expect(store.data['me'], ['u1', 'u2']);

      await t.tap(find.text('모두 해제'));
      await t.pumpAndSettle();
      expect(find.text('연락처로 차단한 지인을 모두 풀까요?'), findsOneWidget);
      // 시트의 확인 버튼(제목 아래의 "모두 해제")
      await t.tap(find.widgetWithText(TextButton, '모두 해제'));
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('contact-release-row')), findsNothing);
      expect(store.data['me'], isEmpty);
      expect(globalData.blockedUids.value, ['manual']);
    });

    testWidgets('권한을 거절하면 안내만 하고 다른 기능은 그대로다', (t) async {
      source.access = ContactAccess.denied;
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      expect(find.text('연락처를 허용하지 않았어요'), findsOneWidget);
      expect(find.byKey(const ValueKey('contact-release-row')), findsNothing);
      expect(source.read, 0);
    });

    testWidgets('권한이 영구 거절이면 설정 열기를 권하고, 누르면 설정을 연다 (#214)', (t) async {
      source.access = ContactAccess.blocked;
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      expect(find.text('설정 열기'), findsOneWidget);
      expect(source.openedSettings, 0);
      await t.tap(find.widgetWithText(TextButton, '설정 열기'));
      await t.pumpAndSettle();
      expect(source.openedSettings, 1);
      expect(source.read, 0); // 설정을 여는 것과 번호 읽기는 별개다
    });

    testWidgets('설정 열기 시트에서 나중에를 누르면 설정을 열지 않는다 (#214)', (t) async {
      source.access = ContactAccess.blocked;
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, '나중에'));
      await t.pumpAndSettle();
      expect(source.openedSettings, 0);
      expect(find.text('연락처 권한이 꺼져 있어요'), findsOneWidget); // 결과 카드는 남는다
    });

    testWidgets('설정을 열지 못하면 직접 허용하라고 알려 준다 (#214)', (t) async {
      source.access = ContactAccess.blocked;
      source.openFails = true;
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, '설정 열기'));
      await t.pumpAndSettle();
      expect(find.text('설정을 열지 못했어요. 휴대폰 설정에서 직접 허용해 주세요.'), findsOneWidget);
    });

    testWidgets('한 번 거절(다시 물을 수 있음)에서는 설정 열기를 보여 주지 않는다 (#214)', (t) async {
      source.access = ContactAccess.denied;
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      expect(find.text('설정 열기'), findsNothing);
    });

    testWidgets('연락처가 많아 일부만 확인하면 몇 개까지 봤는지와 이어서 확인한다고 알려 준다 (#212)', (t) async {
      source.numbers = [for (var i = 0; i < 1600; i++) _num(i)];
      await open(t, deps());
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      expect(find.textContaining('휴대폰 번호 1600개 중 1500개까지 확인했어요'), findsOneWidget);
      expect(find.textContaining('다시 누르면 이어서 확인해요'), findsOneWidget);
      expect(find.textContaining('일부만 확인했어요'), findsNothing);
    });

    testWidgets('두 번째 묶음에서 하루 한도에 걸리면 한도 때문이라고 알려 준다 (#218)', (t) async {
      source.numbers = [for (var i = 0; i < 1100; i++) _num(i)];
      var calls = 0;
      await open(
          t,
          deps(send: (_) async {
            calls++;
            return calls == 1
                ? const ContactSyncResponse(ContactSyncStatus.ok,
                    matched: 0, added: 0)
                : const ContactSyncResponse(ContactSyncStatus.limit);
          }));
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      expect(find.textContaining('오늘 한도에 걸려 휴대폰 번호 1100개 중 500개까지 확인했어요'),
          findsOneWidget);
      expect(find.textContaining('내일 이어서 확인해요'), findsOneWidget);
    });

    testWidgets('연결이 끊겨 중간에 멈추면 다시 누르라고 알려 준다 (#218)', (t) async {
      source.numbers = [for (var i = 0; i < 1100; i++) _num(i)];
      var calls = 0;
      await open(
          t,
          deps(send: (_) async {
            calls++;
            return calls == 1
                ? const ContactSyncResponse(ContactSyncStatus.ok,
                    matched: 0, added: 0)
                : const ContactSyncResponse(ContactSyncStatus.failed);
          }));
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
      expect(find.textContaining('중간에 멈췄어요'), findsOneWidget);
      expect(find.textContaining('다시 누르면 이어서 확인해요'), findsOneWidget);
      expect(find.textContaining('한도'), findsNothing);
    });

    Future<void> stopAtSecondBatch(WidgetTester t, ContactSyncStatus why) async {
      source.numbers = [for (var i = 0; i < 1100; i++) _num(i)];
      var calls = 0;
      await open(
          t,
          deps(send: (_) async {
            calls++;
            return calls == 1
                ? const ContactSyncResponse(ContactSyncStatus.ok,
                    matched: 0, added: 0)
                : ContactSyncResponse(why);
          }));
      await t.tap(find.text('연락처에서 찾기'));
      await t.pumpAndSettle();
      await t.tap(find.text('연락처 허용하고 찾기'));
      await t.pumpAndSettle();
    }

    testWidgets('로그인이 풀려 멈추면 다시 로그인하라고 알려 준다 (#223)', (t) async {
      await stopAtSecondBatch(t, ContactSyncStatus.needLogin);
      expect(find.textContaining('로그인이 풀려'), findsOneWidget);
      expect(find.textContaining('다시 로그인'), findsOneWidget);
      expect(find.textContaining('휴대폰 번호 1100개 중 500개까지 확인했어요'),
          findsOneWidget);
      expect(find.textContaining('한도'), findsNothing);
      expect(find.textContaining('중간에 멈췄어요'), findsNothing);
    });

    testWidgets('한 번에 너무 많이 보내 멈추면 그 이유를 알려 준다 (#223)', (t) async {
      await stopAtSecondBatch(t, ContactSyncStatus.tooMany);
      expect(find.textContaining('한 번에 확인할 수 있는 수를 넘어'), findsOneWidget);
      expect(find.textContaining('휴대폰 번호 1100개 중 500개까지 확인했어요'),
          findsOneWidget);
      expect(find.textContaining('다시 로그인'), findsNothing);
      expect(find.textContaining('중간에 멈췄어요'), findsNothing);
    });

    testWidgets('이 폰이 기억한 지인이 있으면 화면을 열자마자 모두 해제가 보인다', (t) async {
      store.data['me'] = ['u1', 'u2', 'u3'];
      await open(t, deps());
      expect(find.text('연락처로 차단한 지인 3명'), findsOneWidget);
    });
  });
}
