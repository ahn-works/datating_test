import 'package:flutter/material.dart';
import '../ui/oomu_tokens.dart';
import 'package:flutter/services.dart';

class ErrorScreen extends StatelessWidget {
  final String? title;
  final String? message;
  final VoidCallback? onRetry;

  const ErrorScreen({
    super.key,
    this.title,
    this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: OomuTokens.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(
                  color: OomuTokens.primarySubtle,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  size: 46,
                  color: OomuTokens.error,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                title ?? '네트워크 연결이 불안정해요',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: OomuTokens.fs20,
                  fontWeight: FontWeight.w800,
                  color: OomuTokens.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message ?? '인터넷 연결 상태를 확인한 후 다시 시도해주세요.\n잠시 후 자동으로 복구될 수도 있습니다.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: OomuTokens.textMuted,
                  fontSize: OomuTokens.fs14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.maybePop(context);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: OomuTokens.textMuted,
                      side: const BorderSide(color: OomuTokens.border),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(OomuTokens.r14)),
                    ),
                    child: const Text('뒤로 가기', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      if (onRetry != null) {
                        onRetry!();
                      } else {
                        Navigator.maybePop(context);
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('다시 시도', style: TextStyle(fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: OomuTokens.coral,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(OomuTokens.r14)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
