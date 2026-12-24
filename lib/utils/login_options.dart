/// 카카오 로그인 버튼을 보여줄지(#23, 대표님 12/24 '둘 다 막기').
/// 카카오 개발자 콘솔 설정과 실제 로그인을 확인한 뒤 defaultValue 를 true 로 바꾸면 두 화면의 버튼이 다시 나온다.
const bool kakaoLoginEnabled =
    bool.fromEnvironment('OOMU_KAKAO_LOGIN', defaultValue: false);
