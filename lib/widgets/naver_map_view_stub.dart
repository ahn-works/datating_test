import 'package:flutter/material.dart';
import '../ui/oomu_tokens.dart';
import '../services/naver_map_service.dart';
import 'naver_map_view_android.dart';

/// 안드로이드 앱은 앱 안 WebView 로 네이버 지도를 보여 준다(#177). 그 밖(시험·iOS 등)과
/// 안드로이드에서 지도를 못 불러왔을 때는 아래 자리표시 상자를 그대로 쓴다.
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
  if (useNaverMapWebView()) {
    return AndroidNaverMapView(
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
      fallbackBuilder: (_) => _buildPlaceholderMap(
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
      ),
    );
  }
  return _buildPlaceholderMap(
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

Widget _buildPlaceholderMap({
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
  return Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: OomuTokens.surfaceMuted,
      borderRadius: BorderRadius.circular(OomuTokens.r16),
      border: Border.all(color: OomuTokens.border),
    ),
    child: Center(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: OomuTokens.naverGreen,
                borderRadius: BorderRadius.circular(OomuTokens.r8),
              ),
              child: const Text(
                '네이버 지도',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: OomuTokens.fs12,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                locationName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: OomuTokens.fs15,
                  color: OomuTokens.kakaoText,
                ),
              ),
            ),
            if (markers != null && markers.isNotEmpty && onMarkerTap != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: markers.take(5).map((m) {
                  final id = (m['id'] ?? '').toString();
                  final title = (m['title'] ?? '모임').toString();
                  final isSel = id == selectedMarkerId;
                  return ActionChip(
                    backgroundColor:
                        isSel ? OomuTokens.naverNavy : Colors.white,
                    label: Text(
                      title.length > 12 ? '${title.substring(0, 11)}..' : title,
                      style: TextStyle(
                        fontSize: OomuTokens.fs11,
                        fontWeight: FontWeight.w700,
                        color: isSel ? Colors.white : OomuTokens.naverNavy,
                      ),
                    ),
                    onPressed: () => onMarkerTap(id, isSel),
                  );
                }).toList(),
              ),
            ],
            if (!hideActions) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: OomuTokens.naverGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OomuTokens.r10),
                        ),
                      ),
                      onPressed: () =>
                          NaverMapService.launchNaverMap(locationName, lat: lat, lng: lng),
                      icon: const Icon(Icons.my_location_rounded, size: 16),
                      label: const Text(
                        '네이버 지도 보기',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: OomuTokens.fs13),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: OomuTokens.kakaoText,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OomuTokens.r10),
                        ),
                      ),
                      onPressed: () => NaverMapService.launchDirections(
                          locationName,
                          lat: lat,
                          lng: lng),
                      icon: const Icon(
                        Icons.directions_rounded,
                        size: 16,
                        color: OomuTokens.naverGreen,
                      ),
                      label: const Text(
                        '길찾기',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: OomuTokens.fs13),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
