import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/screens/community_post_detail_screen.dart';
import 'package:oomu_app/screens/oomu_detail_screen.dart';
import 'package:oomu_app/utils/global_data.dart';
import 'package:oomu_app/utils/popular_nearby.dart';
import 'package:oomu_app/widgets/balanced_text.dart';
import 'package:oomu_app/widgets/oomu_discovery_lifestyle_hub.dart';
import 'package:oomu_app/widgets/popular_nearby_card.dart';

/// 이슈 #195: 고정값 '실시간 인기 검색어' 대신 '우리 동네 지금 인기'.
/// 실제 모임·글만, 반응이 있는 것만, 3개 미만이면 칸을 숨긴다.

const _here = '전남 여수시 화장동';
final _now = DateTime(2026, 12, 28, 12);

Map<String, dynamic> _meetup(
  String id,
  String title, {
  int members = 3,
  String location = _here,
  String hostUid = 'host-1',
  DateTime? start,
}) =>
    {
      'id': id,
      'title': title,
      'location': location,
      'hostUid': hostUid,
      'host': '호스트',
      'members': List.generate(members, (i) => 'u$i'),
      'date': '12월 30일 (수) 오후 7:30',
      'scheduledAt': start ?? DateTime(2099, 1, 1, 19),
      'createdAt': DateTime(2026, 12, 20),
    };

Map<String, dynamic> _post(
  String id,
  String title, {
  int likes = 2,
  int comments = 1,
  String location = _here,
  String authorId = 'writer-1',
  DateTime? createdAt,
}) =>
    {
      'id': id,
      'title': title,
      'content': '본문',
      'author': '글쓴이',
      'authorId': authorId,
      'location': location,
      'likedUserIds': List.generate(likes, (i) => 'l$i'),
      'comments': comments,
      'createdAt': createdAt ?? DateTime(2026, 12, 27),
    };

List<PopularItem> _rank({
  List<Map<String, dynamic>> meetups = const [],
  List<Map<String, dynamic>> posts = const [],
  Set<String> hidden = const {},
  Set<String> blockedUids = const {},
  String location = _here,
}) =>
    rankPopularNearby(
      meetups: meetups,
      posts: posts,
      location: location,
      hiddenPostIds: hidden,
      isBlocked: (uid, nickname) => blockedUids.contains(uid),
      now: _now,
    );

String _plain(Widget w) =>
    BalancedText.restore((w as Text).data ?? '').replaceAll('\n', ' ');

Finder _shown(String text) =>
    find.byWidgetPredicate((w) => w is Text && _plain(w) == text);

