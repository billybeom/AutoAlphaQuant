// X1 기기 이전 화면 원천 · 옛 폰 단계 진행기 · 표시 hold(E16j-b · 01 §42 · 미결 218 ⓐ ⓑ · 212 ② · SPEC v2.45 04 §3-1 ①).
//
// 🔴 읽기 = 이 기기 저널(OLD_DEVICE · NEW_DEVICE) · 단계 사실 · 감시 창 → core `x1PlanWizardVmOf` · `x1RecoveryVmOf`(글자 = 엔진).
// 🔴 진행기 = 단계마다 «들어감 → 할 일 → 끝» · 차례 · 막음 = core · 저장 = `SqliteMigrationJournal` 그대로 · 열린 단계(`kX1PlanOpenThrough`)만
//    (닫힌 단계 = [UnsupportedError] — 지어내지 않는다). 동결 = 감시 유지보수 창 열기(바깥 체크 = 부르는 쪽 · 없거나 못 읽으면 창 기록만 ·
//    멈춘 체크 0). 미체결 · 대사 = 사실 확인만(주문을 건드리지 않는다).
// 🔴 그만두기 = 그 단계에 들어가 있지 않으면 들어간 뒤 FAILED(DEMOTED 앞만 · 저널 R117 B4) · 같은 트랜잭션에 이 이전의 창 닫기(저널).
// 🔴 강등 뒤 기동 거부와 독립 — 엔진 깨어남(`bootEngine`)을 거치지 않고 원장에 바로 쓴다(미결 218 ⓑ).
// 🔴 hold `MIGRATION_IN_PROGRESS` = 표시만(막는 정본 = 리스 · 동결 합성) — 옛 폰 동결 ~ 끝 전 · 새 폰 복구 ~ 생체 승인 전 · 저널 깨짐 = 켬.
// 🆕 E16t3c(R244) — 새 폰 비상 앞쪽(복원 전) 재료 = sim 원장 `command_inbox` 회수 · 재발급 기록(`SqliteX1EmergencyStore`) · 펜싱 설정
//    (운영 설정 잠정 값) · 신뢰 시각 — 복구 저널(live)이 있으면 그쪽이 이긴다.
// 🆕 D9e2(설계 13 §8 R340 · 01 §8 미결 228 ⓒ) — 진행기 4~9단계 몸통(재료 = `X1PlanPorts` · 문 = core `kX1PlanOpenThrough` 그대로 ·
//    운영 앱 잇기 · 풀기 = D9f 끝).

import 'dart:convert' show jsonDecode, utf8;
import 'dart:typed_data' show Uint8List;

import 'package:core_engine/core_engine.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        LeaseRpcResultCodes,
        OperatingMode,
        RunMode,
        SafetyActionId,
        SupabaseTimeResultCodes,
        X1JournalResultCodes,
        X1PlanWizardVm,
        X1RecoveryVm;
import 'package:sqlite3/sqlite3.dart';

import '../jobs/archive_remote_sync_job.dart' show BackupNowResult;
import '../local/alert_store.dart' show SqliteAlertSink;
import '../local/lease_store.dart' show SqliteLeaseGate;
import '../supabase/supabase_lease.dart' show LeaseRpcFailure, LeaseRpcResult;
import '../supabase/supabase_x1_emergency.dart' show SupabaseX1Emergency;
import 'gap_rebuild_store.dart' show lastGapViolationsOf;
import 'ledger_backup_remote.dart'
    show
        ArchiveRemote,
        backupPointNameOf,
        backupRemoteManifestPath,
        backupRemoteSnapshotPath,
        remoteArchiveCheckpointOf;
import 'ledger_snapshot.dart' show LedgerSnapshot;
import 'maintenance_window_runner.dart' show MaintenanceWindowRunner;
import 'maintenance_window_store.dart' show SqliteMaintenanceWindowStore;
import 'migration_facts.dart' show migrationPlanFactsOf;
import 'migration_journal_store.dart' show SqliteMigrationJournal;
import 'recovery_gate_store.dart' show RecoveryGateView, SqliteRecoveryGate;
import 'recovery_journal_store.dart' show RecoveryRun, latestRecoveryOf;
import 'x1_emergency_store.dart' show SqliteX1EmergencyStore;
import 'x1_plan_ports.dart' show X1PlanPorts, X1PlanStepCodes, kX1KeepSecretIds;

