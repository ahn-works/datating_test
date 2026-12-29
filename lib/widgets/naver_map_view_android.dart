// 안드로이드 앱의 네이버 지도 (#177).
// 웹(naver_map_view_web.dart)이 iframe 으로 여는 배포된 naver_map.html 을, 앱에서는 WebView 로 연다.
// 같은 주소 규칙과 같은 메시지(oomu_marker_click · oomu_map_ready · oomu_update)를 쓴다.
// 웹 빌드에는 들어가지 않는다(조건부 import 로 naver_map_view_stub.dart 에서만 부른다).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/naver_map_service.dart';
import '../ui/oomu_tokens.dart';

/// 배포된 지도 페이지. 웹과 같은 페이지라서 네이버 지도 인증(등록된 주소)도 같다.
const String kNaverMapPageUrl =
    'https://ahn-works.github.io/datating_test/naver_map.html';

/// 페이지가 보내는 메시지를 앱으로 넘기는 JavaScript 통로 이름.
const String kNaverMapChannel = 'OomuMap';

/// 지도 페이지는 `window.parent.postMessage` 로 알린다. WebView 에서는 부모가 자기 자신이라
/// 같은 창의 message 이벤트로 돌아오므로, 그것을 통로로 앱에 넘긴다.
const String kNaverMapBridgeScript =
    "window.addEventListener('message',function(e){try{var d=e.data;"
    "$kNaverMapChannel.postMessage(typeof d==='string'?d:JSON.stringify(d));}"
    "catch(x){}});";

/// 지도를 못 불러왔다고 보기까지 기다리는 시간.
const Duration kNaverMapLoadTimeout = Duration(seconds: 20);

/// 시험에서 실제 안드로이드 여부를 흉내 낼 때만 쓴다. null 이면 실제 플랫폼을 따른다.
@visibleForTesting
bool? debugNaverMapWebViewOverride;

/// 앱 안 WebView 지도를 쓸지. 실제 안드로이드 기기에서만 true 다(웹은 iframe, 그 밖은 자리표시 상자).
/// 위젯 시험은 리눅스에서 돌아 false 라서 `defaultTargetPlatform` 이 아니라 `Platform` 으로 본다.
bool useNaverMapWebView() {
  final forced = debugNaverMapWebViewOverride;
  if (forced != null) return forced;
  return !kIsWeb && Platform.isAndroid;
}

/// 마커를 지도 페이지가 읽는 모양으로 줄인다(좌표 없는 것은 뺀다). 웹 지도와 같은 규칙.
List<Map<String, dynamic>> naverMapMarkerPayload(
        List<Map<String, dynamic>>? markers) =>
    [
      for (final m in markers ?? const <Map<String, dynamic>>[])
        if (m['lat'] != null && m['lng'] != null)
          {
            'lat': m['lat'],
            'lng': m['lng'],
            'title': m['title'] ?? '',
            'category': m['category'] ?? '',
            'id': m['id'] ?? m['_id'] ?? '',
          }
    ];

/// 지도 페이지 주소. 웹(naver_map_view_web.dart)의 iframe 주소와 같은 모양이다.
/// 점 마커 모드(compact)는 마커·선택을 주소에 넣지 않고 로드 뒤 메시지로 보낸다
/// (네이버 인증이 긴 주소에서 500 을 낸다).
String buildNaverMapUrl({
  required double lat,
  required double lng,
  required String locationName,
  required int zoomLevel,
  required String clientId,
  required String ncpClientId,
  bool hideActions = false,
  bool compact = false,
  String frameId = '',
  String? selectedMarkerId,
  List<Map<String, dynamic>>? markers,
  String baseUrl = kNaverMapPageUrl,
}) {
  final buffer = StringBuffer(baseUrl)
    ..write('?lat=$lat&lng=$lng&level=$zoomLevel')
    ..write('&name=${Uri.encodeComponent(locationName)}');
  if (hideActions) buffer.write('&hideActions=true');
  if (compact) buffer.write('&compact=true&fid=$frameId');
  if (clientId.isNotEmpty) {
    buffer.write('&naverClientId=${Uri.encodeComponent(clientId)}'
        '&ncpClientId=${Uri.encodeComponent(ncpClientId)}');
  }
  if (!compact) {
    if (selectedMarkerId != null && selectedMarkerId.isNotEmpty) {
      buffer.write('&selectedId=${Uri.encodeComponent(selectedMarkerId)}');
    }
    final payload = naverMapMarkerPayload(markers);
    if (payload.isNotEmpty) {
      buffer.write('&markers=${Uri.encodeComponent(jsonEncode(payload))}');
    }
  }
  return buffer.toString();
}

/// 지도 페이지가 앱에 보낸 메시지.
class NaverMapMessage {
  final String type;
  final String id;
  final String action;
  final String frameId;
  const NaverMapMessage(
      {required this.type, this.id = '', this.action = '', this.frameId = ''});

