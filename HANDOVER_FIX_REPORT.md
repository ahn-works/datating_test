# HANDOVER_FIX_REPORT - 연동 결함·디자인 인수인계 (기준 main `b61276b`, 2026-12-30)

다른 에이전트가 질문 없이 고칠 수 있게 쓴 문서다. 상태의 기준은 GitHub Issues(#1 주 작업개요)이고, 이 문서는 그날의 검수 결과를 옮긴 것이다. 새 사실이 나오면 이슈의 복구 요약 댓글을 먼저 고친다.

## 0. 읽는 법과 검증 수준 (먼저 읽는다)

- 판정은 **코드 추적**이다. 앱을 실제로 돌려 본 것이 아니다. 이 컨테이너는 Firestore 실시간과 Firebase 로그인을 돌릴 수 없다(`docs/STATUS.md`). 그래서 "정상"은 전부 "정상(코드상)"이고 화면·데이터 실측은 `UNVERIFIED(실행 필요)` 다.
- 14개 도메인은 검수 에이전트(`oomu-auditor`, 읽기 전용)가 약 45개 파일을 열어 추적했다. 주 Claude 가 가장 영향이 큰 6건을 같은 SHA 에서 다시 확인했다: 채팅 `unreadCount` 를 쓰는 코드가 없음, 신고한 글 숨김이 메모리에만 있음, 마이페이지 '내가 쓴 댓글' 이 `comments` 가 List 일 때만 읽음, 신청 취소 코드가 없음, 가입 화면에 카운트다운 타이머가 없음, 글 수정이 `initialPost` 전체를 다시 씀. 나머지 항목은 검수 에이전트의 추적 결과이며 다시 확인하지 않았다(표의 "확인" 칸에 구분).
- 못 읽은 곳: `workers/oomu-upload/worker.js`, `firestore.rules` 앞부분, `functions/app.js` 의 네이버·카카오 인증·연락처 구간, 채팅 모달·시스템 카드·채팅방 본문(검색만 함), `docs/CHECKLIST.md`, `test/` 내용, CI yml 전체.
- 디자인 20항목 전수 재검수는 이번에 새로 돌리지 않았다. 4장의 숫자는 정규식 근사치다.
- 이 문서에는 비밀값·개인정보를 쓰지 않는다(저장소는 공개).

## 1. 백엔드 보호구역 (바꾸려면 커밋 메시지에 `[approved: 이유]` + 대표님 승인)

CI `scripts/guard.sh` 가 막는 범위(정규식): `^(lib/services/|firestore\.rules$|scripts/firestore\.rules$|storage\.rules$|functions/|workers/)`

| 구분 | 파일 | 건드리면 안 되는 이유 |
|---|---|---|
| 서비스 | `lib/services/` 10개: `ai_service`, `auth_service`, `chat_repository`, `community_like_service`, `discovery_api_service`, `meetup_application_service`, `naver_map_service`, `r2_storage_service`, `regional_bot_meetup_service`, `solapi_sms_service` | 인증·세션·DB 쓰기·R2·문자가 모두 여기 있다 |
| 규칙 | `firestore.rules`, `scripts/firestore.rules`, `storage.rules` | 권한은 클라이언트가 아니라 규칙에서 막는다 |
| 서버 | `functions/` (`app.js`, `server.js`, `index.js`, `account_deletion.js`, `api/index.js`, `test/*`) | 라이브 서버(Vercel) 코드 |
| 워커 | `workers/oomu-upload/` (`worker.js`, `wrangler.toml`) | 사진 업로드 |

`functions/app.js` 의 라우트: `/api/sms/send`, `/api/sms/verify`, `/api/phone/claim`, `/api/auth/find-email`, `/api/auth/naver`, `/api/auth/kakao`, `/api/r2/sign-upload`, `/api/contacts/*`, `/api/naver/places`, `/api/naver/geocode`, `/api/v1/tags/crowdsourced`, `/api/v1/profile/verify-gps`, `/api/account/delete`, `/health`. 함수: `requireUser`, `isPhoneTakenByOther`, `claimPhone`, `consumePhoneCode`, `ensureNaverUser`, `syncContactBlocks`, `verifyGps`.

**고정(FREEZE, 2026-11-30)**: 사진 업로드·표시·삭제. `scripts/feature_freeze.json` 의 `lib/services/r2_storage_service.dart`, `workers/oomu-upload/worker.js`, `workers/oomu-upload/wrangler.toml`, `lib/utils/image_compressor.dart`, `image_compressor_stub.dart`, `image_compressor_web.dart`, `test/r2_storage_test.dart`. 해제는 대표님 승인 + 커밋 메시지 `[freeze-unlock: 사진...]`.

**정규식 밖이지만 서버·배포와 직결(CI 가 못 막으니 사람이 지킨다)**: 루트 `api/index.js`(functions/app.js 를 그대로 서빙), `vercel.json`, `firebase.json`, `firestore.indexes.json`, `lib/utils/server_config.dart`. 앱의 서버 주소는 작업 브랜치 `ccr-9c2eeed1-zvm9vo` 에 묶인 Vercel Preview 별칭이다. **이 브랜치를 지우면 문자·소셜 로그인·장소검색이 죽는다.** 이 브랜치에 push 하면 라이브 서버가 바로 바뀐다. 서버를 고칠 때는 main 의 파일을 통째로 덮지 말고 최소 패치만 한다(라이브와 main 의 `functions/app.js` 가 다르다).

**다른 규칙**
- 훅 `.claude/hooks/guard-edit.sh`: `lib/services/` 편집, 고정 파일, 기존 `onTap`·`StreamBuilder`/`.snapshots()`/`StreamSubscription`·`import` 줄 삭제, 장식 이모지를 막는다.
- UI 를 고칠 때 기존 `onTap`·Stream·props·상태변수·import 를 한 줄도 지우지 않는다.
- SMS 인증 발송은 작동 확인됨(재작업 금지). 이 문서의 SMS 항목은 앱 화면 쪽 보강뿐이다.
- 화면(디자인)을 바꾸는 일은 시안 2~3안을 대표님께 먼저 보이고, 고른 뒤에만 코드로 옮긴다.

## 2. 14대 기능 상태표 (기준 `b61276b`, 코드 추적)

판정 말: **정상** / **연결끊김**(코드는 있으나 저장·읽기가 끊김) / **UI만 존재**(눌러도 저장 안 됨) / **필수기능 누락**(화면에 있어야 할 기능이 없음). "확인"은 주 Claude 재확인 여부.

| # | 도메인 | 판정 | 근거 (파일·함수) | 확인 | 못 본 것 |
|---|---|---|---|---|---|
| 1 | SMS 인증 | 필수기능 누락(가입·프로필 화면 타이머), 나머지 정상(코드상) | 형식검증은 앱 `solapi_sms_service.sendVerificationCode` 가 `010\d{8}`, 서버 `/api/sms/send` 는 010 으로 시작하는 10~11자리(서로 조금 다르다). 쿨다운은 서버만(30초, 일 10회). 앱은 429 를 일반 문구로만 보이고 버튼을 막지 않는다. 카운트다운은 `login_screen` `_startFindEmailTimer`(이메일 찾기)에만 있고 가입(`_sendSignupPhoneCode`·`_verifySignupPhoneCode`)·`PhoneVerificationField` 에는 없다. SMS 자체는 세션을 만들지 않는다: 세션은 `signUpWithEmail` 뒤 `/api/phone/claim` 으로 번호를 묶는다. | 타이머 없음 확인 | 가입 화면 verify 실측 없음(STATUS 도 미실측) |
| 2 | 중복가입 검증 | 정상(코드상), 약점 3 | 서버 `isPhoneTakenByOther`, `claimPhone`(트랜잭션 `phone_claims`). 가입 화면은 409 에 토스트. 기존 유저는 `main.dart` `_AuthGate` 가 프로필 완료면 홈, 아니면 `ProfileSetupScreen`. 약점: (1) `isUserProfileComplete` 가 4초 타임아웃·예외에 false 를 돌려 느린 망에서 기존 유저가 프로필 설정으로 갈 수 있음 (2) `signUpWithEmail` 은 번호 묶기에 실패해도 계정을 만듦 (3) `isPhoneVerified` 는 앱이 직접 쓰는 값이고 규칙이 보호하지 않음 | 아니오 | 실제 가입 흐름, 구글·네이버 가입의 번호 인증 순서 |
| 3 | 프로필·닉네임·아바타 전역 일치 | 필수기능 누락(타인이 바꾼 값 미반영) | `profile_edit_screen` 은 `users/{uid}` 문서 하나만 쓴다. 글·댓글·채팅은 작성 시점의 이름·사진을 복사 저장한다. `live_profile.dart` `LiveProfile` 은 '나'일 때만 최신값을 쓰고(글 상세·홈 커뮤니티·채팅방), 남이 바꾼 값은 옛 복사본이 보인다. 모임 멤버(`oomu_detail` `_memberUserDocs`)·`user_profile_screen` 은 users 문서를 직접 읽어 일치. 마이페이지는 `globalData` | 아니오 | 계정 두 개로 바꿔 보기 |
| 4 | 좋아요 1인 1회 | 정상(코드상) | `community_like_service.setCommunityLike` 트랜잭션. 규칙 `ownLikeChange()` 가 중복·타인 변경을 막음. `like_tap_guard` 가 연타 잠금·0 미만 방지. 비로그인은 `promptLogin`. 상태는 `likedUserIds` 에서 만들어 새로고침 뒤에도 유지 | 아니오 | 실기기 연타·새로고침 |
| 5 | 게시물 CRUD + 필터 | 정상(코드상), 결함 4 | 생성은 `community_posts` set(R2 URL 만, category 변환). 필터는 `home_community_section` 에서 category 문자열 비교. 결함: (1) 수정 `_submit` 이 `...initialPost` 전체(likes·likedUserIds·comments·commentList 포함)를 다시 씀 -> 그 사이 달린 좋아요·댓글을 옛 값으로 덮을 수 있음(코드 추정, 재현 못 함) (2) 삭제해도 comments 하위 문서가 남음 (3) 수정 화면에서 카테고리를 못 바꿈 (4) 목록이 `community_posts` 전체를 limit 없이 구독 | (1) 확인 | 실제 쓰기·수정 실행 |
| 6 | 댓글 수 동기화 | 정상(코드상), '내가 쓴 댓글' 탭은 연결끊김 | `commentCount` 필드가 없다. 댓글은 하위 컬렉션에만 쓰고 글의 `comments`(숫자)는 0. 홈 목록은 글마다 comments 스트림 개수, 상세는 스트림, 인기는 `.count()`. 결함: `my_page_screen` '내가 쓴 댓글' 탭은 글 문서의 `comments` 가 List 일 때만 읽는데 실제는 숫자라 항상 빈다. '내가 쓴 글'은 닉네임으로도 매칭해 동명이인이 섞일 수 있다 | 댓글 탭 확인 | 실시간 실측 불가 |
| 7 | 모임 참여·마감·승인 | 필수기능 누락(신청 취소·탈퇴) | 신청은 `request()` 트랜잭션에서 정원·마감·중복 검사 후 applications 생성, 호스트 알림. 승인 `decide()` 가 meetups·chatRooms·applications 를 한 트랜잭션으로 쓰고, 알림은 트랜잭션이 끝난 뒤 따로 만든다(실패하면 조용히 넘어감, 12번 행 참고). 신청자용 취소·탈퇴가 없다: `meetup_participation_action` 은 pending 이면 비활성 버튼뿐이고, 규칙도 applications delete 는 admin 만, meetups update 는 호스트만. 거절 뒤 재신청도 규칙상 막힘 | 취소 코드 없음 확인 | 정원 경계 실행 |
| 8 | 채팅 실시간·안읽음 | 필수기능 누락(안읽은 수). 수신·마지막 메시지는 정상(코드상) | `chat_repository` 의 rooms/messages/room 은 `snapshots()`. `send` 가 메시지와 `lastMessage`·`updatedAt` 을 한 트랜잭션으로 씀. `chat_screen` 이 `room['unreadCount']` 를 읽지만 **쓰는 코드가 lib·functions·규칙 어디에도 없어 항상 0**. 규칙은 방장(hostUid)은 모든 필드를, 일반 참여자는 lastMessage·updatedAt 만 바꿀 수 있다(나가기는 participants·leftUserIds·updatedAt 경로가 따로 있음) | 쓰는 코드 없음 확인 | 실시간 수신 실행 |
| 9 | 사진 R2 영구 URL | 정상(코드상, FREEZE) | `r2_storage_service.uploadImageBytes` 가 Worker 에서 presign 을 받아 PUT 하고 `publicUrl` 만 반환. 실패하면 `R2UploadFailedException`, DB 에 base64 를 쓰지 않음. 글·모임·프로필·채팅에서 호출. `functions/app.js` `/api/r2/sign-upload` 는 앱이 안 쓰는 중복 경로 | 아니오 | 실기기 업로드·삭제, Worker 응답 |
| 10 | 동네 설정 <-> 피드·지도 | 정상(코드상) | `globalData.userLocation` 하나를 홈과 `explore_map_screen` 이 같이 씀. 변경은 `users.location` 저장, 로그인 시 복원. 게스트는 서교동 기본값을 메모리에만. 미세 결함: 저장 쓰기를 await 없이 try/catch 로 감싸 실패가 조용히 사라짐. 지도 핫스팟은 하드코딩 프리셋 | 아니오 | 실제 지도 표시 |
| 11 | 신고·차단 즉시 숨김 | 차단은 정상(코드상). **신고 숨김은 연결끊김** | 차단은 `user_states.blockedUids` 저장, 홈·상세·채팅·모임·마이페이지가 `isTargetBlocked` 로 거름. 신고 `submitReport` 는 `reports` 에 add 하고 `hiddenPostIds` 에는 메모리로만 넣는다. `hiddenPostIds`·`reportHistory` 는 저장·로드 코드가 없어 새로고침하면 신고한 글이 다시 보이고 신고 내역도 사라진다 | 메모리만 확인 | 실행 |
| 12 | 알림 생성 -> 이동 -> 읽음 | 모임 신청·승인 2종만 정상(코드상). 그 밖은 필수기능 누락. 알림 설정 토글은 UI만 존재 | 생성은 `meetup_application_service` 가 `meetup_request`·`meetup_decision` 만 클라이언트에서 쓰고 규칙도 이 2종 + admin 만 허용. 댓글·좋아요·채팅 알림은 생성 경로가 없다(푸시도 없음, `firebase_messaging` 없음). `notification_screen` 탭은 `read=true` 로 갱신하고 `OOMUDetailScreen(meetupId)` 로 이동. 알림 생성 실패는 빈 catch. 내 페이지 알림 토글(`notificationSettings`)은 메모리뿐. 목록은 orderBy 없이 limit(50) | 아니오 | 실행 |
| 13 | 검색·찜 | 찜은 정상(코드상). 검색은 필수기능 누락(범위) | 찜은 `toggleFavorite` 가 `users.savedMeetupIds` 를 쓰고 실패 시 되돌림. 복원은 `take(30)` 이라 30개 초과분이 안 보임. 검색은 홈 검색바 -> `ExploreMapScreen` 에서 meetups 최신 20개(`limit(20)`)만 제목·장소로 클라이언트 필터. 오래된 모임·커뮤니티 글·사람 검색은 없음 | 아니오 | 실행 |
| 14 | 세션 유지·비로그인 유도·에러 토스트 | 정상(코드상), 한계 있음 | 세션은 `main.dart` `authStateChanges` + `_AuthGate` 로 복원. 비로그인 유도 `promptLogin` 은 상세·홈 커뮤니티·모임·프로필·북마크에 적용. 글쓰기는 스낵바만, 알림 화면은 로그인 버튼 없이 '둘러보기'만. 에러는 화면별 스낵바이고 전역 오프라인 감지(connectivity)는 없다. `lib/services`·`lib/utils` 에 `catch (_) {}` 빈 catch 가 약 35곳(auth_service 8, discovery_api 6, global_data 4 등) | 아니오 | 쓰기 규칙 거부 시 토스트 |

**요약**: 정상(코드상) 7개(2·4·5·6·9·10·14, 이 중 2·5·6·14 는 결함이 따라붙음), 필수기능 누락 6개(1·3·7·8·12·13, 각각 일부), 연결끊김 1개(11 의 신고 숨김, 6 의 댓글 탭), UI만 존재 1건(12 의 알림 설정 토글).

## 3. 연동 결함 수정 지침 (백엔드를 안 건드리는 방법 우선)

각 항목은 이슈 1개 = 세션 1개로 간다. 이슈가 아직 없으면 먼저 등록한다(증상·파일·함수·기준 SHA·인수조건·보호구역 여부). 고친 뒤 4칸(화면·데이터·백엔드·디자인)을 직접 확인하고, 못 본 것은 `UNVERIFIED`. 화면이 바뀌는 항목은 시안 먼저.

| ID | 도메인 | 고칠 파일 | 원인 | 프론트만으로 고치는 방법 | 보호구역 필요 |
|---|---|---|---|---|---|
| F-01 | 1 | `lib/screens/login_screen.dart`(가입 단계), `lib/widgets` 의 `PhoneVerificationField` | 가입·프로필 화면에 3분 카운트다운과 재요청 잠금이 없고 429 도 일반 문구 | 180초 카운트다운과 30초 재요청 잠금을 화면에 넣고 429 는 "잠시 후 다시" 문구로 구분 | 없음. (죽은 코드 `auth_service.verifyPhoneSmsCodeAndSignIn`·`sendPhoneSmsCode` 는 호출처 0 개라 급하지 않고 지우려면 `lib/services` 승인 필요) |
| F-02 | 3 | `lib/widgets/live_profile.dart`, `community_post_detail_screen`, `home_community_section`, `oomu_chat_room_screen` | 글·댓글·채팅이 작성 시점의 이름·사진 복사본을 보여 줌. 최신값은 '나'만 | `lib/utils` 에 uid -> users 문서 메모리 캐시를 만들고 `LiveProfile` 을 확장해 `authorId`·`senderId` 로 조회. users 읽기는 이미 공개라 규칙 변경 없음(읽기 횟수가 늘어남) | 완전한 정합(서버 팬아웃)은 필요 |
| F-03 | 6 | `lib/screens/my_page_screen.dart`(내가 쓴 댓글 탭) | 글 문서의 `comments` 가 List 일 때만 읽는데 실제는 숫자 | 글별 comments 하위 컬렉션에서 `authorId == 내 uid` 로 조회(글 수만큼 읽기). 내가 쓴 글은 uid 로만 매칭(닉네임 매칭 제거) | 정식(collectionGroup + 규칙 + 색인)은 필요 |
| F-04 | 11 | `lib/utils/global_data.dart` `submitReport`, `syncUserProfileFromFirestore` | `hiddenPostIds`·`reportHistory` 가 메모리뿐 | `user_states`(본인 read/write 허용)에 `arrayUnion` 으로 저장하고 로그인 때 로드. 쓰기 실패는 토스트 + 로그 | 없음 |
| F-05 | 5 | `lib/screens/community_post_create_screen.dart` `_submit` | 수정 저장이 `initialPost` 전체를 merge 로 다시 씀 | 제목·내용·태그·이미지·`updatedAt` 만 쓰도록 필드를 좁힌다. 이슈 #93 이 이 문제를 다룬다(main 미반영·폰 테스트 대기) | 삭제 시 댓글 하위 문서 정리는 규칙상 남의 댓글을 못 지워 서버 필요 |
| F-06 | 7 | `lib/widgets/meetup_participation_action.dart`(버튼), `lib/services/meetup_application_service.dart`(취소), `firestore.rules` | 신청자가 취소·탈퇴할 방법이 없고 규칙도 막음 | 프론트만으로는 불가(규칙과 서비스가 막음). 시안(버튼 위치·확인 시트)을 먼저 정하고 규칙·서비스 승인 후 진행 | **필요** |
| F-07 | 8 | `lib/screens/chat_screen.dart`, `oomu_chat_room_screen.dart`, `lib/services/chat_repository.dart` | `unreadCount` 를 읽기만 하고 쓰는 곳이 없음 | 프론트 대안: 읽은 시각을 본인 `user_states` 에 저장하고 `updatedAt` 과 비교해 '안읽음 점'만 표시. 숫자는 `chat_repository.send` 와 규칙 허용 키 확장이 필요 | 숫자는 **필요** |
| F-08 | 12 | `lib/screens/my_page_screen.dart`, `lib/utils/global_data.dart`; 알림 생성은 서비스·규칙 | 알림은 신청·승인 2종뿐, 설정 토글은 메모리뿐, 푸시 없음 | 설정 토글 저장은 `user_states` 에 저장(프론트만). 댓글·좋아요·채팅 알림 생성은 규칙 type 확장 또는 서버 생성 | 알림 종류 추가는 **필요** |
| F-09 | 13 | `lib/screens/explore_map_screen.dart` | 검색이 최신 20개 안에서만 클라이언트 필터 | 검색어가 있을 때 limit 을 늘리고 동네 조건으로 좁힘. 부분일치 전문 검색은 서버 필요. 찜 복원 `take(30)` 도 함께 점검 | 전문 검색은 **필요** |
| F-10 | 14 | `main.dart`(빌더), 화면별 catch | 전역 오프라인 안내가 없고 서비스 빈 catch 가 약 35곳 | 화면(프론트)의 빈 catch 는 토스트 + 로그로 바꾸고, `main.dart` 에 전역 오프라인 안내를 둔다. 서비스 안의 빈 catch 는 `lib/services` | 서비스 쪽은 **필요** |
| F-11 | 2 | `lib/main.dart` `_AuthGate`, `login_screen` `_navigateHome` | `isUserProfileComplete` 가 예외를 삼켜 느린 망에서 기존 유저가 프로필 설정으로 감 | users 문서를 직접 get 해 '실패(재시도·오류 안내)'와 '프로필 미완료'를 구분 | 그 함수 자체 수정은 **필요** |
| F-12 | 2 | `lib/services/auth_service.dart` `signUpWithEmail`, `firestore.rules` | 번호 묶기에 실패해도 계정이 만들어짐, `isPhoneVerified` 가 규칙으로 보호되지 않음 | 프론트만으로는 불가 | **필요** (대표님 판단 항목) |
| F-13 | 5 | `lib/screens/community_post_create_screen.dart`, `home_community_section` | 수정 화면에서 카테고리 변경 불가, 목록이 limit 없이 전체 구독 | 카테고리 필드를 수정 저장에 포함, 목록에 limit 과 더 보기 | 없음 |
| F-14 | 10 | `lib/utils/global_data.dart`, `lib/screens/oomu_home_screen.dart` | 동네 저장 쓰기를 await 없이 try/catch 로 감싸 실패가 사라짐 | 저장 결과를 기다리고 실패 시 토스트 + 이전 값으로 되돌림 | 없음 |

**제안 우선순위**(대표님이 바꿀 수 있음): F-04(신고가 새로고침에 풀림) -> F-03(항상 빈 탭) -> F-05(#93, 덮어쓰기) -> F-01(타이머) -> F-02(남의 변경 미반영) -> F-07(안읽음 점) -> F-11·F-13·F-14 -> 보호구역 필요 항목(F-06·F-08 일부·F-09 일부·F-10 서비스 쪽·F-12)은 승인을 받은 뒤. 안드로이드 출시가 먼저이므로(#182 추적) 출시에 필요한지는 대표님이 정한다.

## 4. 디자인 수정 지침

### 4-1. 공통 토큰이 정의된 곳과 어긋나는 점
- 토큰: `lib/ui/oomu_tokens.dart`(색 coral `F25767`·surfaceMuted·border, 글자 `fs11`~`fs36`, 굵기 w400~w700, 곡률 `r2`~`r28`·`rPill`, 여백 `s4`·`s6`·`s8`·`s12`·`s16`·`s20`·`s24`·`s32`, `pagePadding` 20·`cardPadding` 16·`sectionGap` 32). 테마는 `lib/ui/oomu_theme.dart`.
- 어긋남: 규칙 문서 `docs/OOMU_DESIGN_SYSTEM.md` 는 간격 4~32·곡률 8/12/16/24·굵기 400/600/700 이라고 하는데, 토큰은 곡률 16종(r2~r28 15개 + rPill)·`w500`·`s6` 을 갖고 있고, 검수 기준의 여백 목록(4·8·12·16·20·24·32·40)에는 40 이 있고 토큰에는 40 이 없다. **정리 기준을 먼저 정해야 한다(대표님 결정 항목).** 기준 없이 숫자를 고치면 서로 되돌리게 된다.
- 기준값(검수 기준): 여백 4·8·12·16·20·24·32·40, 곡률 배지 6/버튼·입력 10~12/카드 16/시트 20~24/아바타 50%, 굵기 400/500/600/700, 코랄은 주요 버튼 1곳 + 활성 탭·하트, 앱바 48~56, 하단탭 56~64 + safe-area, 터치 44 이상(앱 토큰 48), 입력창 48 이상·글자 16 이상, 장식 이모지·네온 그라데이션·진한 그림자·2px 이상 테두리 금지.

### 4-2. AI 티가 남은 곳 (정규식 근사치, 주 Claude 재확인 안 함)
- 장식 이모지: 화면 폴더에는 0줄. 화면에 흘러갈 수 있는 데이터에 51줄(`lib/services/ai_service` 20, `lib/data/oomu_categories` 10, `lib/services/chat_repository` 6, `lib/utils/oomu_ui_helpers` 5, `lib/constants/profile_options` 3). 실제로 화면에 나오는지는 `UNVERIFIED`. `lib/services` 안의 문구는 보호구역이다.
- 그라데이션 20곳: `oomu_intro_illustrations` 5, `oomu_spot_screen` 5, `login_screen` 2, 그 밖 1곳씩(`oomu_discovery_lifestyle_hub`, `interactive_map_popup`, `user_profile_screen`, `profile_edit_screen`, `oomu_my_trips_screen`, `oomu_home_screen`, `oomu_detail_screen`, `event_detail_screen`).
- BoxShadow 35~37곳(세는 방법에 따라 2 차이): `oomu_intro_illustrations` 8, `oomu_spot_screen` 3, `place_search_map_modal`·`oomu_discovery_lifestyle_hub`·`settings_screen`·`my_page_screen`·`login_screen`·`explore_map_screen`·`event_detail_screen` 각 2. 흐림 16 이상은 11~13곳(intro 5, login 2, `application_review_sheet`·`oomu_sheet`·`oomu_glass`·`oomu_spot` 각 1 등).
- 2px 이상 테두리 4곳: `my_page_screen`, `profile_taste_setup_screen`, `profile_edit_screen`, `community_post_create_screen` 각 1.
- 허용 목록 밖 여백 339곳(`s6` 을 허용하면 242곳, 14 가 69·10 이 61·18 이 22). 파일별 상위: `oomu_discovery_lifestyle_hub` 54, `profile_setup_screen` 31, `oomu_spot_screen` 29, `login_screen` 29, `oomu_intro_illustrations` 24, `my_page_screen` 20, `explore_map_screen` 20, `profile_edit_screen` 12, `my_page_sub_screens` 11, `place_search_map_modal` 11.

### 4-3. 화면별 지침
- 공통: 토큰으로만 색·여백·곡률을 쓴다(`scripts/check_design_tokens.py` 가 CI 기준선). 새 하드코딩 숫자를 만들지 않는다. 한 번에 한 화면, 화면마다 시안 -> 대표님 선택 -> 코드 -> `oomu-design-20`·`oomu-ui-check`.
- 소개 화면(`oomu_intro_illustrations`)·스팟(`oomu_spot_screen`): 그라데이션·그림자가 가장 많다. 솔리드 색 + 배경색 차이로 바꾸는 시안부터.
- 로그인(`login_screen`): 그라데이션 2, 그림자 2, 여백 29. 입력창 높이·글자 크기(iOS 줌)도 같이 본다.
- 내 페이지·프로필 편집·취향 설정·글쓰기: 2px 이상 테두리 4곳.
- 이미 대표님 시안 선택을 기다리는 디자인 이슈: #35(위치 거부 안내), #168(좌표 없는 모임), #85 AC-01(빈 상태 버튼), #231(내 프로필 하단 버튼), #197(선택 글자 색). 대표님 선택 전에는 화면 코드를 바꾸지 않는다. 그 밖의 시안 대기: #195(막대), #46(터치 영역 나머지).

## 5. 작업 순서 체크리스트

각 줄은 이슈 1개 = 세션 1개. 순서: 작업 브랜치 push -> Branch CI 초록 -> 슬랙 #1209 에 검수 요청 -> 피클·안티가 같은 SHA 에서 통과 -> PR -> main 병합 -> main Actions 초록 -> 이슈 복구 요약 댓글 갱신. 보호구역 항목은 대표님 승인과 커밋 메시지 `[approved: 이유]` 가 먼저다.

- [ ] **1단계. 디자인 토큰 + AI 티 제거**
  - [ ] 정리 기준 정하기(문서 vs 토큰 vs 검수 기준 여백 40) - 대표님 결정
  - [ ] 시안 대기 5건(#35·#168·#85·#231·#197) 대표님 선택 후 반영
  - [ ] 그라데이션·그림자·2px 테두리 화면별 시안 -> 반영(4-2 순서)
  - [ ] 허용 밖 여백 정리(상위 파일부터)
- [ ] **2단계. 프로필·인증 연동**
  - [ ] F-11 `_AuthGate` 오분기, F-01 가입 화면 타이머, F-02 프로필 전역 일치(캐시)
  - [ ] F-12·F-13(보호구역 승인 필요 항목은 승인 먼저)
- [ ] **3단계. 게시물·댓글·좋아요·모임**
  - [ ] F-04 신고 숨김 저장, F-03 내가 쓴 댓글 탭, F-05 수정 덮어쓰기(#93, 폰 테스트 필수), F-13 카테고리·limit
  - [ ] F-06 참여 취소(시안 + 보호구역 승인), F-09 검색 범위
- [ ] **4단계. 채팅·사진·최종 QA**
  - [ ] F-07 안읽음(프론트 점 먼저), F-08 알림 설정 토글, F-10 전역 오프라인 안내·빈 catch, F-14 동네 저장 실패 처리
  - [ ] 사진(R2)은 고정이라 읽기만. 해제는 대표님 승인 + `[freeze-unlock: 사진...]`
  - [ ] 최종 QA: 14대 기능을 로그인한 실제 화면(폰)에서 4칸 확인. 이 문서의 `UNVERIFIED` 를 하나씩 지운다
