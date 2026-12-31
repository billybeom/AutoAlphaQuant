// lib/src/shell_scaffold.dart
//
// ShellRoot · ShellBandOverlay · (private) _ShellNavigator · _PhoneBack ·
// _TabBack · _PhoneHome · _JournalTab · _PlanTab · _WebFrame · _WebBody · _shellAlertsProvider.
//
// 🔴 도는 곳: Scaffold·AppBar·SafeArea·Navigator·MaterialPageRoute 소유(셸 몫).
// 🔴 본문 위젯(ui_journal 등) import 없음 — ShellRouteBodies 레지스트리로만.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/labels.dart';
import 'common/shell_common.dart';
import 'handbook/handbook_contents.dart';
import 'incident/incident_banner.dart';
import 'routing/shell_router.dart';
import 'shell_providers.dart';

// ── Alerts provider ────────────────────────────────────────────────────────────

final StreamProvider<List<AlertItem>> _shellAlertsProvider =
    StreamProvider<List<AlertItem>>(
      (Ref ref) => ref.watch(shellAlertRepositoryProvider).watchInbox(),
    );

// ── Helpers ────────────────────────────────────────────────────────────────────

const List<String> _tabLabels = <String>[
  ShellLabels.tabHome,
  ShellLabels.tabJournal,
  ShellLabels.tabHoldings,
  ShellLabels.tabPlan,
  ShellLabels.tabMore,
];

const List<String> _sideLabels = <String>[
  ShellLabels.sideHome,
  ShellLabels.sideJournal,
  ShellLabels.sideHoldings,
  ShellLabels.sideReports,
  ShellLabels.sideHandbook,
];

// ── ShellRoot ──────────────────────────────────────────────────────────────────

/// 셸 루트 — 플랫폼에 따라 폰 또는 웹 레이아웃을 고른다.
class ShellRoot extends ConsumerWidget {
  const ShellRoot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<FeatureFlags> a = ref.watch(shellFlagsProvider);
    final FeatureFlags? f = a.valueOrNull;

    if (f != null) {
      return switch (ref.watch(shellPlatformProvider)) {
        ShellPlatform.androidOperator ||
        ShellPlatform.iosViewer => const _PhoneBack(
          child: _ShellNavigator(home: _TabBack(child: _PhoneHome())),
        ),
        ShellPlatform.web => const _WebFrame(
          child: _ShellNavigator(home: _WebBody()),
        ),
      };
    }
    if (a.hasError) {
      return ShellErrorView(
        key: const Key('s01-fail'),
        onRetry: () => ref.invalidate(shellFlagsProvider),
      );
    }
    return const ShellSkeleton(key: Key('s01-loading'));
  }
}

// ── Navigator ──────────────────────────────────────────────────────────────────

class _ShellNavigator extends ConsumerWidget {
  const _ShellNavigator({required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Navigator(
      key: ref.watch(shellNavigatorKeyProvider),
      onGenerateRoute: (RouteSettings s) =>
          MaterialPageRoute<void>(builder: (BuildContext c) => home),
    );
  }
}

// ── System back (phone) ────────────────────────────────────────────────────────

/// 시스템 뒤로(버튼 · 밀기)를 셸 내비게이터에 건넨다 — 왼쪽 위 화살표와 같은 차례로 걷는다.
///
/// 🔴 시스템 뒤로는 바깥(MaterialApp) 내비게이터에만 온다 — 이것이 없으면 셸에 쌓인 화면을 두고 앱이 내려간다.
class _PhoneBack extends ConsumerWidget {
  const _PhoneBack({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GlobalKey<NavigatorState> key = ref.watch(shellNavigatorKeyProvider);
    return NavigatorPopHandler<void>(
      onPopWithResult: (void _) => unawaited(key.currentState?.maybePop()),
      child: child,
    );
  }
}

/// 걷을 화면이 없을 때의 뒤로 — 다른 탭 = 홈 탭으로 · 홈 탭 = 앱을 내린다(안드로이드 몫).
class _TabBack extends ConsumerWidget {
  const _TabBack({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope<void>(
      canPop: ref.watch(shellTabIndexProvider) == 0,
      onPopInvokedWithResult: (bool didPop, void _) {
        if (!didPop) {
          ref.read(shellTabIndexProvider.notifier).state = 0;
        }
      },
      child: child,
    );
  }
}

// ── Phone home ─────────────────────────────────────────────────────────────────

class _PhoneHome extends ConsumerWidget {
  const _PhoneHome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int index = ref.watch(shellTabIndexProvider);
    final FeatureFlags? flags = ref.watch(shellFlagsProvider).valueOrNull;
    final AsyncValue<List<AlertItem>> alerts = ref.watch(_shellAlertsProvider);
    final bool p0 =
        alerts.valueOrNull?.any(
          (AlertItem a) => a.level == AlertLevel.p0 && a.ack?.acked != true,
        ) ??
        false;
    final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
    final ShellSlotBuilder? place = ref.watch(shellOpsSlotBuilderProvider);

