// E11m-a — 회차 앞 명령 소비(설계 13 §8 R274 A5 · R272 Y6) — 실 SQLite · 가짜 핑 · 가짜 소비.
//
// 지키는 것: 소비 = 준비일 때만 · 회차 **앞** · 못 읽음 · 던짐 = 이 깨어남의 주문 잡을 막는 표식(다른 잡은 그대로) · 보고에 실린다.
// 🆕 R362(248 ⓐ) 명령만 당기기 `pullCommands` = 한 번 깨어난 엔진만 · 준비일 때만 · 회차 · 핑 0 · 던지지 않는다 · 집행 = changed.

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:data_sync/data_sync.dart'
    show CommandConsumeReport, CommandConsumeStop, CommandOpenFailure;
import 'package:domain_contracts/domain_contracts.dart' show OperatingMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_runtime/trading_runtime.dart' show JobOccurrence;

import 'support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late RecordingHeartbeat hb;
  late List<LedgerFiles> toClose;
  late List<String> seq;
  late List<JobContext> contexts;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 8, 30));
    hb = RecordingHeartbeat();
    toClose = <LedgerFiles>[];
    seq = <String>[];
    contexts = <JobContext>[];
  });
  tearDown(() {
    for (final LedgerFiles f in toClose) {
      f.close();
    }
  });

  OperatorEngine engine(CommandConsumeHook? hook) {
    final LedgerFiles f = openFiles(tempLedgerDir(), clock);
    toClose.add(f);
    return OperatorEngine(
      openFiles: () => f,
      calendars: calendars(),
      heartbeat: hb,
      clock: clock,
      runners: (JobContext c) {
        contexts.add(c);
        return <String, JobRunner>{
          for (final MapEntry<String, JobRunner> e in composeJobRunners(
            c,
          ).entries)
            e.key: (JobOccurrence o) {
              seq.add('run:${e.key}');
              return e.value(o);
            },
        };
      },
      commands: hook,
    );
  }

  Future<void> ready(OperatorEngine e) async {
    await e.wake(); // 원장을 연다.
    final DateTime now = clock.now;
    clock.now = now.subtract(const Duration(days: 10));
    writeSimMode(e.files!.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = now;
  }

  test('온보딩 전 = 소비 0(준비일 때만)', () async {
    int calls = 0;
    final OperatorEngine e = engine((EngineReady _) async {
      calls++;
      return null;
    });
    final EngineWakeReport r = await e.wake();
    expect(r.boot, isA<EngineOnboardingIncomplete>());
    expect((calls, r.commands, r.commandsError), (0, null, null));
  });

  test('🔴 준비 = 소비가 회차보다 먼저 · 당겨서 다 봄 = 막음 0 · 보고에 실림', () async {
    const CommandConsumeReport ok = CommandConsumeReport(
      pulled: 2,
      executed: 1,
    );
    late EngineReady seen;
    final OperatorEngine e = engine((EngineReady r) async {
      seen = r;
      seq.add('consume');
      return ok;
    });
    await ready(e);
    seq.clear();
    contexts.clear();
    final EngineWakeReport r = await e.wake();
    expect(seq.first, 'consume');
    expect(seq.where((String s) => s.startsWith('run:')), isNotEmpty);
    expect(identical(seen.db, e.files!.sim), isTrue);
    expect(
      (r.commands, r.ordersBlockedByCommands, contexts.single.commandsBlocked),
      (ok, false, false),
    );
  });

  test('🔴 리스는 쥐었는데 명령 표를 못 읽음 = 주문 잡 막음 표식 · 회차는 그대로 돈다', () async {
    final OperatorEngine e = engine(
      (EngineReady _) async => const CommandConsumeReport(
        stop: CommandConsumeStop.pullFailed,
        pullFailure: CommandOpenFailure.network,
      ),
    );
    await ready(e);
    contexts.clear();
    seq.clear();
    final EngineWakeReport r = await e.wake();
    expect(
      (r.ordersBlockedByCommands, contexts.single.commandsBlocked),
      (true, true),
    );
    expect(r.runs, isNotEmpty);
  });

  test('🔴 소비가 던짐 = 모름 쪽(막음 표식 · 보고에 던진 것) · 깨어남은 끝까지', () async {
    final OperatorEngine e = engine(
      (EngineReady _) async => throw StateError('consume'),
    );
    await ready(e);
    contexts.clear();
    final EngineWakeReport r = await e.wake();
    expect(r.commandsError, isA<StateError>());
    expect(
      (r.ordersBlockedByCommands, contexts.single.commandsBlocked),
      (true, true),
    );
    expect(r.runs, isNotEmpty);
  });

  test('소비 자리 아님(null 보고 · 갈고리 없음) = 막음 0', () async {
    for (final CommandConsumeHook? hook in <CommandConsumeHook?>[
      (EngineReady _) async => null,
      null,
    ]) {
      final OperatorEngine e = engine(hook);
      await ready(e);
      contexts.clear();
      final EngineWakeReport r = await e.wake();
      expect((r.commands, r.ordersBlockedByCommands), (null, false));
      expect(contexts.single.commandsBlocked, isFalse);
    }
  });

  group('🆕 R362(248 ⓐ) — 명령만 당기기', () {
    test('🔴 깨어난 적 없음 · 갈고리 없음 = 당김 0(원장 열기 · 시드 = 깨어남 몫)', () async {
      int calls = 0;
      final OperatorEngine e = engine((EngineReady _) async {
        calls++;
        return null;
      });
      final EngineCommandPull none = await e.pullCommands();
      expect(
        (none.boot, none.commands, none.changed, calls),
        (null, null, false, 0),
      );
      expect(e.files, isNull, reason: '원장을 열지 않았다');
      final OperatorEngine bare = engine(null);
      await ready(bare);
      expect((await bare.pullCommands()).boot, isNull);
    });

    test('🔴 원장은 열었는데 깨어남이 기동 판정 전에 실패 = 당김 0(시드 · 판정 = 깨어남 몫)', () async {
      int calls = 0;
      final LedgerFiles f = openFiles(tempLedgerDir(), clock);
      toClose.add(f);
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
      final OperatorEngine e = OperatorEngine(
        openFiles: () => f,
        calendars: calendars(),
        heartbeat: hb,
        clock: clock,
        ledgerOpened: () => throw StateError('opened'),
        commands: (EngineReady _) async {
          calls++;
          return null;
        },
      );
      await expectLater(e.wake(), throwsStateError);
      expect(e.files, isNotNull);
      final EngineCommandPull r = await e.pullCommands();
      expect((r.boot, calls), (null, 0));
    });

    test('온보딩 전 = 기동 판정만 · 소비 0', () async {
      int calls = 0;
      final OperatorEngine e = engine((EngineReady _) async {
        calls++;
        return null;
      });
      await e.wake();
      final EngineCommandPull r = await e.pullCommands();
      expect(r.boot, isA<EngineOnboardingIncomplete>());
      expect((r.commands, r.commandsError, calls), (null, null, 0));
    });

    test('🔴 준비 = 소비 한 번 · 회차 · 핑 0 · 집행 있음 = changed · 없음 = 그대로', () async {
      CommandConsumeReport report = const CommandConsumeReport(
        pulled: 1,
        executed: 1,
      );
      final OperatorEngine e = engine((EngineReady _) async {
        seq.add('consume');
        return report;
      });
      await ready(e);
      seq.clear();
      contexts.clear();
      final int pings = hb.pings.length;
      final EngineCommandPull r = await e.pullCommands();
      expect(seq, <String>['consume']);
      expect(contexts, isEmpty, reason: '회차 0');
      expect(hb.pings.length, pings, reason: '핑 0');
      expect(r.boot, isA<EngineReady>());
      expect((r.commands, r.changed), (report, true));
      report = const CommandConsumeReport(pulled: 1);
      expect((await e.pullCommands()).changed, isFalse);
    });

    test('🔴 소비가 던짐 = 보고에 던진 것 · 당김은 던지지 않는다 · 다음 깨어남 = 다시 당겨 판정', () async {
      bool boom = true;
      final OperatorEngine e = engine((EngineReady _) async {
        if (boom) throw StateError('consume');
        return null;
      });
      await ready(e);
      final EngineCommandPull r = await e.pullCommands();
      expect(r.commandsError, isA<StateError>());
      expect(r.changed, isFalse);
      boom = false;
      contexts.clear();
      final EngineWakeReport w = await e.wake();
      expect(
        (w.ordersBlockedByCommands, contexts.single.commandsBlocked),
        (false, false),
      );
    });
  });

  test('리스 거부 · 기기 없음 보고 = 주문 막음 0(주문 잡이 자기 리스 판정으로 막는다) · '
      '🆕 R458 리스 모름 = 낼 주문이 남은 시각이면 막음', () async {
    for (final (CommandConsumeReport report, bool blocks)
        in const <(CommandConsumeReport, bool)>[
          (CommandConsumeReport(stop: CommandConsumeStop.noDevice), false),
          (CommandConsumeReport(stop: CommandConsumeStop.noEpoch), false),
          (CommandConsumeReport(stop: CommandConsumeStop.leaseNotHeld), false),
          (CommandConsumeReport(stop: CommandConsumeStop.leaseUnknown), true),
          (
            CommandConsumeReport(
              stop: CommandConsumeStop.leaseUnknown,
              ordersAhead: false,
            ),
            false,
          ),
        ]) {
      final OperatorEngine e = engine((EngineReady _) async => report);
      await ready(e);
      contexts.clear();
      final EngineWakeReport r = await e.wake();
      expect(
        (r.ordersBlockedByCommands, contexts.single.commandsBlocked),
        (blocks, blocks),
        reason: '$report ${report.ordersAhead}',
      );
    }
  });
}
