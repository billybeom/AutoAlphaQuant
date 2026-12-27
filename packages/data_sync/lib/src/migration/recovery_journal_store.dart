// X1-4 새 폰 복구 저널(설계 13 §8 R137 N2~N4 · N9 · N11 · SPEC v2.45 04 §3-1 ③ · 앱 06 X1-4).
//
// 🔴 같은 `migration_run` · `migration_step`(role NEW_DEVICE) · append-only · 단계 = core `RecoveryStep`.
// 🔴 시작 = core 차례(live → 안내 모드 → 결정 → 신뢰 시각) → epoch 이 매니페스트보다 커야 → 이 파일에 이 기기 복구가
//    이미 있으면 거부(복원은 파일을 바꿔 끼우므로 다시 복원하면 저널도 새로 시작한다) · 한 트랜잭션에 run + RESTORED.
// 🔴 RESTORED detail = 매니페스트 정규 글자 그대로(다시 읽어 `BackupManifest.parse`) · 검증(E16g2)은 부르는 쪽(E16t).
// 🔴 복구 시각 = RESTORED 행 시각(고정) · 백업 갭 = core `backupGapDaysOf`(매니페스트 날 · 복구 시각).
// 🔴 「마지막 복구」 = 이 기기 · NEW_DEVICE · 시작 시각 · rowid 차례.

import 'dart:convert' show jsonEncode;

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        DecisionJournalKinds,
        DecisionReasonCodes,
        LedgerFile,
        OperatingMode,
        RunMode,
        X1RecoveryResultCodes;
import 'package:sqlite3/sqlite3.dart';

import '../local/lease_store.dart' show kLeaseSyncTarget;
import '../local/ops_config_source.dart'
    show OpsConfigCodes, openingConfigHashOf;
import '../market/market_store.dart' show inLedgerTransaction;
import 'maintenance_window_store.dart' show closeOpenWindowsOfOldRuns;
import 'migration_journal_store.dart' show MigrationStoreCodes;
import 'x1_emergency_codes.dart'
    show X1EmergencyRestoreCodes, kX1EmergencyDeclaredReason;

/// 복구 거부 코드(글자 = 계약 `X1RecoveryResultCodes` 참조 · 미결 212).
abstract final class RecoveryCodes {
  /// 복원(RESTORED) 기록이 없다.
  static const String notRestored = X1RecoveryResultCodes.notRestored;

  /// 새 epoch 이 매니페스트 epoch 보다 크지 않다.
  static const String epochNotAdvanced = X1RecoveryResultCodes.epochNotAdvanced;
}

/// 복구 한 판(이 기기의 마지막 복구).
class RecoveryRun {
  /// 만든다.
  const RecoveryRun({
    required this.runId,
    required this.kind,
    required this.operatorEpoch,
    required this.decisionId,
    required this.manifest,
    required this.restoredAtUtc,
    required this.gapRebuiltAtUtc,
  });

  /// 이전 id.
  final String runId;

  /// 갈래.
  final MigrationKind kind;

  /// 새 epoch.
  final int operatorEpoch;

  /// 결정(계획 = 확인 결정 · 비상 = 선언 결정).
  final String? decisionId;

  /// 복원한 스냅숏의 매니페스트.
  final BackupManifest manifest;

  /// 🔴 복구 시각(RESTORED 행 시각 · 고정).
  final DateTime restoredAtUtc;

  /// 갭 재구성 끝 시각(아직 = null).
  final DateTime? gapRebuiltAtUtc;

  /// 갭 재구성이 끝났나.
  bool get gapRebuilt => gapRebuiltAtUtc != null;

  /// 🔴 백업 갭(달력일) — 매니페스트 날 ~ 복구 날.
  int get backupGapDays => backupGapDaysOf(
    backupAuthoredDate: manifest.authoredDate,
    recoveryAtUtc: restoredAtUtc,
  );
}

