# 고정된 기능 목록 (Feature Freeze)

A~Z 풀스택 검사를 100% 통과해 **더 이상 건드리지 않는** 기능 목록이다.
기준과 절차: [`docs/OOMU_풀스택_검사기준.md`](OOMU_풀스택_검사기준.md) 5장.

- 고정한 기능의 파일은 [`scripts/feature_freeze.json`](../scripts/feature_freeze.json)에도 적는다. Branch CI가 그 파일이 바뀐 push를 실패시킨다.
- 고쳐야 할 때는 **대표님 승인 → 커밋 메시지에 `[freeze-unlock: 기능 이름]` → 수정 → 다시 A~Z 검사 → 다시 고정** 순서로 한다.
- 승인 없이 해제 표시를 넣거나 목록에서 지우지 않는다.

| 기능 | 고정일 | 고정 커밋 | 검사보고서 | 지키는 자동 테스트 | 비고 |
| --- | --- | --- | --- | --- | --- |
| 사진 업로드·표시·삭제(Cloudflare Worker `oomu-upload` + R2 `oomu-spot`) | 2026-11-30 | `05bbab5` | [5차](reports/검사보고서_20261130_사진업로드_5차.md) (1~4차: 같은 폴더) | `test/r2_storage_test.dart`, `test/balanced_text_keep_all_test.dart`, `test/photo_format_detect_test.dart` | 고정 파일: `lib/services/r2_storage_service.dart`, `workers/oomu-upload/worker.js`·`wrangler.toml`, `lib/utils/image_compressor*.dart`, `test/r2_storage_test.dart`, `test/photo_format_detect_test.dart`. 12/30 #178 로 한 번 풀어 내용 앞부분으로 형식을 정하게 고친 뒤(main `65d8a5f`) 다시 고정. GIF 움직임 보존은 포함되지 않음. 여러 기능이 같이 쓰는 화면 파일·`auth_service.dart`·`firestore.rules` 는 제외. 탈퇴 사진 삭제(delete-mine)·Worker 권한은 자동 테스트 없음(5차 실측으로 확인). |
| 지도 탐색: 위치 미정 구역·내 도시에서 시작 (#168 #186) | 2026-12-30 | `140bed7` | 이슈 #168·#186 복구 요약 댓글(피클·안티 PASS) | `explore_meetup_split_test` `unplaced_meetups_header_test` `city_center_test` `explore_start_test` | 고정 파일: `lib/utils/explore_meetup_split.dart` `lib/utils/explore_start.dart` `lib/widgets/unplaced_meetups_header.dart`. 지도 화면(`explore_map_screen.dart`)은 공용이라 잠그지 않음 |
| 안드로이드 네이버 지도 (#177) | 2026-12-30 | `140bed7` | 이슈 #177 복구 요약 댓글 | `naver_map_android_test` | 고정 파일: `lib/widgets/naver_map_view_android.dart`. 웹 지도 파일은 #69 때문에 잠그지 않음 |
| 위치 새로 측정·거리 보기 안내 (#180 #35) | 2026-12-30 | `140bed7` | 이슈 #180·#35 복구 요약 댓글 | `stale_location_test` `location_permission_test` `distance_hint_sheet_test` `meetup_card_distance_hint_test` | 고정 파일: `lib/utils/device_position.dart` `lib/utils/location_permission.dart` `lib/widgets/distance_hint_sheet.dart`. `location_helper.dart`·홈 화면은 공용이라 잠그지 않음 |
| 내가 쓴 댓글 모으기 (#246) | 2026-12-30 | `140bed7` | 이슈 #246 복구 요약 댓글 | `my_comments_loader_test` | 고정 파일: `lib/utils/my_comments_loader.dart` |
| 모임 일정·참여 조건 시트 큰 글자 (#197) | 2026-12-30 | `140bed7` | 이슈 #197 복구 요약 댓글 | `sheet_text_scale_test` | 고정 파일: `lib/widgets/meetup_schedule_sheet.dart` |
| 화면 연결 지킴이 시험 (#179 #193 #35 #85 #157 #168) | 2026-12-30 | `140bed7` | 각 이슈 복구 요약 댓글 | `android_back_button_test` `android_status_bar_inset_test` `home_device_position_wiring_test` `community_author_profile_uid_test` `bookmark_empty_browse_test` `my_joined_count_test` `explore_unplaced_wiring_test` | 시험 파일만 잠금(고치는 코드는 공용 화면이라 못 잠금). 시험이 깨지면 코드가 잘못된 것이니 시험을 고치지 말고 코드를 고친다 |

## 12/30 일괄 고정 — 기준과 잠그지 않은 것
- 기준(대표님 12/30 선택): main 에 반영됐고 피클·안티가 같은 SHA 에서 PASS 한 것. 방식은 "기능 전용 파일 잠금 + 지키는 시험". 위 표의 경로는 `scripts/feature_freeze.json` 에도 같이 적혀 Branch CI(`scripts/check_feature_freeze.py`)와 편집 훅이 막는다.
- 이슈는 닫지 않는다(폰 확인은 대표님 몫). 고정은 "코드를 더 고치지 않는다"는 뜻이다.
- **잠그지 않은 것과 이유**
  - #253 #257: 후속 이슈(#263 #264)가 같은 파일을 고쳐야 한다.
  - #245(`report_state.dart`): 신고 서버 저장(#92)이 같은 파일을 건드릴 수 있다.
  - #175(`naver_app_login.dart`): 폰 완주가 UNVERIFIED 이고, #194 가 `login_screen.dart` 를 고칠 수 있다. (#242 는 서버 `functions/app.js` 이고 12/30 PR #268 로 main 에 병합됐으며 이 파일을 가리키지 않는다.)
  - #85 #157 #179 #193 의 고치는 코드: 홈·MY·마이페이지 같은 공용 화면이라 못 잠근다(시험만 잠금).
  - #181(방침 AC-01·02 미완) #123(우회 길 #203 남음) #195(AC-01 은 대표님 선택 PASS, PR #201·#202 는 main 에 병합됨. 실화면·DB 저장이 UNVERIFIED 라 열려 있음) #28·#212~#218(앱·서버 모두 main `1f1b137` 에 반영, 라이브 브랜치 `75d8b2e` 포함·라이브 401 확인. #217 12/30 결정으로 새 배포는 필요 없고 폰 확인만 남음) #252(PR #261 은 12/30 main `6b21464` 로 병합, 실화면 UNVERIFIED): 아직 끝나지 않아 제외.
- 해제: 대표님 승인 → 커밋 메시지에 `[freeze-unlock: 위 표의 기능 이름]`.
