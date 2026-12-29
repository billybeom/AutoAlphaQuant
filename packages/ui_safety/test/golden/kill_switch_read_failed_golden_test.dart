// test/golden/kill_switch_read_failed_golden_test.dart — 상태를 읽지 못했을 때의 비상 단추(설계 13 §8 R465) 골든 — 셸 자리 · M5-1(이름 2 × 밝음 · 어둠 = 4장).
//
// 🔴 최초 베이스라인만 이 파일 하나로 찍는다:
//      flutter test --update-goldens test/golden/kill_switch_read_failed_golden_test.dart
// 🔴 프레임이 지키는 것: 읽기 실패에도 발동 단추가 있다 · 발동에 확인 대화 0.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

import 'golden_support.dart';

class _Unreadable implements KillSwitchGateRepository {
  @override
  Stream<KillSwitchScreenVm> watchKillSwitch() =>
      Stream<KillSwitchScreenVm>.error(StateError('시험'));

  @override
  Stream<KillResumeGateVm> watchResumeGate() => const Stream.empty();
}

class _Links implements AppLinkOpener {
  @override
  void open(String link) {}
}

Widget _scope(Widget child) => ProviderScope(
  overrides: <Override>[
    safetyKillSwitchGateRepositoryProvider.overrideWithValue(_Unreadable()),
    safetyKillCommandApiProvider.overrideWithValue(UnimplementedCommandApi()),
    safetyLinkOpenerProvider.overrideWithValue(_Links()),
  ],
  child: child,
);

void main() {
  for (final Brightness b in Brightness.values) {
    testWidgets('KS 자리 읽기 실패 · ${brightnessSuffix(b)}', (WidgetTester t) async {
      await pumpForGolden(
        t,
        _scope(
          Scaffold(
            appBar: AppBar(
              title: const Text('홈'),
              actions: const <Widget>[KillSwitchSlot()],
            ),
          ),
        ),
        brightness: b,
        logicalSize: const Size(390, 120),
      );
      await t.pump();
      expect(find.byKey(const Key('ks-slot-activate')), findsOneWidget);
      await expectGolden('ks_slot_kill_switch_read_failed', b);
    });

    testWidgets('M5-1 읽기 실패 · ${brightnessSuffix(b)}', (WidgetTester t) async {
      await pumpForGolden(
        t,
        _scope(const KillSwitchScreen()),
        brightness: b,
        logicalSize: const Size(390, 844),
      );
      await t.pump();
      expect(find.byKey(const Key('m51-activate')), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await expectGolden('m51_kill_switch_read_failed', b);
    });
  }
}
