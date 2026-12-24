import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../ui/oomu_badge.dart';
import '../../ui/oomu_chip.dart';
import '../../ui/oomu_empty_state.dart';
import '../../ui/oomu_tokens.dart';
import '../../utils/app_image.dart';
import '../../utils/discovery_load.dart';
import '../../utils/trend_sheet_groups.dart';
import '../../widgets/discovery_failure_band.dart';
import '../../utils/korean_text.dart';
import '../event_detail_screen.dart';

/// 홈 화면 트렌드 공연·전시 및 동네 발견 큐레이션 섹션
class HomeDiscoverySection extends StatefulWidget {
  final List<Map<String, dynamic>> items;
  final String currentLocation;
  final VoidCallback onShowAllBottomSheet;

  /// 시험용: 트렌드 읽기와 제한 시간을 바꿔 끼운다(기본은 Firestore·8초).
  @visibleForTesting
  final Future<List<Map<String, dynamic>>> Function()? trendEventsLoader;
  @visibleForTesting
  final Duration loadTimeout;

  const HomeDiscoverySection({
    super.key,
    required this.items,
    required this.currentLocation,
    required this.onShowAllBottomSheet,
    this.trendEventsLoader,
    this.loadTimeout = kDiscoveryLoadTimeout,
  });

  @override
  State<HomeDiscoverySection> createState() => _HomeDiscoverySectionState();
}

class _HomeDiscoverySectionState extends State<HomeDiscoverySection> {
  String _selectedCategory = '전체';
  int _currentPageIndex = 0;
  bool _isExpanded = false;
  late final PageController _pageController;
  List<Map<String, dynamic>> _firestoreTrendEvents = [];
  // 읽기 실패(시간 초과·예외)는 '문서 0개'와 구분해 한 줄 띠로 알린다(#98).
  bool _trendLoadFailed = false;
  int _trendReq = 0;
  bool _trendRetrying = false;

  static const List<String> _trendCategories = [
    '전체',
    '우리동네',
    '콘서트',
    '뮤지컬',
    '페스티벌',
    '스포츠',
    '영화',
    '핫플·팝업',
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _loadFirestoreTrendEvents();
  }

  Future<List<Map<String, dynamic>>> _fetchFirestoreTrendEvents() async {
    final snap = await FirebaseFirestore.instance
        .collection('trend_events')
        .limit(50)
        .get();
    return snap.docs.map((d) {
      final data = Map<String, dynamic>.from(d.data());
      data['id'] = d.id;
      return data;
    }).toList();
  }

  Future<void> _loadFirestoreTrendEvents({bool retry = false}) async {
    final req = ++_trendReq;
    if (retry && mounted) setState(() => _trendRetrying = true);
    // .get() 에 8초 제한. 늦게 온 응답이 새 요청·dispose 뒤 상태를 덮지 않게 번호와 mounted 확인.
    final r = await loadWithTimeout<List<Map<String, dynamic>>>(
      widget.trendEventsLoader ?? _fetchFirestoreTrendEvents,
      timeout: widget.loadTimeout,
    );
    if (!mounted || req != _trendReq) return;
    if (r.failed) {
      debugPrint('[home_discovery_section] 트렌드 읽기 실패(시간 초과 또는 예외)');
    }
    setState(() {
      _trendRetrying = false;
      _trendLoadFailed = r.failed;
      final docs = r.data;
      if (docs != null && docs.isNotEmpty) _firestoreTrendEvents = docs;
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  bool _matchesFilter(Map<String, dynamic> item, String filter) {
    if (filter == '전체') return true;
    final cat = (item['category'] ?? '').toString();
    final tag = (item['tag'] ?? '').toString();
    final title = (item['title'] ?? '').toString();
    final loc =
        (item['location'] ?? item['place'] ?? item['region'] ?? '').toString().trim();

    if (filter == '우리동네') {
      if (loc.isEmpty || loc == '지역 미확인') return false;
      final firstToken = widget.currentLocation.trim().split(' ').first;
      return item['isSuggested'] == true ||
          item['isMyNeighborhood'] == true ||
          loc.contains('여수') ||
          loc.contains('화장') ||
          (firstToken.isNotEmpty && loc.contains(firstToken));
    }
    if (filter == '콘서트') {
      return cat.contains('공연·콘서트') ||
          cat.contains('콘서트') ||
          title.contains('콘서트') ||
          tag.contains('콘서트') ||
          title.contains('TOUR') ||
          title.contains('LIVE');
    }
    if (filter == '뮤지컬')
      return cat.contains('뮤지컬') ||
          tag.contains('뮤지컬') ||
          title.contains('뮤지컬');
    if (filter == '페스티벌')
      return cat.contains('페스티벌') ||
          tag.contains('페스티벌') ||
          title.contains('페스티벌') ||
          title.contains('불꽃축제');
    if (filter == '스포츠') {
      return cat.contains('스포츠') ||
          title.contains('야구') ||
          title.contains('축구') ||
          title.contains('KBO');
    }
    if (filter == '영화') {
      return cat.contains('영화') || cat.contains('CGV') || title.contains('영화');
    }
    if (filter == '핫플·팝업') {
      return cat.contains('팝업') ||
          cat.contains('전시') ||
          tag.contains('핫플') ||
          tag.contains('SNS');
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final allItems = [
      ..._firestoreTrendEvents,
      ...widget.items,
    ];

    // 끝난 행사는 '전체보기' 시트와 같은 규칙으로 뺀다(#118).
    final now = DateTime.now();
    final liveItems = allItems.where((it) => !isTrendEnded(it, now)).toList();
    final filteredItems =
        liveItems.where((it) => _matchesFilter(it, _selectedCategory)).toList();

    final int totalPages = (filteredItems.length / 2).ceil().clamp(1, 99);
    final int safePage = _currentPageIndex.clamp(0, totalPages - 1);
    final int expandedRowCount = (filteredItems.length / 2).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 헤더 (공연·전시와 동네 발견 + 전체보기)
        Padding(
          padding: const EdgeInsets.only(
            left: OomuTokens.spacingLg,
            right: OomuTokens.spacingLg,
            top: OomuTokens.spacingMd,
            bottom: OomuTokens.spacingSm,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '공연·전시와 동네 발견',
                      style: TextStyle(
                        fontSize: OomuTokens.fontBase,
                        fontWeight: OomuTokens.weightBold,
                        color: OomuTokens.textPrimary,
                        fontFamily: OomuTokens.fontFamily,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 2),
                    Text(
                      '동네 문화 행사와 핫플을 가볍게 둘러보세요.',
                      style: TextStyle(
                        fontSize: OomuTokens.fontXs,
                        color: OomuTokens.textSecondary,
                        fontFamily: OomuTokens.fontFamily,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OomuTokens.spacingSm),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onShowAllBottomSheet,
                // 터치 영역 최소 44x44(#53-5). 보이는 글자 위치는 그대로.
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  alignment: Alignment.center,
                  child: const Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: OomuTokens.spacingSm,
                    vertical: OomuTokens.spacingXs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '전체보기',
                        style: TextStyle(
                          fontSize: OomuTokens.fontXs,
                          fontWeight: OomuTokens.weightBold,
                          color: OomuTokens.textSecondary,
                          fontFamily: OomuTokens.fontFamily,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: OomuTokens.textSecondary,
                      ),
                    ],
                  ),
                  ),
                ),
              ),
            ],
          ),
        ),

