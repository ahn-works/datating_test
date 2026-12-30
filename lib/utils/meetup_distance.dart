import 'package:geolocator/geolocator.dart';

import '../services/naver_map_service.dart';
import 'device_position.dart';
import 'global_data.dart';
import 'gps_cutoff.dart';
import 'location_helper.dart';

/// 모임 장소까지의 거리와 소요시간 — 홈·상세·지도 탐색이 모두 이 값 하나만 쓴다 (#34).
///
/// - 거리: 기준점 → 모임 장소 직선거리(하버사인). 계산 함수는 서비스의 것을 그대로 쓴다(읽기만).
/// - 소요시간: 1.5km 이하는 도보(분당 67m), 그 위는 차량(분당 450m). 25km 를 넘으면 시간은 말하지 않는다.
/// - 기준점: 기기 위치(권한이 있을 때) → 없으면 설정한 동네 중심. 둘 다 없으면 숫자를 만들지 않고 null.
class MeetupDistance {
  final double meters;

  /// true 면 기기(내 위치) 기준, false 면 동네·지도 중심 기준.
  final bool fromDevice;

  /// 기준이 동네일 때 앞에 붙일 이름(예: 신길동). 없으면 '동네'.
  final String? neighborhood;

  const MeetupDistance._(this.meters, this.fromDevice, this.neighborhood);

  static const double walkMetersPerMinute = 67;
  static const double carMetersPerMinute = 450;
  static const double walkMaxMeters = 1500;
  static const double timeMaxMeters = 25000;
  static const String unknown = '거리 정보 없음';

  /// 좌표가 올바르지 않으면 null (거리를 지어내지 않는다).
  static MeetupDistance? between({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
    required bool fromDevice,
    String? neighborhood,
  }) {
    for (final v in [fromLat, fromLng, toLat, toLng]) {
      if (v.isNaN || v.isInfinite) return null;
    }
    if (fromLat <= 0 || fromLng <= 0 || toLat <= 0 || toLng <= 0) return null;
    final meters = NaverMapService.calculateDistanceInMeters(
        fromLat, fromLng, toLat, toLng);
    if (meters.isNaN || meters.isInfinite) return null;
    return MeetupDistance._(meters, fromDevice, neighborhood);
  }

  /// 도보 / 차량 약. 25km 초과는 null.
  String? get mode {
    if (meters > timeMaxMeters) return null;
    return meters <= walkMaxMeters ? '도보' : '차량 약';
  }

  int? get minutes {
    if (meters > timeMaxMeters) return null;
    if (meters <= walkMaxMeters) {
      final m = (meters / walkMetersPerMinute).round();
      return m < 1 ? 1 : m;
    }
    final m = (meters / carMetersPerMinute).round();
    return m < 3 ? 3 : m;
  }

  String get distanceText {
    if (meters < 1000) return '${meters.round()}m';
    if (meters > timeMaxMeters) return '${(meters / 1000).round()}km';
    return '${(meters / 1000).toStringAsFixed(1)}km';
  }

  /// 좁은 곳(카드 뱃지)용: `120m · 도보 2분`
  String get short {
    final t = minutes;
    return t == null ? distanceText : '$distanceText · $mode $t분';
  }

  /// 기준을 밝힌 전체 문구: `내 위치에서 120m · 도보 2분` / `신길동 기준 120m · 도보 2분`
  String get label {
    if (fromDevice) return '내 위치에서 $short';
    final n = neighborhood?.trim() ?? '';
    return '${n.isEmpty ? '동네' : n} 기준 $short';
  }

  // ── 기준점 정하기 ─────────────────────────────────────────

  /// 설정한 동네 중심 기준. 동네가 비었거나 '동네 미설정' 이면 null.
  static MeetupDistance? fromNeighborhood(double toLat, double toLng,
      {String? userLocation}) {
    final loc = (userLocation != null && userLocation.trim().isNotEmpty)
        ? userLocation.trim()
        : globalData.userLocation.value.trim();
    if (loc.isEmpty || loc == '동네 미설정') return null;
    final coords = LocationHelper.findCoordsForLocation(loc);
    if (coords == null) return null;
    return between(
      fromLat: coords['lat']!,
      fromLng: coords['lng']!,
      toLat: toLat,
      toLng: toLng,
      fromDevice: false,
      neighborhood: loc.split(RegExp(r'\s+')).last,
    );
  }

  /// 기기 위치 기준(권한이 있을 때) → 없으면 동네 기준 → 둘 다 없으면 null.
  static Future<MeetupDistance?> fromCurrent(double toLat, double toLng,
      {String? userLocation}) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      if (enabled &&
          permission != LocationPermission.denied &&
          permission != LocationPermission.deniedForever) {
        Position? pos;
        try {
          pos = await Geolocator.getLastKnownPosition();
        } catch (_) {
          // 웹은 마지막 위치를 지원하지 않는다. 아래에서 새로 잰다.
        }
        // 한참 전 위치로 거리를 재지 않는다(#180). 오래됐으면 새로 잰다.
        if (pos != null && !isFreshPosition(pos)) pos = null;
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 2),
          ),
        ).timeout(gpsCutoff);
        final d = between(
          fromLat: pos.latitude,
          fromLng: pos.longitude,
          toLat: toLat,
          toLng: toLng,
          fromDevice: true,
        );
        if (d != null) return d;
      }
    } catch (_) {
      // 권한·GPS·웹 브라우저 차단 — 동네 기준으로 넘어간다.
    }
    return fromNeighborhood(toLat, toLng, userLocation: userLocation);
  }

  /// 화면에 그대로 쓰는 문구. 계산할 수 없으면 '거리 정보 없음'.
  static Future<String> textFromCurrent(double toLat, double toLng,
      {String? userLocation}) async {
    final d = await fromCurrent(toLat, toLng, userLocation: userLocation);
    return d?.label ?? unknown;
  }
}
