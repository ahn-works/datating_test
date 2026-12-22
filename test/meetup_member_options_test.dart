import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/meetup_member_options.dart';

// #129 — 고른 인원 선택지가 저장되는 숫자와 어긋나지 않는다.
// '인원 제한 없음'은 숫자가 없어 4명으로 저장됐으므로 선택지에서 뺐다(대표님 결정).
void main() {
  test('모든 선택지는 적힌 최대 인원 그대로 저장된다', () {
    expect(kMeetupMemberOptions.map(parseMaxMembers).toList(), [4, 6]);
  });

  test('숫자가 없는 선택지는 두지 않는다', () {
    for (final option in kMeetupMemberOptions) {
      expect(RegExp(r'\d').hasMatch(option), isTrue, reason: option);
    }
  });
}