    final ThemeData th = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        // 접두(모의투자 · 투자 안내)까지 길어도 탭 이름이 잘리지 않게 — 자리가 모자라면 글자를 줄인다.
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            shellTitle(flags, _tabLabels[index]),
            key: const Key('s01-title'),
            style: th.textTheme.headlineSmall?.copyWith(
              color: th.colorScheme.onSurface,
            ),
          ),
        ),
        actions: <Widget>[
          if (place != null)
            KeyedSubtree(
              key: const Key('s01-kill-slot'),
              child: place(OpsSlotIds.killSwitch),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const IncidentBannerSlot(),
          Expanded(
            child: IndexedStack(
              index: index,
              children: <Widget>[
                _homeOf(bodies),
                const _JournalTab(),
                const ShellRouteBody(link: AppRoutes.holdingsOverview),
                const _PlanTab(),
                // 🆕 v1.18(01 §27 · K-a · K-x) — 더보기 = M9 `S01` 설정 홈(보유 탭 꼴 · 상태 보존). 본문 등록 = 조립 앱 레지스트리
                //    (06 M4-12 · 미등록 = `s01-placeholder`) · 웹 = 탭 없음(04 §3-2).
                const KeyedSubtree(
                  key: Key('s01-more-slot'),
                  child: ShellRouteBody(link: AppRoutes.settingsHome),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: th.dividerColor)),
        ),
        position: DecorationPosition.foreground,
        child: NavigationBar(
          key: const Key('s01-tabs'),
          selectedIndex: index,
          onDestinationSelected: (int i) {
            ref.read(shellTabIndexProvider.notifier).state = i;
          },
          destinations: <Widget>[
            NavigationDestination(
              icon: _dot(
                th.colorScheme,
                p0: p0,
                unread: alerts.hasError,
                const Icon(Icons.home_outlined),
              ),
              selectedIcon: _dot(
                th.colorScheme,
                p0: p0,
                unread: alerts.hasError,
                const Icon(Icons.home_rounded),
              ),
              label: ShellLabels.tabHome,
            ),
            const NavigationDestination(
              icon: Icon(Icons.auto_stories_outlined),
              selectedIcon: Icon(Icons.auto_stories_rounded),
              label: ShellLabels.tabJournal,
            ),
            const NavigationDestination(
              icon: Icon(Icons.pie_chart_outline_rounded),
              selectedIcon: Icon(Icons.pie_chart_rounded),
              label: ShellLabels.tabHoldings,
            ),
            const NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_today_rounded),
              label: ShellLabels.tabPlan,
            ),
            const NavigationDestination(
              icon: Icon(Icons.menu_rounded),
              selectedIcon: Icon(Icons.menu_rounded),
              label: ShellLabels.tabMore,
            ),
          ],
        ),
      ),
    );
  }

  /// P0 가 남아 있으면 홈 아이콘에 빨간 점 — 고른 탭이든 아니든 같은 점.
  /// 🔴 못 읽었으면 «긴급 없음»과 같아 보이지 않게 «?»(R484) — 마지막으로 읽은 값에 긴급이 있으면 빨간 점 그대로.
  Widget _dot(
    ColorScheme cs,
    Icon icon, {
    required bool p0,
    required bool unread,
  }) {
    if (p0) return Badge(key: const Key('s01-p0-dot'), child: icon);
    if (!unread) return icon;
    return Semantics(
      label: ShellLabels.alertsUnread,
      excludeSemantics: true,
      child: Badge(
        key: const Key('s01-alerts-unread'),
        backgroundColor: cs.tertiary,
        textColor: cs.onTertiary,
        label: const Text(ShellLabels.unreadMark),
        child: icon,
      ),
    );
  }

  Widget _homeOf(ShellRouteBodies b) {
    final WidgetBuilder? h = b.home;
    if (h == null) {
      return const ShellPlaceholder(key: Key('s01-home-slot'));
    }
    return Builder(builder: h);
  }
}

