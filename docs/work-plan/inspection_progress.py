#!/usr/bin/env python3
"""탭별 검수표 진행률. 판정 대상 행 중 '12/14 이후 최신 SHA 에서 PASS/FAIL 이 확정된 행' 비율.
사용: python3 docs/work-plan/inspection_progress.py [--init]   (--init: 검수표에서 행 목록 새로 뽑기, 기존 판정은 유지)
판정 갱신: inspection_status.json 의 해당 행에 verdict/date/sha/source/evidence 를 적는다. 증거 없는 PASS 금지."""
import json, re, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
TABLE = os.path.join(HERE, '..', 'OOMU_탭별_검수표.md')
OUT = os.path.join(HERE, 'inspection_status.json')
EXCLUDE = ('제외', '참고치', '기록됨', '추천', '문구', 'to-do', '디자인', '판단')
def is_target(kind):
    k = kind.replace('*', '')
    if any(w in k for w in ('검수', '확정', '일치', '실측', '재현', '단독')):
        return True
    return not any(w in k for w in EXCLUDE)
def parse():
    rows, tab = [], ''
    for l in open(TABLE, encoding='utf-8'):
        if l.startswith('## '): tab = l[3:].strip()
        m = re.match(r'\| ([A-Z]+\d+) \|', l)
        if m:
            c = [x.strip() for x in l.strip().strip('|').split('|')]
            rows.append({'id': c[0], 'tab': tab, 'title': c[1][:50], 'kind': c[2].replace('*', ''), 'target': is_target(c[2])})
    return rows
def load():
    return json.load(open(OUT, encoding='utf-8')) if os.path.exists(OUT) else {'rows': []}
def report(data):
    t = [r for r in data['rows'] if r['target']]
    tabs = {}
    for r in t: tabs.setdefault(r['tab'], []).append(r)
    def line(name, rs):
        d = [r for r in rs if r.get('verdict') in ('PASS', 'FAIL')]
        p = [r for r in rs if r.get('verdict') == 'PASS']
        return f"{name}: 판정 {len(d)}/{len(rs)} ({100*len(d)/len(rs):.0f}%) · PASS {len(p)}"
    for k, v in tabs.items(): print(line(k, v))
    print(line('전체', t))
if __name__ == '__main__':
    data = load()
    if '--init' in sys.argv:
        old = {r['id']: r for r in data['rows']}
        data['rows'] = [dict(r, **{k: v for k, v in old.get(r['id'], {}).items() if k not in ('id','tab','title','kind','target')}) for r in parse()]
        json.dump(data, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    report(data)
