#!/usr/bin/env python3
"""일일 배정표 생성기: docs/OOMU_탭별_검수표.md + AI 오피스 현황 → docs/work-plan/daily_assignments.json
한 번 만든 뒤에는 상태 갱신만 scripts/plan_update.py 로 한다(재생성하면 상태가 지워지므로 --force 필요)."""
import json, re, sys, os, datetime as dt
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'docs/work-plan/daily_assignments.json')
if os.path.exists(OUT) and '--force' not in sys.argv:
    sys.exit('이미 있음. 상태가 지워지므로 --force 가 있어야 다시 만든다.')

rows = {}
tab = None
for line in open(os.path.join(ROOT, 'docs/OOMU_탭별_검수표.md'), encoding='utf-8'):
    if line.startswith('## '): tab = line[3:].strip()
    m = re.match(r'\|\s*([A-Z]+\d+)\s*\|\s*([^|]*)\|\s*([^|]*)\|', line)
    if m: rows[m.group(1)] = dict(tab=tab, kind=m.group(3).strip().replace('*', ''), title=m.group(2).strip().replace('`', '')[:60])

ISSUE = {'H3':[34],'H4':[35,34],'H6':[38],'H7':[34],'H9':[26],'H10':[31],'H11':[33],'H12':[32],'H15':[39],'H16':[39],'H17':[39],'H19':[27],
 'HA1':[31],'HA2':[32],'HA3':[33],'HA9':[40],'O4':[25],'O5':[36],'CA2':[41],'D1':[29],'D2':[29],'D9':[40],'M1':[42],'M2':[30],'M6':[28],'MA1':[30]}

DOD_INSPECT = '실제 화면(비로그인은 ?home=true)에서 직접 조작해 PASS/FAIL/UNVERIFIED 판정 + 캡처 1~3장 + 이슈(없으면 검수표)에 결과 한 줄. FAIL 이면 새 이슈(증상·파일·함수·SHA). 코드만 보고 PASS 금지.'
DOD_REVERIFY = '이슈의 인수조건(AC)별로 독립 재검수 PASS/FAIL, 증거 캡처, 이슈에 댓글, 통과하면 라벨을 폰확인대기로. 코드·DB 수정 금지.'
DOD_DECIDE = '선택지 2~3개 + 추천 + 잃는 것을 5줄 이내로 정리해 결정 이슈에 올린다(대표님 결정 대기). 코드 수정 금지.'
DOD_BUILD = '실패하는 테스트 먼저 → 수정 → scripts/check.sh 통과 → main → Actions 초록 → 배포본에서 실제 화면 확인 → 이슈 복구요약 갱신. 보호구역은 대표님 승인 전 금지.'

def kind_of(item_id, stage_hint):
    k = rows[item_id]['kind']
    if item_id in ('H9','H19','O4','D1','D2','M2','MA1','H3','H7','H10','H11','HA1','HA3'): return 'reverify'
    if any(w in k for w in ('판단','추천','문구','디자인','to-do','제외','기록','참고','개선')): return 'decide'
    return 'inspect'

QUEUES = {
 'claude-sub-1': ['H9','H19','H3','H7','H10','H11','H2','H4','H6','H12','H15','H16','H17'],
 'claude-sub-2': ['HA1','HA3','HA2','HA4','HA5','HA6','HA7','HA9','O4','OA1','OA2','O5'],
 'claude-sub-3': ['C4','C5','C6','CA1','CA2','C1','C3','T2','T1'],
 'claude-sub-4': ['D1','D2','D7','D9','D10','DA1','D3','D4','D5','D6','D8','D11'],
 'antigravity-lead': ['MA1','M2','M7','M5','M6','M1','M8','M9','M4'],
}
DESIGN_SCREENS = ['홈 목록','모임 상세','모임 열기','커뮤니티 목록','커뮤니티 상세','발견','채팅 목록','채팅방','MY','프로필·설정','알림','로그인·가입','공통 시트·토스트·빈 상태']
DOMAINS = ['SMS 인증','중복가입·신규/기존','프로필·닉네임·아바타 일치','좋아요 1인 1회','게시물 CRUD·카테고리','댓글 수 동기화','모임 참여·취소·정원','채팅 실시간·안읽음','사진 업로드 R2','동네 설정·피드·지도','신고·차단 즉시 숨김','알림 클릭 이동·읽음','검색·찜','세션 유지·비로그인·네트워크 에러']
BUILD = [('#44·#19','CI 실패 2건 원인 확인(재시도 실패인지 진짜 오류인지)'),('PR #45','다른 세션 PR(#14 #32 #35 #38 #40 #41 #43) 병합 준비 확인 — 소유자는 그 세션'),
 ('#36','모임 생성을 끝까지(지도·장소·멤버·마커·거리), #17 연계'),('#15','참여신청 관리 화면 UI'),('#42','앱 안 문구 전 탭 점검 목록'),('#37','프로필 소개 화면 UI/UX'),
 ('#21','네이버 장소 링크로 맛집 추천'),('#20','둘레길·산책 코스 추천'),('#28','아는 사람 만나지 않기 [보호구역·대표님 승인 필요]'),
 ('#23·#22','로그인 보안 폴백 [보호구역·승인 필요]'),('#18','app_config/kakao 공개 읽기 [보호구역·승인 필요]'),('#12','DB 백업 공개 [보호구역·승인 필요]'),
 ('#8','빈 catch 정리 [보호구역 일부·승인 필요]'),('#7','죽은 코드·샘플 정리(스토어 제출 직전)'),('#5·#6','QA 잔여물·데이터 품질 (대표님 확인 후)'),('#24','검사기준을 탭 순서로 재정의'),('최종','전체 회귀 검수'),('최종','스토어 제출 체크')]
