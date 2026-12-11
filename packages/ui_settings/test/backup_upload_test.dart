// test/backup_upload_test.dart
//
// M9 S09 - BackupRestore with the v1.50 upload fixtures (R353, 368 / 381).
// The engine (core backupVmOf / backupNowResultOf) now emits these; the widget
// must render them as-is: uploaded (OK) / upload failed (WATCH) / upload off
// (INFO) screens, and the seven upload action results (uploaded, failed,
// deferred, off, too large, secret blocked, remote conflict).
//
// ASCII only, no Korean literals, texts come from the fixtures.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_settings/ui_settings.dart';

import 'golden/golden_support.dart';
import 'settings_fakes.dart';

(IconData, Color) wantLevel(ColorScheme cs, UiLevel l) => switch (l) {
  UiLevel.ok => (Icons.check_circle_outline, cs.primary),
  UiLevel.info => (Icons.info_outline, cs.onSurfaceVariant),
  UiLevel.watch => (Icons.visibility_outlined, cs.tertiary),
  UiLevel.act => (Icons.error_outline, cs.secondary),
  UiLevel.blocked => (Icons.block, cs.error),
};

ColorScheme colorsOf(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(BackupRestore))).colorScheme;

void main() {
  final BackupVm uploaded = singleFixture(
    FixturePaths.m9BackupUploaded,
    BackupVm.fromJson,
  );
  final BackupVm failed = singleFixture(
    FixturePaths.m9BackupUploadFailed,
    BackupVm.fromJson,
  );
  final BackupVm off = singleFixture(
    FixturePaths.m9BackupUploadOff,
    BackupVm.fromJson,
  );
  final List<ActionResult> results = listFixture(
    FixturePaths.m9BackupUploadActionResults,
    ActionResult.fromJson,
  ).rows;

  test('M9S09U-00 fixture shape (pre)', () {
    expect(uploaded.level, UiLevel.ok);
    expect(failed.level, UiLevel.watch);
    expect(off.level, UiLevel.info);
    expect(results, hasLength(7));
    expect(results.map((ActionResult r) => r.id).toSet(), <SettingsActionId>{
      SettingsActionId.backupRunNow,
    });
  });

  // -- M9S09U-01: screen variants (uploaded / failed / off) ------------------

  for (final c in <({String name, BackupVm v})>[
    (name: 'uploaded', v: uploaded),
    (name: 'upload_failed', v: failed),
    (name: 'upload_off', v: off),
  ]) {
    testWidgets('M9S09U-01 screen variant ${c.name}', (
      WidgetTester tester,
    ) async {
      final FakeSettingsBackupRepository repo = FakeSettingsBackupRepository(
        backup: (int call) => one(c.v),
      );
      await pumpBackup(
        tester,
        overrides: backupOverrides(
          repo: repo,
          actions: FakeSettingsActions(
            result: (int call) => Future<ActionResult>.value(results[0]),
          ),
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      expect(
        shownTexts(tester, find.byKey(const Key('m9s09-last'))),
        backupLastTexts(c.v),
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s09-notice'))),
        <String?>[?c.v.noticeText],
      );
      final ColorScheme cs = colorsOf(tester);
      final Icon lv = tester.widget<Icon>(find.byKey(const Key('m9s09-level')));
      expect(lv.icon, wantLevel(cs, c.v.level).$1);
      expect(lv.color, wantLevel(cs, c.v.level).$2);
      expect(shownTexts(tester, find.byKey(const Key('m9s09-run'))), <String?>[
        ?c.v.runAction?.label,
      ]);
      expect(
        shownTexts(tester, find.byKey(const Key('m9s09-points'))),
        backupPointsTexts(c.v),
      );
      expect(find.byKey(const Key('m9s09-result')), findsNothing);
      expect(find.text(SettingsLabels.retry), findsNothing);
    });
  }

  // -- M9S09U-02: backup now with upload -> result headline + reason ---------

  for (final c in <({String name, ActionResult r})>[
    (name: 'uploaded', r: results[0]),
    (name: 'failed', r: results[1]),
    (name: 'deferred', r: results[2]),
    (name: 'off', r: results[3]),
    (name: 'too_large', r: results[4]),
    (name: 'secret_blocked', r: results[5]),
    (name: 'remote_conflict', r: results[6]),
  ]) {
    testWidgets('M9S09U-02 backup now upload result ${c.name}', (
      WidgetTester tester,
    ) async {
      expect(c.r.handoffRoute, isNull); // pre
      expect(c.r.retryable, isFalse); // pre

      final FakeSettingsBackupRepository repo = FakeSettingsBackupRepository(
        backup: (int call) => one(uploaded),
      );
      final FakeSettingsActions actions = FakeSettingsActions(
        result: (int call) => Future<ActionResult>.value(c.r),
      );
      await pumpBackup(
        tester,
        overrides: backupOverrides(
          repo: repo,
          actions: actions,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      await tester.tap(find.byKey(const Key('m9s09-run')));
      await tester.pump();
      await tester.pump();
      expect(actions.ids, backupRunIds(uploaded));
      expect(actions.argsSeen, backupRunArgs(uploaded));
      expect(
        shownTexts(tester, find.byKey(const Key('m9s09-result'))),
        <String?>[c.r.headline, ?c.r.reasonCode],
      );
      final ColorScheme cs = colorsOf(tester);
      final Icon ic = tester.widget<Icon>(
        find.byKey(const Key('m9s09-result-level')),
      );
      expect(ic.icon, wantLevel(cs, c.r.level).$1);
      expect(ic.color, wantLevel(cs, c.r.level).$2);
      final ButtonStyleButton run = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('m9s09-run')),
      );
      expect(run.enabled, isTrue, reason: 'no retry button, tap again');
      expect(find.text(SettingsLabels.retry), findsNothing);
      expect(find.byKey(const Key('m9s09-not-accepted')), findsNothing);
    });
  }
}
