import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';

/// #168 — 지도 탐색 목록 아래, 좌표가 없어 핀을 못 찍는 모임 구역의 머리글.
class UnplacedMeetupsHeader extends StatelessWidget {
  const UnplacedMeetupsHeader({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          OomuTokens.pagePadding, OomuTokens.s24, OomuTokens.pagePadding, OomuTokens.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '위치가 정해지지 않은 모임 ($count)',
            style: const TextStyle(
              fontSize: OomuTokens.fs16,
              fontWeight: FontWeight.w600,
              color: OomuTokens.textPrimary,
            ),
          ),
          const SizedBox(height: OomuTokens.s4),
          const Text(
            '지도에는 표시되지 않아요. 반경과 상관없이 보여 드려요.',
            style: TextStyle(
              fontSize: OomuTokens.fs13,
              color: OomuTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
