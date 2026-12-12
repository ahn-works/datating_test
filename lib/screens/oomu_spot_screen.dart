import '../services/naver_map_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../ui/oomu_tokens.dart';
import '../utils/app_image.dart';
import '../utils/global_data.dart';
import '../utils/meetup_member_helper.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import 'oomu_chat_room_screen.dart';

class SoSoSpotScreen extends StatefulWidget {
  /// 홈 '오늘 번개' 캐러셀 '더보기'에서 실제 모임(_loadedMeetups 번개 subset)을 받아
  /// 그대로 보여 준다. null이면(직접 진입 등) 샘플을 쓴다. (대표 지시: 실데이터 연결)
  final List<Map<String, dynamic>>? initialSpots;
  const SoSoSpotScreen({super.key, this.initialSpots});

  @override
  State<SoSoSpotScreen> createState() => _SoSoSpotScreenState();
}

class _SoSoSpotScreenState extends State<SoSoSpotScreen> {
  final Color textPrimary = OomuTokens.textPrimary;
  final Color textSecondary = OomuTokens.textSecondary;
  final Color surfaceColor = OomuTokens.bgCanvas;
  final Color coralAccent = OomuTokens.coral;
  final Color orangeAccent = OomuTokens.warning;

  int _selectedFilterIndex = 0;
  final List<String> _filters = [
    '전체 스팟',
    '10분 이내',
    '카페 & 디저트',
    '동네 술 한잔',
    '야외 액티비티'
  ];

  late Timer _ticker;
  int _secondsRemaining = 840; // 14 mins

  // 실제 표시 목록: 전달받은 실데이터 우선, 없으면 샘플(아래)로 폴백.
  late final List<Map<String, dynamic>> _spots =
      List<Map<String, dynamic>>.from(widget.initialSpots ?? _sampleSpots);

