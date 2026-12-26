// 🆕 R437(설계 01 §8 미결 583 ⓓ · 13 §8 R106 AK6) — 확정 때 멈추지 못한 옛 모의 감시를 깨어남이 마저 멈춘다.
//
// 🔵 잡는 것: ① 전환 때 멈춤 실패 → 다음 깨어남에 멈춤 → 그 뒤 깨어남 = 바깥 호출 0 ② 또 실패 → 그다음 깨어남에 다시(남은 것만)
//    ③ 목록을 못 읽어도 회차는 돈다 · 다음에 다시 ④ 회차가 먼저 — 바깥 감시는 회차가 모두 끝난 뒤 ⑤ 모의 원장 · 감시 없음 ·
//    기동 거부(은퇴한 폰) = 호출 0 ⑥ 지금 모드 · 다른 실전 접두 · 앱이 모르는 접두 = 그대로 ⑦ 화면이 약속한 글과 같이 간다.
import 'dart:io';

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show FakeWatchdogRemote;
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart';

import 'support.dart';

/// 운영 폰의 모의 감시 여덟(온보딩이 만든 것과 같은 꼴).
final List<String> _sim = <String>[
  for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
    RunMode.simInternal,
    OperatingMode.autoTrade,
  ))
    s.slug,
]..sort();

