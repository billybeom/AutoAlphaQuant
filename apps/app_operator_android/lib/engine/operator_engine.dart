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
// 🆕 R362(01 §8 미결 248 ⓐ) — 깨어남 사이 명령만 당기는 길([OperatorEngine.pullCommands] · 회차 · 감시 창 · FGS 0 · 주기 = 플랫폼).
// 🆕 R362(01 §8 미결 414) — 기동 거부가 X1 DEMOTED 이고 이 기기가 8단계(서비스 종료)를 끝냈으면 = 은퇴 → 플랫폼에 알람 · FGS 를
//    내리라고 알린다(`retire` · 판정 = data_sync 이전 저널 · 다시 연 프로세스에서도 첫 깨어남이 다시 내린다).
// 🆕 미결 294 ⓐ(설계 13 §8 R369) — 원장 거부 밖의 던짐(시드 · 기동 판정 · 회차 계획 · 상태 만들기 · 띄우기)도 던지기 앞에 알린다
//    (`wakeFailed` · 원장이 열렸나 · 이번 판정이 말한 모드) — FGS 가 앞 문구를 지금 상태처럼 말하지 않게 · 알리기가 실패해도 던짐은 그대로.
// 🆕 R437(01 §8 미결 583 ⓓ · 13 §8 R106 AK6) — 깨어남의 맨 끝(회차 · 상태 띄우기 뒤)에 확정 때 멈추지 못한 옛 모의 감시를 마저 멈춘다
//    (실전 원장 · 감시가 있을 때만 · 다 멈춘 것을 한 번 확인하면 이 프로세스에서는 더 묻지 않는다 · 실패 = 다음 깨어남에 다시).
// 🆕 R465(13 §8 · 리뷰 6차 L1-01) — 기동 판정 직후 한 번 알린다(`onBoot`) — 새 프로세스의 첫 깨어남이 주문 회차여도 화면이 그 앞에 선다 ·
//    회차의 차례 · 횟수 · 결과는 그대로다(던져도 깨어남은 간다).

import 'package:core_engine/core_engine.dart'
    show
        AlertSink,
        JobHeartbeat,
        OperationsConfig,
        WatchdogRemote,
        pauseLeftoverSimChecks,
        watchdogCheckName,
        watchdogCheckPrefix;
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
import 'package:data_sync/data_sync.dart' show MigrationBootCodes;
import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, Clock, LedgerFile, OperatingMode, RunMode, TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show FgsStatus, JobCalendars, JobOccurrence, JobRun, JobSpec, kJobTable;

import 'engine_boot.dart';
import 'fgs_status_source.dart'
    show WakeFailure, fgsStatusForReady, fgsStatusForRejected;
import 'job_runners.dart';
import 'lease_wiring.dart' show operatorLeaseGate;
import 'ledger_files.dart';
import 'system_clock.dart';
import 'wake_plan.dart';
import 'x1_wiring.dart' show X1Wiring;

/// 원장 묶음을 연다(처음 깨어날 때 한 번).
typedef LedgerFilesOpener = LedgerFiles Function();

/// 시드 자산 바이트(파일 이름 → gz 바이트 · 조립 = `rootBundle`).
typedef SeedAssets = Future<Map<String, List<int>>> Function();

/// FGS 상태를 받는 쪽(조립 = 호스트 `FgsPresenter.show` · 전이 때만 다시 띄운다).
typedef FgsSink = Future<void> Function(FgsStatus status);

/// 🆕 미결 275(R299) — 원장을 열지 못했다는 것을 받는 쪽(조립 = 호스트 FGS).
typedef LedgerRefusedSink = Future<void> Function(LedgerOpenRefused refused);

/// 🆕 미결 294 ⓐ(R369) — 깨어남이 끝까지 가지 못했다는 것을 받는 쪽(원장 거부는 [LedgerRefusedSink] · 조립 = 호스트 FGS).
typedef WakeFailedSink = Future<void> Function(WakeFailure failure);

/// 🆕 E11m-a — 회차 앞 명령 소비 한 번(조립 = `command_wiring.dart` · null 반환 = 소비 자리 아님(모의 내부 · 플랫폼 밖) → 막음 0).
typedef CommandConsumeHook = Future<CommandConsumeReport?> Function(
  EngineReady ready,
);

/// 🆕 R362(248 ⓐ) — 명령만 당긴 한 번의 결과(시험 · 진단).
class EngineCommandPull {
  /// 만든다.
  const EngineCommandPull({this.boot, this.commands, this.commandsError});

  /// 기동 판정(당기지 않음 = null — 갈고리 없음 · 이 엔진이 아직 깨어나지 않음 · 원장을 열지 못함).
  final EngineBoot? boot;

