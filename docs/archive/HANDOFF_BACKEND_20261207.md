# 백엔드 "UI만 있고 가짜" 6건 — 수정 인수인계 (2026-12-07)

> 코드 전용 풀스택 검수(검사기준 docs/OOMU_풀스택_검사기준.md) 결과. 근거는 전부 파일:줄.
> 작업 브랜치 `ccr-9c2eeed1-zvm9vo`. main은 대표 "배포" 지시 때만. 백엔드 보호구역(lib/services·auth·R2·DB스키마·firestore.rules) 변경 시 대표 승인.

## ⛳ 대표 상시 지시 (다시 묻지 말 것 — 재확인 금지)
1. **사진은 Cloudflare(R2)에만 올리고 Firestore에는 URL(경로)만 저장.** 파이어베이스에 사진 원본/base64 저장 절대 금지. (모임 커버 완료 2026-12-07. 프로필·채팅·커뮤니티 사진도 같은 규칙으로 점검 필요)
2. **가짜/하드코딩 데이터는 "삭제"가 목표가 아니라 "실데이터 연결"이 목표.** 대표가 모임장·지도·채팅 등을 **육안 검수**할 수 있어야 하므로, 실제 Firestore/네이버 데이터에 연결한다. 가짜 시드 데이터는 **스토어 제출 직전에만** 제거.
3. **채팅 내용 삭제는 "삭제한 그 유저 화면에서만" 반영**(soft hide). 현재는 작성자 전체삭제라 미구현 → per-user hide 필요.
4. **우선순위: 급한 것(실연결·규칙위반) 먼저, 쉬운 것 먼저 아님.**
5. 프로필 동기화(닉네임·사진 변경이 과거 글·댓글·채팅·모임에 반영) — 계속 미뤄졌음. 반드시 처리.

## 수정 순서 (쉬움→큼)

### ✅ 완료: 모임 사진 Cloudflare-only (2026-12-07)
- `oomu_host_screen.dart:332-343` R2 실패 시 base64/로컬경로 폴백 제거 → http URL만 커버로 저장, 실패 시 저장 중단+안내. analyze 에러 0.

### ✅ 완료: 채팅 삭제 per-user 숨김 (2026-12-07)
- 상시지시 3번. 하드삭제(모두 사라짐) → soft hide(삭제한 사람 화면에서만).
- `chat_repository.dart` deleteMessage: `msgRef.delete()` 제거 → `deletedFor` 배열에 내 uid arrayUnion. messages 스트림에서 deletedFor에 내 uid 있으면 필터.
- 규칙 변경 없음(firestore.rules:233 작성자 update 허용, 삭제 버튼은 내 메시지에만). 사진 R2 원본·lastMessage 미리보기 안 건드림(상대 계속 봐야 함).
- 확인창 문구 '내 대화방에서만 사라져요. 상대방에게는 계속 보여요.'. test 146 통과.
- 참고: chat_repository.dart의 foundation·r2_storage import는 사용자 규칙(import 삭제 금지)에 따라 유지 → unused_import 경고 2개(무해, CI `--no-fatal-warnings`).

### 🟢 1. 모임 사진 폴백 제거 (규칙 위반, 최우선)
- 증상: R2 업로드 실패 시 base64 Data URL을 Firestore `imageUrl`에 직접 저장
- 위치: `lib/screens/oomu_host_screen.dart:333-353`
- 고칠 법(백엔드 안 건드림): catch 블록에서 `toCompressedDataUrl` 저장 경로 삭제 → 업로드 실패 안내(OomuSheet/토스트) 후 저장 중단. R2 서비스(`r2_storage_service.dart:464`)는 이미 막고 있으니 화면 우회만 제거.

### ✅ 완료: 홈 "오늘 번개" + 스팟 화면 실데이터 연결 (2026-12-07)
- 상시지시 2번(가짜 삭제 아님, 실데이터 연결). 홈 캐러셀/스팟 목록을 실제 Firestore 모임으로.
- `oomu_home_screen.dart`: `_realLightningSpots()` 추가 — `_loadedMeetups`를 메인 피드와 같은 `_matchesFilters`(지난모임 제외·오늘번개·차단)로 걸러 캐러셀에 공급. 탭 시 진짜 모임 상세(`OOMUDetailScreen(_meetupForDetail)`). 실제 번개 없으면 섹션 자동 숨김.
- `oomu_spot_screen.dart`: `SoSoSpotScreen(initialSpots)` 추가, '더보기'가 실 spots 전달(`home_lightning_section.dart:88`). 하드코딩은 `_sampleSpots`로 보존(null 폴백, 캐러셀 경로는 항상 실데이터).
- 하드코딩 목록(`_liveSpots`·`_yeosuLiveSpots`·`_sampleSpots`)은 **스토어 제출 직전 삭제**(코드에 TODO 표기). analyze 0, test 146.

