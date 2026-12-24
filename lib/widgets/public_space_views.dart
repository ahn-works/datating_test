import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/naver_map_service.dart';
import '../ui/oomu_button.dart';
import '../ui/oomu_chip.dart';
import '../ui/oomu_info_row.dart';
import '../ui/oomu_login_prompt.dart';
import '../ui/oomu_section_header.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_skeleton.dart';
import '../ui/oomu_tokens.dart';
import '../utils/global_data.dart';
import '../utils/public_spaces.dart';
import 'discovery_failure_band.dart';

typedef PublicSpaceLoader = Future<List<PublicSpace>> Function(
    PublicSpaceType type, String region);

/// 공유누리 예약 페이지를 연다. 예약 주소가 없으면 네이버 지도에서 보여 준다.
Future<void> openPublicSpace(BuildContext context, PublicSpace space) =>
    _openOrTell(
        context,
        () => space.reserveUrl.isEmpty
            ? NaverMapService.launchDirections(space.name,
                lat: space.lat, lng: space.lng)
            : launchUrl(Uri.parse(space.reserveUrl),
                mode: LaunchMode.externalApplication));

/// 바깥 페이지를 열고, 못 열었으면 알려 준다.
Future<void> _openOrTell(
    BuildContext context, Future<bool> Function() open) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await open();
  } catch (e) {
    debugPrint('[public_space] 열기 실패: $e');
  }
  if (!opened) {
    messenger.showSnackBar(
        const SnackBar(content: Text('페이지를 열지 못했어요. 잠시 뒤 다시 눌러 주세요.')));
  }
}

IconData _iconOf(PublicSpaceType type) => switch (type) {
      PublicSpaceType.meeting => Icons.meeting_room_outlined,
      PublicSpaceType.culture => Icons.theater_comedy_outlined,
      PublicSpaceType.parking => Icons.local_parking_rounded,
    };

const TextStyle _captionStyle = TextStyle(
  fontFamily: OomuTokens.fontFamily,
  fontFamilyFallback: OomuTokens.fontFallback,
  fontSize: OomuTokens.fs13,
  color: OomuTokens.textSecondary,
);

/// 공공 공간 목록. 불러오는 중·없음·실패를 스스로 보여 주고, [maxRows] 를 넘으면
/// '더 보기'로 전체를 시트에 띄운다. [actionLabel] 이 있으면 줄 끝에 버튼을 둔다.
/// [onMuted] 는 회색 카드 안에 놓을 때 켠다(아이콘 칸·자리 표시가 바탕에 묻히지 않게).
class PublicSpaceList extends StatefulWidget {
  const PublicSpaceList({
    super.key,
    required this.type,
    required this.region,
    required this.maxRows,
    required this.onTap,
    this.actionLabel,
    this.onMuted = false,
    this.loader = loadPublicSpacesNearRegion,
  });

  final PublicSpaceType type;
  final String region;
  final int maxRows;
  final ValueChanged<PublicSpace> onTap;
  final String? actionLabel;
  final bool onMuted;
  final PublicSpaceLoader loader;

  @override
  State<PublicSpaceList> createState() => _PublicSpaceListState();
}

