// packages/ui_analytics/lib/src/widgets/safety_block_banner.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';

class SafetyBlockBanner extends StatelessWidget {
  const SafetyBlockBanner({
    super.key,
    required this.activeFlags,
    this.onOpenLink,
  });

  final List<BlockFlag> activeFlags;
  final void Function(String link)? onOpenLink;

  @override
  Widget build(BuildContext context) {
    if (activeFlags.isEmpty) {
      return const SizedBox.shrink();
    }

    final markerFlags = <BlockFlag>[];
    final blockingFlags = <BlockFlag>[];
    for (final flag in activeFlags) {
      if (FlagIds.markerOnly.contains(flag.flagId)) {
        markerFlags.add(flag);
      } else {
        blockingFlags.add(flag);
      }
    }

    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    final Color ink = cs.onErrorContainer;
    final displayBlocking = blockingFlags.take(2).toList();
    final remainingCount = blockingFlags.length - displayBlocking.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (markerFlags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final flag in markerFlags)
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: cs.surfaceContainerHighest,
                      shape: const StadiumBorder(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Text(
                        flag.label,
                        style: th.textTheme.labelMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (blockingFlags.isNotEmpty)
          Card(
            color: cs.errorContainer,
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  for (final flag in displayBlocking) _flagRow(th, ink, flag),
                  if (remainingCount > 0)
                    Text(
                      '+$remainingCount',
                      style: th.textTheme.labelLarge?.copyWith(color: ink),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _flagRow(ThemeData th, Color ink, BlockFlag flag) {
    final String? checkpoint = flag.checkpointLabel;
    final String? link = flag.clearDeepLink;
    return Row(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.block, color: th.colorScheme.error, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      flag.label,
                      style: th.textTheme.titleSmall?.copyWith(color: ink),
                    ),
                    Text(
                      flag.clearInstruction,
                      style: th.textTheme.bodySmall?.copyWith(color: ink),
                    ),
                    if (checkpoint != null && checkpoint.isNotEmpty)
                      Text(
                        checkpoint,
                        style: th.textTheme.bodySmall?.copyWith(color: ink),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (link != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.chevron_right, color: ink, size: 24),
            onPressed: () => onOpenLink?.call(link),
          ),
      ],
    );
  }
}
