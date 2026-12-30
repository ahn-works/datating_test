import 'package:flutter/material.dart';

import '../ui/oomu_button.dart';
import '../ui/oomu_sheet.dart';
import '../ui/oomu_tokens.dart';
import 'gps_error_note.dart';

/// #35 — 홈 카드의 '거리 보기' 칩을 누르면 올라오는 시트.
/// 위치가 꺼져 있어 거리를 못 보여 줄 때 이유를 말하고, 켜기 / 동네 직접 선택 두 길을 준다.
/// 권한 요청 자체는 [onAllow] 가 한다(성공하면 null, 못 했으면 사용자에게 보일 문구).
class DistanceHintSheet extends StatefulWidget {
  const DistanceHintSheet({
    super.key,
    required this.onAllow,
    required this.onPickNeighborhood,
  });

  final Future<String?> Function() onAllow;
  final VoidCallback onPickNeighborhood;

  static Future<void> show(
    BuildContext context, {
    required Future<String?> Function() onAllow,
    required VoidCallback onPickNeighborhood,
  }) {
    return OomuSheet.show<void>(
      context: context,
      builder: (_) => DistanceHintSheet(
        onAllow: onAllow,
        onPickNeighborhood: onPickNeighborhood,
      ),
    );
  }

  @override
  State<DistanceHintSheet> createState() => _DistanceHintSheetState();
}

class _DistanceHintSheetState extends State<DistanceHintSheet> {
  bool _busy = false;
  String? _note;

  Future<void> _allow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    String? note;
    try {
      note = await widget.onAllow();
    } catch (e) {
      debugPrint('[DistanceHintSheet] 위치 허용 요청 실패: $e');
      note = '위치를 켜지 못했어요. 잠시 후 다시 시도해 주세요.';
    }
    if (!mounted) return;
    if (note == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _note = note;
    });
  }

  @override
  Widget build(BuildContext context) {
    return OomuSheet(
      title: '위치가 꺼져 있어요',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(OomuTokens.pagePadding,
            OomuTokens.s16, OomuTokens.pagePadding, OomuTokens.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '켜면 내 주변 모임까지 거리를 보여 드려요. 켜지 않고 동네를 직접 골라도 그 동네 기준으로 보여 드려요.',
              style: TextStyle(
                fontSize: OomuTokens.fs14,
                height: 1.5,
                color: OomuTokens.textSecondary,
              ),
            ),
            if (_note != null) GpsErrorNote(message: _note!),
            const SizedBox(height: OomuTokens.s20),
            OomuButton(
              label: '위치 허용하기',
              isLoading: _busy,
              onPressed: _busy ? null : _allow,
            ),
            const SizedBox(height: OomuTokens.s8),
            OomuButton.secondary(
              label: '동네 직접 선택',
              onPressed: () {
                Navigator.of(context).pop();
                widget.onPickNeighborhood();
              },
            ),
          ],
        ),
      ),
    );
  }
}
