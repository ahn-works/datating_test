---
name: oomu-ui-check
description: OOMU 화면을 고친 뒤(또는 검수할 때) 기존 디자인과 안 어울리는 코드를 자동으로 찾아 체크리스트에 올린다. 기본 AlertDialog, 이모지, 딱딱한 말투, 토큰 밖 색·글자 크기·굵기, 규칙 밖 여백, 2px 테두리, 사용자 화면의 개발자용 문구를 센다. UI 수정 작업이 끝날 때마다 사용.
---

# OOMU UI 어울림 검사

## 언제
- `lib/screens`, `lib/widgets`, `lib/ui` 의 화면 코드를 고친 뒤, 커밋 전에 한 번.
- 대표가 "검수", "UI 확인", "어울리는지 봐줘"라고 할 때.

## 순서
1. 고친 파일만 자세히 본다:
   `python3 scripts/qa/ui_lint.py --files <고친 dart 파일들>`
   - 이번에 내가 넣은 줄에서 나온 위반은 그 자리에서 고친다(규칙: AGENTS.md 1장, OomuTokens, OomuSheet.confirm).
   - 원래 있던 위반은 고치지 말고 3번으로 넘긴다(하던 일을 끝내는 게 먼저).
2. 기준선보다 늘었는지 본다:
   `python3 scripts/qa/ui_lint.py --diff`
   - 늘어났으면(종료 코드 1) 내 수정이 새 위반을 만든 것이다. 고치고 다시 돌린다.
3. 원래 있던 위반 중 사용자 눈에 보이는 화면의 것만 대표 체크리스트에 행으로 추가한다.
   - 체크리스트: https://claude.ai/artifact/EkYvu6XJfosgGwZgkggGam (Claude Docs 커넥터, `guide topic.sheets` 먼저)
   - 상태 칸(E)은 '미완', 근거 칸(G)에 `파일:줄` 과 규칙 이름, 화면 캡처로 본 것이 있으면 함께.
   - 앱에서 열리지 않는 화면(파티·여행 등, `docs/OOMU_기능목록_AtoZ.md` 부록)은 올리지 않는다.
4. 위반을 줄였으면 기준선을 새로 저장한다: `python3 scripts/qa/ui_lint.py --save-baseline` (커밋에 포함)

## 주의
- 이 검사는 코드 모양만 본다. 글자 겹침·줄바꿈·여백 느낌은 앱 화면 캡처(test11)로 따로 본다.
- 화면 수정 시 기존 onTap/Stream/props/상태변수/import 는 지우지 않는다.
- 숫자를 줄이려고 화면 동작을 바꾸지 않는다.
