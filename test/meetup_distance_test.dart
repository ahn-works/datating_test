import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/meetup_distance.dart';

// #34 홈·상세·지도 탐색이 같은 모임에 같은 거리·소요시간을 보여 주는지.
// 서울 신길동(37.5113, 126.9214) → 약 0.9km, 약 2.2km 떨어진 두 점으로 확인한다.
const _originLat = 37.5113;
const _originLng = 126.9214;

void main() {
  group('MeetupDistance.between', () {
    test('1.5km 이하는 도보 분, 넘으면 차량 분을 같이 계산한다', () {
      final near = MeetupDistance.between(
        fromLat: _originLat,
        fromLng: _originLng,
        toLat: 37.5113,
        toLng: 126.9314, // 동쪽으로 약 0.88km
        fromDevice: true,
      )!;
      expect(near.meters, inInclusiveRange(800, 950));
      expect(near.mode, '도보');
      expect(near.minutes, (near.meters / 67).round());
      expect(near.short, startsWith('${near.meters.round()}m · 도보 '));

      final far = MeetupDistance.between(
        fromLat: _originLat,
        fromLng: _originLng,
        toLat: 37.5113,
        toLng: 126.9514, // 약 2.6km
        fromDevice: true,
      )!;
      expect(far.mode, '차량 약');
      expect(far.short, matches(RegExp(r'^2\.\dkm · 차량 약 \d+분$')));
    });

    test('아주 가까워도 도보 1분 아래로는 내려가지 않는다(고정 5분도 아니다)', () {
      final d = MeetupDistance.between(
        fromLat: _originLat,
        fromLng: _originLng,
        toLat: _originLat + 0.0003,
        toLng: _originLng,
        fromDevice: true,
      )!;
      expect(d.minutes, 1);
      expect(d.short, '33m · 도보 1분');
    });

    test('내 위치 기준과 동네 기준은 앞말만 다르고 숫자는 같다', () {
      final device = MeetupDistance.between(
        fromLat: _originLat, fromLng: _originLng,
        toLat: 37.5113, toLng: 126.9314, fromDevice: true)!;
      final hood = MeetupDistance.between(
        fromLat: _originLat, fromLng: _originLng,
        toLat: 37.5113, toLng: 126.9314,
        fromDevice: false, neighborhood: '신길동')!;
      expect(device.label, startsWith('내 위치에서 '));
      expect(hood.label, startsWith('신길동 기준 '));
      expect(device.short, hood.short);
      expect(device.cardLabel, device.short); // 카드는 좁아서 앞말 생략
      expect(hood.cardLabel, hood.label); // 동네 기준은 기준을 밝힌다
      expect(device.label.replaceFirst('내 위치에서 ', ''),
          hood.label.replaceFirst('신길동 기준 ', ''));
    });

    test('동네 이름이 없으면 지어내지 않고 "동네 기준" 이라고만 밝힌다', () {
      final d = MeetupDistance.between(
        fromLat: _originLat, fromLng: _originLng,
        toLat: 37.5113, toLng: 126.9314, fromDevice: false)!;
      expect(d.label, startsWith('동네 기준 '));
    });

    test('25km 를 넘으면 시간은 말하지 않고 킬로미터만 보여 준다', () {
      final d = MeetupDistance.between(
        fromLat: _originLat, fromLng: _originLng,
        toLat: 34.7677, toLng: 127.6534, fromDevice: true)!; // 여수
      expect(d.short, matches(RegExp(r'^\d{3}km$')));
      expect(d.minutes, isNull);
    });

    test('좌표가 잘못됐으면 null (숫자를 만들지 않는다)', () {
      expect(
          MeetupDistance.between(
              fromLat: _originLat, fromLng: _originLng,
              toLat: 0, toLng: 0, fromDevice: true),
          isNull);
      expect(
          MeetupDistance.between(
              fromLat: _originLat, fromLng: _originLng,
              toLat: double.nan, toLng: 126.9, fromDevice: true),
          isNull);
    });
  });

  group('화면 3곳이 공용 함수만 쓴다', () {
    String read(String p) => File(p).readAsStringSync();

    test('홈·상세·지도 탐색이 MeetupDistance 를 쓴다', () {
      for (final p in [
        'lib/screens/oomu_home_screen.dart',
        'lib/screens/oomu_detail_screen.dart',
        'lib/screens/explore_map_screen.dart',
      ]) {
        expect(read(p), contains('MeetupDistance'), reason: p);
      }
    });

    test('지도 탐색에 고정 거리 문구가 남아 있지 않다', () {
      final s = read('lib/screens/explore_map_screen.dart');
      for (final fixed in ["'도보 400m'", "'도보 600m'", "'310km'"]) {
        expect(s.contains(fixed), isFalse, reason: fixed);
      }
    });

    test('상세는 서비스의 고정 "도보 5분" 계산을 더 이상 부르지 않는다', () {
      expect(read('lib/screens/oomu_detail_screen.dart'),
          isNot(contains('getDistanceTextFromCurrent')));
    });
  });
}
