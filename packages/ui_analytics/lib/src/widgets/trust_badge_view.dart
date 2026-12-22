// packages/ui_analytics/lib/src/widgets/trust_badge_view.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';

import '../../l10n/labels.dart';

class TrustBadgeView extends StatelessWidget {
  const TrustBadgeView({super.key, required this.trust, this.onOpenLink});

  final LedgerTrustBadge trust;
  final void Function(String link)? onOpenLink;

  /// (바탕, 글자) — 짝을 맞춘 화면 색만 쓴다.
  (Color, Color) _levelLook(ColorScheme cs, UiLevel level) => switch (level) {
    UiLevel.ok => (cs.primaryContainer, cs.onPrimaryContainer),
    UiLevel.info => (cs.surfaceContainerHighest, cs.onSurface),
    UiLevel.watch => (cs.tertiaryContainer, cs.onTertiaryContainer),
    UiLevel.act => (cs.tertiaryContainer, cs.onTertiaryContainer),
    UiLevel.blocked => (cs.errorContainer, cs.onErrorContainer),
  };

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final (Color bgColor, Color ink) = _levelLook(
      Theme.of(context).colorScheme,
      trust.level,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(trust.label, style: tt.titleSmall?.copyWith(color: ink)),
          if (trust.consequenceLine.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: Text(
                trust.consequenceLine,
                style: tt.labelSmall?.copyWith(color: ink),
              ),
            ),
          if (trust.upgradeHint != null && trust.upgradeHint!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: Text(
                trust.upgradeHint!,
                style: tt.labelSmall?.copyWith(color: ink),
              ),
            ),
          if (trust.actionDeepLink != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => onOpenLink?.call(trust.actionDeepLink!),
                child: Text(
                  AnalyticsLabels.actionViewButton,
                  style: tt.labelMedium?.copyWith(
                    color: ink,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
