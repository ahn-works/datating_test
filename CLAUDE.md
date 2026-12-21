# OOMU — 모든 채팅이 매번 읽는 파일
> 50줄 이하로 유지한다. 상세 규칙은 `.claude/skills/` 와 `docs/` 에 둔다.

## 1. 먼저 열 곳
| 무엇 | 어디 |
|---|---|
| **할 일·상태** (열림/닫힘이 기준) | **GitHub Issues [#1 주 작업개요](https://github.com/ahn-works/datating_test/issues/1)** |
| 항목별 근거·위치 | [`docs/CHECKLIST.md`](docs/CHECKLIST.md) · 재작업 금지·환경 한계 [`docs/STATUS.md`](docs/STATUS.md) |
| 검수 기준(탭 순서·4칸·고정) · 검수 결과표 | [`docs/OOMU_풀스택_검사기준.md`](docs/OOMU_풀스택_검사기준.md) · [`docs/OOMU_탭별_검수표.md`](docs/OOMU_탭별_검수표.md) · [`docs/FEATURE_FREEZE.md`](docs/FEATURE_FREEZE.md) |
슬랙 `#oomu-전체`(`C0CHA6UGMPG`)는 **읽기 전용**(최근 글 몇 개만, 글 올리기 금지). **봇(피클·안티) 검수 요청은 `#1209-피클과클로드`(`C0CQN7L6ZLK`)에 새 글로**, 올리기 전 대표님께 채널·초안 카드 확인. 평가판 12/11 종료(#11). 레포와 충돌하면 더 최신 쪽, 어느 쪽인지 밝힌다.

## 2. 일하는 방식
- **이슈 1개 = 세션 1개, 동시에 구현하는 이슈는 1건.** 같은 원인의 수정이 2번 실패하면 증거를 남기고 원인부터 다시 분석.
- 위치는 **파일·함수·기준 SHA** 로 적는다(줄 번호만 쓰면 밀린다). 찾기: `scripts/locate.sh <이름>`.
- **작업 품질은 7년차 앱 개발자 기준**(`oomu-work-loop` §6): 원인을 증거로 확인한 뒤 고치고(짐작으로 고치지 않는다), 같은 패턴을 전부 찾고, 버그마다 회귀 테스트, 상태 3종(로딩·빈·오류), 빈 `catch` 금지, 올리기 전 내 diff 셀프 리뷰.
- 스킬: `oomu-work-loop`(순서) · `design-spec`(시안) · `design-20`·`ui-check`(검수) · `feature-match`(연결) · `code-health`(정리)
- 에이전트 3개만, 늘리지 않는다: `oomu-tester`(실측) · `oomu-auditor`(검수, 작업자와 별개) · `oomu-recorder`(기록·복구 요약·위치).
- **검수·캡처·전체 코드 읽기는 메인 대화에서 하지 않는다**(서브에이전트가 판정만 돌려준다).
- **디자인을 바꾸는 작업은 코드 전에 시안을 먼저 대표님께 보여주고(2~3안·잃는 것), 고른 뒤에만 코드로 옮긴다**(고른 안 없이 화면 코드 수정·main 반영 금지). 시안은 대화에 바로 보이는 형태(Artifact 또는 이미지)로.
- **작업 순서(대표님 12/19)**: **1차** = 주 Claude·내부 에이전트가 수정본을 테스트 계정으로 검수(Actions 전부 초록, 로그인·실시간이라 못 본 화면은 `UNVERIFIED`) → 통과하면 요약+전후 캡처로 승인받아 main 반영·배포 / **2차** = 배포본을 에이전트(oomu-auditor, 뮤즈·피클·안티)가 검수, 실패하면 통과할 때까지 수정 / **3차** = 통과한 것만 대표님 폰 확인. 하위 에이전트는 main push·PR·DB 쓰기·보호구역·비밀값을 하지 않고 "주 Claude 에게 요청"으로 돌려보낸다. 내가 만든 이슈(신고 아님)는 대표님 폰 테스트 전에 main 반영·닫기 금지.
- 백엔드 보호구역(`lib/services/`·인증·R2·DB 스키마·규칙·functions·workers)은 읽기만, 바꾸려면 커밋 메시지에 `[approved: 이유]`. 기존 `onTap`·Stream·props·상태변수·import 를 지우지 않는다. (훅 + CI 가 막는다)

## 3. 대표님이 반복해서 말한 것
- 사진은 R2 에 올리고 **URL 만** 저장(기능 고정). 가짜 데이터는 지우는 게 아니라 **실데이터 연결**, 샘플은 스토어 제출 직전에 지운다.
- **급한 것부터.** 테스트 계정은 이미 받았다(다시 묻지 않음, Firebase 로그인 시키지 않음). 서버 Vercel · 문자 Solapi→알림톡 · 지도 네이버만 · DB·인증 Firebase Spark.
- **테스트 데이터**: 테스트 계정으로 시험하며 만든 데이터는 "테스트"로 표시하고 에이전트가 지우지 않는다(대표님이 나중에 한꺼번에 삭제). 실사용자 데이터·기존 데이터 수정·보호구역은 별도 승인.
- **승인 알림은 그 카드만 읽고 판단할 수 있게 쓴다**(대표님은 코드를 못 본다): ① 무엇을 ② 어디에(브랜치·화면·이슈) ③ 왜 ④ 바뀌는 것 / 안 건드리는 것(main·보호구역) ⑤ 되돌릴 수 있는지, 한 카드에 결정 하나. "승인할까요?"만 묻지 않는다. 지침을 올리는 일도 이 형식으로 묻는다.
- 같은 질문을 되풀이하지 않는다. 비밀값·개인정보는 채팅·이슈·레포 어디에도 쓰지 않는다(저장소는 공개).
- **AI 오피스 키**: 값은 `ahn-works/ai-office` 환경 `AI_OFFICE_KEY` 의 `X_API_SECRET` 에만 있다. 묻지·쓰지·복사하지 않는다. 상태·활동은 Actions `office-post`(`gh workflow run office-post.yml -R ahn-works/ai-office …`) 또는 Claude 세션의 자동 훅으로 올린다. 자세히: [`docs/AI_OFFICE_운영안.md`](docs/AI_OFFICE_운영안.md) §8-3.

## 4. "완료"와 보고
- 체크는 **프론트와 백엔드가 둘 다 동작**할 때만: 화면에 보인다 + 값이 맞다 + 서버·DB 저장 + 새로고침 후 유지. 못 본 건 `UNVERIFIED(무엇을)`. PASS 에는 **검증한 SHA** 를 붙인다.
- 과장 금지("완벽"·"괜찮아 보입니다" 금지). 실측만 쓰고, 추측은 추측이라고 쓴다. 코드·테스트만 보고 PASS 금지. 쉬운 말로 보고.

## 5. 배포 = 고친 게 main 에 가야 한다
- 새 세션은 **main 을 클론**한다. `github.io` = main 자동배포(병합 = 배포). **main 은 보호 중**(PR + `build` 체크). main 반영은 **주 Claude 만** 하고, 올리기 전 쉬운 말 한 장 요약 + 에이전트 검수 결과 + 수정 전/후 캡처를 붙여 대표님 승인을 받는다.
- main 에 올릴 때마다 **[Actions](https://github.com/ahn-works/datating_test/actions) 초록 확인**(`gh api repos/ahn-works/datating_test/commits/<sha>/check-runs`). 빨간 X 면 이슈에 원인, 닫지 않는다.
- Android 초록은 서명키 Secret 이 없으면 **debug APK 뿐**이다(#2). 이슈는 대표님이 폰에서 확인한 뒤 닫는다. 작업 브랜치 `ccr-9c2eeed1-zvm9vo` 는 지우지 않는다.

## 6. 환경
- Flutter `/home/user/sdk/flutter/bin/flutter` — analyze·test·build 후 `git checkout pubspec.lock`. 컨테이너는 Firestore 실시간(`snapshots`)이 안 된다(앱 버그 아님, 또 조사 안 함).

## Compact Instructions (압축할 때 반드시 보존)
현재 이슈 번호·PR · 브랜치·기준 SHA·HEAD · 인수조건 AC 별 상태 · 대표님 승인과 보호구역 여부 · 마지막으로 끝낸 일과 **다음에 할 일 하나** · 실패한 접근과 횟수 · 검증 증거와 미검증 항목.
**압축·재개 뒤 첫 일**: ① `git status`·브랜치·HEAD 확인 ② 해당 이슈의 `<!-- OOMU-RECOVERY -->` 댓글 읽기 ③ 둘이 어긋나면 **수정하지 말고 보고**. 요약에 없는 사실을 지어내지 않는다.
