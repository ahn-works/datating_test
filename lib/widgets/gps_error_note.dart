import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';

/// 동네 설정 시트에서 GPS 로 동네를 못 찾았을 때 보여주는 문구.
/// 스낵바는 모달 뒤에 깔려 안 보여서(#67) 시트 안에 그린다.
const String kGpsFailMessage = '위치를 못 찾았어요. 권한을 확인하거나 동네를 직접 검색해 주세요.';

class GpsErrorNote extends StatelessWidget {
  final String message;
  const GpsErrorNote({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        key: const ValueKey('gps-error-note'),
        style: const TextStyle(
          fontSize: OomuTokens.fs13,
          color: OomuTokens.error,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
