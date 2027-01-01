// 주문 원장 — core `OrderLedger` 포트의 SQLite 구현(설계 13 §8 R33 D12 · R36 W1~W9 · 04 §3-1 · §1 · 02 §2-4 · §2-6 · §3-2).
//
// 🔴 6.5 COMMIT — [insertIntent] 는 **자동 커밋 한 문장**이다. 돌아오면 그 행은 커밋됐고 별도 커넥션에서 보인다(AC-S04).
//    연결에 열린 트랜잭션이 있으면(누가 BEGIN 해 두었으면) INSERT 하지 않고 StateError — 그 INSERT 는 브로커 호출 뒤
//    롤백될 수 있어 NR-1 이 무력해진다(04 §3-1 v1.5).
// 🔴 상태 전이는 `WHERE status = 앞 상태` 로만 바꾼다 — 바뀐 행이 1 이 아니면 StateError(순서를 건너뛴 기록을 받지 않는다).
// 🔴 브로커 거절은 `error_message` 접두 `BROKER: ` 로 1~5단계 거부와 가른다(orders_today 에 센다 — R33 D22 · R36 W5).
// 🔴 SAF-408 · 410 판정은 SQL 을 직접 돌려 `trading_block` 플래그를 **자동** 설정 · 해제하고 그 결과를 돌려준다 —
//    사람이 해제하는 경로는 없다(`cleared_by = 'auto:SAF-40x'` · 04 §1 v2.11 · v2.15 SF-01 · 파일럿4 `safety/gates.py`).
// 🆕 E10e1 — 체결 원장(`FillLedger` · 설계 13 §8 R38 Z2~Z6 · Z9): 실행 행 · 브로커 주문 누적 · 포지션 · 의도 상태를 한 트랜잭션.
//    🔴 누적 정본 = `broker_orders.raw_response` 에 마지막으로 본 원주문 행의 누적 칸(실행 행 단가는 REAL 이라 Σ 로 되살리지 못한다).
//    🔴 매도가 보유를 넘으면 StateError(원장이 틀렸다 — 쓰지 않는다) · 0 이면 포지션 행을 지운다.
// 🆕 E10e2 — 이월 원장(`CarryLedger`) · 해소 원장(`UnknownLedger`) · 설계 13 §8 R39 T2 · T4 · T9.
//    🔴 논리 id 비교는 `substr(decision_id, 1, n) = '{논리 id}@'` — `LIKE` 를 쓰지 않는다(`_` · `%` 가 와일드카드).
//    🔴 UNKNOWN 해소 거절(`UNKNOWN_NOT_FOUND: `)도 7단계를 지났다 — orders_today · 분할 계획 합에 센다.
// 🆕 E10f — 대사 원장(`ReconLedger` · 설계 13 §8 R40 A2 · A7 · A8): `reconciliation_log` + `ledger_diff`(CANON_BROKER) +
//    `trading_block(RECON_MISMATCH)` 를 한 트랜잭션. 🔴 대사는 플래그를 세우기만 한다(풀기 = `clearReconBlock` 뿐 ·
//    저널 `RECON_CLEAR` 확인은 core `clearRecon`). 🔴 positions · executions 를 고치지 않는다(자동 수정 금지).
// 🆕 E11q-c4 — RECON 해제 «저널 함께 쓰기» 판(`clearReconWithJournal` · 설계 13 §8 R189 · 01 §35 K180~K182 · 미결 206 RECON 몫):
//    사전 저널(`RECON_CLEAR` · 이탈 행) + 해제(플래그 · OPEN 차단 행 RESOLVED · 해제 로그 · MANUAL_ORDER SEV2) + 명령 행 = 한 트랜잭션 ·
//    판정(core `reconClearRejectCode`)도 그 안 · 거부 = 명령 행만 · 같은 command_id = 처음 결과 · 시각 = 기기 시계(신뢰 시각 비의존).

import 'dart:convert' show jsonEncode;

import 'package:core_engine/core_engine.dart'
    show
        CancelledSell,
        BlockBundles,
        BreakerLevel,
        DailyFillRow,
        ExchangeCalendar,
        ExpiredIntent,
        FillApplication,
        FillDelta,
        FillVerdict,
        IntentRow,
        IntentStatus,
        LedgerHolding,
        LedgerOrderFill,
        MissingOrder,
        OpenIntent,
        OrderPathLedger,
        P0sStrategyIds,
        ReconClearance,
        ReconDiff,
        ReconRecord,
        RecordedFill,
        SafetyIncident,
        SplitProgress,
        UnknownIntent,
        averageFillPrice,
        averagePriceAfterBuy,
        demoteToDouble,
        diffSeverityFor,
        isTemporaryOrderBlock,
        kUnknownNotFoundPrefix,
        kstDateText,
        ledgerDiffIdOf,
        kSellUnfilledPrefix,
        logicalIdOf,
        retriesOf,
        sharesDecision,
        manualOrderIncidentOf,
        parseRecordedCancelJson,
        parseRecordedFillJson,
        promoteRatio,
        reconClearRejectCode,
        recordedFillJson,
        sellUnfilledLeft,
        writableOriginCodesFor;
import 'package:core_engine/core_engine.dart' as core show killSwitchActive;
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        DecisionJournalKinds,
        DiffStatus,
        ExecPolicy,
        FlagIds,
        LedgerPair,
        OrderSide,
        OriginCodes,
        RunMode,
        TradeDate;
import 'package:sqlite3/sqlite3.dart';

import '../market/market_store.dart' show inLedgerTransaction;
import 'advice_sql.dart' show hasAdviceSql, strandedReservedSql;
import 'fill_sign_sql.dart' show signedFillSql;
import 'kill_switch_store.dart' show readKillSwitchRecord;
import 'ledger_presence.dart' show settleLedger;

/// 브로커 거절의 `error_message` 접두(R36 W5).
const String kBrokerRejectedPrefix = 'BROKER: ';

/// 접수하기 전에(브로커를 부르기 전) 앱이 멈춰 닫은 의도(SKIPPED)의 `error_message`(R410 · R417 «나가지 못했다»를 이 글로 찾는다 ·
/// 🆕 R424 `planTargetIssued` 도 본다).
const String kNeverSubmittedMessage = 'SUBMIT_INTERRUPTED: 접수하기 전에 앱이 멈췄다';

/// 🆕 R435(01 §8 미결 578) — 다음 세션으로 넘어가는 몫이 있는 의도 행인가(SQL 조건 · `order_intents` 의 별칭 없는 열): 실효된 주문 ·
/// 매도가 덜 팔려 못 산 몫(core `sellUnfilledRow`).
const String carriedIntentSql =
    "(status = 'EXPIRED' OR (status = 'SKIPPED' "
    "AND substr(error_message, 1, ${kSellUnfilledPrefix.length}) = '$kSellUnfilledPrefix'))";

/// 건너뛴(SKIPPED) 의도의 까닭([message])이 «증권사를 부르기 전에 멈춤»인가 — 연습 실행 · 수량 0 은 아니다.
bool skippedBeforeBroker(String? message) =>
    message == kNeverSubmittedMessage || isTemporaryOrderBlock(message);

/// 🆕 E11q-c4 — `command_inbox.kind` · `decision_journal.kind`(RECON 해제 · 계약 `SafetyActionId.reconClear` 와 같은 글자 ·
/// 🆕 미결 220 ⓒ — 계약 `DecisionJournalKinds` 참조 · K294).
const String kReconClearKind = DecisionJournalKinds.reconClear;

/// 🆕 E11q-c4 — RECON 해제 «저널 함께 쓰기» 결과.
class ReconClearWriteResult {
  /// 결과를 만든다.
  const ReconClearWriteResult({
    required this.executed,
    this.replayed = false,
    this.reasonCode,
  });

