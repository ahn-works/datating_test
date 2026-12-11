import 'package:flutter/material.dart';

import '../screens/login_screen.dart';
import 'oomu_sheet.dart';
import 'oomu_tokens.dart';

/// 비로그인 상태에서 로그인이 필요한 동작(찜 등)을 눌렀을 때 쓰는 공용 안내.
/// [로그인하기]를 누르면 로그인 화면으로 가고, 성공하면 지금 화면으로 돌아온다.
Future<void> promptLogin(BuildContext context, {required String message}) async {
  final go = await OomuSheet.confirm(
    context,
    title: '로그인이 필요한 서비스예요',
    message: message,
    confirmLabel: '로그인하기',
    cancelLabel: '둘러보기',
    confirmColor: OomuTokens.coral,
  );
  if (!go || !context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => const LoginScreen(popOnSuccess: true),
    ),
  );
}