/// 화면을 다시 낼 표(저널 · 창 · 단계 사실 · 관찰 원천).
const Set<String> kX1WatchedTables = <String>{
  'migration_run',
  'migration_step',
  'maintenance_window',
  'order_intents',
  'trading_block',
  'ledger_daily_hash',
  'reconciliation_log',
  'job_run',
};

/// 🔴 표시 hold — 이 기기 옛 폰 이전이 동결됐고 끝나지 않았다 ∨ 새 폰 복구가 생체 승인 전이다 · 저널 깨짐 = true.
bool migrationInProgressOf(Database db, String deviceId) {
  try {
    final ResultSet old = db.select(
      "SELECT run_id FROM migration_run WHERE device_id = ? AND role = 'OLD_DEVICE' "
      'ORDER BY started_at DESC, rowid DESC LIMIT 1',
      <Object?>[deviceId],
    );
    if (old.isNotEmpty) {
      final String id = old.single['run_id'] as String;
      final PlanProgress p = planProgressOf(id, _stepRows(db, id));
      if (p.frozen && !p.complete) return true;
    }
    final RecoveryRun? r = latestRecoveryOf(db, deviceId);
    if (r == null) return false;
    return db.select(
      "SELECT 1 FROM migration_step WHERE run_id = ? AND step = ? AND state = 'DONE'",
      <Object?>[r.runId, RecoveryStep.biometricConfirmed.wire],
    ).isEmpty;
  } on StateError {
    return true;
  } on FormatException {
    return true;
  }
}

List<MigrationStepRow> _stepRows(Database db, String runId) =>
    <MigrationStepRow>[
      for (final Row r in db.select(
        'SELECT run_id, step, state, at FROM migration_step WHERE run_id = ? ORDER BY at, rowid',
        <Object?>[runId],
      ))
        MigrationStepRow(
          runId: r['run_id'] as String,
          step: r['step'] as String,
          state: r['state'] as String,
          atUtc: DateTime.parse(r['at'] as String).toUtc(),
        ),
    ];

/// 이 이전이 연 열린 창의 열린 시각(없음 = null).
DateTime? _openWindowAt(Database db, String runId) {
  final ResultSet r = db.select(
    "SELECT at FROM maintenance_window WHERE run_id = ? AND event = 'OPENED' "
    "AND window_id NOT IN (SELECT window_id FROM maintenance_window WHERE event = 'CLOSED') "
    'ORDER BY at DESC LIMIT 1',
    <Object?>[runId],
  );
  return r.isEmpty ? null : DateTime.parse(r.single['at'] as String).toUtc();
}

/// X1 화면 원천(이 기기 · 한 원장).
class SqliteX1Screens {
  /// 만든다 — [db] = 옛 폰 = 지금 화면 원장 · 새 폰 = live 원장(없으면 null).
  SqliteX1Screens(
    this._db, {
    required this.deviceId,
    required this._runMode,
    required this._operatingMode,
    required this._trusted,
    required this._clock,
  });

  final Database? _db;
  final RunMode _runMode;
  final OperatingMode _operatingMode;
  final TrustedClock _trusted;
  final Clock _clock;

  /// 이 기기(모름 = null = X1 꺼짐).
  final String? deviceId;

  SqliteMigrationJournal _journal(Database db, String id) =>
      SqliteMigrationJournal(
        db,
        deviceId: id,
        trusted: _trusted,
        lease: SqliteLeaseGate(db, mode: _runMode, clock: _clock),
      );

