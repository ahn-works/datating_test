# HANDOVER — 공공데이터(data.go.kr) API 연결

- 작성: 2026-12-17 / 기준 SHA: `29d3ded` (main)
- 한 줄: **OOMU용 data.go.kr 공공데이터 9종을 활용신청·승인까지 완료. 단, 앱에 연결(프록시+호출부)하는 코드는 아직 없음(UNVERIFIED).** 아래 지침대로 이어서 구현하면 됨.
- ⚠️ 저장소 공개 → **키 값은 레포·이슈·채팅 어디에도 쓰지 말 것.** 값은 Firestore에만. 이 문서도 키 "값"은 담지 않음(필드명만).

---

## 1. 오늘 신청·승인된 API (data.go.kr 신청현황에서 [승인] 실측 확인 ✅)

모두 **같은 계정 인증키 1개**로 호출됨. 그 키는 Firestore `config/api_keys` 의 **`Durunubi_key`** 에 이미 존재(= data.go.kr 모든 서비스 공용). **새 키 불필요.**

| 서비스 | 용도 | 비고 |
|---|---|---|
| 한국관광공사_국문 관광정보 서비스_GW (TourAPI) | 여행지·액티비티(레포츠)·축제·여행코스·맛집·숙박 | 핵심 |
| 한국문화정보원_한눈에보는문화정보 | 전시·공연·문화행사 | End Point `apis.data.go.kr/B553457/cultureinfo` |
| 기상청_단기예보 조회서비스 | 날씨·기온(비오는 날 추천 등) | |
| 소상공인시장진흥공단_상가(상권)정보 | 동네 상권·맛집 | |
| 국민체육진흥공단_전국체육시설 정보 | 스포츠·운동시설 | |
| 식품의약품안전처_화장품 원료성분정보 | 뷰티(성분) | |
| 한국천문연구원_음양력 정보 | 운세·절기·캘린더 | |
| 한국환경공단_공공급속 충전기 충전정보 | 전기차 충전소 위치 | |
| 한국소비자원_생필품 가격 정보(참가격) | 물가·생필품 | |
| (기존)한국관광공사_두루누비 | 산책 코스 | 2026-12-09 승인분 |
| (중지 예정)한국교통안전공단_자동차 정비이력 **통계** | — | per-car 조회 아님(통계). OOMU와 무관, 방치해도 무해 |

---

## 2. 현재 아키텍처 (확인됨, SHA 29d3ded)

- **키 저장 2곳 (firestore.rules 확인됨):**
  - `app_config/public_keys` — **클라이언트 읽기 가능**. `openWeatherApiKey`, `tmdbApiKey`. → `lib/services/discovery_api_service.dart` 가 **클라이언트에서 직접** OWM/TMDB 호출(둘 다 CORS 허용).
  - `config/api_keys` — **서버 전용** (`match /config/{docId} { allow read, write: if false; }`). Solapi·NCP·네이버 secret·**Durunubi(data.go.kr)** 등.
- **서버 프록시 = Vercel** (`functions/app.js` ← `api/index.js`, `vercel.json`). `ServerConfig.serverProxyUrl`. 로그인·문자(Solapi)·소셜·네이버를 서버에서 중계(Firebase Spark는 외부호출 불가 → Vercel 사용).
- **Cloudflare Worker = `workers/oomu-upload`** (R2 사진 업로드 전용). `oomu-upload.ansimhyang60.workers.dev`. 패턴: Firebase ID 토큰(RS256) 검증 + CORS 허용목록 + 키는 Worker env secret.
- **배포/호스팅:** `deploy.yml` 이 main push → `flutter build web --base-href /datating_test/` → gh-pages. 앱 URL **`https://ahn-works.github.io/datating_test/`**. 최근 Actions green(2026-12-17), pages-build-deployment success 확인 ✅.

---

## 3. data.go.kr 연결 — 권장 방법

data.go.kr은 ① **CORS 미지원**(브라우저 직접호출 불가) ② **키 노출 금지** → **반드시 서버 프록시** 경유.

### 권장(A): Vercel `functions/app.js` 에 라우트 추가 — 기존 패턴과 동일, 새 secret 불필요
- 서버가 이미 `config/api_keys` 를 읽으므로 거기서 `Durunubi_key` 를 꺼내 중계:
  `GET https://apis.data.go.kr/<path>?<원본쿼리>&serviceKey=<Durunubi_key>&_type=json` → JSON 반환.
