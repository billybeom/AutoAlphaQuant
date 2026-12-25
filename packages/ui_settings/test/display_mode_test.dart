// test/display_mode_test.dart — 설정 홈의 «화면 모드» 카드.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_settings/ui_settings.dart';

import 'golden/golden_support.dart';
import 'settings_fakes.dart';

final SettingsHomeVm _home = singleFixture(
  FixturePaths.m9SettingsHome,
  SettingsHomeVm.fromJson,
);

class _Port {
  final ValueNotifier<ThemeMode> now = ValueNotifier<ThemeMode>(
    ThemeMode.system,
  );
  final List<ThemeMode> chosen = <ThemeMode>[];
  final List<Completer<bool>> saves = <Completer<bool>>[];

  SettingsDisplayMode get port => SettingsDisplayMode(
    now: now,
    choose: (ThemeMode m) {
      chosen.add(m);
      now.value = m;
      saves.add(Completer<bool>());
      return saves.last.future;
    },
    light: ThemeData(brightness: Brightness.light),
    dark: ThemeData(brightness: Brightness.dark),
  );
}

Finder _tile(ThemeMode m) => find.byKey(Key('m9s01-display-${m.name}'));

void main() {
  Future<void> pump(
    WidgetTester tester, {
    SettingsDisplayMode? port,
    SettingsHomeVm? vm,
  }) => pumpSettingsHome(
    tester,
    overrides: <Override>[
      ...settingsHomeOverrides(
        repo: FakeSettingsRepository(
          home: (int _) => Stream<SettingsHomeVm>.value(vm ?? _home),
        ),
        opener: RecordingLinkOpener(),
        clock: FixedClock(kGoldenNowUtc),
      ),
      settingsDisplayModeProvider.overrideWithValue(port),
    ],
  );

  testWidgets('창구 없음(뷰어) = 카드 없음', (WidgetTester tester) async {
    await pump(tester);
    expect(find.byKey(const Key('m9s01-display')), findsNothing);
    expect(find.byKey(const Key('m9s01-asof')), findsOneWidget);
  });

  testWidgets('«일반» 묶음 아래 한 장 · 이름 셋', (WidgetTester tester) async {
    await pump(tester, port: _Port().port);
    final double card = tester
        .getTopLeft(find.byKey(const Key('m9s01-display')))
        .dy;
    expect(
      card,
      greaterThan(
        tester.getTopLeft(find.byKey(const Key('m9s01-card-0-0'))).dy,
      ),
    );
    expect(
      card,
      lessThan(tester.getTopLeft(find.byKey(const Key('m9s01-group-1'))).dy),
    );
    expect(shownTexts(tester, find.byKey(const Key('m9s01-display'))), <String>[
      SettingsLabels.displayMode,
      for (final ThemeMode m in ThemeMode.values)
        SettingsLabels.displayModeName(m),
    ]);
  });

  testWidgets('«일반» 묶음이 없어도 카드는 선다', (WidgetTester tester) async {
    await pump(
      tester,
      port: _Port().port,
      vm: _home.copyWith(
        groups: _home.groups
            .where((SettingsGroup g) => g.tier != SettingTier.general)
            .toList(),
      ),
    );
    expect(find.byKey(const Key('m9s01-display')), findsOneWidget);
  });

  testWidgets('고르면 바로 그 모드 · 읽어 주기에 «골라짐» 하나', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final _Port p = _Port();
    await pump(tester, port: p.port);
    await tester.tap(_tile(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(p.chosen, <ThemeMode>[ThemeMode.dark]);
    for (final ThemeMode m in ThemeMode.values) {
      expect(
        tester.getSemantics(_tile(m)),
        isSemantics(
          label: SettingsLabels.displayModeName(m),
          isButton: true,
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: m == ThemeMode.dark,
          isInMutuallyExclusiveGroup: true,
        ),
      );
    }
    handle.dispose();
  });

  testWidgets('저장 못 함 = 한 줄 · 다시 골라 저장되면 걷힌다 · 늦게 끝난 앞 저장은 무시', (
    WidgetTester tester,
  ) async {
    final _Port p = _Port();
    final Finder line = find.byKey(const Key('m9s01-display-unsaved'));
    await pump(tester, port: p.port);

    await tester.tap(_tile(ThemeMode.dark));
    p.saves[0].complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(line).data, SettingsLabels.displayModeUnsaved);

    await tester.tap(_tile(ThemeMode.light));
    p.saves[1].complete(true);
    await tester.pumpAndSettle();
    expect(line, findsNothing);

    await tester.tap(_tile(ThemeMode.dark));
    await tester.tap(_tile(ThemeMode.system));
    p.saves[3].complete(true);
    p.saves[2].complete(false);
    await tester.pumpAndSettle();
    expect(line, findsNothing);
  });

  testWidgets('좁은 화면 · 글자 2배에서도 넘치지 않는다', (WidgetTester tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, port: _Port().port);
    tester.view.physicalSize = const Size(320, 2400);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_tile(ThemeMode.system), findsOneWidget);
  });
}
