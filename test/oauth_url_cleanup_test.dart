import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/web_redirect_helper.dart';

// 로그아웃해도 주소창에 옛 네이버·카카오 인가 코드가 남아 로그인 화면이 같은 코드를 다시 처리하던 문제(#22).
void main() {
  test('주소 쿼리의 code·state 를 지우고 나머지는 남긴다', () {
    final clean = stripOAuthParams(Uri.parse(
        'https://example.github.io/app/?code=abc&state=naver_123&keep=1'));
    expect(clean, 'https://example.github.io/app/?keep=1');
  });

  test('남는 쿼리가 없으면 물음표도 없앤다', () {
    final clean = stripOAuthParams(
        Uri.parse('https://example.github.io/app/?code=abc&state=naver_123'));
    expect(clean, 'https://example.github.io/app/');
  });

  test('해시 주소(#/login?code=..)의 code 도 지우고 경로는 남긴다', () {
    final clean = stripOAuthParams(Uri.parse(
        'https://example.github.io/app/#/login?code=abc&state=naver_1'));
    expect(clean, 'https://example.github.io/app/#/login');
  });

  test('error·error_description 도 지운다(취소한 뒤에도 반복되지 않게)', () {
    final clean = stripOAuthParams(Uri.parse(
        'https://example.github.io/app/?error=access_denied&error_description=x'));
    expect(clean, 'https://example.github.io/app/');
  });

  test('지울 게 없으면 그대로', () {
    final u = 'https://example.github.io/app/?tab=2#/home';
    expect(stripOAuthParams(Uri.parse(u)), u);
  });
}
