// test/plan_tab_test.dart - R16g S-01 plan tab (four fixed entries, the tab
// keeps no M7 body, every entry opens a new page). ASCII only.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'shell_fakes.dart';

typedef PlanRow = ({String name, String link, String label});

const List<PlanRow> kPlanRows = <PlanRow>[
  (
    name: 'next_rebalance',
    link: AppRoutes.rebalancePreview,
    label: ShellLabels.planNextRebalance,
  ),
  (
    name: 'deposit',
    link: AppRoutes.planDeposit,
    label: ShellLabels.planDeposit,
  ),
  (
    name: 'monthly_report',
    link: AppRoutes.reportArchive,
    label: ShellLabels.planMonthlyReport,
  ),
  (
    name: 'rebalance_history',
    link: AppRoutes.rebalanceHistory,
    label: ShellLabels.planRebalanceHistory,
  ),
];

const List<String> kTabBodies = <String>[
  AppRoutes.journalTimeline,
  AppRoutes.holdingsOverview,
  AppRoutes.settingsHome,
];

Finder planSlot() => find.byKey(const Key('s01-plan-slot'));

Finder planRow(String link) => find.byKey(ValueKey<String>('s01-plan-$link'));

Finder inSlot(Type type) =>
    find.descendant(of: planSlot(), matching: find.byType(type));

Future<void> tapPlan(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('s01-tabs')),
      matching: find.text(ShellLabels.tabPlan),
    ),
  );
  await tester.pump();
}

Future<void> pumpPlan(
  WidgetTester tester, {
  required List<String> log,
  ShellPlatform platform = ShellPlatform.androidOperator,
  FeatureFlags flags = kFlagsLiveAuto,
  List<String> patterns = AppRoutes.all,
  Size size = const Size(390, 844),
}) => pumpShell(
  tester,
  overrides: shellOverrides(
    platform: platform,
    config: flagsOf(flags),
    alerts: alertsOf(const <AlertItem>[]),
    bodies: dummyBodies(patterns, log),
  ),
  size: size,
);

