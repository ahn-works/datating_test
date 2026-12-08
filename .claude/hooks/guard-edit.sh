#!/bin/bash
# OOMU 수정 가드 (PreToolUse)
# 지침에 "하지 마라"고 글로 쓰는 대신 여기서 막는다. 글은 잊히지만 이건 안 잊힌다.
# 막는 것:
#   1) 백엔드 보호구역(lib/services/) 수정
#   2) 고정(FREEZE)된 파일 수정
#   3) import / onTap / Stream 을 삭제하는 Edit
#   4) 장식 이모지를 새로 넣는 Edit
# 통과시키려면 커밋 메시지가 아니라 대표님 지시가 필요하다 → 사람이 설정에서 끈다.

set -uo pipefail

INPUT=$(cat)

# jq 가 없으면 막지 않는다(오탐으로 작업을 멈추는 게 더 나쁨)
command -v jq >/dev/null 2>&1 || exit 0

TOOL=$(printf '%s' "$INPUT" | jq -r '.tool_name // empty')
case "$TOOL" in
  Edit|Write|NotebookEdit) ;;
  *) exit 0 ;;
esac

FILE=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty')
[ -n "$FILE" ] || exit 0

deny() {
  printf '%s\n' "$1" >&2
  exit 2   # exit 2 = 도구 호출 차단, stderr 가 모델에게 전달됨
}

# ---- 1) 백엔드 보호구역 ----
case "$FILE" in
  */lib/services/*)
    deny "차단: lib/services/ 는 백엔드 보호구역입니다. 읽기만 하세요.
프론트엔드를 기존 백엔드에 맞추고, 꼭 고쳐야 하면 코드를 건드리지 말고 이 형식으로 보고하세요:
[백엔드 수정 필요] 파일:줄 / 현재 동작 / 문제 / 제안(프론트로 못 피하는 이유)"
    ;;
esac

# ---- 2) 고정된 기능 ----
FREEZE=".claude/../scripts/feature_freeze.json"
if [ -f "scripts/feature_freeze.json" ]; then
  REL="${FILE#"$PWD"/}"
  if jq -e --arg f "$REL" '[.. | strings] | index($f)' scripts/feature_freeze.json >/dev/null 2>&1; then
    deny "차단: $REL 는 고정(FEATURE_FREEZE)된 기능입니다.
A~Z 검사를 통과해 잠긴 파일이라 손대면 Branch CI 가 실패합니다.
해제는 대표님 승인 + 커밋 메시지에 [freeze-unlock: 기능 이름] 이 필요합니다."
  fi
fi

# Edit 가 아니면 여기까지만 검사
[ "$TOOL" = "Edit" ] || exit 0

OLD=$(printf '%s' "$INPUT" | jq -r '.tool_input.old_string // empty')
NEW=$(printf '%s' "$INPUT" | jq -r '.tool_input.new_string // empty')

# grep -c 는 0건일 때 "0" 을 찍고 종료코드 1 을 낸다. || echo 0 을 붙이면 "0\n0" 이 되어 비교가 깨진다.
count() { printf '%s' "$1" | grep -c "$2" 2>/dev/null | head -1; }

# ---- 3) import / onTap / Stream 삭제 ----
for KEY in "^import " "onTap" "StreamBuilder\|\.snapshots()\|StreamSubscription"; do
  BEFORE=$(count "$OLD" "$KEY")
  AFTER=$(count "$NEW" "$KEY")
  if [ "$AFTER" -lt "$BEFORE" ]; then
    deny "차단: 이 수정이 기존 코드를 지웁니다 ($KEY : $BEFORE → $AFTER).
대표님 지시입니다 — UI 수정 시 기존 onTap / Stream / props / 상태변수 / import 를 한 줄도 지우지 않습니다.
지우지 말고 그대로 둔 채 필요한 것만 바꾸세요."
  fi
done

# ---- 4) 장식 이모지 추가 ----
EMOJI='✨🔥🚀💡🎉👍🙏💪🌟⭐🎯🔗📌📣🥳😊😍🤩'
ecount() { EMOJI="$EMOJI" TXT="$1" python3 -c 'import os; e=os.environ["EMOJI"]; print(sum(c in e for c in os.environ["TXT"]))' 2>/dev/null || echo 0; }
ADDED=$(ecount "$NEW")
HAD=$(ecount "$OLD")
if [ "$ADDED" -gt "$HAD" ]; then
  deny "차단: 장식 이모지를 추가하려 합니다.
OOMU 디자인 규칙 1 — 의미 없는 이모지·장식 아이콘은 전부 삭제합니다.
아이콘은 탭바·뒤로가기·전송·하트 정도만 남깁니다."
fi

exit 0
