import '../services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import '../utils/contact_block_sync.dart';
import '../utils/global_data.dart';

class SimpleListScreen extends StatelessWidget {
  final String title;
  final List<String> items;
  final List<VoidCallback>? onTaps;
  const SimpleListScreen({
    super.key,
    required this.title,
    required this.items,
    this.onTaps,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
          title: Text(title,
              style: const TextStyle(
                  color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
          backgroundColor: OomuTokens.surface,
          elevation: 0,
          iconTheme: const IconThemeData(color: OomuTokens.textPrimary)),
      body: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(
              height: 1,
              thickness: 0.5,
              indent: 16,
              endIndent: 16,
              color: OomuTokens.border),
          itemBuilder: (_, i) => ListTile(
              title: Text(items[i]),
              trailing: const Icon(Icons.chevron_right,
                  color: OomuTokens.textSecondary),
              onTap:
                  onTaps != null && i < onTaps!.length ? onTaps![i] : null)));
}

class BlockManageScreen extends StatefulWidget {
  /// 테스트에서만 넘긴다. 비어 있으면 실제 폰 연락처·서버를 쓴다.
  final ContactBlockDeps? contactDeps;
  const BlockManageScreen({super.key, this.contactDeps});

  @override
  State<BlockManageScreen> createState() => _BlockManageScreenState();
}

class _BlockManageScreenState extends State<BlockManageScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();

  // 연락처에서 찾기(#28): 진행 중 표시 · 마지막 결과 · 이 폰이 기억한 '연락처로 차단한 지인' 수
  late final ContactBlockDeps _contactDeps =
      widget.contactDeps ?? ContactBlockDeps.device();
  // 직접 번호 입력 줄과 옛 목록은 번호를 평문으로 저장하고 아무도 막지 못해서 화면에서 감춘다(대표님 12/28).
  // 코드·기존 데이터는 그대로 둔다. 다시 보이려면 true 로 바꾼다.
  static const bool _showLegacyPhoneBlock = false;
  bool _contactBusy = false;
  bool _contactReleasing = false;
  ContactBlockOutcome? _contactOutcome;
  int _contactTracked = 0;

  @override
  void initState() {
    super.initState();
    _loadContactTracked();
  }

