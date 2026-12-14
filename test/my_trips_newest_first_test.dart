import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/oomu_my_trips_screen.dart';

void main() {
  test('내 모임 목록은 최근에 만든 모임이 맨 위에 온다', () {
    final old = Timestamp.fromDate(DateTime(2026, 12, 10));
    final recent = Timestamp.fromDate(DateTime(2026, 12, 14, 20, 39));
    final list = [
      {'id': 'old', 'createdAt': old},
      {'id': 'none'},
      {'id': 'new', 'createdAt': recent},
    ]..sort((a, b) => compareMeetupCreatedAtDesc(a['createdAt'], b['createdAt']));
    expect(list.map((e) => e['id']).toList(), ['new', 'old', 'none']);
  });
}
