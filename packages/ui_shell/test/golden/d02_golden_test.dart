// test/golden/d02_golden_test.dart - D-02 runbook golden (2 names x light/dark = 4 PNG).
//
// --update-goldens targets this file only:
//   flutter test --update-goldens test/golden/d02_golden_test.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import '../shell_fakes.dart';
import 'golden_support.dart';

/// 카드로 묶어 길어졌다(844 → 1200) — 맨 아래 줄까지 한 장에 담는다.
const Size _kTallPhone = Size(390, 1200);

class _Flow {
  const _Flow({
    required this.name,
    required this.widget,
    required this.index,
    required this.runbook,
    required this.bottom,
    required this.head,
    required this.headTop,
    required this.steps,
  });

  final String name;
  final Widget widget;
  final RunbookIndexVm index;
  final RunbookVm runbook;
  final Key bottom;
  final Key head;

  /// 첫 조각의 위 끝 — 목록 = 카드 바깥 여백 6 + 안 여백 6 · 상세 = 0.
  final double headTop;
  final Future<void> Function(WidgetTester tester) steps;
}

void main() {
  final RunbookIndexVm index = singleFixture(
    FixturePaths.m8RunbookIndex,
    RunbookIndexVm.fromJson,
  );
  final RunbookVm hostLost = singleFixture(
    FixturePaths.m8RunbookHostLost,
    RunbookVm.fromJson,
  );

  final List<_Flow> flows = <_Flow>[
    _Flow(
      name: 'd02_list',
      widget: const RunbookList(),
      index: index,
      runbook: hostLost,
      bottom: const ValueKey<String>('d02-list-row-5'),
      head: const ValueKey<String>('d02-list-row-0'),
      headTop: 12,
      steps: (WidgetTester t) async {},
    ),
    _Flow(
      name: 'd02_detail',
      widget: const RunbookDetail(runbookId: 'host-lost'),
      index: index,
      runbook: hostLost,
      bottom: const Key('d02-notice'),
      head: const Key('d02-title'),
      headTop: 0,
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
          flow.widget,
          brightness: b,
          logicalSize: _kTallPhone,
          wrapApp: (Widget app) => ProviderScope(
            overrides: runbookOverrides(
              repo: FakeShellRunbookRepository(
                index: (int call) => one(flow.index),
                runbook: (int call) => one(flow.runbook),
                card: (int call) => const Stream<EmergencyCardVm>.empty(),
              ),
              slots: null,
              opener: RecordingLinkOpener(),
            ),
            child: app,
          ),
        );
        await tester.pump();
        await flow.steps(tester);
        await tester.pumpAndSettle();

        expect(
          tester.getBottomLeft(find.byKey(flow.bottom)).dy,
          lessThan(_kTallPhone.height),
        );
        expect(tester.getTopLeft(find.byKey(flow.head)).dy, flow.headTop);

        await expectGolden(flow.name, b);
      });
    }
  }
}
