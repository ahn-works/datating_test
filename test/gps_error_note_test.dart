import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/widgets/gps_error_note.dart';

void main() {
  testWidgets('GPS 실패 문구가 시트 안에 보인다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: GpsErrorNote(message: kGpsFailMessage)),
    ));
    expect(find.byKey(const ValueKey('gps-error-note')), findsOneWidget);
    expect(find.text(kGpsFailMessage), findsOneWidget);
  });

  test('실패 문구는 권한 확인과 직접 검색을 안내한다', () {
    expect(kGpsFailMessage, contains('권한'));
    expect(kGpsFailMessage, contains('검색'));
  });
}
