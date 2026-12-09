# OOMU — Claude 가 아닌 에이전트용 지침 (AGENTS.md)
> **공통 규칙의 원본은 [`CLAUDE.md`](CLAUDE.md), 상태의 원본은 GitHub Issues [#1](https://github.com/ahn-works/datating_test/issues/1).** 충돌하면 그쪽이 이긴다. 이 파일만 읽어도 시작할 수 있게 핵심만 적는다.

1. **상태·작업 단위**: 열림/닫힘이 상태의 기준(Issues #1). **이슈 1개 = 작업 1개, 동시에 구현하는 이슈는 1건.**
   지시한 것만 고치고, 하다가 본 다른 문제는 새 이슈로 올린다. 같은 원인의 수정이 2번 실패하면 증거를 남기고 원인부터 다시 분석.
2. **위치는 파일·함수·기준 SHA** 로 적는다(줄 번호만 쓰면 밀린다). 찾기: `scripts/locate.sh <이름>`.
3. **보호구역은 읽기만**: `lib/services/`·인증·R2·DB 스키마·규칙(`firestore.rules`·`storage.rules`)·`functions/`·`workers/`.
   꼭 바꿔야 하면 대표님 승인 뒤 커밋 메시지에 `[approved: 이유]`(없으면 `scripts/guard.sh`·CI 가 실패).
   고정(FREEZE) 기능 파일은 `[freeze-unlock: 기능 이름]`(→ `docs/FEATURE_FREEZE.md`).
4. **기존 `onTap`·Stream·props·상태변수·import 를 지우지 않는다.** 기본 `AlertDialog` 대신 `OomuSheet`, 값은 토큰(`lib/ui/oomu_tokens.dart`)만 쓴다.
5. **완료 = 프론트·백엔드 둘 다 동작**: 화면에 보인다 + 값이 맞다 + 서버·DB 저장 + 새로고침 후 유지.
   못 본 것은 `UNVERIFIED(무엇을)`. PASS 에는 **검증한 커밋 SHA** 를 붙이고, 그 뒤 코드가 바뀌면 무효. 코드·테스트만 보고 PASS 금지.
   4칸(화면·데이터·백엔드·디자인) 판정 기준과 탭 순서 검수 단위: `docs/OOMU_풀스택_검사기준.md`. **코드만으로는 PASS 를 못 준다.**
6. **올리기 전 `scripts/check.sh`**(analyze·test·디자인 토큰·보호구역, 끝에 검증 SHA 출력).
   main 에 올리면 [Actions](https://github.com/ahn-works/datating_test/actions) 초록을 확인(`gh api repos/ahn-works/datating_test/commits/<sha>/check-runs`).
   빨간 X 면 이슈에 원인을 적고 닫지 않는다. `github.io` = main 자동배포.
7. **복구 요약**: 이슈의 `<!-- OOMU-RECOVERY -->` 댓글 **1개를 계속 수정**한다(새 댓글을 쌓지 않는다).
   **압축·재개 뒤 첫 일**: ① `git status`·브랜치·HEAD 확인 → ② 그 댓글 읽기 → ③ 둘이 어긋나면 수정하지 말고 보고.
8. **비밀값·개인정보는 채팅·이슈·레포 어디에도 쓰지 않는다(저장소는 공개).**
   과장 금지("완벽"·"무결점" 금지, 실측만, 추측은 추측이라고). 확인되지 않은 슬래시 명령어는 추천하지 않는다.

## 다른 규칙이 있는 곳 (여기에 수치를 복사하지 않는다)
- 색·글자·간격·모서리·레이아웃 안정성·외톨이 줄바꿈: [`docs/OOMU_DESIGN_SYSTEM.md`](docs/OOMU_DESIGN_SYSTEM.md) · 검수 스킬 `.claude/skills/oomu-design-20`·`oomu-ui-check`
- 세션 무결성(계정 전환 시 잔류 상태·늦게 온 응답 차단)·동네/사진 맥락 일치: 검사기준 7-1 의 옛 #5·#10 (현재 행 위치는 그 표)
- 기능 고정(4칸 100% 통과 시 잠금): 검사기준 5장 · 보안: [`SECURITY.md`](SECURITY.md) · 검수 실제 결과(탭 순서): [`docs/OOMU_탭별_검수표.md`](docs/OOMU_탭별_검수표.md) · 자동화 매뉴얼(보조): [`docs/QA_AUDIT_GUIDELINES.md`](docs/QA_AUDIT_GUIDELINES.md)
- 재작업 금지·환경 한계: [`docs/STATUS.md`](docs/STATUS.md) · 항목별 근거: [`docs/CHECKLIST.md`](docs/CHECKLIST.md) · 옛 지침 전문(참고용): `docs/archive/AGENTS_구버전_20261208.md`

## 주요 코드 경로 (레포 루트 기준. `lib/features/...` 같은 옛 경로는 없다)
- 진입·인증: `lib/main.dart` · `lib/screens/login_screen.dart` · `lib/screens/profile_setup_screen.dart`
- 서비스(보호구역): `lib/services/{auth,solapi_sms,naver_map,r2_storage}_service.dart`
- 홈·모임: `lib/screens/oomu_home_screen.dart` · `oomu_detail_screen.dart` · `oomu_host_screen.dart` · 커뮤니티 `community_post_{detail,create}_screen.dart`
- 채팅·마이: `lib/screens/chat_screen.dart` · `oomu_chat_room_screen.dart` · `my_page_screen.dart` · `user_profile_screen.dart`
- 공통: `lib/utils/{global_data,oomu_ui_helpers}.dart` · 디자인 부품·토큰 `lib/ui/`
