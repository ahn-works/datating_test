import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../services/chat_repository.dart';
import '../ui/oomu_avatar.dart';
import '../ui/oomu_empty_state.dart';
import '../ui/oomu_tokens.dart';
import '../utils/global_data.dart';
import '../utils/firestore_time.dart';
import '../utils/meetup_schedule.dart';
import 'home/home_bottom_inset.dart';
import 'login_screen.dart';
import 'oomu_chat_room_screen.dart';
import 'oomu_home_screen.dart';

class ChatScreen extends StatefulWidget {
  final bool isEmbedded;
  final VoidCallback? onExplore;
  final ChatRepository? repository;

  /// 모임 시작 시각(한국 시각 벽시계 값)을 읽는다. 테스트에서 바꿔 끼운다.
  final Future<DateTime?> Function(String meetupId)? meetupStart;

  const ChatScreen({
    super.key,
    this.isEmbedded = false,
    this.onExplore,
    this.repository,
    this.meetupStart,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatRepository _repo;
  StreamSubscription<String?>? _session;
  Stream<List<ChatData>>? _rooms;
  String? _uid;
  int _generation = 0;
  String _search = '';
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? const FirestoreChatRepository();
    _bind();
    _session = _repo.sessionChanges.listen((_) {
      if (mounted) setState(_bind);
    });
  }

  // 방의 모임 시작 시각. null 은 일정을 모르는 방. 방마다 한 번만 읽는다.
  final Map<String, DateTime?> _starts = {};
  final Set<String> _loadingStarts = {};

  String _meetupIdOf(ChatData room) =>
      (room['meetupId'] ?? room['id'] ?? '').toString();

  Future<DateTime?> _readMeetupStart(String meetupId) async {
    final read = widget.meetupStart;
    if (read != null) return read(meetupId);
    if (Firebase.apps.isEmpty) return null;
    final doc = await FirebaseFirestore.instance
        .collection('meetups')
        .doc(meetupId)
        .get();
    return MeetupSchedule.startOf(doc.data());
  }

  void _loadStarts(List<ChatData> rooms) {
    for (final room in rooms) {
      final id = _meetupIdOf(room);
      if (id.isEmpty || _starts.containsKey(id) || !_loadingStarts.add(id)) {
        continue;
      }
      _readMeetupStart(id).catchError((Object e) {
        // 못 읽으면 모르는 일정으로 둔다. 채팅 탭에 다시 들어오면 다시 읽는다.
        debugPrint('[chat_screen] 모임 일정 읽기 실패: $e');
        return null;
      }).then((at) {
        if (mounted) setState(() => _starts[id] = at);
      });
    }
  }

  /// 남은 모임 중 가장 가까운 방. 지났거나 일정을 모르는 방은 뺀다(#146).
  (ChatData, DateTime)? _nextMeetup(List<ChatData> rooms) {
    final now = MeetupSchedule.kstNow();
    (ChatData, DateTime)? best;
    for (final room in rooms) {
      final id = _meetupIdOf(room);
      // 다 읽기 전에 고르면 먼 모임이 잠깐 떴다가 바뀐다.
      if (id.isNotEmpty && !_starts.containsKey(id)) return null;
      final at = _starts[id];
      if (at == null || at.isBefore(now)) continue;
      if (best == null || at.isBefore(best.$2)) best = (room, at);
    }
    return best;
  }

  // 시각을 모르는 일정은 23시 59분으로 계산되므로 날짜만 쓴다.
  String _meetupLabel(DateTime at) => at.hour == 23 && at.minute == 59
      ? '${at.month}월 ${at.day}일(${MeetupSchedule.weekdays[at.weekday - 1]})'
      : MeetupSchedule.formatLabel(at);

  void _bind() {
    _uid = _repo.currentUid;
    _generation++;
    _rooms = _uid == null ? null : _repo.rooms(_uid!);
  }

  @override
  void dispose() {
    _session?.cancel();
    super.dispose();
  }

  void _explore() {
    if (widget.onExplore != null) {
      widget.onExplore!();
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const OOMUHomeScreen()),
    );
  }

