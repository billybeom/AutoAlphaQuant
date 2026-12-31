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
import 'theme/aaq_theme.dart' show AaqHeroTone, AaqHeroTones;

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

    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: <Widget>[
        ShellAsOfHeader(key: const Key('h01-asof'), asOf: today.asOf),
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
          _Block1Status(safety: safety, unread: safetyAv.hasError),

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
  const _Block1Status({required this.safety, required this.unread});

  final SafetyState safety;

  /// 새 값을 읽지 못했나 — [safety] 는 마지막으로 읽은 값이다.
  final bool unread;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData th = Theme.of(context);
    // 🔴 모든 주문이 막혔으면 그 말이 먼저다 — 낙폭 단계만 읽으면 막힌 동안에도 «정상»이라고 말한다(R465).
    //    무엇 때문인지와 그 글자 = 조립 앱이 이은 `ui_safety` 위젯(셸은 안전 원본을 읽지 않는다 · C-7).
    final Widget? lead = ref
        .watch(shellStatusLeadBuilderProvider)
        ?.call(safety);
    // 🔴 못 읽었으면 «정상»이라고 하지 않는다(R484) — 막혔는지도 모르므로 막혔다고도 하지 않는다. 이미 나쁜 말을 하고 있었으면
    //    그 말이 먼저다(아래에 «마지막으로 읽은 값»만 덧붙인다).
    final bool doubtful =
        unread && lead == null && safety.breakerLevel == BreakerLevel.normal;
    final IconData icon = lead != null
        ? Icons.power_settings_new_rounded
        : doubtful
        ? Icons.sync_problem_rounded
        : _breakerIcon(safety.breakerLevel);
    final AaqHeroTone look = _breakerTone(
      th,
      lead != null
          ? BreakerLevel.stopped
          : doubtful
          ? BreakerLevel.alert
          : safety.breakerLevel,
    );
    final Color ink = look.ink;
    // 화면의 기억점 하나 — 앱을 열자마자 «괜찮은가»를 색으로 답한다. 카드 전체가 안전 상태의 색이다.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Material(
        color: look.tone,
        borderRadius: const BorderRadius.all(Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('h01-status'),
          onTap: () {
            ref
                .read(shellLinkOpenerProvider)
                .open(
                  ref.read(shellStatusLinkBuilderProvider)?.call(safety) ??
                      AppRoutes.m5BlockBoard,
                );
          },
          child: Stack(
            children: <Widget>[
              Positioned(
                right: -26,
                bottom: -34,
                child: ExcludeSemantics(
                  child: Icon(
                    icon,
                    size: 172,
                    color: look.mark.withValues(alpha: 0.13),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        ShellIconTile(
                          icon: icon,
                          background: look.mark.withValues(alpha: 0.18),
                          foreground: look.mark,
                        ),
                        const Spacer(),
                        Icon(
                          Icons.chevron_right,
                          size: 28,
                          color: ink.withValues(alpha: 0.8),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (lead != null) ...<Widget>[
                      // 엔진 글자가 한 문장이라 단계 글자보다 작게 — 자르지 않고 줄을 바꾼다.
                      DefaultTextStyle.merge(
                        style: th.textTheme.headlineMedium?.copyWith(
                          color: ink,
                        ),
                        child: lead,
                      ),
                      // 낙폭 단계도 나쁘면 가리지 않는다(정상 = 보탤 말이 없다).
                      if (safety.breakerLevel != BreakerLevel.normal)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                _breakerIcon(safety.breakerLevel),
                                size: 22,
                                color: look.mark,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  safety.breakerLabel,
                                  style: th.textTheme.titleLarge?.copyWith(
                                    color: ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ] else
                      Text(
                        doubtful
                            ? ShellLabels.safetyUnread
                            : safety.breakerLabel,
                        style: doubtful
                            ? th.textTheme.headlineMedium?.copyWith(color: ink)
                            : th.textTheme.displaySmall?.copyWith(color: ink),
                      ),
                    if (unread)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          doubtful
                              ? '${ShellLabels.lastReadPrefix}${safety.breakerLabel}'
                              : ShellLabels.aboveIsLastRead,
                          style: th.textTheme.titleMedium?.copyWith(color: ink),
                        ),
                      ),
                  ],
                ),
              ),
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
      icon: Icons.play_circle_rounded,
      child: InkWell(
        key: const Key('h01-resume'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(line.deepLink);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 18, 16),
          child: Text(
            line.label,
            style: Theme.of(context).textTheme.titleSmall,
          ),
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
      icon: Icons.block_rounded,
      child: InkWell(
        key: const Key('h01-blocked'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.m5BlockBoard);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: <Widget>[
              for (final BlockFlag f in blocking)
                Text(f.label, style: Theme.of(context).textTheme.titleSmall),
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
    final Color ink = th.colorScheme.onPrimaryContainer;
    final TextStyle? sub = th.textTheme.bodySmall?.copyWith(
      color: ink.withValues(alpha: 0.78),
    );
    return _HomeNotice(
      tone: _NoticeTone.act,
      icon: Icons.inbox_rounded,
      child: InkWell(
        key: const Key('h01-advice'),
        onTap: () {
          ref.read(shellLinkOpenerProvider).open(AppRoutes.adviceInbox);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: <Widget>[
              Text(
                s.headline,
                style: th.textTheme.titleSmall?.copyWith(color: ink),
              ),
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
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
    final SleeveBandGauge? gauge = row.gauge;
    final double? deployed = row.deployedRatio;
    final double? parking = row.parkingRatio;
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    final TextStyle? sub = th.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    return Padding(
      key: ValueKey<String>('h01-sleeve-$index'),
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(row.sleeveLabel, style: th.textTheme.titleSmall),
          // 숫자 → 막대 → 설명 차례로 보이게 아래에서 위로 쌓는다(읽는 글자 순서는 그대로).
          Column(
            verticalDirection: VerticalDirection.up,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (w != null) Text(w.label, style: sub),
                    if (band != null)
                      ShellPill(
                        text: band,
                        background: cs.primaryContainer,
                        foreground: cs.onPrimaryContainer,
                      ),
                    if (note != null) Text(note, style: sub),
                  ],
                ),
              ),
              if (gauge != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _BandGauge(gauge: gauge),
                ),
              if (deployed != null && parking != null)
                _SplitBar(deployed: deployed, parking: parking),
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _BigValue(
                        label: ShellLabels.homeDeployed,
                        value: row.deployedPctText,
                        dot: cs.primary,
                      ),
                    ),
                    Expanded(
                      child: _BigValue(
                        label: ShellLabels.homeParking,
                        value: row.parkingPctText,
                        dot: cs.outlineVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 이름(작게) + 값(크게) 한 줄. [dot] = 막대에서 이 값이 차지하는 색.
class _BigValue extends StatelessWidget {
  const _BigValue({
    required this.label,
    required this.value,
    required this.dot,
  });

  final String label;
  final String value;
  final Color dot;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          child: const SizedBox.square(dimension: 8),
        ),
        Text(
          label,
          style: th.textTheme.labelMedium?.copyWith(
            color: th.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(value, style: th.textTheme.titleLarge),
      ],
    );
  }
}

/// 투자분 · 파킹 막대(파킹 = 회색 · 02 §4-3) — 엔진이 준 두 비율을 그대로 폭으로 쓴다(화면은 더하거나 나누지 않는다).
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.deployed, required this.parking});

  final double deployed;
  final double parking;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        height: 10,
        width: double.infinity,
        child: CustomPaint(
          painter: _SplitBarPainter(
            deployed: deployed,
            parking: parking,
            strong: cs.primary,
            soft: cs.outlineVariant,
          ),
        ),
      ),
    );
  }
}

class _SplitBarPainter extends CustomPainter {
  const _SplitBarPainter({
    required this.deployed,
    required this.parking,
    required this.strong,
    required this.soft,
  });

  final double deployed;
  final double parking;
  final Color strong;
  final Color soft;

  @override
  void paint(Canvas canvas, Size size) {
    const double gap = 3;
    final Radius r = Radius.circular(size.height / 2);
    void bar(double left, double right, Color c) {
      if (right - left <= 0) return;
      canvas.drawRRect(
        RRect.fromLTRBR(left, 0, right, size.height, r),
        Paint()..color = c,
      );
    }

    final double cut = size.width * deployed.clamp(0.0, 1.0);
    final double tail = size.width * parking.clamp(0.0, 1.0);
    bar(0, cut, strong);
    bar(cut > 0 ? cut + gap : 0, cut + tail, soft);
  }

  @override
  bool shouldRepaint(_SplitBarPainter old) =>
      old.deployed != deployed ||
      old.parking != parking ||
      old.strong != strong ||
      old.soft != soft;
}

/// 밴드 게이지 — 옅은 구간 = 밴드 · 세로 선 = 목표 · 점 = 지금(엔진 정규화 값 그대로).
class _BandGauge extends StatelessWidget {
  const _BandGauge({required this.gauge});

  final SleeveBandGauge gauge;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        height: 18,
        width: double.infinity,
        child: CustomPaint(
          painter: _BandGaugePainter(
            gauge: gauge,
            track: cs.surfaceContainer,
            band: cs.primaryContainer,
            target: cs.outline,
            now: cs.primary,
            ring: Theme.of(context).cardTheme.color ?? cs.surfaceContainerLow,
          ),
        ),
      ),
    );
  }
}

