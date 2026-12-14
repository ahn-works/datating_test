import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../screens/oomu_chat_room_screen.dart';
import '../services/meetup_application_service.dart';
import '../ui/oomu_tokens.dart';
import '../utils/meetup_member_helper.dart';
import '../utils/oomu_ui_helpers.dart';

class MeetupParticipationAction extends StatelessWidget {
  final Map<String, dynamic>? meetup;
  final VoidCallback? onApply;
  const MeetupParticipationAction(
      {super.key, required this.meetup, required this.onApply});

  Widget _button(String text, VoidCallback? action) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
            onPressed: action,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 52),
              backgroundColor: OomuUiHelpers.brandCoral,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(OomuTokens.r12)),
            ),
            child: Text(text, textAlign: TextAlign.center)),
      );

  /// 마감된 모임: 비활성 스타일이지만 눌렀을 때 이유를 알려 준다(#50). 코랄은 쓰지 않는다.
  static const String closedLabel = '모집이 마감됐어요';
  Widget _closedButton(BuildContext context) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
            onPressed: () {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(
                  content: Text(closedLabel),
                  duration: Duration(seconds: 2),
                ));
            },
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 52),
              elevation: 0,
              backgroundColor: OomuTokens.surfaceMuted,
              foregroundColor: OomuTokens.textMuted,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(OomuTokens.r12)),
            ),
            child: const Text(closedLabel, textAlign: TextAlign.center)),
      );

  @override
  Widget build(BuildContext context) {
    final closed = MeetupMemberHelper.isClosed(meetup);
    final id = meetup?['id']?.toString() ?? '';
    if (Firebase.apps.isEmpty || id.isEmpty) return closed ? _closedButton(context) : _button('참여 신청하기', onApply);
    if (!MeetupApplicationService.enabled) {
      if (closed) return _closedButton(context);
      return SizedBox(
        width: double.infinity,
        height: 52,
        child: OutlinedButton.icon(
          onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('참여 신청 기능은 아직 열리지 않았어요.')),
          ),
          icon: const Icon(Icons.info_outline_rounded, size: 18),
          label: const Text('참여 신청 준비 중'),
          style: OutlinedButton.styleFrom(
            backgroundColor: OomuUiHelpers.surfaceMuted,
            foregroundColor: OomuUiHelpers.textSecondary,
            side: const BorderSide(color: OomuUiHelpers.borderNeutral),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(OomuTokens.r12)),
          ),
        ),
      );
    }
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return closed ? _closedButton(context) : _button('참여 신청하기', onApply);
    }
    final meetupTitle = (meetup?['title'] ?? '우리 동네 모임').toString();
    final memberCount = MeetupApplicationService.attendance(meetup ?? const {});

    void openChatRoom() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OOMUChatScreen(
            title: meetupTitle,
            memberCount: memberCount > 0 ? memberCount : 2,
            chatRoomId: id,
          ),
        ),
      );
    }

    if (MeetupApplicationService.hostUid(meetup!) == uid) {
      return Row(
        children: [
          Expanded(
            flex: 6,
            child: _button('참여 신청 관리', () => _review(context, id, openChatRoom)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: openChatRoom,
                style: OutlinedButton.styleFrom(
                  foregroundColor: OomuTokens.textPrimary,
                  side: const BorderSide(color: OomuTokens.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                label: const Text(
                  '단톡방',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: OomuTokens.fs14,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('meetups')
          .doc(id)
          .collection('applications')
          .doc(uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _button('신청 상태 확인 재시도', () {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('신청 상태를 불러오지 못했어요. 화면을 다시 열어 주세요.')));
          });
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _button('신청 상태 확인 중…', null);
        }
        switch (snapshot.data?.data()?['status']) {
          case 'pending':
            return _button('모임장 승인 대기 중', null);
          case 'approved':
            return _button('참여 승인됨 · 단톡방 입장하기', openChatRoom);
          case 'rejected':
            return _button('이번 신청은 승인되지 않았어요', null);
          default:
            return closed ? _closedButton(context) : _button('참여 신청하기', onApply);
        }
      },
    );
  }

  void _review(BuildContext context, String id, [VoidCallback? onOpenChat]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
          child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .7,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Padding(
              padding: EdgeInsets.all(20),
              child: Text('참여 신청 관리',
                  style: TextStyle(fontSize: OomuTokens.fs20, fontWeight: FontWeight.w700))),
          Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('meetups')
                .doc(id)
                .collection('applications')
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                    child: Text('신청 목록을 불러오지 못했어요. 잠시 후 다시 열어 주세요.'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final requests = snapshot.data!.docs;
              if (requests.isEmpty) {
                return const Center(child: Text('대기 중인 신청이 없어요.'));
              }
              return ListView.builder(
                  itemCount: requests.length,
                  itemBuilder: (context, index) {
                    final request = requests[index];
                    Future<bool> decide(bool approve) async {
                      try {
                        await MeetupApplicationService.decide(id, request.id,
                            approve: approve);
                        if (sheetContext.mounted) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      approve ? '신청을 승인했어요.' : '신청을 거절했어요.')));
                        }
                        return true;
                      } catch (e) {
                        if (sheetContext.mounted) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                              SnackBar(
                                  content: Text(e is StateError
                                      ? e.message.toString()
                                      : '처리하지 못했어요. 다시 시도해 주세요.')));
                        }
                        return false;
                      }
                    }

                    final reqData = request.data();
                    final nick =
                        (reqData['nickname'] ?? '신청 이웃').toString().trim();
                    return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  '$nick · ${reqData['partySize'] ?? 1}명 참여 신청',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 8),
                              Text(reqData['message']
                                          ?.toString()
                                          .trim()
                                          .isNotEmpty ==
                                      true
                                  ? reqData['message'].toString()
                                  : '인사말이 없는 신청이에요.'),
                              const SizedBox(height: 12),
                              Wrap(spacing: 12, children: [
                                OutlinedButton(
                                    onPressed: () async { await decide(false); },
                                    child: const Text('거절')),
                                ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: OomuUiHelpers.brandCoral,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () async {
                                      final approved = await decide(true);
                                      if (!approved) return;
                                      if (sheetContext.mounted) {
                                        Navigator.pop(sheetContext);
                                      }
                                      onOpenChat?.call();
                                    },
                                    child: const Text('승인 후 단톡방 열기'))
                              ]),
                              const Divider(),
                            ]));
                  });
            },
          )),
        ]),
      )),
    );
  }
}
