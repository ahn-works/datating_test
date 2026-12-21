#!/bin/bash
# OOMU 세션 시작 훅: (1) Flutter SDK 가 없으면 설치 (2) 처음 목표·작업 규칙·최근 작업을 먼저 보여 준다.
set -euo pipefail

cd "${CLAUDE_PROJECT_DIR:-.}"
IS_REMOTE="${CLAUDE_CODE_REMOTE:-}"   # Flutter 설치는 클라우드만. 브리핑·상태는 PC 세션에도 보여 준다.

if [ "$IS_REMOTE" = "true" ]; then
FLUTTER_VERSION="3.50.1"
FLUTTER_HOME="/home/user/sdk/flutter"

# 1) Flutter SDK (이미 같은 버전이 있으면 건너뜀)
if ! "$FLUTTER_HOME/bin/flutter" --version 2>/dev/null | grep -q "Flutter $FLUTTER_VERSION"; then
  rm -rf "$FLUTTER_HOME"
  mkdir -p "$(dirname "$FLUTTER_HOME")"
  curl -sSfL -o /tmp/flutter.tar.xz \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  tar xf /tmp/flutter.tar.xz -C "$(dirname "$FLUTTER_HOME")"
  rm -f /tmp/flutter.tar.xz
  git config --global --add safe.directory "$FLUTTER_HOME"
  "$FLUTTER_HOME/bin/flutter" --version >/dev/null 2>&1
fi
if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
  echo "export PATH=\"$FLUTTER_HOME/bin:\$PATH\"" >> "$CLAUDE_ENV_FILE"
fi
fi

# 2) 세션 시작 브리핑 (이 출력이 새 세션의 첫 안내로 들어간다)
cat <<'BRIEF'
===== OOMU 세션 시작 브리핑 (자동) =====
작업 규칙
- 상태의 기준은 GitHub Issues #1 (https://github.com/ahn-works/datating_test/issues/1). 근거·파일:줄은 docs/CHECKLIST.md.
- 작업 순서는 oomu-work-loop 스킬: 이슈 1개 선택 → 이슈의 위치만 열기 → 지시한 것만 수정 → 4칸(화면·데이터·백엔드·디자인) 실측
  → 이슈의 '복구 요약' 댓글 갱신. 진행률 숫자는 쓰지 않는다. 검사기준: docs/OOMU_풀스택_검사기준.md
- main 은 보호 중. main 반영은 주 Claude 만, 요약+에이전트 검수 결과+전후 캡처로 대표님 승인을 받은 뒤(CLAUDE.md §2·§5).
- 검수는 앱 화면에서 확인(test11 계정, 비밀번호는 대표에게). 코드·테스트만으로 '완료' 금지.
- UI 수정 시 기존 onTap/Stream/props/상태변수/import 를 지우지 않는다. 기본 AlertDialog 대신 OomuSheet.
- 서버: Firebase 무료(Spark) + 사진은 Cloudflare Worker oomu-upload. 지도는 네이버만.
- Flutter: /home/user/sdk/flutter/bin/flutter (분석·테스트 후 git checkout pubspec.lock)
BRIEF
# 단일 현황 파일(docs/STATUS.md)의 핵심 구간만 먼저 보여 준다.
# 모든 채팅이 같은 최신 상태를 읽어 중복 작업을 막기 위한 장치. 날짜별 HANDOFF 는 과거 기록.
if [ -f docs/STATUS.md ]; then
  echo "----- 통합 현황 docs/STATUS.md (재작업 금지·백엔드·환경 한계) -----"
  sed -n '/<!-- BRIEF_START -->/,/<!-- BRIEF_END -->/p' docs/STATUS.md | sed '/<!-- BRIEF_/d'
  echo "----- 최근 작업은 docs/STATUS.md '최근 작업 요약', 할 일·상태는 GitHub Issues #1 -----"
else
  echo "(docs/STATUS.md 없음 — 생성 필요)"
fi
# 3) 작업 상태(Git) — 압축·재개 뒤 첫 일을 위한 것. 이슈 댓글 본문은 길 수 있어 읽으라고만 안내한다.
echo "----- 작업 상태 (git) -----"
echo "브랜치: $(git branch --show-current 2>/dev/null || true) / HEAD: $(git rev-parse --short HEAD 2>/dev/null || true) / origin/main: $(git rev-parse --short origin/main 2>/dev/null || echo '?')"
N="$(git status --short 2>/dev/null | wc -l | tr -d ' ')"
echo "커밋 안 된 수정: ${N}개"
if [ "${N:-0}" -gt 0 ]; then git status --short | head -8; fi
if [ -f .oomu/state/checkpoint.json ]; then
  python3 - <<'PYEOF' 2>/dev/null || true
import json
c = json.load(open(".oomu/state/checkpoint.json"))
print(f"마지막 체크포인트: rev {c.get('revision')} / {c.get('saved_at')} / 브랜치 {c.get('branch')} / HEAD {c.get('head')} / 이슈 {c.get('active_issue')} / 당시 수정 {c.get('dirty_files')}개")
PYEOF
fi
if command -v gh >/dev/null 2>&1; then
  echo "열린 이슈(최근 5):"
  timeout 8 gh api "repos/ahn-works/datating_test/issues?state=open&per_page=6&sort=updated" --jq '.[]|select(.pull_request|not)|"  #\(.number) \(.title)"' 2>/dev/null | head -5 || echo "  (조회 실패 — 이슈 #1 을 직접 열 것)"
fi
echo "압축·재개 뒤 첫 일: ① git status 확인 ② 해당 이슈의 <!-- OOMU-RECOVERY --> 댓글 읽기 ③ 어긋나면 수정하지 말고 보고"
echo "========================================="
