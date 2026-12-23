/// 웹의 geolocator(4.1.4)는 `timeLimit` 을 1000배로 넘기고(마이크로초를 밀리초로 읽힘),
/// 권한 요청에는 제한이 없다. 브라우저가 답하지 않아도 화면이 멈추지 않게 직접 끊는다(#138).
/// 위치 측정은 휴대폰 앱에서 각 호출의 `timeLimit` 이 더 짧아 먼저 걸린다.
const Duration gpsCutoff = Duration(seconds: 9);

/// 권한 창에 사람이 답하는 시간까지 포함한다. 휴대폰 앱에도 걸린다.
const Duration gpsPermissionCutoff = Duration(seconds: 15);
