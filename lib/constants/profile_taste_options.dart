/// 프로필 설정(5단계)·프로필 미리보기 시안 A 의 선택지 목록 (SSOT).
/// 원본: docs/design_references/profile_taste_v1/HANDOFF.md (이슈 #79).
/// 이모지는 쓰지 않는다(시안 QA 4번).
library;

/// 이름표 + 항목들 묶음(음식 파벌·운동 탭·놀거리 4대 분류 공용).
class TasteGroup {
  const TasteGroup(this.id, this.label, this.items);
  final String id;
  final String label;
  final List<String> items;
}

/// 매운맛 한 단계.
class SpiceStep {
  const SpiceStep(this.level, this.title, this.reference);
  final int level;
  final String title;
  final String reference;
}

class ProfileTasteOptions {
  ProfileTasteOptions._();

  // 입력 제한
  static const int maxOutfits = 4;
  static const int maxGroupAndSplit = 2;
  static const int maxCustomTagLength = 20;
  static const int maxBioLength = 80;

  // Step 1 서약 점수(°C). 기본 36.5 에 더해 최대 50.0.
  static const double baseWarmth = 36.5;
  static const double maxWarmth = 50.0;
  static const double gpsPoints = 3.5;
  static const double phonePoints = 3.0;
  static const double noShowPoints = 2.5;
  static const double transparentSplitPoints = 2.5;
  static const double cleanMannerPoints = 2.0;

  // Step 2
  static const List<String> bioPresets = [
    '퇴근 후 가볍게 맥주 한잔이나 맛집 탐방 같이 할 동네친구 찾아요',
    '주말에 같이 러닝하거나 근처 카페에서 수다 떨 편한 동네친구 구해요',
    '심야영화 보고 동네 이자카야에서 하이볼 한잔할 메이트 찾고 있어요',
    '매운 음식 잘 드시고 주말 근교 드라이브 같이 다닐 동네친구 환영해요',
  ];

  static const List<String> outfitStyles = [
    '꾸안꾸 캐주얼', '미니멀·모던', '아메카지', '스트릿',
    '시티보이·걸', '스포티·애슬레저', '프레피·단정', '빈티지·레트로',
    '워크웨어', '고프코어', '올블랙', '포멀·세미정장',
    '페미닌·내추럴', '원마일웨어',
  ];

  // Step 3
  static const List<String> weekDays = ['월', '화', '수', '목', '금', '토', '일'];
  static const List<String> weekdayOnly = ['월', '화', '수', '목', '금'];
  static const List<String> weekendOnly = ['토', '일'];

  static const List<String> timeSlots = [
    '평일 퇴근 후 (19시~)', '평일 저녁 식사', '금요일 밤',
    '주말 점심·브런치', '주말 오후 카페', '주말 저녁 한잔', '유동적·번개 가능',
  ];

  static const List<String> blitzStyles = ['당일 번개 OK', '2~3일 전 약속', '주말 미리 계획'];
  static const List<String> contactTempos = ['담백·용건 위주', '적당한 일상 공유', '수다·텐션 높음'];
  static const List<String> groupAndSplitOptions = [
    '1:1 편하게', '3~4인 소규모', '1/N 깔끔 정산', '1·2차 교대 정산',
  ];

  // Step 4
  static const List<String> alcoholCapacities = [
    '논알콜·분위기만', '반 병 이하', '1병 정도', '1병 반~2병', '2병 이상 주당',
  ];

  static const List<String> alcoholTypes = [
    '생맥주·수제맥주', '소주', '소맥', '하이볼',
    '와인(레드·화이트)', '내추럴 와인', '사케·청주', '전통주·막걸리',
    '위스키·싱글몰트', '칵테일·진토닉', '고량주·연태', '논알콜·목테일',
  ];

  static const List<String> barAtmospheres = [
    '조용한 이자카야', '레트로 노포·포차', '루프탑·야장', '감성 와인바',
    '캐주얼 펍·탭하우스', '혼술·바테이블', '고깃집·삼겹살집', '전집·막걸리집',
    'LP바·재즈바', '활기찬 호프집', '룸·프라이빗', '심야 식당',
  ];

