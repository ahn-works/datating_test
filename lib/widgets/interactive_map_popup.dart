import '../services/naver_map_service.dart';
import '../utils/meetup_distance.dart';
import 'package:flutter/material.dart';
import '../ui/oomu_tokens.dart';
import 'package:latlong2/latlong.dart';
import 'naver_map_view.dart';

class InteractiveMapPopup extends StatefulWidget {
  final LatLng initialCenter;
  final String locationName;
  final String mapLink;

  const InteractiveMapPopup({
    super.key,
    required this.initialCenter,
    required this.locationName,
    required this.mapLink,
  });

  @override
  State<InteractiveMapPopup> createState() => _InteractiveMapPopupState();
}

class _InteractiveMapPopupState extends State<InteractiveMapPopup> {
  String _distanceText = '거리 계산 중...';

  @override
  void initState() {
    super.initState();
    _calcDistance();
  }

  Future<void> _calcDistance() async {
    final text = await MeetupDistance.textFromCurrent(
      widget.initialCenter.latitude,
      widget.initialCenter.longitude,
    );
    if (mounted) {
      setState(() => _distanceText = text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(OomuTokens.r24)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: double.infinity,
        height: MediaQuery.of(context).size.height * 0.72,
        child: Stack(
          children: [
            // 1. 네이버 지도 뷰
            Positioned.fill(
              child: NaverMapView(
                lat: widget.initialCenter.latitude,
                lng: widget.initialCenter.longitude,
                locationName: widget.locationName,
                height: double.infinity,
                width: double.infinity,
                hideActions: true,
              ),
            ),

            // 2. Header (Back button & Title & Real-time Distance)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.75),
                      Colors.transparent
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.locationName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: OomuTokens.fs16,
                                fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: OomuTokens.naverGreen,
                                  borderRadius: BorderRadius.circular(OomuTokens.r4),
                                ),
                                child: const Text(
                                  '네이버 지도',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: OomuTokens.fs11,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _distanceText,
                                style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: OomuTokens.fs12,
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Naver Map & Directions Launch Buttons
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => NaverMapService.launchNaverMap(
                        widget.locationName,
                        lat: widget.initialCenter.latitude,
                        lng: widget.initialCenter.longitude,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            OomuTokens.naverGreen, // Naver Green
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r14)),
                        elevation: 3,
                      ),
                      icon: const Icon(Icons.my_location_rounded, size: 18),
                      label: const Text('네이버 지도 보기',
                          style: TextStyle(
                              fontSize: OomuTokens.fs14, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => NaverMapService.launchNaverDirections(
                        widget.locationName,
                        lat: widget.initialCenter.latitude,
                        lng: widget.initialCenter.longitude,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            OomuTokens.kakaoText, // Midnight Black
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r14)),
                        elevation: 3,
                      ),
                      icon: const Icon(Icons.directions_rounded,
                          size: 18, color: OomuTokens.naverGreen),
                      label: const Text('네이버 길찾기',
                          style: TextStyle(
                              fontSize: OomuTokens.fs14, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