  /// 🔴 옛 폰 마법사(`x1Migration`) — 🆕 D9f2c(R355 · 01 §8 미결 374 ⓑ) [held] = 부르는 쪽 메모리의 티켓(진행기 ⑨ · 재발급 —
  /// 그 이전 run 일 때만 쓴다) · 없으면 저널 칸(⑨ 만료 + ④ 날 · 체인)으로 카드만 낸다(🔴 앱 재시작 뒤에도 카드 · QR 칸 · 재발급 길이
  /// 남는다 — 페이로드 · 논스는 원장에 없다).
  X1PlanWizardVm planWizard({
    String? lockedLabel,
    ({String runId, TransferTicket ticket})? held,
  }) {
    final Database? db = _db;
    final String? id = deviceId;
    final DateTime now = _clock.nowUtc();
    if (db == null || id == null || _runMode != RunMode.live) {
      return x1PlanWizardVmOf(
        X1PlanWizardFacts(
          // 원장 없음 = live 원장이 아니다(X1 = live 만).
          runMode: db == null ? RunMode.simInternal : _runMode,
          operatingMode: _operatingMode,
          deviceKnown: id != null,
          nowUtc: now,
          lockedLabel: lockedLabel,
        ),
      );
    }
    String? runId;
    PlanProgress? progress;
    bool broken = false;
    try {
      final SqliteMigrationJournal j = _journal(db, id);
      runId = j.latestRunId();
      progress = runId == null ? null : j.progressOf(runId);
    } on StateError {
      broken = true;
    } on FormatException {
      broken = true;
    }
    final bool active = progress != null && progress.failed == null;
    return x1PlanWizardVmOf(
      X1PlanWizardFacts(
        runMode: _runMode,
        operatingMode: _operatingMode,
        deviceKnown: true,
        nowUtc: now,
        journalBroken: broken,
        runId: runId,
        progress: progress,
        stepFacts: active ? migrationPlanFactsOf(db) : null,
        windowOpenedAtUtc: active ? _openWindowAt(db, runId!) : null,
        ticket: active && progress.complete
            ? _ticketFactsOf(db, runId!, held)
            : null,
        lockedLabel: lockedLabel,
      ),
    );
  }

  // 🆕 D9f2c — 티켓 카드 재료: 메모리 티켓(같은 run) > 저널 칸(⑨ `expires_at` + ④ `date` · `chain`) · 못 읽음 = null(카드 0).
  static X1TicketFacts? _ticketFactsOf(
    Database db,
    String runId,
    ({String runId, TransferTicket ticket})? held,
  ) {
    if (held != null && held.runId == runId) {
      final TransferTicket t = held.ticket;
      return X1TicketFacts(
        expiresAtUtc: t.expiresAtUtc,
        backupAuthoredDate: t.authoredDate,
        chainHash: t.chainHash,
      );
    }
    final Object? issued = _doneDetail(db, runId, PlanStep.ticketIssued);
    final Object? backup = _doneDetail(db, runId, PlanStep.backupChecksum);
    if (issued is! Map<String, Object?> || backup is! Map<String, Object?>) {
      return null;
    }
    final Object? exp = issued['expires_at'];
    final Object? date = backup['date'];
    final Object? chain = backup['chain'];
    final DateTime? at = exp is String ? DateTime.tryParse(exp) : null;
    if (at == null || date is! String || chain is! String) return null;
    if (chain.length < 8) return null;
    return X1TicketFacts(
      expiresAtUtc: at.toUtc(),
      backupAuthoredDate: date,
      chainHash: chain,
    );
  }

  static Object? _doneDetail(Database db, String runId, PlanStep step) {
    final ResultSet r = db.select(
      "SELECT detail_json FROM migration_step WHERE run_id = ? AND step = ? AND state = 'DONE'",
      <Object?>[runId, step.wire],
    );
    if (r.isEmpty) return null;
    try {
      return jsonDecode(r.single['detail_json'] as String? ?? 'null');
    } on FormatException {
      return null;
    }
  }

