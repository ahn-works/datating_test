# 백업 2026-12-08 — 대표님 PC 정보 + C10·C3·C14 수정본

다른 채팅(클라우드 세션)은 대표님 PC(`C:\Users\DT4\Downloads\oomu_app`)를 볼 수 없다. 그래서 PC 에서만 확인되는 사실과, 아직 main 에 넣지 않은 수정 코드를 여기에 올려 둔다.

> **이 폴더는 앱 코드가 아니다.** `lib/`·`test/` 는 바뀌지 않았다. 대표님 화면(github.io)도 그대로다.
> 체크리스트 규칙대로: 실측한 것만 [x], 못 본 것은 (미검증).

---

## 1. `local_pc/` — 대표님 PC 에서만 볼 수 있던 것

| 파일 | 내용 |
|---|---|
| `local_pc/pc_git_evidence.txt` | PC 에서 직접 돌린 git 명령 **원문 출력**(HEAD·브랜치·status·stash·origin/main·지도 파일 이름), 로컬 전용 파일 목록(이름·유무만) |
| `local_pc/gemini_project_docs/` | PC `oomu_app/.gemini/` 의 프로젝트용 단일 문서 12개(체크리스트 **D8**). PC 원본과 내용 해시 12/12 일치 확인 |

요약 (실측, 근거는 `pc_git_evidence.txt`)
- [x] PC HEAD = `0c6f2d36`(브랜치 pc-sync-1127, 11/27 16:17 KST), 안 올라간 커밋 0, 수정 중 추적 파일 0, 스태시 0
- [x] `0c6f2d36` 은 깃허브 main `85167087` 의 조상 — 깃허브가 132커밋 앞섬 → **PC 에서 가져올 코드 없음**
- [x] PC 에 `android/key.properties`·`*.jks` **없음**, `google-services.json`·`.env` 있음(미추적) — 체크리스트 **B0-1·D4** 와 일치
- [x] PC 의 `scripts/seed_meetups.py` 는 84행 문법 오류(옛 판). 깃허브 판은 통과(**C5**)
- 올리지 않은 것: `.env`, `google-services.json`, DB 백업, 슬랙 대화 JSON, `scratch/` 스크립트 36개, `antigravity_*.md` 4개 — 시크릿·개인정보 가능성. 목록만 `pc_git_evidence.txt [7]` 에 있다.

D8 문서를 읽을 때 참고 (내용은 안 고쳤다)
- 문서들이 가리키는 `docs/OOMU_UI_GUIDE.md`, `OomuUiHelpers.bgWarmIvory` 등은 **지금 레포에 없는 옛 기준**이다. 현재 기준은 `docs/OOMU_DESIGN_SYSTEM.md`·`lib/ui/oomu_tokens.dart`.
- 예시 코드에 하드코딩 색(`Color(0xFF…)`)·장식 이모지(🔥⚖️💬)·`pushNamed`(앱에 이름 라우트 없음)가 들어 있다. **그대로 옮기면 안 된다.** 아이디어(정산 계산서, 매너온도 게이지, 아이스브레이킹 게임, 안심 귀가 타이머 등)만 참고.
- `rules/ui_checklist_workflow.md` 는 "100% 완료" 같은 진행률을 쓰라고 하는데, 지금 체크리스트 규칙 1(진행률 숫자 금지)과 **반대**다. 따르지 않는다.

---

## 2. `fix_C10_C3_C14/` — 아직 main 에 안 넣은 프론트 수정

| 파일 | 내용 |
|---|---|
| `fix_C10_C3_C14/설명.md` | 원인·고친 곳(파일:줄)·안 고친 것과 이유·검증 기록 |
| `fix_C10_C3_C14/OOMU_C10_C3_C14_fix.patch` | `git am` 용 패치. main `85167087` 에 충돌 없이 적용 확인 |
| `fix_C10_C3_C14/files/…​.dart.txt` | 바뀐 파일 11개 전체 사본. `flutter analyze` 가 이 폴더를 읽어 CI 가 깨지지 않게 끝에 `.txt` 를 붙였다 |

무엇을 고쳤나 (한 줄씩)
- **C10** 딥링크로 연 상세에서 뒤로가기가 무반응 → 공용 `oomuBack()`: 돌아갈 화면이 있으면 pop, 없으면 홈 탭으로. 14곳 적용
- **C3** DB 비었을 때 홈의 "모임 열기" 버튼이 원래 무반응(`pushNamed('/host')` — 앱에 그 라우트가 없음) → 개설 화면 직접 열기. 지도 목록은 로딩·오류·0건을 "필터 결과 없음"과 구분
- **C14** 채팅 목록 시간이 늘 "방금"(저장되지 않는 `lastTime` 을 읽음) → `updatedAt` 으로 표시

상태
- [ ] `flutter analyze` / `flutter test` (미검증: 만든 세션은 Flutter 를 설치할 수 없는 환경이었다)
- [ ] 실제 화면 확인 (미검증)
- `lib/services/`·`firestore.rules`·고정(FREEZE) 파일은 건드리지 않았다

적용 방법 (Flutter 가 있는 세션에서)
```bash
git checkout -b fix/c10-c3-c14-frontend
git am backup/2026-12-08/fix_C10_C3_C14/OOMU_C10_C3_C14_fix.patch
/home/user/sdk/flutter/bin/flutter analyze
/home/user/sdk/flutter/bin/flutter test
git checkout pubspec.lock
```
통과하면 main 에 머지 → github.io 자동 배포. 그 뒤 대표님 폰 확인까지 끝나야 체크리스트 C10·C3·C14 를 체크한다.
