import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/application_review_sheet.dart';

void main() {
  test('신청자 정보 줄: 프로필에 있는 값만 지역·나이/직업·매너온도·신청 순으로', () {
    final rows = applicationInfoRows(
      profile: {
        'location': '영등포구 신길동',
        'age': '27',
        'job': '개발자',
        'mannerTemp': 36.5,
      },
      ageLabel: '방금 전',
      partySize: 1,
    );
    expect(rows.map((e) => e.key).toList(), ['지역', '나이 · 직업', '매너온도', '신청']);
    expect(rows[0].value, '영등포구 신길동');
    expect(rows[1].value, '27세 · 개발자');
    expect(rows[2].value, '36.5°C');
    expect(rows[3].value, '방금 전 · 1명');
  });

  test('프로필을 못 불러왔거나 값이 없으면 그 줄은 빼고 신청 줄만 남는다', () {
    final rows = applicationInfoRows(
        profile: null, ageLabel: '5분 전', partySize: 2);
    expect(rows.map((e) => e.key).toList(), ['신청']);
    expect(rows.single.value, '5분 전 · 2명');
    final onlyJob = applicationInfoRows(
        profile: {'job': '디자이너'}, ageLabel: '방금 전', partySize: 1);
    expect(onlyJob.map((e) => e.key).toList(), ['나이 · 직업', '신청']);
    expect(onlyJob.first.value, '디자이너');
  });

  test('현재 보는 신청 번호는 목록이 줄어도 범위 안으로 맞춘다', () {
    expect(clampReviewIndex(3, 2), 1);
    expect(clampReviewIndex(0, 0), 0);
    expect(clampReviewIndex(1, 3), 1);
  });
}
