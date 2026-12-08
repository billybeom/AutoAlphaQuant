// test/reread_view_test.dart - R12e S7-1, S7-3 and S7-3b read again when the
// screen is opened again (no kept value from the last visit). ASCII only.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_analytics/ui_analytics.dart';

import 'golden/golden_support.dart';

class RereadPerformanceRepository extends UnimplementedPerformanceRepository {
  RereadPerformanceRepository({
    required this.reports,
    required this.drawdowns,
    required this.contributions,
  });

  final List<MonthlyReport> reports;
  final List<DrawdownContextVm> drawdowns;
  final List<ContributionVm> contributions;
  final List<String> asked = <String>[];

  @override
  Future<MonthlyReport> monthlyReport(String yyyyMm) async {
    asked.add('monthly $yyyyMm');
    return reports[asked.length - 1];
  }

  @override
  Future<DrawdownContextVm> drawdownContext({DateRange? range}) async {
    asked.add('drawdown ${range == kMonth}');
    return drawdowns[asked.length - 1];
  }

  @override
  Future<ContributionVm> contribution({required DateRange range}) async {
    asked.add('contribution ${range == kMonth}');
    return contributions[asked.length - 1];
  }
}

class RereadSafetyRepository implements SafetyRepository {
  RereadSafetyRepository(this.state);

  final SafetyState state;

  @override
  Stream<SafetyState> watchState() => Stream<SafetyState>.value(state);
}

const DateRange kMonth = DateRange(
  from: TradeDate('2026-08-01'),
  to: TradeDate('2026-08-31'),
);

void main() {
  final MonthlyReport plain = singleFixture(
    FixturePaths.m7M7Monthly202608,
    MonthlyReport.fromJson,
  );
  final MonthlyReport masked = singleFixture(
    FixturePaths.m7M7MonthlyMaskedIntegrity,
    MonthlyReport.fromJson,
  );
  final DrawdownContextVm shallow = singleFixture(
    FixturePaths.m7M7DdContextNormal,
    DrawdownContextVm.fromJson,
  );
  final DrawdownContextVm deep = singleFixture(
    FixturePaths.m7M7DdContextDeep,
    DrawdownContextVm.fromJson,
  );
  final ContributionVm whole = singleFixture(
    FixturePaths.m7M7Contrib3sleeve,
    ContributionVm.fromJson,
  );
  final ContributionVm partial = singleFixture(
    FixturePaths.m7M7ContribPartial,
    ContributionVm.fromJson,
  );
  final SafetyState calm = SafetyState.fromJson(
    fixtureEnvelope(FixturePaths.safetyStates).rows[0],
  );

  Future<void> enter(
    WidgetTester tester,
    GlobalKey<NavigatorState> nav,
    Widget screen,
  ) async {
    nav.currentState?.push<void>(
      MaterialPageRoute<void>(builder: (_) => Scaffold(body: screen)),
    );
    await tester.pumpAndSettle();
  }

  // -- RR-01: leave and open again = a second read, only the second value --
  for (final c
      in <
        ({
          String name,
          Widget screen,
          String was,
          String now,
          int times,
          String ask,
        })
      >[
        (
          name: 's71_integrity_mask',
          screen: MonthlyReportScreen(yyyyMm: plain.yyyyMm),
          was: plain.items.first.valueText,
          now: masked.items.first.valueText,
          times: masked.items
              .where((e) => e.valueText == masked.items.first.valueText)
              .length,
          ask: 'monthly ${plain.yyyyMm}',
        ),
        (
          name: 's73_deep',
          screen: const DrawdownContextScreen(range: kMonth),
          was: shallow.currentDdText,
          now: deep.currentDdText,
          times: 1,
          ask: 'drawdown true',
        ),
        (
          name: 's73b_partial',
          screen: const ContributionScreen(range: kMonth),
          was: whole.rows.last.contributionText,
          now: partial.rows.last.contributionText,
          times: 1,
          ask: 'contribution true',
        ),
      ]) {
    testWidgets('RR-01 reads again ${c.name}', (WidgetTester tester) async {
      expect(c.was, isNot(c.now)); // pre
      tester.view.physicalSize = const Size(390, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final RereadPerformanceRepository perf = RereadPerformanceRepository(
        reports: <MonthlyReport>[plain, masked],
        drawdowns: <DrawdownContextVm>[shallow, deep],
        contributions: <ContributionVm>[whole, partial],
      );
      final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            analyticsClockProvider.overrideWithValue(FixedClock(kGoldenNowUtc)),
            analyticsLinkOpenerProvider.overrideWithValue(
              RecordingLinkOpener(),
            ),
            performanceRepositoryProvider.overrideWithValue(perf),
            safetyRepositoryProvider.overrideWithValue(
              RereadSafetyRepository(calm),
            ),
          ],
          child: MaterialApp(
            navigatorKey: nav,
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      );
      await enter(tester, nav, c.screen);
      expect(perf.asked, <String>[c.ask]);
      expect(find.text(c.was), findsOneWidget);
      expect(find.text(c.now), findsNothing);
      nav.currentState?.pop();
      await tester.pumpAndSettle();
      expect(find.text(c.was), findsNothing);
      await enter(tester, nav, c.screen);
      expect(perf.asked, <String>[c.ask, c.ask]);
      expect(find.text(c.was), findsNothing);
      expect(find.text(c.now), findsNWidgets(c.times));
      expect(find.text(AnalyticsLabels.retryButton), findsNothing);
    });
  }
}