void main() {
  // -- PL-01: four rows in order, label only, no placeholder --
  for (final c in <({String name, FeatureFlags flags})>[
    (name: 'live_auto', flags: kFlagsLiveAuto),
    (name: 'sim_auto', flags: kFlagsSimAuto),
    (name: 'sim_advisory', flags: kFlagsSimAdvisory),
  ]) {
    testWidgets('PL-01 rows in order ${c.name}', (WidgetTester tester) async {
      await pumpPlan(tester, log: <String>[], flags: c.flags);
      await tapPlan(tester);
      expect(
        shownTexts(tester, planSlot()),
        kPlanRows.map((PlanRow r) => r.label).toList(),
      );
      expect(
        tester
            .widgetList<ListTile>(inSlot(ListTile))
            .map((ListTile t) => t.key)
            .toList(),
        kPlanRows
            .map((PlanRow r) => ValueKey<String>('s01-plan-${r.link}'))
            .toList(),
      );
      expect(inSlot(Scrollable), findsOneWidget);
      // 줄마다 아이콘 칸 + 화살표 하나씩(모양만 — 글자 · 배지 · 숫자는 그대로 0).
      expect(inSlot(Icon), findsNWidgets(kPlanRows.length * 2));
      expect(inSlot(Badge), findsNothing);
      expect(find.byKey(const Key('s01-placeholder')), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- PL-02: tap opens a new page, back = the plan tab, then a new State --
  for (final c in kPlanRows) {
    testWidgets('PL-02 tap opens a new page ${c.name}', (
      WidgetTester tester,
    ) async {
      final List<String> log = <String>[];
      await pumpPlan(tester, log: log);
      await tapPlan(tester);
      expect(log, kTabBodies); // pre
      await tester.tap(planRow(c.link));
      await tester.pumpAndSettle();
      expect(find.byType(ShellLinkPage), findsOneWidget);
      expect(dummyOf(c.link), findsOneWidget);
      expect(log, <String>[...kTabBodies, c.link]);
      await openLink(tester, AppNavActions.back);
      expect(dummyOf(c.link), findsNothing);
      expect(
        tester
            .widget<NavigationBar>(find.byKey(const Key('s01-tabs')))
            .selectedIndex,
        3,
      );
      await tester.tap(planRow(c.link));
      await tester.pumpAndSettle();
      expect(log, <String>[...kTabBodies, c.link, c.link]);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- PL-03: an entry whose body is not registered is absent --
  for (final c in kPlanRows) {
    testWidgets('PL-03 unregistered entry is absent ${c.name}', (
      WidgetTester tester,
    ) async {
      await pumpPlan(
        tester,
        log: <String>[],
        patterns: AppRoutes.all.where((String p) => p != c.link).toList(),
      );
      await tapPlan(tester);
      expect(planRow(c.link), findsNothing);
      expect(
        shownTexts(tester, planSlot()),
        kPlanRows
            .where((PlanRow r) => r.link != c.link)
            .map((PlanRow r) => r.label)
            .toList(),
      );
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- PL-04: no entry at all = the same placeholder as before --
  testWidgets('PL-04 no entry keeps the placeholder', (
    WidgetTester tester,
  ) async {
    await pumpPlan(tester, log: <String>[], patterns: const <String>[]);
    await tapPlan(tester);
    expect(planSlot(), findsOneWidget);
    expect(shownTexts(tester, planSlot()), isEmpty);
    expect(inSlot(ListTile), findsNothing);
    expect(inSlot(Scrollable), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- PL-05: iOS viewer = the phone-only entry is absent, not disabled --
  testWidgets('PL-05 ios viewer has no deposit entry', (
    WidgetTester tester,
  ) async {
    await pumpPlan(tester, log: <String>[], platform: ShellPlatform.iosViewer);
    await tapPlan(tester);
    expect(shownTexts(tester, planSlot()), <String?>[
      ShellLabels.planNextRebalance,
      ShellLabels.planMonthlyReport,
      ShellLabels.planRebalanceHistory,
    ]);
    expect(planRow(AppRoutes.planDeposit), findsNothing);
    expect(find.byKey(const Key('s01-guard')), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- PL-06: the entries open these four bodies and nothing else --
  testWidgets('PL-06 no performance entry', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await pumpPlan(tester, log: log);
    await tapPlan(tester);
    for (final PlanRow r in kPlanRows) {
      await tester.tap(planRow(r.link));
      await tester.pumpAndSettle();
      await openLink(tester, AppNavActions.back);
    }
    expect(log, <String>[
      ...kTabBodies,
      ...kPlanRows.map((PlanRow r) => r.link),
    ]);
    expect(
      AppRoutes.all
          .where((String p) => planRow(p).evaluate().isNotEmpty)
          .toSet(),
      kPlanRows.map((PlanRow r) => r.link).toSet(),
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- PL-07: no M7 body is built at start or when the tab opens --
  testWidgets('PL-07 nothing built before a tap', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await pumpPlan(tester, log: log);
    expect(log, kTabBodies);
    await tapPlan(tester);
    expect(log, kTabBodies);
    expect(planRow(AppRoutes.reportArchive), findsOneWidget);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- PL-08: large text on a short screen scrolls, no overflow --
  testWidgets('PL-08 large text on a short screen', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpPlan(tester, log: <String>[], size: const Size(390, 320));
    await tapPlan(tester);
    expect(tester.takeException(), isNull);
    await tester.drag(planSlot(), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(planRow(AppRoutes.rebalanceHistory)).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const Key('s01-tabs'))).dy,
      ),
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- PL-09: web has no plan list --
  testWidgets('PL-09 web has no plan list', (WidgetTester tester) async {
    await pumpPlan(
      tester,
      log: <String>[],
      platform: ShellPlatform.web,
      size: const Size(1280, 800),
    );
    expect(find.byKey(const Key('s02-sidebar')), findsOneWidget);
    expect(planSlot(), findsNothing);
    expect(
      kPlanRows.where((PlanRow r) => find.text(r.label).evaluate().isNotEmpty),
      isEmpty,
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });
}
