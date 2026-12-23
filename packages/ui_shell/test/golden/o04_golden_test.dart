// test/golden/o04_golden_test.dart — O-04 온보딩 마무리 골든 (2 names x light/dark = 4 PNG).
//
// 🔴 --update-goldens targets this file only:
//      flutter test --update-goldens test/golden/o04_golden_test.dart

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
    required this.fixture,
    required this.bottom,
    required this.steps,
  });

  final String name;
  final OnboardingFinishVm fixture;
  final Key bottom;
  final Future<void> Function(WidgetTester tester) steps;
}

void main() {
  final OnboardingFinishVm autoDeclared = singleFixture(
    FixturePaths.m8OnboardingFinishAutoDeclared,
    OnboardingFinishVm.fromJson,
  );
  final OnboardingFinishVm advisory = singleFixture(
    FixturePaths.m8OnboardingFinishAdvisory,
    OnboardingFinishVm.fromJson,
  );

  final List<_Flow> flows = <_Flow>[
    _Flow(
      name: 'o04_auto',
      fixture: autoDeclared,
      bottom: const ValueKey<String>('o04-action-5'),
      steps: (WidgetTester t) async {},
    ),
    _Flow(
      name: 'o04_advisory',
      fixture: advisory,
      bottom: const ValueKey<String>('o04-link-5'),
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
          const OnboardingFinish(),
          brightness: b,
          logicalSize: _kTallPhone,
          wrapApp: (Widget app) => ProviderScope(
            overrides: finishOverrides(
              repo: FakeShellFinishRepository(
                finish: (int call) => one(flow.fixture),
              ),
              actions: UnimplementedSettingsActions(),
              slots: FakeShellSlotRecorder().build,
              opener: RecordingLinkOpener(),
            ),
            child: app,
          ),
        );
        await tester.pump();
        await flow.steps(tester);
        await tester.pumpAndSettle();

        // 위치 전제 둘
        expect(
          tester.getBottomLeft(find.byKey(flow.bottom)).dy,
          lessThan(_kTallPhone.height),
        );
        expect(
          tester.getTopLeft(find.byKey(const Key('o04-headline'))).dy,
          0.0,
        );

        await expectGolden(flow.name, b);
      });
    }
  }
}
