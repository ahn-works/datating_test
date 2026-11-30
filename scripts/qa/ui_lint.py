#!/usr/bin/env python3
"""OOMU UI 어울림 자동 검사. 디자인 규칙(AGENTS.md 1장, 대표 SKILL 2)에서 코드로 찾을 수 있는 위반을 센다.

사용:
  python3 scripts/qa/ui_lint.py                 # 전체 요약(규칙별 개수 + 파일 상위)
  python3 scripts/qa/ui_lint.py --files a.dart  # 지정 파일만 자세히(방금 고친 화면 검사용)
  python3 scripts/qa/ui_lint.py --diff          # 기준선(scripts/qa/ui_lint_baseline.json)보다 늘어난 것만
  python3 scripts/qa/ui_lint.py --save-baseline # 현재 상태를 기준선으로 저장
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASELINE = os.path.join(ROOT, 'scripts', 'qa', 'ui_lint_baseline.json')
SKIP = ('lib/ui/oomu_tokens.dart', 'lib/ui/oomu_component_gallery.dart')

EMOJI = re.compile('[\U0001F300-\U0001FAFF☀-➿⭐⬆↔-↪]')
RULES = [
    ('alert_dialog', '기본 AlertDialog (OomuSheet.confirm/바텀시트로)', re.compile(r'\bAlertDialog\(')),
    ('emoji_text', '문구 속 이모지(장식 금지)', None),
    ('robot_tone', '딱딱한 말투(~하시겠습니까/~되었습니다/~하십시오)', re.compile(r"'[^'\n]*(하시겠습니까|되었습니다|하십시오|완료되었습니다)[^'\n]*'")),
    ('hard_color', '토큰 밖 색(Color(0x…)/Colors.red 등)', re.compile(r'\bColor\(0x[0-9A-Fa-f]{8}\)|\bColors\.(red|blue|green|orange|purple|pink|amber|teal|indigo|yellow)\b')),
    ('font_size', '토큰 밖 글자 크기(fontSize: 숫자)', re.compile(r'fontSize:\s*\d+(\.\d+)?')),
    ('font_weight_heavy', '굵기 800/900(400~700만)', re.compile(r'FontWeight\.w(800|900)')),
    ('odd_spacing', '4·8·12·16·20·24·32·40 밖 여백', re.compile(r'EdgeInsets\.(all|symmetric|only|fromLTRB)\(([^)]*)\)')),
    ('thick_border', '2px 이상 테두리', re.compile(r'width:\s*([2-9](\.\d+)?)\s*[,)]')),
    ('dev_text', '사용자 화면의 개발자용 문구(R2/Cloudflare/API/Firestore/QA)', re.compile(r"'[^'\n]*(Cloudflare|R2 |r2\.dev|Firestore|API 키|\[QA\]|codex)[^'\n]*'")),
]
OK_SPACING = {0, 2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 32, 40}


def scan_file(path):
    rel = os.path.relpath(path, ROOT)
    out = []
    try:
        lines = open(path, encoding='utf-8').read().split('\n')
    except Exception:
        return out
    for no, line in enumerate(lines, 1):
        s = line.strip()
        if s.startswith('//') or s.startswith('///') or s.startswith('import ') or 'debugPrint(' in s:
            continue
        for key, _, rx in RULES:
            if key == 'emoji_text':
                for m in re.finditer(r"'([^'\n]*)'", line):
                    if EMOJI.search(m.group(1)):
                        out.append((key, rel, no, s[:120]))
                        break
                continue
            if key == 'thick_border' and 'Border' not in line and 'side' not in line.lower():
                continue
            m = rx.search(line)
            if not m:
                continue
            if key == 'odd_spacing':
                nums = [float(x) for x in re.findall(r'(?<![A-Za-z_.])(\d+(?:\.\d+)?)', m.group(2))]
                if all(n in OK_SPACING for n in nums):
                    continue
            out.append((key, rel, no, s[:120]))
    return out


def all_dart():
    for base in ('lib/screens', 'lib/widgets', 'lib/ui'):
        for dp, _, fs in os.walk(os.path.join(ROOT, base)):
            for f in fs:
                if f.endswith('.dart'):
                    p = os.path.join(dp, f)
                    if os.path.relpath(p, ROOT) not in SKIP:
                        yield p


def counts(findings):
    c = {}
    for key, rel, _, _ in findings:
        c.setdefault(key, {}).setdefault(rel, 0)
        c[key][rel] += 1
    return c


def main():
    args = sys.argv[1:]
    if '--files' in args:
        files = [os.path.join(ROOT, f) for f in args[args.index('--files') + 1:]]
        for p in files:
            for key, rel, no, s in scan_file(p):
                label = next(r[1] for r in RULES if r[0] == key)
                print(f'{rel}:{no}  [{label}]  {s}')
        return
    findings = [x for p in all_dart() for x in scan_file(p)]
    c = counts(findings)
    if '--save-baseline' in args:
        json.dump(c, open(BASELINE, 'w'), ensure_ascii=False, indent=1, sort_keys=True)
        print('기준선 저장:', BASELINE)
        return
    if '--diff' in args:
        base = json.load(open(BASELINE)) if os.path.exists(BASELINE) else {}
        grew = []
        for key, files in c.items():
            for rel, n in files.items():
                was = base.get(key, {}).get(rel, 0)
                if n > was:
                    grew.append((key, rel, was, n))
        if not grew:
            print('기준선보다 늘어난 위반 없음')
        for key, rel, was, n in sorted(grew):
            label = next(r[1] for r in RULES if r[0] == key)
            print(f'늘어남 [{label}] {rel}: {was} -> {n}')
        sys.exit(1 if grew else 0)
    for key, label, _ in RULES:
        files = c.get(key, {})
        total = sum(files.values())
        top = sorted(files.items(), key=lambda kv: -kv[1])[:3]
        print(f'{label}: {total}' + ('  (' + ', '.join(f'{os.path.basename(f)} {n}' for f, n in top) + ')' if top else ''))


if __name__ == '__main__':
    main()
