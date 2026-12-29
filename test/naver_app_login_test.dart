import 'dart:io';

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
      expect(exchanged, [('C1', state)]);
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
