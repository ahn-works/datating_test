#!/usr/bin/env python3
"""AI 오피스(https://ai-office-9quw.onrender.com)에 지금 작업 상태와 OOMU 현황을 올린다.

사용:
  scripts/ai_office_sync.py status working|idle [문구]   # 클로드 팀장 상태 (OOMU_AGENT_ID=claude-sub-1 처럼 앞에 붙이면 그 직원, 슬랙에는 올리지 않는다)
  scripts/ai_office_sync.py snapshot                      # 검수표·이슈·커밋·빌드 원자료를 GitHub 에서 읽어 올린다
  scripts/ai_office_sync.py snapshot --dry-run            # 올리지 않고 크기만 본다

- 비밀값을 쓰지 않는다. 클라우드 세션에서는 네트워크 시크릿(프록시)이 AI 오피스 주소로 가는 요청에 키를 붙여 준다.
  키가 없으면 AI 오피스가 401 로 거절할 뿐이고, 이 스크립트는 조용히 끝난다(훅이 작업을 막지 않게 항상 종료 코드 0).
- 로컬 시험용으로만 환경변수 AI_OFFICE_URL / AI_OFFICE_KEY 를 쓴다. 키는 어디에도 출력하지 않는다.
"""
import base64
import json
import re
import os
import subprocess
import sys
from urllib.parse import quote

REPO = os.environ.get("OOMU_REPO", "ahn-works/datating_test")
URL = os.environ.get("AI_OFFICE_URL", "https://ai-office-9quw.onrender.com").rstrip("/")
CHECKLIST = "docs/OOMU_탭별_검수표.md"
AGENT_ID = os.environ.get("OOMU_AGENT_ID", "claude-lead")  # 다른 직원 상태를 대신 올릴 때: OOMU_AGENT_ID=claude-sub-1


def gh(path):
    r = subprocess.run(["gh", "api", path], capture_output=True, text=True, timeout=25)
    if r.returncode != 0:
        raise RuntimeError("gh api 실패: " + path.split("?")[0])
    return json.loads(r.stdout)


def post(path, payload):
    cmd = ["curl", "-s", "-m", "12", "-o", "/dev/null", "-w", "%{http_code}", "-X", "POST", URL + path,
           "-H", "Content-Type: application/json"]
    key = os.environ.get("AI_OFFICE_KEY")
    if key:
        cmd += ["-H", "x-api-secret: " + key]
    cmd += ["-d", "@-"]
    r = subprocess.run(cmd, input=json.dumps(payload, ensure_ascii=False), capture_output=True, text=True, timeout=20)
    return r.stdout.strip()


def commit_row(c):
    return {
        "sha": (c.get("sha") or "")[:7],
        "message": ((c.get("commit") or {}).get("message") or "").split("\n")[0],
        "date": ((c.get("commit") or {}).get("committer") or {}).get("date"),
        "url": c.get("html_url"),
    }


def build_snapshot():
    snap = {}
    issues = gh(f"repos/{REPO}/issues?state=all&sort=updated&direction=desc&per_page=100")
    snap["issues"] = [
        {"number": i["number"], "title": i.get("title", ""), "body": (i.get("body") or "")[:600],
         "state": i.get("state"), "updated_at": i.get("updated_at"), "closed_at": i.get("closed_at"),
         "labels": [l.get("name") for l in (i.get("labels") or []) if l.get("name")],
         **({"pull_request": {}} if i.get("pull_request") else {})}
        for i in issues
    ]
    f = gh(f"repos/{REPO}/contents/{quote(CHECKLIST)}?ref=main")
    snap["checklistMd"] = base64.b64decode(f["content"]).decode("utf-8")
    rows = gh(f"repos/{REPO}/commits?sha=main&path={quote(CHECKLIST, safe="")}&per_page=1")
    snap["docCommit"] = commit_row(rows[0]) if rows else None
    snap["commits"] = [commit_row(c) for c in gh(f"repos/{REPO}/commits?sha=main&per_page=8")]
    runs = gh(f"repos/{REPO}/actions/runs?branch=main&per_page=12").get("workflow_runs", [])
    snap["runs"] = [
        {"name": r.get("name"), "status": r.get("status"), "conclusion": r.get("conclusion"),
         "sha": (r.get("head_sha") or "")[:7], "createdAt": r.get("created_at"), "url": r.get("html_url")}
        for r in runs
    ]
    # 완료 검수 보고(이미지 포함): docs/evidence/index.json. 이미지는 공개 저장소의 raw 주소로 건넨다.
    try:
        ev = gh(f"repos/{REPO}/contents/docs/evidence/index.json?ref=main")
        items = json.loads(base64.b64decode(ev["content"]).decode("utf-8")).get("items", [])
        raw = f"https://raw.githubusercontent.com/{REPO}/main/"
        for it in items:
            it["images"] = [{"url": raw + quote(im["path"]), "caption": im.get("caption", "")} for im in it.get("images", []) if im.get("path")]
        snap["evidence"] = items
    except RuntimeError:
        pass  # 아직 보고가 없으면 건너뛴다
    # 일일 업무 배정: docs/work-plan/daily_assignments.json (봇별 오늘 업무·상태·결과)
    try:
        pl = gh(f"repos/{REPO}/contents/docs/work-plan/daily_assignments.json?ref=main")
        plan = json.loads(base64.b64decode(pl["content"]).decode("utf-8"))
        items = plan.get("items", [])
        raw = f"https://raw.githubusercontent.com/{REPO}/main/"
        cache = {}
        for it in items:
            # 업무일지용 증거 이미지: note 에 적힌 docs/evidence/<폴더> 의 png 앞 3장(공개 저장소 raw 주소)
            m = re.search(r"(docs/evidence/[\w\-./가-힣]+)", it.get("note", ""))
            if not m:
                continue
            folder = m.group(1).rstrip(".")
            if folder not in cache:
                try:
                    ls = gh(f"repos/{REPO}/contents/{quote(folder)}?ref=main")
                    cache[folder] = sorted(f["path"] for f in ls if f.get("type") == "file" and f["name"].lower().endswith(".png"))[:3]
                except (RuntimeError, ValueError, TypeError):
                    cache[folder] = []
            it["images"] = [{"url": raw + quote(pth), "caption": pth.rsplit("/", 1)[-1]} for pth in cache[folder]]
        snap["plan"] = {"bots": plan.get("bots", []), "days": plan.get("days", []), "items": items}
    except (RuntimeError, ValueError):
        pass  # 아직 배정표가 없으면 건너뛴다
    return snap


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 0
    cmd = argv[1]
    try:
        if cmd == "status":
            status = argv[2] if len(argv) > 2 else "idle"
            if status not in ("working", "idle"):
                print("status 는 working 또는 idle")
                return 0
            default = {"working": "OOMU 작업 중 · 대표님 요청 처리", "idle": "대기 중 · 다음 지시를 기다리는 중"}[status]
            text = " ".join(argv[3:]).strip() or default
            code = post("/api/status", {"id": AGENT_ID, "status": status, "task": text, "quiet": True})
            print(f"status {status}: HTTP {code}")
        elif cmd == "snapshot":
            snap = build_snapshot()
            if "--dry-run" in argv:
                print({k: (len(v) if hasattr(v, "__len__") else v) for k, v in snap.items()})
                return 0
            code = post("/api/oomu/snapshot", snap)
            print(f"snapshot: HTTP {code}")
        else:
            print(__doc__)
    except Exception as err:  # 훅이 작업을 막으면 안 된다
        print(f"ai_office_sync 건너뜀: {err}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
