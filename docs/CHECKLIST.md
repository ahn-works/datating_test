# OOMU 출시 체크리스트 (단일 기준)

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

## A. 배포 차단 — 이게 전부 끝나기 전엔 main 머지 금지

머지하는 순간 문자인증·소셜로그인·장소검색이 죽는다.

- [ ] **A1. 앱의 서버 주소를 프로덕션으로 교체**
  `lib/utils/server_config.dart` 의 `defaultFunctionsUrl` 이 **브랜치 전용 Preview URL**(`...git-ccr-9c2e...vercel.app`)이다.
  브랜치를 머지·삭제하면 이 별칭이 사라진다.
  → `https://datating-test.vercel.app` 로 교체. (2026-12-07 `/health` → **200** 확인)
  ※ `deploy.yml` 은 `NAVER_MAP_CLIENT_ID` 만 주입하고 `OOMU_SERVER_PROXY_URL` 은 주입하지 않는다. **CI로 우회 불가, 소스를 고쳐야 한다.**

- [ ] **A2. Vercel Production 환경변수 확인** (대표님)
  환경변수는 Preview / Production 스코프가 **따로**다. Preview 에만 있으면 머지 후 500.
  Settings → Environment Variables 에서 **Production 스코프**에 아래가 있는지 확인:
  `SOLAPI_*` · `NAVER_*` · `KAKAO_*` · `R2_*` · `FIREBASE_SERVICE_ACCOUNT` · `ADMIN_EMAILS`

- [ ] **A3. Vercel Production Branch 가 `main` 인지 확인** (대표님)
  Settings → Git

- [ ] **A4. 머지 후 프로덕션 `/health` 1회 확인**
  `https://datating-test.vercel.app/health` → 200 이어야 한다.

---

## B. 배포 대기 — 코드는 끝났고 머지 한 번이면 전부 라이브

**대표님 화면(github.io)에는 아직 하나도 없다.** main 이 11/28 에 멈춰 있어서다.
개별 추적 대상이 아니다. A 를 끝내고 머지하면 통째로 해소된다.

- 모임: 지난 일정 자동 숨김 + 가까운 일정순 정렬 (`scheduledAt` 단일 기준)
- 인증: 죽은 cloudfunctions → Vercel 연결 = **문자인증·소셜로그인 복구**
- 보안: 관리자 비밀번호를 소스에서 제거, ID 토큰 클레임 판정으로 교체
- 사진: Cloudflare Worker 이전 + 매직바이트 검사 + 탈퇴 시 본인 사진 전부 삭제 **[기능 고정]**
- 프로필: 닉네임·사진 변경이 과거 글·댓글·채팅에 즉시 반영
- 채팅: 삭제가 per-user (삭제한 사람 화면에서만 숨김)
- 홈: 가짜 모임 제거 + 무한 스켈레톤 12초 타임아웃·재시도
- 디자인: AlertDialog 10곳 전부 OomuSheet, 장식 이모지 전역 제거, 색·글자·반경 토큰화
- 스토어: 이용약관 공개 페이지 `web/terms.html`

**머지 직후 실제 폰에서 확인할 것** (컨테이너에서는 Firestore 실시간이 안 돼서 확인 불가)
- [ ] 홈 "동네모임"이 스켈레톤에서 넘어가는지
- [ ] 문자 가입 흐름(발송 → 인증번호 입력 → 세션 발급)

---

## C. 남은 작업 — 코드로 고쳐야 함

- [ ] **C1. 스팟 화면 하드코딩 샘플 제거**
  `lib/screens/oomu_spot_screen.dart:42` — `widget.initialSpots ?? _sampleSpots`.
  홈을 거치지 않고 열면 아직 샘플이 뜬다.
- [ ] **C2. 미사용 import 2건 제거**
  `lib/services/chat_repository.dart:2,7` — analyze 경고 2건의 전부.
  ※ 보호구역 파일이므로 **대표 지시 후에만**.
- [ ] **C3. DB 비었을 때 홈·지도 빈 화면 대응**
  지도 발견의 예시 마커(`_presetMeetups`)가 삭제돼 모임 0건이면 마커가 없다.
  빈 상태(Empty State) 문구 + 행동 버튼이 필요하다. 가짜 데이터로 되돌리는 것은 금지.
- [ ] **C4. 봇 모임 날짜 자동갱신 동작 확인**
  `.github/workflows/refresh_bot_dates.yml` — main 머지 + `FIREBASE_SERVICE_ACCOUNT_JSON` Secret 필요.
- [ ] **C5. `scripts/seed_meetups.py` 문법 오류 수정**
  원래부터 깨져 있어 봇 생성 스크립트 자체가 실행 불가.
- [ ] **C6. 사진 단일 장애점 검토**
  업로드도 표시도 `oomu-upload` Worker 하나에 의존(R2 버킷 공개 꺼짐, base64 폴백 제거).
  Worker 가 죽으면 업로드·표시 동시 불능. **사진 기능은 고정(FREEZE)** 이라 해제 승인 필요.
- [ ] **C7. 카카오 로그인 버튼 무반응 재확인**
  12/07 실측에서 클릭 반응 없음. 네이버는 `nid.naver.com` 도달 확인됨.
- [ ] **C8. 채팅 안 읽은 수(`lastReadAt`) 구현**
  미착수.

---

## D. 대표님만 할 수 있는 일 (코드 아님)

- [ ] **D1. Vercel Production 환경변수** (= A2)
- [ ] **D2. GitHub Secret `FIREBASE_SERVICE_ACCOUNT_JSON` 등록**
  미등록이라 봇·백업·크롤러 워크플로가 매일 실패 중.
- [ ] **D3. 네이버·카카오 개발자 콘솔에 프로덕션 도메인 콜백 추가**
- [ ] **D4. Google Play 개발자 계정 + AAB 서명키**
- [ ] **D5. 위치기반서비스 사업 신고**
- [ ] **D6. 스토어 등록 자료** (스크린샷, 설명, 아이콘)
- [ ] **D7. iOS** — Mac 필요

---

## 순서

```
A (4건)  →  main 머지 = B 9건 한 번에 해소  →  실제 폰 확인  →  C (8건)  →  D
```

**A 가 끝나기 전에 C 를 하는 것은 의미가 없다.** 고쳐도 대표님 화면에 안 나타난다.

---

## 실측 근거 (2026-12-07)

- `flutter analyze` (브랜치): **에러 0 / 경고 2 / info 112**
- 삭제된 화면 12개(`f638034`): 배포본에서도 진입점 0건 — **도달 불가 맞음, 퇴보 아님**
- `https://datating-test.vercel.app/health` → **200**
- 배포본 대비 브랜치: 커밋 89개, `lib/` 69파일 (+3,117 / −8,020)
- **미검증**: 디자인 전역 치환 후 "시각 변화 0" 주장(앱 구동 캡처 안 함), `flutter test` 미실행, Vercel 대시보드 미확인
