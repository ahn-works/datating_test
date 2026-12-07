#!/bin/bash
# OOMU 세션 시작 훅: (1) Flutter SDK 가 없으면 설치 (2) 처음 목표·작업 규칙·최근 작업을 먼저 보여 준다.
set -euo pipefail

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

cd "${CLAUDE_PROJECT_DIR:-.}"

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

# 2) 세션 시작 브리핑 (이 출력이 새 세션의 첫 안내로 들어간다)
cat <<'BRIEF'
===== OOMU 세션 시작 브리핑 (자동) =====
작업 규칙
- 작업 순서는 oomu-work-loop 스킬: 지시 → 체크리스트 행·풀스택 검사기준 # 연결 → 지시한 것만 수정
  (다른 문제는 체크리스트 행 추가) → 4칸(화면·데이터·백엔드·디자인) 실측 → 체크리스트 L~O·Q 기입 → 진행률 자동 반영.
  체크리스트: https://claude.ai/artifact/EkYvu6XJfosgGwZgkggGam  검사기준: docs/OOMU_풀스택_검사기준.md
- main 배포 승인을 매번 묻지 않는다. 고정할 기능이 생겼을 때만 승인 요청.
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
  echo "----- 최근 작업(docs/STATUS.md '최근 작업 요약' 참고) · 체크리스트로 진행률 확인 -----"
else
  echo "(docs/STATUS.md 없음 — 생성 필요)"
fi
echo "========================================="