  /// 소비 보고(준비 아님 · 소비 자리 아님 = null).
  final CommandConsumeReport? commands;

  /// 소비가 던진 것(없음 = null · 🔵 주문 잡은 깨어남이 다시 당겨 판정한다 — 이 길은 회차를 돌리지 않는다).
  final Object? commandsError;

  /// 받은 명령이 원장을 바꿨나(집행) — 플랫폼이 깨어남 한 번을 잇는다(FGS · 화면 · push).
  bool get changed => (commands?.executed ?? 0) > 0;
}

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
    this.retired = false,
    this.oldPausesPending,
    this.oldPausesError,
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

  /// 🆕 R362(414) — 은퇴(X1 DEMOTED ∧ 8단계 끝)라 플랫폼에 알람 · FGS 내리기를 알렸나.
  final bool retired;

  /// 🆕 R437(583 ⓓ) — 이 깨어남이 멈추지 못하고 남긴 옛 모의 감시(묻지 않았거나 목록을 못 읽음 = null · 빈 목록 = 다 멈춤).
  final List<String>? oldPausesPending;

  /// 🆕 R437(583 ⓓ) — 옛 모의 감시의 목록을 읽다 던진 것(회차 · 주문은 막지 않는다 · 없음 = null).
  final Object? oldPausesError;

  /// 🆕 E11m-a — 이 깨어남의 주문 잡을 막았나(명령 표를 못 읽음 · 소비가 던짐).
  bool get ordersBlockedByCommands =>
      commandsError != null || (commands?.blocksOrders ?? false);
}

