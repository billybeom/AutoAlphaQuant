// E11p3a 엔진 조립 뿌리 시험(설계 e11p-map Q0 · Q4 · Q5 · Q7) — 실 SQLite · 가짜 핑.

import 'dart:io';

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:core_engine/core_engine.dart'
    show JobRunEntry, JobRunStatus, kSaf405;
import 'package:data_sync/data_sync.dart'
    show SeedFile, SqliteJobRunLog, kSeedFiles, seedBundleImported;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, TradeDate, UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:trading_runtime/trading_runtime.dart'
    show FgsStatus, JobOccurrence, JobRun, JobStatus, buildFgsNotice;

import 'support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late RecordingHeartbeat hb;
  late int opened;
  late List<LedgerFiles> toClose;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 8, 30));
    dir = tempLedgerDir();
    hb = RecordingHeartbeat();
    opened = 0;
    toClose = <LedgerFiles>[];
  });
  tearDown(() {
    for (final LedgerFiles f in toClose) {
      f.close();
    }
  });

  LedgerFiles open() {
    opened++;
    final LedgerFiles f = openFiles(dir, clock);
    toClose.add(f);
    return f;
  }

  /// 모드를 열흘 앞서 커밋한다(첫 회차 하한이 지금 회차를 가리지 않게).
  void commitEarly(OperatorEngine e) {
    final DateTime now = clock.now;
    clock.now = now.subtract(const Duration(days: 10));
    writeSimMode(e.files!.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = now;
  }

  OperatorEngine engine({JobRunnerFactory? runners}) => OperatorEngine(
    openFiles: open,
    calendars: calendars(),
    heartbeat: hb,
    clock: clock,
    runners: runners ?? composeJobRunners,
  );

  test('온보딩 전 = 잡 0 · 핑 0 · job_run 0(실측 폰이 경보를 내지 않는다)', () async {
    final OperatorEngine e = engine();
    final EngineWakeReport r = await e.wake();
    expect(r.boot, isA<EngineOnboardingIncomplete>());
    expect(r.plan, isNull);
    expect(r.runs, isEmpty);
    expect(hb.pings, isEmpty);
    expect(
      e.files!.sim.select('SELECT COUNT(*) AS n FROM job_run').first['n'],
      0,
    );
  });

  test('🔴 준비 = runNow 회차를 예정 차례대로 하나씩 · p3a 는 전부 미조립 FAILED', () async {
    final OperatorEngine e = engine();
    await e.wake(); // 원장을 연다.
    commitEarly(e);
    final EngineWakeReport r = await e.wake();
    expect(r.boot, isA<EngineReady>());
    final List<JobOccurrence> want = r.plan!.runNow;
    expect(want, isNotEmpty);
    expect(r.runs.map((JobRun<Object?> x) => x.check), <String>[
      for (final JobOccurrence o in want) 'sim-auto-${o.spec.job}',
    ]);
    for (final JobRun<Object?> x in r.runs) {
      expect(x.status, JobStatus.failed, reason: x.check);
      expect(x.error, isA<JobNotAssembled>());
    }
    final SqliteJobRunLog log = SqliteJobRunLog(e.files!.sim);
    for (final JobOccurrence o in want) {
      expect(
        log.entriesOf(o.spec.job).single.status,
        JobRunStatus.failed,
        reason: o.spec.job,
      );
    }
  });

  test('실패 회차는 «돈» 이 아니다 — 늦은 끝 안이면 다음 깨어남에 다시(엔진 규칙)', () async {
    final OperatorEngine e = engine();
    await e.wake();
    commitEarly(e);
    final int first = (await e.wake()).runs.length;
    clock.now = clock.now.add(const Duration(minutes: 10));
    final EngineWakeReport again = await e.wake();
    expect(again.runs.length, first);
  });

  test(
    '🔴 R471(I2-N2) — 잡이 도는 날이 아닌 `job_run` 한 줄은 빼고 나머지 회차를 돌린다 · 한 번만 알린다',
    () async {
      final OperatorEngine e = engine();
      await e.wake();
      commitEarly(e);
      final Database db = e.files!.sim;
      // 토요일(11-28)로 적힌 마감 확인 한 줄.
      await SqliteJobRunLog(db).record(
        JobRunEntry(
          rid: 'stray-1',
          checkName: 'sim-auto-kr_order_close',
          sessionDay: const TradeDate('2026-11-28'),
          startedAtUtc: kst(2026, 11, 28, 0, 0),
          finishedAtUtc: kst(2026, 11, 28, 0, 0),
          status: JobRunStatus.holiday,
        ),
      );
      List<String> said() => <String>[
        for (final Row r in db.select(
          'SELECT source, code FROM alert_event ORDER BY raised_at',
        ))
          '${r['source']} ${r['code']}',
      ];

      final EngineWakeReport r = await e.wake();
      expect(r.plan!.stray, <(String, TradeDate)>[
        ('kr_order_close', const TradeDate('2026-11-28')),
      ]);
      expect(r.runs, hasLength(r.plan!.runNow.length));
      expect(
        r.runs.map((JobRun<Object?> x) => x.check),
        contains('sim-auto-daily_reconcile'),
      );
      const String line = 'sim-auto-kr_order_close WATCHDOG_LATE';
      expect(said().where((String s) => s == line), hasLength(1));

      // 다음 날에도 회차는 돌고 같은 말을 되풀이하지 않는다.
      clock.now = kst(2026, 12, 2, 7, 10);
      final EngineWakeReport next = await e.wake();
      expect(next.plan!.stray, hasLength(1));
      expect(next.runs, isNotEmpty);
      expect(said().where((String s) => s == line), hasLength(1));
    },
  );

  test('🔴 R471(I2-N3) — 앞 잡이 오래 걸려 늦은 끝을 넘긴 회차는 돌리지 않고 «놓침»으로 남긴다', () async {
    final List<String> ran = <String>[];
    final OperatorEngine e = engine(
      runners: (JobContext c) => <String, JobRunner>{
        for (final MapEntry<String, JobRunner>(:String key, :JobRunner value)
            in composeJobRunners(c).entries)
          key: (JobOccurrence o) {
            // 첫 잡이 09:06 까지 걸렸다 — 대사 · 계절 판정의 늦은 끝(09:05)이 지났다.
            if (ran.isEmpty) clock.now = kst(2026, 12, 1, 9, 6);
            ran.add(key);
            return value(o);
          },
      },
    );
    await e.wake();
    commitEarly(e);
    final EngineWakeReport r = await e.wake();
    expect(ran, isNot(contains('daily_reconcile')));
    expect(ran, isNot(contains('seasonal_a')));
    expect(ran, containsAll(<String>['us_data', 'monthly_rebalance']));
    expect(r.plan!.runNow.map((JobOccurrence o) => o.spec.job), ran);
    expect(r.runs, hasLength(ran.length));
    expect(
      r.plan!.missed.map((JobOccurrence o) => '$o'),
      containsAll(<String>[
        'daily_reconcile@2026-12-01',
        'seasonal_a@2026-12-01',
      ]),
    );
    final SqliteJobRunLog log = SqliteJobRunLog(e.files!.sim);
    expect(log.entriesOf('daily_reconcile'), isEmpty);
  });

  test('🔴 원장은 처음 한 번만 연다 · 열기 실패 = 그 깨어남 실패 → 다음에 다시', () async {
    int calls = 0;
    final OperatorEngine e = OperatorEngine(
      openFiles: () {
        calls++;
        if (calls == 1) throw const FileSystemException('잠김');
        return open();
      },
      calendars: calendars(),
      heartbeat: hb,
      clock: clock,
    );
    await expectLater(e.wake(), throwsA(isA<FileSystemException>()));
    await e.wake();
    await e.wake();
    expect(calls, 2);
    expect(opened, 1);
  });

  test('🔴 표에 칸이 없는 잡 = StateError(조용히 건너뛰지 않는다)', () async {
    final OperatorEngine e = engine(
      runners: (JobContext c) => <String, JobRunner>{},
    );
    await e.wake();
    commitEarly(e);
    await expectLater(e.wake(), throwsA(isA<StateError>()));
  });

  test('🔴 기동 거부(live · 승인 원천 없음) = 잡 0 · 핑 0', () async {
    final OperatorEngine e = engine();
    await e.wake();
    commitEarly(e);
    final Database live = writeLiveMode(dir, clock);
    addTearDown(live.close);
    final EngineWakeReport r = await e.wake();
    expect((r.boot as EngineRejected).triggered, <String>[kSaf405]);
    expect(r.runs, isEmpty);
    expect(hb.pings, isEmpty);
  });

  test('🔴 모드 시작 앞 회차는 돌리지 않는다(첫 회차 하한)', () async {
    final OperatorEngine e = engine();
    await e.wake();
    // 모드를 08:25 에 커밋 — 그 앞 회차(07:00 대사 · 07:30 us_data · 08:00 계절 · 월말)는 돌지 않는다.
    clock.now = kst(2026, 12, 1, 8, 25);
    writeSimMode(e.files!.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = kst(2026, 12, 1, 8, 30);
    final EngineWakeReport r = await e.wake();
    expect(r.boot, isA<EngineReady>());
    expect(r.runs, isEmpty);
    expect(r.plan!.runNow, isEmpty);
  });

  group('FGS 상태(R102)', () {
    late List<FgsStatus> shown;

    OperatorEngine withFgs() => OperatorEngine(
      openFiles: open,
      calendars: calendars(),
      heartbeat: hb,
      clock: clock,
      fgs: (FgsStatus s) async => shown.add(s),
    );

    setUp(() => shown = <FgsStatus>[]);

    test('🔴 온보딩 전 = 띄우지 않는다', () async {
      await withFgs().wake();
      expect(shown, isEmpty);
    });

    test('🔴 준비 = 회차가 끝난 뒤 한 번 · 엔진 재료', () async {
      final OperatorEngine e = withFgs();
      await e.wake();
      commitEarly(e);
      final EngineWakeReport r = await e.wake();
      expect(r.boot, isA<EngineReady>());
      expect(shown, hasLength(1));
      expect(buildFgsNotice(shown.single).text, isNotEmpty);
    });

    test('🔴 기동 거부 = BLOCKED · 거부 코드(앞의 «정상»이 남지 않는다)', () async {
      final OperatorEngine e = withFgs();
      await e.wake();
      commitEarly(e);
      await e.wake();
      final Database live = writeLiveMode(dir, clock);
      addTearDown(live.close);
      await e.wake();
      expect(shown, hasLength(2));
      expect(shown.last.level, UiLevel.blocked);
      expect(shown.last.headline, kSaf405);
    });
  });

  test('🔴 시드 = 아직 안 실은 원장에만 · 자산은 필요할 때만 읽는다', () async {
    int loads = 0;
    final OperatorEngine e = OperatorEngine(
      openFiles: open,
      calendars: calendars(),
      heartbeat: hb,
      clock: clock,
      seed: () async {
        loads++;
        return <String, List<int>>{
          for (final SeedFile f in kSeedFiles)
            f.fileName: File(
              '../../packages/data_sync/assets/seed/${f.fileName}',
            ).readAsBytesSync(),
        };
      },
    );
    await e.wake();
    expect(loads, 1);
    expect(seedBundleImported(e.files!.sim), true);
    await e.wake();
    expect(loads, 1);
    // 🆕 R299 — 있는 live 원장에도 싣는다(모의 것이 이미 실렸어도).
    writeLiveMode(dir, clock).close();
    await e.wake();
    expect(loads, 2);
    expect(seedBundleImported(e.files!.liveIfExists()!), true);
  });

  test('🔴 시드 자산을 못 읽으면 그 깨어남 실패(지어내지 않는다) · 다음에 다시', () async {
    bool fail = true;
    final OperatorEngine e = OperatorEngine(
      openFiles: open,
      calendars: calendars(),
      heartbeat: hb,
      clock: clock,
      seed: () async {
        if (fail) throw StateError('자산 없음');
        return <String, List<int>>{
          for (final SeedFile f in kSeedFiles)
            f.fileName: File(
              '../../packages/data_sync/assets/seed/${f.fileName}',
            ).readAsBytesSync(),
        };
      },
    );
    await expectLater(e.wake(), throwsStateError);
    fail = false;
    await e.wake();
    expect(seedBundleImported(e.files!.sim), true);
  });
}
