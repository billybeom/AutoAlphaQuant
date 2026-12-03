// test/golden/plan_tab_golden_test.dart - R16g S-01 plan tab golden
// (1 name x light/dark = 2 PNG). ASCII only.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import '../shell_fakes.dart';
import 'golden_support.dart';

void main() {
  for (final Brightness b in Brightness.values) {
    testWidgets('s01_plan ${brightnessSuffix(b)}', (WidgetTester tester) async {
      await pumpForGolden(
        tester,
        const ShellBandOverlay(child: ShellRoot()),
        brightness: b,
        wrapApp: (Widget app) => ProviderScope(
          overrides: shellOverrides(
            platform: ShellPlatform.androidOperator,
            config: flagsOf(kFlagsLiveAuto),
            alerts: alertsOf(const <AlertItem>[]),
            bodies: dummyBodies(AppRoutes.all, <String>[]),
          ),
          child: app,
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('s01-tabs')),
          matching: find.text(ShellLabels.tabPlan),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.byType(ListTile).last).dy,
        lessThan(kGoldenPhoneSize.height),
      );
      expect(tester.getTopLeft(find.byType(AppBar)).dy, 0.0);
      await expectGolden('s01_plan', b);
    });
  }
}
