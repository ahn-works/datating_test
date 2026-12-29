// ignore: avoid_web_libraries_in_flutter
import 'dart:async';
// ignore: avoid_web_libraries_in_flutter
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import '../ui/oomu_tokens.dart';
import '../services/naver_map_service.dart';
import 'naver_map_view_types.dart';

Widget buildNaverMapWidget({
  required double lat,
  required double lng,
  required String locationName,
  required double height,
  required double width,
  bool hideActions = false,
  List<Map<String, dynamic>>? markers,
  String? selectedMarkerId,
  int zoomLevel = 3,
  void Function(String markerId, bool shouldOpenDetail)? onMarkerTap,
  bool compactMarkers = false,
}) {
  return _NaverMapWebView(
    lat: lat,
    lng: lng,
    locationName: locationName,
    height: height,
    width: width,
    hideActions: hideActions,
    markers: markers,
    selectedMarkerId: selectedMarkerId,
    zoomLevel: zoomLevel,
    onMarkerTap: onMarkerTap,
    compactMarkers: compactMarkers,
  );
}

/// 이미 등록된 viewType 재등록(ArgumentError)을 막기 위한 등록 이력
final Set<String> _registeredViewTypes = <String>{};

/// 일반 지도 창의 이름. 주소가 같을 때만 같은 이름을 준다(#191).
final NaverMapViewTypes _viewTypes = NaverMapViewTypes();

/// 점 마커 모드 지도 창에 붙이는 번호. 화면마다 따로 쓰므로 겹치지 않아야 한다.
int _compactSerial = 0;

class _NaverMapWebView extends StatefulWidget {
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

  const _NaverMapWebView({
    required this.lat,
    required this.lng,
    required this.locationName,
    required this.height,
    required this.width,
    required this.hideActions,
    this.markers,
    this.selectedMarkerId,
    required this.zoomLevel,
    this.onMarkerTap,
    this.compactMarkers = false,
  });

  @override
  State<_NaverMapWebView> createState() => _NaverMapWebViewState();
}

class _NaverMapWebViewState extends State<_NaverMapWebView> {
  StreamSubscription<html.MessageEvent>? _msgSub;
  bool _keysReady = NaverMapService.ncpKeyId.isNotEmpty ||
      NaverMapService.naverClientId.isNotEmpty;

  /// 점 마커 모드: 지도 창(iframe)을 한 번만 열고, 마커·선택·중심은 메시지로 갱신한다.
  html.IFrameElement? _compactFrame;
  final String _frameId = DateTime.now().microsecondsSinceEpoch.toString();
  final int _serial = _compactSerial++;
  bool _compactReady = false;

  @override
  void initState() {
    super.initState();
    NaverMapService.ensureKeysLoaded().then((_) {
      if (mounted) {
        setState(() {
          _keysReady = true;
        });
      }
    });
    _msgSub = html.window.onMessage.listen((event) {
      _handleCompactReady(event);
      if (widget.onMarkerTap == null) return;
      try {
        final raw = event.data;
        final Map<String, dynamic> decoded = raw is String
            ? jsonDecode(raw) as Map<String, dynamic>
            : Map<String, dynamic>.from(raw as Map);
        if (decoded['type'] == 'oomu_marker_click') {
          final id = (decoded['id'] ?? '').toString();
          final action = (decoded['action'] ?? 'select').toString();
          if (id.isNotEmpty) {
            widget.onMarkerTap!(id, action == 'open');
          }
        }
      } catch (err) { debugPrint('[naver_map_view_web] 실패를 무시했음: $err'); }
    });
  }

  bool get _isCompact =>
      widget.compactMarkers &&
      widget.markers != null &&
      widget.markers!.isNotEmpty;

  List<Map<String, dynamic>> _markerPayload() => [
        for (final m in widget.markers ?? const <Map<String, dynamic>>[])
          if (m['lat'] != null && m['lng'] != null)
            {
              'lat': m['lat'],
              'lng': m['lng'],
              'title': m['title'] ?? '',
              'category': m['category'] ?? '',
              'id': m['id'] ?? m['_id'] ?? '',
            }
      ];

