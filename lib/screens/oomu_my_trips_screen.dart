import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../ui/oomu_tokens.dart';
import '../utils/app_image.dart';
import '../utils/global_data.dart';
import '../utils/meetup_member_helper.dart';
import '../utils/my_meetups.dart';
import '../widgets/my_past_meetups.dart';
import 'oomu_home_screen.dart';
import 'my_page_screen.dart';
import 'oomu_detail_screen.dart';
import 'oomu_chat_room_screen.dart';
import '../utils/oomu_nav.dart';

/// 내 모임 목록 정렬용: 최근에 만든 모임이 먼저. createdAt 이 없으면 가장 뒤.
int compareMeetupCreatedAtDesc(dynamic a, dynamic b) {
  final int ma = a is Timestamp ? a.millisecondsSinceEpoch : -1;
  final int mb = b is Timestamp ? b.millisecondsSinceEpoch : -1;
  return mb.compareTo(ma);
}

class OOMUMyTripsScreen extends StatefulWidget {
  const OOMUMyTripsScreen({super.key});

  @override
  State<OOMUMyTripsScreen> createState() => _OOMUMyTripsScreenState();
}

class _OOMUMyTripsScreenState extends State<OOMUMyTripsScreen>
    with SingleTickerProviderStateMixin {
  final Color textPrimary = OomuTokens.textPrimary;
  final Color textSecondary = OomuTokens.textSecondary;
  final Color surfaceColor = OomuTokens.surfaceMuted;
  final Color accentColor = OomuTokens.warning;
  final Color destructiveColor = OomuTokens.error;

  late TabController _tabController;

  // 승인 대기 신청(#132). 확인할 모임이 바뀔 때만 다시 읽는다(다시 그릴 때마다 읽지 않게).
  Future<Set<String>>? _pending;
  String _pendingKey = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    oomuChatStore.addListener(_onStoreUpdate);
  }

  @override
  void dispose() {
    oomuChatStore.removeListener(_onStoreUpdate);
    _tabController.dispose();
    super.dispose();
  }

  void _onStoreUpdate() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          tooltip: '뒤로',
          onPressed: () => oomuBack(context,
              fallback: (_) => const MyPageScreen()),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text('내 모임',
            style: TextStyle(
                color: textPrimary, fontSize: OomuTokens.fs24, fontWeight: FontWeight.w700)),
        bottom: TabBar(
          controller: _tabController,
          labelColor: textPrimary,
          unselectedLabelColor: textSecondary,
          indicatorColor: OomuTokens.coral,
          indicatorWeight: 3,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: OomuTokens.fs16),
          unselectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.w600, fontSize: OomuTokens.fs16),
          tabs: const [
            Tab(text: '참여 예정'),
            Tab(text: '내가 연 모임'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMyMeetupList(isHosting: false),
          _buildMyMeetupList(isHosting: true),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(context),
    );
  }

  Map<String, dynamic> _formatMeetup(Map<String, dynamic> data) {
    return {
      ...data,
      'id': data['id'],
      'title': (data['title'] ?? '동네 소셜 모임').toString(),
      'category': (data['category'] ?? '모임').toString(),
      'location': (data['location'] ?? '전남 여수시 화장동').toString(),
      'date': (data['date'] ?? data['timeStr'] ?? '이번 주말 저녁').toString(),
      'status': MeetupMemberHelper.formatStatusLabel(data),
      'members': '${MeetupMemberHelper.formatMembersLabel(data)}명',
      'imageUrl': (data['imageUrl'] ??
              data['coverImage'] ??
              data['image'] ??
              'assets/images/cover_food.jpg')
          .toString(),
    };
  }

  Future<Set<String>> _pendingAmong(String uid, List<String> ids) {
    final key = '$uid ${([...ids]..sort()).join(',')}';
    if (_pending == null || key != _pendingKey) {
      _pendingKey = key;
      _pending = findPending(
          ids,
          (id) async => (await FirebaseFirestore.instance
                  .collection('meetups')
                  .doc(id)
                  .collection('applications')
                  .doc(uid)
                  .get())
              .data()?['status']
              ?.toString());
    }
    return _pending!;
  }

  Widget _buildMyMeetupList({required bool isHosting}) {
    final currentUid = globalData.currentUserId.value.trim();
    final currentNick = globalData.userNickname.value.trim();
    final isGuest = currentUid.isEmpty || currentUid == 'guest';

    return StreamBuilder<QuerySnapshot>(
      stream: isGuest
          ? null
          : FirebaseFirestore.instance.collection('meetups').snapshots(),
      builder: (context, snapshot) {
        if (!isGuest && snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: OomuTokens.coral));
        }

        final docs = isGuest
            ? const <QueryDocumentSnapshot>[]
            : (snapshot.data?.docs ?? const <QueryDocumentSnapshot>[]);
        final List<Map<String, dynamic>> meetups = [];
        final List<Map<String, dynamic>> others = [];
        // 새로 만든 모임이 맨 아래로 밀려 안 보이는 문제: 최근 생성순으로 정렬
        final sortedDocs = [...docs]..sort((a, b) => compareMeetupCreatedAtDesc(
            (a.data() as Map)['createdAt'], (b.data() as Map)['createdAt']));

        for (final doc in sortedDocs) {
          final data = Map<String, dynamic>.from(doc.data() as Map);
          data['id'] = doc.id;
          final hostUid =
              (data['hostUid'] ?? data['creatorId'] ?? '').toString();
          final hostName = (data['hostName'] ?? data['host'] ?? '').toString();

          if (globalData.isTargetBlocked(uid: hostUid, nickname: hostName)) {
            continue;
          }

          if (isHosting) {
            final isHost = (currentUid.isNotEmpty && hostUid == currentUid) ||
                (currentNick.isNotEmpty && hostName == currentNick);
            if (isHost && !oomuChatStore.isRoomLeft(doc.id)) {
              meetups.add(_formatMeetup(data));
            }
          } else {
            if (MeetupMemberHelper.isGuestMember(data,
                    uid: currentUid, nick: currentNick) &&
                !oomuChatStore.isRoomLeft(doc.id)) {
              // 날짜로 나누기 전이라 화면용 기본값('이번 주말 저녁')을 아직 채우지 않는다.
              meetups.add(data);
            } else {
              others.add(data);
            }
          }
        }

        if (isHosting) return _buildMeetupCards(meetups, isHosting: true);

        final candidates =
            pendingCandidates(others, uid: currentUid, nick: currentNick);
        return FutureBuilder<Set<String>>(
          future: _pendingAmong(
              currentUid, [for (final m in candidates) m['id'].toString()]),
          builder: (context, pending) {
            final waiting = pending.data ?? const <String>{};
            final groups = splitMyMeetups(
                [...meetups, ...candidates.where((m) => waiting.contains(m['id']))]);
            if (groups.upcoming.isEmpty &&
                groups.past.isEmpty &&
                pending.connectionState != ConnectionState.done) {
              return const Center(
                  child: CircularProgressIndicator(color: OomuTokens.coral));
            }
            return _buildMeetupCards(
              groups.upcoming.map(_formatMeetup).toList(),
              isHosting: false,
              past: groups.past.map(_formatMeetup).toList(),
              pendingIds: waiting,
            );
          },
        );
      },
    );
  }

  Widget _buildMeetupCards(
    List<Map<String, dynamic>> meetups, {
    required bool isHosting,
    List<Map<String, dynamic>> past = const [],
    Set<String> pendingIds = const {},
  }) {
    if (meetups.isEmpty && past.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.event_available_outlined,
                  size: 56, color: textSecondary.withValues(alpha: 0.4)),
              const SizedBox(height: 16),
              Text(
                isHosting ? '개설한 모임이 없습니다.' : '참여 중인 모임이 없습니다.',
                style: TextStyle(
                    fontSize: OomuTokens.fs16,
                    fontWeight: FontWeight.bold,
                    color: textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                '동네 이웃들과 함께할 새로운 모임을 찾아보세요!',
                style: TextStyle(fontSize: OomuTokens.fs13, color: textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              const OOMUHomeScreen(initialTab: 0)));
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: OomuTokens.coral,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OomuTokens.r12)),
                ),
                child: const Text('모임 둘러보기',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: OomuTokens.fs13)),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
          24, 24, 24, OomuTokens.listBottomWithTabs),
      itemCount: meetups.length + (past.isEmpty ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == meetups.length) {
          return MyPastMeetups(
            meetups: past,
            onTap: (meetup) => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => OOMUDetailScreen(meetup: meetup))),
          );
        }
        final meetup = meetups[index];
        final isPending = pendingIds.contains(meetup['id']);
        return GestureDetector(
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => OOMUDetailScreen(meetup: meetup))),
            child: Container(
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(OomuTokens.r24),
                border: Border.all(color: OomuTokens.border),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 20,
                      offset: const Offset(0, 10))
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 120,
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(OomuTokens.r24)),
                      image: DecorationImage(
                          image: appImg(meetup['imageUrl']),
                          fit: BoxFit.cover),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(OomuTokens.r24)),
                        gradient: LinearGradient(
                            colors: [
                              Colors.black.withValues(alpha: 0.5),
                              Colors.transparent
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.center),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(OomuTokens.r8)),
                            child: Text(
                                (meetup['category'] ?? '모임').toString(),
                                style: TextStyle(
                                    color: textPrimary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: OomuTokens.fs12)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                  (meetup['title'] ?? '').toString(),
                                  style: TextStyle(
                                      fontSize: OomuTokens.fs18,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            Container(
                              margin: const EdgeInsets.only(left: 12),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                  color: isHosting
                                      ? surfaceColor
                                      : isPending
                                          ? OomuTokens.warningBg
                                          : OomuTokens.infoBg,
                                  borderRadius: BorderRadius.circular(OomuTokens.r8)),
                              child: Text(
                                  isHosting
                                      ? (meetup['status'] ?? '모집 중').toString()
                                      : isPending
                                          ? '승인 대기'
                                          : '참여 확정',
                                  style: TextStyle(
                                      fontSize: OomuTokens.fs12,
                                      color: isHosting || isPending
                                          ? textPrimary
                                          : OomuTokens.info,
                                      fontWeight: FontWeight.bold)),
                            )
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Icon(Icons.location_on_outlined,
                                size: 16, color: textSecondary),
                            const SizedBox(width: 4),
                            Text((meetup['location'] ?? '').toString(),
                                style: TextStyle(
                                    fontSize: OomuTokens.fs13, color: textSecondary)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.access_time,
                                    size: 16, color: textSecondary),
                                const SizedBox(width: 4),
                                Text((meetup['date'] ?? '').toString(),
                                    style: TextStyle(
                                        fontSize: OomuTokens.fs13,
                                        color: textSecondary)),
                              ],
                            ),
                            Text(
                                '${MeetupMemberHelper.formatMembersLabel(meetup)} 참여중',
                                style: TextStyle(
                                    fontSize: OomuTokens.fs13,
                                    color: textSecondary,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ));
      },
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    const coralAccent = OomuTokens.coral;
    return BottomNavigationBar(
      currentIndex: 4,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: coralAccent,
      unselectedItemColor: OomuTokens.textSecondary,
      showUnselectedLabels: true,
      selectedLabelStyle:
          const TextStyle(fontWeight: FontWeight.w700, fontSize: OomuTokens.fs11),
      unselectedLabelStyle:
          const TextStyle(fontWeight: FontWeight.w600, fontSize: OomuTokens.fs11),
      elevation: 20,
      backgroundColor: Colors.white,
      onTap: (index) {
        if (index <= 2) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (_) => OOMUHomeScreen(initialTab: index)));
        } else if (index == 3) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (_) => const OOMUHomeScreen(initialTab: 3)));
        } else if (index == 4) {
          Navigator.pushReplacement(
              context, MaterialPageRoute(builder: (_) => const MyPageScreen()));
        }
      },
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.home_outlined, size: 24),
          activeIcon: Icon(Icons.home, size: 24),
          label: '동네모임',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.group_outlined, size: 24),
          activeIcon: Icon(Icons.group, size: 24),
          label: '커뮤니티',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.explore_outlined, size: 24),
          activeIcon: Icon(Icons.explore, size: 24),
          label: '발견',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.chat_bubble_outline, size: 23),
          activeIcon: Icon(Icons.chat_bubble, size: 23),
          label: '채팅',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.person_outline, size: 24),
          activeIcon: Icon(Icons.person, size: 24),
          label: 'MY',
        ),
      ],
    );
  }
}
