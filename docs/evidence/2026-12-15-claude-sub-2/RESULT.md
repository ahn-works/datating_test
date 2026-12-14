# H6/HA6/M5/M7 확인 (origin/main 69271ce, git archive 사본에서 빌드, 레포 무수정)
- 방법: lib/preview_{detail,profile,my}_main.dart (사본 안) + flutter build web --release -t + Playwright 360/390
- detail: OOMUDetailScreen(meetup 샘플 주입) -> 호스트 카드/호스트 프로필 보기 탭
- profile: UserProfileScreen(previewDraft, 취미 샘플 주입)
- my: MyPageScreen (Firebase 초기화, 비로그인) -> 받은 후기 탭, 안전 센터 탭
파일: detail_{360,390}_host.png, detail_*_after_profile_tap.png, profile_*_s*.png, my_*_menu.png, my_*_reviews_sheet.png, my_*_safety.png
