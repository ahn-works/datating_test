import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/naver_map_service.dart';
import 'package:oomu_app/widgets/naver_map_view.dart';
import 'package:oomu_app/widgets/naver_map_view_android.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// #177 — 안드로이드 앱에는 네이버 지도가 없고 회색 상자와 장소 이름만 나왔다.
/// 앱 안 WebView 로 배포된 naver_map.html 을 연다. 실제 WebView 는 시험에서 못 띄우므로
/// webview_flutter 의 플랫폼 인터페이스를 가짜로 바꿔 끼워, 우리 쪽 동작(주소·상태·메시지·이동 제한)을 본다.
class _FakeController extends PlatformWebViewController {
  _FakeController(super.params) : super.implementation();

  final List<String> loaded = [];
  final List<String> scripts = [];
  final Map<String, JavaScriptChannelParams> channels = {};
  _FakeNavigation? navigation;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> addJavaScriptChannel(
      JavaScriptChannelParams javaScriptChannelParams) async {
    channels[javaScriptChannelParams.name] = javaScriptChannelParams;
  }

  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {
    navigation = handler as _FakeNavigation;
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    loaded.add(params.uri.toString());
  }

  @override
  Future<void> runJavaScript(String javaScript) async {
    scripts.add(javaScript);
  }

  void sendFromPage(String message) =>
      channels[kNaverMapChannel]!.onMessageReceived(
          JavaScriptMessage(message: message));
}

class _FakeNavigation extends PlatformNavigationDelegate {
  _FakeNavigation(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageFinished;
  WebResourceErrorCallback? onWebResourceError;

  @override
  Future<void> setOnNavigationRequest(
      NavigationRequestCallback onNavigationRequest) async {
    this.onNavigationRequest = onNavigationRequest;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    this.onPageFinished = onPageFinished;
  }

  @override
  Future<void> setOnWebResourceError(
      WebResourceErrorCallback onWebResourceError) async {
    this.onWebResourceError = onWebResourceError;
  }
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(key: ValueKey('fake_webview'));
}

class _FakePlatform extends WebViewPlatform {
  final List<_FakeController> controllers = [];

