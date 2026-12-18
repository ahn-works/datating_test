# HANDOVER — 공공데이터(data.go.kr) API 연결

- 최초 2026-12-17 / 갱신 2026-12-18
- ⚠️ 저장소 공개 → **키 "값"은 레포·이슈·채팅 어디에도 쓰지 말 것.** 값은 Firestore에만. 이 문서도 필드명만 쓴다.

## 0. 지금 상태 한눈에 (2026-12-18)
| 단계 | 상태 |
|---|---|
| data.go.kr 9종 활용신청·승인 | ✅ 완료 (신청현황 [승인] 실측) |
| data.go.kr 인증키 Firestore 보관 | ✅ 이미 있음 (`config/api_keys.Durunubi_key` = 계정 공용키). **새로 올릴 키 없음** |
| 서버 프록시 `/api/gov` (functions/app.js) + 앱 헬퍼(gov_data_api.dart) | ✅ 코드 작성·테스트·CI 초록 — **PR #86** (브랜치 `ccr-govapi-proxy`, SHA `b666340`), **아직 미병합·미배포** |
| 서버 배포(운영 반영) | ❌ 아직 (main 병합 + Vercel 브랜치 `ccr-9c2eeed1-zvm9vo` 반영 필요) |
| **화면 연결(앱에서 실제 호출·표시)** | ❌ **0곳. 헬퍼만 있고 어떤 화면도 아직 안 부름** |

> **중요:** 서버를 배포해도 `https://ahn-works.github.io/datating_test/` 에는 **새로 보이는 게 없다.** 화면이 헬퍼(`fetchGovItems`)를 불러서 그려야 비로소 뜬다. 그 화면 작업은 별도(디자인 바꾸면 시안 먼저).

## 1. 신청·승인된 API (data.go.kr, 전부 같은 계정 인증키 1개)
키는 `config/api_keys.Durunubi_key` 하나로 전부 호출. 서비스마다 경로만 다르다.

| 서비스 | 용도 | 경로(기관코드/서비스) |
|---|---|---|
| 한국관광공사 국문관광정보_GW (TourAPI) | 여행·액티비티·축제·코스·맛집·숙박 | (포털 참고문서 확인) |
| 한국문화정보원 한눈에보는문화정보 | 전시·공연·행사 | `B553457/cultureinfo` (기능: period2/area2/detail2/livelihood2/realm2) |
| 기상청 단기예보 | 날씨·기온 | (참고문서) |
| 소상공인 상가(상권)정보 | 동네 상권·맛집 | (참고문서) |
| 국민체육진흥공단 전국체육시설 | 스포츠·운동시설 | (참고문서) |
| 식약처 화장품 원료성분 | 뷰티(성분) | (참고문서) |
| 천문연구원 음양력 | 운세·절기 | (참고문서) |
| 환경공단 공공급속 충전기 충전정보 | 전기차 충전소 | (참고문서) |
| 한국소비자원 생필품 가격(참가격) | 물가 | (참고문서) |
| (기존)두루누비 | 산책 코스 | 2026-12-09 승인분 |
| (중지 가능)자동차 정비이력 통계 | per-car 아님(통계), OOMU 무관 | 방치해도 무해 |

## 2. 아키텍처 (SHA 29d3ded 기준, 확인됨)
- **키 저장 2곳** (firestore.rules): `app_config/public_keys`(클라 읽기: OWM·TMDB) / `config/api_keys`(서버 전용: Solapi·네이버·**Durunubi=data.go.kr** 등).
- **서버 프록시 = Vercel** (`functions/app.js` ← `api/index.js`). `ServerConfig` 의 서버 주소는 Vercel **`ccr-9c2eeed1-zvm9vo`** 브랜치 배포. 로그인·문자·소셜·네이버를 서버가 중계(Firebase Spark 외부호출 불가).
- **Cloudflare Worker = `workers/oomu-upload`** (R2 사진 전용).
- **배포/호스팅**: main push → gh-pages 자동배포, 앱 URL `https://ahn-works.github.io/datating_test/` (base-href `/datating_test/`). Actions 초록 확인(2026-12-17).