final Exception _down = const FormatException('망 없음');

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late FakeWatchdogRemote remote;
  late Directory dir;
  late LedgerFiles f;

  /// 돈 회차 — (잡, 그때까지 바깥 감시를 부른 수).
  late List<(String, int)> jobs;

  setUp(() {
    jobs = <(String, int)>[];
    // 확정 = 2027-01-25(월) 12:05(절차서 18 §1).
    clock = FakeClock(kst(2027, 1, 25, 12, 5));
    remote = FakeWatchdogRemote(
      initial: <RemoteCheck>[
        for (final String s in _sim)
          RemoteCheck(slug: s, status: RemoteCheckStatus.up),
      ],
    );
    dir = tempLedgerDir();
    f = openFiles(dir, clock);
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
  });

  /// 늘 성공하는 회차(원장 · 바깥 0) — 돈 차례만 적는다.
  Map<String, JobRunner> stubJobs(JobContext c) => <String, JobRunner>{
    for (final JobSpec s in kJobTable)
      s.job: (JobOccurrence o) async {
        jobs.add((o.spec.job, remote.calls.length));
        return JobRun<Object?>(
          check: 'live-auto-${o.spec.job}',
          status: JobStatus.success,
          sessionDay: o.sessionDay,
          rid: 'r-${o.spec.job}',
          report: null,
          alerts: const <String>{},
          note: null,
          error: null,
          pingFailures: 0,
          runLogFailed: false,
        );
      },
  };

  OperatorEngine engine({bool withWatchdog = true, String? deviceId}) =>
      OperatorEngine(
        openFiles: () => f,
        calendars: calendars(),
        heartbeat: RecordingHeartbeat(),
        clock: clock,
        bootInputs: BootInputs(
          approvedOf: (Database _, RunMode m) => 1,
          deviceId: deviceId,
        ),
        runners: stubJobs,
        watchdog: withWatchdog ? remote : null,
      );

  /// 실물 전환 차례(새 체크 → 실전 커밋 → 옛 멈춤) — 커밋 몫 = 실전 원장의 모드 행.
  Future<SimToAutoSwitchResult> commit() => runSimToAutoSwitch(
    remote: remote,
    newSpecs: watchdogCheckSpecsFor(RunMode.live, OperatingMode.autoTrade),
    newPrefix: watchdogCheckPrefix(RunMode.live, OperatingMode.autoTrade),
    oldPrefix: watchdogCheckPrefix(
      RunMode.simInternal,
      OperatingMode.autoTrade,
    ),
    commit: () async {
      addTearDown(writeLiveMode(dir, clock).close);
      return const SimToAutoSwitchCommit.ok('D-LIVE', '실전으로 옮겼습니다.');
    },
    finish: () async {},
  );

  List<String> withStatus(RemoteCheckStatus s) =>
      remote.store.values
          .where((RemoteCheck c) => c.status == s)
          .map((RemoteCheck c) => c.slug)
          .toList()
        ..sort();

  /// 확정(12:05) 뒤 첫 깨어남이 도는 시각들.
  void at(int d, int h, int m) => clock.now = kst(2027, 1, d, h, m);

  test('🔴 전환 때 하나도 못 멈춤 → 다음 깨어남이 여덟을 멈춤 → 그 뒤 깨어남 = 바깥 호출 0', () async {
    expect(_sim, hasLength(8));
    remote.failOn[('pause', '*')] = _down;
    final SimToAutoSwitchResult r = await commit();
    expect(r.committed, isTrue);
    expect(r.pendingPauses, _sim);
    expect(r.headline, contains('다음 시작 때 다시 멈춥니다'));

    remote.failOn.clear();
    remote.calls.clear();
    final OperatorEngine e = engine();
    final EngineWakeReport w = await e.wake();
    expect((w.boot as EngineReady).file, LedgerFile.live);
    expect(w.oldPausesPending, isEmpty);
    expect(w.oldPausesError, isNull);
    expect(withStatus(RemoteCheckStatus.paused), _sim);
    expect(remote.calls, <String>[
      'checks',
      for (final String s in _sim) 'pause:$s:modeSwitchCommit',
    ]);

    remote.calls.clear();
    for (final (int d, int h, int m) in <(int, int, int)>[
      (25, 15, 45),
      (26, 7, 0),
      (26, 9, 10),
    ]) {
      at(d, h, m);
      expect((await e.wake()).oldPausesPending, isNull, reason: '$d일 $h:$m');
    }
    expect(remote.calls, isEmpty);
  });

  test('🔴 전환 때 목록조차 못 읽음 → 다음 깨어남이 멈춤', () async {
    remote.failOn[('checks', '*')] = _down;
    final SimToAutoSwitchResult r = await commit();
    expect((r.committed, r.oldChecksUnknown), (true, true));
    remote.failOn.clear();
    final EngineWakeReport w = await engine().wake();
    expect(w.oldPausesPending, isEmpty);
    expect(withStatus(RemoteCheckStatus.paused), _sim);
  });

  test('🔴 또 실패 → 그다음 깨어남이 남은 것만 다시', () async {
    remote.failOn[('pause', '*')] = _down;
    await commit();
    remote.failOn
      ..clear()
      ..[('pause', 'sim-auto-kr_order')] = _down;
    final OperatorEngine e = engine();
    EngineWakeReport w = await e.wake();
    expect(w.oldPausesPending, <String>['sim-auto-kr_order']);
    expect(w.plan, isNotNull);

    remote.failOn.clear();
    remote.calls.clear();
    at(25, 15, 45);
    w = await e.wake();
    expect(w.oldPausesPending, isEmpty);
    expect(remote.calls, <String>[
      'checks',
      'pause:sim-auto-kr_order:modeSwitchCommit',
    ]);
    remote.calls.clear();
    at(26, 7, 0);
    await e.wake();
    expect(remote.calls, isEmpty);
  });

  test('🔴 목록을 못 읽어도 깨어남은 끝까지 간다 · 다음 깨어남이 다시', () async {
    remote.failOn[('pause', '*')] = _down;
    await commit();
    remote.failOn
      ..clear()
      ..[('checks', '*')] = _down;
    final OperatorEngine e = engine();
    EngineWakeReport w = await e.wake();
    expect(w.oldPausesPending, isNull);
    expect(w.oldPausesError, same(_down));
    expect(w.plan, isNotNull);

    remote.failOn.clear();
    at(25, 15, 45);
    w = await e.wake();
    expect(w.oldPausesPending, isEmpty);
    expect(w.oldPausesError, isNull);
    expect(withStatus(RemoteCheckStatus.paused), _sim);
  });

  test('🔴 회차가 먼저 — 바깥 감시를 묻는 것은 그 깨어남의 회차가 모두 끝난 뒤', () async {
    remote.failOn[('pause', '*')] = _down;
    await commit();
    remote.calls.clear();
    at(26, 9, 10);
    await engine().wake();
    expect(jobs.map(((String, int) j) => j.$1), contains('kr_order'));
    expect(
      jobs.where(((String, int) j) => j.$2 > 0),
      isEmpty,
      reason: '회차보다 먼저 바깥에 물었다',
    );
    expect(remote.calls.first, 'checks');
  });

  test('전환 때 다 멈췄으면 첫 깨어남이 한 번만 묻고 끝(멈춤 호출 0)', () async {
    await commit();
    remote.calls.clear();
    final OperatorEngine e = engine();
    expect((await e.wake()).oldPausesPending, isEmpty);
    at(25, 15, 45);
    await e.wake();
    expect(remote.calls, <String>['checks']);
  });

  test('🔴 모의 원장 = 아무 일 없음 · 감시 없음 = 건너뜀', () async {
    final EngineWakeReport w = await engine().wake();
    expect((w.boot as EngineReady).file, LedgerFile.sim);
    expect((w.oldPausesPending, w.oldPausesError), (null, null));
    expect(remote.calls, isEmpty);
    expect(withStatus(RemoteCheckStatus.up), _sim);

    remote.failOn[('pause', '*')] = _down;
    await commit();
    final EngineWakeReport n = await engine(withWatchdog: false).wake();
    expect((n.boot as EngineReady).file, LedgerFile.live);
    expect((n.oldPausesPending, n.oldPausesError), (null, null));
  });

  test(
    '🔴 새 폰의 체크 = 그대로 — 지금 모드 · 다른 실전 접두 · 앱이 모르는 접두(훈련용 등)는 멈추지 않는다',
    () async {
      remote.failOn[('pause', '*')] = _down;
      await commit();
      remote.failOn.clear();
      const List<String> keep = <String>[
        'live-advisory-kr_order',
        'drill-sim-auto-kr_order',
        'drill-kr_order',
        'backup_age',
        'engine_alive',
      ];
      for (final String s in keep) {
        remote.store[s] = RemoteCheck(slug: s, status: RemoteCheckStatus.up);
      }
      remote.store['live-auto-kr_order'] = const RemoteCheck(
        slug: 'live-auto-kr_order',
        status: RemoteCheckStatus.up,
      );
      await engine().wake();
      expect(withStatus(RemoteCheckStatus.paused), _sim);
      expect(
        withStatus(RemoteCheckStatus.up),
        <String>[...keep, 'live-auto-kr_order']..sort(),
      );
    },
  );

  test('🔴 은퇴한 옛 폰(기동 거부 X1_DEMOTED) = 바깥 호출 0', () async {
    remote.failOn[('pause', '*')] = _down;
    await commit();
    remote.failOn.clear();
    final Database live = f.liveIfExists()!;
    live.execute(
      'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
      "VALUES ('mig-1', 'PLAN', 'OLD_DEVICE', 'dev-1', 1, 'd', '2027-01-25T04:00:00.000Z')",
    );
    int m = 0;
    for (final String s in <String>[
      'FREEZE',
      'ORDERS_CLEARED',
      'RECON_ZERO',
      'BACKUP_CHECKSUM',
      'DEMOTED',
    ]) {
      for (final String state in <String>['ENTERED', 'DONE']) {
        live.execute(
          'INSERT INTO migration_step (run_id, step, state, detail_json, at) VALUES (?, ?, ?, NULL, ?)',
          <Object?>[
            'mig-1',
            s,
            state,
            '2027-01-25T04:${(m++).toString().padLeft(2, '0')}:00.000Z',
          ],
        );
      }
    }
    remote.calls.clear();
    final EngineWakeReport w = await engine(deviceId: 'dev-1').wake();
    expect((w.boot as EngineRejected).triggered, contains('X1_DEMOTED'));
    expect(remote.calls, isEmpty);
    expect(withStatus(RemoteCheckStatus.up), _sim);
  });
}
