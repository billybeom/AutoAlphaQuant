// test/golden/m9s01_display_golden_test.dart — M9 S01 화면 모드 카드(1 name x light/dark = 2 PNG).
//
// --update-goldens targets this file only:
//   flutter test --update-goldens test/golden/m9s01_display_golden_test.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_settings/ui_settings.dart';

import '../settings_fakes.dart';
import 'golden_support.dart';

void main() {
  final SettingsHomeVm vm = singleFixture(
    FixturePaths.m9SettingsHome,
    SettingsHomeVm.fromJson,
  );

  for (final Brightness b in Brightness.values) {
    testWidgets('m9s01_display ${brightnessSuffix(b)}', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<ThemeMode> now = ValueNotifier<ThemeMode>(
        b == Brightness.light ? ThemeMode.system : ThemeMode.dark,
      );
      await pumpForGolden(
        tester,
        const SettingsHome(),
        brightness: b,
        logicalSize: kGoldenPhoneSize,
        wrapApp: (Widget app) => ProviderScope(
          overrides: <Override>[
            ...settingsHomeOverrides(
              repo: FakeSettingsRepository(home: (int call) => one(vm)),
              opener: RecordingLinkOpener(),
              clock: FixedClock(kGoldenNowUtc),
            ),
            settingsDisplayModeProvider.overrideWithValue(
              SettingsDisplayMode(
                now: now,
                choose: (ThemeMode m) async => true,
                light: ThemeData.light(),
                dark: ThemeData.dark(),
              ),
            ),
          ],
          child: app,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.byKey(const Key('m9s01-display'))).dy,
        lessThan(kGoldenPhoneSize.height),
      );
      await expectGolden('m9s01_display', b);
    });
  }
}
