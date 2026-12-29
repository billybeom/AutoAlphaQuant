// 🆕 R465(L1-01) — 기동 판정 직후의 훅(`onBoot`) — 실 SQLite · 가짜 핑.
//
// 지키는 것: 깨어남마다 한 번 · 명령 소비와 회차 **앞** · 모든 판정에 · 원장을 열지 못하면 부르지 않음 · 🔴 훅이 있든 없든, 던지든
// 회차의 차례 · 횟수 · 결과는 같다.

import 'dart:io' show Directory;

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:data_sync/data_sync.dart' show CommandConsumeReport;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, OperatingMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:trading_runtime/trading_runtime.dart'
    show JobOccurrence, JobRun;

import 'support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late List<String> seq;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 8, 30));
    seq = <String>[];
  });

  OperatorEngine engine(LedgerFiles f, {void Function(EngineBoot b)? onBoot}) =>
      OperatorEngine(
        openFiles: () => f,
        calendars: calendars(),
        heartbeat: RecordingHeartbeat(),
        clock: clock,
        onBoot: onBoot,
        commands: (EngineReady _) async {
          seq.add('consume');
          return const CommandConsumeReport();
        },
        runners: (JobContext c) => <String, JobRunner>{
          for (final MapEntry<String, JobRunner> e in composeJobRunners(
            c,
          ).entries)
            e.key: (JobOccurrence o) {
              seq.add('run:${e.key}');
              return e.value(o);
            },
        },
      );

  /// 열흘 전에 모의를 시작한 원장(지금 돌릴 회차가 있다).
  LedgerFiles started() {
    final LedgerFiles f = openFiles(tempLedgerDir(), clock);
    final DateTime now = clock.now;
    clock.now = now.subtract(const Duration(days: 10));
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = now;
    return f;
  }

  /// 회차의 결과 — 돌린 차례 · 상태 · 원장에 남은 줄.
  Future<(List<String>, List<String>)> outcome(
    void Function(EngineBoot b)? onBoot,
  ) async {
    seq.clear();
    final LedgerFiles f = started();
    final EngineWakeReport r = await engine(f, onBoot: onBoot).wake();
    return (
      <String>[
        ...seq.where((String s) => s != 'boot'),
        for (final JobRun<Object?> x in r.runs) '${x.check} ${x.status.name}',
      ],
      <String>[
        for (final Row row in f.sim.select(
          'SELECT check_name, session_day, status FROM job_run ORDER BY rowid',
        ))
          row.values.join(' '),
      ],
    );
  }

  test('🔴 준비 = 명령 소비와 회차보다 먼저, 깨어남마다 한 번', () async {
    final List<EngineBoot> seen = <EngineBoot>[];
    final OperatorEngine e = engine(
      started(),
      onBoot: (EngineBoot b) {
        seen.add(b);
        seq.add('boot');
      },
    );
    final EngineWakeReport r = await e.wake();
    expect(seen.single, same(r.boot));
    expect(seq.take(2), <String>['boot', 'consume']);
    expect(seq.where((String s) => s.startsWith('run:')), isNotEmpty);
    await e.wake();
    expect(seen, hasLength(2));
  });

  test('온보딩 미완 · 기동 거부도 그 판정 그대로 받는다', () async {
    final List<EngineBoot> seen = <EngineBoot>[];
    final LedgerFiles fresh = openFiles(tempLedgerDir(), clock);
    await engine(fresh, onBoot: seen.add).wake();
    expect(seen.single, isA<EngineOnboardingIncomplete>());

    final LedgerFiles f = started();
    final Database live = writeLiveMode(Directory(f.directory), clock);
    addTearDown(live.close);
    seen.clear();
    await engine(f, onBoot: seen.add).wake();
    expect(seen.single, isA<EngineRejected>());
  });

  test('원장을 열지 못하면 부르지 않는다', () async {
    int calls = 0;
    final OperatorEngine e = OperatorEngine(
      openFiles: () =>
          throw LedgerOpenRefused(LedgerFile.sim, StateError('시험')),
      calendars: calendars(),
      heartbeat: RecordingHeartbeat(),
      clock: clock,
      onBoot: (_) => calls++,
    );
    await expectLater(e.wake(), throwsA(isA<LedgerOpenRefused>()));
    expect(calls, 0);
  });

  test('🔴 훅이 있든 없든, 던지든 회차의 차례 · 횟수 · 결과가 같다', () async {
    final (List<String>, List<String>) without = await outcome(null);
    expect(without.$1, isNotEmpty);
    int calls = 0;
    final (List<String>, List<String>) withHook = await outcome((_) => calls++);
    final (List<String>, List<String>) thrown = await outcome((_) {
      calls++;
      throw StateError('화면 상태를 못 세움');
    });
    expect(calls, 2);
    expect(withHook.$1, without.$1);
    expect(withHook.$2, without.$2);
    expect(thrown.$1, without.$1);
    expect(thrown.$2, without.$2);
  });
}