/// 🆕 미결 294 ⓐ(R369) — 깨어남 한 번이 간 데까지(깨어날 때마다 새로).
class _WakeProgress {
  bool opened = false;
  ({RunMode run, OperatingMode op})? mode;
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
    this._wakeFailed,
    this._ledgerOpened,
    this._onBoot,
    this._fgsClear,
    this._watchdog,
    this._operations,
    this._commands,
    this._retire,
  }) : _cals = calendars;

  /// 🆕 R362(414) — 은퇴한 기기의 알람 · FGS 내리기(조립 = 플랫폼 호스트 `retire` · 없음 = 알림 0).
  final Future<void> Function()? _retire;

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

  /// 🆕 미결 294 ⓐ(R369) — 깨어남이 원장 거부 밖의 까닭으로 던졌을 때(없음 = 알림 0).
  final WakeFailedSink? _wakeFailed;

  /// 🆕 미결 275(R299) — 이 깨어남이 원장을 다 열었을 때(있는 live 까지 · 없음 = 알림 0).
  final void Function()? _ledgerOpened;

  /// 🆕 R465(L1-01) — 기동 판정이 나온 직후 · 명령 소비와 회차 **앞**에 한 번(화면 상태 먼저 세우기 · 모든 판정 · 던져도 깨어남은 그대로 ·
  /// 없음 = 부름 0).
  final void Function(EngineBoot boot)? _onBoot;

  /// 🆕 미결 275(R299) — 띄울 상태가 없을 때(한 번도 시작하지 않은 원장 — 없음 = 걷기 0).
  final Future<void> Function()? _fgsClear;

  /// 🆕 E16t3b(R149 AA1) — 바깥 감시(창 재개 · 🆕 R437 옛 모의 감시 멈춤 · 없음 = 둘 다 건너뜀).
  final WatchdogRemote? _watchdog;

  /// 🆕 E16t3b(R149 AA1) — 운영 설정(넘김 시간 · 없음 = 창 깨어남 건너뜀).
  final OperationsConfig? _operations;
  LedgerFiles? _files;

  /// 🆕 R362 — 이 엔진이 기동 판정까지 간 적이 있나(명령만 당기기 = 그 뒤에만 · 원장 열기 · 시드 = 깨어남 몫).
  bool _booted = false;

  /// 🆕 R437(583 ⓓ) — 옛 모의 감시가 다 멈춘 것을 이 엔진(= 앱 프로세스)이 한 번 확인했나 — 그 뒤로는 바깥에 묻지 않는다.
  /// 🔵 원장에 적지 않는다 — 바깥 상태가 정본이라 앱이 새로 뜰 때 목록을 한 번 읽는 것으로 충분하다(R106 AK6 «원격 상태에서 다시 계산»).
  bool _oldPausesSettled = false;

  static Map<String, JobRunner> _defaultRunners(JobContext c) =>
      composeJobRunners(c);

  /// 열린 원장(시험).
  LedgerFiles? get files => _files;

  /// 🔴 깨어남 한 건(플랫폼 `WakeHandler` 자리 — 깨어남 까닭은 판정에 쓰지 않는다: 늘 전 구간을 본다).
  Future<EngineWakeReport> wake({bool booting = false, String? bootId}) async {
    if (booting && bootId == null) {
      throw ArgumentError.notNull('bootId');
    }
    final _WakeProgress at = _WakeProgress();
    try {
      return await _wake(at, booting: booting, bootId: bootId);
    } on LedgerOpenRefused catch (refused) {
      await _quietly(() async => _ledgerRefused?.call(refused));
      rethrow;
    } on Object {
      await _quietly(
        () async => _wakeFailed?.call(
          WakeFailure(ledgerOpened: at.opened, mode: at.mode),
        ),
      );
      rethrow;
    }
  }

  Future<EngineWakeReport> _wake(
    _WakeProgress at, {
    required bool booting,
    required String? bootId,
  }) async {
    final LedgerFiles files = _files ??= _openFiles();
    // 🆕 미결 295(R315) — 있어야 할 원장이 없으면 여기서 거부(«열렸다» 앞 · 시드도 싣지 않는다).
    final Database? live = files.liveForBoot();
    at.opened = true;
    _ledgerOpened?.call();
    await _ensureSeed(<Database?>[files.sim, live]);
    final EngineBoot boot = await bootEngine(
      files,
      clock: _clock,
      inputs: _bootInputs,
    );
    _booted = true;
    // 🆕 R465 — 화면 상태를 먼저 세운다(첫 회차가 도는 동안에도 킬스위치를 누를 수 있게) · 실패 = 끝의 [EngineWakeReport] 가 세운다.
    await _quietly(() async => _onBoot?.call(boot));
    final EngineReady ready;
    switch (boot) {
      case EngineOnboardingIncomplete():
        // 🔴 시작한 적 있는 원장이 «미완»으로 읽히면(모드 행 사라짐 등) 앞 경보를 걷지 않는다.
        if (neverStarted(files, clock: _clock)) {
          await _quietly(() async => _fgsClear?.call());
        }
        return EngineWakeReport(boot: boot);
      case EngineRejected():
        at.mode = (run: boot.runMode, op: boot.operatingMode);
        await _fgs?.call(fgsStatusForRejected(boot));
        // 🆕 R362(414) — 은퇴면 알람 · FGS 를 내린다(실패 = 다음 깨어남에 다시 · 거부는 거부).
        final bool retired = _retiredBy(boot, files);
        if (retired) await _quietly(() async => _retire?.call());
        return EngineWakeReport(boot: boot, retired: retired);
      case EngineReady():
        at.mode = (run: boot.runMode, op: boot.operatingMode);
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
    WakePlan plan = planWake(
      nowUtc: _clock.nowUtc(),
      cals: _cals,
      specs: _specs,
      doneSessions: (String job, TradeDate from) =>
          log.doneSessions(job, from: from),
      notBeforeUtc: modeStartedAtUtc(ready.db),
    );
    // 🆕 R471(I2-N2) — 판정에서 뺀 기록이 있으면 한 번 말한다(못 적어도 회차는 돈다).
    await _quietly(() => _tellStray(ready, ctx.alerts, plan.stray));
    final List<JobRun<Object?>> runs = <JobRun<Object?>>[];
    Future<void> runOne(JobOccurrence o) async {
      final JobRunner? run = table[o.spec.job];
      if (run == null) {
        // 표 대조 시험이 막는 자리 — 칸 없는 잡을 조용히 건너뛰지 않는다.
        throw StateError('실행기 표에 ${o.spec.job} 칸이 없다');
      }
      runs.add(await run(o));
    }

    for (final JobOccurrence o in plan.runNow) {
      // 🆕 R471(I2-N3) — 앞 잡이 오래 걸려 늦은 끝을 넘겼으면 돌리지 않는다(처음부터 늦게 깨어난 것과 같다).
      if (!_clock.nowUtc().isBefore(o.lateUntilUtc)) {
        plan = plan.withLate(o);
        continue;
      }
      await runOne(o);
    }
    // 🆕 미결 620(R451) — 계획이 없어 «낼 것 없음»으로 끝난 오늘 주문 회차가 있고 이제 계획이 섰으면 한 번 더 돈다.
    final JobOccurrence? again = orderRoundToRedo(
      nowUtc: _clock.nowUtc(),
      cals: _cals,
      specs: _specs,
      lastDoneOrder: log.lastDoneOrder,
    );
    if (again != null) {
      plan = plan.withRun(again);
      await runOne(again);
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
    // 🆕 R437(583 ⓓ) — 🔴 맨 끝: 바깥이 느리거나 끊겨도 이 깨어남의 회차 · 주문 · 상태 띄우기는 이미 끝났다.
    final ({List<String>? pending, Object? error}) old =
        await _pauseOldSimChecks(ready);
    return EngineWakeReport(
      boot: boot,
      plan: plan,
      runs: runs,
      window: window,
      windowError: windowError,
      commands: commands,
      commandsError: commandsError,
      oldPausesPending: old.pending,
      oldPausesError: old.error,
    );
  }

  /// 🆕 R471(01 §8 미결 676 · I2-N2) — 도는 날이 아닌 기록 [stray] 을 그 잡의 «제때 실행되지 않음»으로 한 번 알린다(그 줄이 맡았어야 할 회차는 돌지
  /// 않은 것이다). 🔴 줄마다 한 번 — 그 날짜 뒤로 같은 잡이 이미 말했으면 되풀이하지 않는다(줄은 최대 28일 동안 읽힌다).
  Future<void> _tellStray(
    EngineReady ready,
    AlertSink alerts,
    List<(String, TradeDate)> stray,
  ) async {
    for (final (String job, TradeDate session) in stray) {
      final String check = watchdogCheckName(
        ready.runMode,
        ready.operatingMode,
        job,
      );
      final bool said = ready.db.select(
        'SELECT 1 FROM alert_event WHERE code = ? AND source = ? AND raised_at >= ? LIMIT 1',
        <Object?>[
          AlertCodes.watchdogLate,
          check,
          DateTime.parse('${session.yyyyMmDd}T00:00:00+09:00')
              .toUtc()
              .toIso8601String(),
        ],
      ).isNotEmpty;
      if (!said) await alerts.emit(check, <String>{AlertCodes.watchdogLate});
    }
  }

  /// 🆕 R437(01 §8 미결 583 ⓓ) — 확정 때 멈추지 못한 옛 모의 감시를 마저 멈춘다(전환 결과가 «다음 시작 때 다시 멈춥니다»라고 한 그 일).
  /// 🔴 실전 원장에서만 · 던지지 않는다(다음 깨어남에 다시) · 은퇴 등 기동이 거부된 폰은 여기까지 오지 않는다.
  Future<({List<String>? pending, Object? error})> _pauseOldSimChecks(
    EngineReady ready,
  ) async {
    final WatchdogRemote? watchdog = _watchdog;
    if (_oldPausesSettled ||
        watchdog == null ||
        ready.file != LedgerFile.live) {
      return (pending: null, error: null);
    }
    try {
      final List<String> left = await pauseLeftoverSimChecks(
        watchdog,
        livePrefix: watchdogCheckPrefix(ready.runMode, ready.operatingMode),
      );
      _oldPausesSettled = left.isEmpty;
      return (pending: left, error: null);
    } on Object catch (e) {
      return (pending: null, error: e);
    }
  }

  /// 🆕 R362(01 §8 미결 248 ⓐ) — 명령만 당긴다(회차 · 감시 창 · FGS · 시드 0) — 이 엔진이 한 번이라도 기동 판정까지 간 뒤에만 ·
  /// 기동 판정이 준비일 때만 소비 갈고리 · 던지지 않는다(원장 거부 · 판정 실패 = 당기지 않음 — 알리기는 깨어남 몫).
  /// 🔴 주문 잡 앞 보장(R274 A5)은 깨어남이 따로 당겨 지킨다 — 이 길의 결과로 주문을 막거나 풀지 않는다.
  Future<EngineCommandPull> pullCommands() async {
    final CommandConsumeHook? consume = _commands;
    final LedgerFiles? files = _files;
    if (consume == null || files == null || !_booted) {
      return const EngineCommandPull();
    }
    final EngineBoot boot;
    try {
      boot = await bootEngine(files, clock: _clock, inputs: _bootInputs);
    } on Object {
      return const EngineCommandPull();
    }
    if (boot is! EngineReady) return EngineCommandPull(boot: boot);
    try {
      return EngineCommandPull(boot: boot, commands: await consume(boot));
    } on Object catch (e) {
      return EngineCommandPull(boot: boot, commandsError: e);
    }
  }

  // 🆕 R362(414) — 은퇴 = 실전 원장 ∧ 기동 거부 `X1_DEMOTED` ∧ 이 기기 이전 저널의 8단계(서비스 종료) 끝 — 판정 = data_sync.
  bool _retiredBy(EngineRejected boot, LedgerFiles files) {
    if (_retire == null ||
        boot.runMode != RunMode.live ||
        !boot.triggered.contains(MigrationBootCodes.demoted)) {
      return false;
    }
    final Database? live = files.liveIfExists();
    if (live == null) return false;
    try {
      return X1Wiring.of(
        live,
        runMode: RunMode.live,
        deviceId: _bootInputs.deviceId,
        trusted: _bootInputs.trusted,
        lease: operatorLeaseGate(
          live,
          mode: RunMode.live,
          clock: _clock,
          remote: _bootInputs.leaseRemote,
        ),
      ).serviceRetired();
    } on Object {
      return false;
    }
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