  static const List<SpiceStep> spiceSteps = [
    SpiceStep(1, 'Lv.1 맵찔이', '진라면 순한맛'),
    SpiceStep(2, 'Lv.2 적당히', '진라면 매운맛'),
    SpiceStep(3, 'Lv.3 표준', '신라면·열라면'),
    SpiceStep(4, 'Lv.4 매운맛 선호', '불닭볶음면'),
    SpiceStep(5, 'Lv.5 엽떡·마라 고수', '매운맛 마니아'),
  ];

  static const List<TasteGroup> foodFactions = [
    TasteGroup('korean', '한식파', [
      '김치찌개', '된장찌개', '삼겹살·목살', '국밥·순대국', '제육볶음',
      '닭갈비', '감자탕', '곱창·막창', '칼국수·수제비', '보쌈·족발',
    ]),
    TasteGroup('japanese', '일식파', [
      '초밥·오마카세', '라멘', '돈카츠', '모츠나베',
      '야키토리', '숙성회·사시미', '우동·소바', '규동·덮밥',
    ]),
    TasteGroup('chinese', '중식파', [
      '마라탕·샹궈', '짬뽕·짜장', '탕수육·꿔바로우', '양꼬치',
      '딤섬', '마파두부', '유린기', '훠궈',
    ]),
    TasteGroup('western', '양식파', [
      '파스타', '화덕피자', '스테이크', '수제버거',
      '브런치', '리조또', '타코·멕시칸', '뇨끼',
    ]),
    TasteGroup('asian', '아시안·동남아', [
      '쌀국수', '팟타이', '분짜', '카레·난',
      '반미', '월남쌈', '똠얌꿍', '나시고렝',
    ]),
    TasteGroup('snack', '분식·야식파', [
      '떡볶이·순대', '치킨·치맥', '김밥·쫄면', '라면·만두',
      '닭발·오돌뼈', '피자·야식', '어묵탕', '토스트',
    ]),
    TasteGroup('meat', '육류·구이파', [
      '소고기·한우', '삼겹살·항정살', '양갈비', '닭구이',
      '대창·특양', '오리로스', '갈매기살', '수육',
    ]),
    TasteGroup('seafood', '해산물·회파', [
      '광어·우럭회', '조개구이·찜', '대게·새우', '연어·참치',
      '해물파전', '매운탕', '굴·석화', '물회',
    ]),
    TasteGroup('dessert', '카페·디저트파', [
      '아메리카노·라떼', '핸드드립', '소금빵·베이커리', '케이크·타르트',
      '빙수·젤라또', '크로플·와플', '말차·티', '구움과자',
    ]),
  ];

  // Step 5
  static const List<TasteGroup> workoutTabs = [
    TasteGroup('weight', '실내 웨이트', [
      '동네 헬스장', '24시 피트니스', '크로스핏 박스', '기구 필라테스', '그룹PT',
    ]),
    TasteGroup('running', '야외 러닝·산책', [
      '수변공원 러닝', '동네 공원 트랙', '저녁 밤산책', '러닝크루', '둘레길 걷기',
    ]),
    TasteGroup('racket', '구기·라켓', [
      '실내 배드민턴', '야외 테니스', '스크린골프', '풋살장', '탁구·스쿼시',
    ]),
    TasteGroup('indoor', '인도어 스포츠', [
      '볼더링·클라이밍', '실내 수영장', '볼링장', '요가 스튜디오', '복싱·주짓수',
    ]),
    TasteGroup('outdoor', '라이딩·아웃도어', [
      '자전거 라이딩', '근교 등산', '스케이트보드', '캠핑·백패킹', '수상레저',
    ]),
  ];