  // TODO(스토어 제출 직전): 아래 샘플 스팟 목록 삭제(실데이터 연결로 평소엔 미사용).
  final List<Map<String, dynamic>> _sampleSpots = [
    {
      'id': 'spot_01',
      'title': '홍대입구역 9번 출구 인생네컷 & 와플',
      'location': '마포구 홍대입구역 9번 출구 앞',
      'distance': '180m',
      'timeLeft': '8분 남음',
      'category': '카페 & 디저트',
      'members': '2/4',
      'host': '달콤한와플',
      'hostAvatar': 'assets/images/시연.png',
      'manner': 42.1,
      'tags': ['10분컷', '즉시합류', '인생네컷', '디저트'],
      'image': 'assets/images/cover_cafe.jpg',
      'isJoined': false,
    },
    {
      'id': 'spot_02',
      'title': '연남동 연트럴파크 돗자리 캔맥주 급구',
      'location': '마포구 경의선숲길 잔디광장',
      'distance': '350m',
      'timeLeft': '12분 남음',
      'category': '동네 술 한잔',
      'members': '3/4',
      'host': '연트럴피플',
      'hostAvatar': 'assets/images/정재.png',
      'manner': 39.4,
      'tags': ['돗자리구비', '노상맥주', '소셜다이닝'],
      'image': 'assets/images/cover_wine.jpg',
      'isJoined': false,
    },
    {
      'id': 'spot_03',
      'title': '성수동 서울숲 잔디마당 플랫화이트 번개',
      'location': '성동구 서울숲 메인 출구',
      'distance': '520m',
      'timeLeft': '15분 남음',
      'category': '카페 & 디저트',
      'members': '1/3',
      'host': '성수동힙스터',
      'hostAvatar': 'assets/images/지연.png',
      'manner': 43.0,
      'tags': ['에스프레소', '서울숲', '감성스팟'],
      'image': 'assets/images/cover_cafe.jpg',
      'isJoined': false,
    },
    {
      'id': 'spot_04',
      'title': '망원 한강공원 야경 산책 & 라면 먹방',
      'location': '마포구 망원 한강공원 편의점 앞',
      'distance': '750m',
      'timeLeft': '22분 남음',
      'category': '야외 액티비티',
      'members': '2/4',
      'host': '망원라이더',
      'hostAvatar': 'assets/images/지훈.png',
      'manner': 41.5,
      'tags': ['한강라면', '야외 액티비티', '힐링'],
      'image': 'assets/images/cover_running.jpg',
      'isJoined': false,
    },
  ];

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          if (_secondsRemaining > 0) {
            _secondsRemaining--;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  String _formatTimer(int totalSecs) {
    int m = totalSecs ~/ 60;
    int s = totalSecs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _openSpotDetail(Map<String, dynamic> spot) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SoSoSpotDetailScreen(spot: spot),
      ),
    );
  }

  void _showJoinModal(Map<String, dynamic> spot) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                      color: OomuTokens.border,
                      borderRadius: BorderRadius.circular(OomuTokens.r2)),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [OomuTokens.coral, OomuTokens.warning]),
                      borderRadius: BorderRadius.circular(OomuTokens.r8),
                    ),
                    child: const Text('소소스팟 즉시 합류',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: OomuTokens.fs12)),
                  ),
                  const Spacer(),
                  Text(_spotText(spot, 'distance').isEmpty ? '' : '거리 ${_spotText(spot, 'distance')}',
                      style: TextStyle(
                          color: orangeAccent,
                          fontWeight: FontWeight.w700,
                          fontSize: OomuTokens.fs13)),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _spotText(spot, 'title'),
                style: TextStyle(
                    fontSize: OomuTokens.fs18,
                    fontWeight: FontWeight.w700,
                    color: textPrimary),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.location_on, size: 16, color: orangeAccent),
                  const SizedBox(width: 4),
                  Expanded(
                      child: Text(_spotText(spot, 'location'),
                          style:
                              TextStyle(fontSize: OomuTokens.fs13, color: textSecondary))),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(OomuTokens.r16)),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundImage: appImg(spot['hostAvatar']),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${_spotText(spot, 'host')} (호스트)',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: OomuTokens.fs14,
                                color: textPrimary)),
                        const SizedBox(height: 2),
                        Text(
                            '${_spotManner(spot).isEmpty ? '' : '매너온도 ${_spotManner(spot)}°C • '}현재 ${MeetupMemberHelper.formatMembersLabel(spot)} 참여',
                            style:
                                TextStyle(fontSize: OomuTokens.fs12, color: textSecondary)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: coralAccent,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r16)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() {
                      spot['isJoined'] = true;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                            '[${spot['title']}] 스팟에 즉시 합류했습니다! 채팅방으로 이동합니다.'),
                        backgroundColor: coralAccent,
                      ),
                    );
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const ChatScreen()));
                  },
                  child: const Text(
                    '지금 바로 참여하기 (채팅방 입장)',
                    style: TextStyle(
                        fontSize: OomuTokens.fs16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: OomuTokens.border),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r16)),
                  ),
                  icon: const Icon(Icons.info_outline,
                      size: 18, color: OomuTokens.textSecondary),
                  label: Text('모임 상세 페이지 보기',
                      style: TextStyle(
                          color: textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: OomuTokens.fs14)),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openSpotDetail(spot);
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  void _showCreateSpotModal() {
    final titleCtrl = TextEditingController();
    final locationCtrl = TextEditingController(text: '홍대입구역 9번 출구 앞');
    int targetMinutes = 15;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                        color: OomuTokens.border,
                        borderRadius: BorderRadius.circular(OomuTokens.r2)),
                  ),
                ),
                const SizedBox(height: 18),
                Text('소소스팟 번개 개설하기',
                    style: TextStyle(
                        fontSize: OomuTokens.fs20,
                        fontWeight: FontWeight.w700,
                        color: textPrimary)),
                const SizedBox(height: 6),
                Text('지금 주변 10~30분 이내에 만날 즉석 모임을 만들어보세요.',
                    style: TextStyle(fontSize: OomuTokens.fs13, color: textSecondary)),
                const SizedBox(height: 20),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: '스팟 모임 제목',
                    hintText: '예) 15분 뒤 연트럴파크 벤치 커피 한잔!',
                    filled: true,
                    fillColor: surfaceColor,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: locationCtrl,
                  decoration: InputDecoration(
                    labelText: '만날 장소',
                    filled: true,
                    fillColor: surfaceColor,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),
                Text('모임 집결 시간',
                    style: TextStyle(
                        fontSize: OomuTokens.fs14,
                        fontWeight: FontWeight.bold,
                        color: textPrimary)),
                const SizedBox(height: 8),
                Row(
                  children: [10, 15, 20, 30].map((mins) {
                    final isSel = targetMinutes == mins;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setModalState(() => targetMinutes = mins),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isSel ? coralAccent : surfaceColor,
                            borderRadius: BorderRadius.circular(OomuTokens.r12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$mins분 후',
                            style: TextStyle(
                              color: isSel ? Colors.white : textPrimary,
                              fontWeight:
                                  isSel ? FontWeight.bold : FontWeight.w500,
                              fontSize: OomuTokens.fs13,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: coralAccent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OomuTokens.r16)),
                    ),
                    onPressed: () {
                      final title = titleCtrl.text.trim().isEmpty
                          ? '홍대 즉석 번개 스팟'
                          : titleCtrl.text.trim();
                      setState(() {
                        _spots.insert(0, {
                          'id': 'spot_${DateTime.now().millisecondsSinceEpoch}',
                          'title': title,
                          'location': locationCtrl.text,
                          'distance': '내 위치 (0m)',
                          'timeLeft': '$targetMinutes분 남음',
                          'category': '번개/스팟',
                          'members': '1/4',
                          'host': '매운맛킬러',
                          'hostAvatar': 'assets/images/민지.png',
                          'manner': 41.2,
                          'tags': ['방금개설', '실시간', '소소스팟'],
                          'image': 'assets/images/cover_food.jpg',
                          'isJoined': true,
                        });
                      });
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text('[$title] 소소스팟이 개설됐어요!'),
                            backgroundColor: coralAccent),
                      );
                    },
                    child: const Text('스팟 즉시 개설하기',
                        style: TextStyle(
                            fontSize: OomuTokens.fs16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [OomuTokens.coral, OomuTokens.warning]),
                borderRadius: BorderRadius.circular(OomuTokens.r8),
              ),
              child: const Text('LIVE',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: OomuTokens.fs11)),
            ),
            const SizedBox(width: 8),
            Text('소소스팟 (SoSo Spot)',
                style: TextStyle(
                    color: textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: OomuTokens.fs18)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.my_location, color: orangeAccent),
            tooltip: '주변 스팟 새로고침',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('내 주변 1km 실시간 스팟을 새로고침했습니다')),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [OomuTokens.textPrimary, OomuTokens.textPrimary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(OomuTokens.r20),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 6)),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                                color: OomuTokens.verified,
                                shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          const Text('실시간 번개 활성화',
                              style: TextStyle(
                                  color: OomuTokens.verified,
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          Text('다음 자동 갱신 ${_formatTimer(_secondsRemaining)}',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: OomuTokens.fs11)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '지금 내 주변 10분 컷 핫플\n실시간으로 즉시 합류해보세요!',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: OomuTokens.fs15,
                            fontWeight: FontWeight.w700,
                            height: 1.3),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: _showCreateSpotModal,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [OomuTokens.coral, OomuTokens.warning]),
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, color: Colors.white, size: 16),
                        SizedBox(width: 4),
                        Text('스팟 개설',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: OomuTokens.fs13)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Filter bar
          SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              itemCount: _filters.length,
              itemBuilder: (context, index) {
                final isSel = _selectedFilterIndex == index;
                return GestureDetector(
                  onTap: () => setState(() => _selectedFilterIndex = index),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSel ? OomuTokens.textPrimary : surfaceColor,
                      borderRadius: BorderRadius.circular(OomuTokens.r16),
                      border: Border.all(
                          color: isSel
                              ? OomuTokens.textPrimary
                              : OomuTokens.border),
                    ),
                    child: Text(
                      _filters[index],
                      style: TextStyle(
                        color: isSel ? Colors.white : OomuTokens.textPrimary,
                        fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                        fontSize: OomuTokens.fs13,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Spots List
          Expanded(
            child: Builder(builder: (context) {
              final filtered = _spots.where((spot) {
                if (_selectedFilterIndex == 0) return true;
                if (_selectedFilterIndex == 1) {
                  final left = spot['timeLeft']?.toString() ?? '';
                  final mins = int.tryParse(
                          RegExp(r'\d+').firstMatch(left)?.group(0) ?? '99') ??
                      99;
                  return mins <= 10;
                }
                final filterClean = _filters[_selectedFilterIndex]
                    .replaceAll(RegExp(r'[^가-힣a-zA-Z0-9 &]'), '')
                    .trim();
                final cat = spot['category']?.toString() ?? '';
                return cat.contains(filterClean) || filterClean.contains(cat);
              }).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.search_off_rounded,
                          size: 48,
                          color: textSecondary.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      Text('해당 카테고리의 진행 중인 스팟이 없습니다.',
                          style: TextStyle(
                              color: textSecondary,
                              fontSize: OomuTokens.fs14,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final spot = filtered[index];
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openSpotDetail(spot),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(OomuTokens.r20),
                        border: Border.all(color: OomuTokens.border),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 14,
                              offset: const Offset(0, 6)),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: OomuTokens.primarySubtle,
                                      borderRadius: BorderRadius.circular(OomuTokens.r6)),
                                  child: Text(_spotText(spot, 'timeLeft'),
                                      style: TextStyle(
                                          color: coralAccent,
                                          fontWeight: FontWeight.bold,
                                          fontSize: OomuTokens.fs11)),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: surfaceColor,
                                      borderRadius: BorderRadius.circular(OomuTokens.r6)),
                                  child: Text(_spotText(spot, 'category'),
                                      style: TextStyle(
                                          color: textSecondary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: OomuTokens.fs11)),
                                ),
                                const Spacer(),
                                Text(_spotText(spot, 'distance'),
                                    style: TextStyle(
                                        color: orangeAccent,
                                        fontWeight: FontWeight.bold,
                                        fontSize: OomuTokens.fs12)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _spotText(spot, 'title'),
                              style: TextStyle(
                                  fontSize: OomuTokens.fs16,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.location_on_outlined,
                                    size: 14, color: textSecondary),
                                const SizedBox(width: 4),
                                Expanded(
                                    child: Text(_spotText(spot, 'location'),
                                        style: TextStyle(
                                            fontSize: OomuTokens.fs12,
                                            color: textSecondary))),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              runSpacing: 6,
                              children: _spotTags(spot)
                                  .map((t) => Container(
                                        margin: const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                            color: surfaceColor,
                                            borderRadius:
                                                BorderRadius.circular(OomuTokens.r6)),
                                        child: Text('#$t',
                                            style: const TextStyle(
                                                fontSize: OomuTokens.fs11,
                                                color: OomuTokens.textSecondary,
                                                fontWeight: FontWeight.w600)),
                                      ))
                                  .toList(),
                            ),
                            const SizedBox(height: 14),
                            Divider(height: 1, color: surfaceColor),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundImage: appImg(spot['hostAvatar']),
                                ),
                                const SizedBox(width: 8),
                                Text(_spotText(spot, 'host'),
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs13,
                                        fontWeight: FontWeight.bold,
                                        color: textPrimary)),
                                const SizedBox(width: 6),
                                Text(_spotManner(spot).isEmpty ? '' : '${_spotManner(spot)}°C',
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs12,
                                        color: orangeAccent,
                                        fontWeight: FontWeight.w700)),
                                const Spacer(),
                                Container(
                                  margin: const EdgeInsets.only(right: 10),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: surfaceColor,
                                      borderRadius: BorderRadius.circular(OomuTokens.r6)),
                                  child: Text('${MeetupMemberHelper.formatMembersLabel(spot)} 참여',
                                      style: TextStyle(
                                          fontSize: OomuTokens.fs12,
                                          fontWeight: FontWeight.bold,
                                          color: textPrimary)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: spot['isJoined'] == true
                                        ? OomuTokens.verified
                                        : coralAccent,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(OomuTokens.r10)),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 8),
                                  ),
                                  onPressed: () {
                                    if (spot['isJoined'] == true) {
                                      Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const ChatScreen()));
                                    } else {
                                      _showJoinModal(spot);
                                    }
                                  },
                                  child: Text(
                                    spot['isJoined'] == true
                                        ? '참여중 (채팅)'
                                        : '즉시 합류',
                                    style: const TextStyle(
                                        fontSize: OomuTokens.fs12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: coralAccent,
        elevation: 6,
        icon: const Icon(Icons.bolt, color: Colors.white),
        label: const Text('번개 스팟 열기',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        onPressed: _showCreateSpotModal,
      ),
    );
  }
}