/// 🔴 이 기기의 마지막 복구(없으면 null) — RESTORED 없는 복구 = 깨진 저널([StateError]).
RecoveryRun? latestRecoveryOf(Database db, String deviceId) {
  final ResultSet run = db.select(
    'SELECT run_id, kind, operator_epoch, decision_id FROM migration_run '
    "WHERE device_id = ? AND role = 'NEW_DEVICE' "
    'ORDER BY started_at DESC, rowid DESC LIMIT 1',
    <Object?>[deviceId],
  );
  if (run.isEmpty) return null;
  final Row r = run.single;
  final String id = r['run_id'] as String;
  final Map<String, Row> done = <String, Row>{
    for (final Row s in db.select(
      "SELECT step, detail_json, at FROM migration_step WHERE run_id = ? AND state = 'DONE'",
      <Object?>[id],
    ))
      s['step'] as String: s,
  };
  final Row? restored = done[RecoveryStep.restored.wire];
  if (restored == null) throw StateError('복구 $id 에 RESTORED 가 없다');
  final Row? rebuilt = done[RecoveryStep.gapRebuilt.wire];
  return RecoveryRun(
    runId: id,
    kind: MigrationKind.values.firstWhere(
      (MigrationKind k) => k.wire == r['kind'],
    ),
    operatorEpoch: r['operator_epoch'] as int,
    decisionId: r['decision_id'] as String?,
    manifest: BackupManifest.parse(restored['detail_json'] as String),
    restoredAtUtc: DateTime.parse(restored['at'] as String).toUtc(),
    gapRebuiltAtUtc: rebuilt == null
        ? null
        : DateTime.parse(rebuilt['at'] as String).toUtc(),
  );
}

/// 🔴 재개(E14) 의 백업 갭 원천 — 복구 없음 = null(축 빠짐).
///
/// 🆕 R446(01 §8 미결 579) — 복원 뒤에 사람이 안전 정지를 확인했으면 = null: 이 값은 복구 시각에 굳어 있어서, 남겨 두면 확인한 뒤에도
/// 재개 회차가 열릴 때마다 다시 안전 정지가 된다.
int? recoveryBackupGapDaysOf(Database db, String deviceId) {
  final RecoveryRun? r = latestRecoveryOf(db, deviceId);
  if (r == null) return null;
  final bool confirmed = db
      .select(
        'SELECT created_at FROM decision_journal WHERE kind = ?',
        <Object?>[DecisionJournalKinds.resumeRelease],
      )
      .any(
        (Row j) =>
            !DateTime.parse(j['created_at'] as String)
                .isBefore(r.restoredAtUtc),
      );
  return confirmed ? null : r.backupGapDays;
}

/// 🔴 발주 봉인 원천(core `recoveryOrderSealCode` 의 `gapRebuildDone`) — 복구 없음 = true(복구 중이 아니다).
bool gapRebuildDoneOf(Database db, String deviceId) =>
    latestRecoveryOf(db, deviceId)?.gapRebuilt ?? true;

/// 🆕 미결 325 ⓑ(설계 13 §8 R346) — 이 기기의 마지막 복구가 X1 게이트를 마쳤나(승인 2 생체 DONE — 승인은 게이트가 그 차례일 때만
/// 적힌다 → 앞 조건 전부 통과 뒤) · 🔴 복구 없음 = false(«복구 중이 아니다»가 아니라 «넘겨받아 마친 적 없다») · 깨진 저널 = [StateError].
bool recoveryApprovedOf(Database db, String deviceId) {
  final RecoveryRun? r = latestRecoveryOf(db, deviceId);
  if (r == null) return false;
  return db.select(
    "SELECT 1 FROM migration_step WHERE run_id = ? AND step = ? AND state = 'DONE'",
    <Object?>[r.runId, RecoveryStep.biometricConfirmed.wire],
  ).isNotEmpty;
}

/// 🔴 GAP_REBUILT DONE 1행(바깥 트랜잭션 안 · 다시 = 쓰기 0).
void recordGapRebuilt(
  Database db,
  String runId,
  DateTime atUtc,
  Map<String, Object?> detail,
) {
  if (db.autocommit) throw StateError('recordGapRebuilt 는 트랜잭션 안에서만');
  db.execute(
    'INSERT OR IGNORE INTO migration_step (run_id, step, state, detail_json, at) '
    "VALUES (?, ?, 'DONE', ?, ?)",
    <Object?>[
      runId,
      RecoveryStep.gapRebuilt.wire,
      jsonEncode(detail),
      atUtc.toUtc().toIso8601String(),
    ],
  );
}