  @override
  PlatformWebViewController createPlatformWebViewController(
      PlatformWebViewControllerCreationParams params) {
    final controller = _FakeController(params);
    controllers.add(controller);
    return controller;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _FakeNavigation(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _FakeWidget(params);
}

const _markers = <Map<String, dynamic>>[
  {'id': 'm1', 'lat': 37.5563, 'lng': 126.9236, 'title': '홍대 번개', 'category': '술'},
  {'id': 'm2', 'lat': 37.5445, 'lng': 127.0557, 'title': '성수 커피', 'category': '카페'},
  {'id': 'no-pos', 'title': '좌표 없음'},
];

Future<void> _pumpMap(
  WidgetTester tester, {
  List<Map<String, dynamic>>? markers = _markers,
  String? selectedId,
  bool compact = false,
  bool hideActions = false,
  void Function(String, bool)? onTap,
  double height = 300,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: NaverMapView(
        lat: 37.5563,
        lng: 126.9236,
        locationName: '홍대입구역',
        height: height,
        width: 336,
        markers: markers,
        selectedMarkerId: selectedId,
        compactMarkers: compact,
        hideActions: hideActions,
        onMarkerTap: onTap,
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  group('주소와 메시지 (순수 함수)', () {
    const base = kNaverMapPageUrl;

    test('웹 지도와 같은 모양으로 주소를 만든다', () {
      final url = buildNaverMapUrl(
        lat: 37.5,
        lng: 127.0,
        locationName: '홍대 입구',
        zoomLevel: 4,
        clientId: 'KEY1',
        ncpClientId: 'KEY2',
        hideActions: true,
        selectedMarkerId: 'm1',
        markers: _markers,
      );
      expect(url, startsWith('$base?lat=37.5&lng=127.0&level=4&name='));
      final uri = Uri.parse(url);
      expect(uri.queryParameters['name'], '홍대 입구');
      expect(uri.queryParameters['hideActions'], 'true');
      expect(uri.queryParameters['naverClientId'], 'KEY1');
      expect(uri.queryParameters['ncpClientId'], 'KEY2');
      expect(uri.queryParameters['selectedId'], 'm1');
      expect(uri.queryParameters.containsKey('compact'), isFalse);
      final markers = jsonDecode(uri.queryParameters['markers']!) as List;
      expect(markers.map((m) => m['id']), ['m1', 'm2']);
      expect(markers.first['title'], '홍대 번개');
    });

    test('점 마커(compact) 모드는 마커·선택을 주소에 넣지 않는다', () {
      final url = buildNaverMapUrl(
        lat: 37.5,
        lng: 127.0,
        locationName: '검색 결과',
        zoomLevel: 3,
        clientId: 'KEY1',
        ncpClientId: 'KEY2',
        compact: true,
        frameId: 'f-77',
        selectedMarkerId: 'm1',
        markers: _markers,
      );
      final q = Uri.parse(url).queryParameters;
      expect(q['compact'], 'true');
      expect(q['fid'], 'f-77');
      expect(q.containsKey('markers'), isFalse);
      expect(q.containsKey('selectedId'), isFalse);
    });

    test('키가 비어 있으면 키 인자를 붙이지 않고, 마커가 없으면 markers 도 없다', () {
      final url = buildNaverMapUrl(
        lat: 1,
        lng: 2,
        locationName: '장소',
        zoomLevel: 3,
        clientId: '',
        ncpClientId: '',
      );
      final q = Uri.parse(url).queryParameters;
      expect(q.containsKey('naverClientId'), isFalse);
      expect(q.containsKey('markers'), isFalse);
    });

    test('좌표 없는 마커는 뺀다', () {
      final payload = naverMapMarkerPayload(_markers);
      expect(payload.length, 2);
      expect(naverMapMarkerPayload(null), isEmpty);
    });

    test('페이지 메시지를 읽는다', () {
      final click = parseNaverMapMessage(
          jsonEncode({'type': 'oomu_marker_click', 'id': 'm1', 'action': 'open'}))!;
      expect(click.isMarkerClick, isTrue);
      expect(click.opensDetail, isTrue);
      final select = parseNaverMapMessage(
          jsonEncode({'type': 'oomu_marker_click', 'id': 'm2'}))!;
      expect(select.opensDetail, isFalse);
      final ready = parseNaverMapMessage(
          jsonEncode({'type': 'oomu_map_ready', 'fid': 'f-1'}))!;
      expect(ready.isReady, isTrue);
      expect(ready.frameId, 'f-1');
    });

    test('모르는 글자·빈 id 는 무시한다', () {
      expect(parseNaverMapMessage('not json'), isNull);
      expect(parseNaverMapMessage('[1,2]'), isNull);
      expect(parseNaverMapMessage('{}'), isNull);
      expect(
          parseNaverMapMessage(jsonEncode({'type': 'oomu_marker_click', 'id': ''}))!
              .isMarkerClick,
          isFalse);
    });
  });

  group('안드로이드 앱 지도 화면', () {
    late _FakePlatform platform;

    setUp(() {
      platform = _FakePlatform();
      WebViewPlatform.instance = platform;
      debugNaverMapWebViewOverride = true;
    });

    tearDown(() {
      debugNaverMapWebViewOverride = null;
    });

    _FakeController ctrl() => platform.controllers.single;

    testWidgets('안드로이드가 아니면 기존 자리표시 상자를 그대로 쓴다', (tester) async {
      debugNaverMapWebViewOverride = false;
      await _pumpMap(tester);
      expect(platform.controllers, isEmpty);
      expect(find.text('네이버 지도'), findsOneWidget);
      expect(find.text('홍대입구역'), findsOneWidget);
    });

    testWidgets('처음에는 불러오는 중 상태로 지도 페이지를 연다', (tester) async {
      await _pumpMap(tester, selectedId: 'm1');
      expect(find.byKey(const ValueKey('naver_map_loading')), findsOneWidget);
      expect(find.text('지도를 불러오는 중이에요'), findsOneWidget);
      expect(find.byKey(const ValueKey('fake_webview')), findsOneWidget);
      expect(ctrl().loaded.length, 1);
      final url = Uri.parse(ctrl().loaded.single);
      expect(ctrl().loaded.single, startsWith(kNaverMapPageUrl));
      expect(url.queryParameters['selectedId'], 'm1');
      expect(url.queryParameters.containsKey('markers'), isTrue);
    });

    testWidgets('페이지가 다 열리면 불러오는 중 표시가 사라지고 메시지 통로가 열린다', (tester) async {
      await _pumpMap(tester);
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      expect(find.byKey(const ValueKey('naver_map_loading')), findsNothing);
      expect(ctrl().scripts, contains(kNaverMapBridgeScript));
    });

    testWidgets('핀을 누르면 앱으로 알려 준다(선택과 상세 열기 구분)', (tester) async {
      final taps = <String>[];
      await _pumpMap(tester, onTap: (id, open) => taps.add('$id:$open'));
      ctrl().sendFromPage(
          jsonEncode({'type': 'oomu_marker_click', 'id': 'm1', 'action': 'select'}));
      ctrl().sendFromPage(
          jsonEncode({'type': 'oomu_marker_click', 'id': 'm2', 'action': 'open'}));
      ctrl().sendFromPage('깨진 글자');
      ctrl().sendFromPage(jsonEncode({'type': 'oomu_marker_click', 'id': ''}));
      expect(taps, ['m1:false', 'm2:true']);
    });

    testWidgets('다른 주소로 가려는 이동(길찾기 등)은 막고 바깥에서 연다', (tester) async {
      await _pumpMap(tester);
      final nav = ctrl().navigation!;
      final inPage = await nav.onNavigationRequest!(const NavigationRequest(
          url: '$kNaverMapPageUrl?lat=1&lng=2', isMainFrame: true));
      expect(inPage, NavigationDecision.navigate);
      final subFrame = await nav.onNavigationRequest!(const NavigationRequest(
          url: 'https://openapi.map.naver.com/x', isMainFrame: false));
      expect(subFrame, NavigationDecision.navigate);
      final outside = await nav.onNavigationRequest!(const NavigationRequest(
          url: 'https://map.naver.com/p/search/abc', isMainFrame: true));
      expect(outside, NavigationDecision.prevent);
    });

    testWidgets('페이지가 안 열리면 기존 상자와 다시 불러오기 버튼을 보여 준다', (tester) async {
      await _pumpMap(tester);
      ctrl().navigation!.onWebResourceError!(const WebResourceError(
          errorCode: -2, description: 'net::ERR_INTERNET_DISCONNECTED', isForMainFrame: true));
      await tester.pump();
      expect(find.byKey(const ValueKey('naver_map_retry')), findsOneWidget);
      expect(find.text('지도 다시 불러오기'), findsOneWidget);
      expect(find.text('홍대입구역'), findsOneWidget);
      expect(find.byKey(const ValueKey('fake_webview')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('naver_map_retry')));
      await tester.pump();
      expect(ctrl().loaded.length, 2);
      expect(find.byKey(const ValueKey('naver_map_loading')), findsOneWidget);
      expect(find.byKey(const ValueKey('naver_map_retry')), findsNothing);
    });

    testWidgets('페이지가 안 열린 뒤 오류 화면 때문에 페이지 완료가 불려도 실패 상태를 유지한다', (tester) async {
      // 안드로이드 WebView 는 오류가 난 뒤에도 오류 페이지를 다 그리면 onPageFinished 를 부른다.
      await _pumpMap(tester);
      ctrl().navigation!.onWebResourceError!(const WebResourceError(
          errorCode: -2, description: 'net::ERR_INTERNET_DISCONNECTED', isForMainFrame: true));
      await tester.pump();
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      expect(find.byKey(const ValueKey('naver_map_retry')), findsOneWidget);
      expect(find.byKey(const ValueKey('fake_webview')), findsNothing);
      // 메시지 통로도 열지 않는다(오류 페이지에 스크립트를 넣지 않는다)
      expect(ctrl().scripts, isEmpty);

      // 다시 불러오기 뒤에는 정상 흐름대로 준비 상태가 된다
      await tester.tap(find.byKey(const ValueKey('naver_map_retry')));
      await tester.pump();
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      expect(find.byKey(const ValueKey('naver_map_retry')), findsNothing);
      expect(find.byKey(const ValueKey('fake_webview')), findsOneWidget);
    });

    testWidgets('지도 조각 하나 못 받은 것은 실패로 보지 않는다', (tester) async {
      await _pumpMap(tester);
      ctrl().navigation!.onWebResourceError!(const WebResourceError(
          errorCode: -2, description: 'tile', isForMainFrame: false));
      await tester.pump();
      expect(find.byKey(const ValueKey('naver_map_retry')), findsNothing);
      expect(find.byKey(const ValueKey('fake_webview')), findsOneWidget);
    });

    testWidgets('20초 안에 안 열리면 실패로 본다', (tester) async {
      await _pumpMap(tester);
      await tester.pump(kNaverMapLoadTimeout + const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('naver_map_retry')), findsOneWidget);
    });

    testWidgets('20초가 지나 실패로 본 뒤 뒤늦게 정상으로 열리면 지도를 다시 보여 준다', (tester) async {
      await _pumpMap(tester);
      await tester.pump(kNaverMapLoadTimeout + const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('naver_map_retry')), findsOneWidget);
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      expect(find.byKey(const ValueKey('naver_map_retry')), findsNothing);
      expect(find.byKey(const ValueKey('fake_webview')), findsOneWidget);
    });

    testWidgets('열린 뒤에는 시간이 지나도 실패로 바뀌지 않는다', (tester) async {
      await _pumpMap(tester);
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      await tester.pump(kNaverMapLoadTimeout + const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('naver_map_retry')), findsNothing);
    });

    testWidgets('점 마커 모드는 지도를 다시 열지 않고 메시지로 갱신한다', (tester) async {
      await _pumpMap(tester, compact: true, selectedId: 'm1');
      final first = Uri.parse(ctrl().loaded.single).queryParameters;
      expect(first['compact'], 'true');
      expect(first.containsKey('markers'), isFalse);

      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      List<String> updates() => ctrl()
          .scripts
          .where((s) => s.startsWith('window.postMessage('))
          .toList();
      expect(updates().length, 1);
      expect(updates().single, contains('oomu_update'));
      expect(updates().single, contains('홍대 번개'));
      expect(updates().single, isNot(contains('좌표 없음')));

      // 고른 마커가 바뀌어도 같은 지도(주소 그대로)에 갱신만 보낸다
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NaverMapView(
            lat: 37.5563,
            lng: 126.9236,
            locationName: '홍대입구역',
            height: 300,
            width: 336,
            markers: _markers,
            selectedMarkerId: 'm2',
            compactMarkers: true,
            onMarkerTap: (_, __) {},
          ),
        ),
      ));
      await tester.pump();
      expect(ctrl().loaded.length, 1);
      expect(updates().length, 2);
      expect(updates().last, contains('m2'));
    });

