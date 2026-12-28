#!/usr/bin/env bash
# 한 줄 검사: analyze → test → 디자인 토큰 → 보호구역. 마지막에 "검증한 SHA" 를 출력한다.
# 사용: scripts/check.sh [--fast]   (--fast: test 생략. 배포 전에는 반드시 전체)
# 이 결과의 PASS 는 아래 SHA 와 작업트리 상태에만 유효하다. 이후 코드가 바뀌면 다시 돌린다.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
FLUTTER="${FLUTTER:-$(command -v flutter || echo /home/user/sdk/flutter/bin/flutter)}"
FAST=0; [ "${1:-}" = "--fast" ] && FAST=1
fails=()
run() { local name="$1"; shift; echo "== $name"; if "$@"; then echo "   -> PASS"; else echo "   -> FAIL"; fails+=("$name"); fi; }

analyze() { out="$("$FLUTTER" analyze --no-fatal-infos --no-fatal-warnings 2>&1)"; e=$(grep -c "error •" <<<"$out"); w=$(grep -c "warning •" <<<"$out"); i=$(grep -c "info •" <<<"$out"); echo "   error $e / warning $w / info $i"; [ "$e" -eq 0 ]; }
run "analyze (에러 0)" analyze
if [ "$FAST" -eq 0 ]; then run "flutter test" "$FLUTTER" test; else echo "== flutter test (--fast 로 생략)"; fi
run "관심사 순위" python3 scripts/test_trend_top10.py
run "디자인 토큰" python3 scripts/check_design_tokens.py --compare
run "보호구역 가드" bash scripts/guard.sh
git checkout -q pubspec.lock 2>/dev/null || true

dirty="$(git status --short | wc -l | tr -d ' ')"
echo "-----"
echo "검증 SHA: $(git rev-parse --short HEAD) / 브랜치: $(git branch --show-current) / 수정 중 파일: ${dirty}개"
[ "$dirty" -gt 0 ] && echo "※ 작업트리에 커밋 안 된 수정이 있다. PASS 는 이 수정 포함 상태에만 유효하다."
if [ "${#fails[@]}" -eq 0 ]; then echo "결과: 전부 PASS"; exit 0; fi
echo "결과: FAIL — ${fails[*]}"; exit 1