  Future<void> _loadContactTracked() async {
    final uid = globalData.activeUserId;
    if (globalData.isGuest) return;
    try {
      final saved = await _contactDeps.store.load(uid);
      if (!mounted) return;
      setState(() => _contactTracked = saved.length);
    } catch (e) {
      debugPrint('연락처 차단 기록 읽기 실패: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  static String _maskPhone(String raw) {
    final digits = GlobalData.normalizePhoneDigits(raw);
    if (digits.length >= 11) {
      return '${digits.substring(0, 3)}-****-${digits.substring(digits.length - 4)}';
    }
    if (digits.length >= 7) {
      return '${digits.substring(0, 3)}-***-${digits.substring(digits.length - 3)}';
    }
    return raw;
  }

  void _addSingleContact() {
    final name = _nameCtrl.text.trim();
    final phone = GlobalData.normalizePhoneDigits(_phoneCtrl.text);
    if (phone.length < 10 || !phone.startsWith('01')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('010으로 시작하는 올바른 휴대폰 번호를 입력해 주세요.')),
      );
      return;
    }
    globalData.addBlockedAcquaintancePhone(
      name: name.isEmpty ? '연락처 지인' : name,
      phone: phone,
    );
    _nameCtrl.clear();
    _phoneCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('연락처 지인이 차단됐어요. 이 사람의 모임과 글은 내 화면에 나오지 않아요.'),
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// 권한을 받기 전에 한 번 설명한다. '연락처 허용하고 찾기'를 누르면 true.
  Future<bool> _askContactIntro() async {
    final ok = await OomuSheet.show<bool>(
      context: context,
      builder: (ctx) => OomuSheet(
        title: '연락처에서 아는 사람을 찾을까요?',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(OomuTokens.pagePadding,
              OomuTokens.s16, OomuTokens.pagePadding, OomuTokens.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '연락처에서 찾기로 보낸 번호는 서버에 저장하지 않아요. 확인이 끝나면 바로 버려요.\n'
                '찾은 사람은 내 차단 목록에만 들어가요. 상대에게는 알리지 않아요.\n'
                '허용하지 않아도 앱은 그대로 쓸 수 있어요.',
                style: TextStyle(
                  fontSize: OomuTokens.fs14,
                  height: 1.6,
                  color: OomuTokens.textBody,
                ),
              ),
              const SizedBox(height: OomuTokens.s12),
              Container(
                padding: const EdgeInsets.all(OomuTokens.s12),
                decoration: BoxDecoration(
                  color: OomuTokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(OomuTokens.r12),
                ),
                child: const Text(
                  '아직 가입하지 않은 지인은 차단되지 않아요.',
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    color: OomuTokens.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s20),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: OomuTokens.coral,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                    ),
                  ),
                  child: const Text(
                    '연락처 허용하고 찾기',
                    style: TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.w600,
                      color: OomuTokens.surface,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: OomuTokens.s8),
              SizedBox(
                height: 48,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text(
                    '나중에',
                    style: TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.w600,
                      color: OomuTokens.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return ok == true;
  }

  /// 연락처에서 아는 사람 찾기: 안내 → 권한 → 서버 확인 → 결과 안내.
  Future<void> _findFromContacts() async {
    if (_contactBusy) return;
    if (globalData.isGuest) {
      _toast('로그인한 뒤에 쓸 수 있어요.');
      return;
    }
    if (!await _askContactIntro()) return;
    if (!mounted) return;
    setState(() => _contactBusy = true);
    final uid = globalData.activeUserId;
    ContactBlockOutcome outcome;
    try {
      outcome = await runContactBlockSync(
        ownerUid: uid,
        source: _contactDeps.source,
        store: _contactDeps.store,
        readBlockedUids: () => _contactDeps.readBlockedUids(uid),
        send: _contactDeps.send,
        applyBlockedUids: (uids) => globalData.blockedUids.value = uids,
      );
    } catch (e) {
      debugPrint('연락처 불러오기 실패: ${e.runtimeType}');
      outcome = const ContactBlockOutcome(ContactBlockStatus.failed);
    }
    var tracked = _contactTracked;
    try {
      tracked = (await _contactDeps.store.load(uid)).length;
    } catch (e) {
      debugPrint('연락처 차단 기록 읽기 실패: ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      _contactBusy = false;
      _contactOutcome = outcome;
      _contactTracked = tracked;
    });
    if (outcome.status == ContactBlockStatus.done && outcome.added > 0) {
      _toast('${outcome.added}명을 차단했어요');
    }
    if (outcome.status == ContactBlockStatus.permissionBlocked) {
      await _askOpenContactSettings();
    }
  }

  /// 권한을 "다시 묻지 않음"으로 거절한 경우: 앱이 다시 물을 수 없으니 설정 화면으로 안내한다.
  Future<void> _askOpenContactSettings() async {
    if (!mounted) return;
    final open = await OomuSheet.confirm(
      context,
      title: '연락처 권한이 꺼져 있어요',
      message: '휴대폰 설정에서 연락처를 허용하면 쓸 수 있어요.',
      confirmLabel: '설정 열기',
      cancelLabel: '나중에',
      confirmColor: OomuTokens.coral,
    );
    if (!open || !mounted) return;
    try {
      await _contactDeps.source.openSettings();
    } catch (e) {
      debugPrint('연락처 설정 열기 실패: ${e.runtimeType}');
      if (mounted) _toast('설정을 열지 못했어요. 휴대폰 설정에서 직접 허용해 주세요.');
    }
  }

  /// 이 폰이 기억한 '연락처로 차단한 지인'만 한 번에 푼다. 직접 차단한 사람은 그대로 둔다.
  Future<void> _releaseContactBlocks() async {
    final count = _contactTracked;
    final ok = await OomuSheet.confirm(
      context,
      title: '연락처로 차단한 지인을 모두 풀까요?',
      message: '$count명이 다시 내 화면에 보여요. 직접 차단한 사람은 그대로 차단돼요.',
      confirmLabel: '모두 해제',
      confirmColor: OomuTokens.textPrimary,
    );
    if (!ok || !mounted || _contactBusy) return;
    setState(() {
      _contactBusy = true;
      _contactReleasing = true;
    });
    final uid = globalData.activeUserId;
    try {
      final released = await releaseContactBlocks(
        ownerUid: uid,
        store: _contactDeps.store,
        // 연결이 끊기면 저장이 끝나지 않고 기다리기만 하므로 15초에서 멈추고 알린다.
        unblock: (uids) => globalData
            .unblockUids(uids)
            .timeout(const Duration(seconds: 15)),
      );
      if (!mounted) return;
      setState(() {
        _contactBusy = false;
        _contactReleasing = false;
        _contactTracked = 0;
        _contactOutcome = null;
      });
      _toast('$released명의 차단을 풀었어요');
    } catch (e) {
      debugPrint('연락처 차단 해제 실패: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _contactBusy = false;
        _contactReleasing = false;
      });
      _toast('차단을 풀지 못했어요. 인터넷을 확인하고 다시 해 주세요.');
    }
  }

  /// 결과 한 줄(제목, 설명). 실패는 다시 눌러 볼 수 있게 문구만 보여 준다.
  (String, String) _contactOutcomeText(ContactBlockOutcome o) {
    switch (o.status) {
      case ContactBlockStatus.done:
        var title = '연락처에서 가입한 지인을 찾지 못했어요';
        var body = '아직 가입하지 않은 지인은 차단되지 않아요.';
        if (o.added > 0) {
          title = '연락처에서 ${o.added}명을 차단했어요';
          body = '누가 차단됐는지는 보이지 않아요. 이 사람들의 모임과 글은 내 화면에 나오지 않아요.';
        } else if (o.matched > 0) {
          title = '새로 차단한 지인은 없어요';
          body = '연락처에서 찾은 ${o.matched}명은 이미 차단돼 있어요.';
        }
        if (!o.complete) {
          final upTo = '휴대폰 번호 ${o.total}개 중 ${o.checked}개까지 확인했어요.';
          if (o.stoppedBy == ContactBlockStatus.limit) {
            body += ' 오늘 한도에 걸려 $upTo 내일 이어서 확인해요.';
          } else if (o.stoppedBy == ContactBlockStatus.needLogin) {
            body += ' 로그인이 풀려 멈췄어요. $upTo 다시 로그인한 뒤 누르면 이어서 확인해요.';
          } else if (o.stoppedBy == ContactBlockStatus.tooMany) {
            body += ' 한 번에 확인할 수 있는 수를 넘어 멈췄어요. $upTo 잠시 뒤 다시 누르면 이어서 확인해요.';
          } else if (o.stoppedBy != null) {
            body += ' 중간에 멈췄어요. $upTo 다시 누르면 이어서 확인해요.';
          } else {
            body += ' $upTo 다시 누르면 이어서 확인해요.';
          }
        }
        if (!o.tracked) body += ' 이 폰에 기록하지 못해 모두 해제가 안 될 수 있어요.';
        return (title, body);
      case ContactBlockStatus.noContacts:
        return ('연락처에 휴대폰 번호가 없어요', '번호가 저장된 연락처가 있어야 찾을 수 있어요.');
      case ContactBlockStatus.permissionDenied:
        return ('연락처를 허용하지 않았어요', '허용하지 않아도 다른 기능은 그대로 쓸 수 있어요.');
      case ContactBlockStatus.permissionBlocked:
        return ('연락처 권한이 꺼져 있어요', '휴대폰 설정에서 연락처를 허용하면 쓸 수 있어요.');
      case ContactBlockStatus.unsupported:
        return ('이 기기에서는 쓸 수 없어요', '연락처 불러오기는 안드로이드 앱에서 쓸 수 있어요.');
      case ContactBlockStatus.needLogin:
        return ('로그인이 필요해요', '로그인한 뒤에 다시 해 주세요.');
      case ContactBlockStatus.limit:
        return ('오늘은 더 불러올 수 없어요', '연락처 500개마다 1번씩, 하루 3번까지 확인해요. 내일 다시 해 주세요.');
      case ContactBlockStatus.tooMany:
        return ('연락처가 너무 많아요', '한 번에 확인할 수 있는 수를 넘었어요.');
      case ContactBlockStatus.failed:
        return ('지인 계정을 확인하지 못했어요', '잠시 후 다시 시도해 주세요.');
    }
  }

  Widget _buildContactResult() {
    final outcome = _contactOutcome;
    final ok = outcome?.status == ContactBlockStatus.done;
    final texts = outcome == null ? null : _contactOutcomeText(outcome);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_contactBusy) ...[
          const SizedBox(height: OomuTokens.s12),
          Container(
            key: const ValueKey('contact-skeleton'),
            height: 44,
            decoration: BoxDecoration(
              color: OomuTokens.surface,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
            ),
          ),
        ] else if (texts != null) ...[
          const SizedBox(height: OomuTokens.s12),
          Container(
            key: const ValueKey('contact-result'),
            padding: const EdgeInsets.all(OomuTokens.s12),
            decoration: BoxDecoration(
              color: ok ? OomuTokens.successBg : OomuTokens.warningBg,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texts.$1,
                  style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: FontWeight.w600,
                    color: ok ? OomuTokens.success : OomuTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  texts.$2,
                  style: const TextStyle(
                    fontSize: OomuTokens.fs12,
                    height: 1.4,
                    color: OomuTokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_contactTracked > 0) ...[
          const SizedBox(height: OomuTokens.s12),
          Row(
            key: const ValueKey('contact-release-row'),
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '연락처로 차단한 지인 $_contactTracked명',
                      style: const TextStyle(
                        fontSize: OomuTokens.fs14,
                        fontWeight: FontWeight.w600,
                        color: OomuTokens.textPrimary,
                      ),
                    ),
                    const Text(
                      '한 명씩은 풀 수 없어요',
                      style: TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: OomuTokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OomuTokens.s12),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: _contactBusy ? null : _releaseContactBlocks,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: OomuTokens.lineStrong),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: const Text(
                    '모두 해제',
                    style: TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: FontWeight.w600,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text('연락처 지인 차단 · 차단 관리',
            style: TextStyle(
                color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: OomuTokens.surfaceMuted,
              borderRadius: BorderRadius.circular(OomuTokens.r16),
              border: Border.all(color: OomuTokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: OomuTokens.primarySubtle,
                        borderRadius: BorderRadius.circular(OomuTokens.r10),
                      ),
                      child: const Icon(Icons.contact_phone_rounded,
                          color: OomuTokens.coral, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '아는 사람 만나지 않기 (연락처 지인 차단)',
                            style: TextStyle(
                              fontSize: OomuTokens.fs15,
                              fontWeight: FontWeight.w700,
                              color: OomuTokens.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '연락처에 있는 사람이 가입했다면 내 화면에서 숨겨요. 그 사람의 모임과 글이 나오지 않아요.',
                            style: TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _contactDeps.supported && !_contactBusy
                        ? _findFromContacts
                        : null,
                    icon: const Icon(Icons.contacts_rounded,
                        size: 16, color: OomuTokens.surface),
                    label: Text(
                      _contactBusy
                          ? (_contactReleasing ? '푸는 중이에요' : '찾는 중이에요')
                          : '연락처에서 찾기',
                      style: const TextStyle(
                        fontSize: OomuTokens.fs15,
                        fontWeight: FontWeight.w600,
                        color: OomuTokens.surface,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: OomuTokens.coral,
                      disabledBackgroundColor: OomuTokens.lineStrong,
                      elevation: 0,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                      ),
                    ),
                  ),
                ),
                if (!_contactDeps.supported)
                  const Padding(
                    padding: EdgeInsets.only(top: OomuTokens.s8),
                    child: Text(
                      '연락처 불러오기는 안드로이드 앱에서 쓸 수 있어요.',
                      style: TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: OomuTokens.textMuted,
                      ),
                    ),
                  ),
                if (_contactDeps.supported)
                  const Padding(
                    padding: EdgeInsets.only(top: OomuTokens.s8),
                    child: Text(
                      '연락처 500개마다 1번씩, 하루 3번까지 확인해요',
                      style: TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: OomuTokens.textMuted,
                      ),
                    ),
                  ),
                _buildContactResult(),
                if (_showLegacyPhoneBlock) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _nameCtrl,
                        style: const TextStyle(fontSize: OomuTokens.fs13),
                        decoration: InputDecoration(
                          hintText: '이름/별칭 (예: 김대리)',
                          filled: true,
                          fillColor: OomuTokens.surface,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r10),
                            borderSide:
                                const BorderSide(color: OomuTokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r10),
                            borderSide:
                                const BorderSide(color: OomuTokens.border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(fontSize: OomuTokens.fs13),
                        decoration: InputDecoration(
                          hintText: '010-XXXX-XXXX',
                          filled: true,
                          fillColor: OomuTokens.surface,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r10),
                            borderSide:
                                const BorderSide(color: OomuTokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(OomuTokens.r10),
                            borderSide:
                                const BorderSide(color: OomuTokens.border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _addSingleContact,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: OomuTokens.textPrimary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OomuTokens.r10),
                        ),
                      ),
                      child: const Text(
                        '차단',
                        style: TextStyle(
                          fontSize: OomuTokens.fs12,
                          fontWeight: FontWeight.w700,
                          color: OomuTokens.surface,
                        ),
                      ),
                    ),
                  ],
                ),
                ],
              ],
            ),
          ),
          if (_showLegacyPhoneBlock) ...[
          const SizedBox(height: 18),
          ValueListenableBuilder<List<Map<String, String>>>(
            valueListenable: globalData.blockedAcquaintancePhones,
            builder: (context, blockedPhones, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '차단된 연락처 지인 (${blockedPhones.length}명)',
                        style: const TextStyle(
                          fontSize: OomuTokens.fs15,
                          fontWeight: FontWeight.w700,
                          color: OomuTokens.textPrimary,
                        ),
                      ),
                      const Text(
                        '내 화면에서 숨김',
                        style: TextStyle(
                          fontSize: OomuTokens.fs12,
                          fontWeight: FontWeight.w600,
                          color: OomuTokens.coral,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (blockedPhones.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: const Text(
                        '등록된 연락처 지인이 없습니다. 위 버튼으로 연락처를 불러오거나 번호를 직접 추가해 보세요.',
                        style: TextStyle(
                          fontSize: OomuTokens.fs12,
                          color: OomuTokens.textSecondary,
                        ),
                      ),
                    )
                  else
                    ...blockedPhones.map((item) {
                      final name = item['name'] ?? '연락처 지인';
                      final phone = item['phone'] ?? '';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: OomuTokens.surface,
                          borderRadius: BorderRadius.circular(OomuTokens.r12),
                          border: Border.all(color: OomuTokens.border),
                        ),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              radius: 16,
                              backgroundColor: OomuTokens.primarySubtle,
                              child: Icon(Icons.phone_disabled_rounded,
                                  color: OomuTokens.coral, size: 16),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs14,
                                      fontWeight: FontWeight.w700,
                                      color: OomuTokens.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${_maskPhone(phone)} · 내 화면에서 숨김',
                                    style: const TextStyle(
                                      fontSize: OomuTokens.fs12,
                                      color: OomuTokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side:
                                    const BorderSide(color: OomuTokens.border),
                                shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(OomuTokens.r8)),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                              ),
                              onPressed: () {
                                globalData
                                    .removeBlockedAcquaintancePhone(phone);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text('$name 연락처 차단이 해제됐어요.')),
                                );
                              },
                              child: const Text(
                                '해제',
                                style: TextStyle(
                                  color: OomuTokens.textPrimary,
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              );
            },
          ),
        ],
          const SizedBox(height: 22),
          const Divider(height: 1, color: OomuTokens.border),
          const SizedBox(height: 16),
          ValueListenableBuilder<List<String>>(
            valueListenable: globalData.blockedUsers,
            builder: (context, blockedList, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '앱 내 차단한 사용자 (${blockedList.length}명)',
                    style: const TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.w700,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (blockedList.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: OomuTokens.surface,
                        borderRadius: BorderRadius.circular(OomuTokens.r12),
                        border: Border.all(color: OomuTokens.border),
                      ),
                      child: const Text(
                        '앱 내에서 차단한 사용자가 없습니다.',
                        style: TextStyle(
                          fontSize: OomuTokens.fs12,
                          color: OomuTokens.textSecondary,
                        ),
                      ),
                    )
                  else
                    ...blockedList.map((userName) {
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        leading: const CircleAvatar(
                          backgroundColor: OomuTokens.primarySubtle,
                          child: Icon(Icons.person_off,
                              color: OomuTokens.coral, size: 20),
                        ),
                        title: Text(userName,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: OomuTokens.fs15)),
                        subtitle: const Text('모든 활동 및 대화 숨김 상태',
                            style: TextStyle(
                                fontSize: OomuTokens.fs12,
                                color: OomuTokens.textSecondary)),
                        trailing: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: OomuTokens.border),
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r8)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () {
                            globalData.unblockUser(userName);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('$userName님의 차단이 해제됐어요.'),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                          child: const Text('차단 해제',
                              style: TextStyle(
                                  color: OomuTokens.textPrimary,
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      );
                    }),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class ReportHistoryScreen extends StatelessWidget {
  const ReportHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text('신고 접수 및 처리 내역',
            style: TextStyle(
                color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: ValueListenableBuilder<List<Map<String, dynamic>>>(
        valueListenable: globalData.reportHistory,
        builder: (context, history, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 24시간 처리 보장 안내 배너 (애플 Guideline 1.2 요구사항 완벽 대응)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: OomuTokens.successBg,
                  borderRadius: BorderRadius.circular(OomuTokens.r14),
                  border: Border.all(color: OomuTokens.successBg),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user, color: OomuTokens.verified, size: 22),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '24시간 이내 신속 검토 및 조치 보장',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: OomuTokens.fs14,
                                color: OomuTokens.verified),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'OOMU는 건전한 만남과 안전한 커뮤니티 환경을 위해 모든 접수된 신고를 24시간 이내에 전담 운영진이 직접 검토하여 불량 콘텐츠 즉시 삭제 및 가해 유저 영구 제재를 집행합니다.',
                            style: TextStyle(
                                fontSize: OomuTokens.fs12,
                                color: OomuTokens.textBody,
                                height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text('내가 접수한 신고 목록',
                  style: TextStyle(
                      fontSize: OomuTokens.fs15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),

              if (history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text('접수된 신고 내역이 없습니다.',
                        style: TextStyle(color: OomuTokens.textSecondary)),
                  ),
                )
              else
                ...history.map((rep) {
                  final isResolved =
                      (rep['status'] ?? '').toString().contains('완료');
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: OomuTokens.surface,
                      borderRadius: BorderRadius.circular(OomuTokens.r12),
                      border: Border.all(color: OomuTokens.border),
                      boxShadow: [
                        BoxShadow(
                            color:
                                OomuTokens.textPrimary.withValues(alpha: 0.02),
                            blurRadius: 4,
                            offset: const Offset(0, 2)),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isResolved
                                    ? OomuTokens.successBg
                                    : OomuTokens.warningBg,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r6),
                              ),
                              child: Text(
                                rep['status'] ?? '접수됨',
                                style: TextStyle(
                                  fontSize: OomuTokens.fs11,
                                  fontWeight: FontWeight.bold,
                                  color: isResolved
                                      ? OomuTokens.verified
                                      : OomuTokens.warning,
                                ),
                              ),
                            ),
                            Text(rep['date'] ?? '',
                                style: const TextStyle(
                                    fontSize: OomuTokens.fs11,
                                    color: OomuTokens.textSecondary)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${rep['targetType'] ?? '대상'}: ${rep['targetUser'] ?? ''}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: OomuTokens.fs14),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '신고 사유: ${rep['reason'] ?? ''}',
                          style: const TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textBody),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class NoticeScreen extends StatelessWidget {
  const NoticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text(
          '공지사항',
          style: TextStyle(
              color: OomuTokens.textPrimary, fontWeight: FontWeight.bold),
        ),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('notices')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.campaign_outlined,
                    size: 48,
                    color: OomuTokens.border,
                  ),
                  SizedBox(height: 12),
                  Text(
                    '등록된 공지사항이 없어요',
                    style: TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.w600,
                      color: OomuTokens.textSecondary,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '새로운 소식이 생기면 여기에 바로 알려드릴게요.',
                    style: TextStyle(
                      fontSize: OomuTokens.fs13,
                      color: OomuTokens.textMuted,
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: docs.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: OomuTokens.border),
            itemBuilder: (context, i) {
              final data = docs[i].data() as Map<String, dynamic>? ?? {};
              final title = (data['title'] ?? '').toString();
              final body = (data['content'] ?? data['body'] ?? '').toString();
              final date = (data['date'] ?? '').toString();

              return Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  title: Text(
                    title,
                    style: const TextStyle(
                      fontSize: OomuTokens.fs15,
                      fontWeight: FontWeight.w600,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                  subtitle: date.isNotEmpty
                      ? Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            date,
                            style: const TextStyle(
                              fontSize: OomuTokens.fs12,
                              color: OomuTokens.textSecondary,
                            ),
                          ),
                        )
                      : null,
                  children: [
                    if (body.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: OomuTokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(OomuTokens.r8),
                        ),
                        child: Text(
                          body,
                          style: const TextStyle(
                            fontSize: OomuTokens.fs13,
                            height: 1.5,
                            color: OomuTokens.textBody,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class CustomerCenterScreen extends StatelessWidget {
  const CustomerCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SimpleListScreen(
      title: '고객센터',
      items: const [
        '자주 묻는 질문 (FAQ)',
        '1:1 문의하기',
        '이용 약관',
        '개인정보 처리방침',
      ],
      onTaps: [
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FaqDetailScreen()),
            ),
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const InquiryDetailScreen()),
            ),
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TermsDetailScreen()),
            ),
        () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const PrivacyPolicyDetailScreen()),
            ),
      ],
    );
  }
}

