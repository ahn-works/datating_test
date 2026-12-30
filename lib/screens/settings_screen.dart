import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../utils/global_data.dart';
import '../utils/legal_texts.dart';
import '../utils/oomu_ui_helpers.dart';
import '../utils/app_image.dart';
import '../ui/oomu_tokens.dart';
import '../ui/oomu_sheet.dart';
import 'login_screen.dart';
import 'my_page_sub_screens.dart';
import 'profile_edit_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _pushNotifications = true;
  bool _marketingNotifications = false;
  bool _meetingAlerts = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.bgCanvas,
      appBar: AppBar(
        title: const Text(
          '설정',
          style: const TextStyle(
            color: OomuTokens.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: OomuTokens.fs18,
          ),
        ),
        backgroundColor: OomuTokens.surface,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: OomuTokens.textPrimary),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: OomuTokens.border, height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // 1. 프로필 요약 카드 (동적 글로벌 데이터 연동)
          ValueListenableBuilder<String>(
            valueListenable: globalData.userNickname,
            builder: (context, nickname, _) {
              return ValueListenableBuilder<double>(
                valueListenable: globalData.temperature,
                builder: (context, temp, _) {
                  return ValueListenableBuilder<String>(
                    valueListenable: globalData.userLocation,
                    builder: (context, location, _) {
                      return ValueListenableBuilder<String>(
                        valueListenable: globalData.userAvatar,
                        builder: (context, avatar, _) {
                          final displayName =
                              nickname.isNotEmpty ? nickname : '닉네임 미설정';
                          final parsedTemp =
                              OomuUiHelpers.parseMannerValue(temp);
                          final displayTemp = parsedTemp != null
                              ? '${parsedTemp.toStringAsFixed(1)}°C'
                              : '정보 없음';
                          final displayLoc =
                              location.isNotEmpty ? location : '동네 미설정';
                          final displayAvatar = avatar.trim();
                          final verifyLabel = globalData.isPhoneVerified.value
                              ? '본인인증 완료'
                              : '본인인증 미완료';

                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const ProfileEditScreen()),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: OomuTokens.surface,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r16),
                                border: Border.all(color: OomuTokens.border),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.02),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: OomuTokens.surfaceMuted,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: OomuTokens.primary
                                              .withValues(alpha: 0.3),
                                          width: 2),
                                      image: displayAvatar.isNotEmpty
                                          ? DecorationImage(
                                              image: appImg(displayAvatar),
                                              fit: BoxFit.cover,
                                            )
                                          : null,
                                    ),
                                    child: displayAvatar.isEmpty
                                        ? const Icon(
                                            Icons.person_outline_rounded,
                                            color: OomuTokens.textMuted,
                                            size: 26,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                displayName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: OomuTokens.fs16,
                                                  fontWeight: FontWeight.w700,
                                                  color: OomuTokens.textPrimary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: parsedTemp != null
                                                    ? OomuTokens.primarySubtle
                                                    : OomuTokens.surfaceMuted,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        OomuTokens.r6),
                                              ),
                                              child: Text(
                                                displayTemp,
                                                style: TextStyle(
                                                  fontSize: OomuTokens.fs11,
                                                  fontWeight: FontWeight.w700,
                                                  color: parsedTemp != null
                                                      ? OomuTokens.primary
                                                      : OomuTokens
                                                          .textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '$displayLoc · $verifyLabel',
                                          style: const TextStyle(
                                              fontSize: OomuTokens.fs12,
                                              color: OomuTokens.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.arrow_forward_ios_rounded,
                                      size: 15,
                                      color: OomuTokens.textSecondary),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),

          const SizedBox(height: 20),

          // 2. 계정 및 안전 (UGC 보호)
          _buildSectionHeader('계정 및 안전 (안심 보호)'),
          _buildCardGroup([
            _buildTile(
              icon: Icons.shield_outlined,
              iconColor: OomuTokens.primary,
              title: '차단 사용자 관리',
              subtitle: '차단한 사용자는 내 피드와 채팅에서 즉시 숨겨집니다',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BlockManageScreen()),
              ),
            ),
            const Divider(height: 1, indent: 56, color: OomuTokens.border),
            _buildTile(
              icon: Icons.flag_outlined,
              iconColor: OomuTokens.warningRed,
              title: '신고 접수 및 처리 내역',
              subtitle: '24시간 내 운영팀 검토 내역 및 조치 결과 확인',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReportHistoryScreen()),
              ),
            ),
          ]),

          const SizedBox(height: 20),

          // 3. 알림 설정
          _buildSectionHeader('알림 설정'),
          _buildCardGroup([
            _buildSwitchTile(
              icon: Icons.notifications_active_outlined,
              title: '실시간 알림',
              subtitle: '새로운 댓글, 채팅, 모임 참여 신청 알림',
              value: _pushNotifications,
              onChanged: (val) => setState(() => _pushNotifications = val),
            ),
            const Divider(height: 1, indent: 56, color: OomuTokens.border),
            _buildSwitchTile(
              icon: Icons.bolt_outlined,
              title: '동네 번개 및 모임 알림',
              subtitle: '내 관심 지역의 새로운 핫스팟 및 번개 소식',
              value: _meetingAlerts,
              onChanged: (val) => setState(() => _meetingAlerts = val),
            ),
            const Divider(height: 1, indent: 56, color: OomuTokens.border),
            _buildSwitchTile(
              icon: Icons.campaign_outlined,
              title: '이벤트 및 혜택 알림',
              subtitle: 'KOPIS 제휴 공연 할인 및 앱 혜택 소식 수신',
              value: _marketingNotifications,
              onChanged: (val) => setState(() => _marketingNotifications = val),
            ),
          ]),

          const SizedBox(height: 20),

          // 4. 고객 지원 및 가이드
          _buildSectionHeader('고객 지원 및 정책'),
          _buildCardGroup([
            _buildTile(
              icon: Icons.announcement_outlined,
              iconColor: OomuTokens.primary,
              title: '공지사항',
              subtitle: 'OOMU의 새로운 기능과 커뮤니티 업데이트',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NoticeScreen()),
              ),
            ),
            const Divider(height: 1, indent: 56, color: OomuTokens.border),
            _buildTile(
              icon: Icons.support_agent_outlined,
              iconColor: OomuTokens.verified,
              title: '고객센터 & 커뮤니티 가이드라인',
              subtitle: '1:1 문의, 안전 수칙 및 클린 커뮤니티 규칙',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CustomerCenterScreen()),
              ),
            ),
            const Divider(height: 1, indent: 56, color: OomuTokens.border),
            _buildTile(
              icon: Icons.description_outlined,
              iconColor: OomuTokens.textSecondary,
              title: '이용약관 및 개인정보 처리방침',
              subtitle: '서비스 이용 약관, 위치정보, 개인정보 보호정책',
              onTap: () => _showTermsDialog(context),
            ),
          ]),

          const SizedBox(height: 24),

          // 5. 로그아웃 및 계정 탈퇴
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showLogoutDialog(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: OomuTokens.border),
                      backgroundColor: OomuTokens.surface,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OomuTokens.r12)),
                    ),
                    child: const Text(
                      '로그아웃',
                      style: const TextStyle(
                        color: OomuTokens.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: OomuTokens.fs14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showWithdrawDialog(context),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                          color: OomuTokens.warningRed.withValues(alpha: 0.3)),
                      backgroundColor: OomuTokens.surface,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OomuTokens.r12)),
                    ),
                    child: const Text(
                      '회원 탈퇴',
                      style: const TextStyle(
                        color: OomuTokens.warningRed,
                        fontWeight: FontWeight.w700,
                        fontSize: OomuTokens.fs14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // 6. 앱 버전 정보 푸터
          Center(
            child: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: OomuTokens.surface,
                    borderRadius: BorderRadius.circular(OomuTokens.r20),
                    border: Border.all(color: OomuTokens.border),
                  ),
                  child: const Text(
                    'OOMU v1.4.0 (최신 버전)',
                    style: const TextStyle(
                        fontSize: OomuTokens.fs12,
                        color: OomuTokens.textSecondary,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '동네와 취향을 잇는 가장 따뜻한 소셜 플랫폼',
                  style: const TextStyle(
                      fontSize: OomuTokens.fs11, color: OomuTokens.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: OomuTokens.fs13,
          fontWeight: FontWeight.w700,
          color: OomuTokens.textSecondary,
          letterSpacing: -0.2,
        ),
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: OomuTokens.surface,
        borderRadius: BorderRadius.circular(OomuTokens.r16),
        border: Border.all(color: OomuTokens.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OomuTokens.r16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(OomuTokens.r10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: OomuTokens.fs14,
                      fontWeight: FontWeight.w700,
                      color: OomuTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: OomuTokens.fs12,
                      color: OomuTokens.textSecondary,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right,
                color: OomuTokens.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: OomuTokens.primarySubtle,
              borderRadius: BorderRadius.circular(OomuTokens.r10),
            ),
            child: Icon(icon, color: OomuTokens.primary, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: OomuTokens.fs14,
                    fontWeight: FontWeight.w700,
                    color: OomuTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: OomuTokens.fs12,
                    color: OomuTokens.textSecondary,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: OomuTokens.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) async {
    final ok = await OomuSheet.confirm(
      context,
      title: '로그아웃',
      message: '정말 로그아웃 할까요?\n로그아웃 후에도 계정 데이터는 안전하게 보관돼요.',
      confirmLabel: '로그아웃',
      confirmColor: OomuTokens.coral,
    );
    if (!ok || !context.mounted) return;
    await authService.signOut();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen(initialStage: 2)),
      (_) => false,
    );
  }

  void _showWithdrawDialog(BuildContext context) async {
    final ok = await OomuSheet.confirm(
      context,
      title: '회원 탈퇴 안내',
      message:
          '회원 탈퇴 시 작성하신 모임, 게시글, 매너 온도 및 프로필 정보가 영구 삭제되며 복구할 수 없어요. 내가 쓴 글의 댓글, 내가 연 모임과 채팅방은 이웃에게서도 사라져요.\n정말 탈퇴를 진행할까요?',
      confirmLabel: '탈퇴하기',
      confirmColor: OomuTokens.error,
    );
    if (!ok || !context.mounted) return;
    final navigator = Navigator.of(context);
    final progress = _showWithdrawProgress(context);
    try {
      try {
        await authService.deleteAccount();
      } finally {
        if (navigator.mounted) navigator.pop();
        await progress;
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('회원 탈퇴가 안전하게 완료됐어요.')),
      );
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen(initialStage: 2)),
        (_) => false,
      );
    } catch (e) {
      // 체크리스트 C21: 원시 오류 문구 대신 사람이 읽을 안내를 보인다. 로그인은 그대로라 다시 시도할 수 있다.
      debugPrint('[SettingsScreen] 회원탈퇴 실패: $e');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('탈퇴가 완료되지 않았어요. 잠시 후 다시 시도해 주세요.')),
      );
    }
  }

  /// 탈퇴를 처리하는 동안 띄우는 시트. 끝날 때까지 닫히지 않아 다른 화면에서 새 글이 써지지 않는다.
  Future<void> _showWithdrawProgress(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (_) => const PopScope(
        canPop: false,
        child: OomuSheet(
          showHandle: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(OomuTokens.pagePadding, OomuTokens.s24,
                OomuTokens.pagePadding, OomuTokens.s24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '탈퇴를 처리하고 있어요',
                  style: TextStyle(
                    fontSize: OomuTokens.fs18,
                    fontWeight: OomuTokens.w700,
                    color: OomuTokens.textPrimary,
                  ),
                ),
                SizedBox(height: OomuTokens.s8),
                Text(
                  '사진과 글, 채팅을 지우는 중이에요. 잠시만 기다려 주세요.',
                  style: TextStyle(
                    fontSize: OomuTokens.fs14,
                    height: 1.5,
                    color: OomuTokens.textSecondary,
                  ),
                ),
                SizedBox(height: OomuTokens.s20),
                LinearProgressIndicator(
                  minHeight: 4,
                  color: OomuTokens.primary,
                  backgroundColor: OomuTokens.surfaceMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTermsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: OomuTokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(OomuTokens.r24)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.9,
          minChildSize: 0.5,
          expand: false,
          builder: (_, scrollController) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: OomuTokens.divider,
                      borderRadius: BorderRadius.circular(OomuTokens.r2)),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined,
                        color: OomuTokens.primary, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: const Text('이용약관 및 커뮤니티 정책',
                          style: const TextStyle(
                              fontSize: OomuTokens.fs16,
                              fontWeight: FontWeight.w700,
                              color: OomuTokens.textPrimary)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 22),
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: OomuTokens.border),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: const [
                    Text(
                      '이용약관',
                      style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w700,
                          color: OomuTokens.textPrimary),
                    ),
                    SizedBox(height: 8),
                    Text(
                      LegalTexts.termsOfService,
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: OomuTokens.textSecondary,
                          height: 1.6),
                    ),
                    SizedBox(height: 24),
                    Text(
                      '커뮤니티 정책',
                      style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w700,
                          color: OomuTokens.textPrimary),
                    ),
                    SizedBox(height: 8),
                    Text(
                      '불건전 콘텐츠 무관용 원칙\nOOMU는 애플 App Store 및 구글 Play 커뮤니티 가이드라인을 엄격히 준수합니다. 비방, 혐오 발언, 성희롱, 무단 광고성 게시물은 24시간 내 무관용 원칙으로 삭제되며 가해자는 즉시 영구 차단 조치됩니다.\n\n'
                      '프로필 교환\n프로필 교환은 상호 수락 시에만 제한적으로 공개됩니다.\n\n'
                      '매너 온도 및 매칭 신뢰 시스템\n36.5°C를 기본으로 하며, 모임 참여자들의 상호 매너 평가를 통해 신뢰도를 유지합니다.',
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: OomuTokens.textSecondary,
                          height: 1.6),
                    ),
                    SizedBox(height: 24),
                    Text(
                      '개인정보 처리방침',
                      style: TextStyle(
                          fontSize: OomuTokens.fs14,
                          fontWeight: FontWeight.w700,
                          color: OomuTokens.textPrimary),
                    ),
                    SizedBox(height: 8),
                    Text(
                      LegalTexts.privacyPolicy,
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: OomuTokens.textSecondary,
                          height: 1.6),
                    ),
                  ],
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: OomuTokens.primary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(OomuTokens.r14)),
                      ),
                      child: const Text('확인',
                          style: const TextStyle(
                              color: OomuTokens.surface,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
