// test/golden/h01_kill_golden_test.dart — 킬스위치가 켜져 있는 동안의 H-01 큰 상태 카드(설계 13 §8 R465) 골든(이름 2 × 밝음 · 어둠 = 4장).
//
// 🔴 최초 베이스라인만 이 파일 하나로 찍는다:
//      flutter test --update-goldens test/golden/h01_kill_golden_test.dart
// 🔴 프레임이 지키는 것: 켜져 있으면 «정상» 카드가 아니다 · 낙폭 단계가 함께 나쁘면 둘 다 보인다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import '../kill_lead_fake.dart';
import '../shell_fakes.dart';
import 'golden_support.dart';

/// 킬스위치 글자 = 계약 픽스처(`m5/kill_switch_*`) 그대로.
SafetyState _on(int row) => safetyFixtureRow(row).copyWith(
  killSwitch: KillSwitchView(
    active: true,
    stateLabel: singleFixture(
      'm5/kill_switch_active_unrecorded.json',
      KillSwitchScreenVm.fromJson,
    ).stateLabel,
  ),
);

void main() {
  final HoldHomeInputs inputs = holdHomeInputs();
  for (final (String name, int row) in <(String, int)>[
    ('h01_kill_normal', 0),
    ('h01_kill_halted', 3),
  ]) {
    for (final Brightness b in Brightness.values) {
      testWidgets('$name ${brightnessSuffix(b)}', (WidgetTester tester) async {
        await pumpForGolden(
          tester,
          const OpsHome(),
          brightness: b,
          wrapApp: (Widget app) => ProviderScope(
            overrides: <Override>[
              ...holdHomeOverrides(
                inputs: inputs,
                safety: (int call) => one(_on(row)),
                opener: RecordingLinkOpener(),
              ),
              shellStatusLeadBuilderProvider.overrideWithValue(fakeKillLead),
            ],
            child: app,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(find.byKey(const Key('h01-status'))).dy,
          lessThan(kGoldenPhoneSize.height),
        );
        await expectGolden(name, b);
      });
    }
  }
}