Future<void> _pumpCard(
  WidgetTester tester, {
  required Future<PopularSources> Function() loader,
  String location = _here,
  double width = 390,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: PopularNearbyCard(currentLocation: location, loader: loader),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

PopularSources _sources(int posts, {int meetups = 0}) => (
      meetups: List.generate(meetups, (i) => _meetup('m$i', '모임 $i')),
      posts: List.generate(
          posts, (i) => _post('p$i', '글 $i', likes: 20 - i, comments: 0)),
    );

void main() {
  group('순위 규칙', () {
    test('참여·하트·댓글이 많은 순으로 섞어 세운다', () {
      final items = _rank(
        meetups: [_meetup('m1', '저녁 산책', members: 5)],
        posts: [
          _post('p1', '카페 추천', likes: 8, comments: 6),
          _post('p2', '국밥 후기', likes: 1, comments: 0),
        ],
      );
      expect(items.map((e) => e.title), ['카페 추천', '저녁 산책', '국밥 후기']);
      expect(items[0].detail, '글 · 하트 8 · 댓글 6');
      expect(items[1].detail, '모임 · 참여 5명 · 12월 30일 (수) 오후 7:30');
      expect(items[2].detail, '글 · 하트 1');
    });

    test('반응 없는 것·지난 모임·다른 동네는 뺀다', () {
      final items = _rank(
        meetups: [
          _meetup('alone', '혼자인 모임', members: 1),
          _meetup('past', '지난 모임', start: DateTime(2026, 12, 1, 19)),
          _meetup('far', '먼 모임', location: '서울 마포구 망원동'),
          _meetup('qa', '[테스트] 모임'),
          _meetup('qa2', '(테스트) 새 모임 열기 검수'),
          _meetup('qa3', '테스트 중인 모임', members: 9),
        ],
        posts: [
          _post('quiet', '조용한 글', likes: 0, comments: 0),
          _post('old', '오래된 글', createdAt: DateTime(2026, 11, 1)),
          _post('far', '먼 글', location: '서울 마포구 망원동'),
          _post('qa', '(테스트) 글쓰기 확인', likes: 5),
        ],
      );
      expect(items, isEmpty);
    });

    test('차단한 사람과 숨긴 글은 뺀다', () {
      final items = _rank(
        meetups: [_meetup('m', '차단 모임', hostUid: 'bad')],
        posts: [
          _post('hidden', '숨긴 글'),
          _post('blocked', '차단 글', authorId: 'bad'),
          _post('ok', '남는 글'),
        ],
        hidden: {'hidden'},
        blockedUids: {'bad'},
      );
      expect(items.map((e) => e.title), ['남는 글']);
    });
  });

  test('봇(예시) 모임은 인기로 치지 않는다', () {
    final items = _rank(meetups: [
      _meetup('bot_meetup_1', '봇 모임', hostUid: 'bot_host_a', members: 9),
      {..._meetup('m2', '표시된 봇 모임', members: 9), 'isBot': true},
      _meetup('m3', '진짜 모임'),
    ]);
    expect(items.map((e) => e.title), ['진짜 모임']);
  });

  group('카드', () {
    testWidgets('3개가 안 되면 칸을 숨긴다', (tester) async {
      await _pumpCard(tester, loader: () async => _sources(2));
      expect(_shown('우리 동네 지금 인기'), findsNothing);
      expect(_shown('글 0'), findsNothing);
    });

    testWidgets('3개면 보이고 더보기는 없다', (tester) async {
      await _pumpCard(tester, loader: () async => _sources(3));
      expect(_shown('우리 동네 지금 인기'), findsOneWidget);
      expect(_shown('글 2'), findsOneWidget);
      expect(_shown('더보기'), findsNothing);
    });

    testWidgets('5개만 보이고 더보기를 누르면 나머지가 나온다', (tester) async {
      await _pumpCard(tester, loader: () async => _sources(7));
      expect(_shown('글 4'), findsOneWidget);
      expect(_shown('글 5'), findsNothing);
      await tester.tap(_shown('더보기'));
      await tester.pump();
      expect(_shown('글 6'), findsOneWidget);
      await tester.tap(_shown('접기'));
      await tester.pump();
      expect(_shown('글 6'), findsNothing);
    });

    testWidgets('읽기에 실패하면 안내와 다시 시도가 뜨고, 다시 읽는다', (tester) async {
      var calls = 0;
      await _pumpCard(tester, loader: () async {
        calls++;
        if (calls == 1) throw StateError('offline');
        return _sources(3);
      });
      expect(find.text('동네 인기를 불러오지 못했어요'), findsOneWidget);
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      await tester.pump();
      expect(find.text('동네 인기를 불러오지 못했어요'), findsNothing);
      expect(_shown('글 0'), findsOneWidget);
    });

    testWidgets('동네를 바꾸면 새 동네 것만 남는다', (tester) async {
      Future<PopularSources> loader() async => _sources(3);
      await _pumpCard(tester, loader: loader);
      expect(_shown('글 0'), findsOneWidget);
      await _pumpCard(tester, loader: loader, location: '서울 마포구 망원동');
      expect(_shown('우리 동네 지금 인기'), findsNothing);
    });

    testWidgets('차단하면 바로 빠진다', (tester) async {
      addTearDown(() => globalData.hiddenPostIds.value = []);
      await _pumpCard(tester, loader: () async => _sources(4));
      expect(_shown('글 0'), findsOneWidget);
      globalData.hiddenPostIds.value = ['p0'];
      await tester.pump();
      expect(_shown('글 0'), findsNothing);
      expect(_shown('글 3'), findsOneWidget);
    });

    testWidgets('줄을 누르면 모임·글 상세가 열린다', (tester) async {
      await _pumpCard(tester,
          loader: () async => (
                meetups: [_meetup('m1', '저녁 산책', members: 9)],
                posts: [_post('p1', '카페 추천'), _post('p2', '국밥 후기')],
              ));
      await tester.tap(_shown('저녁 산책'));
      await tester.pumpAndSettle();
      expect(find.byType(OOMUDetailScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(OOMUDetailScreen))).pop();
      await tester.pumpAndSettle();
      await tester.tap(_shown('카페 추천'));
      await tester.pumpAndSettle();
      expect(find.byType(CommunityPostDetailScreen), findsOneWidget);
    });

    testWidgets('좁은 화면에서 글자를 2배로 키워도 넘치지 않는다', (tester) async {
      await _pumpCard(
        tester,
        width: 320,
        textScale: 2.0,
        loader: () async => (
          meetups: [_meetup('m1', '퇴근 후 저녁 산책 같이 해요 천천히', members: 12)],
          posts: [
            _post('p1', '화장동 근처 조용한 카페 추천해 주세요', likes: 120, comments: 88),
            _post('p2', '국밥 후기'),
            _post('p3', '글 3'),
            _post('p4', '글 4'),
            _post('p5', '글 5'),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_shown('더보기'), findsOneWidget);
    });
  });

  testWidgets('큰 글자에서도 카드 제목과 아랫줄은 잘리지 않고 어절에서만 줄을 바꾼다', (tester) async {
    await _pumpCard(
      tester,
      width: 320,
      textScale: 2.0,
      loader: () async => (
        meetups: [
          _meetup('m1', '저녁 산책', members: 9),
          _meetup('m2', '배드민턴', members: 5),
          _meetup('m3', '스터디', members: 3),
        ],
        posts: <Map<String, dynamic>>[],
      ),
    );
    for (final text in [
      '우리 동네 지금 인기',
      '모임 · 참여 9명 · 12월 30일 (수) 오후 7:30',
    ]) {
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: _shown(text), matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
      final shown = paragraph.text.toPlainText();
      for (final line in shown.split('\n')) {
        final painter = TextPainter(
          text: TextSpan(text: line, style: paragraph.text.style),
          textDirection: TextDirection.ltr,
          textScaler: paragraph.textScaler,
        )..layout();
        expect(painter.width, lessThanOrEqualTo(paragraph.size.width + 0.5),
            reason: '한 줄이 폭을 넘으면 어절 중간에서 끊긴다: $line');
        painter.dispose();
      }
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('긴 제목이 줄 수를 넘으면 말없이 잘리지 않고 …이 붙는다 (글자 $scale배)', (tester) async {
      final long = List.filled(12, '동네 산책 모임').join(' ');
      await _pumpCard(
        tester,
        width: 320,
        textScale: scale,
        loader: () async => (
          meetups: [_meetup('m1', long, members: 9)],
          posts: [_post('p1', '글 1'), _post('p2', '글 2')],
        ),
      );
      final title = find.byWidgetPredicate(
          (w) => w is Text && _plain(w).startsWith('동네 산책 모임'));
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isTrue);
      // 직접 넣은 줄바꿈 뒤가 잘리면 …이 안 붙으므로 이때는 원문을 넘긴다.
      expect(paragraph.text.toPlainText(), isNot(contains('\n')));
    });
  }

  testWidgets('발견 탭에 지어낸 검색어 순위가 더는 없다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OomuDiscoveryLifestyleHub(currentLocation: _here),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('실시간 인기 검색어'), findsNothing);
    expect(find.text('N 실검'), findsNothing);
    expect(find.textContaining('고프코어'), findsNothing);
    expect(find.byType(PopularNearbyCard), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
