import 'package:flutter/material.dart';
import 'naver_map_view_stub.dart'
    if (dart.library.html) 'naver_map_view_web.dart' as impl;

class NaverMapView extends StatelessWidget {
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

  /// true 면 마커를 점으로 찍고 고른 곳만 이름표를 단다(검색 결과 지도). 지도를 다시 열지 않고 갱신한다.
  final bool compactMarkers;

  const NaverMapView({
    super.key,
    required this.lat,
    required this.lng,
    required this.locationName,
    this.height = 300,
    this.width = double.infinity,
    this.hideActions = false,
    this.markers,
    this.selectedMarkerId,
    this.zoomLevel = 3,
    this.onMarkerTap,
    this.compactMarkers = false,
  });

  @override
  Widget build(BuildContext context) {
    return impl.buildNaverMapWidget(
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
}
