// #129 — 모임 열기의 '참여 인원' 선택지와, 고른 글자를 저장할 최대 인원으로 바꾸는 계산.
// '인원 제한 없음'은 숫자가 없어 4명으로 저장되던 선택지라 뺐다(대표님 12/22 결정).
// 앱에는 '무제한'을 읽는 곳이 없어 maxMembers 는 항상 실제 숫자여야 한다.

const List<String> kMeetupMemberOptions = [
  '2~4명 (2:2 소셜)',
  '4~6명 (3:3 미팅)',
];

/// 선택지 글자 속 2~20 사이 숫자(앞의 두 개) 중 큰 값. 없으면 4.
int parseMaxMembers(String label) {
  final nums = RegExp(r'(\d+)')
      .allMatches(label)
      .map((m) => int.tryParse(m.group(1)!) ?? 0)
      .where((n) => n >= 2 && n <= 20)
      .take(2)
      .toList();
  if (nums.isEmpty) return 4;
  return nums.reduce((a, b) => a > b ? a : b);
}
