import 'package:flutter/material.dart';

import '../ui/oomu_empty_state.dart';
import '../ui/oomu_tokens.dart';

/// #252: 프로필 확인에 실패했을 때(네트워크 등) 보이는 안내. 프로필 설정으로 보내지 않고 다시 시도하게 한다.
class ProfileCheckFailed extends StatelessWidget {
  const ProfileCheckFailed({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.background,
      body: SafeArea(
        child: OomuEmptyState(
          icon: Icons.cloud_off_outlined,
          title: '내 정보를 불러오지 못했어요',
          subtitle: '네트워크를 확인하고 다시 시도해 주세요.',
          buttonLabel: '다시 시도',
          onButtonPressed: onRetry,
        ),
      ),
    );
  }
}
