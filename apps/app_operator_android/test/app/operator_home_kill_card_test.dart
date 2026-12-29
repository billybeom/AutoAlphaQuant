// test/app/operator_home_kill_card_test.dart — 조립된 운영 앱의 홈 큰 카드가 켜진 킬스위치를 말한다(설계 13 §8 R465 · 리뷰 6차 M1-03).
//
// 🔴 지키는 것: 셸은 `ui_safety` 가 그린 글자를 받아야만 이 말을 할 수 있다(C-7) → 앱이 그 자리를 잇지 않으면 카드가 다시 «정상»이라고
//    말한다. 그래서 가짜 없이 실제 주입 목록 · 실 SQLite 로 본다.
// 이미 있는 시험: `operator_shell_test`(앱바 단추 → 상태 칩) · `ui_shell` `ops_home_kill_switch_test`(카드 모양 · 가짜 글자).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show CommandState, OperatingMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  testWidgets('🔴 꺼짐 = «정상» → 킬스위치를 켜면 홈 큰 카드가 엔진 글자로 바뀐다', (
    WidgetTester tester,
  ) async {
    final FakeClock clock = FakeClock(kst(2026, 12, 22, 9, 30));
    final Directory dir = tempLedgerDir();
    final LedgerFiles files = openFiles(dir, clock);
    addTearDown(files.close);
    files.sim.execute(
      'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
      <Object?>[
        OperatingMode.autoTrade.wire,
        clock.nowUtc().toIso8601String(),
        clock.nowUtc().toIso8601String(),
      ],
    );
    writeSimMode(files.sim, clock);
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'dev-1',
    );
    final ProviderContainer container = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AutoAlphaQuantOperatorApp(shell: true),
      ),
    );
    await tester.pump();
    final EngineBoot boot = (await tester.runAsync(
      () => bootEngine(files, clock: clock),
    ))!;
    rt.view.value = operatorViewOf(boot, files);
    Future<void> settle() async {
      for (int i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
    }

    Finder inCard(Finder f) =>
        find.descendant(of: find.byKey(const Key('h01-status')), matching: f);

    await settle();
    expect(inCard(find.text('정상')), findsOneWidget, reason: '전제 — 꺼짐');

    final CommandState state = (await tester.runAsync(
      () async =>
          (await container
                  .read(operatorCommandApiProvider)
                  .activateKillSwitch())
              .state,
    ))!;
    expect(state, CommandState.executed);
    // 읽기 창구의 1분 주기 다시 읽기(원장 갱신 훅 = 가짜 시간 밖 — `operator_shell_test` 와 같은 꼴).
    await tester.pump(const Duration(minutes: 1));
    await settle();

    expect(tester.takeException(), isNull);
    expect(inCard(find.textContaining('킬스위치 작동 중')), findsOneWidget);
    expect(inCard(find.text('정상')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });
}
