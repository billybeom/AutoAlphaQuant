// test/onboarding_finish_kept_test.dart - R16f O-04 kept pledge slot (a passed
// pledge slot stays until the screen is left, other slots leave). ASCII only.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'golden/golden_support.dart';
import 'shell_fakes.dart';

const String kBefore = 'slot before';
const String kResult = 'slot result';

// A slot that holds its result text only in its own State, like the real slot.
class StateSlot extends StatefulWidget {
  const StateSlot(this.slotId, {super.key});

  final String slotId;

  @override
  State<StateSlot> createState() => _StateSlotState();
}

class _StateSlotState extends State<StateSlot> {
  String _text = kBefore;

  @override
  Widget build(BuildContext context) => TextButton(
    key: ValueKey<String>('state-slot-${widget.slotId}'),
    onPressed: () => setState(() => _text = kResult),
    child: Text(_text),
  );
}

// Every stage keeps its texts, only stage [index] gets the state and the slot.
OnboardingFinishVm stageAt(
  OnboardingFinishVm vm,
  int index,
  StepState state,
  String? slotId,
) => vm.copyWith(
  stages: <OnboardingFinishStage>[
    for (final (int k, OnboardingFinishStage s) in vm.stages.indexed)
      k == index
          ? s.copyWith(state: state, slotId: slotId, gate: null)
          : s.copyWith(slotId: null),
  ],
);

typedef Kept = ({
  StreamController<OnboardingFinishVm> vms,
  ProviderContainer container,
});

Kept keptOf({required ShellSlotBuilder? slots}) {
  final StreamController<OnboardingFinishVm> vms =
      StreamController<OnboardingFinishVm>.broadcast();
  addTearDown(() => unawaited(vms.close()));
  final ProviderContainer container = ProviderContainer(
    overrides: finishOverrides(
      repo: FakeShellFinishRepository(finish: (int call) => vms.stream),
      actions: null,
      slots: slots,
      opener: RecordingLinkOpener(),
    ),
  );
  addTearDown(container.dispose);
  return (vms: vms, container: container);
}

Future<void> pumpBody(WidgetTester tester, Kept k, Widget body) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: k.container,
      child: MaterialApp(home: Scaffold(body: body)),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> show(WidgetTester tester, Kept k, OnboardingFinishVm vm) async {
  k.vms.add(vm);
  await tester.pump();
  await tester.pump();
}

Future<void> tapSlot(WidgetTester tester, String slotId) async {
  await tester.tap(find.byKey(ValueKey<String>('state-slot-$slotId')));
  await tester.pump();
}

Finder slotAt(int index) => find.byKey(ValueKey<String>('o04-slot-$index'));

Finder slotIn(int index) => find.descendant(
  of: find.byKey(ValueKey<String>('o04-stage-$index')),
  matching: find.byType(StateSlot),
);