  /// 🔴 새 폰 복구(`x1MigrationPlan` · `x1MigrationEmergency`) — [observation] · [ladder] = 운영 설정(없음 = 게이트 · RECOVERY_FULL 판정 0) ·
  /// 🆕 E16t3c [sim] = 비상 앞쪽 기록 원장(없음 = 기록 0) · [fencing] = 펜싱 설정(없음 = 끝 시각을 셀 수 없다) ·
  /// [emergencyRunnable] = 비상 시작 흐름 조립 있음 · 🆕 D9f2a(R344) [planReceiveRunnable] = 새 폰 받기 조립 있음(받기 흐름 + 스캔 칸 —
  /// 복구 없음 · live 없음이면 스캔 칸 · live 있음이면 `X1_LIVE_EXISTS`) · 🆕 D9f2b2a(R348) [planReceiveClaimed] = 이 폰 받기가 클레임
  /// 앞까지 갔다(원장 밖 표식 — live 있음 ∧ 복구 없음이면 받다 꺼짐 안내) · 🆕 D9g3(R364 DG4 · DG5) [emergencyRestoreRunnable] = 비상 복원
  /// 조립 있음 · [emergencyRestoreOpen] = 문(기본 = core 상수 · 시험만 true) · [liveDamaged] · [liveRefused] = 이 폰 live 를 여는 길이 붙인
  /// 거부(손상 · 손상 아님 — 그때 이 원천의 원장 = null) · 🆕 R377 [reissueStale] = 재발급을 기록한 뒤 이 폰 금고 값이 바뀐 항목 ·
  /// 🆕 R412(01 §69 · 미결 531) [gapKeysMissing] = 이 폰 금고에 없는 실전 키 세트(`CredentialKindCodes` · 아직 모름 = 빈 집합).
  X1RecoveryVm recovery(
    MigrationKind routeKind, {
    required ExchangeCalendar kr,
    MigrationObservationConfig? observation,
    ResumeLadder? ladder,
    bool gapRunnable = false,
    Set<String> gapKeysMissing = const <String>{},
    bool goldenRunnable = false,
    bool biometricRunnable = false,
    String? lockedLabel,
    Database? sim,
    FencingConfig? fencing,
    bool emergencyRunnable = false,
    bool planReceiveRunnable = false,
    bool planReceiveClaimed = false,
    bool emergencyRestoreRunnable = false,
    bool emergencyRestoreOpen = kX1EmergencyRestoreOpen,
    Set<ReissueItem> reissueStale = const <ReissueItem>{},
    bool liveDamaged = false,
    bool liveRefused = false,
  }) {
    final Database? db = _db;
    final String? id = deviceId;
    final DateTime now = _clock.nowUtc();
    RecoveryRun? run;
    bool broken = false;
    if (db != null && id != null) {
      try {
        run = latestRecoveryOf(db, id);
      } on StateError {
        broken = true;
      } on FormatException {
        broken = true;
      }
    }
    X1EmergencyFacts? emergency;
    if (!broken && run == null && routeKind == MigrationKind.emergency) {
      try {
        emergency = sim == null
            ? null
            : SqliteX1EmergencyStore(sim).facts(stale: reissueStale);
      } on StateError {
        broken = true;
      } on FormatException {
        broken = true;
      }
    }
    MigrationGateVerdict? gate;
    Set<String> golden = const <String>{};
    if (db != null && id != null && run != null) {
      golden = <String>{
        for (final Row r in db.select(
          'SELECT state FROM migration_step WHERE run_id = ? AND step = ?',
          <Object?>[run.runId, RecoveryStep.goldenSelfTest.wire],
        ))
          r['state'] as String,
      };
      if (observation != null && run.gapRebuilt) {
        final RecoveryGateView v = SqliteRecoveryGate(
          db,
          deviceId: id,
          trusted: _trusted,
          clock: _clock,
          kr: kr,
        ).view(config: observation);
        gate = v.gate;
      }
    }
    return x1RecoveryVmOf(
      X1RecoveryFacts(
        routeKind: routeKind,
        nowUtc: now,
        journalBroken: broken,
        run: run == null
            ? null
            : X1RecoveryRunFacts(
                runId: run.runId,
                kind: run.kind,
                manifest: run.manifest,
                gapRebuilt: run.gapRebuilt,
              ),
        recoveryFull:
            run != null &&
            ladder != null &&
            run.backupGapDays >= ladder.backupGapDays,
        // 🆕 R407(375 ⓐ) — 실행기 · 이 복구의 마지막 어긋남.
        gapRunnable: gapRunnable,
        gapViolations: db == null || run == null || run.gapRebuilt
            ? const <GapViolation>[]
            : lastGapViolationsOf(db, run.runId),
        gapKeysMissing: gapKeysMissing,
        goldenStates: golden,
        gate: gate,
        goldenRunnable: goldenRunnable,
        biometricRunnable: biometricRunnable,
        lockedLabel: lockedLabel,
        emergency: emergency,
        emergencyRunnable: emergencyRunnable,
        liveExists: db != null,
        fencing: fencing,
        trustedNowUtc: _trusted.trustedNowUtc(),
        planReceiveRunnable: planReceiveRunnable,
        planReceiveClaimed: planReceiveClaimed,
        emergencyRestoreOpen: emergencyRestoreOpen,
        emergencyRestoreRunnable: emergencyRestoreRunnable,
        liveDamaged: liveDamaged,
        liveRefused: liveRefused,
      ),
    );
  }
}