- 프론트 호출 예: `GET {ServerConfig.serverProxyUrl}/api/gov/B553457/cultureinfo/area2?keyword=연남동&numOfRows=20`
- **serviceKey 이중 인코딩 주의**: `Durunubi_key` 는 Encoding 값 → 쿼리에 **그대로** 붙일 것(재인코딩 금지). 아니면 `SERVICE_KEY_IS_NOT_REGISTERED` 오류.
- ⚠️ `functions/` 는 보호구역 → 커밋 메시지에 `[approved: data.go.kr 프록시 라우트 추가]`, 기존 라우트/미들웨어 **삭제 금지**, 회귀 테스트.

### 대안(B): Cloudflare Worker `oomu-api` — 코드 이미 작성됨(대표님께 `oomu-api-worker.js` 전달)
- `oomu-upload` 와 동일 패턴(Firebase 토큰 검증 + CORS 허용목록 `ahn-works.github.io`/localhost + 키는 Worker secret).
- 배포: Workers & Pages → Create → `oomu-api` → 코드 붙여넣기 → 변수 `FIREBASE_PROJECT=test-b54fc`(평문) + **secret `DATA_GO_KR_KEY`**(= `Durunubi_key` 값, **대표님이 입력**) → Deploy. URL `oomu-api.ansimhyang60.workers.dev`, 경로 `/gov/<path>`.
- 단점: 키를 Firestore 외에 Worker secret 에 **한 번 더** 넣어야 함(중복). Cloudflare로 일원화할 때만 선택.

> 결론: **(A) Vercel 라우트 추천** — 새 키 입력이 없고 기존 비밀키 처리 방식과 일치. 어느 쪽이든 **백엔드 보호구역 변경이라 승인·테스트 필요.**

---

## 4. Flutter 호출부 (연결 구현 시)
- `lib/services/discovery_api_service.dart` 는 **보호구역** → 직접 수정은 `[approved]` 필요. 가급적 **새 서비스 파일**(예: `lib/services/gov_api_service.dart`)로 추가. 기존 `onTap`·Stream·props·상태변수·import **삭제 금지**.
- 화면 바인딩: 디자인 토큰(`lib/ui/oomu_tokens.dart`)만 사용, 3상태(로딩=스켈레톤 / 빈=아이콘+한줄+버튼 / 오류) 준수, 하드코딩 색·폰트·반경 금지.
- 응답: 대부분 `_type=json` → JSON. 일부 XML-only 서비스는 서버에서 변환하거나 클라에서 파싱.

---

## 5. 외부 사이트 키 (대표님 가입 예정 → `config/api_keys` 추가 → Vercel 프록시 경유)
- 가입 필요: Spotify · Riot(롤) · 넥슨 · 배그(PUBG) · NASA · SpaceX · 업비트 · 빗썸 · 한국수출입은행(환율) · Reddit · API-Football.
- 이미 보유: TMDB·OWM(`app_config/public_keys`, 클라 직접) / KOBIS·KOPIS·네이버·카카오·Giphy(`config/api_keys`).
- **미검증(테스트 필요)**: 카카오 로컬("안 될 거 같다"), 네이버 검색(미테스트) — 실제 호출 테스트 후 사용.
- data.go.kr 계열 중 **LINK/외부 포털**(별도 가입 필요, 같은 키 안 됨): 온통청년(청년정책·청년센터), 고용24/워크넷·HRD-Net, 자동차365(리콜·제원).
- **건너뜀**(전국 API 없음·지자체 조각): 여성안심, 착한가격업소.

---

## 6. 남은 작업 체크리스트
- [ ] 연결 방식 결정: **(A) Vercel 라우트(추천)** vs (B) Cloudflare `oomu-api` Worker
- [ ] (A) `functions/app.js` 에 `/api/gov/*` 프록시 추가 `[approved]` + 회귀테스트  /  또는 (B) `oomu-api` Worker 배포(+secret 입력)
- [ ] **새 Flutter 서비스**로 호출부 추가(보호구역 직접수정 지양), 디자인 토큰·3상태 준수
- [ ] 화면 1곳부터 실연결(예: 추천/놀거리 탭에 문화행사·날씨) → main 배포 → Actions green + 새로고침 후 유지 확인
- [ ] 카카오 로컬·네이버 검색 동작 테스트
- [ ] (선택) 자동차 정비이력 통계 API 중지

---

## 7. 검증 상태 (과장 금지)
- data.go.kr 신청·승인: 신청현황에서 9종 [승인] **실측 확인 ✅**
- 앱 연결: **UNVERIFIED(미구현)** — 앱에서 호출하는 코드 아직 없음.
- GitHub 배포: Actions green **실측 ✅**(2026-12-17), 앱 `ahn-works.github.io/datating_test/`.
- data.go.kr 키 = Firestore `config/api_keys.Durunubi_key` 와 동일(계정 공용) — 값은 확인했으나 문서에 쓰지 않음.
