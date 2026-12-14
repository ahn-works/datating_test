import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/meetup_application_service.dart';
import '../ui/oomu_avatar.dart';
import '../ui/oomu_glass.dart';
import '../ui/oomu_tokens.dart';
import '../utils/oomu_ui_helpers.dart';

/// 신청자 정보 줄(지역·나이/직업·매너온도·신청). 프로필에 있는 값만 넣는다.
List<MapEntry<String, String>> applicationInfoRows({
  required Map<String, dynamic>? profile,
  required String ageLabel,
  required int partySize,
}) {
  final rows = <MapEntry<String, String>>[];
  if (profile != null) {
    final region =
        (profile['location'] ?? profile['address'] ?? '').toString().trim();
    if (region.isNotEmpty) rows.add(MapEntry('지역', region));
    final age = (profile['age'] ?? '').toString().trim();
    final job = (profile['job'] ?? '').toString().trim();
    final parts = [if (age.isNotEmpty) '$age세', if (job.isNotEmpty) job];
    if (parts.isNotEmpty) rows.add(MapEntry('나이 · 직업', parts.join(' · ')));
    final manner = OomuUiHelpers.parseMannerTemp(profile);
    if (manner != null) {
      rows.add(MapEntry('매너온도', OomuUiHelpers.formatMannerTemp(manner)));
    }
  }
  rows.add(MapEntry('신청', '$ageLabel · $partySize명'));
  return rows;
}

/// 목록이 줄어도(승인·거절 뒤) 보고 있는 번호가 범위를 벗어나지 않게 맞춘다.
int clampReviewIndex(int index, int length) {
  if (length <= 0) return 0;
  if (index < 0) return 0;
  if (index >= length) return length - 1;
  return index;
}

String _applicationAge(DateTime? createdAt, DateTime now) {
  if (createdAt == null) return '방금 전';
  final diff = now.difference(createdAt);
  if (diff.inMinutes < 1) return '방금 전';
  if (diff.inHours < 1) return '${diff.inMinutes}분 전';
  if (diff.inDays < 1) return '${diff.inHours}시간 전';
  return '${diff.inDays}일 전';
}

/// 호스트가 신청을 한 명씩 보고 승인·거절하는 유리 시트(H안, #15·#64).
void showApplicationReviewSheet(
  BuildContext context, {
  required String meetupId,
  Map<String, dynamic>? meetup,
  VoidCallback? onOpenChat,
}) {
  showOomuGlassSheet<void>(
    context: context,
    heightFactor: .88,
    builder: (_) => ApplicationReviewBody(
        meetupId: meetupId, meetup: meetup, onOpenChat: onOpenChat),
  );
}

/// 신청 한 건(문서 id = 신청자 uid).
class ReviewItem {
  final String id;
  final Map<String, dynamic> _data;
  const ReviewItem(this.id, this._data);
  Map<String, dynamic> data() => _data;
}

class ApplicationReviewBody extends StatefulWidget {
  final String meetupId;
  final Map<String, dynamic>? meetup;
  final VoidCallback? onOpenChat;

  /// 화면 미리보기·테스트 전용: 주면 Firestore 를 쓰지 않고 이 목록·프로필로 그린다.
  @visibleForTesting
  final List<ReviewItem>? previewItems;
  @visibleForTesting
  final Map<String, Map<String, dynamic>?>? previewProfiles;

  const ApplicationReviewBody(
      {super.key,
      required this.meetupId,
      this.meetup,
      this.onOpenChat,
      this.previewItems,
      this.previewProfiles});

  @override
  State<ApplicationReviewBody> createState() => _ApplicationReviewBodyState();
}

class _ApplicationReviewBodyState extends State<ApplicationReviewBody> {
  int _index = 0;
  bool _busy = false;
  final Map<String, Map<String, dynamic>?> _profiles = {};
  final Set<String> _loadingProfiles = {};

  @override
  void initState() {
    super.initState();
    final preset = widget.previewProfiles;
    if (preset != null) _profiles.addAll(preset);
  }

