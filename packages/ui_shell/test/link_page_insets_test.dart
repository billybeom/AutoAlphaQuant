// test/link_page_insets_test.dart - LI-01 ~ LI-02
//
// Link pages (no bottom tab bar) must keep their body out of the Android
// system navigation bar (edge-to-edge, Android 15+). Tabs keep NavigationBar.
// ASCII only.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'shell_fakes.dart';

const double kScreenH = 844;
const double kNavBarH = 48;

Future<void> pumpWithNavBar(WidgetTester tester) async {
  tester.view.padding = const FakeViewPadding(top: 24, bottom: kNavBarH);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: kNavBarH);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
  await pumpShell(
    tester,
    overrides: shellOverrides(
      platform: ShellPlatform.androidOperator,
      config: flagsOf(kFlagsLiveAuto),
      alerts: alertsOf(const <AlertItem>[]),
      bodies: dummyBodies(AppRoutes.all, <String>[]),
    ),
  );
}

void main() {
  // -- LI-01: onboarding start (and every link page) ends above the bar --
  for (final String pattern in <String>[
    AppRoutes.onboardingStart,
    AppRoutes.settingsHome,
  ]) {
    testWidgets('LI-01 link page body clears the nav bar: $pattern', (
      WidgetTester tester,
    ) async {
      await pumpWithNavBar(tester);
      await openLink(tester, dummyLink(pattern));

      expect(find.byType(ShellLinkPage), findsOneWidget);
      final Finder body = find.byKey(ValueKey<String>('dummy $pattern')).last;
      expect(tester.getRect(body).bottom, kScreenH - kNavBarH);

      // No double padding: the body sees the bar as already consumed.
      expect(MediaQuery.paddingOf(tester.element(body)).bottom, 0);
    });
  }

  // -- LI-02: tab home is unchanged (NavigationBar owns the inset) --
  testWidgets('LI-02 tab home keeps NavigationBar at the bottom', (
    WidgetTester tester,
  ) async {
    await pumpWithNavBar(tester);
    final Rect tabs = tester.getRect(find.byKey(const Key('s01-tabs')));
    expect(tabs.bottom, kScreenH);
    expect(find.byKey(const Key('s01-link-safe')), findsNothing);
  });
}