class _BandGaugePainter extends CustomPainter {
  const _BandGaugePainter({
    required this.gauge,
    required this.track,
    required this.band,
    required this.target,
    required this.now,
    required this.ring,
  });

  final SleeveBandGauge gauge;
  final Color track;
  final Color band;
  final Color target;
  final Color now;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => size.width * v.clamp(0.0, 1.0);
    final double mid = size.height / 2;
    RRect lane(double l, double r) =>
        // style-ok: 비중 막대
        RRect.fromLTRBR(l, mid - 5, r, mid + 5, const Radius.circular(5));
    canvas.drawRRect(lane(0, size.width), Paint()..color = track);
    canvas.drawRRect(
      lane(x(gauge.bandLowNormalized), x(gauge.bandHighNormalized)),
      Paint()..color = band,
    );
    final double t = x(gauge.targetNormalized);
    canvas.drawLine(
      Offset(t, mid - 8),
      Offset(t, mid + 8),
      Paint()
        ..color = target
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    final Offset at = Offset(
      x(gauge.actualNormalized).clamp(9.0, size.width - 9),
      mid,
    );
    canvas.drawCircle(at, 9, Paint()..color = ring);
    canvas.drawCircle(at, 6.5, Paint()..color = now);
  }

  @override
  bool shouldRepaint(_BandGaugePainter old) =>
      old.gauge != gauge ||
      old.track != track ||
      old.band != band ||
      old.target != target ||
      old.now != now ||
      old.ring != ring;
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
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _ProcessLine(icon: Icons.bolt_rounded, text: today.streakText),
            _ProcessLine(
              icon: Icons.tune_rounded,
              text: today.discretionBudgetText,
            ),
            _ProcessLine(
              icon: Icons.event_rounded,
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
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(ShellLabels.homeReconTitle, style: tt.titleMedium),
              const SizedBox(height: 8),
              for (final (int i, DiagnosticCell cell) in vm.cells.indexed)
                _CellLine(index: i, cell: cell, cs: cs),
              const SizedBox(height: 10),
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
    final Widget label = Text(cell.label, style: tt.bodyLarge);
    final Widget state = Text(
      cell.stateLabel,
      style: tt.labelLarge?.copyWith(color: look.$2),
    );
    return Padding(
      key: ValueKey<String>('h01-cell-$index'),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(look.$1, color: look.$2, size: 22),
          const SizedBox(width: 12),
          // 🆕 R490 — 글자를 키우면 한 줄에 못 선 상태가 다음 줄로 내려간다. 전에는 이름이 한 글자씩 서고 상태가 그 위에 겹쳤다.
          if (MediaQuery.textScalerOf(context).scale(1) > 1)
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: <Widget>[label, state],
              ),
            )
          else ...<Widget>[Expanded(child: label), state],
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
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (int i, String text) in <String>[
                  today.todayOrdersText,
                  today.todayErrorsText,
                  today.signalMatchText,
                ].indexed) ...<Widget>[
                  if (i > 0) const VerticalDivider(width: 1),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        // style-ok: 세 칸으로 나눈 오늘 줄의 한 칸
                        child: Text(
                          text,
                          textAlign: TextAlign.center,
                          style: chip,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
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
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(ShellLabels.homeUpcomingTitle, style: tt.titleMedium),
            const SizedBox(height: 6),
            for (final (int i, OpsRhythmRow r) in today.upcoming.indexed)
              _UpcomingRow(index: i, row: r),
            const SizedBox(height: 12),
            OutlinedButton(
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
        padding: const EdgeInsets.symmetric(vertical: 9),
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
              ShellPill(
                text: dDay,
                background: cs.primaryContainer,
                foreground: cs.onPrimaryContainer,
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
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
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

/// 홈 블록 카드 — 테두리 없는 흰 면(가로 16 · 세로 6 여백).
class _HomeCard extends StatelessWidget {
  const _HomeCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: child,
  );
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: fg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 0),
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
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          ShellIconTile(icon: icon),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: th.textTheme.titleSmall)),
        ],
      ),
    );
  }
}