        if (_trendLoadFailed)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OomuTokens.spacingLg,
              0,
              OomuTokens.spacingLg,
              OomuTokens.spacingSm,
            ),
            child: DiscoveryFailureBand(
              message: discoveryFailureMessage(DiscoverySection.trends),
              onRetry: () => _loadFirestoreTrendEvents(retry: true),
              retrying: _trendRetrying,
            ),
          ),

        if (liveItems.isEmpty && _trendLoadFailed)
          const SizedBox.shrink()
        else if (liveItems.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(
              horizontal: OomuTokens.spacingLg,
              vertical: OomuTokens.spacingMd,
            ),
            child: Text(
              '동네 문화 행사와 핫플을 준비하고 있어요.',
              style: TextStyle(
                fontSize: OomuTokens.fontSm,
                color: OomuTokens.textSecondary,
                fontFamily: OomuTokens.fontFamily,
              ),
            ),
          )
        else ...[
          // 2. 카테고리 칩 필터 바
        Padding(
          padding: const EdgeInsets.only(bottom: OomuTokens.spacingSm),
          child: SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding:
                  const EdgeInsets.symmetric(horizontal: OomuTokens.spacingLg),
              itemCount: _trendCategories.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: OomuTokens.spacingSm),
              itemBuilder: (context, idx) {
                final cat = _trendCategories[idx];
                final isSel = _selectedCategory == cat;
                return Center(
                  child: OomuChip(
                    label: cat,
                    isSelected: isSel,
                    onTap: () {
                      setState(() {
                        _selectedCategory = cat;
                        _currentPageIndex = 0;
                        _isExpanded = false;
                      });
                      if (_pageController.hasClients) {
                        _pageController.jumpToPage(0);
                      }
                    },
                  ),
                );
              },
            ),
          ),
        ),

        // 3. 카드 목록 (기본: PageView 2열 카드 / 펼침: 2열 그리드)
        // 고른 분류에 맞는 것이 없으면 빈 칸 대신 안내와 버튼(#57).
        if (filteredItems.isEmpty)
          OomuEmptyState(
            icon: Icons.event_busy_outlined,
            title: '$_selectedCategory 소식이 아직 없어요',
            buttonLabel: '전체 보기',
            // 빈 상태는 분류 칩을 누른 뒤라 카드 페이지는 이미 첫 장이다.
            onButtonPressed: () => setState(() {
              _selectedCategory = '전체';
              _currentPageIndex = 0;
              _isExpanded = false;
            }),
          )
        else if (!_isExpanded) ...[
          SizedBox(
            height: 290,
            child: PageView.builder(
              controller: _pageController,
              itemCount: totalPages,
              onPageChanged: (p) => setState(() => _currentPageIndex = p),
              itemBuilder: (context, pageIdx) {
                final int sIdx = pageIdx * 2;
                final lItem =
                    sIdx < filteredItems.length ? filteredItems[sIdx] : null;
                final rItem = (sIdx + 1) < filteredItems.length
                    ? filteredItems[sIdx + 1]
                    : null;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: OomuTokens.spacingLg),
                  child: Row(
                    children: [
                      Expanded(
                        child: lItem != null
                            ? _buildCard(context, lItem)
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(width: OomuTokens.spacingSm),
                      Expanded(
                        child: rItem != null
                            ? _buildCard(context, rItem)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (totalPages > 1)
            Padding(
              padding: const EdgeInsets.only(top: OomuTokens.spacingSm),
              child: Center(
                child: Text(
                  '${safePage + 1} / $totalPages',
                  style: const TextStyle(
                    fontSize: OomuTokens.fontXs,
                    color: OomuTokens.textSecondary,
                    fontFamily: OomuTokens.fontFamily,
                  ),
                ),
              ),
            ),
        ] else ...[
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: OomuTokens.spacingLg),
            child: Column(
              children: List.generate(expandedRowCount, (rowIdx) {
                final int sIdx = rowIdx * 2;
                final lItem =
                    sIdx < filteredItems.length ? filteredItems[sIdx] : null;
                final rItem = (sIdx + 1) < filteredItems.length
                    ? filteredItems[sIdx + 1]
                    : null;
                return Padding(
                  padding: const EdgeInsets.only(bottom: OomuTokens.spacingSm),
                  child: Row(
                    children: [
                      Expanded(
                        child: lItem != null
                            ? _buildCard(context, lItem)
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(width: OomuTokens.spacingSm),
                      Expanded(
                        child: rItem != null
                            ? _buildCard(context, rItem)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],

        // 4. 더보기 버튼
        if (filteredItems.length > 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OomuTokens.spacingLg,
              OomuTokens.spacingSm,
              OomuTokens.spacingLg,
              0,
            ),
            child: InkWell(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              borderRadius: BorderRadius.circular(OomuTokens.radiusCardSm),
              child: Container(
                width: double.infinity,
                height: 44,
                decoration: BoxDecoration(
                  color: OomuTokens.surface,
                  borderRadius: BorderRadius.circular(OomuTokens.radiusCardSm),
                  border: Border.all(color: OomuTokens.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _isExpanded ? '트렌드 접기' : '트렌드 더보기',
                      style: const TextStyle(
                        fontSize: OomuTokens.fontSm,
                        fontWeight: OomuTokens.weightBold,
                        color: OomuTokens.textBody,
                        fontFamily: OomuTokens.fontFamily,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: OomuTokens.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCard(BuildContext context, Map<String, dynamic> item) {
    final title = (item['title'] ?? '').toString();
    final poster = (item['poster'] ?? '').toString();
    final rawLoc =
        (item['location'] ?? item['place'] ?? item['region'] ?? '').toString().trim();
    // 'A A'처럼 되풀이된 장소명은 한 번만 보여 준다(#40).
    final location = rawLoc.isNotEmpty
        ? KoreanText.dedupeRepeatedPhrase(rawLoc)
        : '지역 미확인';
    // 하루짜리 행사의 'A~A' 표기를 'A'로 줄인다(지적 9번).
    final period =
        KoreanText.compactPeriod((item['period'] ?? '').toString());

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => EventDetailScreen(event: item),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: OomuTokens.surface,
          borderRadius: BorderRadius.circular(OomuTokens.radiusCard),
          border: Border.all(color: OomuTokens.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(OomuTokens.radiusCard - 1),
              ),
              child: Stack(
                children: [
                  Image(
                    image: appImg(poster),
                    height: 120,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    // 포스터를 못 불러오면 엑박 대신 행사 이름을 담은 깔끔한 카드로.
                    errorBuilder: (_, __, ___) => Container(
                      height: 120,
                      width: double.infinity,
                      color: OomuTokens.surfaceMuted,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                          horizontal: OomuTokens.spacingMd),
                      child: Text(
                        title.isNotEmpty ? title : '공연·전시',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: OomuTokens.fontSm,
                          fontWeight: FontWeight.w600,
                          color: OomuTokens.textSecondary,
                          fontFamily: OomuTokens.fontFamily,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                  if (item['rank'] != null && (item['rank'] as num) <= 3)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: OomuBadge.coral(label: 'TOP ${item['rank']}'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(OomuTokens.spacingSm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 36,
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: OomuTokens.fontSm,
                        fontWeight: OomuTokens.weightBold,
                        color: OomuTokens.textPrimary,
                        fontFamily: OomuTokens.fontFamily,
                        height: 1.25,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: OomuTokens.spacingXs),
                  Text(
                    location,
                    style: const TextStyle(
                      fontSize: OomuTokens.fontXs,
                      color: OomuTokens.textSecondary,
                      fontFamily: OomuTokens.fontFamily,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    period,
                    style: TextStyle(
                      fontSize: OomuTokens.fs11,
                      color: OomuTokens.textMuted,
                      fontFamily: OomuTokens.fontFamily,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
