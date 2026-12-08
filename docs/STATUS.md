# OOMU 통합 현황 (STATUS) — 모든 채팅 공용 · 세션 시작 시 이것부터 읽기

> 이 파일이 **유일한 최신 현황**이다. 날짜별 `HANDOFF_NEXT_*.md` 는 과거 기록이고, 서로 충돌하면 **이 파일이 이긴다**.
> **작업을 끝낼 때마다** 이 파일의 "재작업 금지"·"백엔드 상태"·"최근 작업"을 갱신하고 커밋한다. (여러 채팅이 같은 걸 반복하는 걸 막는 핵심 장치)
> 마지막 갱신: **2026-12-08**

<!-- BRIEF_START -->
## 📍 먼저 열어볼 곳 (브랜치·채팅과 무관하게 항상 최신)
- **상태의 기준 = GitHub Issues [#1 주 작업개요](https://github.com/ahn-works/datating_test/issues/1)** (열림/닫힘). 항목별 근거·`파일:줄`은 **[`docs/CHECKLIST.md`](CHECKLIST.md)**.
- 옛 스프레드시트(진행률 양방향 오염)는 과거 기록이다. 읽지도 쓰지도 말 것.
- 이 파일(STATUS.md)은 **잘 안 바뀌는 핵심**만 담는다. 날짜별 상세는 해당 이슈의 복구 요약 댓글.

## ⛔ 재작업 금지 / 이미 끝난 것 (다시 하지 말 것)
- **사진 업로드·표시·삭제 = 고정(FREEZE, 2026-11-30)**. Cloudflare Worker `oomu-upload` + R2 `oomu-spot`. 고정 파일 목록은 `scripts/feature_freeze.json`. 건드리면 Branch CI 실패. 해제는 대표 승인 + 커밋메시지 `[freeze-unlock: 사진...]`.
- **문자(SMS) 인증 = 발송 작동 확인됨(2026-12-04)**. Solapi API → 카카오 알림톡 템플릿 → 발송 end-to-end 성공(대표가 인증번호 수신 확인). **다시 확인하거나 재작업하지 말 것.** Firebase 전화인증 아님. 키는 Firestore `app_config/solapi`. (솔라피 IP 접근제한은 대표가 해제함)
- **서버 = Vercel**(`functions/app.js`). Firebase Spark 무료(결제계정 없음 → Blaze·Cloud Functions 불가). `cloudfunctions.net/api` 는 죽음(404). 앱 서버주소 `lib/utils/server_config.dart` = Vercel 주소.
- **지도 = 네이버만. 사진 = Cloudflare. DB/인증 = Firebase(무료).**
- **작업 브랜치 `ccr-9c2eeed1-zvm9vo` 를 절대 지우지 말 것(2026-12-07).** main 에 머지했어도 그대로 둔다.
  `lib/utils/server_config.dart:5` 의 서버 주소가 **그 브랜치 이름에 묶인 Vercel Preview 별칭**이다.
  브랜치를 지우면 **문자인증·소셜로그인·장소검색이 죽는다.**
- **Vercel 환경변수·프로덕션 도메인은 지금 할 일이 아니다(2026-12-07).** 스토어 제출 단계 과제다.
  대표님이 세 번 아니라고 하셨다. **여기에 시간 쓰지 말 것.**
  (프로덕션 `https://datating-test.vercel.app/health` 는 **200** 으로 살아 있음)
- **"11/27 전 100%" 는 상당 부분 하드코딩·가짜 데이터였다.** 코드가 망가진 게 아니다
  (`flutter analyze` 에러 0, 삭제된 화면 12개 참조 0건 확인). **또 조사하지 말 것.**

## 백엔드 상태 한눈에
| 기능 | 상태 | 비고 |
|---|---|---|
| 서버 배포 | ✅ Vercel | **Preview URL(브랜치 별칭) 그대로 쓴다.** 프로덕션 도메인 교체는 스토어 제출 때 |
| 웹 배포(github.io) | ✅ **최신**(12/07 23:06) | main `36cf6b5` 배포 성공 |
| Android AAB 빌드 | ❌ **실패 중** | `Flutter Android Build` 워크플로. 머지 전부터 실패. **출시 최우선** |
| SMS 인증 발송 | ✅ 확인(12/4) | 앱 가입화면의 인증번호 입력(verify) 흐름은 아직 미실측 |
| 네이버 로그인 | ✅ 시작 작동(12/7 실측) | 클릭→실제 nid.naver.com authorize 도달. 실계정 완료는 미검증 |
| 카카오 로그인 | ⚠️ 미확정 | 버튼 클릭 반응 재확인 필요 + 토큰교환 미검증 |
| 사진(R2) | ✅ 고정 | |
| Firestore 보안규칙 | ✅ 운영 게시 | |

## ⚠️ 작업 컨테이너 환경 한계 (앱 버그 아님 — 또 파지 말 것)
- 이 클라우드 컨테이너는 **Firestore 실시간 연결(`snapshots`/Listen 채널)을 못 버틴다**. 그래서 **홈 "동네모임"이 로컬 실측 때 스켈레톤에서 안 넘어간다**. 발견 탭(`.get` 1회성 조회)은 정상. → 실제 폰/깃헙에선 정상. **홈 모임 로딩을 "버그"로 또 조사하지 말 것** (단, 무응답 시 타임아웃·재시도 없는 보강은 체크리스트 #91).
- Firebase admin 토큰 / 네트워크 시크릿은 **컨테이너가 바뀌면 만료(401)**. 재로그인 필요. test11 사용자 토큰은 Firestore REST 직접 조회에 안 먹힘(Google OAuth 토큰만 받음).
- `github.io` = **main 자동배포**. 2026-12-07 23:06 배포 성공 → **지금 github.io 는 최신이다.** 앞으로도 브랜치 작업은 main 에 머지해야 대표님 화면에 나타난다.
<!-- BRIEF_END -->

## 배포 상태 (2026-12-07 갱신)
- **머지·배포 완료.** 작업 브랜치 89커밋 → main, **충돌 0**. main = **`36cf6b5`**.
- **GitHub Pages 배포 성공, 완료 23:06 KST.** → github.io 가 최신.
- 머지 전 배포 관문 3개 직접 통과 확인: `flutter analyze` **에러 0** / **`flutter test` 146개 통과** / `check_design_tokens.py --compare` 통과.
- **되돌리려면 main 을 `d616f32` 로.** 대표님이 아직 되돌릴지 판단 중(내일 출근 후 결정).
- 사라진 테스트 채팅방은 **머지와 무관**하다(구버전에도 이미 없었음) → 되돌려도 안 돌아온다. `docs/CHECKLIST.md` C9.

## 완료의 뜻
- 체크 = 화면에 보인다 + 값이 맞다 + **DB 에 저장된다** + **새로고침 후에도 남는다**. 넷 중 하나라도 못 봤으면 `(미검증: 무엇을)`. 진행률 숫자는 쓰지 않는다.

## 최근 작업 요약 (전 채팅 누적 — 중복 방지용, 최신→과거)
- **12/08**: 작업 상태를 **GitHub Issues(#1~#12)** 로 전환. Android 빌드를 서명키 유무로 분기(키 없으면 debug APK 만 → 초록, 스토어용 아님, #2). gh-pages 의 Vercel 빨간 X 제거. 봇 날짜·백업·동네 채우기 워크플로 정상 확인(Secret 등록 후), 동네 채우기 실제 실행은 대표 승인 대기. 공개 저장소에 올라가던 DB 백업(회원·채팅 포함) 28개 삭제·평문 업로드 중단(#12). 뒤로가기·빈 상태·채팅 시간 패치는 검증 끝, 병합 대기(#4).
- **12/07 (이 세션)**: 브랜치 89커밋 **main 머지 + 배포 완료**(위 "배포 상태"). 상시 지침 구조 정리 — `CLAUDE.md`(50줄), `docs/CHECKLIST.md`, `.claude/hooks/guard-edit.sh`(백엔드 수정·import 삭제·이모지 차단), 스킬 `oomu-design-20`·`oomu-feature-match`·`oomu-code-health`·`oomu-design-spec`, 에이전트 `oomu-tester`·`oomu-auditor`·`oomu-recorder`. **전부 main 에 있다.**
  ※ **스킬을 새로 만들기 전에 기존 것을 먼저 확인할 것** — `anthropic-skills:oomu-fullstack-review`·`oomu-security-check`·`oomu-dev-rules` 가 이미 있었다.
  ※ `lib/services/chat_repository.dart:2,7` 미사용 import 2건 = analyze 경고의 전부. **보호구역이라 대표 지시 후에만.**
- **12/07 (다른 채팅)**: 홈 '오늘 번개'·스팟 하드코딩 → **실제 Firestore 모임 연결**(재작업 금지). 프로필 동기화 1차(내 프로필 변경이 과거 글·댓글·채팅 반영, `lib/widgets/live_profile.dart`). 채팅 삭제 per-user(삭제한 사람 화면만 숨김). 모임 사진 **R2 URL만 저장**(Firestore base64 폴백 제거). UI 디자인 토큰 마무리(#20: lib/widgets·lib/ui 글자·반경·색, 2px→1px). #91·AlertDialog·AI티 제거 기록(실제 상태는 체크리스트 확인). 백엔드 가짜 6건 수정 정리. 미사용 화면 삭제(party/travel_*).
- **12/07**: #86 봇 모임 날짜 자동 롤포워드 스크립트 + 매일 워크플로(main 병합+`FIREBASE_SERVICE_ACCOUNT_JSON` 시크릿 시 자동). #85 날짜표기=대표 "현행유지(시안D)" 확정. (이 세션) 체크리스트 12/4~12/7 작업 반영·#83/#36 실측 통과·#91 신규 행.
- **12/06**: 이용약관 공개 페이지 `web/terms.html` 추가(privacy·delete_account·terms 3종 완비, 표준 템플릿—법무 최종본 대표 과제). 지도 발견 카테고리 칩 이모지 제거. 홈 섹션 소제목 잘림(#83)·목록 카드 분류 아이콘(#84) 수정.
- **12/04**: 서버 cloudfunctions→**Vercel 연결**(server_config) + 저장소 root 배포 + `FIREBASE_SERVICE_ACCOUNT` base64 지원 + 임시 진단 제거 → **문자 발송 확인**. 모임 개설 성공 안내 OomuSheet화 + 발견 포스터 실패 플레이스홀더. 홈/채팅 UI 정리(상단 검색바·채팅 전송바·공연전시 플레이스홀더·동네 안내 문구 구어체·채팅 아이콘). 체크리스트 잔여 행 추가(개설폼 장소 잔류·지도 예시모임·제목 '&' 외톨이).
- **12/03**: 홈 모임 카드 시안 D 마감(+N 얼굴 수 기준 P1), 봇 createdAt 타입 통일·목록 한도 상향·정렬 화살표 제거(#83/84/86), 모임 상세 참여멤버 프로필 카드화, 백로그 문서(태그·검색/정모/발견 확장/데일리).
- **12/01**: 모임 일정 단일 기준 scheduledAt(지난 모임 숨김·마감·일정순, #82), 모임 카드 시안 D 1차, 가입 '나중에 하기' 확인 OomuSheet화(#74).
- **11/30**: **사진 기능 Cloudflare 전환 + 1~5차 독립검수 → 고정**. 탈퇴 시 본인 사진 삭제(#63). 관리자 Custom Claim(#6). 하단 글래스 메뉴바(#41). oomu-work-loop/oomu-ui-check 스킬·세션 훅 도입. 삭제 확인 OomuSheet 통일. 홈 가짜 모임 제거.
- **11/28**: 모임 상세 지도 버튼 축소·전체화면 삭제·네이버 버튼 복구(대표 지시).

## 다음 우선 작업
1. **대표님 실측(내일 아침)** — ① **채팅방 새로 만들어 메시지 보내보기**(C9 판정) ② 홈 동네모임 ③ 문자 가입 ④ 지도.
2. **`Flutter Android Build` 워크플로 실패 복구 = 출시 최우선.** 머지 전부터 실패했고 이번 머지 탓이 아니다. **AAB 가 안 나오면 구글플레이에 못 올린다.** `docs/CHECKLIST.md` 의 C 보다 앞선다.
3. **D(대표 과제)를 병렬로 지금 시작** — 개발자 계정 / AAB 서명키 / 위치기반서비스 신고. 심사 대기로 며칠 걸린다.
4. `check_design_tokens.py --compare` 가 전부 `-> 0` 으로 나온다. 하드코딩이 0이 됐다는 뜻이지만 **스크립트가 파일을 못 찾았을 가능성**도 있다. 한 번 확인.
5. 카카오 로그인 버튼 무반응 재확인(네이버는 `nid.naver.com` 도달 확인됨).
