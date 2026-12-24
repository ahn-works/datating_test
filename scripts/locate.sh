#!/usr/bin/env bash
# 작업 위치 찾기(읽기 전용). 이슈에 적을 "파일 · 함수/클래스 · 줄" 후보를 좁힌다.
# 사용: scripts/locate.sh <이름> [lib|test|all]   예) scripts/locate.sh oomuBack lib
# 전체를 훑지 않고 이름이 나오는 곳만 보여 준다. 줄 번호는 참고용이니 이슈에는 함수/클래스와 기준 SHA 를 함께 적는다.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
NAME="${1:?사용법: scripts/locate.sh <이름> [lib|test|all]}"
SCOPE="${2:-lib}"
case "$SCOPE" in lib) PATHS=(lib);; test) PATHS=(test);; all) PATHS=(lib test scripts .github);; *) echo "scope: lib|test|all"; exit 2;; esac
echo "기준 SHA: $(git rev-parse --short HEAD) / 브랜치: $(git branch --show-current)"
echo "--- '$NAME' 이(가) 나오는 파일 (건수) ---"
git grep -c -- "$NAME" -- "${PATHS[@]}" | sort -t: -k2 -nr | head -15 || echo "(없음)"
echo "--- 정의로 보이는 줄 (class/함수/변수 선언) ---"
git grep -nE "(class|enum|mixin|extension|typedef)[[:space:]]+${NAME}\b|(Future|void|Widget|bool|String|int|double|List|Map|Stream)[<>?A-Za-z, ]*[[:space:]]+${NAME}[[:space:]]*\(" -- "${PATHS[@]}" | head -10 || echo "(정의 후보 없음)"
echo "--- 보호구역(읽기만) 포함 여부 ---"
git grep -l -- "$NAME" -- lib/services 2>/dev/null | sed 's/^/⚠ 보호구역: /' || true
