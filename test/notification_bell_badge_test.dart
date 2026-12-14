import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/notification_bell_badge.dart';

void main() {
  test('안 읽은 알림 수만 센다(read 가 true 가 아닌 것)', () {
    final n = countUnreadNotifications([
      {'read': false},
      {'read': true},
      {'title': 'read 필드 없음'},
      {'read': false},
    ]);
    expect(n, 3);
  });

  test('배지 문구: 0건은 숨기고 9건 넘으면 9+', () {
    expect(unreadBadgeText(0), isNull);
    expect(unreadBadgeText(-1), isNull);
    expect(unreadBadgeText(1), '1');
    expect(unreadBadgeText(9), '9');
    expect(unreadBadgeText(10), '9+');
  });
}
