import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/report_state.dart';

/// #245 — 신고한 글·모임이 앱을 다시 열면 도로 보이던 문제.
/// 숨김 목록(hiddenPostIds)과 신고 내역(reportHistory)이 메모리에만 있었다.
/// 이제 user_states/{내 uid} 에 저장하고, 로그인 때 불러와 합친다.
void main() {
  Map<String, dynamic> entry(String id, DateTime at, {String reason = '스팸'}) => {
        'id': id,
        'targetType': '글',
        'targetId': 'post_$id',
        'targetUser': '민지',
        'reason': reason,
        'detail': '',
        'status': '접수됨 (24시간 내 검토)',
        'date': '방금 전',
        'createdAt': Timestamp.fromDate(at),
      };

  group('mergeHiddenIds', () {
    test('저장된 목록과 지금 목록을 합치고 중복은 한 번만', () {
      expect(
        mergeHiddenIds(['a', 'b'], ['b', 'c']),
        ['a', 'b', 'c'],
      );
    });

    test('저장된 값이 없거나 이상해도 지금 목록을 지키고 죽지 않는다', () {
      expect(mergeHiddenIds(['a'], null), ['a']);
      expect(mergeHiddenIds(['a'], 'oops'), ['a']);
      expect(mergeHiddenIds(['a'], [null, '', 3, 'b']), ['a', '3', 'b']);
    });
  });

  group('reportEntryForStorage', () {
    test('저장에는 시각·사유 등만 담고 화면용 date 문구는 뺀다', () {
      final stored = reportEntryForStorage(entry('r1', DateTime(2026, 12, 30)));
      expect(stored.containsKey('date'), isFalse);
      expect(stored['id'], 'r1');
      expect(stored['targetId'], 'post_r1');
      expect(stored['reason'], '스팸');
      expect(stored['createdAt'], isA<Timestamp>());
    });
  });

  group('mergeReportHistory', () {
    final now = DateTime(2026, 12, 30, 12);

    test('저장된 내역을 불러와 최신순으로 보이고 date 문구를 만든다', () {
      final stored = [
        reportEntryForStorage(entry('old', DateTime(2026, 12, 29, 12))),
        reportEntryForStorage(entry('new', DateTime(2026, 12, 30, 11))),
      ];
      final merged = mergeReportHistory(const [], stored, now: now);
      expect(merged.map((e) => e['id']), ['new', 'old']);
      expect(merged.first['date'], isNotEmpty);
      expect(merged.first['date'], isNot('방금 전'));
    });

    test('같은 id 는 한 번만, 지금 세션의 것이 이긴다', () {
      final current = [entry('r1', DateTime(2026, 12, 30, 11), reason: '새 사유')];
      final stored = [
        reportEntryForStorage(entry('r1', DateTime(2026, 12, 30, 11), reason: '옛 사유'))
      ];
      final merged = mergeReportHistory(current, stored, now: now);
      expect(merged, hasLength(1));
      expect(merged.single['reason'], '새 사유');
    });

    test('이상한 항목은 건너뛰고, 개수는 max 로 자른다', () {
      final stored = [
        'text',
        null,
        {'noId': true},
        for (var i = 0; i < 5; i++)
          reportEntryForStorage(entry('r$i', DateTime(2026, 12, 30, i))),
      ];
      final merged = mergeReportHistory(const [], stored, now: now, max: 3);
      expect(merged, hasLength(3));
      expect(merged.map((e) => e['id']), ['r4', 'r3', 'r2']);
    });

    test('저장된 값이 없으면 지금 내역 그대로', () {
      final current = [entry('r1', DateTime(2026, 12, 30, 11))];
      expect(mergeReportHistory(current, null, now: now).single['id'], 'r1');
      expect(mergeReportHistory(current, 'oops', now: now).single['id'], 'r1');
    });
  });

  group('GlobalData.applyReportState', () {
    tearDown(() {
      globalData.hiddenPostIds.value = [];
      globalData.reportHistory.value = [];
    });

    test('저장된 숨김·신고 내역을 불러와 화면 값에 합친다', () {
      globalData.hiddenPostIds.value = ['live'];
      globalData.applyReportState({
        'hiddenPostIds': ['saved1', 'live'],
        'reportHistory': [
          reportEntryForStorage(entry('r1', DateTime(2026, 12, 29))),
        ],
      });
      expect(globalData.hiddenPostIds.value, ['live', 'saved1']);
      expect(globalData.reportHistory.value.single['id'], 'r1');
    });

    test('문서가 없거나 필드가 없으면 아무것도 바꾸지 않는다', () {
      globalData.hiddenPostIds.value = ['live'];
      globalData.applyReportState(null);
      globalData.applyReportState(<String, dynamic>{});
      expect(globalData.hiddenPostIds.value, ['live']);
      expect(globalData.reportHistory.value, isEmpty);
    });

    test('두 번 불러와도 같은 결과(중복 없음)', () {
      final data = {
        'hiddenPostIds': ['a'],
        'reportHistory': [reportEntryForStorage(entry('r1', DateTime(2026, 12, 29)))],
      };
      globalData.applyReportState(data);
      globalData.applyReportState(data);
      expect(globalData.hiddenPostIds.value, ['a']);
      expect(globalData.reportHistory.value, hasLength(1));
    });
  });
}