class _PublicSpaceListState extends State<PublicSpaceList> {
  List<PublicSpace>? _spaces;
  bool _failed = false;
  bool _noRegion = false;
  bool _loading = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PublicSpaceList old) {
    super.didUpdateWidget(old);
    if (old.type != widget.type || old.region != widget.region) {
      _spaces = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    _loading = true;
    List<PublicSpace>? spaces;
    var noRegion = false;
    try {
      spaces = await widget.loader(widget.type, widget.region);
    } catch (e) {
      noRegion = e is PublicSpaceException && e.code == 'REGION_NOT_FOUND';
      debugPrint('[public_space] ${widget.type.name} 실패: $e');
    }
    // 종류를 바꾼 뒤 늦게 온 앞의 응답은 버린다.
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      _spaces = spaces;
      _failed = spaces == null;
      _noRegion = noRegion;
    });
  }

  Future<void> _showAll(List<PublicSpace> spaces) async {
    final picked = await OomuSheet.show<PublicSpace>(
      context: context,
      builder: (ctx) => OomuSheet(
        title: '가까운 ${widget.type.label}',
        subtitle: '10km 안에서 가까운 순이에요',
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(
                horizontal: OomuTokens.pagePadding, vertical: OomuTokens.s8),
            itemCount: spaces.length,
            itemBuilder: (_, i) => _PublicSpaceRow(
              type: widget.type,
              space: spaces[i],
              actionLabel: widget.actionLabel,
              onTap: () => Navigator.pop(ctx, spaces[i]),
            ),
          ),
        ),
      ),
    );
    if (picked != null && mounted) widget.onTap(picked);
  }

  @override
  Widget build(BuildContext context) {
    final spaces = _spaces;
    if (_failed && _noRegion) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: OomuTokens.s12),
        child: Text(
            widget.region.trim().isEmpty
                ? '동네를 먼저 설정하면 가까운 곳을 보여 드려요'
                : '우리 동네 위치를 찾지 못했어요',
            style: _captionStyle),
      );
    }
    if (_failed) {
      return DiscoveryFailureBand(
        message: '${widget.type.label} 목록을 불러오지 못했어요',
        retrying: _loading,
        onRetry: () => setState(() {
          _load();
        }),
      );
    }
    if (spaces == null) {
      final color =
          widget.onMuted ? OomuTokens.surface : OomuTokens.surfaceMuted;
      return Column(
        children: [
          for (var i = 0; i < widget.maxRows; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: OomuTokens.s8),
              child: Row(
                children: [
                  OomuSkeleton(
                      width: 44,
                      height: 44,
                      radius: OomuTokens.r12,
                      color: color),
                  const SizedBox(width: OomuTokens.s12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OomuSkeleton(width: 140, height: 14, color: color),
                      const SizedBox(height: OomuTokens.s8),
                      OomuSkeleton(width: 90, height: 12, color: color),
                    ],
                  ),
                ],
              ),
            ),
        ],
      );
    }
    if (spaces.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: OomuTokens.s12),
        child:
            Text('10km 안에 등록된 ${widget.type.label}이 없어요', style: _captionStyle),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final space in spaces.take(widget.maxRows))
          _PublicSpaceRow(
            type: widget.type,
            space: space,
            actionLabel: widget.actionLabel,
            onMuted: widget.onMuted,
            onTap: () => widget.onTap(space),
          ),
        if (spaces.length > widget.maxRows)
          OomuButton.text(
            label: '더 보기',
            fullWidth: true,
            onPressed: () => _showAll(spaces),
          ),
      ],
    );
  }
}

class _PublicSpaceRow extends StatelessWidget {
  const _PublicSpaceRow({
    required this.type,
    required this.space,
    required this.onTap,
    this.actionLabel,
    this.onMuted = false,
  });

  final PublicSpaceType type;
  final PublicSpace space;
  final VoidCallback onTap;
  final String? actionLabel;
  final bool onMuted;

  @override
  Widget build(BuildContext context) {
    final distance = NaverMapService.formatDistance(space.meters.toDouble());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OomuTokens.r12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OomuTokens.s8),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: onMuted ? OomuTokens.surface : OomuTokens.surfaceMuted,
                borderRadius: BorderRadius.circular(OomuTokens.r12),
              ),
              child: Icon(_iconOf(type),
                  size: 20, color: OomuTokens.textSecondary),
            ),
            const SizedBox(width: OomuTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    space.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: OomuTokens.fontFamily,
                      fontFamilyFallback: OomuTokens.fontFallback,
                      fontSize: OomuTokens.fs15,
                      fontWeight: OomuTokens.w600,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: OomuTokens.s4),
                  Text(
                    [distance, space.shortAddress]
                        .where((t) => t.isNotEmpty)
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _captionStyle,
                  ),
                ],
              ),
            ),
            const SizedBox(width: OomuTokens.s8),
            if (actionLabel == null)
              const Icon(Icons.chevron_right_rounded,
                  size: 20, color: OomuTokens.textTertiary)
            else
              Container(
                height: 44,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s16),
                decoration: BoxDecoration(
                  color: OomuTokens.surface,
                  borderRadius: BorderRadius.circular(OomuTokens.r12),
                  border: Border.all(color: OomuTokens.lineStrong),
                ),
                child: Text(
                  actionLabel!,
                  style: const TextStyle(
                    fontFamily: OomuTokens.fontFamily,
                    fontFamilyFallback: OomuTokens.fontFallback,
                    fontSize: OomuTokens.fs14,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.textPrimary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A. 모임 열기의 장소 아래 '빌릴 수 있는 공공 공간'. 고른 뒤에는 예약 안내로 바뀐다.
class PublicSpacePicker extends StatelessWidget {
  const PublicSpacePicker({
    super.key,
    required this.region,
    required this.selected,
    required this.onSelect,
    this.loader = loadPublicSpacesNearRegion,
  });

  final String region;
  final PublicSpace? selected;
  final ValueChanged<PublicSpace> onSelect;
  final PublicSpaceLoader loader;

  @override
  Widget build(BuildContext context) {
    final picked = selected;
    return Container(
      margin: const EdgeInsets.only(top: OomuTokens.s12),
      padding: const EdgeInsets.all(OomuTokens.s16),
      decoration: BoxDecoration(
        color: OomuTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            picked == null ? '빌릴 수 있는 공공 공간' : '이 공간은 따로 예약해야 해요',
            style: const TextStyle(
              fontFamily: OomuTokens.fontFamily,
              fontFamilyFallback: OomuTokens.fontFallback,
              fontSize: OomuTokens.fs16,
              fontWeight: OomuTokens.w600,
              color: OomuTokens.textPrimary,
            ),
          ),
          const SizedBox(height: OomuTokens.s4),
          Text(
            picked == null
                ? '우리 동네에서 가까운 순이에요'
                : '모임을 열어도 자리가 잡히지 않아요. 비용과 시간을 먼저 확인해 주세요.',
            style: _captionStyle,
          ),
          const SizedBox(height: OomuTokens.s8),
          if (picked == null)
            PublicSpaceList(
              type: PublicSpaceType.meeting,
              region: region,
              maxRows: 2,
              actionLabel: '선택',
              onMuted: true,
              onTap: onSelect,
              loader: loader,
            )
          else
            OomuButton.secondary(
              label: picked.reserveUrl.isEmpty ? '지도에서 보기' : '예약 페이지 보기',
              size: OomuButtonSize.small,
              onPressed: () => openPublicSpace(context, picked),
            ),
        ],
      ),
    );
  }
}