/// 새 폰 복구 저널(복원한 live 원장).
class SqliteRecoveryJournal {
  /// 만든다.
  SqliteRecoveryJournal(
    this._db, {
    required this.deviceId,
    required this._trusted,
  }) : isLive =
           _db.select('PRAGMA application_id').first.values.first ==
           LedgerFile.live.applicationId;

  final Database _db;
  final TrustedClock _trusted;

  /// 이 기기(새 폰).
  final String deviceId;

  /// live 원장인가(`application_id`).
  final bool isLive;

  /// 마지막 복구.
  RecoveryRun? latest() => latestRecoveryOf(_db, deviceId);

  /// 🔴 복구 시작 — 거부 = core 차례 → epoch → 이미 있음 · 통과 = 한 트랜잭션에 run + RESTORED.
  ///
  /// 🆕 D9f1(R341) [leaseClaimedAtUtc] = 이 기기가 방금 [operatorEpoch] 리스를 얻었다(계획 이전 논스 클레임) → 같은 트랜잭션에
  /// `sync_state` SUPABASE 행 = 그 epoch · 마지막 원격 성공 = 그 시각 · 🔴 봉인(복원한 옛 폰 행)만 OK 로 푼다(봉인 해제 = X1 재클레임 ·
  /// R71 L4 — 파생 상태 FORK · PUSH_* 는 그대로) · null = 리스 행 바꿈 0(비상 · 앞 그대로) · 🆕 D9g1(R360) 비상 복원 = 회수 epoch ·
  /// 서버 REVOKED 시각(R267 «복원 원장의 쥔 epoch = 회수 epoch» — 기동 클레임은 같은 기기라 epoch 그대로 이어받는다).
  ///
  /// 🆕 R352(01 §8 미결 375 ⓑ) — 같은 트랜잭션에 이 원장에 실려 온 옛 폰 이전(OLD_DEVICE)이 연 열린 유지보수 창을 닫는다
  /// (`closeOpenWindowsOfOldRuns` · 시각 = 복구 시작 시각 · 계획 · 비상 둘 다 — 이 기기가 원장을 넘겨받는 때 옛 이전의 유지보수는 끝났다) ·
  /// 거부 = 닫기 0.
  ///
  /// 🆕 D9g1(R360 · 01 §8 미결 322) [emergencyDeclared] = 비상 복원([kind] = 비상만 · 아니면 [ArgumentError]) — 같은 트랜잭션에
  /// 비상 선언 결정 1행(`decision_log` · kind `SAFETY` · 결정 id = [decisionId] · 사유 코드 계약 `X1_EMERGENCY_DECLARED` · 시각 = 복구 시작
  /// 신뢰 시각 · 설정 = 개시 판(없음 = `OPS_CONFIG_NO_OPENING`)). 🔴 «이미 있음» = 같은 결정 id(선언 행 · 그 결정의 복구)만 —
  /// 지점에 실려 온 이 기기의 지난 복구(전에 이 폰이 받은 원장)는 막지 않는다(새 복구가 시작 시각 차례로 마지막이 된다 · 같은 폰 비상 복원).
  /// 🔴 선언 행은 해시 모집단 안(`created_at` 귀속) — 그 한국 날이 이미 스탬프돼 있으면 `X1_RESTORE_DAY_STAMPED`(찍힌 체인을 바꾸지 않는다).
  ({String? runId, String? rejectCode}) start({
    required MigrationKind kind,
    required OperatingMode operatingMode,
    required String? decisionId,
    required int operatorEpoch,
    required BackupManifest manifest,
    DateTime? leaseClaimedAtUtc,
    bool emergencyDeclared = false,
  }) {
    if (emergencyDeclared && kind != MigrationKind.emergency) {
      throw ArgumentError.value(kind, 'kind', '비상 선언은 비상 복구에만');
    }
    final DateTime? now = _trusted.trustedNowUtc();
    final String? reject = migrationStartRejectCode(
      kind: kind,
      runMode: isLive ? RunMode.live : RunMode.simInternal,
      operatingMode: operatingMode,
      decisionId: decisionId,
      trustedNowUtc: now,
    );
    if (reject != null) return (runId: null, rejectCode: reject);
    if (operatorEpoch <= manifest.operatorEpoch) {
      return (runId: null, rejectCode: RecoveryCodes.epochNotAdvanced);
    }
    return inLedgerTransaction(_db, () {
      String? configHash;
      if (emergencyDeclared) {
        final String? declared = emergencyDeclarationRejectOf(
          _db,
          decisionId: decisionId!,
          trustedNowUtc: now!,
        );
        if (declared != null) return (runId: null, rejectCode: declared);
        configHash = openingConfigHashOf(_db, RunMode.live);
      } else if (_db.select(
        "SELECT 1 FROM migration_run WHERE device_id = ? AND role = 'NEW_DEVICE'",
        <Object?>[deviceId],
      ).isNotEmpty) {
        return (runId: null, rejectCode: MigrationStoreCodes.runExists);
      }
      final int seq =
          (_db.select(
                'SELECT COUNT(*) AS n FROM migration_run WHERE run_id LIKE ?',
                <Object?>['mig-${kstDateText(now!)}-%'],
              ).single['n']
              as int) +
          1;
      final String id = migrationRunIdOf(now, seq);
      final String at = now.toIso8601String();
      _db.execute(
        'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          id,
          kind.wire,
          MigrationRole.newDevice.wire,
          deviceId,
          operatorEpoch,
          decisionId,
          at,
        ],
      );
      _db.execute(
        'INSERT INTO migration_step (run_id, step, state, detail_json, at) '
        "VALUES (?, ?, 'DONE', ?, ?)",
        <Object?>[
          id,
          RecoveryStep.restored.wire,
          manifest.toCanonicalJson(),
          at,
        ],
      );
      if (leaseClaimedAtUtc != null) {
        _db.execute(
          'INSERT INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
          "VALUES (?, ?, 'OK', ?, ?) "
          'ON CONFLICT(target) DO UPDATE SET last_ok_at = excluded.last_ok_at, '
          "status = CASE WHEN sync_state.status = 'SEALED' THEN 'OK' ELSE sync_state.status END, "
          'operator_epoch = excluded.operator_epoch, updated_at = excluded.updated_at',
          <Object?>[
            kLeaseSyncTarget,
            leaseClaimedAtUtc.toUtc().toIso8601String(),
            operatorEpoch,
            at,
          ],
        );
      }
      if (emergencyDeclared) {
        _db.execute(
          'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, '
          "reason, reason_code, config_hash) VALUES (?, ?, ?, ?, 'SAFETY', ?, ?, ?, ?)",
          <Object?>[
            decisionId,
            at,
            kstDateText(now),
            RunMode.live.wire,
            P0sStrategyIds.deposit,
            kX1EmergencyDeclaredReason,
            DecisionReasonCodes.x1EmergencyDeclared,
            configHash,
          ],
        );
      }
      closeOpenWindowsOfOldRuns(_db, now);
      return (runId: id, rejectCode: null);
    });
  }
}

