import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';

/// 읽기 실패 안내 '한 줄 띠'(이슈 #98 시안 B).
/// 섹션 제목 아래에 붙이고, 오른쪽 "다시 시도" 로 그 섹션만 다시 읽는다.
class DiscoveryFailureBand extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  /// 다시 읽는 중이면 true — 버튼 자리에 '불러오는 중…' 을 보이고 누름을 막는다.
  final bool retrying;

  const DiscoveryFailureBand({
    super.key,
    required this.message,
    required this.onRetry,
    this.retrying = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: OomuTokens.spacingMd),
      decoration: BoxDecoration(
        color: OomuTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(OomuTokens.r12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: OomuTokens.fs13,
                color: OomuTokens.textBody,
              ),
            ),
          ),
          if (retrying)
            Container(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              alignment: Alignment.center,
              padding:
                  const EdgeInsets.symmetric(horizontal: OomuTokens.spacingMd),
              child: const Text(
                '불러오는 중…',
                style: TextStyle(
                  fontSize: OomuTokens.fs13,
                  color: OomuTokens.textSecondary,
                ),
              ),
            )
          else
            InkWell(
              onTap: onRetry,
              borderRadius: BorderRadius.circular(OomuTokens.r12),
              child: Container(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                    horizontal: OomuTokens.spacingMd),
                child: const Text(
                  '다시 시도',
                  style: TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.coralText,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
