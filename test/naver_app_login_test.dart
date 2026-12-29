import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/naver_app_login.dart';

/// #175 — 안드로이드 앱에서 네이버 로그인을 마치고 앱으로 돌아오는 길.
/// 앱 -> 네이버 -> github.io 콜백 -> oomu://naver/callback -> 앱.
void main() {
  group('naverAppAuthorizeUri', () {
    test('웹과 같은 콜백 주소로 돌아오게 하고, 앱 로그인임을 state 로 알린다', () {
      final uri = naverAppAuthorizeUri(clientId: 'CID', state: 'naverapp_abc');
      expect(uri.host, 'nid.naver.com');
      expect(uri.path, '/oauth2.0/authorize');
      expect(uri.queryParameters, {
        'response_type': 'code',
        'client_id': 'CID',
        'redirect_uri': kNaverWebCallback,
        'state': 'naverapp_abc',
      });
      expect(kNaverWebCallback, 'https://ahn-works.github.io/datating_test/');
    });
  });

  group('naverChallengeFor', () {
    test('RFC 7636 부록 B 의 예시값과 같다(서버 functions/test/proxy.test.js 와 같은 값)', () {
      expect(naverChallengeFor('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
          'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
    });

    test('서버 코드와 앱 코드가 같은 값을 쓴다(서버 시험에 같은 예시값이 들어 있다)', () {
      final server = File('functions/test/proxy.test.js').readAsStringSync();
      expect(server, contains('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'));
      expect(server, contains('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM'));
      final app = File('functions/app.js').readAsStringSync();
      expect(app, contains("base64url"));
      expect(app, contains("'~'"));
      // 앱이 보내는 구분 글자('~')가 base64url 글자에 없다
      expect(base64Url.encode(List<int>.generate(256, (i) => i)), isNot(contains('~')));
    });
  });

  group('NaverAppLoginFlow', () {
    late List<(String, String)> exchanged;
    late NaverAppLoginFlow flow;

    Uri link(Map<String, String> q,
            {String scheme = 'oomu', String host = 'naver'}) =>
        Uri(scheme: scheme, host: host, path: '/callback', queryParameters: q);

    setUp(() {
      exchanged = [];
      flow = NaverAppLoginFlow(exchange: (code, state) async {
        exchanged.add((code, state));
      });
    });

    test('begin 은 앱용 state 를 만들고 매번 다르다', () {
      final a = flow.begin();
      final b = flow.begin();
      expect(a, startsWith('naverapp_'));
      expect(b, startsWith('naverapp_'));
      expect(a, isNot(b));
    });

    test('state 는 naverapp_<난수>.<challenge(43자)> 모양이다(서버가 같은 모양만 기기 묶기로 확인한다)', () {
      final state = flow.begin();
      expect(RegExp(r'^naverapp_[0-9a-f]{32}\.[A-Za-z0-9_-]{43}$').hasMatch(state),
          isTrue, reason: state);
    });

    test('다른 주소는 건드리지 않는다', () async {
      final state = flow.begin();
      for (final u in [
        link({'code': 'C', 'state': state}, scheme: 'https'),
        link({'code': 'C', 'state': state}, host: 'kakao'),
      ]) {
        expect(await flow.handle(u), NaverAppLoginResult.ignored);
      }
      expect(exchanged, isEmpty);
    });

    test('로그인을 시작한 적이 없으면 들어온 링크를 무시한다', () async {
      expect(await flow.handle(link({'code': 'C', 'state': 'naverapp_x'})),
          NaverAppLoginResult.ignored);
      expect(exchanged, isEmpty);
    });

    test('내가 보낸 state 가 돌아오면 서버에 코드를 보내 로그인한다', () async {
      final state = flow.begin();
      expect(await flow.handle(link({'code': 'C1', 'state': state})),
          NaverAppLoginResult.success);
      expect(exchanged.length, 1);
      expect(exchanged.single.$1, 'C1');
      // 서버에는 '<state>~<verifier>' 로 간다. state 는 그대로, verifier 는 따로 붙는다.
      final parts = exchanged.single.$2.split('~');
      expect(parts.length, 2);
      expect(parts[0], state);
    });

    test('서버에 보내는 verifier 의 해시가 state 에 실은 challenge 와 같다(기기 묶기)', () async {
      final state = flow.begin();
      await flow.handle(link({'code': 'C1', 'state': state}));
      final parts = exchanged.single.$2.split('~');
      final verifier = parts[1];
      expect(RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(verifier), isTrue);
      expect(naverChallengeFor(verifier), state.split('.').last);
    });

    test('verifier 는 네이버로 가는 주소·state·돌아오는 링크 어디에도 드러나지 않는다', () async {
      final state = flow.begin();
      final authorize = naverAppAuthorizeUri(clientId: 'CID', state: state);
      await flow.handle(link({'code': 'C1', 'state': state}));
      final verifier = exchanged.single.$2.split('~')[1];
      expect(state, isNot(contains(verifier)));
      expect(authorize.toString(), isNot(contains(verifier)));
    });

    test('로그인을 다시 시작하면 앞 로그인의 state 로는 서버에 보내지 않고, 새 verifier 를 쓴다', () async {
      final first = flow.begin();
      final second = flow.begin();
      expect(await flow.handle(link({'code': 'C', 'state': first})),
          NaverAppLoginResult.stateMismatch);
      expect(exchanged, isEmpty);
      expect(await flow.handle(link({'code': 'C', 'state': second})),
          NaverAppLoginResult.success);
      final verifier = exchanged.single.$2.split('~')[1];
      expect(naverChallengeFor(verifier), second.split('.').last);
    });

    test('난수를 주입하면 같은 verifier 가 나온다(시험용), 기본은 매번 다르다', () async {
      Future<String> verifierOf(NaverAppLoginFlow f) async {
        final out = <String>[];
        final g = NaverAppLoginFlow(exchange: (c, s) async => out.add(s), random: Random(7));
        final st = g.begin();
        await g.handle(link({'code': 'C', 'state': st}));
        return out.single.split('~')[1];
      }

      expect(await verifierOf(flow), await verifierOf(flow));
      final a = flow.begin();
      await flow.handle(link({'code': 'C', 'state': a}));
      final b = flow.begin();
      await flow.handle(link({'code': 'C', 'state': b}));
      expect(exchanged[0].$2.split('~')[1], isNot(exchanged[1].$2.split('~')[1]));
    });

    test('같은 링크가 또 들어와도 한 번만 처리한다(옛 코드 재사용 방지)', () async {
      final state = flow.begin();
      final u = link({'code': 'C1', 'state': state});
      expect(await flow.handle(u), NaverAppLoginResult.success);
      expect(await flow.handle(u), NaverAppLoginResult.ignored);
      expect(exchanged.length, 1);
    });

    test('state 가 다르면 서버에 보내지 않고, 진행 중인 로그인은 그대로 둔다', () async {
      final state = flow.begin();
      expect(await flow.handle(link({'code': 'C', 'state': 'naverapp_other'})),
          NaverAppLoginResult.stateMismatch);
      expect(await flow.handle(link({'code': 'C'})),
          NaverAppLoginResult.stateMismatch);
      expect(exchanged, isEmpty);
      // 가짜 링크가 진짜 로그인을 지우지 못한다
      expect(await flow.handle(link({'code': 'C2', 'state': state})),
          NaverAppLoginResult.success);
    });

    test('네이버에서 취소하면 서버에 보내지 않고 취소로 알린다', () async {
      final state = flow.begin();
      final r = await flow.handle(link({
        'error': 'access_denied',
        'error_description': 'Canceled By User',
        'state': state,
      }));
      expect(r, NaverAppLoginResult.cancelled);
      expect(exchanged, isEmpty);
      // 취소 뒤에는 같은 state 로 더 처리하지 않는다
      expect(await flow.handle(link({'code': 'C', 'state': state})),
          NaverAppLoginResult.ignored);
    });

    test('다른 state 의 취소 링크는 진행 중인 로그인을 취소시키지 못한다', () async {
      final state = flow.begin();
      expect(await flow.handle(link({'error': 'access_denied', 'state': 'naverapp_other'})),
          NaverAppLoginResult.stateMismatch);
      expect(await flow.handle(link({'code': 'C', 'state': state})),
          NaverAppLoginResult.success);
    });

    test('서버 확인이 실패하면 실패로 알리고 다시 쓰지 못하게 한다', () async {
      final failing = NaverAppLoginFlow(exchange: (code, state) async {
        throw StateError('server said no');
      });
      final state = failing.begin();
      final u = link({'code': 'C', 'state': state});
      expect(await failing.handle(u), NaverAppLoginResult.failed);
      expect(failing.lastError, isA<StateError>());
      expect(await failing.handle(u), NaverAppLoginResult.ignored);
    });
  });

  group('설정이 서로 맞는다 (앱 주소 · 안드로이드 · 웹 넘김 페이지)', () {
    test('AndroidManifest 가 같은 주소를 받는다', () {
      final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(m, contains('android:scheme="$kNaverAppScheme"'));
      expect(m, contains('android:host="$kNaverAppHost"'));
      expect(m, contains('android.intent.action.VIEW'));
      expect(m, contains('android.intent.category.BROWSABLE'));
      // Flutter 기본 딥링크 처리를 끄지 않으면 앱이 알 수 없는 화면 주소로 이동하려 한다.
      expect(m, contains('flutter_deeplinking_enabled'));
    });

    test('웹 넘김 페이지(index.html)가 같은 앱 주소로 보낸다', () {
      final h = File('web/index.html').readAsStringSync();
      expect(h, contains('$kNaverAppScheme://$kNaverAppHost/callback'));
      expect(h, contains('naverapp_'));
      // 앱 로그인이 아닌 웹 로그인은 건드리지 않는다
      expect(h, contains('flutter_bootstrap.js'));
    });
  });
}