  bool get isMarkerClick => type == 'oomu_marker_click' && id.isNotEmpty;
  bool get opensDetail => action == 'open';
  bool get isReady => type == 'oomu_map_ready';
}

/// 통로로 온 글자를 읽는다. JSON 이 아니거나 모르는 모양이면 null.
NaverMapMessage? parseNaverMapMessage(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final type = (decoded['type'] ?? '').toString();
    if (type.isEmpty) return null;
    return NaverMapMessage(
      type: type,
      id: (decoded['id'] ?? '').toString(),
      action: (decoded['action'] ?? 'select').toString(),
      frameId: (decoded['fid'] ?? '').toString(),
    );
  } catch (_) {
    return null;
  }
}

enum _MapPhase { loading, ready, failed }

class AndroidNaverMapView extends StatefulWidget {
  final double lat;
  final double lng;
  final String locationName;
  final double height;
  final double width;
  final bool hideActions;
  final List<Map<String, dynamic>>? markers;
  final String? selectedMarkerId;
  final int zoomLevel;
  final void Function(String markerId, bool shouldOpenDetail)? onMarkerTap;
  final bool compactMarkers;

  /// 지도를 못 불러왔을 때 보여 줄 대체 화면(기존 자리표시 상자: 장소 이름과 핀 버튼).
  final WidgetBuilder fallbackBuilder;

  const AndroidNaverMapView({
    super.key,
    required this.lat,
    required this.lng,
    required this.locationName,
    required this.height,
    required this.width,
    required this.hideActions,
    required this.zoomLevel,
    required this.fallbackBuilder,
    this.markers,
    this.selectedMarkerId,
    this.onMarkerTap,
    this.compactMarkers = false,
  });

  @override
  State<AndroidNaverMapView> createState() => _AndroidNaverMapViewState();
}

class _AndroidNaverMapViewState extends State<AndroidNaverMapView> {
  WebViewController? _controller;
  _MapPhase _phase = _MapPhase.loading;
  // 페이지가 안 열려서(오류) 실패가 된 경우. 안드로이드 WebView 는 오류 뒤에도 오류 페이지를 다 그리면
  // onPageFinished 를 부르므로, 이때는 준비 상태로 돌아가지 않는다. 20초 시간 초과로 실패한 뒤 뒤늦게
  // 정상으로 열린 경우와 구분한다(뒤늦게 열리면 전처럼 지도를 보여 준다).
  bool _failedByError = false;
  Timer? _timeout;
  String? _loadedUrl;
  bool _loadedCompact = false;
  final String _frameId = DateTime.now().microsecondsSinceEpoch.toString();

  bool get _isCompact =>
      widget.compactMarkers &&
      widget.markers != null &&
      widget.markers!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  WebViewController _createController() {
    return WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(OomuTokens.surfaceMuted)
      ..addJavaScriptChannel(kNaverMapChannel,
          onMessageReceived: (message) => _onMessage(message.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigationRequest,
        onPageFinished: _onPageFinished,
        onWebResourceError: _onWebResourceError,
      ));
  }

  String _currentUrl() {
    final key = NaverMapService.ncpKeyId.isNotEmpty
        ? NaverMapService.ncpKeyId
        : NaverMapService.naverClientId;
    return buildNaverMapUrl(
      lat: widget.lat,
      lng: widget.lng,
      locationName: widget.locationName,
      zoomLevel: widget.zoomLevel,
      clientId: key,
      ncpClientId: NaverMapService.naverClientId,
      hideActions: widget.hideActions,
      compact: _isCompact,
      frameId: _frameId,
      selectedMarkerId: widget.selectedMarkerId,
      markers: widget.markers,
    );
  }

  Future<void> _start() async {
    if (mounted) setState(() => _phase = _MapPhase.loading);
    try {
      await NaverMapService.ensureKeysLoaded();
    } catch (err) {
      debugPrint('[naver_map_view_android] 지도 키를 못 읽어 기본값으로 연다: $err');
    }
    if (!mounted) return;
    await _load();
  }

  Future<void> _load() async {
    var controller = _controller;
    if (controller == null) {
      // 화면(WebViewWidget)이 컨트롤러를 받아 그려지도록 만든 직후 한 번 다시 그린다.
      controller = _createController();
      setState(() => _controller = controller);
    }
    final url = _currentUrl();
    _loadedUrl = url;
    _loadedCompact = _isCompact;
    _failedByError = false;
    _timeout?.cancel();
    _timeout = Timer(kNaverMapLoadTimeout, () {
      if (mounted && _phase == _MapPhase.loading) {
        setState(() => _phase = _MapPhase.failed);
      }
    });
    try {
      await controller.loadRequest(Uri.parse(url));
    } catch (err) {
      debugPrint('[naver_map_view_android] 지도 페이지를 열지 못했다: $err');
      _fail();
    }
  }

