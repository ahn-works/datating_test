#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
OOMU Stale Data & Ghost Meetup Cleaner (3-Day Policy)
- Runs daily on GitHub Actions to keep the app database and Cloudflare R2 clean.
- Archives or removes expired meetups and stale trend events older than 3 days.
- Purges unreferenced poster and user images from Cloudflare R2 to maintain $0 storage costs.
"""

import argparse
import os
import re
import subprocess
import sys
from datetime import datetime, timedelta, timezone

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from scripts import firestore_helper as _fh
from scripts.firestore_helper import delete_document, list_documents
import requests

# firestore_helper 를 새로 쓰면서 이름이 바뀌었다(#19): PROJECT_ID -> FIRESTORE_PROJECT.
PROJECT_ID = _fh.FIRESTORE_PROJECT

# 기본은 "지울 대상만 보여주기"다. 실제로 지우려면 --apply 를 직접 붙인다(#19).
# 이유: 아래 '3일 지난 모임' 기준이 생성일(createdAt)이라, 날짜가 앞으로인 봇·실사용자 모임도
# 만든 지 3일이 넘으면 지운다. 기준을 고치기 전에는 자동으로 지우지 않는다.
APPLY = False
_would_delete = {"users": 0, "meetups": 0, "trend_events": 0}


def get_access_token():
    """서비스 계정 토큰(없으면 None). helper 의 관리자 헤더에서 꺼낸다."""
    auth = _fh._get_admin_headers().get("Authorization", "")
    return auth[7:] if auth.startswith("Bearer ") else None


def _tag():
    return "[DELETE]" if APPLY else "[DRY-RUN 삭제 대상]"


def _verb():
    return "Deleted" if APPLY else "Would delete(실제로는 안 지움)"


def _delete(collection, doc_id):
    if APPLY:
        delete_document(collection, doc_id)
    else:
        _would_delete[collection] = _would_delete.get(collection, 0) + 1


def sync_auth_users_to_firestore():
    """Firebase Authentication에 없는 고아 users/{uid} 문서를 자동 정리한다 (봇은 bots/로 분리 유지)."""
    print("\n🔄 Syncing Firebase Authentication <-> Firestore users...")
    token = get_access_token()
    if not token:
        print("[SKIP] No service account token; skipping Auth <-> Firestore user sync.")
        return 0

    auth_uids = set()
    next_page = None
    url = f"https://identitytoolkit.googleapis.com/v1/projects/{PROJECT_ID}/accounts:query"
    while True:
        payload = {"returnUserInfo": False, "limit": "500"}
        if next_page:
            payload["nextPageToken"] = next_page
        resp = requests.post(
            url,
            headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
            json=payload,
            timeout=15,
        )
        if resp.status_code != 200:
            print(f"[WARN] Identity Toolkit query failed ({resp.status_code}): skipping user sync.")
            return 0
        data = resp.json()
        for u in data.get("userInfo", []):
            if u.get("localId"):
                auth_uids.add(u["localId"])
        next_page = data.get("nextPageToken")
        if not next_page:
            break

    removed = 0
    for doc in list_documents("users", page_size=200):
        uid = doc.get("_id")
        if not uid or doc.get("isBot") is True:
            continue
        if uid not in auth_uids:
            print(f"  {_tag()} Orphaned user doc not in Auth: users/{uid}")
            _delete("users", uid)
            removed += 1
    print(f"✅ [SUCCESS] Auth sync complete (Auth: {len(auth_uids)}, Removed orphaned users: {removed}).")
    return removed


def cleanup_stale_meetups(days_threshold=3):
    print("==================================================")
    print(f"🧹 Running OOMU Stale Data Cleaner ({days_threshold}-Day Policy)...")
    print("==================================================")

    now = datetime.now(timezone.utc)
    docs = list_documents("meetups", page_size=100)
    print(f"Total meetups in DB: {len(docs)}")

    cleaned_count = 0

    for doc in docs:
        doc_id = doc.get("_id")
        if not doc_id:
            continue

        is_closed = doc.get("isClosed", False) or doc.get("status") == "closed"
        created_at_raw = doc.get("createdAt") or doc.get("_createTime")
        is_stale = bool(is_closed)

        if not is_stale and created_at_raw:
            try:
                clean_time = created_at_raw.replace("Z", "+00:00")
                created_dt = datetime.fromisoformat(clean_time)
                if now - created_dt > timedelta(days=days_threshold):
                    is_stale = True
            except Exception:
                pass

        # Check date string clues
        date_str = str(doc.get("date", ""))
        if "어제" in date_str or "지난" in date_str:
            is_stale = True

        if is_stale:
            print(f"  {_tag()} Closed/Expired Meetup '{doc.get('title')}' [ID: {doc_id}]")
            _delete("meetups", doc_id)
            cleaned_count += 1

    print(f"✅ [SUCCESS] {_verb()} {cleaned_count} closed/expired meetups.")

    # 2. Cleanup expired trend events (공연/축구/영화 중 3일 이상 지난 행사 삭제)
    cleaned_trends = 0
    trends = list_documents("trend_events", page_size=100)
    print(f"\nChecking {len(trends)} trend events for expiration...")
    for t in trends:
        t_id = t.get("_id")
        if not t_id:
            continue
        period = str(t.get("period", ""))
        is_expired = False

        # Period ending format: e.g. "2026.10.15~2026.11.02" or "2026-10-15~2026-11-02"
        if "~" in period:
            end_part = period.split("~")[-1].strip()
            # Match YYYY.MM.DD or YYYY-MM-DD
            m = re.search(r"(\d{4})[.\-](\d{2})[.\-](\d{2})", end_part)
            if m:
                try:
                    end_dt = datetime(int(m.group(1)), int(m.group(2)), int(m.group(3)), 23, 59, 59, tzinfo=timezone.utc)
                    if now - end_dt > timedelta(days=days_threshold):
                        is_expired = True
                except Exception:
                    pass

        if is_expired:
            print(f"  {_tag()} Expired Trend Event '{t.get('title')}' (ended: {period})")
            _delete("trend_events", t_id)
            cleaned_trends += 1

    print(f"✅ [SUCCESS] {_verb()} {cleaned_trends} expired trend events.")

    # 3. Cloudflare R2 Orphan Purge Trigger
    print("\n--------------------------------------------------")
    print("🗑️ Triggering Cloudflare R2 Stale & Orphan Purge...")
    if not APPLY:
        print("[DRY-RUN] --apply 가 없어 R2 사진 정리는 건너뜁니다.")
    try:
        if not APPLY:
            raise RuntimeError("dry-run")
        r2_script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "delete_r2_stale_and_duplicates.py")
        if os.path.exists(r2_script):
            subprocess.run([sys.executable, r2_script], check=True)
    except Exception as e:
        if str(e) != "dry-run":
            print(f"[WARN] Cloudflare R2 purge script notice: {e}")
    print("--------------------------------------------------")

    sync_auth_users_to_firestore()
    return cleaned_count + cleaned_trends


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="OOMU Data Cleaner")
    parser.add_argument("--days", type=int, default=3, help="Days threshold for staleness (default: 3)")
    parser.add_argument("--apply", action="store_true", help="실제로 지운다(없으면 지울 대상만 출력)")
    args = parser.parse_args()
    APPLY = args.apply
    print(f"모드: {'실제 삭제(--apply)' if APPLY else 'DRY-RUN (아무것도 지우지 않음)'}")
    cleanup_stale_meetups(days_threshold=args.days)
    if not APPLY:
        print(f"[DRY-RUN] 지웠을 대상: 모임 {_would_delete['meetups']}개, 행사 {_would_delete['trend_events']}개, 탈퇴 사용자 문서 {_would_delete['users']}개")
