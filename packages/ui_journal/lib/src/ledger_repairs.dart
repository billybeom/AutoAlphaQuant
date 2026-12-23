import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'common/journal_common.dart';
import 'ledger_diffs.dart';
import 'timeline.dart';

// ── Data provider ─────────────────────────────────────────────────────────────

final _ledgerRepairsProvider = StreamProvider<ListResult<LedgerRepairRow>>(
  (Ref ref) => ref.watch(journalLedgerRepositoryProvider).watchRepairs(),
);

// ── Screen ────────────────────────────────────────────────────────────────────

/// L-2 정정 이력·감사.
class LedgerRepairs extends ConsumerWidget {
  const LedgerRepairs({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Clock clock = ref.watch(journalClockProvider);
    final SafetyState? safety = ref
        .watch(journalSafetyStateProvider)
        .valueOrNull;
    final AsyncValue<ListResult<LedgerRepairRow>> list = ref.watch(
      _ledgerRepairsProvider,
    );
    return list.when(
      loading: () => const JournalSkeleton(key: Key('l2-loading')),
      error: (Object e, StackTrace s) => JournalErrorView(
        key: const Key('l2-fail'),
        lastAsOfLabel: list.valueOrNull?.asOf.label,
        onRetry: () => ref.invalidate(_ledgerRepairsProvider),
      ),
      data: (ListResult<LedgerRepairRow> v) =>
          _buildBody(context, ref, v, clock, safety),
    );
  }

  bool _isStale(ListResult<LedgerRepairRow> v, Clock clock) =>
      v.asOf.observedAt.add(v.asOf.staleAfter).isBefore(clock.nowUtc());

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    ListResult<LedgerRepairRow> list,
    Clock clock,
    SafetyState? safety,
  ) {
    final String? empty = list.emptyLabel;
    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        JournalAsOfHeader(key: const Key('l2-asof'), asOf: list.asOf),
        if (_isStale(list, clock)) JournalStaleBanner(asOf: list.asOf),
        JournalSafetyBanners(safety: safety),
        for (final (int i, LedgerRepairRow r) in list.rows.indexed)
          _RepairRow(key: ValueKey<String>('l2-row-$i'), row: r),
        if (list.rows.isEmpty && empty != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(empty, key: const Key('l2-empty')),
          ),
      ],
    );
  }
}

// ── Private repair row ────────────────────────────────────────────────────────

class _RepairRow extends ConsumerWidget {
  const _RepairRow({super.key, required this.row});

  final LedgerRepairRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? superseded = row.supersededLabel;
    final LinkAction? link = row.decisionLink;
    final TextTheme tt = Theme.of(context).textTheme;
    final TextStyle? quiet = journalQuietStyle(context);
    return Card(
      // 정정의 정정 = 들여쓴 카드.
      margin: EdgeInsets.fromLTRB(row.supersedes == null ? 16 : 36, 6, 16, 6),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            JournalTag(
              label: row.directionLabel,
              background: journalToneColor(context, row.directionTone),
              foreground: journalToneInk(context, row.directionTone),
            ),
            const SizedBox(height: 8),
            Text(row.label, style: tt.titleSmall),
            Text(row.originLabel, style: quiet),
            const SizedBox(height: 4),
            Text(row.targetText),
            Text(row.appliedAtText, style: quiet),
            if (superseded != null) Text(superseded, style: quiet),
            Row(
              children: <Widget>[
                Flexible(child: Text(row.chainStampText, style: quiet)),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () {
                    unawaited(
                      Clipboard.setData(
                        ClipboardData(text: row.chainStampText),
                      ),
                    );
                  },
                ),
              ],
            ),
            if (link != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    ref.read(journalLinkOpenerProvider).open(link.deepLink);
                  },
                  child: Text(link.label),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