void main() {
  const String pledge = OnboardingSlotIds.pledgeWrite;
  const String bio = OnboardingSlotIds.biometricSign;
  final OnboardingFinishVm auto = singleFixture(
    FixturePaths.m8OnboardingFinishAuto,
    OnboardingFinishVm.fromJson,
  );
  final OnboardingFinishVm done = singleFixture(
    FixturePaths.m8OnboardingFinishDone,
    OnboardingFinishVm.fromJson,
  );
  final OnboardingFinishVm open = stageAt(
    auto,
    1,
    StepState.notStarted,
    pledge,
  );
  final OnboardingFinishVm passed = stageAt(auto, 1, StepState.verified, null);

  // -- KP-01: the passed pledge slot stays, same State, result text shown --
  testWidgets('KP-01 passed pledge slot stays', (WidgetTester tester) async {
    expect(auto.stages, hasLength(6)); // pre
    expect(auto.stages[1].slotId, pledge); // pre
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await tapSlot(tester, pledge);
    final State<StatefulWidget> before = tester.state(find.byType(StateSlot));
    await show(tester, k, passed);
    expect(tester.state(find.byType(StateSlot)), same(before));
    expect(find.text(kResult), findsOneWidget);
    expect(slotAt(1), findsOneWidget);
    expect(slotIn(1), findsOneWidget);
    expect(
      shownTexts(tester, find.byKey(const ValueKey<String>('o04-stage-1'))),
      <String?>[...stageTexts(passed.stages[1]), kResult],
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-02: every other slot leaves when its stage passes --
  for (final c in <({String name, int index, String slotId})>[
    (name: 'biometric', index: 2, slotId: OnboardingSlotIds.biometricSign),
    (name: 'selftest', index: 3, slotId: OnboardingSlotIds.selftestRun),
    (name: 'recovery', index: 4, slotId: OnboardingSlotIds.recoveryChecksum),
  ]) {
    testWidgets('KP-02 other slot leaves ${c.name}', (
      WidgetTester tester,
    ) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(
        tester,
        k,
        stageAt(auto, c.index, StepState.notStarted, c.slotId),
      );
      expect(slotIn(c.index), findsOneWidget); // pre
      await show(tester, k, stageAt(auto, c.index, StepState.verified, null));
      expect(slotAt(c.index), findsNothing);
      expect(find.byType(StateSlot), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-03: already passed when the screen opens = no slot --
  testWidgets('KP-03 passed on entry no slot', (WidgetTester tester) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, passed);
    expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);
    expect(find.byType(StateSlot), findsNothing);
    await show(tester, k, passed.copyWith(headline: '${passed.headline} '));
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-04: the slot went away without a pass = not kept, not even later --
  for (final c in <({String name, StepState state})>[
    (name: 'notStarted', state: StepState.notStarted),
    (name: 'inProgress', state: StepState.inProgress),
    (name: 'failed', state: StepState.failed),
    (name: 'expired', state: StepState.expired),
  ]) {
    testWidgets('KP-04 slot gone without pass ${c.name}', (
      WidgetTester tester,
    ) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(tester, k, open);
      expect(slotIn(1), findsOneWidget); // pre
      await show(tester, k, stageAt(auto, 1, c.state, null));
      expect(find.byType(StateSlot), findsNothing);
      await show(tester, k, passed);
      expect(find.byType(StateSlot), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-05: opened again = the received slot once, passed again = kept --
  testWidgets('KP-05 opened again and passed again', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(slotIn(1), findsOneWidget);
    await show(tester, k, open);
    expect(find.byType(StateSlot), findsOneWidget);
    expect(slotIn(1), findsOneWidget);
    await tapSlot(tester, pledge);
    await show(tester, k, passed);
    expect(find.byType(StateSlot), findsOneWidget);
    expect(find.text(kResult), findsOneWidget);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-06: the pass is undone = not drawn, a later pass does not bring it --
  for (final c in <({String name, StepState state})>[
    (name: 'notStarted', state: StepState.notStarted),
    (name: 'failed', state: StepState.failed),
    (name: 'expired', state: StepState.expired),
  ]) {
    testWidgets('KP-06 pass undone ${c.name}', (WidgetTester tester) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(tester, k, open);
      await show(tester, k, passed);
      expect(slotIn(1), findsOneWidget); // pre
      await show(tester, k, stageAt(auto, 1, c.state, null));
      expect(find.byType(StateSlot), findsNothing);
      await show(tester, k, passed);
      expect(find.byType(StateSlot), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-07: a fresh list and the finished list keep it until the screen is
  // left --
  testWidgets('KP-07 fresh list and finished list keep it', (
    WidgetTester tester,
  ) async {
    expect(done.stages[1].state, StepState.verified); // pre
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await tapSlot(tester, pledge);
    final State<StatefulWidget> before = tester.state(find.byType(StateSlot));
    await show(tester, k, passed);
    await show(tester, k, passed.copyWith(headline: '${passed.headline} '));
    expect(find.text(kResult), findsOneWidget);
    await show(tester, k, done);
    expect(find.byKey(const Key('o04-done')), findsOneWidget);
    expect(find.text(kResult), findsOneWidget);
    expect(tester.state(find.byType(StateSlot)), same(before));
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-08: left and opened again = no slot --
  testWidgets('KP-08 left and opened again no slot', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(slotIn(1), findsOneWidget); // pre
    await pumpBody(tester, k, const SizedBox.shrink());
    await pumpBody(tester, k, const OnboardingFinish());
    expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-09: no slot builder = no slot, no error --
  testWidgets('KP-09 builder null no slot', (WidgetTester tester) async {
    final Kept k = keptOf(slots: null);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);
    expect(slotAt(1), findsNothing);
    expect(tester.takeException(), isNull);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-10: the pledge slot at any other stage stays there only --
  for (final c in <({String name, int index})>[
    (name: 'first', index: 0),
    (name: 'fourth', index: 3),
    (name: 'last', index: 5),
  ]) {
    testWidgets('KP-10 pledge slot at another stage ${c.name}', (
      WidgetTester tester,
    ) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(
        tester,
        k,
        stageAt(auto, c.index, StepState.inProgress, pledge),
      );
      await show(tester, k, stageAt(auto, c.index, StepState.verified, null));
      expect(slotIn(c.index), findsOneWidget);
      expect(find.byType(StateSlot), findsOneWidget);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-11: the next stage opens in the same list, both slots are drawn --
  testWidgets('KP-11 next stage slot opens beside it', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await tapSlot(tester, pledge);
    await show(tester, k, stageAt(passed, 2, StepState.notStarted, bio));
    expect(
      find.descendant(of: slotAt(1), matching: find.text(kResult)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: slotAt(2), matching: find.text(kBefore)),
      findsOneWidget,
    );
    expect(find.byType(StateSlot), findsNWidgets(2));
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-12: another slot at that stage drops the kept one --
  testWidgets('KP-12 another slot at the stage drops it', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(slotIn(1), findsOneWidget); // pre
    await show(tester, k, stageAt(auto, 1, StepState.verified, bio));
    expect(
      find.byKey(const ValueKey<String>('state-slot-$bio')),
      findsOneWidget,
    );
    await show(tester, k, passed);
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-13: the kept slot sits under the stage texts, not above them --
  testWidgets('KP-13 kept slot under the stage texts', (
    WidgetTester tester,
  ) async {
    expect(auto.stages[0].lines, isNotEmpty); // pre
    final OnboardingFinishVm first = stageAt(auto, 0, StepState.verified, null);
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, stageAt(auto, 0, StepState.inProgress, pledge));
    await show(tester, k, first);
    expect(
      shownTexts(tester, find.byKey(const ValueKey<String>('o04-stage-0'))),
      <String?>[...stageTexts(first.stages[0]), kBefore],
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-14: a shorter list before the full list is no error --
  testWidgets('KP-14 shorter list then full list', (WidgetTester tester) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(
      tester,
      k,
      auto.copyWith(stages: <OnboardingFinishStage>[auto.stages.first]),
    );
    await show(tester, k, passed);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey<String>('o04-stage-5')), findsOneWidget);
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });
}
