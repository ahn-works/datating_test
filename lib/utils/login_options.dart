/// 카카오 로그인 버튼을 보여줄지(#23, 대표님 12/24 '둘 다 막기').
/// 다시 켤 때: 카카오 개발자 콘솔 설정과 실제 로그인을 먼저 확인하고, 시트의 '카카오 1초 간편 시작'
/// 버튼을 뺀 뒤(카카오 확인 없이 들어가던 길이라 이제 항상 실패한다) defaultValue 를 true 로 바꾼다.
const bool kakaoLoginEnabled =
    bool.fromEnvironment('OOMU_KAKAO_LOGIN', defaultValue: false);

/// 이메일 찾기에서 '소셜로 가입한 번호'일 때의 안내. 화면에 없는 버튼으로 로그인하라고 하지 않는다.
String socialAccountGuide(Iterable<String> providers,
    {bool kakaoEnabled = kakaoLoginEnabled}) {
  final usable = providers.where((p) => p != 'kakao' || kakaoEnabled);
  if (usable.isEmpty) {
    return '카카오 로그인으로 가입한 번호예요.\n카카오 로그인은 지금은 쓸 수 없어요.';
  }
  final names = usable.map((p) => p == 'kakao'
      ? '카카오'
      : p == 'naver'
          ? '네이버'
          : '소셜');
  return '${names.join('·')} 로그인으로 가입한 번호예요.\n해당 버튼으로 로그인해 주세요.';
}
