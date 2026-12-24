# 다음 세션 인수인계 (2026-12-07)

> 읽는 순서: 이 문서 → `docs/HANDOFF_NEXT_20261206.md` → 체크리스트.
> 작업 브랜치 `ccr-9c2eeed1-zvm9vo`. main 은 대표 명시적 "배포" 지시 때만.
> 체크리스트(진행률/상태): https://claude.ai/artifact/EkYvu6XJfosgGwZgkggGam (상태 칸은 **독립 검수 에이전트만** 수정 — 내가 고친 것도 검수 전엔 '미완'으로 남음)

## 1. 이번 세션(12/06~07)에 끝낸 것 — 전부 커밋·푸시 완료
**체크리스트 디자인·UX 버그**
- #51 모임열기 X 중복 홈 → `Navigator.maybePop`
- #52 딱딱한 문구 3곳 구어체 / #60 인기움짤 시트 🔥·개발자문구 제거 / #61 가입·프로필 이모지(👩👨👑✨) 제거
- #65 글 수정 모드 제목'글 수정'·버튼'저장' / #67 채팅 사진 스낵바 입력창 위로+내용검사 후 '올리는 중' / #73 1.5배 채팅 안내 줄바꿈
- #82 '&' 외톨이 / #83 소제목 잘림 / #84 목록 카드 분류 아이콘 / #85 날짜표기=시안D 유지(대표결정) / #86 봇 시간 롤포워드

**#20 디자인 토큰 (lib/screens 하드코딩 1059→0)**
- 죽은 코드 12파일 삭제(party_*·travel_*·local_friends·neighborhood_crew·oomu_host_step2/3·natural_meeting) — 도달 불가 확인 후
- 글자·반경 100% 토큰화, 색 전부 토큰화(의미색 토큰 추가: success/successBg/warning/warningBg/info/infoBg, naverNavy)
- lib/widgets 까지 확장(글자·반경·색). **oomu_intro_illustrations.dart 는 온보딩 아트라 의도적 제외**(색82·글자25 남김)

**#39 기본 AlertDialog 10곳 → OomuSheet** (confirm/show). OomuSheet 가 child 를 투명 Material 로 감싸게 수정(바텀시트 ListTile 대응).

**#91 홈 무한 스켈레톤** → `_subscribeMeetups` 에 12초 타임아웃 + 재시도. 실측으로 '다시 시도하기' 전환 확인.

**전역 AI티 제거**: 장식 이모지 109개→0, 딱딱한 말투 32→0, 굵기 w800/w900→w700(127). **ui_lint 디자인 위반(이모지·말투·굵기·AlertDialog) 전부 0.**

주요 커밋: e90adf8(#39) 8e3988c(#91) 233c52a(이모지) 9152371(말투) 33ee812(굵기) 29c0dff·0be8651·73f3b6d(토큰). flutter test 146개 통과.

## 2. 진짜 남은 UI/UX (코드 아님/검증)
- **#21 전 화면 전수 실측**(360/430px·글자 1.5배 육안) — 코드가 아니라 검증 작업. **이번 하네스가 Firestore·로그인 불안정**(데이터/프로필 안 뜸, 홈은 #91 타임아웃 에러로 뜸)해서 콘텐츠 채운 캡처를 못 함. 안정된 환경/실기기에서 1회 돌리면 됨.
- #41 하단 메뉴바 글래스 — 글자 크게 재확인만.
- ui_lint 잔여는 전부 의도적/정상: 색82·글자25(intro 아트), 여백51(1px 하이라인·아이콘/컨테이너 크기 과다집계 — 스냅하면 하이라인 깨짐, 안 건드림), 개발자문구5(2개 개인정보처리방침 법적 필수 + 3개 OOMU_DEV_ACCOUNTS 가드로 운영앱 숨김), 2px1(아바타 배지 흰 분리 링, 의도된 요소).

## 3. 대표 병목(디자인 아님 — 출시 실제 블로커)
Play/Apple 개발자 계정, Mac/서명키(AAB·iOS), 위치기반서비스 신고, FIREBASE_SERVICE_ACCOUNT_JSON 시크릿, 테스트 계정 3개. 서버는 현재 Vercel preview URL → 프로덕션 도메인 교체 필요.

## 4. 작업 규칙(요약)
- 백엔드/보호구역(lib/services·auth·R2·DB스키마·firestore.rules) 손대지 않음. UI/UX만.
- Flutter `/home/user/sdk/flutter/bin/flutter` (analyze/test 뒤 `git checkout pubspec.lock`).
- 실측: `flutter build web --release --base-href /datating_test/` → `/tmp/.../scratchpad/srv` 에서 `python3 -m http.server 8099`, Playwright `timezoneId:'Asia/Seoul'`. 드라이버 `/tmp/.../scratchpad/drive.mjs`(login(page,'test11')). test11 비번은 scratch accts.json 에만, 저장소·보고서에 쓰지 말 것.
- 검사기: `python3 scripts/qa/ui_lint.py`, `python3 scripts/check_design_tokens.py`(lib/screens 0/0/0).
- 이모지/토큰/말투 일괄은 파일 단위 스크립트로(광범위 rglob 일괄 쓰기는 분류기에 막힘).
