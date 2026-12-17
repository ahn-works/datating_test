import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/profile_presence.dart';

void main() {
  group('오늘 번개 가능', () {
    final now = DateTime(2026, 12, 17, 21, 30);

    test('오늘 날짜면 켜져 있다', () {
      final p = ProfilePresence.fromUserDoc({'blitzTodayDate': '2026-12-17'});
      expect(p.blitzOn(now), isTrue);
    });

    test('어제 날짜면 자동으로 꺼진다', () {
      final p = ProfilePresence.fromUserDoc({'blitzTodayDate': '2026-12-16'});
      expect(p.blitzOn(now), isFalse);
    });

    test('값이 없거나 이상해도 꺼져 있다', () {
      expect(ProfilePresence.fromUserDoc(null).blitzOn(now), isFalse);
      expect(ProfilePresence.fromUserDoc({'blitzTodayDate': 5}).blitzOn(now),
          isFalse);
      expect(ProfilePresence.fromUserDoc({'blitzTodayDate': ''}).blitzOn(now),
          isFalse);
    });

    test('날짜 키는 월·일이 두 자리', () {
      expect(ProfilePresence.dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    });
  });

  group('뭉갠 좌표(약 1km 격자)', () {
    test('소수 둘째 자리로 반올림', () {
      expect(ProfilePresence.cell(37.54567), 37.55);
      expect(ProfilePresence.cell(127.04412), 127.04);
    });

    test('문서의 geoCell 을 읽는다', () {
      final p = ProfilePresence.fromUserDoc({
        'geoCell': {'lat': 37.55, 'lng': 127.04}
      });
      expect(p.geoLat, 37.55);
      expect(p.geoLng, 127.04);
      expect(p.hasGeo, isTrue);
    });

    test('좌표가 없거나 범위 밖이면 없는 것으로', () {
      expect(ProfilePresence.fromUserDoc({}).hasGeo, isFalse);
      expect(
          ProfilePresence.fromUserDoc({
            'geoCell': {'lat': 0, 'lng': 0}
          }).hasGeo,
          isFalse);
      expect(
          ProfilePresence.fromUserDoc({
            'geoCell': {'lat': 'x', 'lng': 1}
          }).hasGeo,
          isFalse);
    });
  });

  test('저장 payload 는 새 필드만', () {
    final now = DateTime(2026, 12, 17);
    expect(ProfilePresence.blitzPayload(true, now), {'blitzTodayDate': '2026-12-17'});
    expect(ProfilePresence.blitzPayload(false, now), {'blitzTodayDate': ''});
    expect(ProfilePresence.geoPayload(37.54567, 127.04412),
        {'geoCell': {'lat': 37.55, 'lng': 127.04}});
  });
}
