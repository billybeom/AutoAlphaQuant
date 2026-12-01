// 엔진 조립 뿌리(E11p3a · 설계 e11p-map Q0~Q8).
//
// 깨어날 때마다: 원장 열기(처음 한 번) → 기동 판정 → (준비면) 회차 판정 → runNow 회차를 예정 차례대로 하나씩.
// 🔴 깨어남은 플랫폼 호스트가 이미 한 줄로 세운다(`OperatorEngineHost` · 원장 단일 쓰기) — 여기서도 겹쳐 부르지 않는다.
// 🔴 원장을 못 열면 그 깨어남은 실패한다(호스트가 받아 재무장 · 다음 깨어남에 다시 연다) — 호스트 기동은 막지 않는다.
//    🆕 미결 275(설계 13 §8 R299) — 던지기 앞에 «원장을 열지 못했다»를 알린다(FGS BLOCKED · 화면) · sim · live · 깨어남의 어느 자리든 ·
//    알리기가 실패해도 거부는 거부다 · 둘 다 열리면 바로 «열렸다»(뒤 단계가 던져도 화면이 거부라고 하지 않게). 한 번도 시작하지 않은
//    원장 = 띄울 상태가 없다(기억한 알림까지 걷는다 — 풀린 거부가 남지 않게).
// 🔴 판정 · 문구는 엔진 몫 — 여기는 차례만 잇는다.
// 🆕 E11p3c-4(R102) — 깨어남 끝에 FGS 상태를 넘긴다(준비 = 엔진 재료 · 거부 = BLOCKED + 거부 코드 · 온보딩 미완 = 넘기지 않음).
// 🆕 E11m-a(설계 13 §8 R274) — 회차 **앞**에서 뷰어 명령을 한 번 소비한다(킬스위치가 같은 깨어남의 주문 잡보다 먼저) ·
//    리스는 쥐었는데 명령 표를 못 읽었으면(또는 소비가 던졌으면) 이 깨어남의 주문 잡은 실패로 남는다(`JobContext.commandsBlocked`).

import 'package:core_engine/core_engine.dart'
    show JobHeartbeat, OperationsConfig, WatchdogRemote;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeReport,
        MaintenanceWindowRunner,
        SqliteAlertSink,
        SqliteJobRunLog,
        SqliteMaintenanceWindowStore,
        WindowWakeReport,
        importSeedBundle,
        modeStartedAtUtc,
        seedBundleImported;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, LedgerFile, TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show FgsStatus, JobCalendars, JobOccurrence, JobRun, JobSpec, kJobTable;

import 'engine_boot.dart';
import 'fgs_status_source.dart' show fgsStatusForReady, fgsStatusForRejected;
import 'job_runners.dart';
import 'ledger_files.dart';
import 'system_clock.dart';
import 'wake_plan.dart';

/// 원장 묶음을 연다(처음 깨어날 때 한 번).
typedef LedgerFilesOpener = LedgerFiles Function();

/// 시드 자산 바이트(파일 이름 → gz 바이트 · 조립 = `rootBundle`).
typedef SeedAssets = Future<Map<String, List<int>>> Function();

/// FGS 상태를 받는 쪽(조립 = 호스트 `FgsPresenter.show` · 전이 때만 다시 띄운다).
typedef FgsSink = Future<void> Function(FgsStatus status);

/// 🆕 미결 275(R299) — 원장을 열지 못했다는 것을 받는 쪽(조립 = 호스트 FGS).
typedef LedgerRefusedSink = Future<void> Function(LedgerOpenRefused refused);

/// 🆕 E11m-a — 회차 앞 명령 소비 한 번(조립 = `command_wiring.dart` · null 반환 = 소비 자리 아님(모의 내부 · 플랫폼 밖) → 막음 0).
typedef CommandConsumeHook = Future<CommandConsumeReport?> Function(
  EngineReady ready,
);

/// 깨어남 한 번의 결과(시험 · 진단 — 정본 기록은 `job_run`).
class EngineWakeReport {
  /// 만든다.
  const EngineWakeReport({
    required this.boot,
    this.plan,
    this.runs = const [],
    this.window,
    this.windowError,
    this.commands,
    this.commandsError,
  });

  /// 기동 판정.
  final EngineBoot boot;

  /// 회차 계획(준비가 아니면 null).
  final WakePlan? plan;

  /// 돌린 회차 결과(차례대로).
  final List<JobRun<Object?>> runs;

  /// 🆕 E16t3b(R149 AA3) — 감시 유지보수 창 깨어남(건너뜀 = null).
  final WindowWakeReport? window;

