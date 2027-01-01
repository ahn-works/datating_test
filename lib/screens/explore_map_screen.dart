import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../ui/oomu_empty_state.dart';
import '../ui/oomu_skeleton.dart';
import '../ui/oomu_tokens.dart';
import '../services/naver_map_service.dart';
import '../widgets/naver_map_view.dart';
import '../widgets/unplaced_meetups_header.dart';
import '../utils/app_image.dart';
import '../utils/current_spot.dart';
import '../utils/explore_meetup_split.dart';
import '../utils/explore_search.dart';
import '../utils/explore_start.dart';
import '../utils/global_data.dart';
import '../utils/location_helper.dart';
import '../utils/meetup_distance.dart';
import '../utils/meetup_member_helper.dart';
import '../utils/meetup_schedule.dart';
import '../utils/platform_view_shield.dart';
import 'oomu_detail_screen.dart';
import 'oomu_host_screen.dart';

/// OOMU 신규 탐색(Explore) 화면 - Mobbin 1티어 Sheet-over-Map & 네이버 지도 인터랙티브 탐색 뷰
class ExploreMapScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final String? initialSpotName;
  final bool isEmbedded;

  const ExploreMapScreen({
    super.key,
    this.initialLat,
    this.initialLng,
    this.initialSpotName,
    this.isEmbedded = false,
  });

  @override
  State<ExploreMapScreen> createState() => _ExploreMapScreenState();
}

class _ExploreMapScreenState extends State<ExploreMapScreen> {
  static const Color coralAccent = OomuTokens.coral;
  static const Color textPrimary = OomuTokens.textPrimary;
  static const Color textSecondary = OomuTokens.textSecondary;
  static const Color textMuted = OomuTokens.textMuted;

  // 기본 좌표: 여수 또는 사용자 동네 기반 초기화
  double _currentLat = 34.7677;
  double _currentLng = 127.6534;
  String _currentSpotName = '여수시 화장동 (성산공원)';
  // 처음 보여 준 곳이 사용자의 동네가 아니라 앱의 기본 위치인가. 그 이름은 '모임 열기'에 넘기지 않는다(#186).
  bool _spotIsDefault = false;

  String _selectedRadius = '3km';
  String _selectedCategory = '전체';
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = false;
  // 현재 위치를 읽는 중. 검색이 끝나며 _isLoading 을 꺼도 두 번 부르지 않게 따로 둔다.
  bool _isLocating = false;
  // 지도를 옮길 때마다 올린다. 늦게 온 현재 위치가 그 사이 고른 곳을 덮지 않게.
  int _moveSeq = 0;
  String? _selectedMeetupId;
  int _mapZoomLevel = 3;

  // 주요 핫스팟 프리셋 (원터치 이동 - 사용자 동네 맥락 연동)
  List<Map<String, dynamic>> get _currentHotspots {
    final loc = globalData.userLocation.value;
    if (loc.contains('여수') || loc.contains('화장동') || loc.contains('전남')) {
      return const [
        {
          'name': '여수 화장동',
          'lat': 34.7677,
          'lng': 127.6534,
          'dong': '전남 여수시 화장동'
        },
        {
          'name': '여수 학동',
          'lat': 34.7615,
          'lng': 127.6580,
          'dong': '전남 여수시 학동 (선소)'
        },
        {
          'name': '여수 웅천',
          'lat': 34.7430,
          'lng': 127.6740,
          'dong': '전남 여수시 웅천동'
        },
        {
          'name': '여수 해양공원',
          'lat': 34.7390,
          'lng': 127.7410,
          'dong': '전남 여수시 중앙동'
        },
        {'name': '홍대/연남', 'lat': 37.5568, 'lng': 126.9238, 'dong': '마포구 서교동'},
      ];
    }
    return const [
      {'name': '홍대/연남', 'lat': 37.5568, 'lng': 126.9238, 'dong': '마포구 서교동'},
      {'name': '성수/서울숲', 'lat': 37.5446, 'lng': 127.0440, 'dong': '성동구 성수동'},
      {'name': '강남/신사', 'lat': 37.4981, 'lng': 127.0276, 'dong': '강남구 역삼동'},
      {'name': '을지로/종로', 'lat': 37.5663, 'lng': 126.9921, 'dong': '중구 을지로'},
      {'name': '여수 화장동', 'lat': 34.7677, 'lng': 127.6534, 'dong': '전남 여수시 화장동'},
    ];
  }