  void _handleCompactReady(html.MessageEvent event) {
    final frame = _compactFrame;
    if (frame == null) return;
    try {
      final raw = event.data;
      final decoded = raw is String ? jsonDecode(raw) : raw;
      // 창 객체끼리의 == 비교는 웹에서 믿기 어렵다. 지도 창이 실어 보낸 고유 번호(fid)로 맞춘다.
      if (decoded is Map &&
          decoded['type'] == 'oomu_map_ready' &&
          decoded['fid'] == _frameId) {
        _compactReady = true;
        _postCompactUpdate();
      }
    } catch (err) { debugPrint('[naver_map_view_web] 실패를 무시했음: $err'); }
  }

  void _postCompactUpdate() {
    final frame = _compactFrame;
    if (frame == null || !_compactReady || !_isCompact) return;
    frame.contentWindow?.postMessage(
      jsonEncode({
        'type': 'oomu_update',
        'markers': _markerPayload(),
        'selectedId': widget.selectedMarkerId ?? '',
        'lat': widget.lat,
        'lng': widget.lng,
        'level': widget.zoomLevel,
      }),
      '*',
    );
  }

  @override
  void didUpdateWidget(covariant _NaverMapWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isCompact) _postCompactUpdate();
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actionSuffix = widget.hideActions ? '-clean' : '';
    final naverId = NaverMapService.ncpKeyId.isNotEmpty
        ? NaverMapService.ncpKeyId
        : (NaverMapService.naverClientId.isNotEmpty
            ? NaverMapService.naverClientId
            : 'p91m5d3qax');

    String markersQuery = '';
    if (widget.markers != null && widget.markers!.isNotEmpty) {
      try {
        final jsonStr = jsonEncode(widget.markers!
            .where((m) => m['lat'] != null && m['lng'] != null)
            .map((m) => {
                  'lat': m['lat'],
                  'lng': m['lng'],
                  'title': m['title'] ?? '',
                  'category': m['category'] ?? '',
                  'id': m['id'] ?? m['_id'] ?? '',
                })
            .toList());
        markersQuery = '&markers=${Uri.encodeComponent(jsonStr)}';
      } catch (err) { debugPrint('[naver_map_view_web] 실패를 무시했음: $err'); }
    }

    // 점 모드는 마커·선택을 URL에 넣지 않는다(네이버 인증이 긴 URL에서 500). 로드 뒤 메시지로 보낸다.
    final selectedQuery = (widget.selectedMarkerId != null &&
            widget.selectedMarkerId!.isNotEmpty)
        ? '&selectedId=${Uri.encodeComponent(widget.selectedMarkerId!)}'
        : '';

    final naverQuery = naverId.isNotEmpty
        ? '&naverClientId=${Uri.encodeComponent(naverId)}&ncpClientId=${Uri.encodeComponent(NaverMapService.naverClientId)}'
        : '';

    // 지도 창이 열 주소. 창을 만드는 함수는 이 값만 쓴다. 예전에는 만드는 순간의 widget 값을 읽었는데,
    // 이미 쓴 viewType 은 처음 등록한 (지금은 사라진) 화면의 옛 값을 읽어 이름표·위치가 옛 장소로 나왔다(#191).
    final compact = _isCompact;
    final src =
        'naver_map.html?lat=${widget.lat}&lng=${widget.lng}&level=${widget.zoomLevel}&name=${Uri.encodeComponent(widget.locationName)}${widget.hideActions ? '&hideActions=true' : ''}${compact ? '&compact=true&fid=$_frameId' : ''}$naverQuery${compact ? '' : '$selectedQuery$markersQuery'}';

    // 점 마커 모드에서는 마커 수·선택·확대가 바뀌어도 같은 지도 창을 쓴다(다시 열면 지도가 깜박이고 느려진다).
    // 일반 모드는 주소가 같을 때만 같은 창 이름을 쓴다.
    final viewType = compact
        ? 'naver-map-c-$_serial$actionSuffix-k$naverId-${_keysReady ? 1 : 0}'
        : _viewTypes.forSrc(src);

    if (_registeredViewTypes.add(viewType)) {
      ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
        final iframe = html.IFrameElement()
          ..src = src
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.borderRadius = '16px';
        if (compact) {
          _compactFrame = iframe;
          _compactReady = false;
        }
        return iframe;
      });
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(OomuTokens.r16),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: HtmlElementView(viewType: viewType),
      ),
    );
  }
}