  /// 🆕 E16t3b(R149 AA4) — 창 깨어남이 던진 것(회차는 막지 않는다 · 없음 = null).
  final Object? windowError;

  /// 🆕 E11m-a — 회차 앞 명령 소비(자리 아님 · 준비 아님 = null).
  final CommandConsumeReport? commands;

  /// 🆕 E11m-a — 소비가 던진 것(🔴 이 깨어남의 주문 잡 = 실패로 남김 · 없음 = null).
  final Object? commandsError;

  /// 🆕 E11m-a — 이 깨어남의 주문 잡을 막았나(명령 표를 못 읽음 · 소비가 던짐).
  bool get ordersBlockedByCommands =>
      commandsError != null || (commands?.blocksOrders ?? false);
}

/// operator 엔진.
class OperatorEngine {
  /// 만든다.
  OperatorEngine({
    required this._openFiles,
    required JobCalendars calendars,
    required this._heartbeat,
    this._clock = const SystemClock(),
    this._bootInputs = const BootInputs(),
    this._runners = _defaultRunners,
    this._specs = kJobTable,
    this._seed,
    this._fgs,
    this._ledgerRefused,
    this._ledgerOpened,
    this._fgsClear,
    this._watchdog,
    this._operations,
    this._commands,
  }) : _cals = calendars;

  /// 🆕 E11m-a(R274) — 회차 앞 명령 소비(없음 = 소비 0 · 막음 0).
  final CommandConsumeHook? _commands;

  final LedgerFilesOpener _openFiles;
  final JobCalendars _cals;
  final JobHeartbeat _heartbeat;
  final Clock _clock;
  final BootInputs _bootInputs;
  final JobRunnerFactory _runners;
  final List<JobSpec> _specs;
  final SeedAssets? _seed;
  final FgsSink? _fgs;

  /// 🆕 미결 275(R299) — 원장을 열지 못했을 때(없음 = 알림 0).
  final LedgerRefusedSink? _ledgerRefused;

  /// 🆕 미결 275(R299) — 이 깨어남이 원장을 다 열었을 때(있는 live 까지 · 없음 = 알림 0).
  final void Function()? _ledgerOpened;

  /// 🆕 미결 275(R299) — 띄울 상태가 없을 때(한 번도 시작하지 않은 원장 — 없음 = 걷기 0).
  final Future<void> Function()? _fgsClear;

  /// 🆕 E16t3b(R149 AA1) — 바깥 감시(창 재개 · 없음 = 창 깨어남 건너뜀).
  final WatchdogRemote? _watchdog;

  /// 🆕 E16t3b(R149 AA1) — 운영 설정(넘김 시간 · 없음 = 창 깨어남 건너뜀).
  final OperationsConfig? _operations;
  LedgerFiles? _files;

  static Map<String, JobRunner> _defaultRunners(JobContext c) =>
      composeJobRunners(c);

  /// 열린 원장(시험).
  LedgerFiles? get files => _files;

  /// 🔴 깨어남 한 건(플랫폼 `WakeHandler` 자리 — 깨어남 까닭은 판정에 쓰지 않는다: 늘 전 구간을 본다).
  Future<EngineWakeReport> wake({bool booting = false, String? bootId}) async {
    if (booting && bootId == null) {
      throw ArgumentError.notNull('bootId');
    }
    try {
      return await _wake(booting: booting, bootId: bootId);
    } on LedgerOpenRefused catch (refused) {
      await _quietly(() async => _ledgerRefused?.call(refused));
      rethrow;
    }
  }