class FaqDetailScreen extends StatelessWidget {
  const FaqDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final faqs = [
      {
        'q': '모임 참여는 어떻게 하나요?',
        'a':
            '원하는 모임 상세 화면에서 [신청하기] 버튼을 누른 뒤, 호스트에게 간단한 신청 메시지를 전달해 보세요. 호스트가 승인하면 모임 대화방에 자동 초대됩니다.'
      },
      {
        'q': '매너온도는 어떻게 올라가나요?',
        'a': '모임 참여 완료 후 상호 매너 평가와 칭찬 배지, 커뮤니티의 따뜻한 소통 활동에 따라 매너온도가 단계별로 상승합니다.'
      },
      {
        'q': '비매너 사용자를 차단하거나 신고하고 싶어요.',
        'a':
            '상대방 프로필 화면의 우상단 더보기(⋮) 또는 채팅방 메뉴에서 [차단하기] 또는 [신고하기]를 누르면 즉시 모든 게시글, 댓글, 채팅이 숨김 처리되며 운영팀 검토 후 제재됩니다.'
      },
      {
        'q': '프로필 정보를 수정하고 싶어요.',
        'a':
            '마이페이지 상단의 [프로필 수정] 버튼을 통해 닉네임, 직무, MBTI, 라이프스타일(음주, 흡연, 반려동물) 및 대표 사진을 언제든지 변경할 수 있습니다.'
      },
    ];

    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text('자주 묻는 질문 (FAQ)',
            style: TextStyle(
                color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: faqs.length,
        separatorBuilder: (_, __) => const Divider(),
        itemBuilder: (context, i) {
          final item = faqs[i];
          return ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 8),
            title: Text(item['q']!,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: OomuTokens.fs15)),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(item['a']!,
                    style: const TextStyle(
                        fontSize: OomuTokens.fs14,
                        color: OomuTokens.textBody,
                        height: 1.5)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class InquiryDetailScreen extends StatefulWidget {
  const InquiryDetailScreen({super.key});

  @override
  State<InquiryDetailScreen> createState() => _InquiryDetailScreenState();
}

class _InquiryDetailScreenState extends State<InquiryDetailScreen> {
  final TextEditingController _msgController = TextEditingController();
  String _selectedCategory = '서비스 이용';
  bool _isSubmitted = false;

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text('1:1 문의하기',
            style: TextStyle(
                color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: OomuTokens.surfaceMuted,
                borderRadius: BorderRadius.circular(OomuTokens.r12),
                border: Border.all(color: OomuTokens.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('고객지원 안내',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: OomuTokens.fs15)),
                  SizedBox(height: 6),
                  Text('• 운영시간: 평일 10:00 ~ 18:00 (주말 및 공휴일 휴무)',
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: OomuTokens.textSecondary)),
                  Text('• 문의 이메일: codenmode@gmail.com',
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: OomuTokens.textSecondary)),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text('문의 유형',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: OomuTokens.fs14)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedCategory,
              decoration: InputDecoration(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OomuTokens.r10)),
              ),
              items: ['서비스 이용', '계정 및 인증', '신고 및 제재', '기타 건의']
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedCategory = val);
              },
            ),
            const SizedBox(height: 20),
            const Text('문의 내용',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: OomuTokens.fs14)),
            const SizedBox(height: 8),
            TextField(
              controller: _msgController,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: '궁금한 점이나 건의사항을 자세히 적어주시면 신속하게 답변해 드립니다.',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OomuTokens.r10)),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: OomuTokens.coral,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OomuTokens.r10)),
                  elevation: 0,
                ),
                onPressed: _isSubmitted
                    ? null
                    : () async {
                        final content = _msgController.text.trim();
                        if (content.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('문의 내용을 입력해 주세요.')),
                          );
                          return;
                        }
                        final uid = authService.currentUser?.uid ??
                            globalData.activeUserId;
                        if (uid.isEmpty || uid == 'guest') {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('1:1 문의를 남기려면 먼저 로그인해 주세요.'),
                              backgroundColor: OomuTokens.coral,
                            ),
                          );
                          return;
                        }
                        setState(() => _isSubmitted = true);
                        try {
                          await FirebaseFirestore.instance
                              .collection('inquiries')
                              .add({
                            'userId': uid,
                            'category': _selectedCategory,
                            'content': content,
                            'status': 'pending',
                            'createdAt': FieldValue.serverTimestamp(),
                          });
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('문의가 접수됐어요. 검토 후 신속히 답변드릴게요.'),
                              backgroundColor: OomuTokens.coral,
                            ),
                          );
                          Navigator.pop(context);
                        } catch (e) {
                          if (!context.mounted) return;
                          setState(() => _isSubmitted = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('문의 접수 중 오류가 발생했습니다: $e'),
                              backgroundColor: OomuTokens.error,
                            ),
                          );
                        }
                      },
                child: const Text('문의 접수하기',
                    style: TextStyle(
                        color: OomuTokens.surface,
                        fontWeight: FontWeight.bold,
                        fontSize: OomuTokens.fs15)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TermsDetailScreen extends StatelessWidget {
  const TermsDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text('이용 약관',
            style: TextStyle(
                color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: const SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Text(
          '제1조 (목적)\n'
          '본 약관은 OOMU(이하 "회사")가 제공하는 동네 기반 취향 모임 및 소셜 네트워킹 서비스(이하 "서비스")의 이용과 관련하여 회사와 이용자 간의 권리, 의무 및 책임사항을 규정함을 목적으로 합니다.\n\n'
          '제2조 (회원가입 및 자격)\n'
          '1. 만 19세 이상의 성인만 서비스에 가입할 수 있습니다.\n'
          '2. 타인의 정보를 도용하거나 허위 사실을 기재하여 가입한 경우 서비스 이용이 제한되거나 계정이 영구 삭제될 수 있습니다.\n\n'
          '제3조 (서비스 이용 및 회원 의무)\n'
          '1. 회원은 상호 존중과 신뢰를 바탕으로 건전한 커뮤니티 문화를 조성하여야 합니다.\n'
          '2. 음란물 배포, 사기, 욕설, 타인 비방, 무단 광고 등 불법 행위는 엄격히 금지됩니다.\n\n'
          '제4조 (계약 해지 및 이용 제한)\n'
          '회원이 본 약관의 의무를 위반하거나 운영 정책에 반하는 행위를 한 경우, 회사는 경고, 일시 정지, 영구 제재 등의 조치를 취할 수 있습니다.',
          style: TextStyle(
              fontSize: OomuTokens.fs14,
              height: 1.7,
              color: OomuTokens.textBody),
        ),
      ),
    );
  }
}

