import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';
import '../utils/app_image.dart';

/// '내 모임 > 참여 예정' 맨 아래의 '지난 모임' 묶음(#153 A안).
class MyPastMeetups extends StatelessWidget {
  const MyPastMeetups({super.key, required this.meetups, required this.onTap});

  final List<Map<String, dynamic>> meetups;
  final ValueChanged<Map<String, dynamic>> onTap;

  static const TextStyle _title = TextStyle(
    fontSize: OomuTokens.fs16,
    fontWeight: OomuTokens.w600,
    color: OomuTokens.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('지난 모임 ${meetups.length}', style: _title),
        const SizedBox(height: OomuTokens.s4),
        for (final m in meetups)
          InkWell(
            onTap: () => onTap(m),
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: OomuTokens.s8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(OomuTokens.r12),
                    child: Image(
                      image: appImg(m['imageUrl']?.toString()),
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      opacity: const AlwaysStoppedAnimation(0.7),
                      errorBuilder: (_, __, ___) => const ColoredBox(
                        color: OomuTokens.surfaceMuted,
                        child: SizedBox(width: 48, height: 48),
                      ),
                    ),
                  ),
                  const SizedBox(width: OomuTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (m['title'] ?? '').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: OomuTokens.fs15,
                            fontWeight: OomuTokens.w600,
                            color: OomuTokens.textBody,
                          ),
                        ),
                        const SizedBox(height: OomuTokens.s4),
                        Text(
                          [m['date'], m['location']]
                              .map((v) => (v ?? '').toString())
                              .where((v) => v.isNotEmpty)
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: OomuTokens.fs13,
                            color: OomuTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      size: 20, color: OomuTokens.textTertiary),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
