#!/usr/bin/env python3
"""일일 배정 상태 갱신. 사용: python3 scripts/plan_update.py <날짜 YYYY-MM-DD> <봇id> <todo|doing|done|blocked> ["한 줄 메모"] [session=번호] [understood=yes|asked] [result=PASS|FAIL|UNVERIFIED] [asked=문서에 물어본 횟수] [gap=문서 구멍 한 줄]
done 은 '완료 기준'을 채웠을 때만(증거 경로나 이슈 번호를 메모에 쓴다). blocked 는 사유 필수."""
import json, sys, os, datetime as dt
P = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'docs/work-plan/daily_assignments.json')
if len(sys.argv) < 4 or sys.argv[3] not in ('todo','doing','done','blocked'):
    sys.exit(__doc__)
day, bot, status = sys.argv[1:4]
rest = sys.argv[4:]
extra = dict(a.split('=', 1) for a in rest if '=' in a and a.split('=',1)[0] in ('session','understood','result','asked','gap'))
note = next((a for a in rest if a not in [k+'='+v for k,v in extra.items()]), '')
if status in ('done','blocked') and not note: sys.exit('done/blocked 는 메모(증거 또는 사유)가 필요하다')
d = json.load(open(P, encoding='utf-8')); n = 0
for it in d['items']:
    if it['date'] == day and it['bot'] == bot:
        it['status'] = status; it['note'] = note[:200]; it['updated'] = dt.datetime.utcnow().strftime('%Y-%m-%dT%H:%MZ'); n += 1
        for k, v in extra.items(): it[k] = v[:160]
if not n: sys.exit('해당 날짜·봇 배정 없음')
json.dump(d, open(P, 'w', encoding='utf-8'), ensure_ascii=False, indent=1); print(n, '건 갱신')
