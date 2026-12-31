// test/credentials_test.dart
//
// M9 S02 -- Credentials widget tests (39 tests).
//
// ASCII only. No Korean literals. collection-if 0.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_settings/ui_settings.dart';

import 'golden/golden_support.dart';
import 'settings_fakes.dart';

// -- Level look helper (lib copy) ---------------------------------------------

(IconData, Color) wantLevel(ColorScheme cs, UiLevel l) => switch (l) {
  UiLevel.ok => (Icons.check_circle_outline, cs.primary),
  UiLevel.info => (Icons.info_outline, cs.onSurfaceVariant),
  UiLevel.watch => (Icons.visibility_outlined, cs.tertiary),
  UiLevel.act => (Icons.error_outline, cs.secondary),
  UiLevel.blocked => (Icons.block, cs.error),
};

ColorScheme colorsOf(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Credentials))).colorScheme;

void main() {
  final CredentialListVm live = singleFixture(
    FixturePaths.m9Credentials,
    CredentialListVm.fromJson,
  );
  final CredentialListVm simSealed = singleFixture(
    FixturePaths.m9CredentialsSimSealed,
    CredentialListVm.fromJson,
  );
  final CredentialListVm simSame = singleFixture(
    FixturePaths.m9CredentialsSimSameAccount,
    CredentialListVm.fromJson,
  );
  final CredentialListVm advisory = singleFixture(
    FixturePaths.m9CredentialsAdvisory,
    CredentialListVm.fromJson,
  );
  final CredentialListVm locked = singleFixture(
    FixturePaths.m9CredentialsLocked,
    CredentialListVm.fromJson,
  );
  final List<ActionResult> results = listFixture(
    FixturePaths.m9CredentialActionResults,
    ActionResult.fromJson,
  ).rows;
  final SettingsActionCall verifyLive = live.cards[0].verifyAction!;
  final SettingsActionCall verifyIsa = live.cards[1].verifyAction!;
  final SettingsActionCall verifyPaper = live.cards[2].verifyAction!;
  final LinkAction rotate = live.cards[1].rotateLink!;
  final LinkAction runbook = live.leakRunbookLink!;

  FakeSettingsActions okActions() => FakeSettingsActions(
    result: (int call) => Future<ActionResult>.value(results[0]),
  );
  SettingsActions? noActions() => null;
  SettingsSlotBuilder? recordSlots() => FakeSettingsSlotRecorder().build;
  SettingsSlotBuilder? noSlots() => null;

  // -- M9S02-01 card order and texts ------------------------------------------

  testWidgets('M9S02-01 card order and texts', (WidgetTester tester) async {
    final FakeSettingsSlotRecorder slots = FakeSettingsSlotRecorder();

    await pumpCredentials(
      tester,
      overrides: credentialsOverrides(
        repo: FakeSettingsCredentialsRepository(
          credentials: (int call) => one(live),
        ),
        actions: okActions(),
        slots: slots.build,
        opener: RecordingLinkOpener(),
        clock: FixedClock(kGoldenNowUtc),
      ),
    );

    expect(live.cards, hasLength(3));
    for (final (int i, CredentialCardVm k) in live.cards.indexed) {
      expect(
        shownTexts(tester, find.byKey(ValueKey<String>('m9s02-card-$i'))),
        credentialOperatorTexts(k),
      );
    }
    expect(
      shownTexts(tester, find.byKey(const Key('m9s02-runbook'))),
      <String?>[?live.leakRunbookLink?.label],
    );
    expect(shownTexts(tester, find.byKey(const Key('m9s02-asof'))), <String?>[
      live.asOf.label,
    ]);

    final List<Key> chain = <Key>[
      const ValueKey<String>('m9s02-card-0'),
      const ValueKey<String>('m9s02-card-1'),
      const ValueKey<String>('m9s02-card-2'),
      const Key('m9s02-runbook'),
      const Key('m9s02-asof'),
    ];
    for (int i = 1; i < chain.length; i++) {
      expect(
        tester.getTopLeft(find.byKey(chain[i - 1])).dy,
        lessThan(tester.getTopLeft(find.byKey(chain[i])).dy),
      );
    }
    expect(find.byKey(const ValueKey<String>('m9s02-card-3')), findsNothing);
    expect(slots.slotIds, credentialSlotIds(live));
    expect(
      find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
      findsNWidgets(3),
    );
    expect(find.byKey(const Key('m9s02-stale')), findsNothing);
    expect(find.byKey(const Key('m9s02-locked')), findsNothing);
    expect(find.byKey(const Key('m9s02-result')), findsNothing);
    expect(find.byKey(const Key('m9s02-not-accepted')), findsNothing);
    expect(find.byKey(const Key('m9s02-notice')), findsNothing);
    expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
  });

  // -- M9S02-02 block texts four cases ----------------------------------------

  for (final c in <({String name, CredentialListVm v, Matcher buttons})>[
    (name: 'live', v: live, buttons: findsNWidgets(3)),
    (name: 'sim_sealed', v: simSealed, buttons: findsNWidgets(3)),
    (name: 'sim_same', v: simSame, buttons: findsNWidgets(3)),
    (name: 'advisory', v: advisory, buttons: findsNWidgets(3)),
    (name: 'locked', v: locked, buttons: findsNothing),
  ]) {
    testWidgets('M9S02-02 block texts ${c.name}', (WidgetTester tester) async {
      final FakeSettingsSlotRecorder slots = FakeSettingsSlotRecorder();

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(c.v),
          ),
          actions: okActions(),
          slots: slots.build,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      expect(
        find.byKey(const ValueKey<String>('m9s02-card-0')),
        findsOneWidget,
      );
      for (final (int i, CredentialCardVm k) in c.v.cards.indexed) {
        expect(
          shownTexts(tester, find.byKey(ValueKey<String>('m9s02-card-$i'))),
          credentialOperatorTexts(k),
        );
      }
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-notice'))),
        <String?>[?c.v.modeNotice],
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-locked'))),
        <String?>[?c.v.lockedLabel],
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-runbook'))),
        <String?>[?c.v.leakRunbookLink?.label],
      );
      expect(
        find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
        c.buttons,
      );
      expect(slots.slotIds, credentialSlotIds(c.v));
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-03 level to icon and color three cases ---------------------------

  for (final c in <({String name, CredentialListVm v})>[
    (name: 'live', v: live),
    (name: 'sim_sealed', v: simSealed),
    (name: 'advisory', v: advisory),
  ]) {
    testWidgets('M9S02-03 level icon color ${c.name}', (
      WidgetTester tester,
    ) async {
      expect(
        <UiLevel>{for (final CredentialCardVm k in c.v.cards) k.level}.length,
        greaterThan(1),
      ); // pre

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(c.v),
          ),
          actions: okActions(),
          slots: FakeSettingsSlotRecorder().build,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      final ColorScheme cs = colorsOf(tester);
      for (final (int i, CredentialCardVm k) in c.v.cards.indexed) {
        final Icon ic = tester.widget<Icon>(
          find.byKey(ValueKey<String>('m9s02-level-$i')),
        );
        expect(ic.icon, wantLevel(cs, k.level).$1);
        expect(ic.color, wantLevel(cs, k.level).$2);
      }
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-04 verify runs once and shows the result six cases ---------------

  for (final c
      in <
        ({
          String name,
          Key tap,
          Key card,
          SettingsActionCall call,
          ActionResult r,
        })
      >[
        (
          name: 'saved',
          tap: const ValueKey<String>('m9s02-verify-2'),
          card: const ValueKey<String>('m9s02-card-2'),
          call: verifyPaper,
          r: results[0],
        ),
        (
          name: 'same',
          tap: const ValueKey<String>('m9s02-verify-0'),
          card: const ValueKey<String>('m9s02-card-0'),
          call: verifyLive,
          r: results[1],
        ),
        (
          name: 'expiring',
          tap: const ValueKey<String>('m9s02-verify-1'),
          card: const ValueKey<String>('m9s02-card-1'),
          call: verifyIsa,
          r: results[2],
        ),
        (
          name: 'wrong_set',
          tap: const ValueKey<String>('m9s02-verify-2'),
          card: const ValueKey<String>('m9s02-card-2'),
          call: verifyPaper,
          r: results[3],
        ),
        (
          name: 'rejected',
          tap: const ValueKey<String>('m9s02-verify-2'),
          card: const ValueKey<String>('m9s02-card-2'),
          call: verifyPaper,
          r: results[4],
        ),
        (
          name: 'bio',
          tap: const ValueKey<String>('m9s02-verify-0'),
          card: const ValueKey<String>('m9s02-card-0'),
          call: verifyLive,
          r: results[5],
        ),
      ]) {
    testWidgets('M9S02-04 verify run result ${c.name}', (
      WidgetTester tester,
    ) async {
      expect(c.r.handoffRoute, isNull); // pre

      final FakeSettingsCredentialsRepository repo =
          FakeSettingsCredentialsRepository(
            credentials: (int call) => one(live),
          );
      final FakeSettingsActions actions = FakeSettingsActions(
        result: (int call) => Future<ActionResult>.value(c.r),
      );
      final RecordingLinkOpener opener = RecordingLinkOpener();

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: repo,
          actions: actions,
          slots: FakeSettingsSlotRecorder().build,
          opener: opener,
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      await tester.tap(find.byKey(c.tap));
      await tester.pump();
      await tester.pump();

      expect(actions.ids, <SettingsActionId>[c.call.id]);
      expect(actions.argsSeen, <Map<String, String>>[c.call.args]);
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-result'))),
        <String?>[c.r.headline, ?c.r.reasonCode],
      );
      final ColorScheme cs = colorsOf(tester);
      final Icon ic = tester.widget<Icon>(
        find.byKey(const Key('m9s02-result-level')),
      );
      expect(ic.icon, wantLevel(cs, c.r.level).$1);
      expect(ic.color, wantLevel(cs, c.r.level).$2);
      // Told in the pressed card, under its button (R483).
      expect(
        tester.getTopLeft(find.byKey(const Key('m9s02-result'))).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(c.tap)).dy),
      );
      expect(
        find.descendant(
          of: find.byKey(c.card),
          matching: find.byKey(const Key('m9s02-result')),
        ),
        findsOneWidget,
      );
      expect(opener.opened, <String>[]);
      expect(actions.watchCalls, 0);
      expect(repo.credentialsCalls, 1);
      expect(find.byKey(c.tap), findsOneWidget);
      expect(find.byKey(const Key('m9s02-not-accepted')), findsNothing);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-05 fail and ok both directions -----------------------------------

  for (final c
      in <
        ({
          String name,
          Future<ActionResult> Function(int call) result,
          List<String?> firstNa,
          List<String?> firstRes,
          List<String?> secondNa,
          List<String?> secondRes,
        })
      >[
        (
          name: 'fail_then_ok',
          result: (int call) => call == 0
              ? Future<ActionResult>.error(StateError('fail'))
              : Future<ActionResult>.value(results[0]),
          firstNa: <String?>[SettingsLabels.notAccepted],
          firstRes: <String?>[],
          secondNa: <String?>[],
          secondRes: <String?>[results[0].headline],
        ),
        (
          name: 'ok_then_fail',
          result: (int call) => call == 0
              ? Future<ActionResult>.value(results[0])
              : Future<ActionResult>.error(StateError('fail')),
          firstNa: <String?>[],
          firstRes: <String?>[results[0].headline],
          secondNa: <String?>[SettingsLabels.notAccepted],
          secondRes: <String?>[],
        ),
      ]) {
    testWidgets('M9S02-05 two directions ${c.name}', (
      WidgetTester tester,
    ) async {
      final FakeSettingsActions actions = FakeSettingsActions(result: c.result);

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(live),
          ),
          actions: actions,
          slots: FakeSettingsSlotRecorder().build,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      const Key tap = ValueKey<String>('m9s02-verify-2');
      await tester.tap(find.byKey(tap));
      await tester.pump();
      await tester.pump();
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-not-accepted'))),
        c.firstNa,
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-result'))),
        c.firstRes,
      );

      await tester.tap(find.byKey(tap));
      await tester.pump();
      await tester.pump();
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-not-accepted'))),
        c.secondNa,
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-result'))),
        c.secondRes,
      );
      expect(actions.ids, <SettingsActionId>[verifyPaper.id, verifyPaper.id]);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-06 no double tap while waiting, per button -----------------------
  // Runbook and rotate links both open while waiting (C4r7a-1, C4U-4).

  for (final c in <({String name, Key tap, List<SettingsActionId> want})>[
    (
      name: 'live_card',
      tap: const ValueKey<String>('m9s02-verify-0'),
      want: <SettingsActionId>[verifyLive.id],
    ),
    (
      name: 'isa_card',
      tap: const ValueKey<String>('m9s02-verify-1'),
      want: <SettingsActionId>[verifyIsa.id],
    ),
    (
      name: 'paper_card',
      tap: const ValueKey<String>('m9s02-verify-2'),
      want: <SettingsActionId>[verifyPaper.id],
    ),
  ]) {
    testWidgets('M9S02-06 no double tap ${c.name}', (
      WidgetTester tester,
    ) async {
      final FakeSettingsActions actions = FakeSettingsActions(
        result: (int call) => Completer<ActionResult>().future,
      );
      final RecordingLinkOpener opener = RecordingLinkOpener();

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(live),
          ),
          actions: actions,
          slots: FakeSettingsSlotRecorder().build,
          opener: opener,
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      await tester.tap(find.byKey(c.tap));
      await tester.pump();
      await tester.tap(find.byKey(c.tap));
      await tester.pump();
      await tester.tap(find.byKey(const Key('m9s02-runbook')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('m9s02-rotate-1')));
      await tester.pump();

      expect(actions.ids, c.want);
      expect(opener.opened, <String>[runbook.deepLink, rotate.deepLink]);
      expect(
        tester
            .widgetList<ButtonStyleButton>(
              find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
            )
            .map((ButtonStyleButton b) => b.enabled)
            .toSet(),
        <bool>{false},
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('m9s02-result')), findsNothing);
      expect(find.byKey(const Key('m9s02-not-accepted')), findsNothing);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-07 links open once, run 0 ----------------------------------------

  for (final c in <({String name, Key tap, LinkAction link})>[
    (
      name: 'rotate',
      tap: const ValueKey<String>('m9s02-rotate-1'),
      link: rotate,
    ),
    (name: 'runbook', tap: const Key('m9s02-runbook'), link: runbook),
  ]) {
    testWidgets('M9S02-07 link open ${c.name}', (WidgetTester tester) async {
      final FakeSettingsCredentialsRepository repo =
          FakeSettingsCredentialsRepository(
            credentials: (int call) => one(live),
          );
      final FakeSettingsActions actions = okActions();
      final RecordingLinkOpener opener = RecordingLinkOpener();

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: repo,
          actions: actions,
          slots: FakeSettingsSlotRecorder().build,
          opener: opener,
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      await tester.tap(find.byKey(c.tap));
      await tester.pump();

      expect(opener.opened, <String>[c.link.deepLink]);
      expect(actions.ids, <SettingsActionId>[]);
      expect(find.byKey(const Key('m9s02-result')), findsNothing);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-08 viewer: no buttons, no slots, same data -----------------------

  for (final c in <({String name, CredentialListVm v})>[
    (name: 'live', v: live),
    (name: 'sim_sealed', v: simSealed),
    (name: 'advisory', v: advisory),
  ]) {
    testWidgets('M9S02-08 viewer ${c.name}', (WidgetTester tester) async {
      final FakeSettingsCredentialsRepository repo =
          FakeSettingsCredentialsRepository(
            credentials: (int call) => one(c.v),
          );

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: repo,
          actions: null,
          slots: null,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      expect(
        find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
        findsNothing,
      );
      for (final (int i, CredentialCardVm k) in c.v.cards.indexed) {
        expect(
          shownTexts(tester, find.byKey(ValueKey<String>('m9s02-card-$i'))),
          credentialViewerTexts(k),
        );
        expect(find.byKey(ValueKey<String>('m9s02-slot-$i')), findsNothing);
        expect(find.byKey(ValueKey<String>('m9s02-verify-$i')), findsNothing);
      }
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-notice'))),
        <String?>[?c.v.modeNotice],
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-runbook'))),
        <String?>[?c.v.leakRunbookLink?.label],
      );
      expect(
        find.byKey(const ValueKey<String>('m9s02-card-0')),
        findsOneWidget,
      );
      expect(repo.credentialsCalls, 1);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-09 slot place gets the received name; null builder = absent ------

  for (final c
      in <
        ({
          String name,
          CredentialListVm v,
          SettingsSlotBuilder? Function(FakeSettingsSlotRecorder s) builder,
          Matcher paperSlot,
          List<String> slotIds,
        })
      >[
        (
          name: 'slot',
          v: live,
          builder: (FakeSettingsSlotRecorder s) => s.build,
          paperSlot: findsOneWidget,
          slotIds: credentialSlotIds(live),
        ),
        (
          name: 'no_builder',
          v: live,
          builder: (FakeSettingsSlotRecorder s) => null,
          paperSlot: findsNothing,
          slotIds: <String>[],
        ),
        (
          name: 'advisory',
          v: advisory,
          builder: (FakeSettingsSlotRecorder s) => s.build,
          paperSlot: findsNothing,
          slotIds: credentialSlotIds(advisory),
        ),
      ]) {
    testWidgets('M9S02-09 slot place ${c.name}', (WidgetTester tester) async {
      final FakeSettingsSlotRecorder slots = FakeSettingsSlotRecorder();

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(c.v),
          ),
          actions: okActions(),
          slots: c.builder(slots),
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      expect(slots.slotIds, c.slotIds);
      for (final String id in c.slotIds) {
        expect(find.byKey(ValueKey<String>('fake-slot-$id')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey<String>('m9s02-slot-2')), c.paperSlot);
      expect(
        find.byKey(const ValueKey<String>('m9s02-verify-2')),
        findsOneWidget,
      );
      expect(find.byType(EditableText), findsNothing);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-15 change place (contract v1.67): closed -> open -> run ----------

  group('M9S02-15 change place', () {
    const Key open0 = ValueKey<String>('m9s02-change-0');
    const Key open1 = ValueKey<String>('m9s02-change-1');
    const Key run0 = ValueKey<String>('m9s02-change-verify-0');
    const Key cancel0 = ValueKey<String>('m9s02-change-cancel-0');
    const Key place0 = ValueKey<String>('m9s02-change-slot-0');
    const Key place1 = ValueKey<String>('m9s02-change-slot-1');
    final CredentialChangeVm change = simSealed.cards[0].change!;

    Future<(FakeSettingsActions, FakeSettingsSlotRecorder)> open(
      WidgetTester tester, {
      required Future<ActionResult> Function(int call) result,
      Stream<CredentialListVm>? source,
    }) async {
      final FakeSettingsActions actions = FakeSettingsActions(result: result);
      final FakeSettingsSlotRecorder slots = FakeSettingsSlotRecorder();
      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => source ?? one(simSealed),
          ),
          actions: actions,
          slots: slots.build,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );
      expect(slots.slotIds, credentialSlotIds(simSealed)); // closed = no place
      expect(find.byKey(place0), findsNothing);
      expect(find.byKey(run0), findsNothing);
      await tester.tap(find.byKey(open0));
      await tester.pump();
      return (actions, slots);
    }

    testWidgets('open = notice, place, verify, cancel; action 0', (
      WidgetTester tester,
    ) async {
      final (
        FakeSettingsActions actions,
        FakeSettingsSlotRecorder slots,
      ) = await open(
        tester,
        result: (int call) => Future<ActionResult>.value(results[0]),
      );
      expect(slots.slotIds.last, simSealed.cards.last.credentialSlotId);
      expect(slots.slotIds, contains(change.credentialSlotId));
      expect(find.byKey(place0), findsOneWidget);
      expect(find.byKey(open0), findsNothing);
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-change-open-0'))),
        <String?>[
          change.noticeText,
          change.verifyAction.label,
          SettingsLabels.cancel,
        ],
      );
      expect(actions.ids, <SettingsActionId>[]);
      // seal line stays while open.
      expect(
        find.byKey(const ValueKey<String>('m9s02-seal-0')),
        findsOneWidget,
      );
    });

    testWidgets('one at a time; cancel closes; action 0', (
      WidgetTester tester,
    ) async {
      final (FakeSettingsActions actions, _) = await open(
        tester,
        result: (int call) => Future<ActionResult>.value(results[0]),
      );
      await tester.tap(find.byKey(open1));
      await tester.pump();
      expect(find.byKey(place0), findsNothing);
      expect(find.byKey(place1), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('m9s02-change-cancel-1')),
      );
      await tester.pump();
      expect(find.byKey(place1), findsNothing);
      expect(find.byKey(open0), findsOneWidget);
      expect(find.byKey(open1), findsOneWidget);
      expect(actions.ids, <SettingsActionId>[]);
    });

    for (final (String name, int row, bool closes) in <(String, int, bool)>[
      ('saved', 0, true),
      ('saved_same_account', 6, true),
      ('nothing_changed', 1, false),
      ('wrong_set', 3, false),
      ('rejected', 4, false),
    ]) {
      testWidgets('run once -> $name -> closes=$closes', (
        WidgetTester tester,
      ) async {
        final (FakeSettingsActions actions, _) = await open(
          tester,
          result: (int call) => Future<ActionResult>.value(results[row]),
        );
        await tester.tap(find.byKey(run0));
        await tester.pump();
        await tester.pump();
        expect(actions.ids, <SettingsActionId>[
          SettingsActionId.credentialVerify,
        ]);
        expect(actions.argsSeen, <Map<String, String>>[
          change.verifyAction.args,
        ]);
        expect(
          shownTexts(tester, find.byKey(const Key('m9s02-result'))),
          <String?>[results[row].headline, ?results[row].reasonCode],
        );
        expect(find.byKey(place0), closes ? findsNothing : findsOneWidget);
        expect(find.byKey(open0), closes ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('not accepted = stays open', (WidgetTester tester) async {
      await open(
        tester,
        result: (int call) => Future<ActionResult>.error(StateError('x')),
      );
      await tester.tap(find.byKey(run0));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('m9s02-not-accepted')), findsOneWidget);
      expect(find.byKey(place0), findsOneWidget);
    });

    testWidgets('while waiting: verify, cancel, other cards do nothing', (
      WidgetTester tester,
    ) async {
      final Completer<ActionResult> gate = Completer<ActionResult>();
      final (FakeSettingsActions actions, _) = await open(
        tester,
        result: (int call) => gate.future,
      );
      await tester.tap(find.byKey(run0));
      await tester.pump();
      await tester.tap(find.byKey(run0));
      await tester.tap(find.byKey(cancel0));
      await tester.tap(find.byKey(open1));
      await tester.pump();
      expect(actions.ids, hasLength(1));
      expect(find.byKey(place0), findsOneWidget);
      expect(find.byKey(place1), findsNothing);
      gate.complete(results[0]);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(place0), findsNothing);
    });

    testWidgets('new list while open: same place kept; place gone = closed', (
      WidgetTester tester,
    ) async {
      final StreamController<CredentialListVm> src =
          StreamController<CredentialListVm>();
      addTearDown(src.close);
      src.add(simSealed);
      await open(
        tester,
        result: (int call) => Future<ActionResult>.value(results[4]),
        source: src.stream,
      );
      src.add(simSame);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(place0), findsOneWidget);
      src.add(live);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(place0), findsNothing);
      src.add(simSealed);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(place0), findsNothing); // does not reopen by itself
      expect(find.byKey(open0), findsOneWidget);
    });

    for (final (String name, bool act, bool slot) in <(String, bool, bool)>[
      ('no_actions', false, true),
      ('no_slots', true, false),
    ]) {
      testWidgets('absent when $name', (WidgetTester tester) async {
        await pumpCredentials(
          tester,
          overrides: credentialsOverrides(
            repo: FakeSettingsCredentialsRepository(
              credentials: (int call) => one(simSealed),
            ),
            actions: act ? okActions() : noActions(),
            slots: slot ? recordSlots() : noSlots(),
            opener: RecordingLinkOpener(),
            clock: FixedClock(kGoldenNowUtc),
          ),
        );
        expect(find.byKey(open0), findsNothing);
        expect(find.byKey(open1), findsNothing);
      });
    }
  });

  // -- M9S02-16 the answer is told in the pressed card (R483, open issue 692) --
  // Phone-size screen: the pressed button may sit at the very bottom, so the answer under it starts out of sight.

  group('M9S02-16 answer in the pressed card', () {
    const Size phone = Size(390, 760);
    const Key answer = Key('m9s02-result');
    const Key refusedLine = Key('m9s02-not-accepted');
    const Key run2 = ValueKey<String>('m9s02-verify-2');
    const Key card0 = ValueKey<String>('m9s02-card-0');
    const Key card2 = ValueKey<String>('m9s02-card-2');
    final CredentialListVm sim = singleFixture(
      FixturePaths.m9CredentialsSimPension,
      CredentialListVm.fromJson,
    );
    final CredentialCardVm third = sim.cards[2];

    CredentialListVm withThird(CredentialCardVm card) => sim.copyWith(
      cards: <CredentialCardVm>[sim.cards[0], sim.cards[1], card, sim.cards[3]],
    );
    // Refused: the card tells it in two more lines. Stored: the card loses its slot.
    final CredentialListVm grown = withThird(
      third.copyWith(
        lastVerifiedText: sim.cards[3].expiresText,
        whyLine: sim.cards[3].expiresText,
      ),
    );
    final CredentialListVm stored = withThird(
      sim.cards[0].copyWith(kindLabel: third.kindLabel),
    );

    // January: none of the three live keys is in yet, so every card above is tall as well.
    final CredentialListVm empty = sim.copyWith(
      cards: <CredentialCardVm>[third, third, third, sim.cards[3]],
    );

    Finder scroller() => find.byType(Scrollable).first;

    Future<FakeSettingsActions> open(
      WidgetTester tester, {
      required Future<ActionResult> Function(int call) result,
      Stream<CredentialListVm>? source,
      Size size = phone,
    }) async {
      final FakeSettingsActions actions = FakeSettingsActions(result: result);
      await pumpCredentials(
        tester,
        size: size,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => source ?? one(sim),
          ),
          actions: actions,
          slots: FakeHoldingSlot.of,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );
      return actions;
    }

    // Brings the button to the bottom edge of the screen.
    Future<void> bring(WidgetTester tester, Key button) async {
      await tester.scrollUntilVisible(
        find.byKey(button),
        120,
        scrollable: scroller(),
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(button)),
        alignment: 1,
      );
      await tester.pump();
    }

    void expectOnScreen(WidgetTester tester, Key k, {Size size = phone}) {
      expect(find.byKey(k), findsOneWidget);
      final Rect r = tester.getRect(find.byKey(k));
      expect(r.top, greaterThanOrEqualTo(0.0), reason: '$k top');
      expect(r.bottom, lessThanOrEqualTo(size.height), reason: '$k bottom');
    }

    Finder inCard(Key card, Key k) =>
        find.descendant(of: find.byKey(card), matching: find.byKey(k));

    testWidgets('third card refused: in that card, under its button, seen', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await open(
        tester,
        result: (int call) => Future<ActionResult>.value(results[4]),
      );
      await bring(tester, run2);
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();

      expectOnScreen(tester, answer);
      expect(inCard(card2, answer), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(answer)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(run2)).dy),
      );
      expect(shownTexts(tester, find.byKey(answer)), <String?>[
        results[4].headline,
        results[4].reasonCode,
      ]);
      // Screen readers say it without being asked.
      final SemanticsNode said = tester.getSemantics(find.byKey(answer));
      expect(said, isSemantics(isLiveRegion: true));
      expect(said.label, contains(results[4].headline));
      semantics.dispose();
    });

    testWidgets('third card not accepted: same place, seen, said', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await open(
        tester,
        result: (int call) => Future<ActionResult>.error(StateError('x')),
      );
      await bring(tester, run2);
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();

      expectOnScreen(tester, refusedLine);
      expect(inCard(card2, refusedLine), findsOneWidget);
      final SemanticsNode said = tester.getSemantics(find.byKey(refusedLine));
      expect(said, isSemantics(isLiveRegion: true));
      expect(said.label, contains(SettingsLabels.notAccepted));
      semantics.dispose();
    });

    testWidgets('scroll to the top and back: what was pasted is still held', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        source: one(empty),
        result: (int call) => Future<ActionResult>.value(results[4]),
      );
      await bring(tester, run2);
      final Finder held = find.descendant(
        of: find.byKey(card2),
        matching: find.byType(FakeHoldingSlot),
      );
      await tester.tap(held);
      await tester.pump();
      tester.state<ScrollableState>(scroller()).position.jumpTo(0);
      await tester.pumpAndSettle();
      await bring(tester, run2);
      expect(tester.state<FakeHoldingSlotState>(held).held, isTrue);
    });

    testWidgets('pressed, scrolled to the top, then answered: brought back', (
      WidgetTester tester,
    ) async {
      final Completer<ActionResult> gate = Completer<ActionResult>();
      await open(tester, source: one(empty), result: (int call) => gate.future);
      await bring(tester, run2);
      await tester.tap(find.byKey(run2));
      await tester.pump();
      tester.state<ScrollableState>(scroller()).position.jumpTo(0);
      await tester.pumpAndSettle();
      gate.complete(results[4]);
      await tester.pumpAndSettle();
      expectOnScreen(tester, answer);
    });

    testWidgets('already seen: the screen does not move', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        result: (int call) => Future<ActionResult>.value(results[4]),
      );
      await bring(tester, run2);
      final ScrollPosition at = tester
          .state<ScrollableState>(scroller())
          .position;
      at.jumpTo(at.pixels + 200);
      await tester.pump();
      final double before = at.pixels;
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();
      expectOnScreen(tester, answer);
      expect(at.pixels, before);
    });

    for (final (String name, ActionResult r, CredentialListVm after, Size size)
        in <(String, ActionResult, CredentialListVm, Size)>[
          ('refused_card_grows', results[4], grown, phone),
          ('stored_card_shrinks', results[0], stored, const Size(390, 340)),
        ]) {
      for (final bool listFirst in <bool>[false, true]) {
        testWidgets('new list $name listFirst=$listFirst: still seen', (
          WidgetTester tester,
        ) async {
          final StreamController<CredentialListVm> src =
              StreamController<CredentialListVm>();
          addTearDown(src.close);
          src.add(sim);
          final Completer<ActionResult> gate = Completer<ActionResult>();
          await open(
            tester,
            size: size,
            source: src.stream,
            result: (int call) => gate.future,
          );
          await bring(tester, run2);
          await tester.tap(find.byKey(run2));
          await tester.pump();
          final List<VoidCallback> steps = <VoidCallback>[
            () => gate.complete(r),
            () => src.add(after),
          ];
          for (final VoidCallback step in listFirst ? steps.reversed : steps) {
            step();
            await tester.pumpAndSettle();
          }
          expect(inCard(card2, answer), findsOneWidget);
          expectOnScreen(tester, answer, size: size);
        });
      }
    }

    testWidgets('stored: the name of the card is seen with the answer', (
      WidgetTester tester,
    ) async {
      final StreamController<CredentialListVm> src =
          StreamController<CredentialListVm>();
      addTearDown(src.close);
      src.add(sim);
      await open(
        tester,
        source: src.stream,
        result: (int call) => Future<ActionResult>.value(results[0]),
      );
      await bring(tester, run2);
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();
      src.add(stored);
      await tester.pumpAndSettle();
      expectOnScreen(tester, answer);
      expectOnScreen(tester, const ValueKey<String>('m9s02-level-2'));
    });

    testWidgets('moved away by hand: a late list does not pull back', (
      WidgetTester tester,
    ) async {
      final StreamController<CredentialListVm> src =
          StreamController<CredentialListVm>();
      addTearDown(src.close);
      src.add(sim);
      await open(
        tester,
        source: src.stream,
        result: (int call) => Future<ActionResult>.value(results[4]),
      );
      await bring(tester, run2);
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();
      await tester.drag(scroller(), const Offset(0, 500));
      await tester.pumpAndSettle();
      final ScrollPosition at = tester
          .state<ScrollableState>(scroller())
          .position;
      final double before = at.pixels;
      src.add(grown);
      await tester.pumpAndSettle();
      expect(at.pixels, before);
    });

    testWidgets('pressed again: the old answer is gone while waiting', (
      WidgetTester tester,
    ) async {
      final Completer<ActionResult> gate = Completer<ActionResult>();
      await open(
        tester,
        size: const Size(390, 4000),
        result: (int call) =>
            call == 0 ? Future<ActionResult>.value(results[4]) : gate.future,
      );
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();
      expect(find.byKey(answer), findsOneWidget);
      await tester.tap(find.byKey(run2));
      await tester.pump();
      expect(find.byKey(answer), findsNothing);
      gate.complete(results[4]);
      await tester.pumpAndSettle();
      expect(inCard(card2, answer), findsOneWidget);
    });

    testWidgets('another card pressed: the answer moves to that card', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        size: const Size(390, 4000),
        result: (int call) =>
            Future<ActionResult>.value(call == 0 ? results[4] : results[3]),
      );
      await tester.tap(find.byKey(run2));
      await tester.pumpAndSettle();
      expect(inCard(card2, answer), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('m9s02-change-0')));
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('m9s02-change-verify-0')),
      );
      await tester.pumpAndSettle();
      expect(inCard(card2, answer), findsNothing);
      expect(inCard(card0, answer), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(answer)).dy,
        greaterThanOrEqualTo(
          tester
              .getBottomLeft(
                find.byKey(const ValueKey<String>('m9s02-change-verify-0')),
              )
              .dy,
        ),
      );
    });
  });

  // -- M9S02-10 locked line plus received as-is two cases ---------------------

  for (final c
      in <
        ({
          String name,
          CredentialListVm v,
          List<String?> lockedTexts,
          Matcher buttons,
          List<Key> chain,
        })
      >[
        (
          name: 'locked',
          v: locked,
          lockedTexts: <String?>[?locked.lockedLabel],
          buttons: findsNothing,
          chain: <Key>[
            const Key('m9s02-locked'),
            const ValueKey<String>('m9s02-card-0'),
            const Key('m9s02-runbook'),
            const Key('m9s02-asof'),
          ],
        ),
        (
          name: 'normal',
          v: live,
          lockedTexts: <String?>[],
          buttons: findsNWidgets(3),
          chain: <Key>[
            const ValueKey<String>('m9s02-card-0'),
            const Key('m9s02-runbook'),
            const Key('m9s02-asof'),
          ],
        ),
      ]) {
    testWidgets('M9S02-10 locked ${c.name}', (WidgetTester tester) async {
      expect(locked.lockedLabel, isNotNull); // pre
      expect(c.v.leakRunbookLink, isNotNull); // pre

      final RecordingLinkOpener opener = RecordingLinkOpener();

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(c.v),
          ),
          actions: okActions(),
          slots: FakeSettingsSlotRecorder().build,
          opener: opener,
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      expect(
        find.byKey(const ValueKey<String>('m9s02-card-0')),
        findsOneWidget,
      );
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-locked'))),
        c.lockedTexts,
      );
      expect(
        find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
        c.buttons,
      );
      for (int i = 1; i < c.chain.length; i++) {
        expect(
          tester.getTopLeft(find.byKey(c.chain[i - 1])).dy,
          lessThan(tester.getTopLeft(find.byKey(c.chain[i])).dy),
        );
      }
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-runbook'))),
        <String?>[?c.v.leakRunbookLink?.label],
      );
      // Runbook link kept while locked opens once (K35, C4r7a-2, C4U-5).
      await tester.tap(find.byKey(const Key('m9s02-runbook')));
      await tester.pump();
      expect(opener.opened, <String>[?c.v.leakRunbookLink?.deepLink]);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // Locked line stays if the VM locks after a result (C4r7b-5, C4r7c-6).
  testWidgets('M9S02-10 locked after_result', (WidgetTester tester) async {
    expect(locked.lockedLabel, isNotNull); // pre

    final StreamController<CredentialListVm> feed =
        StreamController<CredentialListVm>();
    addTearDown(feed.close);
    final FakeSettingsCredentialsRepository repo =
        FakeSettingsCredentialsRepository(
          credentials: (int call) => feed.stream,
        );
    feed.add(live);

    await pumpCredentials(
      tester,
      overrides: credentialsOverrides(
        repo: repo,
        actions: okActions(),
        slots: FakeSettingsSlotRecorder().build,
        opener: RecordingLinkOpener(),
        clock: FixedClock(kGoldenNowUtc),
      ),
    );

    await tester.tap(find.byKey(const ValueKey<String>('m9s02-verify-2')));
    await tester.pump();
    await tester.pump();
    expect(shownTexts(tester, find.byKey(const Key('m9s02-result'))), <String?>[
      results[0].headline,
      ?results[0].reasonCode,
    ]);
    expect(find.byKey(const Key('m9s02-locked')), findsNothing);

    feed.add(locked);
    await tester.pump();
    await tester.pump();

    expect(shownTexts(tester, find.byKey(const Key('m9s02-locked'))), <String?>[
      ?locked.lockedLabel,
    ]);
    expect(shownTexts(tester, find.byKey(const Key('m9s02-result'))), <String?>[
      results[0].headline,
      ?results[0].reasonCode,
    ]);
    expect(
      find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
      findsNothing,
    );
    final List<Key> chain = <Key>[
      const Key('m9s02-locked'),
      const ValueKey<String>('m9s02-card-0'),
      const ValueKey<String>('m9s02-card-2'),
      const Key('m9s02-result'),
      const Key('m9s02-runbook'),
    ];
    for (int i = 1; i < chain.length; i++) {
      expect(
        tester.getTopLeft(find.byKey(chain[i - 1])).dy,
        lessThan(tester.getTopLeft(find.byKey(chain[i])).dy),
      );
    }
    expect(repo.credentialsCalls, 1);
    expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
  });

  // -- M9S02-11 asOf line and stale banner two cases --------------------------

  for (final c
      in <
        ({String name, Clock clock, List<String?> staleTexts, List<Key> chain})
      >[
        (
          name: 'fresh',
          clock: FixedClock(kGoldenNowUtc),
          staleTexts: <String?>[],
          chain: <Key>[
            const ValueKey<String>('m9s02-card-0'),
            const Key('m9s02-asof'),
          ],
        ),
        (
          name: 'stale',
          clock: FixedClock(
            live.asOf.observedAt
                .add(live.asOf.staleAfter)
                .add(const Duration(seconds: 1)),
          ),
          staleTexts: <String?>[
            SettingsLabels.staleBannerTitle,
            ?live.asOf.staleLabel,
          ],
          chain: <Key>[
            const Key('m9s02-stale'),
            const ValueKey<String>('m9s02-card-0'),
            const Key('m9s02-asof'),
          ],
        ),
      ]) {
    testWidgets('M9S02-11 asof stale ${c.name}', (WidgetTester tester) async {
      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(live),
          ),
          actions: okActions(),
          slots: FakeSettingsSlotRecorder().build,
          opener: RecordingLinkOpener(),
          clock: c.clock,
        ),
      );

      expect(find.byKey(const Key('m9s02-asof')), findsOneWidget);
      expect(
        shownTexts(tester, find.byKey(const Key('m9s02-stale'))),
        c.staleTexts,
      );
      for (int i = 1; i < c.chain.length; i++) {
        expect(
          tester.getTopLeft(find.byKey(c.chain[i - 1])).dy,
          lessThan(tester.getTopLeft(find.byKey(c.chain[i])).dy),
        );
      }
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }

  // -- M9S02-12 state branches two cases --------------------------------------

  for (final c
      in <
        ({
          String name,
          Stream<CredentialListVm> Function(int call) stream,
          Matcher loading,
          Matcher fail,
          Matcher retry,
        })
      >[
        (
          name: 'loading',
          stream: (int call) => Stream<CredentialListVm>.multi(
            (MultiStreamController<CredentialListVm> c) {},
          ),
          loading: findsOneWidget,
          fail: findsNothing,
          retry: findsNothing,
        ),
        (
          name: 'fail',
          stream: (int call) =>
              Stream<CredentialListVm>.error(StateError('fail')),
          loading: findsNothing,
          fail: findsOneWidget,
          retry: findsOneWidget,
        ),
      ]) {
    testWidgets('M9S02-12 state branch ${c.name}', (WidgetTester tester) async {
      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(credentials: c.stream),
          actions: okActions(),
          slots: FakeSettingsSlotRecorder().build,
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      expect(find.byKey(const Key('m9s02-loading')), c.loading);
      expect(find.byKey(const Key('m9s02-fail')), c.fail);
      expect(find.text(SettingsLabels.retry), c.retry);
      expect(find.byKey(const ValueKey<String>('m9s02-card-0')), findsNothing);
    });
  }

  // -- M9S02-13 retry ---------------------------------------------------------

  testWidgets('M9S02-13 retry invalidate', (WidgetTester tester) async {
    final FakeSettingsCredentialsRepository repo =
        FakeSettingsCredentialsRepository(
          credentials: (int call) => call == 0
              ? Stream<CredentialListVm>.error(StateError('fail'))
              : one(live),
        );

    await pumpCredentials(
      tester,
      overrides: credentialsOverrides(
        repo: repo,
        actions: okActions(),
        slots: FakeSettingsSlotRecorder().build,
        opener: RecordingLinkOpener(),
        clock: FixedClock(kGoldenNowUtc),
      ),
    );

    await tester.tap(find.text(SettingsLabels.retry));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('m9s02-fail')), findsNothing);
    expect(find.byKey(const ValueKey<String>('m9s02-card-0')), findsOneWidget);
    expect(repo.credentialsCalls, 2);
    expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
  });

  // -- M9S02-14 all screen texts large font five cases ------------------------

  for (final c
      in <
        ({
          String name,
          CredentialListVm v,
          SettingsActions? Function() actions,
          SettingsSlotBuilder? Function() slots,
          Set<String> allowed,
        })
      >[
        (
          name: 'live_operator',
          v: live,
          actions: okActions,
          slots: recordSlots,
          allowed: <String>{
            ...credentialsAllowed(live),
            ...credentialsControlTexts(live),
          },
        ),
        (
          name: 'sim_sealed_operator',
          v: simSealed,
          actions: okActions,
          slots: recordSlots,
          allowed: <String>{
            ...credentialsAllowed(simSealed),
            ...credentialsControlTexts(simSealed),
          },
        ),
        (
          name: 'advisory_operator',
          v: advisory,
          actions: okActions,
          slots: recordSlots,
          allowed: <String>{
            ...credentialsAllowed(advisory),
            ...credentialsControlTexts(advisory),
          },
        ),
        (
          name: 'locked_operator',
          v: locked,
          actions: okActions,
          slots: recordSlots,
          allowed: <String>{
            ...credentialsAllowed(locked),
            ...credentialsControlTexts(locked),
          },
        ),
        (
          name: 'live_viewer',
          v: live,
          actions: noActions,
          slots: noSlots,
          allowed: credentialsAllowed(live),
        ),
      ]) {
    testWidgets('M9S02-14 all texts large font ${c.name}', (
      WidgetTester tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpCredentials(
        tester,
        overrides: credentialsOverrides(
          repo: FakeSettingsCredentialsRepository(
            credentials: (int call) => one(c.v),
          ),
          actions: c.actions(),
          slots: c.slots(),
          opener: RecordingLinkOpener(),
          clock: FixedClock(kGoldenNowUtc),
        ),
      );

      final Set<String> allowed = c.allowed;
      final List<String?> shown = tester
          .widgetList<Text>(find.byType(Text))
          .map((Text t) => t.data)
          .toList();
      expect(shown, isNotEmpty);
      for (final String? data in shown) {
        expect(data, isIn(allowed));
      }
      expect(find.byType(IconButton), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      expect(tester.takeException(), isNull);
      expect(find.text(SettingsLabels.retry), findsNothing); // ⓡ
    });
  }
}
