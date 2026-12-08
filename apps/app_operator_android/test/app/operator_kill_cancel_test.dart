// 🆕 R309(01 §8 미결 239) — 킬스위치 발동 → 실계좌 미체결 취소(설계 13 §8 R309) — 실 SQLite(실전 원장) · 가짜 브로커 · 망 · 키 0.
//
// 지키는 것: ① 폰 발동 = 실전 원장이면 계좌 브로커로 취소(모의 = 빈 묶음 그대로) ② 차단이 먼저 · 깨어남 한 번은 취소를 기다리지 않는다
// ③ 기록 확인 = 열린 미체결이 남았으면 깨어남을 먼저(원장을 브로커와 맞춘 뒤 판정 — 취소가 끝났는데 어긋남 P0 를 울리지 않는다).

import 'dart:async';
import 'dart:io';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show FakeOrderBroker;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, Row;

import '../engine/support.dart';
import 'kill_cancel_support.dart';

/// 🆕 R325 — 취소를 늘 거절하는 브로커.
class _RejectBroker extends FakeOrderBroker {
  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    cancelled.add(brokerOrderNo);
    return const BrokerRejected(code: '40580000', message: '취소 불가');
  }
}

/// 취소가 [gate] 를 기다리는 브로커.
class _SlowBroker extends FakeOrderBroker {
  final Completer<void> gate = Completer<void>();

  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    await gate.future;
    return super.cancel(brokerOrderNo);
  }
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late Directory dir;
  late Database live;
  late int wakes;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 23, 10, 2));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    live = writeLiveMode(dir, clock);
    wakes = 0;
  });
  tearDown(() {
    live.close();
    files.close();
  });

  OperatorRuntime rt({
    Map<String, OrderBroker> Function(RunMode mode)? brokers,
    Future<void> Function()? onWake,
    RunMode mode = RunMode.live,
  }) {
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'dev-1',
      trusted: FixedTrusted(clock),
      killBrokers: brokers,
    );
    r.view.value = OperatorView(
      db: mode == RunMode.live ? live : files.sim,
      flags: FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: mode,
        operatingMode: OperatingMode.autoTrade,
        configHash: 'cfg_test',
      ),
    );
    r.attachWake(() async {
      wakes++;
      await onWake?.call();
    });
    return r;
  }

  KillCancelReport? report(Database db) =>
      lastKillCancelReport(db, readKillSwitchRecord(db));

  test('🔴 실전 원장 발동 = 그 계좌 브로커로 미체결 취소 · 보고 «취소 접수»', () async {
    await submittedIntent(live, clock, no: '11');
    final FakeOrderBroker broker = FakeOrderBroker();
    final List<RunMode> asked = <RunMode>[];
    final OperatorRuntime r = rt(
      brokers: (RunMode m) {
        asked.add(m);
        return <String, OrderBroker>{'pension': broker};
      },
    );
    final CommandReceipt on = await OperatorCommandApi(r).activateKillSwitch();
    expect(on.state, CommandState.executed);
    expect(asked, <RunMode>[RunMode.live]);
    expect(broker.cancelled, <String>['2026-12-23:11']);
    expect(
      report(live)!.items.map((KillCancelItem i) => i.outcome),
      <KillCancelOutcome>[KillCancelOutcome.cancelled],
    );
    // 🆕 R325 — 다 접수 = 경보 0.
    expect(live.select('SELECT 1 FROM alert_event'), isEmpty);
  });

  test('모의 = 빈 묶음이면 취소 경로 없음 보고 그대로 · 묶음이 없는 조립도 같다', () async {
    await submittedIntent(
      files.sim,
      clock,
      no: '11',
      mode: RunMode.simInternal,
    );
    await OperatorCommandApi(rt(mode: RunMode.simInternal))
        .activateKillSwitch();
    expect(
      report(files.sim)!.items.map((KillCancelItem i) => (i.outcome, i.code)),
      <(KillCancelOutcome, String?)>[(KillCancelOutcome.failed, 'NO_BROKER')],
    );
    // 🆕 R325 — 모의 = 경로 없음이라도 경보 0(할 일이 다르다 · R178 Y3).
    expect(files.sim.select('SELECT 1 FROM alert_event'), isEmpty);
  });

  test('🔴 브로커 묶음을 만들다 던져도 차단은 선다(취소 경로 없음으로 보고)', () async {
    await submittedIntent(live, clock, no: '11');
    final OperatorRuntime r = rt(
      brokers: (RunMode _) => throw StateError('금고'),
    );
    final CommandReceipt on = await OperatorCommandApi(r).activateKillSwitch();
    expect(on.state, CommandState.executed);
    expect(killSwitchActive(readKillSwitchRecord(live)), isTrue);
    expect(report(live)!.items.single.code, 'NO_BROKER');
  });

  test('🆕 R325 실전 발동 · 취소 못 끝냄 = 킬스위치 P0 한 건 · 마지막 깨어남 때 이미 적혀 있다', () async {
    await submittedIntent(live, clock, no: '11');
    final List<int> atWake = <int>[];
    final OperatorRuntime r = rt(
      brokers: (_) => <String, OrderBroker>{'pension': _RejectBroker()},
      onWake: () async =>
          atWake.add(live.select('SELECT 1 FROM alert_event').length),
    );
    final CommandReceipt on = await OperatorCommandApi(r).activateKillSwitch();
    expect(on.state, CommandState.executed, reason: '접수증은 발동 그대로');
    await pumpEventQueue();
    expect(report(live)!.items.single.outcome, KillCancelOutcome.failed);
    expect(
      live
          .select('SELECT code, level, source FROM alert_event')
          .map((Row x) => x.values),
      <List<Object?>>[
        <Object?>[
          AlertCodes.killSwitchCancelIncomplete,
          'P0',
          kKillSwitchAlertSource,
        ],
      ],
    );
    expect(atWake, <int>[0, 1], reason: '차단 직후 1 · 취소 · 경보 뒤 1');
  });

  test('🔴 차단이 먼저 — 취소가 느려도 켜짐 · 깨어남은 기다리지 않고 · 끝나면 한 번 더', () async {
    await submittedIntent(live, clock, no: '11');
    final _SlowBroker broker = _SlowBroker();
    final OperatorRuntime r = rt(
      brokers: (_) => <String, OrderBroker>{'pension': broker},
    );
    bool done = false;
    final Future<CommandReceipt> f = OperatorCommandApi(r).activateKillSwitch()
      ..then((_) => done = true).ignore();
    await pumpEventQueue();
    expect(killSwitchActive(readKillSwitchRecord(live)), isTrue);
    expect((done, wakes, broker.cancelled.length), (false, 1, 0));
    broker.gate.complete();
    expect((await f).state, CommandState.executed);
    await pumpEventQueue();
    expect((wakes, broker.cancelled.length), (2, 1));
  });

  test('🔴 기록 확인 — 미체결이 남았으면 깨어남(원장 맞춤)을 먼저 · 맞춰졌으면 어긋남 P0 0', () async {
    final String intent = await submittedIntent(live, clock, no: '11');
    final OperatorRuntime r = rt(
      brokers: (_) => <String, OrderBroker>{'pension': FakeOrderBroker()},
      onWake: () async => live.execute(
        "UPDATE order_intents SET status = 'CANCELLED' WHERE intent_id = ?",
        <Object?>[intent],
      ),
    );
    final OperatorCommandApi api = OperatorCommandApi(r);
    await SqliteKillSwitchStore(
      live,
      clock: clock,
      trusted: FixedTrusted(clock),
    ).activate(atUtc: clock.nowUtc(), channel: 'app');
    final CommandReceipt yes = await api.confirmKillChecklist(killChecklistOk);
    expect(yes.state, CommandState.executed, reason: yes.stateLabel);
    expect(live.select('SELECT 1 FROM alert_event'), isEmpty);
    await pumpEventQueue();
    expect(wakes, 2, reason: '맞춤 1 + 확인 뒤 1');
  });

  test('🔴 맞춘 뒤에도 남았으면 = 어긋남 거부 + P0(그대로)', () async {
    await submittedIntent(live, clock, no: '11');
    final OperatorRuntime r = rt(
      brokers: (_) => <String, OrderBroker>{'pension': FakeOrderBroker()},
    );
    await SqliteKillSwitchStore(
      live,
      clock: clock,
      trusted: FixedTrusted(clock),
    ).activate(atUtc: clock.nowUtc(), channel: 'app');
    final CommandReceipt no = await OperatorCommandApi(r)
        .confirmKillChecklist(killChecklistOk);
    expect(no.rejectReasonCode, 'KILL_ACK_MISMATCH');
    expect(
      live.select('SELECT code FROM alert_event').single['code'],
      AlertCodes.killSwitchAckMismatch,
    );
  });

  test('기록 확인 — 남은 미체결 0 · 모의 = 미리 깨우지 않는다', () async {
    final OperatorRuntime r = rt();
    await SqliteKillSwitchStore(
      live,
      clock: clock,
      trusted: FixedTrusted(clock),
    ).activate(atUtc: clock.nowUtc(), channel: 'app');
    int before = -1;
    r.attachWake(() async {
      wakes++;
      before =
          live
                  .select(
                    "SELECT COUNT(*) AS n FROM decision_journal WHERE kind = 'KILL_SWITCH_CHECKLIST'",
                  )
                  .single['n']
              as int;
    });
    await OperatorCommandApi(r).confirmKillChecklist(killChecklistOk);
    await pumpEventQueue();
    expect((wakes, before), (1, 1), reason: '확인 뒤 깨어남 하나뿐');

    await submittedIntent(
      files.sim,
      clock,
      no: '12',
      mode: RunMode.simInternal,
    );
    wakes = 0;
    final OperatorRuntime sim = rt(mode: RunMode.simInternal);
    await SqliteKillSwitchStore(
      files.sim,
      clock: clock,
      trusted: FixedTrusted(clock),
    ).activate(atUtc: clock.nowUtc(), channel: 'app');
    int alertsAtWake = -1;
    sim.attachWake(() async {
      wakes++;
      alertsAtWake = files.sim.select('SELECT 1 FROM alert_event').length;
    });
    final CommandReceipt no = await OperatorCommandApi(sim)
        .confirmKillChecklist(killChecklistOk);
    await pumpEventQueue();
    expect(no.rejectReasonCode, 'KILL_ACK_MISMATCH');
    expect((wakes, alertsAtWake), (1, 1), reason: '모의 = 경보 뒤 깨어남 하나뿐');
  });
}