#### (구) 2. 홈 "오늘 번개" 상단 하드코딩 제거
- 증상: 동네명만 바꾼 가짜 spot 3종
- 위치: `lib/screens/oomu_home_screen.dart:194` → `RegionalBotMeetupService.getLiveLightningSpotsForLocation`(`lib/services/regional_bot_meetup_service.dart:61-137`)
- 고칠 법: 실제 meetups 쿼리(오늘·번개 카테고리)로 교체, 없으면 섹션 숨김/Empty State. 서비스 함수 수정은 백엔드 영역이라 대표 승인 후.

### 🟢 3. 번개 스팟 화면 하드코딩 제거
- 증상: `_spots` 완전 하드코딩(assets·샘플 호스트)
- 위치: `lib/screens/oomu_spot_screen.dart:37-95`
- 고칠 법: Firestore meetups 연결 or 화면 진입 숨김(현재 쓰이는지 라우팅 확인 먼저).

### 🟡 4. 채팅 안 읽은 수 미구현
- 증상: `chat_screen.dart:420`에서 `unreadCount` 읽기만, 쓰는 코드 전무 → 항상 0
- 고칠 법: 메시지/룸에 per-user `lastReadAt` 추가 → 안읽음 집계. 데이터 모델 추가라 백엔드 설계 필요.

### ◻ 5. 프로필 동기화 — 1차 완료(내 콘텐츠), 남의 콘텐츠는 보류
- **방식 결정:** 과거 글 일괄수정(쓰기 폭증·백엔드) 대신 **표시 시점 참조**. 단 "그 작성자가 현재 로그인한 나"일 때만 globalData 최신값 사용 → **추가 조회 0, 무료 요금제 안전.**
- **완료(2026-12-07):** `lib/widgets/live_profile.dart`(신규 헬퍼 LiveProfile.name/avatar/isMine). 적용: 홈 커뮤니티 목록 작성자(이름·사진), 글 상세 작성자(이름; 사진은 기존 처리), 댓글 작성자(이름; 사진 기존), 채팅 말풍선 보낸이(이름·사진 5곳). → **내 프로필 바꾸면 내 과거 글·댓글·채팅에 반영됨.** analyze 0, test 146.
- **남은 것(보류):** 남이 프로필 바꾸면 그 사람 과거 글이 즉시 바뀌는 건 아직 안 됨(그 사람 저장 복사본 표시). 모임 호스트 표시도 미적용. 이건 users 문서 조회+캐시(읽기비용) 또는 변경 시 팬아웃(쓰기·백엔드) 필요 → 대표와 방식 결정 후.

#### (구) 5. 프로필 동기화 (복사저장 구조) — 설계 먼저
- 증상: 닉네임·사진을 작성시점 복사 저장 → 프로필 바꿔도 과거 글·댓글·채팅·모임 호스트 안 바뀜
- 위치: 글 `community_post_create_screen.dart:224-227`, 댓글 `community_post_detail_screen.dart:208`, 채팅 `oomu_chat_room_screen.dart:160`, 호스트 `oomu_host_screen.dart:628-631`
- 결정 필요: (A) 표시 시 users 문서 참조(실시간 일관, 쿼리비용↑) vs (B) 프로필 변경 시 과거 문서 일괄 갱신(마이그레이션). 검사기준 8번 핵심.

### 🔴 6. 장소 검색 — 네이버 로컬 API 미연동
- 증상: 네이버 로컬검색 REST 호출 안 함, 내장 하드코딩 카탈로그 + Firestore 크롤링본만 토큰 매칭
- 위치: `lib/services/naver_map_service.dart:624-668`
- 고칠 법: 네이버 로컬검색 API 프록시(Cloudflare Worker) 구축 필요. 백엔드 작업.

## 정상 확인된 것(손댈 필요 없음)
모임 개설 저장, 신청·승인·정원·모임장 알림·권한, 네이버 지도 렌더(웹), GPS 거리계산, 프로필 users 저장, 채팅 실시간·사진, 커뮤니티 글 CRUD·좋아요(연타/음수 안전), 발견 외부 API.

## 부차 관찰
- 차단/신고: 서버 쿼리 필터 아님, 클라이언트 `globalData.isTargetBlocked`로 숨김(즉시 숨김은 됨).
- 댓글 수: 홈 목록은 라이브 카운트라 정확, 단 post 문서 `comments` 필드는 서버 증가 안 됨(저장값 신뢰 불가).
- 봇 매일 생성: 앱측 비활성, GitHub Actions 예약작업 의존(refresh_bot_dates.yml, FIREBASE_SERVICE_ACCOUNT_JSON 시크릿 필요).

## CI/배포 현황(2026-12-07)
- Branch CI 빨간불 원인=옛 문서 테스트 이메일 노출 3건 → 가림 완료(`72e05a2`), 다음 실행부터 초록.
- 오늘 작업 전부 브랜치에만 있음(main 11/28, Vercel 프리뷰 미배포). 배포는 대표 "배포" 지시 때 main 머지로.