## 3. 구현된 것 (PR #86)
### 서버 `functions/app.js` — `GET /api/gov/<기관>/<서비스>/<기능>`
- 로그인 필수(`requireUser`). 키는 서버만 읽음: env `DATA_GO_KR_KEY` → 없으면 `config/api_keys` 의 `dataGoKrKey`/`Durunubi_key`.
- serviceKey 는 서버가 붙임(클라가 보낸 serviceKey 는 버림). Encoding 키는 그대로, Decoding 키는 1회 인코딩(이중 인코딩 방지).
- 경로 화이트리스트 검증(다른 호스트·상위경로 차단), 응답 본문에 키가 되돌아오면 가림, 로그에 키 값 없음. `_type=json` 기본.
### 앱 `lib/utils/gov_data_api.dart` (보호구역 밖 새 파일)
- `fetchGovItems(path, query)` → 서버 호출 + data.go.kr 표준 응답 파싱. HTTP 200 이어도 `resultCode` 가 비정상이면 `GovDataException`.
### 테스트
- functions 6건 + Flutter 9건 추가. 로컬 functions 38/38, **Branch CI 초록**(flutter test 에서 새 9건 통과 로그 확인, analyze 115건=main과 동일 증가 0, 보호구역 가드 통과).

## 4. 남은 작업 (순서대로)
1. **PR #86 → main 병합** (docs 외 코드라 병합=gh-pages 재배포되지만 화면 변화는 없음)
2. **Vercel 브랜치 `ccr-9c2eeed1-zvm9vo` 에도 같은 커밋 반영** ← 이게 돼야 서버 `/api/gov` 가 실제로 응답. (functions 코드는 main=Vercel 브랜치 동일했음)
3. **배포 후 실제 호출 검증**(UNVERIFIED): 로그인 상태로 `{서버}/api/gov/B553457/cultureinfo/area2?keyword=연남동&numOfRows=5` → 항목 오는지, 비로그인은 401 인지.
4. **화면 연결(이게 "뜨게" 하는 단계)**: 어느 탭/화면에 무엇을 보여줄지 정하고(추천: 추천/놀거리 탭에 문화행사·날씨), **디자인 바꾸면 시안 먼저 → 승인 후** 새 위젯에서 `fetchGovItems` 호출·3상태(로딩/빈/오류)·디자인 토큰 적용. `lib/services/` 직접 수정 말고 새 파일/위젯로.
5. 카카오 로컬·네이버 검색 실제 동작 테스트(미검증).

## 5. 외부 사이트 키 (대표님 가입 예정 → `config/api_keys` 추가 → Vercel 프록시 경유)
- 가입 필요: Spotify·Riot(롤)·넥슨·배그·NASA·SpaceX·업비트·빗썸·수출입은행(환율)·Reddit·API-Football.
- 이미 보유: TMDB·OWM(`app_config/public_keys`, 클라 직접) / KOBIS·KOPIS·네이버·카카오·Giphy(`config/api_keys`).
- 외부 포털 별도가입(같은 키 안 됨): 온통청년(청년정책)·고용24/워크넷·HRD-Net·자동차365.
- 전국 API 없어 건너뜀: 여성안심·착한가격업소.

## 6. 검증 상태 (과장 금지)
- data.go.kr 신청·승인 9종: 신청현황 [승인] **실측 ✅**
- 서버 라우트+헬퍼: 코드·테스트·CI **초록 ✅** (PR #86, SHA b666340). 실제 data.go.kr 응답은 **UNVERIFIED(미배포)**.
- 앱 화면 표시: **없음(미구현)** — 헬퍼만 있고 화면 연결 0곳. 배포만으로 github.io 에 뜨지 않음.