/// 🔴 옛 폰 단계 진행기(`X1_PLAN_START` · `X1_PLAN_STEP` · `X1_PLAN_ABORT` 의 원장 몫).
///
/// 🆕 D9e2(설계 13 §8 R340 · 01 §8 미결 228 ⓒ) — 4~9단계 몸통(재료 = [X1PlanPorts]):
/// ④ 체크섬 백업 = 지점 만들기 + 한 커밋 올리기(`backupNow`) → 🔴 원격 확인(매니페스트 같음 · 바이트 sha = 매니페스트 · 원격 체크포인트
///    머리 = 지점 머리 — 새 폰 복원 «같음만» 판정이 보는 것) → 끝(사실 = 그 매니페스트 → 체인 = 지금 체인 · 칸 = 이름 · sha · 체인 · 날)
/// ⑤ DEMOTED = 저널 끝(같은 트랜잭션에 리스 봉인 — 되돌릴 수 없는 점) ⑥ 키 삭제 = 금고 이름 전부 − [kX1KeepSecretIds](칸 = 지운 수만)
/// ⑦ RETIRED = 새 논스 해시로 `device_retire`(epoch = 이전 시작 때 리스 세대 · TTL = 포트 값) → 끝(칸 = 티켓 만료) · 🔴 이 논스는 버린다
///    (서버엔 해시뿐 · 티켓은 ⑨ 가 새 논스로 바꿔 낸다 — 논스가 메모리에 머무는 때를 줄인다) · 🔴 HTTP 404 = `X1_RETIRE_NOT_MIGRATED`
///    (이주 SQL 전 — ⑤ ⑥ **뒤**에서 멈춘다 · 붙인 뒤 다시 = 통과 · D9f 풀기 전 붙임 확인 = R340 F10) ⑧ 서비스 종료 = 포트 → 끝
/// ⑨ 티켓 = 강등 영수증(RETIRED 끝) + ④ 칸(sha · 체인 · 날) + 새 논스로 `device_retire` 다시(= 재발급 · K324) → `TransferTicket.issued`
///    (만료 = 서버 반환) → 끝(칸 = 티켓 id · 만료 — 🔴 논스 · 페이로드 0) · 티켓 = [ticket](이 진행기 메모리만 · 부르는 쪽이 QR 로 보인다).
/// 끝난 뒤 [reissueTicket] = 같은 RPC 재호출(새 논스 · 저널 쓰기 0 — 만료 · 앱 재시작 뒤).
/// 🔴 거부 = 그 단계 들어간 채(④ = DEMOTED 앞이라 그만두기 가능 · ⑤ 부터 = 다시만) · 재개 = 같은 몸통 다시(④ = 새 지점 · ⑥ 멱등 ·
///    ⑦ ⑨ = 서버가 같은 epoch 티켓을 바꾼다 · ⑧ 멱등).
/// 🔴 문 = [openThrough](기본 = core `kX1PlanOpenThrough` — 운영 앱은 넘기지 않고 core 문을 따로 본다 · 두 겹) · 넓힘 = 시험 · 풀기(D9f).
class SqliteX1PlanStepper {
  /// 만든다 — [watchdog] = 바깥 감시(없음 = 창 기록만 · 멈춘 체크 0) · 🆕 [ports] = 4~9단계 재료(없음 = 4단계부터 [StateError] · 쓰기 0) ·
  /// [openThrough] = 열린 마지막 단계(기본 = core 문).
  SqliteX1PlanStepper(
    this._db, {
    required this.deviceId,
    required this._runMode,
    required this._trusted,
    required this._clock,
    this._watchdog,
    this._ports,
    this.openThrough = kX1PlanOpenThrough,
  });

  final Database _db;
  final RunMode _runMode;
  final TrustedClock _trusted;
  final Clock _clock;
  final WatchdogRemote? _watchdog;
  final X1PlanPorts? _ports;

  /// 이 기기.
  final String deviceId;

  /// 🆕 열린 마지막 단계.
  final PlanStep openThrough;