  Future<void> _loadProfile(String uid) async {
    if (_profiles.containsKey(uid) || _loadingProfiles.contains(uid)) return;
    _loadingProfiles.add(uid);
    try {
      final resolved = await OomuUiHelpers.fetchUserOrBotProfile(uid: uid);
      if (mounted) setState(() => _profiles[uid] = resolved?.value);
    } catch (err) {
      debugPrint('[application_review_sheet] 프로필 조회 실패: $err');
      if (mounted) setState(() => _profiles[uid] = null);
    } finally {
      _loadingProfiles.remove(uid);
    }
  }

  Future<bool> _decide(String uid, bool approve) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await MeetupApplicationService.decide(widget.meetupId, uid,
          approve: approve);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(approve ? '신청을 승인했어요.' : '신청을 거절했어요.')));
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is StateError
                ? e.message.toString()
                : '처리하지 못했어요. 다시 시도해 주세요.')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _meetupCard(int count) {
    final m = widget.meetup ?? const <String, dynamic>{};
    final title = (m['title'] ?? '모임').toString();
    final place = (m['location'] ?? '').toString().trim();
    final when = (m['date'] ?? m['timeStr'] ?? '').toString().trim();
    final sub = [if (place.isNotEmpty) place, if (when.isNotEmpty) when]
        .join(' · ');
    return OomuGlassCard(
      padding: const EdgeInsets.all(OomuTokens.s16),
      radius: OomuTokens.r20,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('참여 신청 $count건',
            style: const TextStyle(
                fontSize: OomuTokens.fs12,
                fontWeight: FontWeight.w600,
                color: OomuTokens.coralText)),
        const SizedBox(height: OomuTokens.s8),
        Text(title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: OomuTokens.fs18,
                fontWeight: FontWeight.w700,
                color: OomuTokens.textPrimary)),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary)),
        ],
      ]),
    );
  }

  Widget _applicant(String uid, Map<String, dynamic> data) {
    final nick = (data['nickname'] ?? '신청 이웃').toString().trim();
    final avatarUrl = (data['avatarUrl'] ?? '').toString();
    final created = data['createdAt'];
    final age = _applicationAge(
        created is Timestamp ? created.toDate() : null, DateTime.now());
    final party = (data['partySize'] is num)
        ? (data['partySize'] as num).toInt()
        : 1;
    final message = (data['message'] ?? '').toString().trim();
    final rows = applicationInfoRows(
        profile: _profiles[uid], ageLabel: age, partySize: party);
    return Column(children: [
      Container(
        width: 80,
        height: 80,
        padding: const EdgeInsets.all(4),
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: OomuTokens.glassShadow,
                blurRadius: 24,
                offset: Offset(0, 8)),
          ],
        ),
        child: OomuAvatar(imageUrl: avatarUrl, name: nick, radius: 36),
      ),
      const SizedBox(height: OomuTokens.s12),
      Text(nick,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: OomuTokens.fs22,
              fontWeight: FontWeight.w700,
              color: OomuTokens.textPrimary)),
      const SizedBox(height: 4),
      const Text('참여를 신청했어요',
          style: TextStyle(
              fontSize: OomuTokens.fs14, color: OomuTokens.textSecondary)),
      const SizedBox(height: OomuTokens.s16),
      OomuGlassCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: OomuTokens.s16, vertical: 14),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(rows[i].key,
                        style: const TextStyle(
                            fontSize: OomuTokens.fs14,
                            color: OomuTokens.textMuted)),
                    const SizedBox(width: OomuTokens.s16),
                    Flexible(
                        child: Text(rows[i].value,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                                fontSize: OomuTokens.fs14,
                                fontWeight: FontWeight.w600,
                                color: OomuTokens.textPrimary))),
                  ]),
            ),
            if (i != rows.length - 1)
              const Divider(height: 1, indent: OomuTokens.s16, color: OomuTokens.border),
          ],
        ]),
      ),
      const SizedBox(height: OomuTokens.s12),
      OomuGlassCard(
        soft: true,
        child: SizedBox(
          width: double.infinity,
          child: Text(message.isEmpty ? '인사말 없이 신청했어요' : message,
              style: TextStyle(
                  fontSize: OomuTokens.fs14,
                  height: 1.55,
                  color: message.isEmpty
                      ? OomuTokens.textMuted
                      : OomuTokens.textBody)),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.previewItems;
    if (preview != null) return _content(context, preview);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('meetups')
          .doc(widget.meetupId)
          .collection('applications')
          .where('status', isEqualTo: 'pending')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
              child: Text('신청 목록을 불러오지 못했어요.\n잠시 후 다시 열어 주세요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: OomuTokens.fs14,
                      color: OomuTokens.textSecondary)));
        }
        if (!snapshot.hasData) {
          return ListView(
              padding: const EdgeInsets.all(OomuTokens.s20),
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                      height: 88,
                      margin: const EdgeInsets.only(bottom: OomuTokens.s12),
                      decoration: BoxDecoration(
                          color: OomuTokens.surfaceMuted,
                          borderRadius:
                              BorderRadius.circular(OomuTokens.r16))),
              ]);
        }
        return _content(
            context,
            snapshot.data!.docs
                .map((d) => ReviewItem(d.id, d.data()))
                .toList());
      },
    );
  }

  Widget _content(BuildContext context, List<ReviewItem> items) {
    final docs = [...items]..sort((a, b) {
        final ta = a.data()['createdAt'];
        final tb = b.data()['createdAt'];
        final ma = ta is Timestamp ? ta.millisecondsSinceEpoch : 1 << 62;
        final mb = tb is Timestamp ? tb.millisecondsSinceEpoch : 1 << 62;
        return ma.compareTo(mb);
      });
    if (docs.isEmpty) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('대기 중인 신청이 없어요',
                    style: TextStyle(
                        fontSize: OomuTokens.fs16,
                        fontWeight: FontWeight.w600,
                        color: OomuTokens.textPrimary)),
                SizedBox(height: 8),
                Text('새 신청이 오면 알림으로 알려드려요.',
                    style: TextStyle(
                        fontSize: OomuTokens.fs14,
                        color: OomuTokens.textSecondary)),
              ])));
    }
    final index = clampReviewIndex(_index, docs.length);
    final current = docs[index];
    _loadProfile(current.id);
    return Column(children: [
      Expanded(
        child: ListView(
            padding: const EdgeInsets.fromLTRB(
                OomuTokens.s20, OomuTokens.s16, OomuTokens.s20, OomuTokens.s16),
            children: [
              _meetupCard(docs.length),
              const SizedBox(height: OomuTokens.s24),
              _applicant(current.id, current.data()),
              if (docs.length > 1) ...[
                const SizedBox(height: OomuTokens.s8),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton(
                      onPressed: index > 0
                          ? () => setState(() => _index = index - 1)
                          : null,
                      child: const Text('이전')),
                  Text('${index + 1} / ${docs.length}',
                      style: const TextStyle(
                          fontSize: OomuTokens.fs12,
                          color: OomuTokens.textMuted)),
                  TextButton(
                      onPressed: index < docs.length - 1
                          ? () => setState(() => _index = index + 1)
                          : null,
                      child: const Text('다음')),
                ]),
              ],
            ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(
            OomuTokens.s20, OomuTokens.s8, OomuTokens.s20, OomuTokens.s16),
        child: Row(children: [
          Expanded(
              flex: 1,
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 52),
                    foregroundColor: OomuTokens.textSecondary,
                    backgroundColor: OomuTokens.glassFillSoft,
                    side: const BorderSide(color: OomuTokens.glassBorder),
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(OomuTokens.r12)),
                  ),
                  onPressed:
                      _busy ? null : () async { await _decide(current.id, false); },
                  child: const Text('거절'))),
          const SizedBox(width: OomuTokens.s8),
          Expanded(
              flex: 2,
              child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 52),
                    elevation: 0,
                    backgroundColor: OomuTokens.coral,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(OomuTokens.r12)),
                  ),
                  onPressed: _busy
                      ? null
                      : () async {
                          final nav = Navigator.of(context);
                          final approved = await _decide(current.id, true);
                          if (!approved) return;
                          nav.pop();
                          widget.onOpenChat?.call();
                        },
                  child: const Text('승인하고 단톡방 열기'))),
        ]),
      ),
    ]);

  }
}
