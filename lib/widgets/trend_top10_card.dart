import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';
import '../utils/discovery_load.dart';
import '../utils/trend_sheet_groups.dart';
import 'balanced_text.dart';
import 'discovery_failure_band.dart';

typedef _Trend = ({int rank, String keyword, double share});

/// 발견 탭 '2040 요즘 관심사' TOP 10(#195, 막대형 시안). 보기 전용.
/// 읽는 중이거나, 3개가 안 되거나, 갱신한 지 3일이 넘었으면 아무것도 그리지 않는다.
class TrendTop10Card extends StatefulWidget {
  /// 시험용: app_config/trend_top10 읽기를 바꿔 끼운다. 문서가 없으면 null.
  @visibleForTesting
  final Future<Map<String, dynamic>?> Function()? loader;

  const TrendTop10Card({super.key, this.loader});

  @override
  State<TrendTop10Card> createState() => _TrendTop10CardState();
}

class _TrendTop10CardState extends State<TrendTop10Card> {
  static const int _collapsedCount = 5;
  static const int _maxCount = 10;
  static const int _minCount = 3;
  static const Duration _maxAge = Duration(days: 3);
  static const double _barHeight = 8;
  static const double _rowMinHeight = 44;

  List<_Trend>? _items;
  bool _failed = false;
  bool _retrying = false;
  bool _expanded = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    if (_failed) setState(() => _retrying = true);
    final result = await loadWithTimeout(widget.loader ?? _readFromFirestore);
    if (!mounted || request != _request) return;
    setState(() {
      _retrying = false;
      if (result.failed) {
        // 이미 보여 준 순위가 있으면 다시 읽기 실패로 지우지 않는다.
        _failed = _items == null;
      } else {
        _failed = false;
        _items = _parse(result.data);
      }
    });
  }

  static Future<Map<String, dynamic>?> _readFromFirestore() async {
    if (Firebase.apps.isEmpty) return null;
    final snapshot = await FirebaseFirestore.instance
        .collection('app_config')
        .doc('trend_top10')
        .get();
    if (isFailedEmptyRead(
        empty: !snapshot.exists, fromCache: snapshot.metadata.isFromCache)) {
      throw StateError('offline');
    }
    return snapshot.data();
  }

  /// 지난 순위를 지금 것처럼 보이지 않게, 갱신 시각을 못 읽거나 오래됐으면 비운다.
  /// 낱말이나 값이 빠진 줄은 채워 넣지 않고 뺀다.
  static List<_Trend> _parse(Map<String, dynamic>? doc) {
    final updatedAt = doc?['updatedAt'];
    final at = updatedAt is String ? DateTime.tryParse(updatedAt) : null;
    final raw = doc?['items'];
    if (at == null || DateTime.now().difference(at) > _maxAge || raw is! List) {
      return const [];
    }
    final items = <_Trend>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final rank = entry['rank'];
      final keyword = entry['keyword'];
      final ratio = entry['ratio'];
      if (rank is! num || keyword is! String || ratio is! num) continue;
      if (keyword.trim().isEmpty || !ratio.isFinite) continue;
      items.add((
        rank: rank.toInt(),
        keyword: keyword.trim(),
        share: (ratio / 100).clamp(0.0, 1.0).toDouble(),
      ));
    }
    items.sort((a, b) => a.rank.compareTo(b.rank));
    return items.take(_maxCount).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return _framed(DiscoveryFailureBand(
        message: '관심사를 불러오지 못했어요',
        onRetry: _load,
        retrying: _retrying,
      ));
    }
    final items = _items;
    if (items == null || items.length < _minCount) {
      return const SizedBox.shrink();
    }
    return _framed(_card(items));
  }

  Widget _framed(Widget child) => Padding(
        padding: const EdgeInsets.fromLTRB(
            OomuTokens.s20, OomuTokens.s12, OomuTokens.s20, 0),
        child: child,
      );

  Widget _card(List<_Trend> items) {
    final visible =
        _expanded ? items : items.take(_collapsedCount).toList(growable: false);
    return Material(
      color: OomuTokens.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OomuTokens.r16),
        side: const BorderSide(color: OomuTokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OomuTokens.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(showToggle: items.length > _collapsedCount),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  OomuTokens.s16, 0, OomuTokens.s16, OomuTokens.s8),
              child: _keepAllText(
                '구글 급상승어와 모임 낱말 중 20~40대가 네이버에서 많이 찾은 순',
                const TextStyle(
                  fontSize: OomuTokens.fs12,
                  color: OomuTokens.textMuted,
                ),
              ),
            ),
            for (var i = 0; i < visible.length; i++) _row(i + 1, visible[i]),
          ],
        ),
      ),
    );
  }

  Widget _header({required bool showToggle}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: OomuTokens.touchTarget),
      child: Row(
        children: [
          const SizedBox(width: OomuTokens.s16),
          Expanded(
            child: _keepAllText(
              '2040 요즘 관심사',
              const TextStyle(
                fontSize: OomuTokens.fs17,
                fontWeight: OomuTokens.w700,
                color: OomuTokens.textPrimary,
              ),
            ),
          ),
          if (showToggle)
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: OomuTokens.touchTarget,
                  minHeight: OomuTokens.touchTarget,
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: OomuTokens.s16),
                child: Text(
                  _expanded ? '접기' : '더보기',
                  style: const TextStyle(
                    fontSize: OomuTokens.fs13,
                    fontWeight: OomuTokens.w600,
                    color: OomuTokens.textMuted,
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: OomuTokens.s16),
        ],
      ),
    );
  }

  /// 띄어쓰기에서만 줄을 바꾼다. [maxLines] 를 넘는 글은 원문을 넘겨 '…' 가 붙게 한다.
  Widget _keepAllText(String text, TextStyle style, {int? maxLines}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final merged = DefaultTextStyle.of(context).style.merge(style);
        final kept = BalancedText.keepAll(text, merged,
            MediaQuery.textScalerOf(context), constraints.maxWidth);
        final fits =
            maxLines == null || '\n'.allMatches(kept).length < maxLines;
        return Text(
          fits ? kept : text,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }

  Widget _row(int rank, _Trend item) {
    final word = _keepAllText(
      item.keyword,
      const TextStyle(
        fontSize: OomuTokens.fs15,
        fontWeight: OomuTokens.w600,
        color: OomuTokens.textPrimary,
      ),
      maxLines: 2,
    );
    // 글자를 크게 하면 막대를 옆에 둘 자리가 없어 낱말 아래로 내린다.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _rowMinHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: OomuTokens.s16, vertical: OomuTokens.s6),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: OomuTokens.s20),
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: OomuTokens.fs15,
                  fontWeight: OomuTokens.w700,
                  color: OomuTokens.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: OomuTokens.s12),
            if (stacked)
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    word,
                    const SizedBox(height: OomuTokens.s6),
                    _bar(item.share),
                  ],
                ),
              )
            else ...[
              Expanded(flex: 2, child: word),
              const SizedBox(width: OomuTokens.s12),
              Expanded(flex: 3, child: _bar(item.share)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bar(double share) {
    final radius = BorderRadius.circular(OomuTokens.r6);
    return Container(
      height: _barHeight,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: OomuTokens.border, borderRadius: radius),
      child: FractionallySizedBox(
        widthFactor: share,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: OomuTokens.textPrimary, borderRadius: radius),
        ),
      ),
    );
  }
}