class SoSoSpotDetailScreen extends StatefulWidget {
  final Map<String, dynamic> spot;

  const SoSoSpotDetailScreen({super.key, required this.spot});

  @override
  State<SoSoSpotDetailScreen> createState() => _SoSoSpotDetailScreenState();
}

class _SoSoSpotDetailScreenState extends State<SoSoSpotDetailScreen> {
  final Color textPrimary = OomuTokens.textPrimary;
  final Color textSecondary = OomuTokens.textSecondary;
  final Color surfaceColor = OomuTokens.bgCanvas;
  final Color coralAccent = OomuTokens.coral;
  final Color orangeAccent = OomuTokens.warning;

  bool _isJoined = false;

  @override
  void initState() {
    super.initState();
    _isJoined = widget.spot['isJoined'] == true;
  }

  void _joinSpot() {
    final activeUid = globalData.currentUserId.value.trim();
    if (activeUid.isEmpty || activeUid == 'guest') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('로그인 후 번개 스팟에 합류할 수 있어요.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen(initialStage: 2)),
      );
      return;
    }

    setState(() {
      _isJoined = true;
      widget.spot['isJoined'] = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('[${widget.spot['title']}] 스팟에 즉시 합류했습니다!'),
        backgroundColor: coralAccent,
      ),
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OOMUChatScreen(
          title: widget.spot['title'] ?? '소소스팟 실시간 번개',
          memberCount: 4,
          chatRoomId: 'room_${widget.spot['id'] ?? 'spot_01'}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spot = widget.spot;
    final title = spot['title'] ?? '소소스팟 실시간 번개';
    final location = spot['location'] ?? '마포구 서교동';
    final distance = spot['distance'] ?? '도보 180m';
    final timeLeft = spot['timeLeft'] ?? '10분 남음';
    final members = MeetupMemberHelper.formatMembersLabel(spot);
    final host = spot['host'] ?? '스팟호스트';
    final hostAvatar = spot['hostAvatar'] ?? 'assets/images/민지.png';
    final manner = spot['manner'] ?? 42.0;
    final image = spot['image'] ?? 'assets/images/cover_cafe.jpg';
    final List<dynamic> tags = spot['tags'] is List
        ? _spotTags(spot)
        : ['10분컷', '즉시합류', '동네친구'];

    return Scaffold(
      backgroundColor: surfaceColor,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: Colors.white,
            elevation: 0,
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: CircleAvatar(
                backgroundColor: Colors.black.withValues(alpha: 0.4),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: Colors.white, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Image(
                    image: appImg(image),
                    fit: BoxFit.cover,
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.55),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.75),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 16,
                    left: 20,
                    right: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: coralAccent,
                                borderRadius: BorderRadius.circular(OomuTokens.r6),
                              ),
                              child: Text(
                                '$timeLeft',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: OomuTokens.fs11,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(OomuTokens.r6),
                              ),
                              child: Text(
                                '$distance',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: OomuTokens.fs11,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: OomuTokens.fs20,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Location Card with navigation
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(OomuTokens.r16),
                      border: Border.all(color: OomuTokens.primarySubtle),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: coralAccent.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.place_rounded,
                              color: coralAccent, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('실시간 집결 장소',
                                  style: TextStyle(
                                      fontSize: OomuTokens.fs11,
                                      color: textSecondary,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text(location,
                                  style: TextStyle(
                                      fontSize: OomuTokens.fs14,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary)),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () =>
                              NaverMapService.launchDirections(location),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: coralAccent),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(OomuTokens.r8)),
                          ),
                          child: Text('길찾기',
                              style: TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  color: coralAccent,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Host & Members Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(OomuTokens.r16),
                      border: Border.all(color: OomuTokens.primarySubtle),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundImage: appImg(hostAvatar),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '$host (호스트)',
                                        style: TextStyle(
                                            fontSize: OomuTokens.fs14,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: OomuTokens.primarySubtle,
                                          borderRadius:
                                              BorderRadius.circular(OomuTokens.r4),
                                        ),
                                        child: Text(
                                          '$manner°C',
                                          style: TextStyle(
                                              fontSize: OomuTokens.fs11,
                                              fontWeight: FontWeight.bold,
                                              color: coralAccent),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text('현재 $members 참여 중 · 동네 이웃 인증 완료',
                                      style: TextStyle(
                                          fontSize: OomuTokens.fs12,
                                          color: textSecondary)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20, color: OomuTokens.primarySubtle),
                        Row(
                          children: [
                            const Text('참여 중인 이웃:',
                                style: TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    fontWeight: FontWeight.bold,
                                    color: OomuTokens.textSecondary)),
                            const SizedBox(width: 8),
                            CircleAvatar(
                                radius: 12,
                                backgroundImage: appImg(hostAvatar)),
                            const SizedBox(width: 4),
                            CircleAvatar(
                                radius: 12,
                                backgroundImage:
                                    appImg('assets/images/정재.png')),
                            const SizedBox(width: 4),
                            Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                  color: OomuTokens.primarySubtle,
                                  shape: BoxShape.circle),
                              child: const Icon(Icons.add,
                                  size: 14, color: Colors.grey),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Tags Wrap
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: tags
                        .map((t) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(OomuTokens.r8),
                                border:
                                    Border.all(color: OomuTokens.primarySubtle),
                              ),
                              child: Text(
                                '#$t',
                                style: const TextStyle(
                                    fontSize: OomuTokens.fs12,
                                    fontWeight: FontWeight.bold,
                                    color: OomuTokens.textSecondary),
                              ),
                            ))
                        .toList(),
                  ),

                  const SizedBox(height: 14),

                  // Realtime Spot Notice
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: OomuTokens.primarySubtle,
                      borderRadius: BorderRadius.circular(OomuTokens.r14),
                      border: Border.all(color: OomuTokens.primaryBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.info_outline,
                                size: 16, color: coralAccent),
                            const SizedBox(width: 6),
                            Text('소소스팟 이용 수칙',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: OomuTokens.fs13,
                                    color: coralAccent)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '• 10~30분 이내 즉시 모이는 실시간 번개 모임입니다.\n'
                          '• 약속 장소에 도착 후 [체크인]을 눌러 출석을 인증해주세요.\n'
                          '• N빵 더치페이 기능 및 안심귀가 서비스가 채팅방에서 지원됩니다.',
                          style: TextStyle(
                              fontSize: OomuTokens.fs12, height: 1.5, color: textSecondary),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _joinSpot,
              icon: Icon(_isJoined ? Icons.chat_rounded : Icons.bolt_rounded,
                  size: 18, color: Colors.white),
              label: Text(
                _isJoined ? '참여 중 (채팅방 입장)' : '지금 바로 참여하기 (채팅방 입장)',
                style: const TextStyle(
                    fontSize: OomuTokens.fs15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _isJoined ? OomuTokens.verified : coralAccent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OomuTokens.r14)),
                elevation: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Firestore 실데이터 모임은 필드가 빠지거나(distance 등) 배열이 List<dynamic>으로 와서
// 강제 캐스팅(as List<String>)·null Text 가 카드 전체를 회색 오류 박스로 만든다.
// 표시용으로만 안전하게 문자열로 맞춘다(원본 map·필드명은 그대로 둔다).
String _spotText(Map<String, dynamic> spot, String key) {
  final v = spot[key];
  if (v == null) return '';
  return v.toString().trim();
}

String _spotManner(Map<String, dynamic> spot) {
  final m = _spotText(spot, 'manner');
  return m.isNotEmpty ? m : _spotText(spot, 'mannerTemp');
}

List<String> _spotTags(Map<String, dynamic> spot) {
  final raw = spot['tags'];
  if (raw is! List) return const <String>[];
  return raw
      .where((t) => t != null)
      .map((t) => t.toString().trim())
      .where((t) => t.isNotEmpty)
      .toList();
}
