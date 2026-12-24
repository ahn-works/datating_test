import 'profile_taste.dart';

/// 프로필의 '지금 상태' 필드(이슈 #80): 오늘 번개 가능 · 뭉갠 위치(거리 표시용).
/// 전부 본인 users 문서에 화면이 직접 쓴다(보안 규칙 변경 없음).
class ProfilePresence {
  const ProfilePresence({
    this.blitzTodayDate = '',
    this.geoLat,
    this.geoLng,
  });

  /// 'YYYY-MM-DD'. 오늘과 같을 때만 번개 가능으로 본다(자정이 지나면 저절로 꺼진다).
  final String blitzTodayDate;

  /// 소수 둘째 자리(약 1km 격자)로 뭉갠 좌표. 정확한 위치는 저장하지 않는다.
  final double? geoLat;
  final double? geoLng;

  bool get hasGeo => geoLat != null && geoLng != null;

  bool blitzOn(DateTime now) =>
      blitzTodayDate.isNotEmpty && blitzTodayDate == dayKey(now);

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static double cell(double v) => (v * 100).round() / 100;

  factory ProfilePresence.fromUserDoc(Map<String, dynamic>? doc) {
    final d = doc ?? const <String, dynamic>{};
    final blitz = d['blitzTodayDate'];
    double? lat;
    double? lng;
    final raw = d['geoCell'];
    if (raw is Map) {
      final a = raw['lat'];
      final b = raw['lng'];
      if (a is num && b is num) {
        final la = a.toDouble();
        final lo = b.toDouble();
        // 한국 좌표 범위 밖(0,0 포함)은 없는 값으로 본다.
        if (la > 30 && la < 45 && lo > 120 && lo < 135) {
          lat = la;
          lng = lo;
        }
      }
    }
    return ProfilePresence(
      blitzTodayDate: blitz is String ? blitz.trim() : '',
      geoLat: lat,
      geoLng: lng,
    );
  }

  ProfilePresence copyWith({
    String? blitzTodayDate,
    double? geoLat,
    double? geoLng,
  }) =>
      ProfilePresence(
        blitzTodayDate: blitzTodayDate ?? this.blitzTodayDate,
        geoLat: geoLat ?? this.geoLat,
        geoLng: geoLng ?? this.geoLng,
      );

  static Map<String, dynamic> blitzPayload(bool on, DateTime now) =>
      {'blitzTodayDate': on ? dayKey(now) : ''};

  static Map<String, dynamic> geoPayload(double lat, double lng) => {
        'geoCell': {'lat': cell(lat), 'lng': cell(lng)},
      };
}

/// 취향 설정 화면이 닫히면서 돌려주는 값(저장된 취향 + 지금 상태).
class ProfileSetupResult {
  const ProfileSetupResult({required this.taste, required this.presence});
  final ProfileTaste taste;
  final ProfilePresence presence;
}
