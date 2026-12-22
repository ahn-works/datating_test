import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';
import '../utils/app_image.dart';
import '../utils/oomu_ui_helpers.dart';
import '../utils/trend_sheet_groups.dart';

// #124 — 홈 '우리 동네 인기 트렌드 전체' 시트의 목록 조각(묶음 머리글 · 한 줄).
// 눌렀을 때의 이동(onTap)은 시트 쪽(oomu_home_screen)에 그대로 있다.

/// '진행 중' / '1월' / '일정 확인 필요' 같은 묶음 머리글.
class TrendGroupHeader extends StatelessWidget {
  const TrendGroupHeader({super.key, required this.title, this.first = false});

  final String title;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, first ? 12 : 24, 20, 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: OomuTokens.fs17,
          fontWeight: FontWeight.w600,
          color: OomuTokens.textPrimary,
        ),
      ),
    );
  }
}

/// 포스터 + 분류 + 제목(2줄) + 장소 + 날짜·D-day. 카드 테두리·분홍 배지 없음.
class TrendEventRow extends StatelessWidget {
  const TrendEventRow({super.key, required this.entry, this.showDivider = true});

  final TrendEntry entry;

  /// 같은 묶음의 마지막 줄이면 구분선을 그리지 않는다.
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final title = OomuUiHelpers.formatTitle(entry.title);
    final location = entry.location.isNotEmpty ? entry.location : '지역 미확인';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _Poster(poster: entry.poster),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (entry.category.isNotEmpty) ...[
                      Text(
                        entry.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: OomuTokens.fs13,
                          color: OomuTokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: OomuTokens.fs15,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: OomuTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: OomuTokens.fs13,
                        color: OomuTokens.textSecondary,
                      ),
                    ),
                    if (entry.dateLabel.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.dateLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: OomuTokens.fs13,
                                fontWeight: FontWeight.w500,
                                color: OomuTokens.textPrimary,
                              ),
                            ),
                          ),
                          if (entry.badge.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: OomuTokens.surfaceMuted,
                                borderRadius:
                                    BorderRadius.circular(OomuTokens.r6),
                              ),
                              child: Text(
                                entry.badge,
                                style: const TextStyle(
                                  fontSize: OomuTokens.fs12,
                                  fontWeight: FontWeight.w600,
                                  color: OomuTokens.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 1, thickness: 1, color: OomuTokens.divider),
          ),
      ],
    );
  }
}

/// 64x88 포스터. 없거나 깨지면 엉뚱한 사진 대신 연한 색 블록.
class _Poster extends StatelessWidget {
  const _Poster({required this.poster});

  final String poster;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(color: OomuTokens.surfaceMuted);
    return ClipRRect(
      borderRadius: BorderRadius.circular(OomuTokens.r12),
      child: SizedBox(
        width: 64,
        height: 88,
        child: poster.isEmpty
            ? placeholder
            : Image(
                image: appImg(poster),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

/// 목록이 비었을 때: 불러오는 중 / 읽기 실패(다시 시도) / 행사 없음.
class TrendSheetMessage extends StatelessWidget {
  const TrendSheetMessage({
    super.key,
    required this.loading,
    required this.failed,
    required this.onRetry,
  });

  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = loading
        ? '잠시만요, 불러오고 있어요'
        : failed
            ? '행사를 불러오지 못했어요'
            : '지금 볼 수 있는 행사가 없어요';
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: const TextStyle(
              fontSize: OomuTokens.fs14,
              color: OomuTokens.textSecondary,
            ),
          ),
          if (failed && !loading) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                minimumSize: const Size(88, 44),
                foregroundColor: OomuTokens.textPrimary,
              ),
              child: const Text('다시 시도'),
            ),
          ],
        ],
      ),
    );
  }
}

/// 시트가 읽어 오는 목록을 한 번만 요청해 들고 있고, 실패하면 다시 요청한다.
class TrendSheetLoader extends StatefulWidget {
  const TrendSheetLoader({super.key, required this.load, required this.builder});

  final Future<List<Map<String, dynamic>>> Function() load;
  final Widget Function(
      BuildContext context,
      AsyncSnapshot<List<Map<String, dynamic>>> snapshot,
      VoidCallback retry) builder;

  @override
  State<TrendSheetLoader> createState() => _TrendSheetLoaderState();
}

class _TrendSheetLoaderState extends State<TrendSheetLoader> {
  late Future<List<Map<String, dynamic>>> _future = widget.load();

  void _retry() {
    // setState 콜백은 Future 를 돌려주면 안 되므로 블록으로 쓴다.
    setState(() {
      _future = widget.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) => widget.builder(context, snapshot, _retry),
    );
  }
}
