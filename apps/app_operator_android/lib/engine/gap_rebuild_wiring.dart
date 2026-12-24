// 🆕 R407 — 새 폰 «빈 기간 다시 계산» 조립(01 §8 미결 375 ⓐ · 06 X1-4 · data_sync `SqliteGapRebuild`).
//
// 🔴 계산 · 판정 · 쓰기 = data_sync — 여기는 재료만 잇는다: 설정(실전 개시 판) · 운영 방식 · 계좌 브로커(`cashBrokersFor` — 주문 잡과 같은
//    KIS 계좌 조립 · 체결 · 잔고 조회만 부른다 · 주문 0).
// 🔴 못 하면 던진다(지어내지 않는다 · 끝 0) — 설정 없음 · 운영 방식 없음 · 브로커 미조립 · 조회 실패.

import 'package:core_engine/core_engine.dart' show P0sOpsConfig, TrustedClock;
import 'package:data_sync/data_sync.dart'
    show
        GapRebuildReport,
        OpsConfigRead,
        OpsConfigReady,
        SqliteGapRebuild,
        SqliteModeStore,
        SqliteOrderLedger,
        currentP0sOpsConfig;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, LedgerFile, OperatingMode, RunMode;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart' show JobCalendars;

import 'data_job_runners.dart' show JobParts;
import 'ledger_job_runners.dart' show cashBrokersFor;

/// 잡 이름(브로커 미조립 사유에 실린다).
const String kGapRebuildJob = 'x1_gap_rebuild';

/// 🔴 복원한 live 원장 [db] 의 갭 재구성 한 번.
Future<GapRebuildReport> operatorGapRebuild({
  required Database db,
  required String deviceId,
  required TrustedClock trusted,
  required Clock clock,
  required JobCalendars calendars,
  required JobParts parts,
}) async {
  final OpsConfigRead read = currentP0sOpsConfig(db, RunMode.live);
  if (read is! OpsConfigReady) throw StateError('X1 갭 재구성: 실전 개시 설정 없음');
  final P0sOpsConfig config = read.config;
  final OperatingMode operatingMode =
      SqliteModeStore(db, LedgerFile.live, clock: clock).operatingMode() ??
      (throw StateError('X1 갭 재구성: 운영 방식 없음'));
  return SqliteGapRebuild(
    db,
    deviceId: deviceId,
    trusted: trusted,
    kr: calendars.kr,
    ledger: SqliteOrderLedger(
      db,
      mode: RunMode.live,
      clock: clock,
      kr: calendars.kr,
    ),
  ).run(
    brokers: cashBrokersFor(
      db: db,
      runMode: RunMode.live,
      clock: clock,
      parts: parts,
      cfg: config,
      job: kGapRebuildJob,
    ),
    accountByStrategy: config.human.accountByStrategy,
    configHash: config.configHash,
    operatingMode: operatingMode,
    costs: config.fillCosts,
  );
}
