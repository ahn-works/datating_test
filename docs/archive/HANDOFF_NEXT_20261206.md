# 다음 세션 인수인계 (2026-12-06)

> 읽는 순서: **이 문서 → `docs/HANDOFF_NEXT_20261203.md` → 체크리스트**.
> 작업 브랜치 `ccr-9c2eeed1-zvm9vo`. main 은 대표 명시적 "배포" 지시 때만.

## 1. 이번 세션에 끝낸 것(커밋·푸시 완료)
- `4a939fd` 지도(발견) 카테고리 필터 칩 이모지 제거(⚡🎨🏃☕🍷🍽️) + 홈 섹션 소제목 잘림(#83) + 목록 카드 분류 아이콘 강화(#84)
- `63087b1` 스토어용 이용약관 공개 웹 페이지 `web/terms.html` 추가(출시 계획 §3 개발 담당 3종 URL 중 누락분)
- `flutter analyze` 에러 0건(info unnecessary_const 는 기존부터), `flutter test` 146개 통과. 기존 onTap/Stream/props/import 삭제 없음.

## 2. #85 / #86 처리 결과 (12/06~07 대표 결정·수정)
- **#85(row91) 날짜·시간 표기**: 대표 결정 = **A. 현행 유지(시안 D)**. 큰 카드 날짜칩/목록 인라인 배치 차이는 의도. 코드 변경 없음.
- **#86(row92) 봇 모임 시간 — 해결**: 진단 결과 봇 모임 18개 전부 날짜가 **과거(12/2~12/6)** 였음(오늘 12/7). admin 액세스 토큰(대표 승인, `firestore.googleapis.com` 네트워크 시크릿)으로 **다가올 주(12/9~12/13)로 롤포워드** 적용. 시간은 KST 정상(퇴근후 번개=오후 8시 등), date↔scheduledAt·홈↔상세 **실측 일치 확인**.
  - 주의: 롤포워드는 **정적 데이터라 다음 주면 또 지남**. 재발 방지로 `scripts/refresh_bot_meetup_dates.py`(멱등) + `.github/workflows/refresh_bot_dates.yml`(매일 06:17 KST) 커밋. **main 병합 + `FIREBASE_SERVICE_ACCOUNT_JSON` 시크릿** 등록 시 자동 활성.
  - 참고: Playwright 컨테이너는 시간대가 UTC라 캡처 시 시간이 9시간 어긋나 보임 → 검증은 `timezoneId:'Asia/Seoul'` 로 띄워야 실제 폰과 같음.

## 3. 스토어 출시 준비 — 지금 개발이 할 수 있는 것 / 대표가 막고 있는 것
출시 계획표(`docs/OOMU_출시_계획표.md`) 기준. 현재 26%.

**개발이 바로 할 수 있는 것(일부 착수)**
- [x] 이용약관 웹 페이지(`web/terms.html`) — 이번 세션 완료. 세 URL = `privacy.html` · `delete_account.html` · `terms.html` 모두 존재(다음 빌드 때 `build/web` 자동 포함).
- [ ] 디자인 토큰 치환(색 428·글자 423·모서리 225곳) — §4 4단계. 범위 크고 회귀 위험 → 화면 단위로 쪼개 대표 승인받고 진행 권장.
- [ ] 보안 규칙 테스트(비로그인·본인·타인) 문서화.

**대표가 막고 있는 것(개발 혼자 불가)**
- Google Play / Apple 개발자 계정 가입, Mac 유무(iOS 빌드 방식), Android 업로드 키(keystore) — 서명 키 없으면 제출용 AAB 불가.
- `FIREBASE_SERVICE_ACCOUNT_JSON` Secret, 테스트 계정 3개(A·B·C), 위치기반서비스사업 신고 여부, 봇 표시 방식 결정.
- 저작권 자산(포스터·움짤·AI 인물) 출처 확인.

> 주의: 약관/방침 웹 페이지는 **법적 최종본이 아니라 표준 템플릿**. 대표 또는 법무 검토 후 확정.

## 4. 작업 규칙(요약) — 이전 핸드오프 §4와 동일
- `/home/user/sdk/flutter/bin/flutter` (analyze/test 뒤 `git checkout pubspec.lock`).
- 실측: `flutter build web --release --base-href /datating_test/` → Playwright 로 로컬빌드 route. 드라이버·토큰 스크립트는 세션 스크래치 폴더(새 세션은 재생성).
- test11 현재 동네 '영등포구 신길동'. 확인 때 바꾸면 되돌릴 것. 비밀번호는 저장소·메모·보고서에 쓰지 말 것.
- 체크리스트 상태 칸은 독립 검수 에이전트만 수정. 새 문제는 행 추가.