  TransferTicket? _ticket;

  /// 🆕 이 진행기가 마지막으로 낸 이전 티켓(⑨ · [reissueTicket] · 없으면 null) — 🔴 메모리만(원장 · 로그 0).
  TransferTicket? get ticket => _ticket;

  /// 🆕 D9f2c(R355) — 이 기기의 마지막 이전 run(없음 = null · 저널 깨짐 = 던진다) — 재발급이 어느 이전인지 고를 때.
  String? latestRunId() => _journal.latestRunId();

  SqliteLeaseGate get _lease =>
      SqliteLeaseGate(_db, mode: _runMode, clock: _clock);

  SqliteMigrationJournal get _journal => SqliteMigrationJournal(
    _db,
    deviceId: deviceId,
    trusted: _trusted,
    lease: _lease,
  );

  /// 🔴 시작 — [decisionId] = `D-03` 확인 결정(비울 수 없다) · epoch = 지금 리스 세대 · 거부 = 저널 차례 그대로 ·
  /// 🆕 통과 = 같은 트랜잭션에 `decision_log` `X1_D03_CONFIRMED` 1행(D9e2).
  ({String? runId, String? code}) start({
    required OperatingMode operatingMode,
    required String decisionId,
  }) {
    if (decisionId.trim().isEmpty) {
      throw ArgumentError.value(decisionId, 'decisionId', '비울 수 없다');
    }
    final ({String? runId, String? rejectCode}) r = _journal.start(
      kind: MigrationKind.plan,
      operatingMode: operatingMode,
      decisionId: decisionId,
      operatorEpoch: _lease.epoch(),
    );
    return (runId: r.runId, code: r.rejectCode);
  }

  /// 🔴 단계 진행 — 열린 단계만 · 들어감 → 할 일 → 끝(사실 · 바깥이 막으면 그 코드 · 단계는 들어간 채) · 통과 = null.
  Future<String?> step(
    String runId,
    PlanStep step, {
    required OperatingMode operatingMode,
  }) async {
    if (step.index > openThrough.index) {
      throw UnsupportedError('X1 ${step.wire}: 이 앱에서 아직 열리지 않은 단계');
    }
    final X1PlanPorts? ports = _ports;
    if (step.index >= PlanStep.backupChecksum.index && ports == null) {
      throw StateError('X1 ${step.wire}: 바깥 재료(포트)가 없다');
    }
    final SqliteMigrationJournal j = _journal;
    final String? entered = j.enter(runId, step);
    if (entered != null) return entered;
    switch (step) {
      case PlanStep.freeze:
        await _openWindow(runId, operatingMode);
        return j.done(runId, step, migrationPlanFactsOf(_db));
      case PlanStep.ordersCleared:
      case PlanStep.reconZero:
      case PlanStep.demoted:
        return j.done(runId, step, migrationPlanFactsOf(_db));
      case PlanStep.backupChecksum:
        return _backup(j, runId, ports!);
      case PlanStep.keysDeleted:
        int deleted = 0;
        final Set<SecretId> keep = kX1KeepSecretIds;
        for (final SecretId id in await ports!.vault.ids()) {
          if (keep.contains(id)) continue;
          await ports.vault.delete(id);
          deleted++;
        }
        return j.done(
          runId,
          step,
          migrationPlanFactsOf(_db),
          detail: <String, Object?>{'deleted': deleted},
        );
      case PlanStep.retired:
        final ({DateTime? exp, String? code}) r = await _retire(
          runId,
          ports!,
          newTransferTicketNonce(ports.random),
        );
        if (r.code != null) return r.code;
        return j.done(
          runId,
          step,
          migrationPlanFactsOf(_db),
          detail: <String, Object?>{
            'ticket_expires_at': r.exp!.toIso8601String(),
          },
        );
      case PlanStep.serviceStopped:
        await ports!.stopService();
        return j.done(runId, step, migrationPlanFactsOf(_db));
      case PlanStep.ticketIssued:
        final ({TransferTicket? ticket, String? code}) t = await _issue(
          j,
          runId,
          ports!,
        );
        if (t.code != null) return t.code;
        final TransferTicket issued = t.ticket!;
        final String? c = j.done(
          runId,
          step,
          migrationPlanFactsOf(_db),
          detail: <String, Object?>{
            'ticket_id': issued.ticketId,
            'expires_at': issued.expiresAtUtc.toIso8601String(),
          },
        );
        if (c == null) _ticket = issued;
        return c;
    }
  }