/// B. 발견 탭의 '우리 동네 공공 공간'.
class PublicSpaceSection extends StatefulWidget {
  const PublicSpaceSection({
    super.key,
    required this.region,
    this.loader = loadPublicSpacesNearRegion,
  });

  final String region;
  final PublicSpaceLoader loader;

  @override
  State<PublicSpaceSection> createState() => _PublicSpaceSectionState();
}

class _PublicSpaceSectionState extends State<PublicSpaceSection> {
  PublicSpaceType _type = PublicSpaceType.meeting;

  Future<void> _login() async {
    await promptLogin(context, message: '로그인하면 우리 동네 공공 공간을 볼 수 있어요.');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const OomuSectionHeader(
          title: '우리 동네 공공 공간',
          subtitle: '나라에서 빌려주는 공간이에요 · 공유누리',
        ),
        const SizedBox(height: OomuTokens.s8),
        if (globalData.isGuest)
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: OomuTokens.pagePadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('로그인하면 가까운 회의실·공연장·주차장을 볼 수 있어요',
                    style: _captionStyle),
                const SizedBox(height: OomuTokens.s12),
                OomuButton.secondary(
                  label: '로그인하기',
                  size: OomuButtonSize.small,
                  onPressed: _login,
                ),
              ],
            ),
          )
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding:
                const EdgeInsets.symmetric(horizontal: OomuTokens.pagePadding),
            child: Row(
              children: [
                for (final type in PublicSpaceType.values)
                  Padding(
                    padding: const EdgeInsets.only(right: OomuTokens.s8),
                    child: OomuChip(
                      label: type.label,
                      isSelected: _type == type,
                      onTap: () => setState(() => _type = type),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: OomuTokens.pagePadding),
            child: PublicSpaceList(
              type: _type,
              region: widget.region,
              maxRows: 3,
              onTap: (space) => openPublicSpace(context, space),
              loader: widget.loader,
            ),
          ),
        ],
      ],
    );
  }
}

/// C. 모임 상세의 '주차' 한 줄. 모임 장소에서 걸어갈 만한 거리(1km)에 있을 때만 보인다.
/// 있으면 좋은 정보라 불러오는 중·없음·실패에는 아무것도 그리지 않는다.
class NearbyParkingRow extends StatefulWidget {
  const NearbyParkingRow({
    super.key,
    required this.lat,
    required this.lng,
    this.loader = fetchPublicSpaces,
  });

  final double lat;
  final double lng;
  final Future<List<PublicSpace>> Function(
      PublicSpaceType type, double lat, double lng) loader;

  @override
  State<NearbyParkingRow> createState() => _NearbyParkingRowState();
}

class _NearbyParkingRowState extends State<NearbyParkingRow> {
  PublicSpace? _parking;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NearbyParkingRow old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat || old.lng != widget.lng) {
      _parking = null;
      _load();
    }
  }

  Future<void> _load() async {
    if (globalData.isGuest) return; // 서버가 로그인한 사람에게만 준다.
    final request = ++_request;
    try {
      final spaces =
          await widget.loader(PublicSpaceType.parking, widget.lat, widget.lng);
      if (!mounted || request != _request) return;
      if (spaces.isNotEmpty && spaces.first.meters <= 1000) {
        setState(() => _parking = spaces.first);
      }
    } catch (e) {
      debugPrint('[public_space] 주차장 실패: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final parking = _parking;
    if (parking == null) return const SizedBox.shrink();
    return InkWell(
      onTap: () => _openOrTell(
          context,
          () => NaverMapService.launchDirections(parking.name,
              lat: parking.lat, lng: parking.lng)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: OomuInfoRow(
          icon: Icons.local_parking_rounded,
          label: '주차',
          value:
              '${parking.name} ${NaverMapService.formatDistance(parking.meters.toDouble())}',
          trailing: const Icon(Icons.chevron_right_rounded,
              size: 20, color: OomuTokens.textTertiary),
        ),
      ),
    );
  }
}