  void _goToLogin() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen(initialStage: 2)),
    );
  }

  Widget _notice(String title, String body, {bool retry = false}) {
    final isGuest = _uid == null || _uid == 'guest';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(OomuTokens.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OomuEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: title,
              subtitle: body,
              buttonLabel: retry
                  ? '다시 불러오기'
                  : (isGuest ? '로그인하고 대화하기' : '동네 모임 둘러보기'),
              onButtonPressed: retry
                  ? () => setState(_bind)
                  : (isGuest ? _goToLogin : _explore),
            ),
            if (!retry && isGuest) ...[
              const SizedBox(height: OomuTokens.s8),
              TextButton(
                onPressed: _explore,
                child: const Text(
                  '동네 모임 둘러보기',
                  style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.background,
      appBar: AppBar(
        backgroundColor: OomuTokens.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: OomuTokens.s20,
        title: const Text(
          '채팅',
          style: TextStyle(
            fontSize: OomuTokens.fs22,
            fontWeight: OomuTokens.w700,
            letterSpacing: -0.4,
            color: OomuTokens.textPrimary,
          ),
        ),
        // 검색을 여는 곳은 아래 검색창 하나(#131 A안). 닫기는 검색창 안 ×.
      ),
      body: Column(
        children: [
          // Search Input Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OomuTokens.s20,
              OomuTokens.s8,
              OomuTokens.s20,
              OomuTokens.s12,
            ),
            child: _searching
                ? Container(
                    height: 48,
                    padding: const EdgeInsets.only(
                        left: OomuTokens.s16, right: OomuTokens.s4),
                    decoration: BoxDecoration(
                      color: OomuTokens.surfaceMuted,
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: OomuTokens.textMuted,
                        ),
                        const SizedBox(width: OomuTokens.s8),
                        Expanded(
                          child: TextField(
                            autofocus: true,
                            onChanged: (value) =>
                                setState(() => _search = value.trim()),
                            cursorColor: OomuTokens.textPrimary,
                            style: const TextStyle(
                              fontSize: OomuTokens.fs16,
                              color: OomuTokens.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              hintText: '대화방 이름 검색',
                              hintStyle: TextStyle(
                                fontSize: OomuTokens.fs16,
                                color: OomuTokens.textMuted,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        Tooltip(
                          message: '검색 닫기',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius:
                                  BorderRadius.circular(OomuTokens.rPill),
                              onTap: () => setState(() {
                                _searching = !_searching;
                                _search = '';
                              }),
                              child: const SizedBox(
                                width: 44,
                                height: 44,
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: OomuTokens.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : GestureDetector(
                    onTap: () => setState(() => _searching = true),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(
                          horizontal: OomuTokens.s16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: OomuTokens.textMuted,
                          ),
                          SizedBox(width: OomuTokens.s8),
                          // 글자를 크게 해도 넘치지 않게 남는 폭 안에서 줄인다.
                          Flexible(
                            child: Text(
                              '대화방 이름 검색',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: OomuTokens.fs16,
                                color: OomuTokens.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),

          Expanded(
            child: _uid == null
                ? _notice(
                    '로그인 후 대화를 이어가세요',
                    '참여가 확인된 모임의 대화방이\n여기에 표시돼요.',
                  )
                : StreamBuilder<List<ChatData>>(
                    key: ValueKey(_generation),
                    stream: _rooms,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        debugPrint('[ChatScreen] room stream failed: ${snapshot.error}');
                        return _notice(
                          '대화방을 불러오지 못했어요',
                          '연결 상태와 대화방 접근 권한을 확인한 뒤 다시 시도해 주세요.',
                          retry: true,
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: OomuTokens.coral),
                        );
                      }
                      final rooms = snapshot.data!
                          .where((r) =>
                              isChatParticipant(r, _uid) &&
                              !globalData.isTargetBlocked(
                                uid: (r['hostUid'] ?? r['hostId'] ?? '')
                                    .toString(),
                                nickname:
                                    (r['host'] ?? r['hostName'] ?? '')
                                        .toString(),
                              ) &&
                              // 영문 대소문자는 가리지 않는다(#131).
                              (r['title'] ?? '')
                                  .toString()
                                  .toLowerCase()
                                  .contains(_search.toLowerCase()))
                          .toList();
                      if (rooms.isEmpty) {
                        return _notice(
                          _search.isEmpty ? '참여 중인 대화방이 없어요' : '검색 결과가 없어요',
                          _search.isEmpty
                              ? '모임 참여가 확인되면 대화를 시작할 수 있어요.'
                              : '다른 대화방 이름으로 검색해 주세요.',
                        );
                      }

                      _loadStarts(rooms);
                      final next = _nextMeetup(rooms);
                      final firstRoom = next?.$1 ?? rooms.first;
                      final firstTitle =
                          (firstRoom['title'] ?? '우리 동네 모임').toString();
                      final firstMembers = chatParticipantIds(firstRoom).length;
                      final firstId = (firstRoom['id'] ?? '').toString();

                      return ListView(
                        // 홈 안에서는 떠 있는 하단 바만큼 비워 마지막 방이 안 가리게(#131).
                        padding: EdgeInsets.only(
                            bottom: widget.isEmbedded
                                ? homeListBottomPadding(context)
                                : OomuTokens.s24),
                        children: [
                          // 다가오는 모임 카드 (정돈된 단일 스타일). 남은 모임이 있을 때만.
                          if (next != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              OomuTokens.s20,
                              0,
                              OomuTokens.s20,
                              OomuTokens.s12,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(OomuTokens.r16),
                              onTap: firstId.isEmpty
                                  ? null
                                  : () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => OOMUChatScreen(
                                            title: firstTitle,
                                            memberCount: firstMembers,
                                            chatRoomId: firstId,
                                            repository: _repo,
                                          ),
                                        ),
                                      ),
                              child: Container(
                                padding: const EdgeInsets.all(OomuTokens.s16),
                                decoration: BoxDecoration(
                                  color: OomuTokens.surfaceMuted,
                                  borderRadius: BorderRadius.circular(OomuTokens.r16),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: OomuTokens.surfaceMuted,
                                        borderRadius:
                                            BorderRadius.circular(OomuTokens.r12),
                                      ),
                                      child: const Icon(
                                        Icons.groups_rounded,
                                        color: OomuTokens.coral,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: OomuTokens.s12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _meetupLabel(next.$2),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: OomuTokens.fs14,
                                              fontWeight: OomuTokens.w700,
                                              color: OomuTokens.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '$firstTitle · 멤버 $firstMembers명',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: OomuTokens.fs12,
                                              color: OomuTokens.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: OomuTokens.textMuted,
                                      size: 20,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // 전체 대화 레이블
                          const Padding(
                            padding: EdgeInsets.fromLTRB(
                              OomuTokens.s20,
                              OomuTokens.s8,
                              OomuTokens.s20,
                              OomuTokens.s8,
                            ),
                            child: Text(
                              '전체 대화',
                              style: TextStyle(
                                fontSize: OomuTokens.fs12,
                                fontWeight: OomuTokens.w700,
                                color: OomuTokens.textSecondary,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),

                          // 대화방 목록
                          ...List.generate(rooms.length, (index) {
                            final room = rooms[index];
                            final id = (room['id'] ?? '').toString();
                            final title =
                                (room['title'] ?? '모임 대화방').toString();
                            final preview =
                                (room['lastMessage'] ?? '').toString();
                            final memberCount =
                                chatParticipantIds(room).length;
                            final avatarPath =
                                (room['imageUrl'] ??
                                        room['coverImage'] ??
                                        room['avatarUrl'] ??
                                        '')
                                    .toString();
                            // 체크리스트 C14: 'lastTime' 은 어디서도 저장되지 않아 늘 '방금'이
                            // 나왔다. 메시지를 보낼 때마다 서버 시간으로 갱신되는 updatedAt
                            // (chat_repository.dart send)을 쓰고, 없으면 예전 값, 그것도 없으면 비운다.
                            final updatedLabel =
                                formatChatListTime(room['updatedAt']);
                            final timeText = updatedLabel.isNotEmpty
                                ? updatedLabel
                                : (room['lastTime'] ?? '').toString();
                            final unreadCount =
                                int.tryParse('${room['unreadCount'] ?? 0}') ??
                                    0;

                            return InkWell(
                              onTap: id.isEmpty
                                  ? null
                                  : () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => OOMUChatScreen(
                                            title: title,
                                            memberCount: memberCount,
                                            chatRoomId: id,
                                            repository: _repo,
                                          ),
                                        ),
                                      ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OomuTokens.s20,
                                  vertical: OomuTokens.s12,
                                ),
                                decoration: const BoxDecoration(
                                  color: OomuTokens.surface,
                                  border: Border(
                                    bottom: BorderSide(color: OomuTokens.border),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    // 48x48 원형 썸네일
                                    OomuAvatar(
                                      imageUrl: avatarPath,
                                      name: title,
                                      radius: 24,
                                    ),
                                    const SizedBox(width: OomuTokens.s12),

                                    // 대화방 제목 + 인원 + 미리보기
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              // 제목+인원이 시간 앞까지 쓴다. Spacer 는 남는 폭을 반씩 가져갔다(#149).
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        title,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: OomuTokens.fs16,
                                                          fontWeight: OomuTokens.w600,
                                                          color: OomuTokens.textPrimary,
                                                        ),
                                                      ),
                                                    ),
                                                    if (memberCount > 0) ...[
                                                      const SizedBox(width: OomuTokens.s4),
                                                      Text(
                                                        '$memberCount',
                                                        style: const TextStyle(
                                                          fontSize: OomuTokens.fs12,
                                                          fontWeight: OomuTokens.w600,
                                                          color: OomuTokens.textMuted,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: OomuTokens.s8),
                                              Text(
                                                timeText,
                                                style: const TextStyle(
                                                  fontSize: OomuTokens.fs12,
                                                  color: OomuTokens.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  preview.isEmpty
                                                      ? '아직 대화가 없어요 · 첫 인사를 건네보세요'
                                                      : preview,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: OomuTokens.fs14,
                                                    color: OomuTokens.textSecondary,
                                                  ),
                                                ),
                                              ),
                                              if (unreadCount > 0) ...[
                                                const SizedBox(width: OomuTokens.s8),
                                                Container(
                                                  constraints:
                                                      const BoxConstraints(
                                                    minWidth: 20,
                                                  ),
                                                  height: 20,
                                                  padding: const EdgeInsets
                                                      .symmetric(horizontal: 6),
                                                  decoration: BoxDecoration(
                                                    color: OomuTokens.coral,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            OomuTokens.rPill),
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: Text(
                                                    '$unreadCount',
                                                    style: const TextStyle(
                                                      fontSize: OomuTokens.fs11,
                                                      fontWeight:
                                                          OomuTokens.w700,
                                                      color: OomuTokens.surface,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar:
          widget.isEmbedded ? null : _buildStandaloneBottomNav(context),
    );
  }

  Widget _buildStandaloneBottomNav(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: 3,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: OomuTokens.coral,
      unselectedItemColor: OomuTokens.textMuted,
      showUnselectedLabels: true,
      selectedLabelStyle:
          const TextStyle(fontWeight: OomuTokens.w700, fontSize: OomuTokens.fs11),
      unselectedLabelStyle:
          const TextStyle(fontWeight: OomuTokens.w400, fontSize: OomuTokens.fs11),
      elevation: 0,
      backgroundColor: OomuTokens.surface,
      onTap: (index) {
        if (index == 3) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => OOMUHomeScreen(initialTab: index)),
        );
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