  /// 풀었나(재전달이면 처음 결과).
  final bool executed;

  /// 같은 command_id 재전달이었나.
  final bool replayed;

  /// 거부 코드(`ReconClearResultCodes` ∪ `JOURNAL_ID_TAKEN`).
  final String? reasonCode;
}

/// orders_today 가 세는 상태 — 7단계(SUBMITTING)에 들어선 것(R33 D22).
const List<IntentStatus> _submittedOrLater = <IntentStatus>[
  IntentStatus.submitting,
  IntentStatus.submitted,
  IntentStatus.filled,
  IntentStatus.partial,
  IntentStatus.cancelled,
  IntentStatus.unknown,
  IntentStatus.expired,
];

/// SAF-410 유예 — 월말 뒤 이 거래일 수까지는 판정 기록이 없어도 막지 않는다(04 §1).
const int kTierBGraceSessions = 3;

/// 로컬 원장 파일 하나의 주문 원장(포트 구현).
final class SqliteOrderLedger implements OrderPathLedger {
  /// 원장을 만든다. [kr] = SAF-410 의 영업일 달력(동결 XKRX · 범위 밖이면 StateError).
  SqliteOrderLedger(
    this._db, {
    required this.mode,
    required this.clock,
    required this.kr,
  });

  final Database _db;

  /// 이 파일의 실행 모드(`order_intents.mode` — 배치 A CHECK 가 잘못 연 파일을 막는다).
  final RunMode mode;

  /// 엔진 시각(`created_at` · `updated_at` · 플래그 시각).
  final Clock clock;

  /// KR 거래소 달력.
  final ExchangeCalendar kr;

  String _now() => clock.nowUtc().toUtc().toIso8601String();

  bool _exists(String sql, [List<Object?> args = const <Object?>[]]) =>
      _db.select(sql, args).isNotEmpty;

  @override
  Future<bool> killSwitchActive() async =>
      // 🆕 E13b — SPEC v2.40 04 §3-6 판정식(48h = 체크리스트 확인부터 · 손으로 고친 행은 못 푼다 · 설계 13 §8 R57 B6).
      core.killSwitchActive(readKillSwitchRecord(_db));

  @override
  Future<BreakerLevel> breakerLevel(TradeDate executionDate) async {
    // 🆕 E13d1 — 집행일 이하 마지막 스냅숏(없으면 NORMAL · 모르는 코드 = 던짐 → 원장 불가 · R60 B1).
    final ResultSet rs = _db.select(
      'SELECT breaker_level FROM equity_snapshot WHERE trade_date <= ? '
      'ORDER BY trade_date DESC LIMIT 1',
      <Object?>[executionDate.yyyyMmDd],
    );
    return rs.isEmpty
        ? BreakerLevel.normal
        : BreakerLevel.fromCode(rs.first['breaker_level'] as String);
  }

  @override
  Future<Set<String>> activeBlockFlags() async {
    // 04 §3-1 ① 판정 SQL — 묶음 밖(표식 · LEDGER_FIX)은 읽지 않는다.
    final List<String> bundle = <String>[
      ...BlockBundles.allOrders,
      ...BlockBundles.newBuys,
      ...BlockBundles.entryAdvice,
    ]..sort();
    final String marks = List<String>.filled(bundle.length, '?').join(', ');
    return <String>{
      for (final Row r in _db.select(
        'SELECT flag_id FROM trading_block '
        'WHERE cleared_at IS NULL AND flag_id IN ($marks)',
        bundle,
      ))
        r['flag_id'] as String,
    };
  }

  @override
  Future<bool> hasUnresolvedUnknown(
    String market,
    String symbol,
    String strategyId,
  ) async => _exists(
    "SELECT 1 FROM order_intents WHERE status = 'UNKNOWN' "
    'AND market = ? AND symbol = ? AND strategy_id = ? LIMIT 1',
    <Object?>[market, symbol, strategyId],
  );

  @override
  Future<bool> strategyRegistered(String strategyId) async => _exists(
    'SELECT 1 FROM strategy_state_current WHERE strategy_id = ?',
    <Object?>[strategyId],
  );

  /// 7단계를 지난 의도의 조건(R33 D22 · R39 T9) — orders_today · 분할 계획 합이 같이 쓴다. 인자 = [_sentArgs].
  static String _sentWhere(String a) {
    final String marks = List<String>.filled(
      _submittedOrLater.length,
      '?',
    ).join(', ');
    return '($a.status IN ($marks) OR '
        "($a.status = 'REJECTED' AND (substr($a.error_message, 1, ?) = ? "
        'OR substr($a.error_message, 1, ?) = ?)))';
  }

  static List<Object?> get _sentArgs => <Object?>[
    for (final IntentStatus s in _submittedOrLater) s.code,
    kBrokerRejectedPrefix.length,
    kBrokerRejectedPrefix,
    kUnknownNotFoundPrefix.length,
    kUnknownNotFoundPrefix,
  ];

  @override
  Future<int> ordersToday(TradeDate tradeDate) async => ordersOn(tradeDate);

  /// 🆕 E11p3d-2b — [ordersToday] 와 같은 셈(동기 · 홈 오늘 요약 · 설계 13 §8 R133).
  int ordersOn(TradeDate tradeDate) =>
      _db.select(
            'SELECT COUNT(*) AS n FROM order_intents i WHERE i.trade_date = ? AND '
            '${_sentWhere('i')}',
            <Object?>[tradeDate.yyyyMmDd, ..._sentArgs],
          ).single['n']
          as int;

  @override
  Future<bool> journalMissing() async {
    // 04 §1 SAF-408 판정 SQL 그대로.
    final bool missing = _exists(
      'SELECT 1 FROM decision_journal WHERE is_deviation = 1 AND '
      '(rationale_before IS NULL OR expected_outcome IS NULL OR rule_cited IS NULL) LIMIT 1',
    );
    _refreshFlag(
      FlagIds.journalMissing,
      blocked: missing,
      reason: '이탈 저널 사전 필드 미작성 (SAF-408)',
      clearedBy: 'auto:SAF-408',
    );
    return missing;
  }

  @override
  Future<bool> tierBUnjudged(TradeDate tradeDate) async {
    final String day = tradeDate.yyyyMmDd;
    final int y = int.parse(day.substring(0, 4));
    final int m = int.parse(day.substring(5, 7));
    final String month = m == 1
        ? '${y - 1}-12'
        : '$y-${(m - 1).toString().padLeft(2, '0')}';
    final TradeDate monthStart = TradeDate('${day.substring(0, 8)}01');
    // 월말 다음 날 ~ 집행일(포함)의 거래일 수 — 동결 XKRX(발주자 결정 5-b · 범위 밖 = StateError).
    int sessions = kr.isSession(tradeDate) ? 1 : 0;
    TradeDate d = tradeDate;
    while (true) {
      final TradeDate prev = kr.nthSessionBefore(d, 1);
      if (prev.yyyyMmDd.compareTo(monthStart.yyyyMmDd) < 0) break;
      sessions++;
      d = prev;
    }
    final bool flagged = _exists(
      'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
      <Object?>[FlagIds.tierBUnjudged],
    );
    if (sessions <= kTierBGraceSessions) return flagged;
    final List<String> unjudged = <String>[
      for (final Row r in _db.select(
        'SELECT s.strategy_id FROM strategy_state_current s '
        'WHERE NOT EXISTS (SELECT 1 FROM tier_b_judgement j '
        'WHERE j.judged_month = ? AND j.strategy_id = s.strategy_id) '
        'ORDER BY s.strategy_id',
        <Object?>[month],
      ))
        r['strategy_id'] as String,
    ];
    _refreshFlag(
      FlagIds.tierBUnjudged,
      blocked: unjudged.isNotEmpty,
      reason: '$month 계층 B 판정 누락: ${unjudged.join(',')} (SAF-410)',
      clearedBy: 'auto:SAF-410',
    );
    return unjudged.isNotEmpty;
  }

