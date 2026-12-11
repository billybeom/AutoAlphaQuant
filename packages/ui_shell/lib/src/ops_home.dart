// lib/src/ops_home.dart
//
// OpsHome — H-01 운영 홈(04 §4-1 · K44 · K45).
//
// 🔴 래퍼 없음(화면 규칙 · 부모 높이 안 ListView).
// 🔴 구독 6: watchState · watchToday · watchSummary · watchAllocation · watchDiagnostics · watchGrade.
// 🔴 블록 순서 고정(1→2→3→3b→4→5→6→7→8→9b) · 블록 9 부재.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/labels.dart';
import 'common/shell_common.dart';
import 'routing/shell_router.dart';
import 'shell_providers.dart';

// ── Data providers ─────────────────────────────────────────────────────────────

final StreamProvider<SafetyState> _homeSafetyProvider =
    StreamProvider<SafetyState>(
      (Ref ref) => ref.watch(shellSafetyRepositoryProvider).watchState(),
    );

final StreamProvider<OpsDailySummary> _homeTodayProvider =
    StreamProvider<OpsDailySummary>(
      (Ref ref) => ref.watch(shellOpsSummaryRepositoryProvider).watchToday(),
    );

final StreamProvider<AdviceInboxSummary> _homeAdviceProvider =
    StreamProvider<AdviceInboxSummary>(
      (Ref ref) => ref.watch(shellAdviceRepositoryProvider).watchSummary(),
    );

final StreamProvider<SleeveAllocationVm> _homeAllocationProvider =
    StreamProvider<SleeveAllocationVm>(
      (Ref ref) => ref.watch(shellHoldingsRepositoryProvider).watchAllocation(),
    );

final StreamProvider<DiagnosticsVm> _homeDiagnosticsProvider =
    StreamProvider<DiagnosticsVm>(
      (Ref ref) =>
          ref.watch(shellOpsStatusRepositoryProvider).watchDiagnostics(),
    );

final StreamProvider<LedgerTrustBadge> _homeTrustProvider =
    StreamProvider<LedgerTrustBadge>(
      (Ref ref) => ref.watch(shellLedgerTrustRepositoryProvider).watchGrade(),
    );

// ── OpsHome ────────────────────────────────────────────────────────────────────

/// H-01 운영 홈.
class OpsHome extends ConsumerStatefulWidget {
  const OpsHome({super.key});

  @override
  ConsumerState<OpsHome> createState() => _OpsHomeState();
}

class _OpsHomeState extends ConsumerState<OpsHome> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    switch (s) {
      case AppLifecycleState.resumed:
        ref.invalidate(_homeSafetyProvider);
        ref.invalidate(_homeTodayProvider);
        ref.invalidate(_homeAdviceProvider);
        ref.invalidate(_homeAllocationProvider);
        ref.invalidate(_homeDiagnosticsProvider);
        ref.invalidate(_homeTrustProvider);
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<OpsDailySummary> todayAv = ref.watch(_homeTodayProvider);

    if (todayAv.hasError && todayAv.valueOrNull == null) {
      return ShellErrorView(
        key: const Key('h01-fail'),
        onRetry: () => ref.invalidate(_homeTodayProvider),
      );
    }

    final OpsDailySummary? today = todayAv.valueOrNull;
    if (today == null) {
      return const ShellSkeleton(key: Key('h01-loading'));
    }

    final Clock clock = ref.watch(shellClockProvider);
    final bool stale = today.asOf.observedAt
        .add(today.asOf.staleAfter)
        .isBefore(clock.nowUtc());

    final AsyncValue<SafetyState> safetyAv = ref.watch(_homeSafetyProvider);
    final AsyncValue<AdviceInboxSummary> adviceAv = ref.watch(
      _homeAdviceProvider,
    );
    final AsyncValue<SleeveAllocationVm> allocAv = ref.watch(
      _homeAllocationProvider,
    );
    final AsyncValue<DiagnosticsVm> diagAv = ref.watch(
      _homeDiagnosticsProvider,
    );
    final AsyncValue<LedgerTrustBadge> trustAv = ref.watch(_homeTrustProvider);