// ── Journal tab ────────────────────────────────────────────────────────────────

class _JournalTab extends ConsumerStatefulWidget {
  const _JournalTab();

  @override
  ConsumerState<_JournalTab> createState() => _JournalTabState();
}

class _JournalTabState extends ConsumerState<_JournalTab> {
  int _segment = 0;

  @override
  Widget build(BuildContext context) {
    final FeatureFlags? flags = ref.watch(shellFlagsProvider).valueOrNull;
    final bool advisory = switch (flags?.operatingMode) {
      OperatingMode.advisory => true,
      OperatingMode.autoTrade => false,
      null => false,
    };

    if (!advisory) {
      return const ShellRouteBody(link: AppRoutes.journalTimeline);
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SegmentedButton<int>(
            key: const Key('s01-segment'),
            segments: const <ButtonSegment<int>>[
              ButtonSegment<int>(
                value: 0,
                label: Text(ShellLabels.segmentAdvice),
              ),
              ButtonSegment<int>(
                value: 1,
                label: Text(ShellLabels.segmentRecord),
              ),
            ],
            selected: <int>{_segment},
            onSelectionChanged: (Set<int> s) {
              setState(() {
                _segment = s.first;
              });
            },
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _segment,
            children: const <Widget>[
              ShellRouteBody(link: AppRoutes.adviceInbox),
              ShellRouteBody(link: AppRoutes.journalTimeline),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Plan tab ───────────────────────────────────────────────────────────────────

const List<(String, String, IconData)> _planItems =
    <(String, String, IconData)>[
      (
        AppRoutes.rebalancePreview,
        ShellLabels.planNextRebalance,
        Icons.autorenew_rounded,
      ),
      (AppRoutes.planDeposit, ShellLabels.planDeposit, Icons.savings_outlined),
      (
        AppRoutes.reportArchive,
        ShellLabels.planMonthlyReport,
        Icons.insert_chart_outlined_rounded,
      ),
      (
        AppRoutes.rebalanceHistory,
        ShellLabels.planRebalanceHistory,
        Icons.history_rounded,
      ),
    ];

/// 계획 탭 — M7 로 들어가는 고정 항목(04 §3-1). 본문을 품지 않는다 — 누르면 새 화면.
class _PlanTab extends ConsumerWidget {
  const _PlanTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
    final ShellPlatform platform = ref.watch(shellPlatformProvider);
    final OperatingMode? mode = ref
        .watch(shellFlagsProvider)
        .valueOrNull
        ?.operatingMode;
    final List<(String, String, IconData)> items = _planItems
        .where(
          ((String, String, IconData) e) =>
              bodies.byPattern.containsKey(e.$1) &&
              shellGuardFor(e.$1, platform, mode) == ShellGuard.open,
        )
        .toList();
    if (items.isEmpty) {
      return const ShellPlaceholder(key: Key('s01-plan-slot'));
    }
    return ListView(
      key: const Key('s01-plan-slot'),
      padding: const EdgeInsets.only(top: 4, bottom: 28),
      children: <Widget>[
        for (final (String link, String label, IconData icon) in items)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              key: ValueKey<String>('s01-plan-$link'),
              minTileHeight: 82,
              horizontalTitleGap: 14,
              leading: ShellIconTile(icon: icon),
              title: Text(
                label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                ref.read(shellLinkOpenerProvider).open(link);
              },
            ),
          ),
      ],
    );
  }
}

// ── Web frame (S-02) ───────────────────────────────────────────────────────────

class _WebFrame extends ConsumerWidget {
  const _WebFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int index = ref.watch(shellTabIndexProvider);
    final FeatureFlags? flags = ref.watch(shellFlagsProvider).valueOrNull;
    final List<String> modes = flags == null
        ? const <String>[]
        : shellModeLabels(flags);
    final ShellSlotBuilder? place = ref.watch(shellOpsSlotBuilderProvider);

    return Material(
      child: Row(
        children: <Widget>[
          SizedBox(
            key: const Key('s02-sidebar'),
            width: 240,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Chip(
                    key: const Key('s02-view-only'),
                    label: const Text(ShellLabels.viewOnly),
                  ),
                ),
                if (modes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Wrap(
                      key: const Key('s02-mode-chips'),
                      spacing: 8,
                      children: <Widget>[
                        for (final String m in modes) Chip(label: Text(m)),
                      ],
                    ),
                  ),
                for (final (int i, String label) in _sideLabels.indexed)
                  ListTile(
                    key: ValueKey<String>('s02-item-$i'),
                    selected: i == index,
                    title: Text(label),
                    onTap: () {
                      ref
                          .read(shellNavigatorKeyProvider)
                          .currentState
                          ?.popUntil((Route<dynamic> r) => r.isFirst);
                      ref.read(shellTabIndexProvider.notifier).state = i;
                    },
                  ),
                const Spacer(),
                SizedBox(
                  key: const Key('s02-kill-slot'),
                  height: 56,
                  child: place?.call(OpsSlotIds.killSwitch),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

// ── Web body ───────────────────────────────────────────────────────────────────

class _WebBody extends ConsumerWidget {
  const _WebBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int index = ref.watch(shellTabIndexProvider);
    final FeatureFlags? flags = ref.watch(shellFlagsProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          shellTitle(flags, _sideLabels[index]),
          key: const Key('s01-title'),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const IncidentBannerSlot(),
          Expanded(
            child: IndexedStack(
              index: index,
              children: <Widget>[
                _homeOf(ref.watch(shellRouteBodiesProvider)),
                const ShellRouteBody(link: AppRoutes.journalTimeline),
                const ShellRouteBody(link: AppRoutes.holdingsOverview),
                const ShellRouteBody(link: AppRoutes.reportArchive),
                const KeyedSubtree(
                  key: Key('s02-handbook-slot'),
                  child: HandbookContents(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _homeOf(ShellRouteBodies b) {
    final WidgetBuilder? h = b.home;
    if (h == null) {
      return const ShellPlaceholder(key: Key('s01-home-slot'));
    }
    return Builder(builder: h);
  }
}

// ── ShellBandOverlay ───────────────────────────────────────────────────────────

/// MaterialApp.builder 용 — 화면 바깥에 모의투자·안내 띠를 쌓는다.
///
/// 🔴 높이 예약 0(01 §9-4) · 띠 1개 · 칩 ≤ 2.
class ShellBandOverlay extends ConsumerWidget {
  const ShellBandOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FeatureFlags? flags = ref.watch(shellFlagsProvider).valueOrNull;
    if (flags == null) {
      return child;
    }
    final List<String> labels = shellModeLabels(flags);
    if (labels.isEmpty) {
      return child;
    }
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color tone = flags.runMode.isSim
        ? cs.tertiaryContainer
        : cs.primaryContainer;
    final Color ink = flags.runMode.isSim ? cs.tertiary : cs.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 🔴 R395 — 띠가 시계 · 배터리 자리를 덮으므로 그 글자색도 띠가 정한다. 없으면 창만 닫혔다 다시 열릴 때(엔진은 FGS 가
        //    살려 둔다) 새 창에 아무도 색을 보내지 않아, 옅은 띠 위에 흰 글자가 남는다(에뮬레이터 실측 2026-12-24).
        AnnotatedRegion<SystemUiOverlayStyle>(
          // style-ok: 시계 · 배터리 글자색은 시스템 창이 색 역할을 모른다(R395)
          value: cs.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: Material(
            key: const Key('s01-band'),
            color: tone,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 7,
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    for (final (int i, String l) in labels.indexed)
                      ShellPill(
                        key: ValueKey<String>('s01-band-chip-$i'),
                        text: l,
                        background: ink,
                        foreground: tone,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}
