import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/journal_common.dart';
import '../timeline.dart';

/// 안내 1건 카드 — 받은 글자와 null 여부만 그린다. 구독·명령 0.
///
/// 지난 안내 행과 A-1 행이 재사용한다.
class AdviceCard extends ConsumerWidget {
  const AdviceCard({super.key, required this.item});

  final AdviceItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? suppressed = item.suppressedLabel;
    final String? confirm = item.expiredConfirmLabel;
    final String? symbol = item.symbolLabel;
    final String? side = item.sideLabel;
    final String? phoneOnly = item.phoneOnlyLabel;
    final AdvicePriceBand? band = item.priceBand;
    final String? hold = item.holdReasonLabel;
    final TextTheme tt = Theme.of(context).textTheme;
    final TextStyle? quiet = journalQuietStyle(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (suppressed != null) ...<Widget>[
              Text(suppressed, style: tt.titleSmall),
              Text(item.validityLabel, style: quiet),
              const SizedBox(height: 8),
              _reasonChips(),
            ] else ...<Widget>[
              if (confirm != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    confirm,
                    style: tt.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  if (symbol != null)
                    Expanded(child: Text(symbol, style: tt.titleMedium)),
                  if (side != null) Text(side, style: tt.titleSmall),
                ],
              ),
              const SizedBox(height: 12),
              // 얼마나 · 얼마에 = 사람이 증권 앱에서 쓰는 값 → 옅은 면에 또렷하게.
              JournalInset(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (phoneOnly != null) Text(phoneOnly),
                    Text(item.sizingLabel),
                    if (band != null) Text(band.label, style: tt.titleSmall),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(item.validityLabel, style: quiet),
              Text(item.progressLabel, style: quiet),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  if (item.isUrgent) ...<Widget>[
                    Icon(
                      Icons.priority_high,
                      size: 20,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: JournalTag(
                      label: item.statusLabel,
                      background: journalToneColor(context, item.statusTone),
                      foreground: journalToneInk(context, item.statusTone),
                    ),
                  ),
                ],
              ),
              if (hold != null) Text(hold),
              const SizedBox(height: 6),
              _reasonChips(),
            ],
            if (item.actions.isNotEmpty) const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (final AdviceAction a in item.actions)
                  _AdviceActionButton(action: a),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _reasonChips() => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: <Widget>[
      for (final ReasonChip c in item.reasons) JournalReasonChip(chip: c),
    ],
  );
}

class _AdviceActionButton extends ConsumerWidget {
  const _AdviceActionButton({required this.action});

  final AdviceAction action;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? reason = action.disabledReasonLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        OutlinedButton(
          onPressed: action.enabled
              ? () {
                  ref.read(journalLinkOpenerProvider).open(action.deepLink);
                }
              : null,
          child: Text(action.label),
        ),
        if (reason != null) Text(reason, style: journalQuietStyle(context)),
      ],
    );
  }
}