    final SafetyState? safety = safetyAv.valueOrNull;
    final AdviceInboxSummary? advice = adviceAv.valueOrNull;
    final SleeveAllocationVm? alloc = allocAv.valueOrNull;
    final DiagnosticsVm? diag = diagAv.valueOrNull;
    final LedgerTrustBadge? trust = trustAv.valueOrNull;

    final ColorScheme cs = Theme.of(context).colorScheme;

    final TextTheme tt = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: <Widget>[
        // 머리 — 기준일은 작고 조용하게(이 화면 안에서만 · 공용 머리 모양은 그대로).
        DefaultTextStyle.merge(
          style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
          child: ShellAsOfHeader(key: const Key('h01-asof'), asOf: today.asOf),
        ),
        if (stale) ShellStaleBanner(asOf: today.asOf),

        // hold 배너 — 블록 아님(배너 층 · 01 §44 K295)
        if (safety != null && safety.holdLabels.isNotEmpty)
          ShellHoldBanner(
            key: const Key('h01-holds'),
            labels: safety.holdLabels,
          ),

        // 블록 1 — 안전 상태
        if (safetyAv.hasError && safety == null)
          _BlockRetry(
            key: const Key('h01-status-fail'),
            onRetry: () => ref.invalidate(_homeSafetyProvider),
          )
        else if (safety != null)
          _Block1Status(safety: safety),

        // 블록 2 — 재개 한 줄
        _Block2Resume(today: today),

        // 블록 3 — 차단 플래그
        if (safety != null) _Block3Blocked(safety: safety),

        // 블록 3b — 안내 요약
        if (advice != null) _Block3bAdvice(summary: advice),

        // 블록 4 — 슬리브 비중
        if (allocAv.hasError && alloc == null)
          _BlockRetry(
            key: const Key('h01-alloc-fail'),
            onRetry: () => ref.invalidate(_homeAllocationProvider),
          )
        else if (alloc != null)
          _Block4Alloc(vm: alloc),

        // 블록 5 — 과정 지표 3
        _Block5Process(today: today),

        // 블록 6 — 기록 대조
        if (diagAv.hasError && diag == null)
          _BlockRetry(
            key: const Key('h01-recon-fail'),
            onRetry: () => ref.invalidate(_homeDiagnosticsProvider),
          )
        else if (diag != null)
          _Block6Recon(vm: diag),

        // 블록 7 — 오늘 3 문자열
        _Block7Today(today: today),

        // 블록 8 — 다음 예정
        _Block8Upcoming(today: today),

        // 블록 9 — 부재(미결 123)
        // later: X4 calendar chip

        // 블록 9b — 원장 실사 카드
        if (safety != null && trust != null)
          _Block9bAudit(safety: safety, trust: trust, cs: cs),
      ],
    );
  }
}

// ── Block 1 ────────────────────────────────────────────────────────────────────

class _Block1Status extends ConsumerWidget {
  const _Block1Status({required this.safety});