  /// 판정 결과로 플래그를 세우거나(없으면) 자동 해제한다(있으면).
  void _refreshFlag(
    String flag, {
    required bool blocked,
    required String reason,
    required String clearedBy,
  }) {
    final bool active = _exists(
      'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
      <Object?>[flag],
    );
    if (blocked && !active) {
      // PK = flag_id — 해제된 옛 행은 새 설정으로 덮는다.
      _db.execute(
        'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?) '
        'ON CONFLICT(flag_id) DO UPDATE SET set_at = excluded.set_at, '
        'reason = excluded.reason, origin_code = NULL, cleared_at = NULL, '
        'cleared_by = NULL, decision_id = NULL',
        <Object?>[flag, _now(), reason],
      );
    } else if (!blocked && active) {
      _db.execute(
        'UPDATE trading_block SET cleared_at = ?, cleared_by = ? '
        'WHERE flag_id = ? AND cleared_at IS NULL',
        <Object?>[_now(), clearedBy, flag],
      );
    }
  }

  @override
  Future<bool> insertIntent(IntentRow row) async {
    if (!_db.autocommit) {
      // 🔴 열린 트랜잭션 안의 INSERT 는 커밋을 보장하지 못한다(6.5).
      throw StateError('열린 트랜잭션 안에서 의도를 예약하지 않는다(04 §3-1 6.5)');
    }
    if (!const <IntentStatus>{
      IntentStatus.reserved,
      IntentStatus.rejected,
      IntentStatus.skipped,
    }.contains(row.status)) {
      throw StateError(
        'INSERT 상태는 RESERVED · REJECTED · SKIPPED 뿐이다: ${row.status.code}',
      );
    }
    final String now = _now();
    try {
      _db.execute(
        'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, '
        'account, strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, '
        'status, config_hash, dry_run, error_message, updated_at, mode, operating_mode) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          row.intentId,
          row.idempotencyKey,
          now,
          row.tradeDate.yyyyMmDd,
          row.market,
          row.account,
          row.strategyId,
          row.decisionId,
          row.symbol,
          row.side.wire,
          row.orderType,
          row.quantity,
          switch (row.limitPrice) {
            final p? => demoteToDouble(p),
            null => null,
          },
          row.status.code,
          row.configHash,
          row.execPolicy == ExecPolicy.dryRun ? 1 : 0,
          row.errorMessage,
          now,
          mode.wire,
          row.operatingMode.wire,
        ],
      );
      return true;
    } on SqliteException catch (e) {
      // NR-6 — UNIQUE · PK 충돌만 «이미 처리됨»이다. 그 밖(CHECK · FK · 디스크)은 그대로 던진다.
      if (e.extendedResultCode == SqlExtendedError.SQLITE_CONSTRAINT_UNIQUE ||
          e.extendedResultCode ==
              SqlExtendedError.SQLITE_CONSTRAINT_PRIMARYKEY) {
        return false;
      }
      rethrow;
    }
  }

  /// [from] 상태인 의도를 [to] 로 바꾼다 — 바뀐 행이 1 이 아니면 StateError.
  void _move(
    String intentId,
    IntentStatus from,
    IntentStatus to, {
    String? message,
  }) {
    _db.execute(
      'UPDATE order_intents SET status = ?, updated_at = ?, error_message = ? '
      'WHERE intent_id = ? AND status = ?',
      <Object?>[to.code, _now(), message, intentId, from.code],
    );
    if (_db.updatedRows != 1) {
      throw StateError(
        '$intentId: ${from.code} → ${to.code} 전이를 할 수 없다(지금 상태가 다르거나 없는 의도)',
      );
    }
  }

  // 🆕 R457(G1-01) — WAL + synchronous NORMAL 은 커밋마다 디스크에 내리지 않는다: 주문을 낸 직후 전원이 나가면 이 행이 사라지고, 같은 날
  // 다시 도는 회차가 같은 주문을 한 번 더 낸다. 그래서 증권사를 부르기 앞에 본 파일까지 내린다([settleLedger]).
  // 🔴 못 내렸으면 던진다(순서기는 증권사를 부르지 않는다) — 행은 SUBMITTING 으로 남고 다음 회차가 «접수 도중 멈춤»으로 잇는다.
  @override
  Future<void> markSubmitting(String intentId) async {
    _move(intentId, IntentStatus.reserved, IntentStatus.submitting);
    if (!settleLedger(_db)) {
      throw StateError('$intentId: 주문 기록을 디스크에 굳히지 못했다 — 이 주문을 보내지 않는다');
    }
  }

  @override
  Future<void> markSubmitted(String intentId, String brokerOrderNo) async {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final ResultSet rows = _db.select(
        'SELECT quantity, updated_at FROM order_intents WHERE intent_id = ? AND status = ?',
        <Object?>[intentId, IntentStatus.submitting.code],
      );
      if (rows.isEmpty) {
        throw StateError('$intentId: SUBMITTING 이 아니다');
      }
      // submitted_at = SUBMITTING 기록 시각(= 브로커 호출 직전 · 02 §3-2 · R36 W6).
      _db.execute(
        'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status, '
        'filled_qty, remaining_qty) VALUES (?, ?, ?, ?, 0, ?)',
        <Object?>[
          brokerOrderNo,
          intentId,
          rows.single['updated_at'],
          IntentStatus.submitted.code,
          rows.single['quantity'],
        ],
      );
      _move(intentId, IntentStatus.submitting, IntentStatus.submitted);
      _db.execute('COMMIT');
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  Future<void> markBrokerRejected(String intentId, String message) async =>
      _move(
        intentId,
        IntentStatus.submitting,
        IntentStatus.rejected,
        message: '$kBrokerRejectedPrefix$message',
      );

  // 🔴 `BROKER: ` 접두를 붙이지 않는다 — 나간 주문으로 세지 않는다([_sentWhere] · `blockedPlanDay`).
  @override
  Future<void> markNotSent(String intentId, String message) async => _move(
    intentId,
    IntentStatus.submitting,
    IntentStatus.rejected,
    message: message,
  );

  @override
  Future<void> markUnknown(String intentId, String message) async => _move(
    intentId,
    IntentStatus.submitting,
    IntentStatus.unknown,
    message: message,
  );

  @override
  Future<void> markSkipped(String intentId, String message) async => _move(
    intentId,
    IntentStatus.reserved,
    IntentStatus.skipped,
    message: message,
  );
  // ── 🆕 E10e1 체결 원장(FillLedger · R38) ─────────────────────────────────

  static const List<String> _openCodes = <String>['SUBMITTED', 'PARTIAL'];

  /// 🆕 R389 — [today] 앞에 접수돼 아직 결과를 적지 못한 주문이 있는 날(날짜 차례 · 비었으면 마칠 마감이 없다).
  static List<TradeDate> openDaysBefore(Database db, TradeDate today) =>
      <TradeDate>[
        for (final Row r in db.select(
          'SELECT DISTINCT i.trade_date FROM order_intents i '
          'JOIN broker_orders b ON b.intent_id = i.intent_id '
          'WHERE i.trade_date < ? AND i.status IN (?, ?) ORDER BY i.trade_date',
          <Object?>[today.yyyyMmDd, ..._openCodes],
        ))
          TradeDate(r['trade_date'] as String),
      ];

  /// 🆕 R451 — [day] 에 낸 주문 가운데 장부 보유가 아직 담지 못했거나 다음 거래일에 다시 낼 것이 있나 — 지금 보유로 새 계획을 세우면 그
  /// 몫을 또 산다. 나가지 않은 것(접수 전 · 거절)과 끝난 것(다 체결 · 취소)은 세지 않는다.
  static bool uncountedOn(Database db, TradeDate day) => db.select(
    'SELECT 1 FROM order_intents WHERE trade_date = ? '
    "AND (status IN (?, ?, 'UNKNOWN', 'SUBMITTING') OR $carriedIntentSql) LIMIT 1",
    <Object?>[day.yyyyMmDd, ..._openCodes],
  ).isNotEmpty;

  /// 🆕 R404(01 §8 미결 504) — [day] 까지 낸 KR 주문 가운데 결과를 아직 모르는 것(저녁 평가가 본다).
  ///
  /// `open` = 열린 주문 수(다시 물으면 풀린다) · `unsure` = 나갔는지 · 체결됐는지 모르는 주문(UNKNOWN · SUBMITTING)의 (계좌 · 종목) —
  /// 사람이 봐야 끝나는 것이 있어(🆕 R410 `resolveMissingOrders` 의 kept) 상태만으로는 언제 끝날지 말할 수 없다.
  static ({int open, Set<(String, String)> unsure}) unsettledUpTo(
    Database db,
    TradeDate day,
  ) {
    int open = 0;
    final Set<(String, String)> unsure = <(String, String)>{};
    for (final Row r in db.select(
      'SELECT account, symbol, status FROM order_intents '
      "WHERE market = 'KR' AND trade_date <= ? AND status IN (?, ?, 'UNKNOWN', 'SUBMITTING') "
      'ORDER BY account, symbol',
      <Object?>[day.yyyyMmDd, ..._openCodes],
    )) {
      if (_openCodes.contains(r['status'])) {
        open++;
      } else {
        unsure.add((r['account'] as String, r['symbol'] as String));
      }
    }
    return (open: open, unsure: unsure);
  }

  @override
  Future<List<OpenIntent>> openIntents(TradeDate tradeDate) async {
    final List<OpenIntent> out = <OpenIntent>[];
    final Set<String> seen = <String>{};
    for (final Row r in _db.select(
      'SELECT i.intent_id, b.broker_order_no, i.trade_date, i.market, i.account, i.strategy_id, '
      'i.symbol, i.side, i.quantity, i.decision_id, i.status FROM order_intents i '
      'JOIN broker_orders b ON b.intent_id = i.intent_id '
      'WHERE i.trade_date = ? AND i.status IN (?, ?) ORDER BY i.created_at, i.intent_id',
      <Object?>[tradeDate.yyyyMmDd, ..._openCodes],
    )) {
      final String id = r['intent_id'] as String;
      if (!seen.add(id)) {
        // 이 판은 의도 하나 = 브로커 주문 하나다(정정 · 재주문 없음) — 둘이면 원장이 틀렸다.
        throw StateError('$id: 브로커 주문이 둘 이상이다');
      }
      out.add(
        OpenIntent(
          intentId: id,
          brokerOrderNo: r['broker_order_no'] as String,
          tradeDate: TradeDate(r['trade_date'] as String),
          market: r['market'] as String,
          account: r['account'] as String,
          strategyId: r['strategy_id'] as String,
          symbol: r['symbol'] as String,
          side: r['side'] == 'BUY' ? OrderSide.buy : OrderSide.sell,
          quantity: r['quantity'] as int,
          decisionId: r['decision_id'] as String,
          status: r['status'] == 'PARTIAL'
              ? IntentStatus.partial
              : IntentStatus.submitted,
        ),
      );
    }
    return out;
  }

  @override
  Future<RecordedFill?> recordedFill(String brokerOrderNo) async {
    final ResultSet rows = _db.select(
      'SELECT raw_response FROM broker_orders WHERE broker_order_no = ?',
      <Object?>[brokerOrderNo],
    );
    if (rows.isEmpty) throw StateError('없는 브로커 주문: $brokerOrderNo');
    final Object? raw = rows.single['raw_response'];
    if (raw == null) return null;
    try {
      return parseRecordedFillJson(raw as String);
    } on FormatException {
      throw StateError('$brokerOrderNo: 기록된 누적의 꼴이 틀렸다');
    }
  }

  @override
  Future<void> applyFill(FillApplication application) async {
    final FillVerdict v = application.verdict;
    final OpenIntent it = v.intent;
    final DailyFillRow? row = v.row;
    if (row == null) throw StateError('${it.intentId}: 원주문 행이 없는 판정은 쓸 수 없다');
    if (application.costs.length != v.deltas.length) {
      throw ArgumentError('체결 행과 비용의 개수가 다르다');
    }
    final String now = application.seenAtUtc.toUtc().toIso8601String();
    _db.execute('BEGIN IMMEDIATE');
    try {
      for (int i = 0; i < v.deltas.length; i++) {
        final FillDelta d = v.deltas[i];
        final c = application.costs[i]; // (commission, tax) — 금액 타입은 core 의 것
        _db.execute(
          'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, '
          'commission, tax, authored_at, fill_origin, cost_source) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          <Object?>[
            d.executionId,
            d.brokerOrderNo,
            now,
            d.quantity,
            demoteToDouble(d.price),
            demoteToDouble(c.commission),
            demoteToDouble(c.tax),
            now,
            // 🆕 E15c1(R83 Y6) — 엔진 내부 가상 체결 = SIMULATED(실계좌 파일은 CHECK 가 거부 — 미결 189).
            mode == RunMode.simInternal ? 'SIMULATED' : 'BROKER',
            'ESTIMATED',
          ],
        );
        _position(it, d, now);
      }
      final int cum = row.cumFilledQty;
      _db.execute(
        'UPDATE broker_orders SET status = ?, filled_qty = ?, remaining_qty = ?, '
        'avg_fill_price = ?, raw_response = ? WHERE broker_order_no = ?',
        <Object?>[
          v.status.code,
          cum,
          row.remainingQty,
          averageFillPrice(row),
          recordedFillJson(row, application.seenAtUtc),
          it.brokerOrderNo,
        ],
      );
      if (_db.updatedRows != 1) {
        throw StateError('없는 브로커 주문: ${it.brokerOrderNo}');
      }
      _db.execute(
        'UPDATE order_intents SET status = ?, error_message = ?, updated_at = ? '
        'WHERE intent_id = ? AND status = ?',
        <Object?>[v.status.code, v.message, now, it.intentId, it.status.code],
      );
      if (_db.updatedRows != 1) {
        throw StateError(
          '${it.intentId}: ${it.status.code} 가 아니다(체결 적용 전이 불가)',
        );
      }
      _db.execute('COMMIT');
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// 포지션 갱신(R38 Z6) — 매수 = 평단 갱신 · 매도 = 수량만 · 음수 = StateError · 0 = 지운다.
  void _position(OpenIntent it, FillDelta d, String now) {
    final ResultSet rows = _db.select(
      'SELECT quantity, avg_price FROM positions WHERE market = ? AND symbol = ? AND strategy_id = ?',
      <Object?>[it.market, it.symbol, it.strategyId],
    );
    final int q0 = rows.isEmpty ? 0 : rows.single['quantity'] as int;
    if (d.side == OrderSide.buy) {
      final int q1 = q0 + d.quantity;
      if (rows.isEmpty) {
        _db.execute(
          'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, '
          'updated_at, entry_decision_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          <Object?>[
            it.market,
            it.symbol,
            it.strategyId,
            q1,
            demoteToDouble(d.price),
            it.tradeDate.yyyyMmDd,
            now,
            it.decisionId,
          ],
        );
        return;
      }
      final double a1 = averagePriceAfterBuy(
        heldQty: q0,
        heldAvg: (rows.single['avg_price'] as num).toDouble(),
        buy: d,
      );
      _db.execute(
        'UPDATE positions SET quantity = ?, avg_price = ?, updated_at = ? '
        'WHERE market = ? AND symbol = ? AND strategy_id = ?',
        <Object?>[q1, a1, now, it.market, it.symbol, it.strategyId],
      );
      return;
    }
    final int q1 = q0 - d.quantity;
    if (q1 < 0) {
      throw StateError(
        '${it.symbol}(${it.strategyId}): 매도 ${d.quantity}주가 보유 $q0주를 넘는다',
      );
    }
    if (q1 == 0) {
      _db.execute(
        'DELETE FROM positions WHERE market = ? AND symbol = ? AND strategy_id = ?',
        <Object?>[it.market, it.symbol, it.strategyId],
      );
    } else {
      _db.execute(
        'UPDATE positions SET quantity = ?, updated_at = ? '
        'WHERE market = ? AND symbol = ? AND strategy_id = ?',
        <Object?>[q1, now, it.market, it.symbol, it.strategyId],
      );
    }
  }

  @override
  Future<void> markUnresolved(String intentId, String message) async {
    _db.execute(
      'UPDATE order_intents SET status = ?, error_message = ?, updated_at = ? '
      'WHERE intent_id = ? AND status IN (?, ?)',
      <Object?>[
        IntentStatus.unknown.code,
        message,
        _now(),
        intentId,
        ..._openCodes,
      ],
    );
    if (_db.updatedRows != 1) {
      throw StateError('$intentId: 열린 의도(SUBMITTED · PARTIAL)가 아니다');
    }
  }

  // ── 🆕 E10e2 이월 원장(CarryLedger · R39 T2 · T4) ───────────────────────────

  /// `substr(decision_id, 1, n) = '{논리 id}@'` 의 인자(n · 접두).
  static List<Object?> _logicalArgs(String logical) {
    final String prefix = '$logical@';
    return <Object?>[prefix.length, prefix];
  }

  /// 🆕 R417 [day] 뒤에 집행하는 월말 계획(정규 · 재판정 child)이 있나 — 있으면 [day] 까지 못 낸 몫은 그 계획이 센다.
  bool replannedAfter(TradeDate day) => _exists(
    "SELECT 1 FROM plan_snapshot WHERE kind = 'REBALANCE' "
    r"AND json_extract(outputs, '$.execution_day') > ? LIMIT 1",
    <Object?>[day.yyyyMmDd],
  );

  /// 🆕 R417 [before] 앞 집행일 가운데 실효된 주문(🆕 R435 매도가 덜 팔려 못 산 몫도)이 있는 날(차례대로) — 새 월말 계획이 갈음한 날은
  /// 뺀다.
  List<TradeDate> expiredDaysBefore(TradeDate before) => <TradeDate>[
    for (final Row r in _db.select(
      'SELECT DISTINCT trade_date FROM order_intents WHERE $carriedIntentSql '
      'AND trade_date < ? ORDER BY trade_date',
      <Object?>[before.yyyyMmDd],
    ))
      if (TradeDate(r['trade_date'] as String) case final TradeDate d
          when !replannedAfter(d))
        d,
  ];

  @override
  Future<List<ExpiredIntent>> expiredIntents(TradeDate tradeDate) async {
    // 🆕 R417(01 §8 미결 535 ⓑ) 뒷날 집행하는 월말 계획(정규 · 재판정 child)이 있으면 그쪽이 남은 차이까지 셌다 → 다시 내면 두 번 산다.
    final bool replanned = replannedAfter(tradeDate);
    final List<ExpiredIntent> out = <ExpiredIntent>[];
    final Set<String> seen = <String>{};
    for (final Row r in _db.select(
      'SELECT i.intent_id, i.decision_id, i.strategy_id, i.symbol, i.side, i.quantity, i.limit_price, i.error_message, '
      'b.broker_order_no, b.filled_qty, b.raw_response FROM '
      '(SELECT * FROM order_intents WHERE trade_date = ? AND $carriedIntentSql) i '
      'LEFT JOIN broker_orders b ON b.intent_id = i.intent_id '
      "WHERE i.status = 'SKIPPED' OR b.intent_id IS NOT NULL ORDER BY i.created_at, i.intent_id",
      <Object?>[tradeDate.yyyyMmDd],
    )) {
      final String id = r['intent_id'] as String;
      if (!seen.add(id)) throw StateError('$id: 브로커 주문이 둘 이상이다');
      final String? no = r['broker_order_no'] as String?;
      int cancelled = 0;
      if (no != null) {
        final Object? raw = r['raw_response'];
        if (raw == null) throw StateError('$no: 실효인데 기록된 누적이 없다');
        try {
          cancelled = parseRecordedCancelJson(raw as String);
        } on FormatException {
          throw StateError('$no: 기록된 취소 확인의 꼴이 틀렸다');
        }
      }
      final String logical = logicalIdOf(r['decision_id'] as String);
      final String strategyId = r['strategy_id'] as String;
      final String symbol = r['symbol'] as String;
      // 첫 집행일은 어느 상태든 센다(막힌 날도 — 보수 · R39 T2) · 🆕 R417 결합 id 는 조각이 겹치면 같은 결정이다.
      final List<(TradeDate, IntentStatus, String?, int)> rows =
          <(TradeDate, IntentStatus, String?, int)>[
            for (final Row o in _db.select(
              'SELECT decision_id, trade_date, status, error_message, quantity FROM order_intents '
              'WHERE strategy_id = ? AND symbol = ? ORDER BY trade_date',
              <Object?>[strategyId, symbol],
            ))
              if (sharesDecision(
                logical,
                logicalIdOf(o['decision_id'] as String),
              ))
                (
                  TradeDate(o['trade_date'] as String),
                  IntentStatus.values.firstWhere(
                    (IntentStatus s) => s.code == o['status'],
                  ),
                  o['error_message'] as String?,
                  o['quantity'] as int,
                ),
          ];
      final List<(TradeDate, IntentStatus, String?)> same =
          <(TradeDate, IntentStatus, String?)>[
            for (final (TradeDate d, IntentStatus s, String? m, _) in rows)
              (d, s, m),
          ];
      // 🆕 R433(01 §8 미결 575 ⓑ) — 뒷날 다시 내려다 «잠깐 막힌» 것은 갈음이 아니다.
      final ({TradeDate? blockedOn, bool reissued}) retried = retriesOf(
        tradeDate,
        same,
      );
      out.add(
        ExpiredIntent(
          intentId: id,
          logicalDecisionId: logical,
          strategyId: strategyId,
          symbol: symbol,
          side: r['side'] == 'BUY' ? OrderSide.buy : OrderSide.sell,
          expiredQty: no == null
              ? sellUnfilledLeft(r['error_message'] as String, tradeDate, rows)
              : (r['quantity'] as int) - (r['filled_qty'] as int) - cancelled,
          firstSession: same.first.$1,
          superseded: replanned || retried.reissued,
          blockedOn: retried.blockedOn,
          unfunded: no == null,
          limitPrice: switch (r['limit_price']) {
            final num v => promoteRatio(v.toDouble()),
            _ => null,
          },
        ),
      );
    }
    return out;
  }

  @override
  Future<List<CancelledSell>> cancelledSells({
    required TradeDate from,
    required TradeDate before,
  }) async => <CancelledSell>[
    for (final Row r in _db.select(
      'SELECT i.account, i.limit_price, i.quantity - COALESCE((SELECT SUM(b.filled_qty) FROM broker_orders b '
      'WHERE b.intent_id = i.intent_id), 0) AS unsold FROM order_intents i '
      "WHERE i.side = 'SELL' AND i.status = 'CANCELLED' AND i.trade_date >= ? AND i.trade_date < ?",
      <Object?>[from.yyyyMmDd, before.yyyyMmDd],
    ))
      (
        account: r['account'] as String,
        unsold: r['unsold'] as int,
        limitPrice: switch (r['limit_price']) {
          final num v => promoteRatio(v.toDouble()),
          _ => null,
        },
      ),
  ];

  @override
  Future<SplitProgress> splitProgress(
    String logicalDecisionId, {
    required String strategyId,
    required String symbol,
    required TradeDate before,
  }) async {
    final Row r = _db.select(
      // 🆕 R493 — 안내도 «낸 것»이다 · 이룬 것 = 그 안내를 따라 적은 수량.
      'SELECT COALESCE(SUM(i.quantity), 0) AS planned, COALESCE(SUM(COALESCE(b.filled_qty, 0) + '
      "COALESCE((SELECT SUM(${signedFillSql('e', 'quantity')}) FROM executions e JOIN advice a "
      'ON a.advice_id = e.advice_id WHERE a.intent_id = i.intent_id), 0)), 0) AS filled '
      'FROM order_intents i LEFT JOIN broker_orders b ON b.intent_id = i.intent_id '
      'WHERE i.strategy_id = ? AND i.symbol = ? AND substr(i.decision_id, 1, ?) = ? '
      'AND i.trade_date < ? AND (${hasAdviceSql('i')} OR ${_sentWhere('i')})',
      <Object?>[
        strategyId,
        symbol,
        ..._logicalArgs(logicalDecisionId),
        before.yyyyMmDd,
        ..._sentArgs,
      ],
    ).single;
    return SplitProgress(
      planned: r['planned'] as int,
      filled: r['filled'] as int,
    );
  }

  // ── 🆕 E10e2 해소 원장(UnknownLedger · R39 T9) ─────────────────────────────

  static const String _noBrokerOrder =
      'NOT EXISTS (SELECT 1 FROM broker_orders b WHERE b.intent_id = i.intent_id)';

  /// 🆕 E14d1(R75 N6) — UNKNOWN 의도 전체 수(브로커 주문이 있든 없든 · 재개 child 전제).
  int unknownCount() => unknownCountOf(_db);

  /// 🆕 R446 — 위와 같은 셈(원장 조립 없이 · 안전 정지 확인 화면).
  static int unknownCountOf(Database db) =>
      db
              .select(
                "SELECT COUNT(*) AS n FROM order_intents WHERE status = 'UNKNOWN'",
              )
              .first['n']!
          as int;

  /// 🆕 E14d1(R75 N6) — RESERVED · SUBMITTING 잔류 수(재개 child 전제 · 보강 (a)).
  int residualCount() => residualCountOf(_db);

  /// 🆕 R446 — 위와 같은 셈(원장 조립 없이 · 안전 정지 확인 화면).
  static int residualCountOf(Database db) =>
      db
              .select(
                'SELECT COUNT(*) AS n FROM order_intents i '
                "WHERE i.status = 'SUBMITTING' OR ${strandedReservedSql('i')}",
              )
              .first['n']!
          as int;

  @override
  Future<List<UnknownIntent>> unknownIntents() async => <UnknownIntent>[
    for (final Row r in _db.select(
      'SELECT i.intent_id, i.trade_date, i.account, i.symbol, i.side, i.quantity, i.limit_price, '
      "i.created_at, i.error_message FROM order_intents i WHERE i.status = 'UNKNOWN' "
      'AND $_noBrokerOrder ORDER BY i.created_at, i.intent_id',
    ))
      UnknownIntent(
        intentId: r['intent_id'] as String,
        tradeDate: TradeDate(r['trade_date'] as String),
        account: r['account'] as String,
        symbol: r['symbol'] as String,
        side: r['side'] == 'BUY' ? OrderSide.buy : OrderSide.sell,
        quantity: r['quantity'] as int,
        limitPrice: (r['limit_price'] as num?)?.toDouble(),
        createdAtUtc: DateTime.parse(r['created_at'] as String).toUtc(),
        errorMessage: r['error_message'] as String?,
      ),
  ];

  @override
  Future<List<String>> submittingOn(TradeDate day) async => <String>[
    for (final Row r in _db.select(
      "SELECT intent_id FROM order_intents WHERE status = 'SUBMITTING' "
      'AND trade_date = ? ORDER BY created_at, intent_id',
      <Object?>[day.yyyyMmDd],
    ))
      r['intent_id'] as String,
  ];

  @override
  Future<Set<String>> linkedOrderNos(Iterable<String> brokerOrderNos) async {
    final List<String> all = brokerOrderNos.toSet().toList();
    final Set<String> out = <String>{};
    for (int i = 0; i < all.length; i += 500) {
      final List<String> part = all.sublist(
        i,
        i + 500 < all.length ? i + 500 : all.length,
      );
      final String marks = List<String>.filled(part.length, '?').join(', ');
      for (final Row r in _db.select(
        'SELECT broker_order_no FROM broker_orders WHERE broker_order_no IN ($marks)',
        part,
      )) {
        out.add(r['broker_order_no'] as String);
      }
    }
    return out;
  }

  @override
  Future<void> linkUnknown(String intentId, String brokerOrderNo) async {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final ResultSet rows = _db.select(
        'SELECT i.quantity, i.created_at FROM order_intents i '
        "WHERE i.intent_id = ? AND i.status = 'UNKNOWN' AND $_noBrokerOrder",
        <Object?>[intentId],
      );
      if (rows.isEmpty) {
        throw StateError('$intentId: 브로커 주문이 없는 UNKNOWN 이 아니다');
      }
      if (_exists(
        'SELECT 1 FROM broker_orders WHERE broker_order_no = ?',
        <Object?>[brokerOrderNo],
      )) {
        throw StateError('$brokerOrderNo: 이미 다른 의도에 붙어 있다');
      }
      // submitted_at = 예약 시각(SUBMITTING 시각은 UNKNOWN 기록이 덮었다 — 이르게 잡힌다 · R39 T5).
      _db.execute(
        'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status, '
        'filled_qty, remaining_qty) VALUES (?, ?, ?, ?, 0, ?)',
        <Object?>[
          brokerOrderNo,
          intentId,
          rows.single['created_at'],
          IntentStatus.submitted.code,
          rows.single['quantity'],
        ],
      );
      _move(intentId, IntentStatus.unknown, IntentStatus.submitted);
      _db.execute('COMMIT');
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  Future<void> rejectUnknown(String intentId, String message) async {
    if (!message.startsWith(kUnknownNotFoundPrefix)) {
      throw ArgumentError.value(
        message,
        'message',
        '`$kUnknownNotFoundPrefix` 접두가 없다',
      );
    }
    _db.execute(
      'UPDATE order_intents AS i SET status = ?, error_message = ?, updated_at = ? '
      "WHERE i.intent_id = ? AND i.status = 'UNKNOWN' AND $_noBrokerOrder",
      <Object?>[IntentStatus.rejected.code, message, _now(), intentId],
    );
    if (_db.updatedRows != 1) {
      throw StateError('$intentId: 브로커 주문이 없는 UNKNOWN 이 아니다');
    }
  }

  @override
  Future<void> noteUnknownMiss(String intentId, String message) async {
    _db.execute(
      'UPDATE order_intents SET error_message = ?, updated_at = ? '
      "WHERE intent_id = ? AND status = 'UNKNOWN'",
      <Object?>[message, _now(), intentId],
    );
    if (_db.updatedRows != 1) throw StateError('$intentId: UNKNOWN 이 아니다');
  }

  // ── 🆕 R410 번호 있는 UNKNOWN(MissingOrderLedger · 01 §8 미결 518) ─────────────

  @override
  Future<List<MissingOrder>> missingOrders(TradeDate before) async =>
      <MissingOrder>[
        for (final Row r in _db.select(
          'SELECT i.intent_id, b.broker_order_no, i.trade_date, i.market, i.account, i.strategy_id, '
          'i.symbol, i.side, i.quantity, i.decision_id, i.error_message FROM order_intents i '
          'JOIN broker_orders b ON b.intent_id = i.intent_id '
          "WHERE i.status = 'UNKNOWN' AND i.trade_date < ? "
          'ORDER BY i.trade_date, i.created_at, i.intent_id',
          <Object?>[before.yyyyMmDd],
        ))
          MissingOrder(
            OpenIntent(
              intentId: r['intent_id'] as String,
              brokerOrderNo: r['broker_order_no'] as String,
              tradeDate: TradeDate(r['trade_date'] as String),
              market: r['market'] as String,
              account: r['account'] as String,
              strategyId: r['strategy_id'] as String,
              symbol: r['symbol'] as String,
              side: r['side'] == 'BUY' ? OrderSide.buy : OrderSide.sell,
              quantity: r['quantity'] as int,
              decisionId: r['decision_id'] as String,
              status: IntentStatus.unknown,
            ),
            r['error_message'] as String?,
          ),
      ];

  @override
  Future<bool> oppositeUnsettled(
    String account,
    String symbol,
    OrderSide side,
  ) async => _exists(
    'SELECT 1 FROM order_intents WHERE account = ? AND symbol = ? AND side <> ? '
    "AND status IN (?, ?, 'UNKNOWN', 'SUBMITTING') LIMIT 1",
    <Object?>[account, symbol, side.wire, ..._openCodes],
  );

  @override
  Future<void> rejectMissing(String intentId, String message) async {
    if (!message.startsWith(kUnknownNotFoundPrefix)) {
      throw ArgumentError.value(
        message,
        'message',
        '`$kUnknownNotFoundPrefix` 접두가 없다',
      );
    }
    _db.execute(
      'UPDATE order_intents AS i SET status = ?, error_message = ?, updated_at = ? '
      "WHERE i.intent_id = ? AND i.status = 'UNKNOWN' AND NOT $_noBrokerOrder",
      <Object?>[IntentStatus.rejected.code, message, _now(), intentId],
    );
    if (_db.updatedRows != 1) {
      throw StateError('$intentId: 브로커 주문이 있는 UNKNOWN 이 아니다');
    }
  }

  /// 🆕 R410 — [before] 앞 집행일에 접수 도중 멈춘 의도(id · 상태) — RESERVED(브로커를 부르기 전) · SUBMITTING(부르는 중).
  List<(String, IntentStatus)> interruptedBefore(
    TradeDate before,
  ) => <(String, IntentStatus)>[
    for (final Row r in _db.select(
      'SELECT i.intent_id, i.status FROM order_intents i '
      "WHERE (i.status = 'SUBMITTING' OR ${strandedReservedSql('i')}) AND i.trade_date < ? "
      'ORDER BY i.created_at, i.intent_id',
      <Object?>[before.yyyyMmDd],
    ))
      (
        r['intent_id'] as String,
        r['status'] == 'RESERVED'
            ? IntentStatus.reserved
            : IntentStatus.submitting,
      ),
  ];

  // ── 🆕 E10f 대사 원장(ReconLedger · R40 A2 · A7 · A8) ─────────────────────────

  /// `reconciliation_log.recon_id` — `{접두}{시각}#{그 시각의 일련}`(열린 트랜잭션 안에서 부른다).
  String _reconLogId(String prefix, String at) {
    final int n =
        _db.select(
              'SELECT COUNT(*) AS n FROM reconciliation_log WHERE run_at = ?',
              <Object?>[at],
            ).single['n']
            as int;
    return '$prefix$at#${n + 1}';
  }

  bool _reconActive() => _exists(
    'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
    <Object?>[FlagIds.reconMismatch],
  );

  @override
  Future<List<LedgerHolding>> krHoldings() async => <LedgerHolding>[
    for (final Row r in _db.select(
      "SELECT strategy_id, symbol, quantity FROM positions WHERE market = 'KR' "
      'ORDER BY strategy_id, symbol',
    ))
      LedgerHolding(
        r['strategy_id'] as String,
        r['symbol'] as String,
        r['quantity'] as int,
      ),
  ];

  @override
  Future<List<LedgerOrderFill>> orderFills(
    TradeDate tradeDate,
  ) async => <LedgerOrderFill>[
    for (final Row r in _db.select(
      'SELECT b.broker_order_no, i.account, i.symbol, '
      // 🆕 E16f2 — 부호 있는 합(REVERSAL = 음수 · R128 K2).
      '(SELECT COALESCE(SUM(${signedFillSql('e', 'quantity')}), 0) FROM executions e '
      'WHERE e.broker_order_no = b.broker_order_no) AS filled '
      'FROM broker_orders b JOIN order_intents i ON i.intent_id = b.intent_id '
      "WHERE i.trade_date = ? AND i.market = 'KR' ORDER BY b.broker_order_no",
      <Object?>[tradeDate.yyyyMmDd],
    ))
      LedgerOrderFill(
        brokerOrderNo: r['broker_order_no'] as String,
        account: r['account'] as String,
        symbol: r['symbol'] as String,
        filledQty: r['filled'] as int,
      ),
  ];

  @override
  Future<String> recordReconciliation(ReconRecord record) async {
    final String at = record.runAtUtc.toUtc().toIso8601String();
    _db.execute('BEGIN IMMEDIATE');
    try {
      final String reconId = _reconLogId('rc-', at);
      _db.execute(
        'INSERT INTO reconciliation_log (recon_id, run_at, matched, discrepancies, action_taken) '
        'VALUES (?, ?, ?, ?, ?)',
        <Object?>[
          reconId,
          at,
          record.matched ? 1 : 0,
          record.discrepanciesJson,
          record.action.code,
        ],
      );
      for (final ReconDiff d in record.blocking) {
        // 같은 날 같은 어긋남 = 같은 행(내용 해시) · 해제 뒤 다시 보이면 다시 연다.
        _db.execute(
          'INSERT INTO ledger_diff (diff_id, pair, axis, authored_date, delta, delta_label, '
          'severity, origin_code, status, detected_at, applicable) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, 1) '
          'ON CONFLICT(diff_id) DO UPDATE SET status = excluded.status, origin_code = NULL, '
          'detected_at = excluded.detected_at WHERE ledger_diff.status <> excluded.status',
          <Object?>[
            ledgerDiffIdOf(record.tradeDate, d),
            LedgerPair.canonBroker.wire,
            d.axis.wire,
            record.tradeDate.yyyyMmDd,
            d.deltaJson,
            d.label,
            // 🆕 E13c1 — 심각도 = 쌍 · 축 규칙(R58 C8 · 브로커 수량 · 체결 = 차단).
            diffSeverityFor(LedgerPair.canonBroker, d.axis).wire,
            DiffStatus.open.wire,
            at,
          ],
        );
      }
      if (record.blocking.isNotEmpty && !_reconActive()) {
        // 🔴 세우기만 — 일치하는 대사도 풀지 않는다(04 §3-5 ④).
        _db.execute(
          'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?) '
          'ON CONFLICT(flag_id) DO UPDATE SET set_at = excluded.set_at, '
          'reason = excluded.reason, origin_code = NULL, cleared_at = NULL, '
          'cleared_by = NULL, decision_id = NULL',
          <Object?>[
            FlagIds.reconMismatch,
            at,
            '잔고 불일치 ${record.blocking.length}건: 재대사 뒤 잔존 (SAF-407 · $reconId)',
          ],
        );
      }
      _db.execute('COMMIT');
      return reconId;
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  Future<bool> reconBlocked() async => _reconActive();

  @override
  Future<bool> reconClearJournalExists(String decisionId) async => _exists(
    'SELECT 1 FROM decision_journal WHERE journal_id = ? AND kind = ?',
    <Object?>[decisionId, DecisionJournalKinds.reconClear],
  );

  @override
  Future<void> clearReconBlock(ReconClearance clearance) async {
    // 🆕 E13c1 — 원인 코드 쓰기 화이트리스트(R58 C7) · 밖이면 아무것도 쓰지 않는다.
    if (!writableOriginCodesFor(LedgerPair.canonBroker)
        .contains(clearance.originCode)) {
      throw ArgumentError.value(
        clearance.originCode,
        'originCode',
        '대사 해제에 쓸 수 없는 원인 코드',
      );
    }
    inLedgerTransaction(_db, () => _clearReconRows(clearance));
  }

  /// 해제 행들(열린 트랜잭션 안에서 부른다) — 플래그 · OPEN 차단 행 RESOLVED · (MANUAL_ORDER) SEV2 · 해제 로그.
  void _clearReconRows(ReconClearance clearance) {
    final String at = clearance.clearedAtUtc.toUtc().toIso8601String();
    _db.execute(
      'UPDATE trading_block SET cleared_at = ?, cleared_by = ?, decision_id = ?, origin_code = ? '
      'WHERE flag_id = ? AND cleared_at IS NULL',
      <Object?>[
        at,
        clearance.clearedBy,
        clearance.decisionId,
        clearance.originCode,
        FlagIds.reconMismatch,
      ],
    );
    if (_db.updatedRows != 1) {
      throw StateError('RECON_MISMATCH 가 서 있지 않다');
    }
    _db.execute(
      'UPDATE ledger_diff SET status = ?, origin_code = ? WHERE pair = ? AND status = ?',
      <Object?>[
        DiffStatus.resolved.wire,
        clearance.originCode,
        LedgerPair.canonBroker.wire,
        DiffStatus.open.wire,
      ],
    );
    final int resolved = _db.updatedRows;
    // 🆕 E13e2 — MANUAL_ORDER = 같은 트랜잭션에 SEV2 postmortem 7일(04 §3-5 ④ · R63 V1 · 다시 = 1건).
    final SafetyIncident? incident = clearance.incident;
    if (incident != null) {
      _db.execute(
        'INSERT OR IGNORE INTO incidents (incident_id, occurred_at, severity, category, description, '
        'resolved_at, postmortem, due_at) VALUES (?, ?, ?, ?, ?, NULL, NULL, ?)',
        <Object?>[
          incident.incidentId,
          incident.occurredAtUtc.toIso8601String(),
          incident.severity,
          incident.category,
          incident.description,
          incident.dueAtUtc.toIso8601String(),
        ],
      );
    }
    // 해제도 로그 한 행(원인 코드를 남긴다 — 04 §3-5 ②). matched = 0 — 대사 판이 아니다.
    _db.execute(
      'INSERT INTO reconciliation_log (recon_id, run_at, matched, discrepancies, action_taken) '
      "VALUES (?, ?, 0, ?, 'CLEARED')",
      <Object?>[
        _reconLogId('rc-clear-', at),
        at,
        jsonEncode(<String, Object?>{
          'origin_code': clearance.originCode,
          'decision_id': clearance.decisionId,
          'cleared_by': clearance.clearedBy,
          'resolved': resolved,
        }),
      ],
    );
  }

  /// 🆕 E11q-c4(설계 13 §8 R189 · 01 §35 K180~K182 · 미결 206 RECON 몫) — RECON 해제 + 사전 저널을 **한 트랜잭션**으로 쓴다
  /// («저널 함께 쓰기» 판 — [clearReconBlock] 은 이미 있는 저널을 전제하고 `BEGIN IMMEDIATE` 라 겹쳐 부를 수 없다).
  /// 판정 = core `reconClearRejectCode`(막힘 없음 → 선택지 밖 원인 코드 → 저널 세 칸 → 저널 id 겹침 · 트랜잭션 안) ·
  /// 저널 = `kind RECON_CLEAR` · 이탈 행(`is_deviation 1` — 세 칸이 차 있어 SAF-408 에 걸리지 않는다) · 저널 id = 구현([journalId]) ·
  /// [clearedBy] = 구현(기기 별칭) · 시각 = 기기 시계([clock] · 신뢰 시각 비의존) · 거부 = 명령 행만 · 같은 command_id = 처음 결과.
  ReconClearWriteResult clearReconWithJournal({
    required String commandId,
    required String payloadDigest,
    required String originCode,
    required String journalId,
    required String clearedBy,
    required String rationaleBefore,
    required String expectedOutcome,
    required String ruleCited,
  }) {
    if (journalId.trim().isEmpty) {
      throw ArgumentError.value(journalId, 'journalId', '비었다');
    }
    if (clearedBy.trim().isEmpty) {
      throw ArgumentError.value(clearedBy, 'clearedBy', '비었다');
    }
    return inLedgerTransaction(_db, () {
      final ResultSet seen = _db.select(
        'SELECT state, reject_reason_code FROM command_inbox WHERE command_id = ?',
        <Object?>[commandId],
      );
      if (seen.isNotEmpty) {
        return ReconClearWriteResult(
          executed: seen.first['state'] == 'EXECUTED',
          replayed: true,
          reasonCode: seen.first['reject_reason_code'] as String?,
        );
      }
      final DateTime at = clock.nowUtc().toUtc();
      final String? code = reconClearRejectCode(
        blocked: _reconActive(),
        originCode: originCode,
        rationaleBefore: rationaleBefore,
        expectedOutcome: expectedOutcome,
        ruleCited: ruleCited,
        journalIdTaken: _exists(
          'SELECT 1 FROM decision_journal WHERE journal_id = ?',
          <Object?>[journalId],
        ),
      );
      if (code != null) {
        _reconCommand(commandId, payloadDigest, at, rejectCode: code);
        return ReconClearWriteResult(executed: false, reasonCode: code);
      }
      _db.execute(
        'INSERT INTO decision_journal(journal_id, trade_date, strategy_id, signal_value, action_taken, '
        'is_deviation, rationale_before, expected_outcome, rule_cited, kind, note, created_at) '
        'VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?, ?, NULL, ?)',
        <Object?>[
          journalId,
          kstDateText(at),
          P0sStrategyIds.deposit,
          jsonEncode(<String, Object?>{
            'flag_id': FlagIds.reconMismatch,
            'origin_code': originCode,
          }),
          jsonEncode(<String, Object?>{
            'recon_mismatch': 'CLEARED',
            'cleared_by': clearedBy.trim(),
          }),
          rationaleBefore.trim(),
          expectedOutcome.trim(),
          ruleCited.trim(),
          kReconClearKind,
          at.toIso8601String(),
        ],
      );
      _clearReconRows(
        ReconClearance(
          originCode: originCode,
          decisionId: journalId,
          clearedBy: clearedBy.trim(),
          clearedAtUtc: at,
          // 04 §3-5 ④ — MANUAL_ORDER 면 SEV2 postmortem(7일)을 같은 트랜잭션에(core `clearRecon` 과 같은 규칙).
          incident: originCode == OriginCodes.manualOrder
              ? manualOrderIncidentOf(decisionId: journalId, clearedAtUtc: at)
              : null,
        ),
      );
      _reconCommand(commandId, payloadDigest, at, decisionId: journalId);
      return const ReconClearWriteResult(executed: true);
    });
  }

  /// RECON 해제 명령 행(`command_inbox` · 규칙 변경 · 서약 저장과 같은 꼴).
  void _reconCommand(
    String commandId,
    String digest,
    DateTime at, {
    String? rejectCode,
    String? decisionId,
  }) => _db.execute(
    'INSERT INTO command_inbox(command_id, kind, ingested_at, state, state_label, reject_reason_code, '
    'decision_id, run_mode, operating_mode, lease_epoch, payload_digest) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, NULL, NULL, NULL, ?)',
    <Object?>[
      commandId,
      kReconClearKind,
      at.toIso8601String(),
      rejectCode == null ? 'EXECUTED' : 'REJECTED',
      rejectCode == null ? '실행됨' : '거부됨: $rejectCode',
      rejectCode,
      decisionId,
      digest,
    ],
  );
}
