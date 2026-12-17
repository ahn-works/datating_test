#!/usr/bin/env python3
"""업무일지 자동 생성. 입력: docs/work-plan/daily_assignments.json (+ 증거 폴더 이미지).
  python3 scripts/make_work_log.py daily 2026-12-14   -> docs/work-log/daily/2026-12-14.md
  python3 scripts/make_work_log.py weekly 2026-12-14  -> docs/work-log/weekly/2026-W51.md (그 날이 속한 주)
이미지는 증거 폴더에서 최대 3장 링크만 건다(복사하지 않는다). 비밀값·개인정보는 입력에 없다."""
import datetime as dt, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLAN = os.path.join(ROOT, 'docs/work-plan/daily_assignments.json')
OUT = os.path.join(ROOT, 'docs/work-log')
ICON = {'PASS': 'PASS', 'FAIL': 'FAIL', 'UNVERIFIED': 'UNVERIFIED'}
STATE = {'done': '끝남', 'doing': '하는 중', 'blocked': '막힘', 'todo': '시작 전'}


def load():
    d = json.load(open(PLAN, encoding='utf-8'))
    names = {b['id']: b['name'] for b in d['bots']}
    return d, names


def images(item, rel_from):
    m = re.search(r'(docs/evidence/[\w\-./가-힣]+)', item.get('note', ''))
    if not m:
        return []
    folder = m.group(1).rstrip('.')
    full = os.path.join(ROOT, folder)
    if not os.path.isdir(full):
        return []
    pics = sorted(f for f in os.listdir(full) if f.lower().endswith('.png'))[:3]
    return [os.path.relpath(os.path.join(full, p), rel_from) for p in pics]


def issues_txt(it):
    return ', '.join('#%s' % n for n in it.get('issues', [])) or '이슈 없음(검수표 기록)'


def card(it, names, rel_from):
    res = it.get('result') or '-'
    s = ['### %s — %s `%s`' % (names.get(it['bot'], it['bot']), it['title'], it['key']),
         '- 상태: **%s** / 결과: **%s** / 세션: %s / 관련: %s' % (
             STATE.get(it.get('status', 'todo'), it.get('status')), res, it.get('session', '-'), issues_txt(it)),
         '- 한 일·어디서: %s' % (it.get('note') or '(아직 기록 없음)'),
         '- 이해 확인: %s / 인수인계 문서에 물어본 횟수: %s%s' % (
             {'yes': '바로 이해', 'asked': '물어보고 이해'}.get(it.get('understood', ''), '확인 전'),
             it.get('asked', '0'), (' / 문서 구멍: ' + it['gap']) if it.get('gap') else ''),
         '- 완료 기준: %s' % it['done']]
    pics = images(it, rel_from)
    if pics:
        s.append('- 증거 이미지:')
        s += ['  ![%s](%s)' % (os.path.basename(p), p) for p in pics]
    return '\n'.join(s)


def daily(date):
    d, names = load()
    items = [i for i in d['items'] if i['date'] == date]
    if not items:
        sys.exit('그 날짜 배정 없음: ' + date)
    out_dir = os.path.join(OUT, 'daily')
    os.makedirs(out_dir, exist_ok=True)
    cnt = {k: sum(1 for i in items if i.get('status') == k) for k in STATE}
    head = ['# 업무일지 %s' % date, '',
            '끝남 %d · 하는 중 %d · 막힘 %d · 시작 전 %d (전체 %d)' % (cnt['done'], cnt['doing'], cnt['blocked'], cnt['todo'], len(items)), '',
            '결과 PASS %d · FAIL %d · UNVERIFIED %d' % tuple(sum(1 for i in items if i.get('result') == r) for r in ('PASS', 'FAIL', 'UNVERIFIED')), '',
            '> 상태 기준은 GitHub 이슈. 이 일지는 `docs/work-plan/daily_assignments.json` 에서 만든다(`scripts/make_work_log.py`). 손으로 고치지 않는다.', '']
    body = [card(i, names, out_dir) for i in items]
    path = os.path.join(out_dir, date + '.md')
    open(path, 'w', encoding='utf-8').write('\n'.join(head) + '\n' + '\n\n'.join(body) + '\n')
    print(path)


def weekly(date):
    d, names = load()
    day = dt.date.fromisoformat(date)
    y, w, _ = day.isocalendar()
    mon = day - dt.timedelta(days=day.weekday())
    days = [(mon + dt.timedelta(n)).isoformat() for n in range(7)]
    items = [i for i in d['items'] if i['date'] in days]
    out_dir = os.path.join(OUT, 'weekly')
    os.makedirs(out_dir, exist_ok=True)
    lines = ['# 주간 결과 %d-W%02d (%s ~ %s)' % (y, w, days[0], days[-1]), '',
             '배정 %d · 끝남 %d · FAIL %d · UNVERIFIED %d' % (
                 len(items), sum(1 for i in items if i.get('status') == 'done'),
                 sum(1 for i in items if i.get('result') == 'FAIL'),
                 sum(1 for i in items if i.get('result') == 'UNVERIFIED')), '']
    for b in d['bots']:
        mine = [i for i in items if i['bot'] == b['id']]
        if not mine:
            continue
        done = [i for i in mine if i.get('status') == 'done']
        lines += ['## %s (%s)' % (b['name'], b['role']), '',
                  '끝낸 일 %d / 배정 %d' % (len(done), len(mine)), '']
        for i in mine:
            lines.append('- %s %s `%s` %s → %s%s' % (i['date'][5:], STATE.get(i.get('status', 'todo')), i['key'], i['title'],
                                                   i.get('result') or '-', (' (' + i['note'] + ')') if i.get('note') else ''))
        pics = [p for i in done for p in images(i, out_dir)][:3]
        lines += [''] + ['![%s](%s)' % (os.path.basename(p), p) for p in pics] + ['']
    gaps = sorted({i['gap'] for i in items if i.get('gap')})
    if gaps:
        lines += ['## 인수인계 문서에서 막힌 곳(고칠 것)', ''] + ['- ' + g for g in gaps] + ['']
    path = os.path.join(out_dir, '%d-W%02d.md' % (y, w))
    open(path, 'w', encoding='utf-8').write('\n'.join(lines))
    print(path)


if __name__ == '__main__':
    if len(sys.argv) != 3 or sys.argv[1] not in ('daily', 'weekly'):
        sys.exit(__doc__)
    (daily if sys.argv[1] == 'daily' else weekly)(sys.argv[2])
