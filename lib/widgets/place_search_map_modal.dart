import 'dart:async';

import '../services/naver_map_service.dart';
import '../ui/oomu_tokens.dart';
import '../utils/global_data.dart';
import '../utils/gps_cutoff.dart';
import '../utils/location_helper.dart';
import '../utils/place_map_fit.dart';
import '../utils/server_place_search.dart';
import 'naver_map_view.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

/// 장소 및 위치 검색 데이터 모델
class PlaceSearchResult {
  final String name;
  final String address;
  final String category;
  final LatLng latLng;

  const PlaceSearchResult({
    required this.name,
    required this.address,
    required this.category,
    required this.latLng,
  });
}

/// 앱 내장 목록과 서버 결과를 합친 후보 중 화면(목록·지도)에 보여 줄 [kPlaceSearchLimit]곳만 고른다.
/// 검색어와 잘 맞는 곳 먼저, 같은 단계에서는 [anchor]에서 가까운 순(#17: 한 번에 5곳 고정).
List<PlaceSearchResult> pickShownResults(
  List<PlaceSearchResult> candidates,
  String query, {
  required LatLng anchor,
}) {
  return pickTopPlaces<PlaceSearchResult>(
    candidates,
    query,
    lat: anchor.latitude,
    lng: anchor.longitude,
    read: (r) => (
      name: r.name,
      category: r.category,
      address: r.address,
      lat: r.latLng.latitude,
      lng: r.latLng.longitude,
    ),
  );
}

/// OOMU 모임 장소 검색 및 인터랙티브 지도 위치 선택 모달
class PlaceSearchMapModal extends StatefulWidget {
  final String? initialQuery;
  final LatLng? initialLatLng;

  const PlaceSearchMapModal({
    super.key,
    this.initialQuery,
    this.initialLatLng,
  });

  @override
  State<PlaceSearchMapModal> createState() => _PlaceSearchMapModalState();
}

class _PlaceSearchMapModalState extends State<PlaceSearchMapModal> {
  // 카테고리 칩(전체·카페·맛집…)은 화면에서 숨긴다. 검색어로 바로 찾는 게 기본이다.
  // 코드(칩 위젯·필터 상태)는 남겨 두고, 다시 쓰려면 이 값만 true 로.
  static const bool _showCategoryChips = false;

  final TextEditingController _searchController = TextEditingController();
  // 검색창에 커서가 있는지(= 폰에서 키보드가 올라와 있는지)를 알아서 화면 배치를 바꾼다.
  final FocusNode _searchFocus = FocusNode();
  // 글자를 칠 때마다 서버에 묻지 않고, 입력이 잠깐 멈추면 한 번만 묻는다.
  Timer? _searchDebounce;
  String? _pendingSearch;

  late LatLng _selectedLatLng;
  // 검색의 기준(내 동네·현재 위치). 결과를 골라도 이 기준은 움직이지 않는다.
  // (고른 장소를 기준으로 삼으면 다음 검색이 그 장소 주변으로 쏠린다.)
  late LatLng _searchAnchor;
  String _searchCity = '';
  String _searchDong = '';
  String _selectedPlaceName = '';
  String _selectedAddress = '';
  PlaceSearchResult? _selectedResult;
  int _searchGeneration = 0;
  bool _searching = false;
  // 결과 보기 방식: false=목록, true=지도(화면 가득). 목록이 기본.
  bool _mapMode = false;
  bool _isLoading = false;
  String _selectedCategoryFilter = '전체';