/// 🆕 D9g1(R360) — 비상 선언 행을 [db](복원할 live 원장 · 받은 지점 사본도)에 넣을 수 있나 — 거부 = 코드 · 통과 = null(읽기만).
///
/// 차례: 같은 결정 id 가 이미 있음(선언 행 · 그 결정의 복구) = `X1_RUN_EXISTS` → 개시 판 없음 = `OPS_CONFIG_NO_OPENING` →
/// [trustedNowUtc] 의 한국 날이 이미 스탬프됨 = `X1_RESTORE_DAY_STAMPED`. 🔴 복원기(놓기 앞 · 격리 앞)와 복구 시작(트랜잭션 안)이 같은 함수를 본다.
String? emergencyDeclarationRejectOf(
  Database db, {
  required String decisionId,
  required DateTime trustedNowUtc,
}) {
  if (db.select('SELECT 1 FROM decision_log WHERE decision_id = ?', <Object?>[
        decisionId,
      ]).isNotEmpty ||
      db.select(
        "SELECT 1 FROM migration_run WHERE decision_id = ? AND role = 'NEW_DEVICE'",
        <Object?>[decisionId],
      ).isNotEmpty) {
    return MigrationStoreCodes.runExists;
  }
  if (openingConfigHashOf(db, RunMode.live) == null) {
    return OpsConfigCodes.noOpening;
  }
  final Object? stamped = db
      .select('SELECT MAX(authored_date) AS d FROM ledger_daily_hash')
      .single['d'];
  if (stamped is String && kstDateText(trustedNowUtc).compareTo(stamped) <= 0) {
    return X1EmergencyRestoreCodes.dayStamped;
  }
  return null;
}