  // 카테고리 필터 (홈 메인 4대 카테고리 100% 일치 동기화)
  static const List<String> _categories = [
    '전체',
    '오늘 번개',
    '취향 아지트',
    '라이프 메이트',
    '카페/디저트',
    '와인/펍',
    '맛집 탐방',
  ];

  @override
  void initState() {
    super.initState();
    final start = resolveExploreStart(
      userLocation: globalData.userLocation.value,
      initialLat: widget.initialLat,
      initialLng: widget.initialLng,
      initialSpotName: widget.initialSpotName,
      findCoords: LocationHelper.findCoordsForLocation,
    );
    _currentLat = start.lat;
    _currentLng = start.lng;
    _currentSpotName = start.name;
    _spotIsDefault = start.isDefault;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// '모임 열기'에 넘길 장소. 앱의 기본 위치는 사용자의 동네가 아니므로 넘기지 않는다(#186).
  HostPrefill _hostPrefill() => hostPrefillForSpot(
      name: _currentSpotName,
      lat: _currentLat,
      lng: _currentLng,
      isDefault: _spotIsDefault);

  // 검색 또는 핫스팟 클릭 시 지도 이동
  Future<void> _moveToLocation(double lat, double lng, String name) async {
    HapticFeedback.lightImpact();
    _moveSeq++;
    setState(() {
      _currentLat = lat;
      _currentLng = lng;
      _currentSpotName = name;
      _spotIsDefault = false;
    });
  }

  // 키워드 검색
  Future<void> _searchLocation(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final results =
          await NaverMapService.searchKeyword(query.trim(), size: 1);
      if (results.isNotEmpty) {
        final first = results.first;
        await _moveToLocation(first.lat, first.lng, first.name);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('\'${first.name}\' 네이버 지도로 이동했습니다.'),
              backgroundColor: coralAccent,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('검색 결과가 없습니다. 다른 지명을 입력해보세요.')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('위치 검색 중 오류가 발생했습니다.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // GPS 현재 위치로 이동
  Future<void> _moveToCurrentGps() async {
    if (_isLocating) return;
    _isLocating = true;
    HapticFeedback.mediumImpact();
    setState(() => _isLoading = true);
    final seq = _moveSeq;
    try {
      final spot = await resolveCurrentSpot(
        readDevice: readDevicePosition,
        regionName: NaverMapService.coordToRegionName,
        savedDong: globalData.userLocation.value,
      );
      // 기다리는 사이에 다른 곳을 골랐으면 늦게 온 위치로 덮지 않는다.
      if (!mounted || seq != _moveSeq) return;
      if (spot != null) {
        await _moveToLocation(spot.lat, spot.lng, spot.name);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(spot?.message ?? '위치를 못 읽었어요. 위치 권한을 확인해 주세요.'),
            backgroundColor:
                spot?.fromDevice == true ? OomuTokens.verified : null,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } finally {
      _isLocating = false;
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 두 위경도 좌표 간 거리 계산 (Haversine 공식, km 단위)
  double _calculateDistanceKm(
      double lat1, double lon1, double lat2, double lon2) {
    const p = 0.017453292519943295; // Math.PI / 180
    final a = 0.5 -
        math.cos((lat2 - lat1) * p) / 2 +
        math.cos(lat1 * p) *
            math.cos(lat2 * p) *
            (1 - math.cos((lon2 - lon1) * p)) /
            2;
    return 12742 * math.asin(math.sqrt(a)); // 2 * R, R = 6371 km
  }

  // 현재 필터 및 반경에 따른 모임 목록 필터링
  List<Map<String, dynamic>> _getFilteredMeetups(
      List<Map<String, dynamic>> rawList) {
    // 1. 거리 계산
    final listWithDistance = rawList.map((m) {
      final copy = Map<String, dynamic>.from(m);
      final lat = (copy['lat'] as num?)?.toDouble();
      final lng = (copy['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        final dist = _calculateDistanceKm(_currentLat, _currentLng, lat, lng);
        copy['_distanceKm'] = dist;
        // 홈·상세와 같은 공용 계산(#34). 기준은 지도에서 고른 중심(_currentSpotName).
        final d = MeetupDistance.between(
          fromLat: _currentLat,
          fromLng: _currentLng,
          toLat: lat,
          toLng: lng,
          fromDevice: false,
        );
        if (d != null) {
          copy['distance'] = d.short;
        } else {
          copy.remove('distance');
        }
      } else {
        // 좌표가 없는 모임은 거리를 지어내지 않는다(#168). 반경 필터에도 걸지 않고
        // 목록 아래 '위치 미정' 구역에 보인다. 핀은 찍지 않는다.
        return markNoCoords(copy);
      }
      return copy;
    }).toList();

    // 2. 반경 기준 설정
    double maxRadiusKm = double.infinity;
    if (_selectedRadius == '1km') {
      maxRadiusKm = 1.8; // 반경 1km 기준 (오차 고려 1.8km)
    } else if (_selectedRadius == '3km') {
      maxRadiusKm = 3.5;
    } else if (_selectedRadius == '5km') {
      maxRadiusKm = 5.5;
    }

    final filtered = listWithDistance.where((m) {
      // 모임 시간이 이미 지난 모임은 지도 목록에서 뺀다 (체크리스트 82번)
      if (MeetupSchedule.isPast(m)) return false;
      // 반경 필터 (다른 도시 모임 배제). 좌표 없는 모임은 거리를 몰라 거르지 않는다.
      if (!passesRadius(m, maxRadiusKm)) return false;

      // 카테고리 필터
      if (_selectedCategory != '전체') {
        final cat = (m['category'] ?? m['mainCategory'] ?? '').toString();
        final tags = ((m['tags'] as List?)?.join(' ') ?? '').toString();
        final title = (m['title'] ?? '').toString();
        final combined = '$cat $tags $title'.toLowerCase();

        if (_selectedCategory.contains('번개')) {
          if (m['isLightning'] != true && !combined.contains('번개'))
            return false;
        } else if (_selectedCategory.contains('라이프')) {
          if (!combined.contains('라이프') &&
              !combined.contains('메이트') &&
              !combined.contains('소분') &&
              !combined.contains('장보기') &&
              !combined.contains('산책') &&
              !combined.contains('운동')) {
            return false;
          }
        } else if (_selectedCategory.contains('취향')) {
          if (!combined.contains('취향') &&
              !combined.contains('아지트') &&
              !combined.contains('공연') &&
              !combined.contains('전시') &&
              !combined.contains('카페') &&
              !combined.contains('와인') &&
              !combined.contains('문화') &&
              !combined.contains('독서')) {
            return false;
          }
        } else {
          final cleanCat = _selectedCategory
              .replaceAll(RegExp(r'[^\uAC00-\uD7A3a-zA-Z]'), '')
              .trim()
              .toLowerCase();
          if (!combined.contains(cleanCat)) return false;
        }
      }

      // 검색어 필터
      final q = _searchController.text.trim().toLowerCase();
      if (q.isNotEmpty) {
        final title = (m['title'] ?? '').toString().toLowerCase();
        final loc = (m['location'] ?? '').toString().toLowerCase();
        if (!title.contains(q) && !loc.contains(q)) return false;
      }

      return true;
    }).toList();

    // 3. 거리순 정렬
    filtered.sort((a, b) {
      final da = (a['_distanceKm'] as num?)?.toDouble() ?? 999.0;
      final db = (b['_distanceKm'] as num?)?.toDouble() ?? 999.0;
      return da.compareTo(db);
    });

    // 좌표 있는 모임(거리순) 다음에 좌표 없는 모임이 온다.
    final parts = splitByMapCoords(filtered);
    return [...parts.located, ...parts.unplaced];
  }

  // #257: 검색어가 있으면 더 많은 모임을 가져온다. 개수가 바뀔 때만 새로 구독한다
  // (글자를 칠 때마다 다시 구독하지 않는다).
  Stream<QuerySnapshot>? _meetupStream;
  int _meetupStreamLimit = 0;

  Stream<QuerySnapshot> _meetupStreamFor(String query) {
    final limit = exploreMeetupLimit(query);
    if (_meetupStream == null || _meetupStreamLimit != limit) {
      _meetupStreamLimit = limit;
      _meetupStream = FirebaseFirestore.instance
          .collection('meetups')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots();
    }
    return _meetupStream!;
  }

  void _focusMeetupOnMap(Map<String, dynamic> m, {bool openDetail = false}) {
    HapticFeedback.selectionClick();
    _moveSeq++;
    final double? lat = (m['lat'] is num) ? (m['lat'] as num).toDouble() : null;
    final double? lng = (m['lng'] is num) ? (m['lng'] as num).toDouble() : null;
    setState(() {
      _selectedMeetupId = (m['id'] ?? '').toString();
      if (lat != null && lng != null) {
        _currentLat = lat;
        _currentLng = lng;
      }
      final loc = (m['location'] ?? '').toString();
      if (loc.isNotEmpty && lat != null && lng != null) {
        _currentSpotName = loc;
        _spotIsDefault = false;
      }
    });
    if (openDetail && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OOMUDetailScreen(meetup: m),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !widget.isEmbedded,
        leading: widget.isEmbedded
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back, color: textPrimary),
                onPressed: () => Navigator.pop(context),
              ),
        titleSpacing: 0,
        title: const Text(
          '동네 지도 탐색 (네이버 지도)',
          style: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: OomuTokens.fs17,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '내 현재 위치',
            icon: const Icon(Icons.my_location_rounded, color: coralAccent),
            onPressed: _moveToCurrentGps,
          ),
          IconButton(
            tooltip: '새 모임 개설',
            icon: const Icon(Icons.add_circle_outline_rounded,
                color: coralAccent),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) {
                    final prefill = _hostPrefill();
                    return OOMUHostScreen(
                      initialLocation: prefill.location,
                      initialLat: prefill.lat,
                      initialLng: prefill.lng,
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: OomuTokens.border, height: 1),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _meetupStreamFor(_searchController.text),
        builder: (context, snapshot) {
          final List<Map<String, dynamic>> meetups = [];
          if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
            for (final doc in snapshot.data!.docs) {
              final data =
                  Map<String, dynamic>.from(doc.data() as Map<String, dynamic>);
              data['id'] = doc.id;
              meetups.add(data);
            }
          }
          // 지도에는 실제 DB 모임만 표시한다(예시 모임 섞지 않음, 체크리스트 #81).
          final filtered = _getFilteredMeetups(meetups);
          final parts = splitByMapCoords(filtered);
          final located = parts.located; // 지도에 찍히는 모임(반경 안)
          final unplaced = parts.unplaced; // 좌표가 없어 '위치 미정' 구역에 보이는 모임
          Map<String, dynamic>? selectedMeetup;
          if (_selectedMeetupId != null && _selectedMeetupId!.isNotEmpty) {
            for (final item in filtered) {
              if ((item['id'] ?? '').toString() == _selectedMeetupId) {
                selectedMeetup = item;
                break;
              }
            }
            selectedMeetup ??= meetups.cast<Map<String, dynamic>?>().firstWhere(
                  (item) => (item?['id'] ?? '').toString() == _selectedMeetupId,
                  orElse: () => null,
                );
          }
          if (selectedMeetup == null && located.isNotEmpty) {
            selectedMeetup = located.first;
          }

          return Column(
            children: [
              // 1. 상단 고정 검색 & 핫스팟/카테고리 바 (지도 영역과 분리되어 터치 간섭 없음)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: OomuTokens.background,
                        borderRadius: BorderRadius.circular(OomuTokens.r14),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: Row(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(left: 12, right: 8),
                            child: Icon(Icons.search_rounded,
                                color: coralAccent, size: 20),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: const TextStyle(
                                  fontSize: OomuTokens.fs14,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary),
                              decoration: const InputDecoration(
                                hintText: '동네, 지하철역, 취향 키워드 검색',
                                hintStyle: TextStyle(
                                    fontSize: OomuTokens.fs13,
                                    color: textMuted),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 11),
                              ),
                              onSubmitted: _searchLocation,
                              onChanged: (val) => setState(() {}),
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.clear,
                                  size: 18, color: textMuted),
                              onPressed: () {
                                setState(() => _searchController.clear());
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.tune_rounded,
                                size: 19, color: textSecondary),
                            onPressed: () => _showFilterModal(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      // 칩 모양은 그대로, 누르는 영역만 44 로(지적 8번).
                      height: 44,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        // 마지막 칩이 화면 끝에 붙지 않게 끝 여백을 둔다(지적 8번).
                        padding: const EdgeInsets.only(right: 20),
                        itemCount: _currentHotspots.length,
                        itemBuilder: (context, index) {
                          final spot = _currentHotspots[index];
                          final isSelected =
                              _currentSpotName.contains(spot['name'] as String);
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _moveToLocation(
                              (spot['lat'] as num).toDouble(),
                              (spot['lng'] as num).toDouble(),
                              spot['dong'] as String,
                            ),
                            child: Center(child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? coralAccent
                                    : OomuTokens.background,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r16),
                                border: Border.all(
                                  color: isSelected
                                      ? coralAccent
                                      : OomuTokens.border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.place_rounded,
                                    size: 13,
                                    color:
                                        isSelected ? Colors.white : coralAccent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    spot['name'] as String,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : textPrimary,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      fontSize: OomuTokens.fs12,
                                    ),
                                  ),
                                ],
                              ),
                            )),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 44,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(right: 20),
                        itemCount: _categories.length,
                        itemBuilder: (context, index) {
                          final cat = _categories[index];
                          final isSelected = _selectedCategory == cat;
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedCategory = cat);
                            },
                            child: Center(child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isSelected ? textPrimary : Colors.white,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r14),
                                border: Border.all(
                                  color: isSelected
                                      ? textPrimary
                                      : OomuTokens.border,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color:
                                      isSelected ? Colors.white : textSecondary,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w600,
                                  fontSize: OomuTokens.fs11,
                                ),
                              ),
                            )),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // 2. 독립된 지도 캔버스 영역 (확대/축소가 지도 내부에만 적용됨)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      children: [
                        Container(
                          height: 220,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(OomuTokens.r16),
                            border: Border.all(color: OomuTokens.border),
                          ),
                          child: NaverMapView(
                            lat: _currentLat,
                            lng: _currentLng,
                            locationName: _currentSpotName,
                            height: 220,
                            hideActions: true,
                            markers: filtered.isNotEmpty ? filtered : meetups,
                            // 마커가 바뀔 때마다 지도 창을 새로 열면 흰 박스가 깜빡인다.
                            // 같은 창 안에서 갱신하는 점 마커 모드를 쓴다(지적 8번).
                            compactMarkers: true,
                            selectedMarkerId:
                                (selectedMeetup?['id'] ?? '').toString(),
                            zoomLevel: _mapZoomLevel,
                            onMarkerTap: (markerId, shouldOpenDetail) {
                              final target = meetups.firstWhere(
                                (m) => (m['id'] ?? '').toString() == markerId,
                                orElse: () => <String, dynamic>{},
                              );
                              if (target.isNotEmpty) {
                                _focusMeetupOnMap(target,
                                    openDetail: shouldOpenDetail);
                              }
                            },
                          ),
                        ),
                        // 지도 전용 확대/축소 컨트롤 (지도 박스 우측 하단에 격리)
                        Positioned(
                          bottom: 10,
                          right: 10,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r10),
                              border: Border.all(color: OomuTokens.border),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _mapZoomLevel =
                                          (_mapZoomLevel - 1).clamp(1, 9);
                                    });
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    child: Text('+',
                                        style: TextStyle(
                                            fontSize: OomuTokens.fs15,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary)),
                                  ),
                                ),
                                Container(
                                    width: 1,
                                    height: 18,
                                    color: OomuTokens.border),
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _mapZoomLevel =
                                          (_mapZoomLevel + 1).clamp(1, 9);
                                    });
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    child: Text('−',
                                        style: TextStyle(
                                            fontSize: OomuTokens.fs15,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_isLoading)
                          Positioned.fill(
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius:
                                      BorderRadius.circular(OomuTokens.r16),
                                ),
                                child: const Text(
                                  '지도 이동 중...',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: OomuTokens.fs12,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    // 지도 마커 빠른 선택 칩 & 선택된 모임 즉시 이동 바
                    if (selectedMeetup != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: textPrimary,
                          borderRadius: BorderRadius.circular(OomuTokens.r14),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: coralAccent,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r6),
                              ),
                              child: const Text(
                                '선택된 모임',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: OomuTokens.fs11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (selectedMeetup['title'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: OomuTokens.fs13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => OOMUDetailScreen(
                                        meetup: selectedMeetup!),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: OomuTokens.surface,
                                  borderRadius:
                                      BorderRadius.circular(OomuTokens.r8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      '모임 이동',
                                      style: const TextStyle(
                                        color: OomuTokens.textPrimary,
                                        fontSize: OomuTokens.fs12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(width: 2),
                                    const Icon(Icons.chevron_right_rounded,
                                        size: 15,
                                        color: OomuTokens.textPrimary),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // 3. 하단 모임 리스트 (특정 모임 지도 위치 선택 + 모임 상세 이동)
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: OomuTokens.surface,
                    borderRadius: const BorderRadius.vertical(
                        top: const Radius.circular(OomuTokens.r24)),
                  ),
                  child: CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.explore_rounded,
                                      color: OomuTokens.primary, size: 19),
                                  const SizedBox(width: 6),
                                  Text(
                                    '현재 반경 모임 (${located.length}개)',
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs16,
                                      fontWeight: FontWeight.w700,
                                      color: OomuTokens.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: OomuTokens.primarySubtle,
                                  borderRadius:
                                      BorderRadius.circular(OomuTokens.r12),
                                ),
                                child: Text(
                                  '$_selectedRadius 반경',
                                  style: const TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    fontWeight: FontWeight.bold,
                                    color: OomuTokens.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(
                        child:
                            const Divider(height: 1, color: OomuTokens.divider),
                      ),
                      // 체크리스트 C3: 모임이 아직 안 왔거나(로딩)·못 왔거나(오류)·
                      // 하나도 없을 때(DB 0건)를 "필터 결과 없음"과 구분한다.
                      // 예시 모임(가짜 데이터)으로 채우지 않는다.
                      if (meetups.isEmpty &&
                          !snapshot.hasData &&
                          !snapshot.hasError)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: OomuTokens.s16,
                              vertical: OomuTokens.s12),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => const Padding(
                                padding:
                                    EdgeInsets.only(bottom: OomuTokens.s12),
                                child: OomuMeetupCardSkeleton(),
                              ),
                              childCount: 3,
                            ),
                          ),
                        )
                      else if (meetups.isEmpty && snapshot.hasError)
                        SliverToBoxAdapter(
                          child: OomuEmptyState(
                            icon: Icons.cloud_off_rounded,
                            title: '모임을 불러오지 못했어요',
                            subtitle: '연결 상태를 확인하고 다시 시도해 주세요.',
                            buttonLabel: '다시 시도',
                            // 스트림은 개수가 바뀔 때만 새로 만들어지므로(#257), 비워서 다시 구독하게 한다.
                            onButtonPressed: () =>
                                setState(() => _meetupStream = null),
                          ),
                        )
                      else if (meetups.isEmpty)
                        SliverToBoxAdapter(
                          child: OomuEmptyState(
                            icon: Icons.groups_outlined,
                            title: '아직 열린 모임이 없어요',
                            subtitle: '우리 동네 첫 모임을 직접 열어보세요.',
                            buttonLabel: '모임 열기',
                            onButtonPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) {
                                    final prefill = _hostPrefill();
                                    return OOMUHostScreen(
                                      initialLocation: prefill.location,
                                      initialLat: prefill.lat,
                                      initialLng: prefill.lng,
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                        )
                      else if (located.isEmpty && unplaced.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 32),
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.explore_off_rounded,
                                      size: 36, color: OomuTokens.textTertiary),
                                  const SizedBox(height: 12),
                                  const Text(
                                    '현재 필터 조건에 맞는 모임이 없어요',
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs15,
                                      fontWeight: FontWeight.w700,
                                      color: OomuTokens.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _selectedCategory = '전체';
                                        _selectedRadius = '전체';
                                        _searchController.clear();
                                      });
                                    },
                                    icon: const Icon(Icons.refresh_rounded,
                                        size: 16),
                                    label: const Text('필터 초기화',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: OomuTokens.primary,
                                      foregroundColor: OomuTokens.surface,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              OomuTokens.r12)),
                                    ),
                                  ),
                                ]),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final m = located[index];
                                return _buildMeetupCard(context, m,
                                    isSelectedOnMap:
                                        (m['id'] ?? '').toString() ==
                                            (selectedMeetup?['id'] ?? '')
                                                .toString());
                              },
                              childCount: located.length,
                            ),
                          ),
                        ),
                      // #168: 좌표가 없어 핀을 못 찍는 모임. 반경과 상관없이 목록 맨 아래에 보인다.
                      if (unplaced.isNotEmpty) ...[
                        if (located.isEmpty)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                  OomuTokens.pagePadding,
                                  OomuTokens.s16,
                                  OomuTokens.pagePadding,
                                  0),
                              child: Text(
                                '이 조건에 지도에 찍힌 모임은 없어요.',
                                style: TextStyle(
                                  fontSize: OomuTokens.fs14,
                                  color: OomuTokens.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        SliverToBoxAdapter(
                          child: UnplacedMeetupsHeader(count: unplaced.length),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => _buildMeetupCard(
                                  context, unplaced[index]),
                              childCount: unplaced.length,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // 100점 풀-피니시 모임 카드 위젯 (당근/문토/29CM 표준 규격)
  Widget _buildMeetupCard(BuildContext context, Map<String, dynamic> m,
      {bool isSelectedOnMap = false}) {
    final isLightning = m['isLightning'] == true;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _focusMeetupOnMap(m, openDetail: true),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: OomuTokens.surface,
          borderRadius: BorderRadius.circular(OomuTokens.r20),
          border: Border.all(
            color: isSelectedOnMap
                ? OomuTokens.primary
                : (isLightning ? OomuTokens.primaryBorder : OomuTokens.border),
            width: isSelectedOnMap ? 1.8 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. 88x88 정방형 썸네일
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OomuTokens.r14),
                        child: SizedBox(
                          width: 88,
                          height: 88,
                          child: appNetImage(
                            (m['imageUrl'] ??
                                    m['image'] ??
                                    'assets/images/cover_cafe.jpg')
                                .toString(),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      if (isLightning)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: OomuTokens.primary,
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r6),
                            ),
                            child: const Text(
                              '번개',
                              style: const TextStyle(
                                  color: OomuTokens.surface,
                                  fontSize: OomuTokens.fs11,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),

                  // 2. 모임 정보 컨텐츠
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 카테고리 태그 & 선택 상태 뱃지
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: OomuTokens.surfaceElevated,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r6),
                              ),
                              child: Text(
                                (m['category'] ??
                                        m['mainCategory'] ??
                                        '일상 & 소통')
                                    .toString(),
                                style: const TextStyle(
                                    fontSize: OomuTokens.fs11,
                                    fontWeight: FontWeight.bold,
                                    color: OomuTokens.textSecondary),
                              ),
                            ),
                            if (isSelectedOnMap) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: OomuTokens.primarySubtle,
                                  borderRadius:
                                      BorderRadius.circular(OomuTokens.r6),
                                ),
                                child: const Text(
                                  '지도 선택됨',
                                  style: const TextStyle(
                                      fontSize: OomuTokens.fs11,
                                      fontWeight: FontWeight.w700,
                                      color: OomuTokens.primary),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),

                        // 제목
                        Text(
                          (m['title'] ?? '').toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: OomuTokens.fs15,
                            fontWeight: FontWeight.w700,
                            color: OomuTokens.textPrimary,
                            height: 1.32,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // 호스트 정보 & 매너온도
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 10,
                                  backgroundImage: appImg((m['hostAvatar'] ??
                                          'assets/images/민지.png')
                                      .toString()),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${m['host'] ?? '호스트'}',
                                  style: const TextStyle(
                                      fontSize: OomuTokens.fs12,
                                      fontWeight: FontWeight.bold,
                                      color: OomuTokens.textPrimary),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: OomuTokens.mannerYellowBg,
                                    borderRadius:
                                        BorderRadius.circular(OomuTokens.r6),
                                    border: Border.all(
                                        color: OomuTokens.mannerYellowBorder),
                                  ),
                                  child: Text(
                                    '${m['manner'] ?? 41.2}°C',
                                    style: const TextStyle(
                                        fontSize: OomuTokens.fs11,
                                        fontWeight: FontWeight.w700,
                                        color: OomuTokens.mannerYellowText),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '${MeetupMemberHelper.formatMembersLabel(m)}명',
                              style: const TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  fontWeight: FontWeight.w700,
                                  color: OomuTokens.textTertiary),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // 위치 & 일정 요약 + [지도 위치 선택] / [모임 상세 이동] 액션 바
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: OomuTokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(OomuTokens.r12),
                  border: Border.all(color: OomuTokens.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded,
                            size: 15, color: OomuTokens.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            (m['location'] ?? '위치 미지정').toString(),
                            style: const TextStyle(
                                fontSize: OomuTokens.fs13,
                                fontWeight: FontWeight.w700,
                                color: OomuTokens.textPrimary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (m['_noCoords'] == true)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: OomuTokens.surfaceMuted,
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r6),
                            ),
                            child: const Text(
                              '위치 미정',
                              style: TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  fontWeight: FontWeight.w600,
                                  color: OomuTokens.textSecondary),
                            ),
                          ),
                        if (m['distance'] != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: OomuTokens.primarySubtle,
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.r6),
                            ),
                            child: Text(
                              m['distance'].toString(),
                              style: const TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  fontWeight: FontWeight.w700,
                                  color: OomuTokens.primary),
                            ),
                          ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child:
                          const Divider(height: 1, color: OomuTokens.divider),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () =>
                                _focusMeetupOnMap(m, openDetail: false),
                            borderRadius: BorderRadius.circular(OomuTokens.r8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: isSelectedOnMap
                                    ? OomuTokens.primarySubtle
                                    : OomuTokens.surface,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r8),
                                border: Border.all(
                                  color: isSelectedOnMap
                                      ? OomuTokens.primary
                                      : OomuTokens.border,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                isSelectedOnMap
                                    ? '지도에 표시 중'
                                    : '지도에서 위치 보기',
                                style: TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.w700,
                                  color: isSelectedOnMap
                                      ? OomuTokens.primary
                                      : OomuTokens.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () => _focusMeetupOnMap(m, openDetail: true),
                            borderRadius: BorderRadius.circular(OomuTokens.r8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: OomuTokens.textPrimary,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r8),
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                '해당 모임으로 이동 ›',
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.w700,
                                  color: OomuTokens.surface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 필터 모달
  void _showFilterModal(BuildContext context) {
    // 밑의 지도가 클릭을 가로채지 않게 한다(#276).
    PlatformViewShield.acquire();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: OomuTokens.surface,
                borderRadius: const BorderRadius.vertical(
                    top: const Radius.circular(OomuTokens.r24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '탐색 반경 및 필터 설정',
                        style: const TextStyle(
                            fontSize: OomuTokens.fs18,
                            fontWeight: FontWeight.w700,
                            color: OomuTokens.textPrimary),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () {
                              setModalState(() {
                                _selectedCategory = '전체';
                                _selectedRadius = '전체';
                                _searchController.clear();
                              });
                              setState(() {
                                _selectedCategory = '전체';
                                _selectedRadius = '전체';
                                _searchController.clear();
                              });
                            },
                            icon: const Icon(Icons.refresh_rounded,
                                size: 16, color: OomuTokens.primary),
                            label: const Text(
                              '전체 초기화',
                              style: const TextStyle(
                                fontSize: OomuTokens.fs13,
                                fontWeight: FontWeight.bold,
                                color: OomuTokens.primary,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close,
                                color: OomuTokens.textPrimary),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('탐색 카테고리',
                      style: const TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.bold,
                          color: OomuTokens.textSecondary)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _categories.map((cat) {
                      final isSel = _selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: isSel,
                        selectedColor: OomuTokens.primarySubtle,
                        backgroundColor: OomuTokens.surfaceElevated,
                        side: BorderSide(
                          color: isSel ? OomuTokens.primary : OomuTokens.border,
                        ),
                        labelStyle: TextStyle(
                          color: isSel
                              ? OomuTokens.primary
                              : OomuTokens.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: OomuTokens.fs12,
                        ),
                        onSelected: (val) {
                          setModalState(() => _selectedCategory = cat);
                          setState(() => _selectedCategory = cat);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('탐색 반경 기준',
                      style: const TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.bold,
                          color: OomuTokens.textSecondary)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: ['500m', '1km', '3km', '전체'].map((r) {
                      final isSel = _selectedRadius == r;
                      return ChoiceChip(
                        label: Text(r),
                        selected: isSel,
                        selectedColor: OomuTokens.primary,
                        backgroundColor: OomuTokens.surfaceElevated,
                        side: BorderSide(
                          color: isSel ? OomuTokens.primary : OomuTokens.border,
                        ),
                        labelStyle: TextStyle(
                          color: isSel
                              ? OomuTokens.surface
                              : OomuTokens.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: OomuTokens.fs12,
                        ),
                        onSelected: (val) {
                          setModalState(() => _selectedRadius = r);
                          setState(() => _selectedRadius = r);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: OomuTokens.primary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(OomuTokens.r16)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('필터 적용하기',
                          style: const TextStyle(
                              color: OomuTokens.surface,
                              fontWeight: FontWeight.bold,
                              fontSize: OomuTokens.fs16)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(PlatformViewShield.release);
  }
}
