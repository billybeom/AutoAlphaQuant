// 🆕 R446(01 §8 미결 579 · 13 §8 R431 OD3 · OD4) — 오래 쉰 뒤의 안전 정지를 사람이 확인하는 길(X2 재개 게이트 단추).
//
// 🔴 확인 = 저널(`decision_journal`) 한 행뿐이다 — 차단 표시(`RESUME_INCOMPLETE`)를 여기서 내리지 않는다. 다음 재개 회차가 대사 ·
//    결과 모르는 주문을 다시 보고, 보수로 이으며 푼다(그 사이 어긋나면 풀리지 않는다).
// 🔴 어느 정지를 확인했나 = 그 회차 id — 다시 오래 쉬어 새 회차가 안전 정지로 열리면 옛 확인은 쓰이지 않는다(다시 묻는다).
// 🔴 전제 = 재개 R6 · 계절 선택과 한 셈([resumePreconditionsOf]).

import 'dart:convert';

import 'package:core_engine/core_engine.dart'
    show P0sStrategyIds, ResumePreconditions, resumeReleaseRejectCode;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, DecisionJournalKinds, FlagIds, RunMode, TradeDate;
import 'package:sqlite3/sqlite3.dart';

import '../market/market_store.dart' show inLedgerTransaction;
import 'order_ledger.dart' show SqliteOrderLedger;
import 'resume_store.dart' show ResumeRunRow, SqliteResumeStore;

/// 재개가 매매를 다시 풀어도 되는 전제(대사 · 결과 모르는 주문 · 처리 중 주문 · [sim] = simInternal 은 자동 충족).
ResumePreconditions resumePreconditionsOf(Database db, {required bool sim}) =>
    sim
    ? ResumePreconditions(
        reconMismatches: 0,
        unknownOrders: 0,
        residualOrders: 0,
      )
    : ResumePreconditions(
        reconMismatches: db.select(
          'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
          <Object?>[FlagIds.reconMismatch],
        ).length,
        unknownOrders: SqliteOrderLedger.unknownCountOf(db),
        residualOrders: SqliteOrderLedger.residualCountOf(db),
      );

/// [resumeRunId] 의 안전 정지를 사람이 확인한 날(한국 날짜) — 없으면 null.
TradeDate? resumeReleaseDayOf(Database db, String resumeRunId) {
  final ResultSet rs = db.select(
    'SELECT trade_date FROM decision_journal WHERE kind = ? '
    r"AND json_extract(action_taken, '$.resume_run_id') = ? "
    'ORDER BY created_at DESC LIMIT 1',
    <Object?>[DecisionJournalKinds.resumeRelease, resumeRunId],
  );
  return rs.isEmpty ? null : TradeDate(rs.first['trade_date'] as String);
}

/// 사람이 안전 정지를 확인한 가장 늦은 날([through] 까지 · 한국 날짜) — 없으면 null.
///
/// 🔴 재개는 이 날의 앞 세션까지 평가한 것으로 센다 — 평가는 20:30 에야 돌아서, 평가만 보면 확인한 그날의 다음 회차가 또 멈춘다.
TradeDate? resumeConfirmedDayOf(Database db, {required TradeDate through}) {
  final Object? d = db.select(
    'SELECT MAX(trade_date) AS d FROM decision_journal WHERE kind = ? AND trade_date <= ?',
    <Object?>[DecisionJournalKinds.resumeRelease, through.yyyyMmDd],
  ).single['d'];
  return d == null ? null : TradeDate(d as String);
}

/// 안전 정지 확인.
class SqliteResumeRelease {
  /// 만든다 — [runMode] = 이 원장 파일의 실행 모드.
  SqliteResumeRelease(this._db, {required this._runMode, required this._clock});

  final Database _db;
  final RunMode _runMode;
  final Clock _clock;

  /// 지금 확인을 받을 수 없는 까닭 — null = 받을 수 있다(화면 · [confirm] 이 같은 판정을 쓴다).
  String? rejectCode() {
    final SqliteResumeStore store = SqliteResumeStore(_db, clock: _clock);
    final ResumeRunRow? last = store.lastRun();
    return resumeReleaseRejectCode(
      stopped: store.flagActive(),
      mode: last?.mode,
      finished: last?.finishedAtUtc != null,
      released:
          last != null && resumeReleaseDayOf(_db, last.resumeRunId) != null,
      preconditions: resumePreconditionsOf(
        _db,
        sim: _runMode == RunMode.simInternal,
      ),
    );
  }

  /// 확인을 남긴다 — 거부 코드(쓰기 0) · null = 남겼다. [decisionId] = 구현이 지은 새 저널 id · [today] = 한국 날짜.
  String? confirm({required String decisionId, required TradeDate today}) {
    if (decisionId.trim().isEmpty) {
      throw ArgumentError.value(decisionId, 'decisionId', '비었다');
    }
    return inLedgerTransaction(_db, () {
      final String? code = rejectCode();
      if (code != null) return code;
      final ResumeRunRow run = SqliteResumeStore(_db, clock: _clock).lastRun()!;
      _db.execute(
        'INSERT INTO decision_journal(journal_id, trade_date, strategy_id, signal_value, action_taken, '
        'is_deviation, kind, created_at) VALUES (?, ?, ?, ?, ?, 0, ?, ?)',
        <Object?>[
          decisionId,
          today.yyyyMmDd,
          P0sStrategyIds.deposit,
          jsonEncode(<String, Object?>{
            'mode': run.mode.wire,
            'gap_trading_days': run.gapTradingDays,
          }),
          jsonEncode(<String, Object?>{
            'resume_run_id': run.resumeRunId,
            'released': true,
          }),
          DecisionJournalKinds.resumeRelease,
          _clock.nowUtc().toUtc().toIso8601String(),
        ],
      );
      return null;
    });
  }
}