  Future<EngineWakeReport> _wake({
    required bool booting,
    required String? bootId,
  }) async {
    final LedgerFiles files = _files ??= _openFiles();
    // 🆕 미결 295(R315) — 있어야 할 원장이 없으면 여기서 거부(«열렸다» 앞 · 시드도 싣지 않는다).
    final Database? live = files.liveForBoot();
    _ledgerOpened?.call();
    await _ensureSeed(<Database?>[files.sim, live]);
    final EngineBoot boot = await bootEngine(
      files,
      clock: _clock,
      inputs: _bootInputs,
    );
    final EngineReady ready;
    switch (boot) {
      case EngineOnboardingIncomplete():
        // 🔴 시작한 적 있는 원장이 «미완»으로 읽히면(모드 행 사라짐 등) 앞 경보를 걷지 않는다.
        if (neverStarted(files, clock: _clock)) {
          await _quietly(() async => _fgsClear?.call());
        }
        return EngineWakeReport(boot: boot);
      case EngineRejected():
        await _fgs?.call(fgsStatusForRejected(boot));
        return EngineWakeReport(boot: boot);
      case EngineReady():
        ready = boot;
    }
    // 🆕 E16t3b(R149 AA2 · AA4) — 감시 유지보수 창 깨어남(live · 감시 · 넘김 시간 있을 때만 · 실패 = 회차를 막지 않는다).
    WindowWakeReport? window;
    Object? windowError;
    final WatchdogRemote? watchdog = _watchdog;
    final Duration? overdue = _operations?.maintenanceOverdue;
    if (ready.file == LedgerFile.live && watchdog != null && overdue != null) {
      try {
        window = await MaintenanceWindowRunner(
          SqliteMaintenanceWindowStore(
            ready.db,
            trusted: _bootInputs.trusted,
            alerts: SqliteAlertSink(ready.db, clock: _clock),
          ),
          remote: watchdog,
        ).onWake(overdueAfter: overdue, booting: booting, bootId: bootId ?? '');
      } on Object catch (e) {
        windowError = e;
      }
    }
    // 🆕 E11m-a(R274 A5) — 회차 앞 명령 소비 · 🔴 던짐 = 모름 쪽(이 깨어남의 주문 잡 = 실패로 남김 · 다른 잡은 그대로).
    CommandConsumeReport? commands;
    Object? commandsError;
    final CommandConsumeHook? consume = _commands;
    if (consume != null) {
      try {
        commands = await consume(ready);
      } on Object catch (e) {
        commandsError = e;
      }
    }
    final bool commandsBlocked =
        commandsError != null || (commands?.blocksOrders ?? false);
    final SqliteJobRunLog log = SqliteJobRunLog(ready.db);
    final JobContext ctx = JobContext(
      db: ready.db,
      runMode: ready.runMode,
      operatingMode: ready.operatingMode,
      execPolicy: ready.execPolicy,
      calendars: _cals,
      heartbeat: _heartbeat,
      alerts: SqliteAlertSink(ready.db, clock: _clock),
      runLog: log,
      clock: _clock,
      deviceId: _bootInputs.deviceId,
      trusted: _bootInputs.trusted,
      operations: _operations,
      leaseRemote: _bootInputs.leaseRemote,
      commandsBlocked: commandsBlocked,
    );
    final Map<String, JobRunner> table = _runners(ctx);
    final WakePlan plan = planWake(
      nowUtc: _clock.nowUtc(),
      cals: _cals,
      specs: _specs,
      doneSessions: (String job, TradeDate from) =>
          log.doneSessions(job, from: from),
      notBeforeUtc: modeStartedAtUtc(ready.db),
    );
    final List<JobRun<Object?>> runs = <JobRun<Object?>>[];
    for (final JobOccurrence o in plan.runNow) {
      final JobRunner? run = table[o.spec.job];
      if (run == null) {
        // 표 대조 시험이 막는 자리 — 칸 없는 잡을 조용히 건너뛰지 않는다.
        throw StateError('실행기 표에 ${o.spec.job} 칸이 없다');
      }
      runs.add(await run(o));
    }
    // 🔴 회차가 끝난 뒤의 상태 — 상태를 못 만들면 이 깨어남이 실패한다(앞 문구를 «정상»으로 남겨 두지 않게 크게 드러낸다).
    await _fgs?.call(
      fgsStatusForReady(
        ready,
        calendars: _cals,
        clock: _clock,
        trusted: _bootInputs.trusted,
        // 🆕 리뷰 3차 H1-4(R261) — 표시 hold(이 기기 이전) 재료.
        deviceId: _bootInputs.deviceId,
      ),
    );
    return EngineWakeReport(
      boot: boot,
      plan: plan,
      runs: runs,
      window: window,
      windowError: windowError,
      commands: commands,
      commandsError: commandsError,
    );
  }

  // 🔴 알리기의 실패가 판정을 바꾸지 않게(거부는 거부 · 온보딩은 온보딩) — 다음 깨어남이 다시 알린다.
  static Future<void> _quietly(Future<void> Function() tell) async {
    try {
      await tell();
    } on Object {
      // 알림을 못 띄운 것뿐이다.
    }
  }

  /// 🆕 E11p3b-3(R93) — 시드 번들을 아직 안 실은 원장에 싣는다(멱등 · 자산은 필요할 때만 읽는다 · 실패 = 이 깨어남 실패).
  Future<void> _ensureSeed(List<Database?> dbs) async {
    final SeedAssets? seed = _seed;
    if (seed == null) return;
    Map<String, List<int>>? bytes;
    for (final Database? db in dbs) {
      if (db == null || seedBundleImported(db)) continue;
      bytes ??= await seed();
      importSeedBundle(
        db,
        bytes,
        importedAt: _clock.nowUtc().toUtc().toIso8601String(),
      );
    }
  }
}
