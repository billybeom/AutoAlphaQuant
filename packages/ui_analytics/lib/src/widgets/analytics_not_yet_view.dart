// packages/ui_analytics/lib/src/widgets/analytics_not_yet_view.dart

import 'package:flutter/material.dart';

/// 🆕 R425(01 §8 미결 553) — 아직 값이 없을 때의 본문(문장은 받은 그대로 · 실패가 아니라 «다시 시도» 단추가 없다).
class AnalyticsNotYetView extends StatelessWidget {
  const AnalyticsNotYetView({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.schedule,
              size: 36,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
