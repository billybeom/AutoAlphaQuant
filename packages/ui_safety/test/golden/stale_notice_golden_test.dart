// test/golden/stale_notice_golden_test.dart — 값을 받은 뒤 새로 읽지 못한 안전 화면의 안내(설계 13 §8 R484) 골든 — M5-1 · M5-11(이름 2 × 밝음 · 어둠 = 4장).
//
// 🔴 최초 베이스라인만 이 파일 하나로 찍는다:
//      flutter test --update-goldens test/golden/stale_notice_golden_test.dart
// 🔴 프레임이 지키는 것: 안내가 값보다 위 · 값과 발동 단추는 그대로.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

import 'golden_support.dart';

/// 값 하나 뒤에 읽기 실패.
Stream<T> _thenFails<T>(T vm) {
  final StreamController<T> c = StreamController<T>();
  addTearDown(c.close);
  c
    ..add(vm)
    ..addError(StateError('시험'));
  return c.stream;
}

class _Repo implements KillSwitchGateRepository, HandoverRepository {
  @override
  Stream<KillSwitchScreenVm> watchKillSwitch() => _thenFails(
    singleFixture('m5/kill_switch_off.json', KillSwitchScreenVm.fromJson),
  );

  @override
  Stream<KillResumeGateVm> watchResumeGate() => const Stream.empty();

  @override
  Stream<HandoverWizardVm> watchWizard() => _thenFails(
    singleFixture(
      'm5/handover_wizard_commit_ready.json',
      HandoverWizardVm.fromJson,
    ),
  );
}

class _Links implements AppLinkOpener {
  @override
  void open(String link) {}
}

void main() {
  final _Repo repo = _Repo();
  for (final (String name, Widget screen) in <(String, Widget)>[
    ('m51_kill_switch_stale', const KillSwitchScreen()),
    ('m511_handover_stale', const HandoverWizardScreen()),
  ]) {
    for (final Brightness b in Brightness.values) {
      testWidgets('$name ${brightnessSuffix(b)}', (WidgetTester t) async {
        await pumpForGolden(
          t,
          ProviderScope(
            overrides: <Override>[
              safetyKillSwitchGateRepositoryProvider.overrideWithValue(repo),
              safetyHandoverRepositoryProvider.overrideWithValue(repo),
              safetyKillCommandApiProvider.overrideWithValue(
                UnimplementedCommandApi(),
              ),
              safetyActionsProvider.overrideWithValue(
                UnimplementedSafetyActions(),
              ),
              safetyLinkOpenerProvider.overrideWithValue(_Links()),
            ],
            child: screen,
          ),
          brightness: b,
          logicalSize: const Size(390, 844),
        );
        await t.pump();
        expect(find.byKey(const Key('safety-stale')), findsOneWidget);
        await expectGolden(name, b);
      });
    }
  }
}
