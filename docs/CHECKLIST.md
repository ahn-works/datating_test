# OOMU 출시 체크리스트 (근거 문서)

> **상태(열림/닫힘)의 기준은 GitHub Issues** — https://github.com/ahn-works/datating_test/issues/1 (12/08 전환).
> 이 파일은 항목별 근거·`파일:줄`·실측을 적는 곳이다. 상태를 두 곳에 적지 않는다.

> 2026-12-07 작성. 배포본(`0629b7a`, 11/28 github.io)과 작업 브랜치(`ccr-9c2eeed1-zvm9vo`)를 **실측 비교**해서 만들었다.
>
> **규칙 3개 (어기면 또 오염된다)**
> 1. **진행률 숫자를 쓰지 않는다.** 체크박스만 쓴다. 손으로 쓴 퍼센트는 반드시 틀린다.
> 2. **실측하지 않은 것은 체크하지 않는다.** 코드만 보고 체크 금지. 못 했으면 `(미검증)` 이라고 적는다.
> 3. **체크 = 프론트와 백엔드가 둘 다 실제로 동작할 때만.** 아래 4개가 전부 되어야 한다.
>    - 화면에 보인다
>    - 값이 맞다
>    - **서버·DB 에 실제로 저장된다**
>    - **새로고침·앱 재시작 후에도 남아 있다**
>
>    UI 만 되고 저장이 안 되면 미완이다. 저장은 되는데 화면에 안 나와도 미완이다.
>    셋 중 하나라도 확인 못 했으면 체크하지 말고 `(미검증: 무엇을 못 봤는지)` 를 적는다.
>
> **새 항목을 적을 때는 반드시 `파일:줄` 또는 `화면 경로` 까지 적는다.**
> 다음 세션이 레포 전체를 읽지 않고 그 지점만 열어보게 하려는 것이다. 이게 토큰 절약의 핵심이다.
> "홈 화면 확인" 같은 건 쓸모없다. `lib/screens/oomu_home_screen.dart:665 _subscribeMeetups` 처럼 적는다.
>
> 기존 97행 스프레드시트(https://claude.ai/artifact/EkYvu6XJfosgGwZgkggGam)는 **과거 기록**이다.
> 진행률이 양방향으로 오염돼 있어(안 채운 세션 + 실측 없이 '해당없음'으로 채운 세션) 더 이상 근거로 쓰지 않는다.

---

## A. 배포 — 끝났다 (2026-12-07)

- [x] **머지 완료.** 작업 브랜치 89커밋 → main, 충돌 0. main = `36cf6b5`.
- [x] **GitHub Pages 배포 성공**, 완료 **23:06 KST**. → **github.io 는 지금 최신이다.**
- [x] 머지 전 배포 관문 3개 직접 통과 확인: `flutter analyze` 에러 0 / **`flutter test` 146개 통과** / `check_design_tokens.py --compare` 통과
- 되돌리려면 main 을 **`d616f32`** 로. (대표님이 되돌릴지 판단 중 — 내일 출근 후 결정)

- [ ] **A1. 브랜치 `ccr-9c2eeed1-zvm9vo` 를 절대 지우지 말 것** (머지했어도 그대로 둔다)
  `lib/utils/server_config.dart:5` 의 서버 주소가 그 브랜치 이름에 묶인 Vercel Preview 별칭이다.
  브랜치를 지우면 그 주소가 사라져서 서버 기능이 전부 멈춘다.
  → 나중에 스토어 제출할 때 프로덕션 도메인(`https://datating-test.vercel.app`, `/health` 200 확인됨)으로 바꾸면 그때 브랜치를 지워도 된다.

**Vercel 환경변수·프로덕션 도메인은 지금 할 일이 아니다.** 스토어 제출 단계에서 본다.
그때까지 이 항목으로 시간을 쓰지 말 것.

## B. 배포됨 — 아래는 23:06 배포로 전부 라이브 상태

**대표님 화면(github.io)에 이제 다 들어가 있다.** (머지 전에는 main 이 11/28 에 멈춰 있었다)
개별 추적 대상이 아니다. 아래 "실제 폰 확인" 2건만 남았다.

- 모임: 지난 일정 자동 숨김 + 가까운 일정순 정렬 (`scheduledAt` 단일 기준)
- 인증: 죽은 cloudfunctions → Vercel 연결 = **문자인증·소셜로그인 복구**
- 보안: 관리자 비밀번호를 소스에서 제거, ID 토큰 클레임 판정으로 교체
- 사진: Cloudflare Worker 이전 + 매직바이트 검사 + 탈퇴 시 본인 사진 전부 삭제 **[기능 고정]**
- 프로필: 닉네임·사진 변경이 과거 글·댓글·채팅에 즉시 반영
- 채팅: 삭제가 per-user (삭제한 사람 화면에서만 숨김)
- 홈: 가짜 모임 제거 + 무한 스켈레톤 12초 타임아웃·재시도
- 디자인: AlertDialog 10곳 전부 OomuSheet, 장식 이모지 전역 제거, 색·글자·반경 토큰화
- 스토어: 이용약관 공개 페이지 `web/terms.html`

**내일 대표님이 실제 폰에서 확인할 것** (컨테이너에서는 Firestore 실시간이 안 돼서 확인 불가 — 우선순)
- [ ] **1순위. 채팅방을 새로 만들어 메시지를 보내본다.** → C9 참고
- [ ] 홈 "동네모임"이 스켈레톤에서 넘어가는지
- [ ] 문자 가입(인증번호 수신 → 입력 → 가입 완료)
- [ ] 지도가 뜨는지

---

## B0. 출시 최우선 — C 보다 앞선다

- [~] **B0-1. `Flutter Android Build` — 초록으로 복구됨(12/08, `1c40218`), 단 debug APK 뿐. 스토어용 AAB 는 서명키 Secret 대기 (이슈 #2)**
  (아래는 원인 확정 기록 — CI 로그 실측)
  실패 run `47961621531`(커밋 `a3a96d1`), 실패 단계 `Build APK`. 로그 원문:
  `Execution failed for task ':app:preReleaseBuild'` / **`Missing android/key.properties for Play upload signing`**
  **원인: 코드가 아니라 파일 2개가 CI 에 없다.** `android/app/build.gradle.kts:55-60` 의 `check()` 가
  release 빌드 때 아래 둘이 없으면 일부러 멈춘다.
    1. `android/key.properties` + 업로드 키스토어(.jks) — 레포에 없고 `.gitignore` 대상. 로컬(대표님 PC)에도 **없음**(실측)
    2. `android/app/google-services.json` — 레포에 없음. 대표님 PC `oomu_app/android/app/` 에 **있음**(미추적, 11/26 생성)
  `.github/workflows/android-build.yml` 에는 이 둘을 만드는 단계가 없다.
  → **이 항목은 D4(서명키 발급)에 막혀 있다.** 코드만으로는 못 고친다.
  고치는 순서: ① D4 에서 키스토어 발급 ② 키스토어·key.properties·google-services.json 을 **GitHub Secret(base64)** 으로 등록
  ③ 워크플로에 "Secret → 파일 복원" 단계 추가 + `flutter build appbundle --release` 로 변경(스토어는 AAB).
  ※ 비밀값은 레포·문서에 쓰지 않는다. 세 번째는 코드 수정이라 **대표 지시 후**.
  (미검증) 위 2개를 채우면 통과하는지 — 그 뒤 다른 단계가 또 실패할 수 있다.
- [ ] **B0-2. D4·D5 를 병렬로 지금 시작** (개발자 계정 / AAB 서명키 / 위치기반서비스 신고)
  심사·대기가 붙어 며칠 걸린다. 코드 작업과 동시에 진행해야 출시가 안 밀린다.

---

## C. 남은 작업 — 코드로 고쳐야 함

- [ ] **C1. 스팟 화면 하드코딩 샘플 제거**
  `lib/screens/oomu_spot_screen.dart:42` — `widget.initialSpots ?? _sampleSpots`.
  홈을 거치지 않고 열면 아직 샘플이 뜬다.
  같은 종류 잔재: `oomu_spot_screen.dart:44` TODO(샘플 스팟 목록 `_sampleSpots` 삭제), `lib/screens/oomu_home_screen.dart:198` TODO(하드코딩 번개 `_liveSpots`·`_yeosuLiveSpots` 삭제). 둘 다 "스토어 제출 직전" 주석.
- [ ] **C2. 미사용 import 2건 제거**
  `lib/services/chat_repository.dart:2,7` — analyze 경고 2건의 전부.
  ※ 보호구역 파일이므로 **대표 지시 후에만**.
- [ ] **C3. DB 비었을 때 홈·지도 빈 화면 대응**
  지도 발견의 예시 마커(`_presetMeetups`)가 삭제돼 모임 0건이면 마커가 없다.
  빈 상태(Empty State) 문구 + 행동 버튼이 필요하다. 가짜 데이터로 되돌리는 것은 금지.
- [x] **C4. 봇 모임 날짜 자동갱신 동작 확인** — 12/08 실측: 봇 날짜 점검 18개(변경 0), Secret 등록 후 워크플로 정상 (`docs/STATUS.md` 백엔드 표)
  `.github/workflows/refresh_bot_dates.yml` — main 머지 + `FIREBASE_SERVICE_ACCOUNT_JSON` Secret 필요.
- [x] **C5. `scripts/seed_meetups.py` 문법 오류 — 이미 고쳐져 있다 (12/08 실측)**
  `ast.parse` 통과. 최근 수정 `a3442ba`, `8cd54e5`. 예전에 깨졌다는 기록은 낡았다.
  **(미검증)** 실제 실행(Firestore 쓰기)은 안 했다. 문법만 통과.
- [ ] **C6. 사진 단일 장애점 검토**
  업로드도 표시도 `oomu-upload` Worker 하나에 의존(R2 버킷 공개 꺼짐, base64 폴백 제거).
  Worker 가 죽으면 업로드·표시 동시 불능. **사진 기능은 고정(FREEZE)** 이라 해제 승인 필요.
- [ ] **C7. 카카오 로그인 버튼 무반응 재확인**
  12/07 실측에서 클릭 반응 없음. 네이버는 `nid.naver.com` 도달 확인됨.
- [ ] **C8. 채팅 안 읽은 수(`lastReadAt`) 구현**
  미착수.
- [ ] **C9. 테스트 채팅방 데이터 소실 — 기능 결함인지 데이터 소실인지 가린다**
  예전에 테스트하던 채팅방이 사라졌다. **머지 전(구버전)에도 이미 없었으므로 머지와 무관하고,
  main 을 되돌려도 돌아오지 않는다.** 데이터가 지워진 것으로 보인다.
  (추측) 다른 세션의 QA 데이터 정리 때 Firestore `chatRooms/codex-ui-1126` 까지 지워졌을 가능성.
  슬랙에 "앱 실측 fixture 라 삭제 전 확인" 메모가 있었다.
  판정법: **방이 새로 만들어지고 메시지가 가면 기능은 정상 — 데이터만 날아간 것.** 안 되면 진짜 결함.

- [~] **C10. [P1] 상세 화면 뒤로가기 무반응 — 원인 특정됨 (12/08 실측). 12/09 코드 반영: 글 상세·채팅방은 `oomuBack`(pop 할 곳 없으면 홈), 프로필 수정은 뒤로가기 버튼 추가(`3ae6622`). 폰 확인 대기 `UNVERIFIED(폰)`**
  **어제 보고서의 "원형 버튼만의 문제"는 틀렸다.** 보고된 5곳 중 3곳(글 상세
  `community_post_detail_screen.dart:1203`, 채팅방 `oomu_chat_room_screen.dart:878`,
  프로필 수정 `profile_edit_screen.dart:813`)에는 원형 버튼이 없고 평범한 IconButton 이며, 그것도 무반응이었다.
  **원인: 라우트 스택. `lib/main.dart:117-123`, `:125-131`**
  딥링크(`?detail=`, `?comm_detail=`)로 들어오면 상세 화면이 **Navigator 루트**가 되어
  `Navigator.pop` 이 돌아갈 곳이 없다. 버튼은 정상 동작 중이다.
  실측: 모임상세 딥링크 6회 클릭 → URL·화면 불변 / 대조군 홈→알림(정상 push) → **1회에 복귀** /
  위젯테스트로 원형버튼 조합 재현(SliverAppBar expandedHeight240·pinned·stretch + BouncyTap 0.90 + 40x40)
  → push 후 중앙 탭 **1회에 pop 성공**, 터치영역 48x48 로 보이는 원과 일치.
  → **배제됨**: Transform.scale, 드래그 인식기, 터치영역 오프셋, CircleAvatar 구조.
  **고치는 법(프론트만)**: 각 상세의 뒤로가기를
  `Navigator.canPop(context) ? Navigator.pop(context) : Navigator.pushReplacement(홈)` 으로 바꾼다.
  또는 `main.dart` 딥링크 분기에서 홈 위에 상세를 push 하도록 초기 라우트를 2단으로 깐다.
  **(미검증)** 로그인 후 목록→상세 **정상 push 경로**에서도 같은 증상인지는 확인 못 했다
  (테스트 계정 비밀번호 없음 + 컨테이너 Firestore 실시간 제한으로 목록이 안 떠서 진입 불가).
  어제 검수는 로그인 상태였으므로 **다른 원인이 하나 더 있을 수 있다.** 이벤트 상세도 진입 불가로 미검증.
- [ ] **C11. QA 잔여물이 라이브에 노출됨** — `[codex QA]` 이름의 모임·글·채팅방이 대표님 화면에 보인다.
  Firestore 문서 삭제 건이다(코드 아님). 후보: `codex-qa-6c845964`, `codex-ui-1126`.
  ※ `codex-ui-1126` 은 C9 의 소실된 채팅방과 같은 id 다. **지우기 전에 C9 판정을 먼저 끝낸다.**
- [ ] **C12. 봇 모임 참여자 카드 누락** — `members` 2명인데 카드 1명.
  `users/bot_jiyeon`·`users/bot_jungjae` 문서가 **404**. 프론트는 정상이고 DB에 유저 문서가 없다.
  또한 `members` 가 문자열로 들어간 문서 5건(`bot_meetup_singil_*` 4건, `codex-ui-1126`) → 배열 통일 필요.
- [ ] **C13. 발견 탭이 동네를 무시한다** — 성수동 사용자에게 신길동(13.5km) 추천.
  원인은 `trend_events.region` 이 **0/29 미입력**. `scripts/fix_trends_region.py --apply` 미적용.
  → `FIREBASE_SERVICE_ACCOUNT_JSON` Secret(D2) 이 선결이다.
- [~] **C14. 채팅 시간 표기 오류** — 채팅 목록이 전부 "방금". 방 안에서는 17:27 아래에 11:05 (정렬 역전). 코드 반영됨(`formatChatListTime`, `updatedAt` 기준·없으면 비움, 테스트 있음). **폰 확인 대기 `UNVERIFIED(폰)`**
- [ ] **C15. 이벤트 데이터 품질** — 장소명 "고척스카이돔 고척스카이돔" 중복, 36.5℃ 배지.
  표시 단계에서 중복 제거할지 DB를 고칠지 판단 필요.
- [ ] **C16. 레거시 R2 URL 이미지 403 깨짐** — `pub-2e97ef….r2.dev` 주소를 쓰는 이미지가 안 뜬다.
  R2 버킷 공개가 꺼져 있어서다. 현재 경로는 Worker(`oomu-upload`) 다. **사진 기능은 고정(FREEZE)** → 승인 필요.
- [ ] **C17. 슬랙 무료 평가판 12/11 종료**
  CLAUDE.md 가 세션에게 슬랙을 읽으라고 지시하는데 12/11 이후 안 될 수 있다.
  `#공지용` 지시서·총정리 문서를 그 전에 레포 `docs/` 로 옮긴다.
  12/09: `#공지용`을 읽었다. 글에 비밀값 이름과 계정 메일이 섞여 있어 **그대로 옮기면 공개 저장소에 노출된다.** 정제본(비밀값·메일 제거)을 만든 뒤 옮긴다. 정제본 작업은 아직 안 함.

- [ ] **C18. 에러를 조용히 삼키는 빈 `catch` 60곳** (로컬 폴더 대조 보고에서 발견, 현재 레포에서 개수 재확인함)
  `grep -rnE "catch \((_|e|err)\) *\{\s*\}" lib/` → 60건. **그중 26건이 `lib/services/` (보호구역, 읽기만)**.
  실패해도 사용자·로그에 안 남아 "저장했다고 나오는데 안 됨" 류 증상의 후보다. 특히 `auth_service.dart` 에 10곳 이상.
  → 화면 쪽(34건)부터 `catch` 에 토스트 또는 로그를 넣는다. services 26건은 **대표 지시 후**.
  (미검증) 각 건이 의도된 무시인지는 하나씩 보지 않았다.
- [ ] **C19. 죽은 코드 `_seedDatabase`** — **코드 제거함**(12/08, 이슈 #7): `lib/screens/oomu_home_screen.dart` 의
  빈 함수 `_seedDatabase` 와 `OOMU_SEED_DEMO_DATA` 호출 블록을 지웠다. 참조는 정의 1 + 호출 1뿐이었다.
  analyze 에러 0·신규 0, test 153 통과. **(미검증) 앱에서 홈 화면이 뜨는지는 컨테이너 한계로 못 봤다 → 폰/PC 확인 후 체크.**
- **참고 (결함 아님)**: `lib/widgets/meetup_participation_action.dart:47` "참여 신청 준비 중" 버튼은
  `MeetupApplicationService.enabled == false` 일 때만 뜨는 의도된 비활성 상태다.

- [ ] **C20. 도달 불가 화면 3개 — 삭제함**(12/08, 이슈 #7)
  `lib/screens/error_screen.dart`(ErrorScreen), `permission_screen.dart`(PermissionScreen), `filter_screen.dart`(FilterScreen).
  삭제 전 참조 **`lib/`·`test/`·`web/` 모두 0건** 재확인(HEAD 19bca58, 문자열 라우트도 0건). 삭제 후 `flutter analyze` 에러 0·112건→112건(신규 0),
  `flutter test` 153 통과. 토큰 검사 +0. 디자인 토큰·UI 린트 기준선에서 3개 파일 항목만 제거(추가 0줄).
  **(미검증) 앱 실행 화면 확인은 안 했다 — 삭제한 화면이 아무 데서도 안 열렸으므로 영향 없을 것으로 보지만 추정이다.**


- [ ] **C21. [P1 후보] 탈퇴가 안 되고 가입 화면이 다시 뜬다 (12/09 대표님 실측, 테스트 계정)**
  탈퇴 후 자동으로 가입 절차가 시작되고, 프로필 사진 선택을 3번 요청한다. 로그아웃 뒤 관리자 계정으로 검수를 이어 갔다.
  확인할 것: 탈퇴 시 `users/{uid}`·`private/contact` 삭제 여부, 재로그인 시 `isProfileComplete` 판정, 탈퇴 뒤 세션 정리. 코드 원인은 아직 안 봤다. **(미검증)**
- [ ] **C22. 장소 검색 지도 점검 (12/09 코드 반영, 폰 확인 대기)**
  지도가 안 뜨던 원인 = 네이버 인증 URL 길이(약 3KB 이상 → 500). 마커를 URL에서 빼고 메시지로 보내도록 고침(`2eb79ff`). 목록 5곳 제한 = 네이버 지역 검색 한 번에 5곳, 동네 변형 검색 추가. `UNVERIFIED(폰)`: 지도 로딩 시간, 10곳 이상 표시, 목록·지도 선택.
- [ ] **C23. 가입 흐름 방향 변경 (킵)** — 직업 → MBTI → 어떤 사람인지 → 관심사 → 선호하는 친구 특징 → 프로필 사진. 설계와 DB 구조 승인 필요. 위피 앱 확인 후 대표님이 결정.
- [ ] **C24. 프로필 상세 재설계 (킵)** — 시안 v2(https://claude.ai/artifact/1i84b93iJghCVDByH6S25Y). 대표님이 위피 앱 확인 후 결정. 코드 미반영.
---

## D. 대표님만 할 수 있는 일 (코드 아님)

- [ ] **D1. Vercel Production 환경변수** (= A2)
- [ ] **D2. GitHub Secret `FIREBASE_SERVICE_ACCOUNT_JSON` 등록**
  미등록이라 봇·백업·크롤러 워크플로가 매일 실패 중.
- [ ] **D3. 네이버·카카오 개발자 콘솔에 프로덕션 도메인 콜백 추가**
- [ ] **D4. Google Play 개발자 계정 + AAB 서명키** ← **B0-1 이 이것에 막혀 있다.** 로컬 PC 에도 키스토어는 없다(실측)
- [ ] **D5. 위치기반서비스 사업 신고**
- [ ] **D6. 스토어 등록 자료** (스크린샷, 설명, 아이콘)
- [ ] **D7. iOS** — Mac 필요
- [x] **D8. 대표님 PC `.gemini` 문서 12개 — 백업본(`backup/2026-12-08/local_pc/gemini_project_docs/`)으로 읽음 (12/08)**
  **결론: 코드가 아니라 디자인·기획 가이드라서 지금 배포할 것은 없다.** 출시 후 기능 후보로만 둔다.
  문서들이 가리키는 `docs/OOMU_UI_GUIDE.md`·`OomuUiHelpers.bgWarmIvory` 는 **지금 레포에 없다**(옛 기준). 예시 코드의 하드코딩 색·이모지를 그대로 쓰면 디자인 토큰 규칙 위반.
  `rules/ui_checklist_workflow.md` 는 진행률 퍼센트를 쓰라고 해서 **체크리스트 규칙 1과 반대** → 쓰지 않는다.
  기능 아이디어(출시 후 후보): 1/N 정산 계산서(`escrow-split-billing`, 결제 연동 필요 = 비즈니스모델), 안심 귀가 타이머·여성 전용 필터(`women-safe-anti-creep`),
  매너온도 게이지·인증 배지(`manner-temp-badges`, 일부는 앱에 이미 있음), 아이스브레이킹 게임(`interactive-game-icebreakers`), 가치관 문답 프로필(`wippy-social-jamanchu`, 친구추천 AI 기획 참고).
  (미검증) 12개 중 제목·설명·소제목만 읽었고 본문 전체는 안 읽었다.

---

## 순서

```
A 머지·배포 완료(12/07 23:06)  →  실제 폰 확인(채팅방 먼저)  →  B0 Android 빌드  →  C  →  D
                                                              └ D4·D5 는 B0 과 병렬로 지금 시작
```

**B0(Android 빌드)이 C 보다 먼저다.** AAB 가 안 나오면 아무리 고쳐도 스토어에 올릴 수 없다.

---

## 실측 근거 (2026-12-07)

- `flutter analyze` (브랜치): **에러 0 / 경고 2 / info 112**
- 삭제된 화면 12개(`f638034`): 배포본에서도 진입점 0건 — **도달 불가 맞음, 퇴보 아님**
- `https://datating-test.vercel.app/health` → **200**
- 배포본 대비 브랜치: 커밋 89개, `lib/` 69파일 (+3,117 / −8,020)
- `flutter test`: **146개 통과** (머지 전 직접 실행)
- `check_design_tokens.py --compare`: 통과. 단 결과가 전부 `-> 0` 으로 나온다.
  하드코딩이 0이 됐다는 뜻이지만 **스크립트가 파일을 못 찾았을 가능성**도 있다. 한 번 확인 필요.
- 슬랙 #oomu-전체 **라이브 화면 캡처 5장(23:23~23:24)** = 배포 완료(23:06) **이후**라 **신버전 화면**이다.
- **슬랙 12/07 23:41 — 배포본 `36cf6b5` 39화면 전수 검수 보고서** (DB 쓰기 0건). 위 C10~C16 의 출처.
  백엔드는 정상 확인: Vercel `/health` 200 · Worker `/health` 200 · Firestore 유지(meetups 22·trend_events 29·community_posts 37) · 비로그인 403 · 네이버 지도·약관 정상
- 슬랙 12/07 23:45 — 11/12~11/18 캡처 **274장** zip 5개(과거 증거). `browser/` 는 48시간 자동정리라 11/18 이전 임시 캡처는 없음
- 슬랙 백업 3개(22:37~22:38): ① main `0629b7a7`(11/28) 전체 zip ② 11/12 로컬 사본
  ③ 11/16(작업 파일 삭제돼 `.git` 만 남음, HEAD `84f3dc4`). **①은 이미 비교 완료.**
- **대표님 PC 폴더 대조 (12/08)** `oomu_app`·`oomu_dev_tools` — 레포에 없는 **코드 작업물은 사실상 없다.**
  `oomu_app` 은 git 저장소(브랜치 `pc-sync-1127`, HEAD `0c6f2d36` 11/27). 안 올라간 커밋 0, 스태시 0, 수정 중 파일 0.
  `oomu_dev_tools` 는 Flutter SDK 3.47.8 원본(수정 없음). **가져올 코드 없음.**
  레포에 없는 것: reflog 전용 커밋 `25f44098`(11/25, 이후 커밋이 같은 파일을 다시 고쳐 유실 여부 미검증) / `scratch/*.py` 36개
  (CI 디버깅·Slack 전송용, **토큰 하드코딩 여부 미검증이라 레포로 안 옮긴다**) / `antigravity_*.md` 4개(옛 작업지시) /
  `.gemini/` 프로젝트용 스킬 문서 12개(제품 아이디어 문서 — D8 참고)
- **미검증**: 디자인 전역 치환 후 "시각 변화 0" 주장(앱 구동 캡처 안 함), Vercel 대시보드 미확인
