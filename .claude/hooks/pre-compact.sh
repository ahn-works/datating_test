#!/usr/bin/env bash
# PreCompact 훅: 압축 직전에 Git 상태를 .oomu/state/checkpoint.json 에 저장한다(LLM 호출 없음, Git 제외).
# 실패해도 압축을 막지 않는다(항상 exit 0). 비밀값·대화 내용은 저장하지 않는다.
# 이 파일은 실행 상태용이다. 작업 상태의 원본은 GitHub 이슈의 <!-- OOMU-RECOVERY --> 댓글이다
# (클라우드 컨테이너는 회수되면 이 파일도 사라진다).
set +e
ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}"
cd "$ROOT" 2>/dev/null || exit 0
D=".oomu/state"; mkdir -p "$D" 2>/dev/null || exit 0
IN="$(cat 2>/dev/null)"
OOMU_HOOK_INPUT="$IN" python3 - "$D" <<'PY' 2>/dev/null
import json, os, subprocess, sys, datetime, tempfile
d = sys.argv[1]
def sh(*a):
    try: return subprocess.run(a, capture_output=True, text=True, timeout=8).stdout.strip()
    except Exception: return ""
try: inp = json.loads(os.environ.get("OOMU_HOOK_INPUT") or "{}")
except Exception: inp = {}
status = [l for l in sh("git", "status", "--short").splitlines() if l]
path = os.path.join(d, "checkpoint.json")
try: rev = json.load(open(path)).get("revision", 0) + 1
except Exception: rev = 1
issue = ""
try: issue = open(os.path.join(d, "active_issue")).read().strip()
except Exception: pass
cp = {
  "revision": rev,
  "saved_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
  "event": "PreCompact", "trigger": inp.get("trigger", ""),
  "active_issue": issue or None,
  "branch": sh("git", "branch", "--show-current"),
  "head": sh("git", "rev-parse", "--short", "HEAD"),
  "origin_main": sh("git", "rev-parse", "--short", "origin/main"),
  "dirty_files": len(status), "dirty_sample": status[:20],
  "last_commit": sh("git", "log", "-1", "--format=%h %s"),
  "resume": "git status 확인 → 이슈의 <!-- OOMU-RECOVERY --> 댓글 읽기 → 어긋나면 수정하지 말고 보고",
}
fd, tmp = tempfile.mkstemp(dir=d, suffix=".tmp")
with os.fdopen(fd, "w") as f: json.dump(cp, f, ensure_ascii=False, indent=1)
os.replace(tmp, path)
with open(os.path.join(d, "hook.log"), "a") as f:
    f.write(f"{cp['saved_at']} PreCompact trigger={cp['trigger'] or '?'} rev={rev} head={cp['head']} dirty={cp['dirty_files']}\n")
PY
exit 0
