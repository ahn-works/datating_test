/// 홈 헤더에 보이는 동네 글자. 내 동네가 정해지기 전에는 기본값(서교동)을 보이지 않는다(#57).
const String kHomeLocationPending = '동네 확인 중';

String homeLocationLabel(String current, bool resolved) =>
    resolved && current.trim().isNotEmpty ? current : kHomeLocationPending;
