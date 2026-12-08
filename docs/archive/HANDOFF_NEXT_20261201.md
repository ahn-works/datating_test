# 다음 세션 인수인계 (2026-12-01)

> 이전 세션이 길어져 새 세션으로 넘김. **이 문서 → `docs/HANDOFF_20261127.md` 마지막 기록 → 체크리스트** 순서로 읽고 시작한다.

## 0. 바로 할 일: 체크리스트 82번(#76) — 모임 일정 값(scheduledAt)이 화면 날짜 글자와 다름
- 대표 지시(2026-12-01): "82번 일정 값 문제를 먼저 고쳐".
- 증상(DB 실측, 2026-12-01): 봇 모임 `meetups` 문서의 `date` 는 '이번주 토요일 오후 2시' 같은 **상대 날짜 글자**인데
  `scheduledAt` 은 `2026-11-22T10:00:00Z`(일요일 오후 7시, 이미 지난 날짜)처럼 글자와 다르다.
  사용자가 만든 모임은 `lib/screens/oomu_host_screen.dart:652` 에서 `scheduledAt: Timestamp.fromDate(scheduledDateTime)` 로 저장(정상일 가능성 높음, 확인 필요).
- 영향: 홈 '이번 주 우리 동네 모임'에 지난 모임이 섞이거나, 정렬·마감 판단이 틀릴 수 있다.
  시안 D 카드의 날짜 칸은 이 때문에 `scheduledAt` 대신 화면 글자에서 계산 중(`OomuMeetupCard.parseDateLabel`).
- 봇 모임 출처: `lib/services/regional_bot_meetup_service.dart`(상대 날짜 글자 'date'), 2026-11-30 대표 결정으로 봇 모임은 DB에 실제 저장(학동 4, 화장동 3 등). `scripts/seed_*.py`, `scripts/update_firestore_meetups.py` 도 참고.
- 해야 할 것(먼저 조사 → 방향을 대표에게 짧게 보고 후 진행):
  1) DB `meetups` 전체에서 `date` 글자와 `scheduledAt` 이 어긋나는 문서·지난 일정 문서를 센다(봇/사용자 구분).
  2) 홈·발견·상세에서 `scheduledAt`/`date` 를 어디서 어떻게 쓰는지(정렬·필터·마감) 코드로 추적.
  3) 고치는 방향 후보: 봇 모임 `scheduledAt` 을 실제 날짜로 갱신하고 `date` 글자를 `scheduledAt` 에서 만들기 / 지난 모임 숨김. DB 스키마(필드명)는 바꾸지 않는다.
  4) 4칸(화면·데이터·백엔드·디자인) 실측 → 체크리스트 82행 L~O·Q 기입.

## 1. 대기 중인 결정(대표)
- **main 반영 승인**: main(웹 자동배포)은 11/28 `0629b7a`. 작업 브랜치 `ccr-9c2eeed1-zvm9vo` 를 합치면 사진 기능·지도·글래스 메뉴바·홈 실제 모임·삭제 시트·관리자 판정·모임 카드 시안 D 가 같이 나간다. 대표가 승인하기 전에는 main 에 올리지 않는다.
- **81번(홈 모임 카드 시안 D, `d13e0b6`)**: 개발 실측만 됨(390/360·글자 1.5배). 독립 검수 전. 82번 뒤에 검수 여부를 대표에게 확인.

## 2. 이번까지 끝난 것
- 사진 업로드·표시·삭제(Cloudflare) 기능 **고정**(`1a93405`, `docs/FEATURE_FREEZE.md`, `scripts/feature_freeze.json`). 고정 파일을 바꾸려면 대표 승인 + 커밋 메시지 `[freeze-unlock: 사진 업로드·표시·삭제(Cloudflare)]`.
- 검사보고서: `docs/reports/검사보고서_20261130_사진업로드*.md`(1~5차).
- 탈퇴 시 본인 사진 삭제: Worker `POST /api/r2/delete-mine` + `AuthService.deleteAccount` 맨 앞 호출.
- 가입 '나중에 하기' 확인 → OomuSheet.confirm(`confirmColor` 선택값 추가).
- 홈 모임 카드 시안 D(`lib/ui/oomu_meetup_card.dart`).
- `flutter test` 기준 **137개 통과**.

## 3. 작업 규칙(대표 지시 요약)
- 작업 순서: `.claude/skills/oomu-work-loop/SKILL.md`. 지시한 것만 고치고, 다른 문제는 체크리스트에 행 추가.
- 체크리스트(진행률): https://claude.ai/artifact/EkYvu6XJfosgGwZgkggGam — Claude Docs 커넥터, 시트 노드 id `46d6177e-97f9`, 시트 이름 `체크리스트`, 현재 revision 30, 진행률 B1. 행 = 번호(#) + 6. L 화면 · M 데이터 · N 백엔드 · O 디자인(통과/실패/미검증/해당없음) · Q 근거. E·G 는 독립 검수 몫. 새 행은 A~K 를 기존 행과 같은 형식(F·K 수식 포함)으로.
- 검수는 **앱 화면에서**(코드·테스트만으로 '완료' 금지). 디자인은 360·390px + 글자 1.5배까지.
- UI 수정 시 기존 onTap/Stream/props/상태변수/import 삭제 금지. 기본 AlertDialog 대신 `OomuSheet`.
- 과장 금지("완벽" 등), 통과 근거가 아닌 화면을 통과 캡처로 보내지 않기(2026-12-01 대표 지적).
- 테스트 계정 test11@＊＊＊(대표 보유)(관리자, 여수시 학동). 비밀번호는 저장소·메모에 쓰지 않는다. 일반 계정이 필요하면 Auth REST signUp 으로 만들어 시험 후 앱 탈퇴로 삭제(대표 허락).
- Flutter: `/home/user/sdk/flutter/bin/flutter` (analyze/test 뒤 `git checkout pubspec.lock`).
- 앱 실측 방법: `flutter build web --release --base-href /datating_test/` → Playwright 로 `https://ahn-works.github.io/datating_test/` 요청을 로컬 빌드로 route(네이버 지도 키 때문), serviceWorkers block. 글자 1.5배는 페이지 로드 전 `document.documentElement.style.fontSize='24px'`.
- Firestore 조회: Auth REST signInWithPassword(웹 키는 `lib/main.dart` 의 AIza…)로 ID 토큰 → Firestore REST.
- Cloudflare API 토큰은 클라우드 환경 Network secret(api.cloudflare.com). Worker 배포는 API PUT + `keep_bindings:["secret_text"]`.
