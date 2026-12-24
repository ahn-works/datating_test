#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""봇 모임(hostUid=bot_*) 날짜 자동 롤포워드 (체크리스트 #86).

봇 모임은 고정 문서라 시간이 지나면 날짜가 과거가 된다(홈·지도에 '지난 모임'이 보임).
이 스크립트는 지난 봇 모임의 date / scheduledAt 을 '다가올 같은 요일/시간'으로 7일 단위로 민다.
- date 문자열의 'M월 D일(요일)' 접두만 바꾸고, 시간 표현(오전/오후/낮/저녁/밤 ...)은 그대로 둔다.
- scheduledAt(UTC) 과 date 글자를 같은 시각에서 만들어 정합을 유지한다(82번).
- 멱등: 이미 미래면 아무것도 바꾸지 않는다.

인증: firestore_helper 가 FIREBASE_SERVICE_ACCOUNT_JSON / GOOGLE_APPLICATION_CREDENTIALS /
      FIRESTORE_ACCESS_TOKEN 로 Admin 권한을 얻는다(봇 문서 수정은 규칙상 admin 필요).
사용: python scripts/refresh_bot_meetup_dates.py            # 실제 적용(CI 기본)
      python scripts/refresh_bot_meetup_dates.py --dry-run  # 미리보기만
"""
import os
import re
import sys
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import firestore_helper as fh

KST = timezone(timedelta(hours=9))
WD = ['월', '화', '수', '목', '금', '토', '일']
DRY = '--dry-run' in sys.argv

_PREFIX_RE = re.compile(r'^\s*(\d{1,2})월\s*(\d{1,2})일\s*\([월화수목금토일]\)\s*')


def main():
    now_kst = datetime.now(KST)
    today = now_kst.date()
    print(f"[refresh_bot_meetup_dates] 오늘(KST)={today} ({WD[now_kst.weekday()]}) "
          f"모드={'DRY-RUN' if DRY else 'APPLY'}")

    docs = fh.list_documents('meetups') or []
    bots = [d for d in docs if str(d.get('hostUid', '')).startswith('bot_')]
    print(f"봇 모임 {len(bots)}개 점검")

    changed = 0
    for d in bots:
        doc_id = d.get('_id') or d.get('id')
        date_str = str(d.get('date', '') or '')
        sched = str(d.get('scheduledAt', '') or '')
        if not date_str or not sched:
            continue
        try:
            dt_utc = datetime.fromisoformat(sched.replace('Z', '+00:00'))
        except Exception:
            print(f"  [SKIP] {doc_id}: scheduledAt 파싱 실패 {sched!r}")
            continue

        moved = 0
        while dt_utc.astimezone(KST).date() <= today:
            dt_utc += timedelta(days=7)
            moved += 1
        if moved == 0:
            continue  # 이미 미래

        m = _PREFIX_RE.match(date_str)
        if not m:
            print(f"  [WARN] {doc_id}: date 접두 패턴 불일치 {date_str!r} (건너뜀)")
            continue
        new_kst = dt_utc.astimezone(KST)
        new_prefix = f"{new_kst.month}월 {new_kst.day}일({WD[new_kst.weekday()]})"
        new_date = f"{new_prefix} {date_str[m.end():]}".strip()
        new_sched = dt_utc.astimezone(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')

        print(f"  {doc_id}: {date_str!r} -> {new_date!r} (+{moved}주)")
        if not DRY:
            fh.set_document('meetups', doc_id,
                            {'date': new_date, 'scheduledAt': new_sched}, merge=True)
        changed += 1

    print(f"{'변경 예정' if DRY else '적용 완료'}: {changed}개")


if __name__ == '__main__':
    main()
