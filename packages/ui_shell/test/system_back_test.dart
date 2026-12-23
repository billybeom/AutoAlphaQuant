// test/system_back_test.dart - R395 system back on the phone shell (Android
// back button and back swipe): it walks the same pages as the app bar arrow,
// and only the home tab with nothing on top lets Android leave the app.
// ASCII only.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'shell_fakes.dart';

const String kFirst = AppRoutes.opsRunbooks;
const String kSecond = AppRoutes.reportArchive;

/// Calls to the Android side: `SystemNavigator.pop` = leave the app,
/// `SystemNavigator.setFrameworkHandlesBack` = who gets the next back.
List<MethodCall> recordPlatform(WidgetTester tester) {
  final List<MethodCall> calls = <MethodCall>[];
  final TestDefaultBinaryMessenger m = tester.binding.defaultBinaryMessenger;
  m.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
    calls.add(c);
    return null;
  });
  addTearDown(() => m.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}

int leaves(List<MethodCall> calls) =>
    calls.where((MethodCall c) => c.method == 'SystemNavigator.pop').length;

/// The last answer given to Android 13+ ("does the app take the next back?").
Object? appTakesBack(List<MethodCall> calls) => calls
    .lastWhere(
      (MethodCall c) => c.method == 'SystemNavigator.setFrameworkHandlesBack',
      orElse: () => const MethodCall('none', false),
    )
    .arguments;

Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> arrowBack(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

int tabOf(WidgetTester tester) => tester
    .widget<NavigationBar>(find.byKey(const Key('s01-tabs')))
    .selectedIndex;

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('s01-tabs')),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> pumpPhone(WidgetTester tester) => pumpShell(
  tester,
  overrides: shellOverrides(
    platform: ShellPlatform.androidOperator,
    config: flagsOf(kFlagsSimAuto),
    alerts: alertsOf(const <AlertItem>[]),
    bodies: dummyBodies(AppRoutes.all, <String>[]),
  ),
);

const List<String> kTabs = <String>[
  ShellLabels.tabHome,
  ShellLabels.tabJournal,
  ShellLabels.tabHoldings,
  ShellLabels.tabPlan,
  ShellLabels.tabMore,
];

void main() {
  // -- SB-01: system back = the arrow, one page at a time, back to the tab --
  for (final ({String name, Future<void> Function(WidgetTester) back}) way
      in <({String name, Future<void> Function(WidgetTester) back})>[
        (name: 'arrow', back: arrowBack),
        (name: 'system', back: systemBack),
      ]) {
    for (final (int i, String tab) in kTabs.indexed) {
      testWidgets('SB-01 ${way.name} back walks pages, tab $i', (
        WidgetTester tester,
      ) async {
        final List<MethodCall> calls = recordPlatform(tester);
        await pumpPhone(tester);
        await tapTab(tester, tab);
        await openLink(tester, kFirst);
        await openLink(tester, kSecond);
        expect(dummyOf(kSecond), findsOneWidget); // pre

        await way.back(tester);
        expect(dummyOf(kSecond), findsNothing);
        expect(dummyOf(kFirst), findsOneWidget);

        await way.back(tester);
        expect(find.byType(ShellLinkPage), findsNothing);
        expect(tabOf(tester), i);
        expect(leaves(calls), 0);
      });
    }
  }

  // -- SB-02: a tab with nothing on top goes to the home tab first --
  for (final (int i, String tab) in kTabs.indexed.skip(1)) {
    testWidgets('SB-02 tab $i goes home before leaving', (
      WidgetTester tester,
    ) async {
      final List<MethodCall> calls = recordPlatform(tester);
      await pumpPhone(tester);
      await tapTab(tester, tab);
      expect(tabOf(tester), i); // pre

      await systemBack(tester);
      expect(tabOf(tester), 0);
      expect(leaves(calls), 0);

      await systemBack(tester);
      expect(leaves(calls), 1);
    });
  }

  // -- SB-03: Android 13+ asks beforehand who takes the next back --
  testWidgets('SB-03 tells Android when the app takes back', (
    WidgetTester tester,
  ) async {
    final List<MethodCall> calls = recordPlatform(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpPhone(tester);
    await tester.pumpAndSettle();
    expect(appTakesBack(calls), isFalse);

    await openLink(tester, kFirst);
    expect(appTakesBack(calls), isTrue);
    await systemBack(tester);
    expect(appTakesBack(calls), isFalse);

    await tapTab(tester, ShellLabels.tabMore);
    expect(appTakesBack(calls), isTrue);
    await openLink(tester, kFirst);
    await systemBack(tester);
    expect(tabOf(tester), 4);
    expect(appTakesBack(calls), isTrue);
    await tapTab(tester, ShellLabels.tabHome);
    expect(appTakesBack(calls), isFalse);
  });

  // -- SB-04: a sheet closes before the page under it --
  testWidgets('SB-04 a sheet closes first', (WidgetTester tester) async {
    final List<MethodCall> calls = recordPlatform(tester);
    await pumpPhone(tester);
    await openLink(tester, kFirst);
    showModalBottomSheet<void>(
      context: tester.element(dummyOf(kFirst)),
      builder: (BuildContext _) =>
          const SizedBox(key: Key('sheet'), height: 100),
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sheet')), findsOneWidget); // pre

    await systemBack(tester);
    expect(find.byKey(const Key('sheet')), findsNothing);
    expect(dummyOf(kFirst), findsOneWidget);

    await systemBack(tester);
    expect(find.byType(ShellLinkPage), findsNothing);
    expect(leaves(calls), 0);
  });
}
