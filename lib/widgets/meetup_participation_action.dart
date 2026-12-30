import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../screens/oomu_chat_room_screen.dart';
import '../services/meetup_application_service.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import '../utils/meetup_member_helper.dart';
import '../utils/oomu_ui_helpers.dart';
import 'application_review_sheet.dart';

/// 신청 시각을 '방금 전 / N분 전 / N시간 전 / N일 전' 으로 바꾼다.
/// 서버 시각이 아직 안 내려온 신청(null)은 방금 전으로 본다.
String applicationAgeLabel(DateTime? createdAt, DateTime now) {
  if (createdAt == null) return '방금 전';
  final diff = now.difference(createdAt);
  if (diff.inMinutes < 1) return '방금 전';
  if (diff.inHours < 1) return '${diff.inMinutes}분 전';
  if (diff.inDays < 1) return '${diff.inHours}시간 전';
  return '${diff.inDays}일 전';
}

String applicationMetaLabel(String age, int partySize) =>
    '$age · $partySize명 신청';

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
            return _withStatusLink(
                _button('모임장 승인 대기 중', null), id, approved: false);
          case 'approved':
            return _withStatusLink(
                _button('참여 승인됨 · 단톡방 입장하기', openChatRoom), id,
                approved: true);
          case 'rejected':
            return _button('이번 신청은 승인되지 않았어요', null);
          default:
            return closed ? _closedButton(context) : _button('참여 신청하기', onApply);
        }
      },
    );
  }

  /// 참여 버튼 아래에 '신청 취소'(승인 전) 또는 '모임 나가기'(승인 후) 글자 버튼을 붙인다(#258, 시안 A).
  Widget _withStatusLink(Widget button, String id, {required bool approved}) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          button,
          MeetupWithdrawLink(meetupId: id, approved: approved),
        ],
      );

  /// 호스트의 참여 신청 관리: 유리 시트(H안, #15·#64)는 application_review_sheet.dart.
  void _review(BuildContext context, String id, [VoidCallback? onOpenChat]) {
    showApplicationReviewSheet(context,
        meetupId: id, meetup: meetup, onOpenChat: onOpenChat);
  }
}

/// 신청자 본인이 승인 전에는 신청을 취소하고, 승인 뒤에는 모임에서 나가는 글자 버튼(#258).
/// 두 경우 모두 같은 동작이다. 누르면 확인 시트가 뜨고, 처리하는 동안은 다시 눌리지 않는다.
class MeetupWithdrawLink extends StatefulWidget {
  final String meetupId;
  final bool approved;
  const MeetupWithdrawLink(
      {super.key, required this.meetupId, required this.approved});

  static String labelOf(bool approved) => approved ? '모임 나가기' : '신청 취소';
  static String doneMessageOf(MeetupWithdrawKind kind) =>
      kind == MeetupWithdrawKind.leftMeetup ? '모임에서 나왔어요' : '신청을 취소했어요';

  @override
  State<MeetupWithdrawLink> createState() => _MeetupWithdrawLinkState();
}

class _MeetupWithdrawLinkState extends State<MeetupWithdrawLink> {
  bool _busy = false;

  Future<void> _onPressed() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final approved = widget.approved;
      final ok = await OomuSheet.confirm(
        context,
        title: approved ? '모임에서 나갈까요?' : '신청을 취소할까요?',
        message: approved
            ? '참여 자리와 단톡방에서 나가게 돼요. 나중에 다시 신청할 수 있어요.'
            : '모임장에게 보낸 신청이 사라져요. 나중에 다시 신청할 수 있어요.',
        confirmLabel: approved ? '나가기' : '신청 취소',
        cancelLabel: '돌아가기',
      );
      if (!ok || !mounted) return;
      final kind = await MeetupApplicationService.withdraw(widget.meetupId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
            SnackBar(content: Text(MeetupWithdrawLink.doneMessageOf(kind))));
    } catch (e) {
      debugPrint('[MeetupWithdrawLink] 처리 실패: $e');
      if (!mounted) return;
      final msg = e is StateError
          ? e.message.toString()
          : '처리하지 못했어요. 잠시 후 다시 시도해 주세요.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: _busy ? null : _onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s16),
          foregroundColor: OomuTokens.textMuted,
          disabledForegroundColor: OomuTokens.textMuted,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          MeetupWithdrawLink.labelOf(widget.approved),
          style: const TextStyle(
              fontSize: OomuTokens.fs13, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