    testWidgets('점 마커 모드는 중심·확대·이름이 바뀌어도 지도를 다시 열지 않는다', (tester) async {
      await _pumpMap(tester, compact: true, selectedId: 'm1');
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NaverMapView(
            lat: 37.60,
            lng: 127.10,
            locationName: '다른 장소',
            height: 300,
            width: 336,
            markers: _markers,
            selectedMarkerId: 'm2',
            zoomLevel: 5,
            compactMarkers: true,
            onMarkerTap: (_, __) {},
          ),
        ),
      ));
      await tester.pump();
      expect(ctrl().loaded.length, 1);
      final last = ctrl().scripts.where((s) => s.startsWith('window.postMessage(')).last;
      expect(last, contains('37.6'));
      expect(last, contains('m2'));
    });

    testWidgets('점 마커 모드: 지도가 준비됐다는 메시지를 받으면 다시 한 번 보낸다', (tester) async {
      await _pumpMap(tester, compact: true);
      final fid =
          Uri.parse(ctrl().loaded.single).queryParameters['fid']!;
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      ctrl().sendFromPage(jsonEncode({'type': 'oomu_map_ready', 'fid': fid}));
      await tester.pump();
      final updates =
          ctrl().scripts.where((s) => s.startsWith('window.postMessage('));
      expect(updates.length, 2);
      // 다른 지도 창의 준비 메시지는 무시한다
      ctrl().sendFromPage(jsonEncode({'type': 'oomu_map_ready', 'fid': 'other'}));
      await tester.pump();
      expect(
          ctrl().scripts.where((s) => s.startsWith('window.postMessage(')).length,
          2);
    });

    testWidgets('일반 모드에서 마커·선택이 바뀌면 지도 페이지를 다시 연다', (tester) async {
      await _pumpMap(tester, selectedId: 'm1');
      ctrl().navigation!.onPageFinished!(kNaverMapPageUrl);
      await tester.pump();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NaverMapView(
            lat: 37.5563,
            lng: 126.9236,
            locationName: '홍대입구역',
            height: 300,
            width: 336,
            markers: _markers,
            selectedMarkerId: 'm2',
            onMarkerTap: (_, __) {},
          ),
        ),
      ));
      await tester.pump();
      expect(ctrl().loaded.length, 2);
      expect(Uri.parse(ctrl().loaded.last).queryParameters['selectedId'], 'm2');
    });

    testWidgets('작은 높이에서도 실패 화면이 넘치지 않는다', (tester) async {
      await _pumpMap(tester, height: 200);
      ctrl().navigation!.onWebResourceError!(const WebResourceError(
          errorCode: -2, description: 'x', isForMainFrame: true));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('naver_map_retry')), findsOneWidget);
    });

    testWidgets('지도 키를 불러온 뒤에 연다(키 값이 주소에 들어간다)', (tester) async {
      await _pumpMap(tester);
      final q = Uri.parse(ctrl().loaded.single).queryParameters;
      expect(q['naverClientId'], NaverMapService.ncpKeyId);
      expect(q['ncpClientId'], NaverMapService.naverClientId);
    });
  });
}
