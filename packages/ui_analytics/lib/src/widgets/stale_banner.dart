// packages/ui_analytics/lib/src/widgets/stale_banner.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../providers/analytics_providers.dart';

class StaleBanner extends ConsumerWidget {
  const StaleBanner({super.key, required this.asOf});

  final AsOf asOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clock = ref.watch(analyticsClockProvider);
    final isStale = asOf.observedAt
        .add(asOf.staleAfter)
        .isBefore(clock.nowUtc());

    if (!isStale) {
      return const SizedBox.shrink();
    }

    final ThemeData th = Theme.of(context);
    final Color ink = th.colorScheme.onTertiaryContainer;
    final String? staleLabel = asOf.staleLabel;

    return Card(
      color: th.colorScheme.tertiaryContainer,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: ink, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AnalyticsLabels.staleBannerTitle,
                    style: th.textTheme.titleSmall?.copyWith(color: ink),
                  ),
                  if (staleLabel != null && staleLabel.isNotEmpty)
                    Text(
                      staleLabel,
                      style: th.textTheme.bodySmall?.copyWith(color: ink),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