  void _fail() {
    _failedByError = true;
    _timeout?.cancel();
    if (mounted) setState(() => _phase = _MapPhase.failed);
  }

  FutureOr<NavigationDecision> _onNavigationRequest(NavigationRequest request) {
    // 지도 페이지 안의 이동(그림 조각·스크립트 포함)은 그대로 둔다.
    if (!request.isMainFrame || request.url.startsWith(kNaverMapPageUrl)) {
      return NavigationDecision.navigate;
    }
    // 길찾기·네이버 지도에서 보기처럼 다른 주소로 가려는 것은 앱 안 지도를 떠나지 않고 바깥에서 연다.
    final uri = Uri.tryParse(request.url);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
    }
    return NavigationDecision.prevent;
  }

  Future<void> _onPageFinished(String url) async {
    if (!mounted) return;
    if (_failedByError) return; // 오류 페이지가 그려진 것이지 지도가 열린 것이 아니다
    _timeout?.cancel();
    setState(() => _phase = _MapPhase.ready);
    try {
      await _controller?.runJavaScript(kNaverMapBridgeScript);
    } catch (err) {
      debugPrint('[naver_map_view_android] 메시지 통로를 못 열었다: $err');
    }
    if (!mounted) return;
    // 지도 페이지는 아직 안 그려졌으면 받은 갱신을 보관했다가 그릴 때 적용한다.
    await _postCompactUpdate();
  }

  void _onWebResourceError(WebResourceError error) {
    // 지도 그림 조각 하나 못 받은 것은 지도 전체 실패가 아니다. 페이지 자체가 안 열릴 때만 실패로 본다.
    if (error.isForMainFrame ?? true) _fail();
  }

  void _onMessage(String raw) {
    final message = parseNaverMapMessage(raw);
    if (message == null) return;
    if (message.isReady) {
      if (_isCompact && message.frameId == _frameId) {
        unawaited(_postCompactUpdate());
      }
      return;
    }
    if (message.isMarkerClick) {
      widget.onMarkerTap?.call(message.id, message.opensDetail);
    }
  }

  Future<void> _postCompactUpdate() async {
    final controller = _controller;
    if (controller == null || !_isCompact || _phase != _MapPhase.ready) return;
    final payload = jsonEncode({
      'type': 'oomu_update',
      'markers': naverMapMarkerPayload(widget.markers),
      'selectedId': widget.selectedMarkerId ?? '',
      'lat': widget.lat,
      'lng': widget.lng,
      'level': widget.zoomLevel,
    });
    try {
      await controller.runJavaScript("window.postMessage(${jsonEncode(payload)}, '*');");
    } catch (err) {
      debugPrint('[naver_map_view_android] 지도 갱신을 보내지 못했다: $err');
    }
  }

  @override
  void didUpdateWidget(covariant AndroidNaverMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller == null || _phase == _MapPhase.failed) return;
    if (_isCompact && _loadedCompact) {
      // 점 마커 모드는 중심·확대·마커·선택이 바뀌어도 같은 지도를 다시 열지 않고 메시지로 갱신한다
      // (웹과 같다. 다시 열면 지도가 깜박이고 네이버 인증을 또 받는다).
      unawaited(_postCompactUpdate());
      return;
    }
    if (_loadedUrl != _currentUrl()) {
      setState(() => _phase = _MapPhase.loading);
      unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(OomuTokens.r16),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: switch (_phase) {
          _MapPhase.failed => _buildFailed(context),
          _ => _buildMap(),
        },
      ),
    );
  }

  Widget _buildMap() {
    final controller = _controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (controller != null)
          WebViewWidget(
            controller: controller,
            // 목록 안에서도 한 손가락으로 지도를 움직일 수 있게 지도가 먼저 받는다.
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(
                  () => EagerGestureRecognizer()),
            },
          ),
        if (_phase == _MapPhase.loading)
          Container(
            key: const ValueKey('naver_map_loading'),
            color: OomuTokens.surfaceMuted,
            alignment: Alignment.center,
            child: const Text(
              '지도를 불러오는 중이에요',
              style: TextStyle(
                fontSize: OomuTokens.fs13,
                fontWeight: FontWeight.w500,
                color: OomuTokens.textMuted,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFailed(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.fallbackBuilder(context),
        Positioned(
          top: OomuTokens.s8,
          right: OomuTokens.s8,
          child: TextButton(
            key: const ValueKey('naver_map_retry'),
            onPressed: _start,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: Colors.white,
              foregroundColor: OomuTokens.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r12),
              ),
            ),
            child: const Text(
              '지도 다시 불러오기',
              style: TextStyle(
                fontSize: OomuTokens.fs13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
