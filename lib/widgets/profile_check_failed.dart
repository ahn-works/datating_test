import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/oomu_empty_state.dart';
import '../ui/oomu_tokens.dart';

/// #252: 프로필 확인에 실패했을 때(네트워크 등) 보이는 안내. 프로필 설정으로 보내지 않고 다시 시도하게 한다.
/// 확인이 끝날 때까지는 연타해도 [onRetry] 를 한 번만 부른다(#265).
class ProfileCheckFailed extends StatefulWidget {
  const ProfileCheckFailed({super.key, required this.onRetry});

  final FutureOr<void> Function() onRetry;

  @override
  State<ProfileCheckFailed> createState() => _ProfileCheckFailedState();
}

class _ProfileCheckFailedState extends State<ProfileCheckFailed> {
  bool _busy = false;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OomuTokens.background,
      body: SafeArea(
        child: OomuEmptyState(
          icon: Icons.cloud_off_outlined,
          title: '내 정보를 불러오지 못했어요',
          subtitle: '네트워크를 확인하고 다시 시도해 주세요.',
          buttonLabel: _busy ? '확인하고 있어요…' : '다시 시도',
          onButtonPressed: _retry,
        ),
      ),
    );
  }
}
