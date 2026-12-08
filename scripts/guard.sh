#!/usr/bin/env bash
# 보호구역 변경 검사 (CI + 로컬). 범위 안 커밋 메시지에 [approved: 이유] 가 없으면 실패한다.
# 사용: scripts/guard.sh [BASE] [HEAD]   (BASE 가 비었거나 0000… 이면 origin/main 과의 merge-base)
# 훅(guard-edit.sh)은 Edit/Write 도구만 막는다. sed·python 같은 Bash 수정은 이 검사가 막는다.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
BASE="${1:-}"; HEAD_REF="${2:-HEAD}"
if [ -z "$BASE" ] || [ -z "${BASE//0/}" ]; then
  BASE="$(git merge-base origin/main "$HEAD_REF" 2>/dev/null || echo "${HEAD_REF}~1")"
fi
git rev-parse --verify -q "${BASE}^{commit}" >/dev/null || BASE="${HEAD_REF}~1"
PROTECTED='^(lib/services/|firestore\.rules$|scripts/firestore\.rules$|storage\.rules$|functions/|workers/)'
RANGE="$(git rev-parse --short "$BASE")..$(git rev-parse --short "$HEAD_REF")"
changed="$(git diff --name-only "$BASE" "$HEAD_REF" | grep -E "$PROTECTED" || true)"
if [ -z "$changed" ]; then echo "[guard] 보호구역 변경 없음 ($RANGE)"; exit 0; fi
if git log --format=%B "$BASE..$HEAD_REF" | grep -qE '\[approved:[^]]+\]'; then
  echo "[guard] 보호구역 변경 있음, 승인 표시 확인됨 ($RANGE)"; echo "$changed" | sed 's/^/  - /'; exit 0
fi
echo "[guard] 실패: 보호구역을 바꿨는데 승인 표시가 없다 ($RANGE)"; echo "$changed" | sed 's/^/  - /'
echo "대표님 승인을 받은 변경이면 커밋 메시지에 [approved: 이유] 를 넣는다. 아니면 되돌린다."
exit 1
