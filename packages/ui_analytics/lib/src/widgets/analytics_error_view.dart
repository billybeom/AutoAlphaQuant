// packages/ui_analytics/lib/src/widgets/analytics_error_view.dart

import 'package:flutter/material.dart';

import '../../l10n/labels.dart';
import 'analytics_notice_card.dart';

/// 에러 상태 뷰 — (있으면) 마지막 성공 asOf 라벨 → 에러 아이콘 → 무슨 일인지 한 줄 → 재시도 버튼.
/// 🔴 R10b·R10c 가 이 모양으로 부른다 — 생성자 모양을 바꾸지 않는다.
class AnalyticsErrorView extends StatelessWidget {
  const AnalyticsErrorView({
    super.key,
    required this.onRetry,
    this.lastAsOfLabel,
  });

  final VoidCallback onRetry;
  final String? lastAsOfLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Center(
      child: AnalyticsNoticeCard(
        icon: Icons.error_outline,
        tileColor: cs.secondaryContainer,
        iconColor: cs.onSecondaryContainer,
        overline: lastAsOfLabel,
        title: AnalyticsLabels.readFailedTitle,
        body: AnalyticsLabels.readFailedBody,
        action: FilledButton(
          onPressed: onRetry,
          child: const Text(AnalyticsLabels.retryButton),
        ),
      ),
    );
  }
}
