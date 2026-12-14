import '../services/naver_map_service.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationHelper {
  static String? _cachedDongName;
  static DateTime? _cachedDongTime;
  static bool _permissionAskedThisSession = false;

  /// 위치 권한이 아직 정해지지 않았으면(denied) 앱 실행당 한 번만 요청한다.
  /// 이번 요청으로 권한을 새로 받았을 때만 true (이미 허용·거부된 상태면 false).
  /// 서비스 계층(naver_map_service)은 권한을 조회만 하므로, 화면이 먼저 이 함수를 부른다.
  static Future<bool> requestPermissionIfUndecided() async {
    if (_permissionAskedThisSession) return false;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      final current = await Geolocator.checkPermission();
      if (current != LocationPermission.denied) return false;
      _permissionAskedThisSession = true;
      final result = await Geolocator.requestPermission();
      return result == LocationPermission.whileInUse ||
          result == LocationPermission.always;
    } catch (e) {
      debugPrint('[LocationHelper] requestPermissionIfUndecided: $e');
      return false;
    }
  }

  /// GPS 권한 확인 및 요청 후 현재 위치 읍·면·동 반환 (초고속 캐시 + 1.8초 엄격 타임아웃)
  static Future<String?> getCurrentDongName() async {
    // 0. 30초 이내 캐시된 동네 이름 즉시 반환
    if (_cachedDongName != null && _cachedDongTime != null) {
      if (DateTime.now().difference(_cachedDongTime!).inSeconds < 30) {
        return _cachedDongName;
      }
    }

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled().timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => true,
      );
      if (!serviceEnabled) {
        debugPrint('[LocationHelper] Location services are disabled.');
      }

      LocationPermission permission =
          await Geolocator.checkPermission().timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => LocationPermission.denied,
      );
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission().timeout(
          const Duration(milliseconds: 1500),
          onTimeout: () => LocationPermission.denied,
        );
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          debugPrint('[LocationHelper] Location permission denied.');
          return _cachedDongName;
        }
      }

      // 1. 기기 마지막 캐시 좌표 우선 조회 (0.1초 내 즉시 반환)
      Position? position;
      try {
        position = await Geolocator.getLastKnownPosition().timeout(
          const Duration(milliseconds: 400),
          onTimeout: () => null,
        );
      } catch (_) {}

      // 2. 캐시 없으면 최대 1.8초 이내 빠른 측정 (low accuracy로 즉각 락온)
      position ??= await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(milliseconds: 1800),
      );

      debugPrint(
          '[LocationHelper] Got coordinates: ${position.latitude}, ${position.longitude}');

      // 3. 역지오코딩 시도 (네이버 지도 서비스, 최대 1.5초 타임아웃)
      final reverseName =
          await _reverseGeocode(position.latitude, position.longitude);
      if (reverseName != null && reverseName.trim().isNotEmpty) {
        _cachedDongName = reverseName;
        _cachedDongTime = DateTime.now();
        return reverseName;
      }

      return null;
    } catch (e) {
      debugPrint('[LocationHelper] Error fetching location: $e');
      return _cachedDongName;
    }
  }

  /// GPS 로 동네를 못 찾았을 때 보여 줄 이유 한 줄(#35). 권한을 새로 묻지 않고
  /// 지금 상태만 읽는다. 상태를 못 읽으면 일반 안내를 돌려준다.
  static Future<String> describeLocateFailure() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(const Duration(milliseconds: 500), onTimeout: () => true);
      final permission = await Geolocator.checkPermission().timeout(
          const Duration(milliseconds: 500),
          onTimeout: () => LocationPermission.unableToDetermine);
      return locateFailureMessage(
          serviceEnabled: serviceEnabled, permission: permission);
    } catch (_) {
      return locateFailureMessage(
          serviceEnabled: true,
          permission: LocationPermission.unableToDetermine);
    }
  }

  /// 위치 서비스·권한 상태에 맞는 안내 문구(#35). 테스트에서 바로 부른다.
  static String locateFailureMessage({
    required bool serviceEnabled,
    required LocationPermission permission,
  }) {
    if (!serviceEnabled) {
      return '휴대폰 위치가 꺼져 있어요. 켜거나 아래에서 동네를 직접 골라 주세요.';
    }
    if (permission == LocationPermission.deniedForever) {
      return '위치 권한이 꺼져 있어요. 설정에서 허용하거나 아래에서 동네를 직접 골라 주세요.';
    }
    if (permission == LocationPermission.denied) {
      return '위치 권한을 허용하지 않아 못 찾았어요. 아래에서 동네를 직접 골라 주세요.';
    }
    return '지금 위치로 동네를 못 찾았어요. 아래에서 동네를 직접 골라 주세요.';
  }

  /// 역지오코딩 (행정동/법정동 동네명 반환)
  static Future<String?> _reverseGeocode(double lat, double lon) async {
    try {
      final dongName = await NaverMapService.coordToRegionName(lat, lon);
      if (dongName != null && dongName.trim().isNotEmpty) {
        return dongName.trim();
      }
    } catch (e) {
      debugPrint('[LocationHelper] Naver reverse geocode error: $e');
    }
    return null;
  }

  /// 전국 주요 읍·면·동 정밀 좌표 테이블 (오프라인/타임아웃 폴백)
  static const List<Map<String, dynamic>> _dongPoints = [
    // 여수시
    {'name': '여수시 학동', 'lat': 34.7604, 'lon': 127.6622},
    {'name': '여수시 웅천동', 'lat': 34.7525, 'lon': 127.6750},
    {'name': '여수시 여서동', 'lat': 34.7621, 'lon': 127.7025},
    {'name': '여수시 문수동', 'lat': 34.7645, 'lon': 127.6950},
    {'name': '여수시 신월동', 'lat': 34.7310, 'lon': 127.7120},
    {'name': '여수시 교동(이순신광장)', 'lat': 34.7405, 'lon': 127.7370},
    {'name': '여수시 돌산읍', 'lat': 34.6980, 'lon': 127.7320},
    {'name': '여수시 소라면', 'lat': 34.8050, 'lon': 127.6200},
    {'name': '여수시 화장동', 'lat': 34.7750, 'lon': 127.6450},

    // 순천시 / 광양시 / 목포시
    {'name': '순천시 조례동', 'lat': 34.9600, 'lon': 127.5250},
    {'name': '순천시 신대지구', 'lat': 34.9350, 'lon': 127.5650},
    {'name': '순천시 연향동', 'lat': 34.9450, 'lon': 127.5200},
    {'name': '광양시 중마동', 'lat': 34.9400, 'lon': 127.6950},
    {'name': '목포시 하당동', 'lat': 34.8050, 'lon': 126.4250},
    {'name': '목포시 평화광장(상동)', 'lat': 34.7950, 'lon': 126.4350},

    // 광주광역시
    {'name': '광주 서구 상무동', 'lat': 35.1530, 'lon': 126.8520},
    {'name': '광주 동구 동명동', 'lat': 35.1500, 'lon': 126.9250},
    {'name': '광주 광산구 수완동', 'lat': 35.1900, 'lon': 126.8200},
    {'name': '광주 남구 봉선동', 'lat': 35.1250, 'lon': 126.9100},

    // 전북 전주시
    {'name': '전주시 완산구 효자동', 'lat': 35.8150, 'lon': 127.1150},
    {'name': '전주시 덕진구 송천동', 'lat': 35.8650, 'lon': 127.1250},
    {'name': '전주시 완산구 고사동(객사)', 'lat': 35.8180, 'lon': 127.1420},

    // 서울특별시
    {'name': '영등포구 신길동', 'lat': 37.5113, 'lon': 126.9214},
    {'name': '영등포구 여의도동', 'lat': 37.5250, 'lon': 126.9240},
    {'name': '영등포구 문래동', 'lat': 37.5177, 'lon': 126.8997},
    {'name': '영등포구 당산동', 'lat': 37.5342, 'lon': 126.9022},
    {'name': '영등포구 영등포동', 'lat': 37.5156, 'lon': 126.9073},
    {'name': '동작구 노량진동', 'lat': 37.5133, 'lon': 126.9424},
    {'name': '동작구 대방동', 'lat': 37.5126, 'lon': 126.9264},
    {'name': '관악구 신림동', 'lat': 37.4842, 'lon': 126.9297},
    {'name': '관악구 봉천동', 'lat': 37.4820, 'lon': 126.9516},
    {'name': '마포구 서교동', 'lat': 37.5550, 'lon': 126.9210},
    {'name': '마포구 연남동', 'lat': 37.5630, 'lon': 126.9240},
    {'name': '마포구 망원동', 'lat': 37.5560, 'lon': 126.9050},
    {'name': '마포구 합정동', 'lat': 37.5498, 'lon': 126.9142},
    {'name': '성동구 성수동', 'lat': 37.5440, 'lon': 127.0560},
    {'name': '용산구 한남동', 'lat': 37.5340, 'lon': 127.0020},
    {'name': '용산구 이태원동', 'lat': 37.5345, 'lon': 126.9946},
    {'name': '강남구 신사동', 'lat': 37.5240, 'lon': 127.0220},
    {'name': '강남구 역삼동', 'lat': 37.5000, 'lon': 127.0360},
    {'name': '송파구 잠실동', 'lat': 37.5130, 'lon': 127.0840},
    {'name': '중구 을지로동', 'lat': 37.5660, 'lon': 126.9910},
    {'name': '종로구 익선동', 'lat': 37.5740, 'lon': 126.9900},
    {'name': '광진구 자양동(건대)', 'lat': 37.5390, 'lon': 127.0700},

    // 경기도 / 인천
    {'name': '성남시 분당구 판교동', 'lat': 37.3940, 'lon': 127.1110},
    {'name': '성남시 분당구 정자동', 'lat': 37.3650, 'lon': 127.1080},
    {'name': '수원시 영통구 광교동', 'lat': 37.2980, 'lon': 127.0470},
    {'name': '고양시 일산동구 장항동', 'lat': 37.6580, 'lon': 126.7710},
    {'name': '인천 연수구 송도동', 'lat': 37.3920, 'lon': 126.6500},
    {'name': '하남시 미사동', 'lat': 37.5620, 'lon': 127.1930},

    // 부산 / 대구 / 대전 / 제주
    {'name': '부산 해운대구 우동', 'lat': 35.1630, 'lon': 129.1380},
    {'name': '부산 부산진구 전포동', 'lat': 35.1570, 'lon': 129.0660},
    {'name': '대구 수성구 범어동', 'lat': 35.8590, 'lon': 128.6250},
    {'name': '대전 유성구 봉명동', 'lat': 36.3530, 'lon': 127.3410},
    {'name': '대전 서구 둔산동', 'lat': 36.3500, 'lon': 127.3850},
    {'name': '제주시 노형동', 'lat': 33.4830, 'lon': 126.4750},
    {'name': '서귀포시 중문동', 'lat': 33.2500, 'lon': 126.4250},
  ];

  /// 텍스트(주소/동네명)에서 알려진 한국 행정동 기준 좌표 (lat, lng) 조회
  static Map<String, double>? findCoordsForLocation(String locText) {
    final clean = locText.trim().toLowerCase();
    if (clean.isEmpty) return null;

    // 1차: 정확한 동네명 매칭
    for (final pt in _dongPoints) {
      final name = (pt['name'] as String).toLowerCase();
      final dongOnly = name.split(' ').last;
      if (clean.contains(dongOnly) || clean.contains(name)) {
        return {
          'lat': (pt['lat'] as num).toDouble(),
          'lng': (pt['lon'] as num).toDouble(),
        };
      }
    }

    return null;
  }
}