  /// 🆕 끝난 이전의 티켓 다시 받기(만료 · 앱 재시작 뒤) — 새 논스로 `device_retire` 재호출 · 저널 쓰기 0 · 끝나지 않았으면
  /// `X1_STEP_OUT_OF_ORDER` · 통과 = null([ticket] 이 바뀐다).
  Future<String?> reissueTicket(String runId) async {
    final X1PlanPorts? ports = _ports;
    if (ports == null) throw StateError('X1 티켓 재발급: 바깥 재료(포트)가 없다');
    final SqliteMigrationJournal j = _journal;
    final PlanProgress p = j.progressOf(runId);
    if (!p.complete || p.failed != null) {
      return X1JournalResultCodes.stepOutOfOrder;
    }
    final ({TransferTicket? ticket, String? code}) t = await _issue(
      j,
      runId,
      ports,
    );
    if (t.code != null) return t.code;
    _ticket = t.ticket;
    return null;
  }

  /// 🔴 그만두기 — DEMOTED 앞만 · 차례인 단계에 들어가 있지 않으면 들어간 뒤 FAILED(사유 = 동작 id).
  String? abort(String runId, PlanStep step) {
    if (!step.mayFail) return X1JournalResultCodes.pastNoReturn;
    final SqliteMigrationJournal j = _journal;
    final String? entered = j.enter(runId, step);
    if (entered != null) return entered;
    return j.fail(runId, step, reasonCode: SafetyActionId.x1PlanAbort.wire);
  }

  // ④ 지점 → 올리기 → 원격 확인 → 끝.
  Future<String?> _backup(
    SqliteMigrationJournal j,
    String runId,
    X1PlanPorts ports,
  ) async {
    final BackupNowResult r = await ports.backupNow();
    final LedgerSnapshot? point = r.take.snapshot;
    if (point == null) {
      return r.take.rejectCode ?? X1PlanStepCodes.backupNotUploaded;
    }
    if (r.pushFailed) return X1PlanStepCodes.backupPushFailed;
    final String name = backupPointNameOf(point);
    final String? remote;
    try {
      remote = await _confirmRemote(ports.remote, name, point.manifest);
    } on LedgerHashError {
      return X1PlanStepCodes.backupNotConfirmed;
    } on FormatException {
      return X1PlanStepCodes.backupNotConfirmed;
    } on Exception {
      return X1PlanStepCodes.backupPushFailed;
    }
    if (remote == X1PlanStepCodes.backupNotUploaded) {
      return r.push?.snapshotReject ?? X1PlanStepCodes.backupNotUploaded;
    }
    if (remote != null) return remote;
    final BackupManifest m = point.manifest;
    return j.done(
      runId,
      PlanStep.backupChecksum,
      migrationPlanFactsOf(_db, backup: m),
      detail: <String, Object?>{
        'name': name,
        'sha256': m.sha256,
        'chain': m.chainHash,
        'date': m.authoredDate,
      },
    );
  }

  // 원격 확인 — 없음 = `X1_BACKUP_NOT_UPLOADED` · 다름 = `X1_BACKUP_NOT_CONFIRMED` · 같음 = null · 읽기 실패 = 던진다.
  static Future<String?> _confirmRemote(
    ArchiveRemote remote,
    String name,
    BackupManifest local,
  ) async {
    final Uint8List? man = await remote.read(backupRemoteManifestPath(name));
    if (man == null) return X1PlanStepCodes.backupNotUploaded;
    if (BackupManifest.parse(utf8.decode(man)).toCanonicalJson() !=
        local.toCanonicalJson()) {
      return X1PlanStepCodes.backupNotConfirmed;
    }
    final Uint8List? bytes = await remote.read(backupRemoteSnapshotPath(name));
    if (bytes == null ||
        crypto.sha256.convert(bytes).toString() != local.sha256) {
      return X1PlanStepCodes.backupNotConfirmed;
    }
    final ArchiveCheckpoint? cp = await remoteArchiveCheckpointOf(remote);
    if (cp == null ||
        cp.authoredDate != local.authoredDate ||
        cp.chainHash != local.chainHash ||
        cp.operatorEpoch != local.operatorEpoch) {
      return X1PlanStepCodes.backupNotConfirmed;
    }
    return null;
  }