BOTS = [
 ('claude-lead','클로드 팀장 (강도윤)','총괄·구현 1건/일·보고'),
 ('claude-sub-1','코디 (김민준)','홈 검수'),('claude-sub-2','버그헌터 (이서준)','홈 보강·모임 열기 검수'),('claude-sub-3','아토 (한소희)','커뮤니티·채팅 검수'),('claude-sub-4','피아 (박지우)','발견 검수'),
 ('antigravity-lead','안티 팀장 (정시우)','MY 검수·비로그인 재검수'),('antigravity-sub-1','탐함 (오태양)','디자인 20항목'),('antigravity-sub-2','체크 (송채린)','기능 14대 도메인')]
days = [dt.date(2026,12,14)+dt.timedelta(d) for d in range(18)]
plan = []
def add(day, bot, key, title, issues, dod, kind, approval=False):
    plan.append(dict(date=str(day), bot=bot, key=key, title=title, issues=issues, kind=kind, done=dod, approval=approval, status='todo', note='', updated=''))
for i, day in enumerate(days):
    if i < len(BUILD):
        k, t = BUILD[i]; ap = '승인 필요' in t
        add(day,'claude-lead',k,t,[int(x) for x in re.findall(r'#(\d+)',k)],DOD_BUILD if i not in (1,16,17) else '대표님/다른 세션 확인 + 결과를 이슈에 기록.', 'build', ap)
    else:
        add(day,'claude-lead','총괄','밀린 항목 재배정·막힌 것 정리·대표님 보고',[],'미완료 항목 0개 또는 사유·다음 담당 기록','manage')
    for bot, q in QUEUES.items():
        if i < len(q):
            it = q[i]; r = rows[it]; kd = kind_of(it, '')
            add(day,bot,it,f"[{r['tab']}] {it} {r['title']}",ISSUE.get(it,[]),{'reverify':DOD_REVERIFY,'decide':DOD_DECIDE,'inspect':DOD_INSPECT}[kd],kd)
    if i < len(DESIGN_SCREENS):
        add(day,'antigravity-sub-1',f'디자인{i+1}',f'[디자인 20항목] {DESIGN_SCREENS[i]} 화면 전수 검수','', '디자인 20항목을 360/390/430px로 점검해 문제 있는 항목만 위치와 함께 보고(수정 금지). 새 문제는 이슈로.','design')
    if i < len(DOMAINS):
        add(day,'antigravity-sub-2',f'기능{i+1}',f'[기능 매칭 14대 도메인] {i+1}. {DOMAINS[i]}','', '화면~코드~DB 연결을 추적해 정상/연결끊김/UI만 존재/필수누락으로 분류(백엔드 수정 금지). 실측 못 한 것은 UNVERIFIED.','match')
for p in plan:
    if not p['issues']: p['issues'] = []
json.dump(dict(generated=str(dt.date.today()), bots=[dict(id=a,name=b,role=c) for a,b,c in BOTS], days=[str(d) for d in days], items=plan), open(OUT,'w',encoding='utf-8'), ensure_ascii=False, indent=1)
print(len(plan),'items')
