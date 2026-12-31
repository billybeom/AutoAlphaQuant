// test/golden/m9s02_golden_test.dart -- M9 S02 credentials golden (7 names x light/dark = 14 PNG).
//
// --update-goldens targets this file only:
//   flutter test --update-goldens test/golden/m9s02_golden_test.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_settings/ui_settings.dart';

import '../settings_fakes.dart';
import 'golden_support.dart';

const Size _kM9s02Tall = Size(390, 960);

/// SIM scenes: the change button (or the open change place) makes the cards taller.
const Size _kM9s02Sim = Size(390, 1240);

/// Four cards, one of them with an answer.
const Size _kM9s02Answer = Size(390, 1400);

class _Flow {
  const _Flow({
    required this.name,
    required this.vm,
    required this.bottom,
    required this.head,
    required this.steps,
    this.size = _kM9s02Tall,
    this.answer,
  });

  final String name;
  final CredentialListVm vm;
  final Key bottom;
  final Key head;
  final Future<void> Function(WidgetTester tester) steps;
  final Size size;

  /// What a pressed button comes back with (null = this scene presses none).
  final ActionResult? answer;
}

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
  final CredentialListVm simPension = singleFixture(
    FixturePaths.m9CredentialsSimPension,
    CredentialListVm.fromJson,
  );
  final List<ActionResult> results = listFixture(
    FixturePaths.m9CredentialActionResults,
    ActionResult.fromJson,
  ).rows;
  final CredentialListVm advisory = singleFixture(
    FixturePaths.m9CredentialsAdvisory,
    CredentialListVm.fromJson,
  );
  final CredentialListVm locked = singleFixture(
    FixturePaths.m9CredentialsLocked,
    CredentialListVm.fromJson,
  );

  final List<_Flow> flows = <_Flow>[
    _Flow(
      name: 'm9s02_live',
      vm: live,
      bottom: const Key('m9s02-asof'),
      head: const ValueKey<String>('m9s02-card-0'),
      steps: (WidgetTester t) async {},
    ),
    _Flow(
      name: 'm9s02_sim_sealed',
      size: _kM9s02Sim,
      vm: simSealed,
      bottom: const Key('m9s02-asof'),
      head: const Key('m9s02-notice'),
      steps: (WidgetTester t) async {},
    ),
    // Contract v1.67: two cards on one account (warn lines, WATCH).
    _Flow(
      name: 'm9s02_sim_same_account',
      size: _kM9s02Sim,
      vm: simSame,
      bottom: const Key('m9s02-asof'),
      head: const Key('m9s02-notice'),
      steps: (WidgetTester t) async {},
    ),
    // Contract v1.67: the change place of card 0 is open.
    _Flow(
      name: 'm9s02_change_open',
      size: _kM9s02Sim,
      vm: simSealed,
      bottom: const Key('m9s02-asof'),
      head: const Key('m9s02-notice'),
      steps: (WidgetTester t) async {
        await t.tap(find.byKey(const ValueKey<String>('m9s02-change-0')));
        await t.pump();
      },
    ),
    // R483: the third card was refused — the answer stands under its button.
    _Flow(
      name: 'm9s02_answer_in_card',
      size: _kM9s02Answer,
      vm: simPension,
      answer: results[4],
      bottom: const Key('m9s02-asof'),
      head: const Key('m9s02-notice'),
      steps: (WidgetTester t) async {
        await t.tap(find.byKey(const ValueKey<String>('m9s02-verify-2')));
        await t.pump();
      },
    ),
    _Flow(
      name: 'm9s02_advisory',
      vm: advisory,
      bottom: const Key('m9s02-asof'),
      head: const ValueKey<String>('m9s02-card-0'),
      steps: (WidgetTester t) async {},
    ),
    _Flow(
      name: 'm9s02_locked',
      vm: locked,
      bottom: const Key('m9s02-asof'),
      head: const Key('m9s02-locked'),
      steps: (WidgetTester t) async {},
    ),
  ];

  for (final _Flow flow in flows) {
    for (final Brightness b in Brightness.values) {
      testWidgets('${flow.name} ${brightnessSuffix(b)}', (
        WidgetTester tester,
      ) async {
        await pumpForGolden(
          tester,
          const Credentials(),
          brightness: b,
          logicalSize: flow.size,
          wrapApp: (Widget app) => ProviderScope(
            overrides: credentialsOverrides(
              repo: FakeSettingsCredentialsRepository(
                credentials: (int call) => one(flow.vm),
              ),
              actions: FakeSettingsActions(
                result: (int call) => Future<ActionResult>.value(flow.answer!),
              ),
              slots: FakeSettingsSlotRecorder().build,
              opener: RecordingLinkOpener(),
              clock: FixedClock(kGoldenNowUtc),
            ),
            child: app,
          ),
        );
        await tester.pump();
        await flow.steps(tester);
        await tester.pumpAndSettle();

        expect(
          tester.getBottomLeft(find.byKey(flow.bottom)).dy,
          lessThan(flow.size.height),
        );
        expect(tester.getTopLeft(find.byKey(flow.head)).dy, 0.0);

        await expectGolden(flow.name, b);
      });
    }
  }
}
