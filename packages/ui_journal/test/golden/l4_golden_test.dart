// l4_golden_test.dart - L-4 LedgerEventForm golden tests(계약 v1.59 · 01 §67).

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_journal/journal_draft.dart';

import '../ledger_event_fakes.dart';
import 'golden_support.dart';

const Size _kTallPhone = Size(390, 1500);

class _Flow {
  const _Flow({required this.name, required this.path, required this.steps});

  final String name;
  final String path;
  final Future<void> Function(WidgetTester tester, LedgerEventFormVm vm) steps;
}

void main() {
  final List<_Flow> flows = <_Flow>[
    const _Flow(
      name: 'l4_distribution',
      path: FixturePaths.m6LedgerEventForm,
      steps: fillLedgerDistribution,
    ),
    _Flow(
      name: 'l4_blocked',
      path: FixturePaths.m6LedgerEventFormBlocked,
      steps: (WidgetTester t, LedgerEventFormVm vm) async {},
    ),
  ];

  for (final _Flow flow in flows) {
    for (final Brightness b in Brightness.values) {
      testWidgets('${flow.name} ${brightnessSuffix(b)}', (
        WidgetTester tester,
      ) async {
        final LedgerEventFormVm vm = ledgerEventForm(flow.path);
        await pumpForGolden(
          tester,
          const LedgerEventForm(),
          brightness: b,
          logicalSize: _kTallPhone,
          wrapApp: (Widget app) => ProviderScope(
            overrides: ledgerEventOverrides(
              repo: FakeLedgerEventRepository.of(vm),
              cmd: UnimplementedCommandApi(),
            ),
            child: app,
          ),
        );
        await tester.pump();
        await tester.pump();
        await flow.steps(tester, vm);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        expect(
          tester
              .getBottomLeft(find.byKey(const ValueKey<String>('l4-row-2')))
              .dy,
          lessThan(_kTallPhone.height),
        );
        expect(tester.getTopLeft(find.byKey(const Key('l4-asof'))).dy, 0.0);
        await expectGolden(flow.name, b);
      });
    }
  }
}
