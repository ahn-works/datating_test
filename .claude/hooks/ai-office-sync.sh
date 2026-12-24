#!/usr/bin/env bash
# AI 오피스에 지금 상태를 올린다. 훅이 작업을 막으면 안 되므로 항상 백그라운드로 돌리고 종료 코드 0 으로 끝낸다.
#   ai-office-sync.sh working   — 대표님 지시를 받았을 때(UserPromptSubmit): 클로드 팀장 = 작업 중
#   ai-office-sync.sh tick      — 일하는 도중(PostToolUse): 60초에 한 번 '작업 중' + OOMU 현황을 다시 올려 보드가 멈추지 않게 한다
#   ai-office-sync.sh idle      — 답변을 마쳤을 때(Stop): 대기 중 + OOMU 현황(이슈·검수표·커밋·빌드) 올리기(60초에 한 번)
# 비밀값은 쓰지 않는다. 클라우드 세션의 네트워크 시크릿이 AI 오피스 주소로 가는 요청에 키를 붙여 준다(키가 없으면 AI 오피스가 거절할 뿐).
MODE="${1:-}"
ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}"
SCRIPT="$ROOT/scripts/ai_office_sync.py"
[ -f "$SCRIPT" ] && command -v python3 >/dev/null 2>&1 || exit 0
case "$MODE" in
  working) ( timeout 20 python3 "$SCRIPT" status working >/dev/null 2>&1 & ) ;;
  tick)
    # 도구를 쓸 때마다 불리므로 가장 싼 검사(스탬프 파일)만 앞에 둔다. 60초가 안 지났으면 아무것도 안 한다.
    STAMP="${TMPDIR:-/tmp}/ai-office-tick.stamp"
    NOW=$(date +%s)
    LAST=$(cat "$STAMP" 2>/dev/null || echo 0)
    if [ $((NOW - LAST)) -ge 60 ]; then
      echo "$NOW" > "$STAMP"
      (
        timeout 20 python3 "$SCRIPT" status working >/dev/null 2>&1
        timeout 40 python3 "$SCRIPT" snapshot >/dev/null 2>&1
      ) &
    fi
    ;;
  idle)
    (
      timeout 20 python3 "$SCRIPT" status idle >/dev/null 2>&1
      STAMP="${TMPDIR:-/tmp}/ai-office-snapshot.stamp"
      NOW=$(date +%s)
      LAST=$(cat "$STAMP" 2>/dev/null || echo 0)
      if [ $((NOW - LAST)) -ge 60 ]; then
        echo "$NOW" > "$STAMP"
        timeout 40 python3 "$SCRIPT" snapshot >/dev/null 2>&1
      fi
    ) &
    ;;
esac
exit 0