  List<PlaceSearchResult> _searchResults = [];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocusChanged);
    final userLoc = globalData.userLocation.value.trim();
    final dongToken =
        userLoc.isNotEmpty ? userLoc.split(RegExp(r'\s+')).last : '';
    final userCoords = LocationHelper.findCoordsForLocation(
      userLoc.isNotEmpty ? userLoc : '영등포구 신길동',
    );
    _selectedLatLng = widget.initialLatLng ??
        (userCoords != null
            ? LatLng(userCoords['lat']!, userCoords['lng']!)
            : const LatLng(37.5665, 126.9780));
    _searchAnchor = _selectedLatLng;
    _setSearchRegion(userLoc);
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchController.text = widget.initialQuery!;
      _searchOnlineNaver(widget.initialQuery!);
    } else if (dongToken.isNotEmpty) {
      _searchOnlineNaver('$dongToken 카페');
    }
  }

  void _onSearchFocusChanged() {
    // 커서가 들어오고 나가면(키보드가 올라오고 내려가면) 아래 확정 영역·시트 높이가 달라진다.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// 목록과 지도가 같은 기준으로 "고른 장소"를 가리키게 한다.
  /// 이름이 같은 다른 지점이 같이 골라진 것처럼 보이지 않게 이름과 좌표를 함께 본다.
  bool _isSelectedResult(PlaceSearchResult r) {
    final s = _selectedResult;
    if (s == null) return false;
    return identical(s, r) || (s.name == r.name && s.latLng == r.latLng);
  }

  /// "구(시) 동" 형태의 문자열에서 검색에 붙일 시·구와 동네를 나눠 둔다.
  void _setSearchRegion(String region) {
    final parts =
        region.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    _searchDong = parts.isNotEmpty ? parts.last : '';
    _searchCity = parts.length >= 2 ? parts[parts.length - 2] : '';
  }

  void _filterPlaces(String query, {bool immediate = false}) {
    final clean = query.trim();
    final dong =
        globalData.userLocation.value.trim().split(RegExp(r'\s+')).last;
    final search = clean.isNotEmpty
        ? clean
        : (dong.isNotEmpty && _selectedCategoryFilter != '전체'
            ? '$dong $_selectedCategoryFilter'
            : '');
    // 검색어가 바뀌면(짧아졌든 길어졌든) 아직 돌고 있는 이전 검색의 결과가 늦게 와서 덮어쓰지 않게 한다.
    _searchGeneration++;
    _searchDebounce?.cancel();
    _pendingSearch = null;
    setState(() {
      _searchResults = [];
      _selectedResult = null;
      // 목록이 새로 바뀌면 고른 장소도 해제한다. 아래 확정 영역과 목록 표시가 서로 어긋나지 않게.
      _selectedPlaceName = '';
      _selectedAddress = '';
      _searching = search.length >= 2;
    });
    if (search.length < 2) return;
    if (immediate) {
      _searchOnlineNaver(search);
      return;
    }
    _pendingSearch = search;
    _searchDebounce =
        Timer(const Duration(milliseconds: 350), _runPendingSearch);
  }

  /// 기다리던 검색이 있으면 바로 실행한다(입력이 멈춘 뒤 타이머, 키보드의 검색 버튼).
  void _runPendingSearch() {
    final pending = _pendingSearch;
    _searchDebounce?.cancel();
    _pendingSearch = null;
    if (pending != null && mounted) _searchOnlineNaver(pending);
  }

  Future<void> _searchOnlineNaver(String query) async {
    final generation = ++_searchGeneration;
    if (mounted && !_searching) setState(() => _searching = true);
    try {
      final places = await NaverMapService.searchKeyword(
        query,
        lat: _searchAnchor.latitude,
        lng: _searchAnchor.longitude,
        size: 10,
      );
      if (mounted && generation == _searchGeneration) {
        final city = _searchCity;
        // A venue in another city must not be offered as this neighborhood's
        // meeting place. Users can change their neighborhood before searching.
        final localPlaces = city.isEmpty
            ? places
            : places.where((item) {
                final address = item.roadAddress.isNotEmpty
                    ? item.roadAddress
                    : item.address;
                return address.contains(city) ||
                    address
                        .contains(city.replaceFirst(RegExp(r'(시|군|구)$'), ''));
              }).toList();
        final onlineList = localPlaces.map((item) {
          return PlaceSearchResult(
            name: item.name,
            address:
                item.roadAddress.isNotEmpty ? item.roadAddress : item.address,
            category: item.category.isNotEmpty ? item.category : '네이버 지도 검색',
            latLng: LatLng(item.lat, item.lng),
          );
        }).toList();

        final catalog = onlineList
            .where((p) =>
                _selectedCategoryFilter == '전체' ||
                p.category.contains(_selectedCategoryFilter))
            .toList();
        // 화면에는 5곳만 보인다(#17). 내장 목록 전체는 서버 결과와 함께 순위를 다시 매길 후보로 넘긴다.
        setState(() => _searchResults =
            pickShownResults(catalog, query, anchor: _searchAnchor));

        // 앱 내장·크롤링 목록에 없는 장소는 서버(네이버 지역 검색)에서 더 찾아 합친다(#17).
        await _mergeServerPlaces(query, generation, city, catalog);
      }
    } catch (err) {
      // 일부 검색이 실패해도 이미 화면에 보인 목록은 지우지 않는다(예전엔 시간 초과 하나로 목록이
      // 통째로 사라졌다). 아무것도 없을 때는 목록 자리의 안내 문구가 보인다.
      debugPrint('[장소검색] 검색 중 오류: $err');
    } finally {
      if (mounted && generation == _searchGeneration && _searching) {
        setState(() => _searching = false);
      }
    }
  }

  /// 서버 검색 결과를 현재 목록 뒤에 합친다. 같은 장소(이름+주소)는 한 번만.
  /// 어느 지역의 장소든 검색되게 구 필터는 걸지 않고, 내 위치에서 가까운 순으로 정렬한다(#17).
  Future<void> _mergeServerPlaces(
      String query, int generation, String city,
      [List<PlaceSearchResult>? catalog]) async {
    if (query.trim().length < 2) return;
    try {
      // 내장·크롤링 목록 전체(기준)에 서버 결과를 붙여 5곳을 다시 고른다. 먼저 온 결과부터 바로 그린다.
      final base = List<PlaceSearchResult>.of(catalog ?? _searchResults);
      void show(List<ServerPlace> found) {
        if (!mounted || generation != _searchGeneration) return;
        final seen = {for (final r in base) placeKey(r.name, r.address)};
        final added = <PlaceSearchResult>[];
        for (final p in found) {
          if (!seen.add(placeKey(p.name, p.address))) continue;
          final category = p.category.isNotEmpty ? p.category : '네이버 지도 검색';
          if (_selectedCategoryFilter != '전체' &&
              !category.contains(_selectedCategoryFilter)) {
            continue;
          }
          added.add(PlaceSearchResult(
            name: p.name,
            address: p.address,
            category: category,
            latLng: LatLng(p.lat, p.lng),
          ));
        }
        if (added.isNotEmpty) {
          setState(() => _searchResults = pickShownResults(
              [...base, ...added], query,
              anchor: _searchAnchor));
        }
      }

      final extra = await searchPlacesNearby(
        query,
        city: city,
        dong: _searchDong,
        lat: _searchAnchor.latitude,
        lng: _searchAnchor.longitude,
        onPartial: show,
      );
      show(extra);
    } on ServerPlaceSearchException catch (e) {
      // 조용히 삼키지 않는다: 개발자는 로그로, 사용자는 목록이 비었을 때 안내로 안다.
      debugPrint('[장소검색] 서버 검색 실패: $e');
      if (mounted &&
          generation == _searchGeneration &&
          _searchResults.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('장소 검색이 잠시 안 돼요. 잠시 뒤에 다시 해주세요.')),
        );
      }
    }
  }

  /// 지도 자리가 비었을 때(결과가 없을 때) 보여 주는 안내.
  Widget _mapPlaceholder() {
    return Container(
      color: OomuTokens.surfaceMuted,
      alignment: Alignment.center,
      child: Text(
        _searching ? '찾는 중이에요' : '네이버에서 장소를 검색해 선택해 주세요.',
        style: const TextStyle(
            fontSize: OomuTokens.fs13, color: OomuTokens.textSecondary),
      ),
    );
  }

  /// [목록 | 지도] 두 칸 토글. 한 번에 하나만 보여 줘서 폰 화면을 넓게 쓴다.
  Widget _buildViewToggle() {
    Widget item(String label, bool selected, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(OomuTokens.r12),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: OomuTokens.fs14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? OomuTokens.coral : OomuTokens.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: OomuTokens.surfaceMuted,
          borderRadius: BorderRadius.circular(OomuTokens.r12),
        ),
        child: Row(
          children: [
            item('목록 ${_searchResults.length}곳', !_mapMode,
                () => setState(() => _mapMode = false)),
            item('지도', _mapMode, () {
              // 지도를 크게 보려면 키보드부터 내린다.
              _searchFocus.unfocus();
              setState(() => _mapMode = true);
            }),
          ],
        ),
      ),
    );
  }

  /// 검색 결과를 지도에 마커로 찍는다. 마커를 누르면 목록에서 고른 것과 같게 선택된다.
  Widget _buildResultsMap({double height = 200}) {
    final points = [
      for (final r in _searchResults)
        MapPoint(r.latLng.latitude, r.latLng.longitude)
    ];
    final fit = fitPlacesForMap(
      points,
      anchorLat: _searchAnchor.latitude,
      anchorLng: _searchAnchor.longitude,
    );
    // 결과가 멀리 있어도 같은 지도 창(점 모드)을 쓴다. 지도 창 종류가 바뀌면 다시 로딩되어 깜박인다.
    String? selectedId;
    final markers = <Map<String, dynamic>>[];
    // 결과 전체를 찍는다(목록과 같은 5곳). 겹치는 곳만 지도 쪽에서 점으로 줄인다.
    for (var i = 0; i < _searchResults.length; i++) {
      final r = _searchResults[i];
      markers.add({
        'id': 'r$i',
        'lat': r.latLng.latitude,
        'lng': r.latLng.longitude,
        'title': r.name,
        'category': r.category,
      });
      if (_isSelectedResult(r)) selectedId = 'r$i';
    }
    // 5곳이 한 화면에 담겨 있으면 핀을 골라도 지도를 옮기지 않는다(반대쪽 핀이 밀려 사라지지 않게).
    final center = mapCenterFor(
      fit: fit,
      points: points,
      selectedIndex:
          selectedId == null ? null : int.tryParse(selectedId.substring(1)),
      anchor: MapPoint(_searchAnchor.latitude, _searchAnchor.longitude),
    );
    return NaverMapView(
      lat: center.lat,
      lng: center.lng,
      locationName: _selectedPlaceName,
      height: height,
      hideActions: true,
      markers: markers,
      selectedMarkerId: selectedId,
      zoomLevel: fit?.level ?? 4,
      compactMarkers: true,
      onMarkerTap: (id, _) {
        final i = id.startsWith('r') ? int.tryParse(id.substring(1)) : null;
        if (i == null || i < 0 || i >= _searchResults.length) return;
        final item = _searchResults[i];
        _selectLocation(item.latLng, item.name, item.address,
            verifiedResult: item);
      },
    );
  }

  /// 지도 위에 뜨는 선택 장소 카드(이름·주소·거리).
  Widget _buildSelectedMapCard(PlaceSearchResult item) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: OomuTokens.fs14,
                fontWeight: FontWeight.w700,
                color: OomuTokens.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            '${item.address} · ${NaverMapService.formatDistanceFromNeighborhood(item.latLng.latitude, item.latLng.longitude)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: OomuTokens.fs12, color: OomuTokens.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 검색 중에 목록 자리에 보여주는 뼈대(스피너 대신).
  Widget _buildResultSkeleton() {
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: OomuTokens.surfaceMuted,
            borderRadius: BorderRadius.circular(OomuTokens.r6),
          ),
        );
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                      color: OomuTokens.surfaceMuted, shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(140, 14),
                      const SizedBox(height: 8),
                      bar(220, 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _moveToCurrentGpsLocation() async {
    setState(() => _isLoading = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission =
            await Geolocator.requestPermission().timeout(gpsPermissionCutoff);
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('위치 권한이 필요합니다. 설정에서 허용해주세요.')),
          );
        }
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getLastKnownPosition().timeout(
          const Duration(milliseconds: 400),
          onTimeout: () => null,
        );
      } catch (err) { debugPrint('[place_search_map_modal] 실패를 무시했음: $err'); }
      position ??= await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(milliseconds: 1800),
      ).timeout(gpsCutoff);

      final newLatLng = LatLng(position.latitude, position.longitude);
      _selectedLatLng = newLatLng;
      _searchAnchor = newLatLng;
      final region = await NaverMapService.coordToRegionName(
          position.latitude, position.longitude);
      if (!mounted) return;
      // 동네 이름을 못 찾았으면 예전 동네(다른 곳일 수 있음)를 붙이지 않는다.
      _setSearchRegion(region ?? '');
      final typed = _searchController.text.trim();
      if (typed.length >= 2) {
        // 찾던 검색어는 그대로 두고, 현재 위치 기준으로 다시 찾는다.
        if (region == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('현재 동네 이름을 못 찾아서 검색어만으로 찾아요.')),
          );
        }
        _filterPlaces(typed, immediate: true);
      } else if (region != null) {
        _searchController.text = '$region 카페';
        _filterPlaces(_searchController.text, immediate: true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('현재 동네를 확인하지 못했어요. 장소를 직접 검색해 주세요.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('현재 위치를 가져오지 못했습니다.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _selectLocation(LatLng latLng, String placeName, String address,
      {PlaceSearchResult? verifiedResult}) {
    setState(() {
      _selectedLatLng = latLng;
      _selectedPlaceName = placeName;
      _selectedAddress = address;
      _selectedResult = verifiedResult;
    });
    // 장소를 고르면 키보드를 내려, 아래 확정 영역(이름·버튼)이 바로 보이게 한다.
    _searchFocus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    // 폰에서 키보드가 올라오면 Flutter 웹은 기기에 따라 다르게 알려 준다.
    //  - 안드로이드: 화면 높이 자체가 줄어든다.
    //  - iOS: 화면 높이는 그대로이고 키보드 높이가 viewInsets.bottom 으로 따로 온다.
    // 어느 쪽이든 목록이 2~3줄로 줄거나 키보드에 가리지 않게, 시트를 키보드 위에 두고 높이를 넓게 쓴다.
    final media = MediaQuery.of(context);
    final double keyboardInset = media.viewInsets.bottom;
    final bool keyboardUp = keyboardInset > 0 ||
        (_searchFocus.hasFocus && media.size.height < 640);
    final double usableHeight = media.size.height - keyboardInset;
    final double modalHeight =
        (usableHeight > 0 ? usableHeight : 0.0) * (keyboardUp ? 0.96 : 0.88);
    const Color coralAccent = OomuTokens.coral;
    const Color textPrimary = OomuTokens.textPrimary;
    const Color textSecondary = OomuTokens.textSecondary;
    const Color surfaceColor = OomuTokens.surfaceMuted;

    return Container(
      height: modalHeight,
      margin: EdgeInsets.only(bottom: keyboardInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r28)),
      ),
      child: Column(
        children: [
          // 1. 드래그 핸들 & 헤더
          Container(
            padding:
                const EdgeInsets.only(top: 12, bottom: 8, left: 20, right: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: OomuTokens.primarySubtle,
                        borderRadius: BorderRadius.circular(OomuTokens.r8),
                      ),
                      child: const Text('장소 선택',
                          style: TextStyle(
                              color: coralAccent,
                              fontWeight: FontWeight.w700,
                              fontSize: OomuTokens.fs13)),
                    ),
                    const SizedBox(width: 8),
                    const Text('모임 장소 검색 및 설정',
                        style: TextStyle(
                            fontSize: OomuTokens.fs17,
                            fontWeight: FontWeight.w700,
                            color: textPrimary)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '현재 위치로 이동',
                      icon: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: coralAccent,
                              ),
                            )
                          : const Icon(Icons.my_location_rounded,
                              size: 22, color: coralAccent),
                      onPressed: _isLoading ? null : _moveToCurrentGpsLocation,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded,
                          size: 24, color: textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. 검색창 (oo카페, 맛집, 역 등 검색)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(OomuTokens.r16),
                border: Border.all(color: OomuTokens.border),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                // 모바일 웹은 입력창 밖에 손가락이 닿는 순간 포커스를 풀어 키보드를 닫는다. 목록을 끌려고 닿을
                // 때마다 시트 높이·아래 확정 영역이 바뀌어 스크롤이 끊기므로, 닿는 것만으로는 닫지 않는다.
                // 키보드는 장소를 고를 때·검색 버튼·지도 탭에서 내려간다.
                onTapOutside: (_) {},
                style: const TextStyle(
                    fontSize: OomuTokens.fs15,
                    fontWeight: FontWeight.w600,
                    color: textPrimary),
                decoration: InputDecoration(
                  hintText: '카페, 맛집, 역 이름 검색 (예: 스타벅스, 엽떡, 여수 학동)',
                  hintStyle:
                      const TextStyle(fontSize: OomuTokens.fs13, color: OomuTokens.textTertiary),
                  prefixIcon:
                      const Icon(Icons.search_rounded, color: coralAccent),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded,
                              size: 18, color: textSecondary),
                          onPressed: () {
                            _searchController.clear();
                            _filterPlaces('');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                ),
                onChanged: _filterPlaces,
                onSubmitted: (_) {
                  // 키보드의 '검색'을 누르면 기다리지 않고 바로 찾고, 키보드를 내려 목록 전체를 보게 한다.
                  _runPendingSearch();
                  _searchFocus.unfocus();
                },
              ),
            ),
          ),

          // 3. 카테고리 필터 칩 (_showCategoryChips 가 false 면 숨김)
          if (_showCategoryChips) SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children:
                  ['전체', '카페', '맛집', '술집', '엔터', '액티비티', '약속장소'].map((cat) {
                final isSelected = _selectedCategoryFilter == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: isSelected,
                    selectedColor: OomuTokens.primarySubtle,
                    labelStyle: TextStyle(
                      color: isSelected ? coralAccent : textSecondary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w600,
                      fontSize: OomuTokens.fs12,
                    ),
                    onSelected: (val) {
                      if (val) {
                        setState(() => _selectedCategoryFilter = cat);
                        _filterPlaces(_searchController.text);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          if (_showCategoryChips) const SizedBox(height: 6),
          _buildViewToggle(),

          // 지도 보기: 화면 가득. 목록 보기: 지도 없이 목록만.
          if (_mapMode)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(OomuTokens.r16),
                  child: LayoutBuilder(
                    builder: (context, constraints) => Stack(
                      children: [
                        Positioned.fill(
                          child: (_selectedResult == null &&
                                  _searchResults.isEmpty)
                              ? _mapPlaceholder()
                              : _buildResultsMap(height: constraints.maxHeight),
                        ),
                        // 핀을 고르면 지도 위에 장소 카드가 떠서 지도와 목록이 같은 곳을 가리킨다.
                        if (_selectedResult != null)
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom: 10,
                            child: _buildSelectedMapCard(_selectedResult!),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 5. Naver place results
          if (!_mapMode)
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              // 끌기로 키보드를 내리지 않는다. 끌기 시작과 함께 키보드가 닫히면 시트 높이·아래 확정 영역이
              // 손가락 아래에서 바뀌어 스크롤이 턱턱 끊긴다. 목록은 5곳이라 키보드가 올라와 있어도 거의 다 보이고,
              // 키보드는 장소를 고를 때·검색 버튼·지도 탭에서 내려간다.
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              itemCount: _searchResults.isEmpty
                  ? 1
                  : _searchResults.length + (_searching ? 1 : 0),
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: OomuTokens.surfaceMuted),
              itemBuilder: (context, index) {
                if (_searchResults.isEmpty && _searching) {
                  return _buildResultSkeleton();
                }
                if (_searchResults.isNotEmpty &&
                    index == _searchResults.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text('더 찾는 중이에요',
                          style: TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary)),
                    ),
                  );
                }
                if (_searchResults.isEmpty) {
                  final typed = _searchController.text.trim();
                  if (typed.length >= 2) {
                    final dong = globalData.userLocation.value.trim();
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      leading: CircleAvatar(
                        backgroundColor: coralAccent.withValues(alpha: 0.15),
                        radius: 20,
                        child: const Icon(Icons.add_location_alt_rounded, color: coralAccent),
                      ),
                      title: Text(typed, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('$dong $typed (직접 입력한 장소로 선택)'),
                      onTap: () {
                        _selectLocation(
                          _selectedLatLng,
                          typed,
                          '$dong $typed',
                          verifiedResult: PlaceSearchResult(
                            name: typed,
                            address: '$dong $typed',
                            category: '직접 입력',
                            latLng: _selectedLatLng,
                          ),
                        );
                      },
                    );
                  }
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                        '현재 설정한 동네의 장소를 찾지 못했어요. 장소명을 직접 입력하여 선택하거나 동네 설정을 확인해 주세요.'),
                  );
                }
                final item = _searchResults[index];
                final isSelected = _isSelectedResult(item);

                return ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  leading: CircleAvatar(
                    backgroundColor: isSelected ? coralAccent : surfaceColor,
                    radius: 20,
                    child: Icon(
                      item.category == '카페'
                          ? Icons.coffee_rounded
                          : (item.category == '맛집'
                              ? Icons.restaurant_rounded
                              : (item.category == '술집'
                                  ? Icons.wine_bar_rounded
                                  : Icons.place_rounded)),
                      color: isSelected ? Colors.white : textSecondary,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    item.name,
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w700,
                      fontSize: OomuTokens.fs14,
                      color: isSelected ? coralAccent : textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${item.address} · ${NaverMapService.formatDistanceFromNeighborhood(item.latLng.latitude, item.latLng.longitude)}',
                    style: const TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: OomuTokens.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle_rounded,
                          color: coralAccent, size: 22)
                      : null,
                  onTap: () {
                    _selectLocation(item.latLng, item.name, item.address,
                        verifiedResult: item);
                  },
                );
              },
            ),
          ),

          // 6. 하단 선택 확정 영역
          // 키보드가 올라와 있고 고른 장소가 없으면 목록 자리를 위해 숨긴다(고르면 키보드가 내려가며 나타난다).
          if (!(keyboardUp && _selectedResult == null))
          SafeArea(
            bottom: keyboardInset == 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                  16, keyboardUp ? 8 : 16, 16, keyboardUp ? 8 : 16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle_outline,
                          color: coralAccent, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _selectedPlaceName.isNotEmpty
                              ? _selectedPlaceName
                              : '선택된 장소 없음',
                          style: const TextStyle(
                              fontSize: OomuTokens.fs15,
                              fontWeight: FontWeight.w700,
                              color: textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (_selectedAddress.isNotEmpty && !keyboardUp)
                    Padding(
                      padding: const EdgeInsets.only(left: 24, top: 2),
                      child: Text(
                        _selectedAddress,
                        style:
                            const TextStyle(fontSize: OomuTokens.fs12, color: textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  SizedBox(height: keyboardUp ? 8 : 12),
                  SizedBox(
                    width: double.infinity,
                    height: keyboardUp ? 44 : 52,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: coralAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r16)),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.check_rounded, size: 20),
                      label: const Text('이 위치로 장소 설정하기',
                          style: TextStyle(
                              fontSize: OomuTokens.fs16, fontWeight: FontWeight.w700)),
                      onPressed: _selectedResult == null
                          ? null
                          : () => Navigator.pop(context, _selectedResult),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