  // `device_retire` 한 번 — 통과 = 서버 반환 만료 · 거부 = 서버 코드 · HTTP 404 = 이주 SQL 전(`X1_RETIRE_NOT_MIGRATED`) ·
  // 그 밖 전송 = Supabase 사전 글자.
  Future<({DateTime? exp, String? code})> _retire(
    String runId,
    X1PlanPorts ports,
    String nonce,
  ) async {
    final int epoch =
        _db.select(
              'SELECT operator_epoch FROM migration_run WHERE run_id = ?',
              <Object?>[runId],
            ).single['operator_epoch']
            as int;
    if (epoch < 1) return (exp: null, code: LeaseRpcResultCodes.lost);
    final LeaseRpcResult r = await ports.retire(
      deviceId: deviceId,
      epoch: epoch,
      ticketNonceHash: transferTicketNonceHash(nonce),
      ticketTtlMinutes: ports.ticketTtlMinutes,
    );
    final LeaseRpcFailure? f = r.failure;
    if (f == LeaseRpcFailure.badResponse && r.statusCode == 404) {
      return (exp: null, code: X1PlanStepCodes.retireNotMigrated);
    }
    if (f != null) {
      return (exp: null, code: SupabaseX1Emergency.failureCodeOf(f));
    }
    if (r.code != null) return (exp: null, code: r.code);
    final DateTime? exp = r.expiresAtUtc;
    if (exp == null) {
      return (exp: null, code: SupabaseTimeResultCodes.badResponse);
    }
    return (exp: exp.toUtc(), code: null);
  }

  // ⑨ · 재발급 — 강등 영수증 + ④ 칸 + 새 논스 `device_retire` → 티켓.
  Future<({TransferTicket? ticket, String? code})> _issue(
    SqliteMigrationJournal j,
    String runId,
    X1PlanPorts ports,
  ) async {
    final DemotionReceipt? receipt = demotionReceiptOf(j.progressOf(runId));
    if (receipt == null) {
      throw StateError('X1 티켓: RETIRED 가 끝나지 않았다($runId)');
    }
    final ResultSet row = _db.select(
      "SELECT detail_json FROM migration_step WHERE run_id = ? AND step = ? AND state = 'DONE'",
      <Object?>[runId, PlanStep.backupChecksum.wire],
    );
    final Object? d = row.isEmpty
        ? null
        : jsonDecode(row.single['detail_json'] as String? ?? 'null');
    if (d is! Map<String, Object?> ||
        d['sha256'] is! String ||
        d['chain'] is! String ||
        d['date'] is! String) {
      throw StateError('X1 티켓: 체크섬 백업 칸을 읽을 수 없다($runId)');
    }
    final String nonce = newTransferTicketNonce(ports.random);
    final ({DateTime? exp, String? code}) r = await _retire(
      runId,
      ports,
      nonce,
    );
    if (r.code != null) return (ticket: null, code: r.code);
    return (
      ticket: TransferTicket.issued(
        receipt,
        backupSha256: d['sha256']! as String,
        chainHash: d['chain']! as String,
        authoredDate: d['date']! as String,
        nonce: nonce,
        expiresAtUtc: r.exp!,
      ),
      code: null,
    );
  }

  Future<void> _openWindow(String runId, OperatingMode operatingMode) async {
    final SqliteMaintenanceWindowStore store = SqliteMaintenanceWindowStore(
      _db,
      trusted: _trusted,
      alerts: SqliteAlertSink(_db, clock: _clock),
    );
    final WatchdogRemote? remote = _watchdog;
    if (remote != null) {
      try {
        await MaintenanceWindowRunner(
          store,
          remote: remote,
        ).open(runMode: _runMode, operatingMode: operatingMode, runId: runId);
        return;
      } on Object {
        // 바깥 체크 목록을 못 읽음 = 창 기록만(멈춘 체크 0 — 감시가 더 울리는 쪽이 안전).
      }
    }
    store.open(
      checkSlugs: const <String>[],
      runMode: _runMode,
      operatingMode: operatingMode,
      runId: runId,
    );
  }
}