  final SafetyState safety;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData th = Theme.of(context);
    final (IconData, Color) look = _breakerLook(
      th.colorScheme,
      safety.breakerLevel,
    );
    // 화면의 기억점 하나 — 안전 상태를 왼쪽 색 띠 + 아이콘 + 굵은 한 줄로.
    return _HomeCard(
      rail: look.$2,
      child: InkWell(
        key: const Key('h01-status'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.m5BlockBoard);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: <Widget>[
              Icon(look.$1, color: look.$2, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  safety.breakerLabel,
                  style: th.textTheme.titleLarge,
                ),
              ),
              Icon(Icons.chevron_right, color: th.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Block 2 ────────────────────────────────────────────────────────────────────

class _Block2Resume extends ConsumerWidget {
  const _Block2Resume({required this.today});

  final OpsDailySummary today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LinkAction? line = today.resumeLine;
    if (line == null) {
      return const SizedBox.shrink();
    }
    return _HomeNotice(
      tone: _NoticeTone.watch,
      icon: Icons.play_circle_outline,
      child: InkWell(
        key: const Key('h01-resume'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(line.deepLink);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 16, 12),
          child: Text(line.label),
        ),
      ),
    );
  }
}

// ── Block 3 ────────────────────────────────────────────────────────────────────

class _Block3Blocked extends ConsumerWidget {
  const _Block3Blocked({required this.safety});

  final SafetyState safety;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<BlockFlag> blocking = safety.activeFlags
        .where((BlockFlag f) => !FlagIds.markerOnly.contains(f.flagId))
        .toList();
    if (blocking.isEmpty) {
      return const SizedBox.shrink();
    }
    return _HomeNotice(
      tone: _NoticeTone.blocked,
      icon: Icons.block,
      child: InkWell(
        key: const Key('h01-blocked'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.m5BlockBoard);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: <Widget>[
              for (final BlockFlag f in blocking) Text(f.label),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Block 3b ───────────────────────────────────────────────────────────────────

class _Block3bAdvice extends ConsumerWidget {
  const _Block3bAdvice({required this.summary});

  final AdviceInboxSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AdviceInboxSummary s = summary;
    final String? dueSoon = s.dueSoonLabel;
    if (s.openCount == 0 && !s.hasSuppressedNotice) {
      return const SizedBox.shrink();
    }
    final ThemeData th = Theme.of(context);
    final TextStyle? sub = th.textTheme.bodySmall?.copyWith(
      color: th.colorScheme.onSurfaceVariant,
    );
    return _HomeNotice(
      tone: _NoticeTone.act,
      icon: Icons.inbox_outlined,
      child: InkWell(
        key: const Key('h01-advice'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.adviceInbox);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: <Widget>[
              Text(s.headline, style: th.textTheme.titleSmall),
              if (!s.hasSuppressedNotice) ...<Widget>[
                if (dueSoon != null) Text(dueSoon, style: sub),
                Text(s.trust.label, style: sub),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Block 4 ────────────────────────────────────────────────────────────────────

class _Block4Alloc extends ConsumerWidget {
  const _Block4Alloc({required this.vm});

  final SleeveAllocationVm vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<SleeveAllocationRow> top = vm.rows
        .where((SleeveAllocationRow r) => r.parentSleeve == null)
        .toList();
    final String? notice = vm.noticeText;
    final String? empty = vm.emptyLabel;
    final ThemeData th = Theme.of(context);
    final TextStyle? sub = th.textTheme.bodySmall?.copyWith(
      color: th.colorScheme.onSurfaceVariant,
    );
    return _HomeCard(
      child: InkWell(
        key: const Key('h01-alloc'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.holdingsAllocation);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final (int i, SleeveAllocationRow row)
                  in top.indexed) ...<Widget>[
                if (i > 0) const Divider(height: 1),
                _AllocRow(index: i, row: row),
              ],
              if (notice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(notice, style: sub),
                ),
              if (empty != null) Text(empty, style: sub),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllocRow extends StatelessWidget {
  const _AllocRow({required this.index, required this.row});

  final int index;
  final SleeveAllocationRow row;

  @override
  Widget build(BuildContext context) {
    final SleeveWeight? w = row.sleeveWeight;
    final String? band = row.bandStateLabel;
    final String? note = row.bandNoteText;
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    final TextStyle? sub = th.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final TextStyle? key = th.textTheme.labelMedium?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final TextStyle? value = th.textTheme.titleSmall;
    return Padding(
      key: ValueKey<String>('h01-sleeve-$index'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(row.sleeveLabel, style: th.textTheme.titleMedium),
          if (w != null) Text(w.label, style: sub),
          if (band != null) Text(band, style: sub),
          if (note != null) Text(note, style: sub),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text(ShellLabels.homeDeployed, style: key),
              const SizedBox(width: 6),
              Expanded(child: Text(row.deployedPctText, style: value)),
              Text(ShellLabels.homeParking, style: key),
              const SizedBox(width: 6),
              Expanded(child: Text(row.parkingPctText, style: value)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Block 5 ────────────────────────────────────────────────────────────────────

class _Block5Process extends StatelessWidget {
  const _Block5Process({required this.today});

  final OpsDailySummary today;

  @override
  Widget build(BuildContext context) {
    return _HomeCard(
      child: Padding(
        key: const Key('h01-process'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _ProcessLine(icon: Icons.repeat, text: today.streakText),
            _ProcessLine(icon: Icons.tune, text: today.discretionBudgetText),
            _ProcessLine(
              icon: Icons.event_outlined,
              text: today.nextRebalanceDDayText,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Block 6 ────────────────────────────────────────────────────────────────────

class _Block6Recon extends ConsumerWidget {
  const _Block6Recon({required this.vm});

  final DiagnosticsVm vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    return _HomeCard(
      child: InkWell(
        key: const Key('h01-recon'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.ledgerDiffs);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(ShellLabels.homeReconTitle, style: tt.titleMedium),
              const SizedBox(height: 6),
              for (final (int i, DiagnosticCell cell) in vm.cells.indexed)
                _CellLine(index: i, cell: cell, cs: cs),
              const SizedBox(height: 6),
              Text(
                vm.headline,
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CellLine extends StatelessWidget {
  const _CellLine({required this.index, required this.cell, required this.cs});

  final int index;
  final DiagnosticCell cell;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    final (IconData, Color) look = _cellLook(cs, cell.level);
    final TextTheme tt = Theme.of(context).textTheme;
    return Padding(
      key: ValueKey<String>('h01-cell-$index'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Icon(look.$1, color: look.$2, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(cell.label)),
          Text(cell.stateLabel, style: tt.labelLarge?.copyWith(color: look.$2)),
        ],
      ),
    );
  }
}

// ── Block 7 ────────────────────────────────────────────────────────────────────

class _Block7Today extends ConsumerWidget {
  const _Block7Today({required this.today});

  final OpsDailySummary today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData th = Theme.of(context);
    final TextStyle? chip = th.textTheme.labelLarge;
    return _HomeCard(
      child: InkWell(
        key: const Key('h01-today'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.opsRhythm);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Wrap(
            spacing: 18,
            runSpacing: 6,
            children: <Widget>[
              Text(today.todayOrdersText, style: chip),
              Text(today.todayErrorsText, style: chip),
              Text(today.signalMatchText, style: chip),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Block 8 ────────────────────────────────────────────────────────────────────

class _Block8Upcoming extends ConsumerWidget {
  const _Block8Upcoming({required this.today});

  final OpsDailySummary today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextTheme tt = Theme.of(context).textTheme;
    return _HomeCard(
      child: Padding(
        key: const Key('h01-upcoming'),
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(ShellLabels.homeUpcomingTitle, style: tt.titleMedium),
            const SizedBox(height: 4),
            for (final (int i, OpsRhythmRow r) in today.upcoming.indexed)
              _UpcomingRow(index: i, row: r),
            TextButton(
              key: const Key('h01-more'),
              onPressed: () {
                ref.read(shellLinkOpenerProvider).open(AppRoutes.opsRhythm);
              },
              child: const Text(ShellLabels.homeMore),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpcomingRow extends ConsumerWidget {
  const _UpcomingRow({required this.index, required this.row});

  final int index;
  final OpsRhythmRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? dDay = row.dDayText;
    final ThemeData th = Theme.of(context);
    final TextTheme tt = th.textTheme;
    final ColorScheme cs = th.colorScheme;
    return InkWell(
      key: ValueKey<String>('h01-up-$index'),
      onTap: () {
        ref.read(shellLinkOpenerProvider).open(AppRoutes.opsRhythm);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 8, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(row.title, style: tt.titleSmall),
                  Text(
                    row.whenText,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (dDay != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                ),
                child: Text(
                  dDay,
                  style: tt.labelLarge?.copyWith(color: cs.onPrimaryContainer),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Block 9b ───────────────────────────────────────────────────────────────────

class _Block9bAudit extends ConsumerWidget {
  const _Block9bAudit({
    required this.safety,
    required this.trust,
    required this.cs,
  });

  final SafetyState safety;
  final LedgerTrustBadge trust;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool show = safety.activeFlags.any(
      (BlockFlag f) =>
          f.flagId == FlagIds.selfAuditDue ||
          f.flagId == FlagIds.selfAuditOverdue,
    );
    if (!show) {
      return const SizedBox.shrink();
    }
    final String? link = trust.actionDeepLink;
    final TextTheme tt = Theme.of(context).textTheme;
    return Card(
      key: const Key('h01-audit'),
      color: _levelColor(cs, trust.level),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: <Widget>[
            Text(trust.label, style: tt.titleMedium),
            Text(trust.consequenceLine),
            if (link != null)
              FilledButton(
                key: const Key('h01-audit-action'),
                onPressed: () {
                  ref.read(shellLinkOpenerProvider).open(link);
                },
                child: const Text(ShellLabels.homeSelfAuditAction),
              ),
          ],
        ),
      ),
    );
  }
}

// ── _BlockRetry ────────────────────────────────────────────────────────────────

class _BlockRetry extends StatelessWidget {
  const _BlockRetry({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          onPressed: onRetry,
          child: const Text(ShellLabels.retry),
        ),
      ),
    );
  }
}

// ── 홈 카드 · 안내 줄 · 과정 칸 (모양만 · 글자는 블록이 그대로 넘긴다) ──────────────

/// 홈 블록 카드 — 가로 12 · 세로 5 여백. [rail] 이 있으면 왼쪽 색 띠(상태 블록 전용).
class _HomeCard extends StatelessWidget {
  const _HomeCard({required this.child, this.rail});

  final Widget child;
  final Color? rail;

  @override
  Widget build(BuildContext context) {
    final Color? r = rail;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: r == null
          ? child
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: r, width: 5)),
              ),
              child: child,
            ),
    );
  }
}

enum _NoticeTone { watch, act, blocked }

/// 홈 안내 줄(재개 · 차단 · 안내함) — 옅은 색 면 + 아이콘. 카드보다 한 단 가볍게.
class _HomeNotice extends StatelessWidget {
  const _HomeNotice({
    required this.tone,
    required this.icon,
    required this.child,
  });

  final _NoticeTone tone;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final (Color bg, Color fg) = switch (tone) {
      _NoticeTone.watch => (cs.tertiaryContainer, cs.onTertiaryContainer),
      _NoticeTone.act => (cs.primaryContainer, cs.onPrimaryContainer),
      _NoticeTone.blocked => (cs.errorContainer, cs.onErrorContainer),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Material(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: fg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 0),
                child: Icon(icon, color: fg, size: 22),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// 과정 지표 한 줄 — 아이콘 + 엔진 문장.
class _ProcessLine extends StatelessWidget {
  const _ProcessLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: th.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: th.textTheme.labelLarge)),
        ],
      ),
    );
  }
}

// ── Color & icon helpers ────────────────────────────────────────────────────────

(IconData, Color) _breakerLook(ColorScheme cs, BreakerLevel l) => switch (l) {
  BreakerLevel.normal => (Icons.verified_outlined, cs.primary),
  BreakerLevel.alert => (Icons.visibility_outlined, cs.tertiary),
  BreakerLevel.reduced => (Icons.trending_down, cs.tertiary),
  // ⏸ 는 hold 줄 전용 아이콘(HL-03) — 정지는 다른 모양.
  BreakerLevel.halted => (Icons.do_not_disturb_on_outlined, cs.error),
  BreakerLevel.stopped => (Icons.stop_circle_outlined, cs.error),
};

Color _levelColor(ColorScheme cs, UiLevel l) => switch (l) {
  UiLevel.ok => cs.surfaceContainerHighest,
  UiLevel.info => cs.surfaceContainerHighest,
  UiLevel.watch => cs.tertiaryContainer,
  UiLevel.act => cs.secondaryContainer,
  UiLevel.blocked => cs.errorContainer,
};

(IconData, Color) _cellLook(ColorScheme cs, UiLevel l) => switch (l) {
  UiLevel.ok => (Icons.check_circle_outline, cs.primary),
  UiLevel.info => (Icons.info_outline, cs.onSurfaceVariant),
  UiLevel.watch => (Icons.visibility_outlined, cs.tertiary),
  UiLevel.act => (Icons.error_outline, cs.secondary),
  UiLevel.blocked => (Icons.block, cs.error),
};
