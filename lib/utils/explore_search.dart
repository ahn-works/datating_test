/// #257: 지도 탐색이 서버에서 가져오는 최신 모임 수.
/// 검색어가 없으면 지금처럼 20개, 검색어가 있으면 더 오래된 모임까지 찾도록 늘린다.
/// 검색어는 앱 안에서 제목·장소로 거르기 때문에, 가져온 만큼만 찾을 수 있다.
/// 읽기 수 한도: 한 번에 최대 [kExploreSearchLimit] 문서(Firebase 무료 한도 보호).
/// 부분일치 전문 검색은 서버가 필요해 이 범위 밖이다.
const int kExploreDefaultLimit = 20;
const int kExploreSearchLimit = 100;

int exploreMeetupLimit(String query) =>
    query.trim().isEmpty ? kExploreDefaultLimit : kExploreSearchLimit;
