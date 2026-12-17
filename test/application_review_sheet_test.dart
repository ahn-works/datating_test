import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/meetup_participation_action.dart';

void main() {
  final now = DateTime(2026, 12, 14, 21, 0);

  test('신청 시각을 방금 전·분·시간·일 단위 한국어로 보여준다', () {
    expect(applicationAgeLabel(now.subtract(const Duration(seconds: 20)), now), '방금 전');
    expect(applicationAgeLabel(now.subtract(const Duration(minutes: 5)), now), '5분 전');
    expect(applicationAgeLabel(now.subtract(const Duration(hours: 3)), now), '3시간 전');
    expect(applicationAgeLabel(now.subtract(const Duration(days: 2)), now), '2일 전');
  });

  test('신청 시각이 아직 서버에서 안 내려왔으면 방금 전으로 본다', () {
    expect(applicationAgeLabel(null, now), '방금 전');
  });

  test('신청 정보 줄은 신청 시각과 인원을 함께 보여준다', () {
    expect(applicationMetaLabel('5분 전', 2), '5분 전 · 2명 신청');
    expect(applicationMetaLabel('방금 전', 1), '방금 전 · 1명 신청');
  });
}