class PrivacyPolicyDetailScreen extends StatelessWidget {
  const PrivacyPolicyDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.surface,
      appBar: AppBar(
        title: const Text('개인정보 처리방침',
            style: TextStyle(
                color: OomuTokens.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
      ),
      body: const SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Text(
          'OOMU(이하 "회사")는 정보통신망 이용촉진 및 정보보호 등에 관한 법률 및 개인정보 보호법에 따라 정보주체의 개인정보를 보호하고 관련 고충을 신속하게 처리하기 위하여 다음과 같이 개인정보 처리방침을 수립·공개합니다.\n\n'
          '1. 개인정보의 수집 항목 및 방법\n'
          '• 필수항목: 닉네임, 성별, 나이, 활동 동네, 프로필 사진, 직무, MBTI\n'
          '• 인증항목: 휴대전화번호 (문자 본인확인 시에만 수집하며 별도 안전 분리 보관)\n'
          '• 서비스 이용과정에서 생성되는 정보: 기기 식별값, 서비스 이용 기록, 접속 로그\n\n'
          '2. 개인정보의 수집 및 이용 목적\n'
          '• 회원 식별 및 본인 확인, 부정 이용 방지\n'
          '• 동네 기반 맞춤 모임 추천 및 참가자 간 소셜 매칭\n'
          '• 고객 불만 접수 및 분쟁 처리, 공지사항 전달\n\n'
          '3. 개인정보의 제3자 제공\n'
          '회사는 원칙적으로 이용자의 개인정보를 외부에 제공하지 않습니다. 단, 다음의 경우는 예외로 합니다:\n'
          '• 이용자가 사전에 동의한 경우\n'
          '• 법령의 규정에 의거하거나, 수사 목적으로 법령에 정해진 절차와 방법에 따라 수사기관의 요구가 있는 경우\n'
          '• 모임 참여 시 모임 진행을 위해 필요한 최소한의 프로필 정보(닉네임, 매너온도 등)가 참가자에게 노출됩니다.\n\n'
          '4. 개인정보 처리의 위탁\n'
          '회사는 원활한 서비스 제공을 위해 다음과 같이 개인정보 처리 업무를 외부 전문기관에 위탁하고 있습니다:\n'
          '• Cloudflare Inc. (R2 Storage): 프로필 및 콘텐츠 미디어 파일의 안전한 저장 및 CDN 전송\n'
          '• Google LLC (Firebase / Firestore): 데이터베이스 호스팅 및 인증 인프라 운영\n'
          '• (주)누리고 (Solapi SMS): 본인확인 SMS 인증번호 및 알림 발송 대행\n\n'
          '5. 개인정보의 보유 및 파기\n'
          '회사는 원칙적으로 개인정보 수집 및 이용 목적이 달성된 후에는 해당 정보를 지체 없이 파기합니다. 단, 전자상거래 등에서의 소비자보호에 관한 법률 등 관계 법령의 규정에 따라 보존할 필요가 있는 경우 법정 기간 동안 안전하게 분리 보관합니다.\n\n'
          '6. 정보주체와 법정대리인의 권리·의무 및 행사방법\n'
          '이용자는 언제든지 등록되어 있는 자신의 개인정보를 조회하거나 수정할 수 있으며, 회원 탈퇴를 통해 개인정보의 수집 및 이용에 대한 동의를 철회할 수 있습니다.\n\n'
          '7. 개인정보 보호책임자 및 고충처리 문의처\n'
          '회사는 개인정보 처리에 관한 업무를 총괄해서 책임지고, 개인정보 처리와 관련한 정보주체의 불만처리 및 피해구제 등을 위하여 아래와 같이 개인정보 보호책임자를 지정하고 있습니다:\n'
          '• 개인정보 보호책임자: 코드앤무드\n'
          '• 문의 이메일: codenmode@gmail.com\n'
          '• 문의 창구: 앱 내 고객센터 1:1 문의',
          style: TextStyle(
              fontSize: OomuTokens.fs14,
              height: 1.7,
              color: OomuTokens.textBody),
        ),
      ),
    );
  }
}
