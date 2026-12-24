# 업무일지 · 주간 결과 · 검수 결과 형식

| 무엇 | 어디 | 만드는 법 |
|---|---|---|
| 매일 업무일지 | `docs/work-log/daily/날짜.md` | `python3 scripts/make_work_log.py daily 2026-12-14` |
| 주간 결과(봇별 요약) | `docs/work-log/weekly/연도-W주.md` | `python3 scripts/make_work_log.py weekly 2026-12-14` |
| 오늘 현황(실시간) | AI 오피스 "오늘 업무" 탭 | `scripts/plan_update.py` 후 snapshot |

일지는 `docs/work-plan/daily_assignments.json` 에서 만든다. 손으로 고치지 않는다(고치려면 `plan_update.py`).
**매일 저녁 총괄이 일지를 만들고 커밋한다.** 주간은 금요일(또는 마지막 근무일)에.

## 검수 결과 한 건의 형식 (봇이 `plan_update.py` 에 남기는 것 + 이슈 댓글)
1. **판정** PASS / FAIL / UNVERIFIED(무엇을 못 봤는지) — 검증한 **SHA** 를 붙인다. 코드·테스트만 보고 PASS 금지.
2. **어디서**: 화면/폭(360·390·430), 비로그인/로그인, 사이트 주소.
3. **증거**: 캡처 1~3장(`docs/evidence/날짜-봇/`), 이슈 번호.
4. **FAIL 이면** 새 이슈(증상·파일·함수·SHA) 한 줄 링크. 고치는 건 구현 담당 1명만.
5. **인수인계 문서에 물어본 횟수와 막힌 곳** (`asked=`, `gap=`) — 다음 날 문서를 고치는 재료.
6. 이슈 닫기는 대표님이 폰에서 확인한 뒤.

## 읽는 문서는 이것만
`CLAUDE.md` → 오늘 일지 → `docs/HANDOVER_봇_업무지시.md`. 나머지(체크리스트·검사기준·검수표·STATUS)는 일지·이슈가 링크하는 것만 연다.