// ── Color & icon helpers ────────────────────────────────────────────────────────

/// 단계 → 아이콘.
IconData _breakerIcon(BreakerLevel l) => switch (l) {
  BreakerLevel.normal => Icons.verified_rounded,
  BreakerLevel.alert => Icons.visibility_rounded,
  BreakerLevel.reduced => Icons.trending_down_rounded,
  // ⏸ 는 hold 줄 전용 아이콘(HL-03) — 정지는 다른 모양.
  BreakerLevel.halted => Icons.do_not_disturb_on_rounded,
  BreakerLevel.stopped => Icons.stop_circle_rounded,
};

/// 단계 → 카드 색 한 벌. 공용 테마가 없으면(골든 · 시험) 색 역할에서 그대로 꺼낸다.
AaqHeroTone _breakerTone(ThemeData th, BreakerLevel l) {
  final ColorScheme cs = th.colorScheme;
  final AaqHeroTones tones =
      th.extension<AaqHeroTones>() ??
      AaqHeroTones(
        normal: AaqHeroTone(
          tone: cs.primary,
          ink: cs.onPrimary,
          mark: cs.onPrimary,
        ),
        watch: AaqHeroTone(
          tone: cs.tertiary,
          ink: cs.onTertiary,
          mark: cs.onTertiary,
        ),
        stop: AaqHeroTone(tone: cs.error, ink: cs.onError, mark: cs.onError),
      );
  return switch (l) {
    BreakerLevel.normal => tones.normal,
    BreakerLevel.alert || BreakerLevel.reduced => tones.watch,
    BreakerLevel.halted || BreakerLevel.stopped => tones.stop,
  };
}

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
