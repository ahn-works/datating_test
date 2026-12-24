import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/balanced_text.dart';

// 도구 이름 등 짧은 라벨이 어절 중간에서 끊기지 않는지(글자 크게 포함, 사진 4차 검수)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const style = TextStyle(fontSize: 10);

  test('폭이 넉넉하면 한 줄 그대로', () {
    expect(BalancedText.keepAll('투표 만들기', style, TextScaler.noScaling, 200), '투표 만들기');
  });

  test('폭이 모자라면 띄어쓰기에서만 줄을 나눈다', () {
    final out = BalancedText.keepAll('투표 만들기', style, TextScaler.noScaling, 45);
    expect(out, '투표\n만들기');
    expect(BalancedText.keepAll('중간 지점 추천', style, TextScaler.noScaling, 55), '중간 지점\n추천');
  });

  test('글자 크게(1.5배)면 더 일찍 나누되 어절은 자르지 않는다', () {
    final out = BalancedText.keepAll('시크릿 애프터', style, const TextScaler.linear(1.5), 68);
    expect(out, '시크릿\n애프터');
    for (final line in out.split('\n')) {
      expect(['시크릿', '애프터'], contains(line));
    }
  });

  test('띄어쓰기가 없으면 그대로', () {
    expect(BalancedText.keepAll('사진/앨범', style, const TextScaler.linear(1.5), 30), '사진/앨범');
  });
}
