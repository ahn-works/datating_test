# 고정된 기능 목록 (Feature Freeze)

A~Z 풀스택 검사를 100% 통과해 **더 이상 건드리지 않는** 기능 목록이다.
기준과 절차: [`docs/OOMU_풀스택_검사기준.md`](OOMU_풀스택_검사기준.md) 5장.

- 고정한 기능의 파일은 [`scripts/feature_freeze.json`](../scripts/feature_freeze.json)에도 적는다. Branch CI가 그 파일이 바뀐 push를 실패시킨다.
- 고쳐야 할 때는 **대표님 승인 → 커밋 메시지에 `[freeze-unlock: 기능 이름]` → 수정 → 다시 A~Z 검사 → 다시 고정** 순서로 한다.
- 승인 없이 해제 표시를 넣거나 목록에서 지우지 않는다.

| 기능 | 고정일 | 고정 커밋 | 검사보고서 | 지키는 자동 테스트 | 비고 |
| --- | --- | --- | --- | --- | --- |
| 사진 업로드·표시·삭제(Cloudflare Worker `oomu-upload` + R2 `oomu-spot`) | 2026-11-30 | `05bbab5` | [5차](reports/검사보고서_20261130_사진업로드_5차.md) (1~4차: 같은 폴더) | `test/r2_storage_test.dart`, `test/balanced_text_keep_all_test.dart`, `test/photo_format_detect_test.dart` | 고정 파일: `lib/services/r2_storage_service.dart`, `workers/oomu-upload/worker.js`·`wrangler.toml`, `lib/utils/image_compressor*.dart`, `test/r2_storage_test.dart`, `test/photo_format_detect_test.dart`. 12/30 #178 로 한 번 풀어 내용 앞부분으로 형식을 정하게 고친 뒤(main `65d8a5f`) 다시 고정. GIF 움직임 보존은 포함되지 않음. 여러 기능이 같이 쓰는 화면 파일·`auth_service.dart`·`firestore.rules` 는 제외. 탈퇴 사진 삭제(delete-mine)·Worker 권한은 자동 테스트 없음(5차 실측으로 확인). |
