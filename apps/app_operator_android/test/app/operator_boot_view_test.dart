// 🆕 R465(L1-01) — 앱이 새로 뜬 뒤 첫 회차가 **도는 동안**의 화면 상태 — 실 SQLite · 실 엔진 · 실 킬스위치 저장소.
//
// 🔴 재현: 화면 상태가 첫 깨어남의 맨 끝에서만 섰다 → 그 사이(주문 회차 포함) 화면은 뼈대뿐이고 킬스위치를 누를 수 없었다.
// 지키는 것: 화면 상태 = 회차 앞에 선다 · 읽기 모델 올리기 = 끝에서 한 번 · 이미 서 있던 화면 상태는 먼저 바꾸지 않는다.

import 'dart:async';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_runtime/trading_runtime.dart' show JobOccurrence;

import '../engine/support.dart';
import 'kill_cancel_support.dart' show FixedTrusted;

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late OperatorRuntime rt;
  late int pushes;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 8, 30));
    files = openFiles(tempLedgerDir(), clock);
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: _dev,
      trusted: FixedTrusted(clock),
    );
    pushes = 0;
    rt.attachReadModelPush(() async => pushes++);
  });

  /// 열흘 전에 모의를 시작했다(지금 돌릴 회차가 있다).
  void start() {
    final DateTime now = clock.now;
    clock.now = now.subtract(const Duration(days: 10));
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = now;
  }

  bool killed() => files.sim
      .select(
        'SELECT 1 FROM kill_switch_state WHERE activated_at IS NOT NULL AND cleared_at IS NULL',
      )
      .isNotEmpty;

  test('🔴 첫 회차가 도는 동안 화면 상태가 서 있고 킬스위치가 눌린다 · 올리기는 끝에서 한 번', () async {
    start();
    final Completer<void> entered = Completer<void>();
    final Completer<void> gate = Completer<void>();
    int finished = 0;
    final OperatorEngine engine = OperatorEngine(
      openFiles: () => files,
      calendars: calendars(),
      heartbeat: RecordingHeartbeat(),
      clock: clock,
      onBoot: rt.onBoot,
      runners: (JobContext c) => <String, JobRunner>{
        for (final MapEntry<String, JobRunner> e in composeJobRunners(
          c,
        ).entries)
          e.key: (JobOccurrence o) async {
            if (!entered.isCompleted) entered.complete();
            await gate.future;
            finished++;
            return e.value(o);
          },
      },
    );
    late final Future<void> first;
    int asked = 0;
    // 호스트의 줄 세우기 — 누른 뒤의 깨어남은 이 회차가 끝난 뒤에 온다.
    rt.attachWake(() {
      asked++;
      return first;
    });
    first = () async {
      rt.onWake(await engine.wake());
    }();
    await entered.future;

    expect(finished, 0, reason: '아직 첫 잡이 도는 중이다');
    final OperatorView? shown = rt.view.value;
    expect(shown, isNotNull, reason: '셸이 설 재료');
    expect(shown!.db, same(files.sim));
    expect(shown.flags.runMode, RunMode.simInternal);
    expect(pushes, 0);

    final CommandReceipt on = await OperatorCommandApi(rt).activateKillSwitch();
    expect(on.state, CommandState.executed, reason: on.stateLabel);
    expect(killed(), isTrue, reason: '회차가 끝나기 전에 이미 켜졌다');
    expect((finished, asked, pushes), (0, 1, 0));

    gate.complete();
    await first;
    await pumpEventQueue();
    expect(finished, isPositive);
    expect(pushes, 1);
    expect(killed(), isTrue);
  });

  group('실행 묶음', () {
    Future<EngineBoot> boot() async => (await OperatorEngine(
      openFiles: () => files,
      calendars: calendars(),
      heartbeat: RecordingHeartbeat(),
      clock: clock,
    ).wake()).boot;

    test('온보딩 미완 = 화면 상태 없음 그대로', () async {
      rt.onBoot(await boot());
      expect(rt.view.value, isNull);
    });

    test('🔴 이미 서 있던 화면 상태는 회차가 끝날 때까지 그대로 · 올리기 0', () async {
      start();
      final EngineBoot b = await boot();
      rt.onBoot(b);
      final OperatorView? first = rt.view.value;
      expect(first, isNotNull);
      int told = 0;
      rt.view.addListener(() => told++);
      rt.onBoot(b);
      await pumpEventQueue();
      expect(rt.view.value, same(first));
      expect((told, pushes), (0, 0));
    });
  });
}