  /// 4대 놀거리 각 20개 = 80개
  static const List<TasteGroup> leisurePillars = [
    TasteGroup('movie', '영화', [
      '퇴근 후 심야영화', '주말 조조영화', '넷플릭스 정주행', '스릴러·추리물', 'SF·판타지',
      '액션·블록버스터', '코미디·예능', '로맨스·멜로', '애니메이션·지브리', '독립·예술영화',
      '공포·오컬트', '다큐멘터리', '영화관 팝콘메이트', '영화 보고 카페수다', 'OTT 시리즈 토론',
      '음악영화·공연실황', '마블·DC 히어로', '고전 명작 다시보기', '단편영화제 관람', '유튜브·예능 클립 공유',
    ]),
    TasteGroup('food', '맛집', [
      '동네 숨은 노포탐방', '신상 카페 도장깨기', '점심 혼밥 탈출', '퇴근 후 국밥 한그릇', '빵지순례·베이커리',
      '주말 브런치 투어', '매운맛 챌린지', '고기 굽기 장인', '횟집·해산물 투어', '디저트·빙수 탐방',
      '가성비 백반집', '야시장·길거리음식', '심야 라멘·우동', '웨이팅 맛집 도전', '로컬 찐맛집 공유',
      '테이크아웃 피크닉', '와인·치즈 페어링', '전통시장 먹거리', '건강식·포케 맛집', '2차 카페·빙수 코스',
    ]),
    TasteGroup('travel', '여행', [
      '주말 근교 드라이브', '바다 보며 멍때리기', '당일치기 기차여행', '감성 캠핑·차박', '호캉스·스파',
      '수변·한강 피크닉', '일출·노을 명소', '뚜벅이 골목투어', '맛집 중심 먹방여행', '게스트하우스 파티',
      '섬 여행·여객선', '한옥마을 산책', '야경 드라이브', '글램핑·바비큐', '축제·플리마켓 구경',
      '식물원·수목원 나들이', '사진 출사 여행', '해외 자유여행 메이트', '즉흥 당일치기 번개', '펜션·풀빌라 모임',
    ]),
    TasteGroup('game', '게임', [
      '보드게임 카페', 'PC방 롤·발로란트', '닌텐도 스위치', '방탈출 카페', '코인노래방',
      '볼링·다트 내기', '당구·포켓볼', '스크린야구·골프', '콘솔 플스 게임', '마피아·추리게임',
      '모바일 협동게임', '만화카페 정주행', '퍼즐·레고 조립', '원데이 클래스', '독서모임·책수다',
      '사진·필름카메라', 'LP·음악 감상', '반려동물 동반 산책', '동네 카페 수다번개', '오버쿡드·파티게임',
    ]),
  ];

  static const List<String> friendPreferences = [
    '약속 시간 칼같이 지키는', '대화 코드·개그결 맞는', '잘 먹고 음식 안 가리는',
    '술자리 텐션 비슷한', '선 넘지 않고 매너 좋은', '갑작스러운 번개도 환영',
    '리액션 좋고 잘 웃는', '조용히 얘기 잘 들어주는', '정산 깔끔하고 배려 깊은',
    '취미 하나쯤 겹치는',
  ];

  // 시안 §4 미입력(Fallback) 기본 문구
  static const String fallbackDays = '요일 및 시간대 조율 가능';
  static const String fallbackBlitz = '일정 조율 가능';
  static const String fallbackContact = '편안한 연락 템포';
  static const String fallbackGroupSplit = '인원·정산 조율 가능';
  static const String fallbackAlcoholTypes = '가볍게 한잔 분위기 조율';
  static const String fallbackBarAtmospheres = '대화하기 좋은 동네 공간';
  static const String fallbackSpice = '맵기 단계 미설정 · 메뉴 맞춰서 편하게 식사 가능';
  static const String fallbackFood = '메뉴 가리지 않고 골고루 잘 먹어요';
  static const String fallbackWorkout = '가벼운 동네 공원 산책';
  static const String fallbackLeisure = '영화 관람 · 동네 맛집 탐방';
  static const String fallbackOutfit = '편안한 데일리 캐주얼';
  static const String fallbackFriend = '대화 코드가 잘 맞는 편한 동네친구';
  static const String fallbackBio = '아직 취향 태그를 고르는 중이에요. 근처에서 편하게 인사 나눌 동네친구 찾아요.';
}
