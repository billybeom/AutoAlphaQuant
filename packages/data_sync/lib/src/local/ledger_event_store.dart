// 🆕 미결 495 — `L-4` 입출금 · 분배금 기록 저장소(`LEDGER_EVENT_RECORD` · 계약 v1.10 01 §19 · v1.59 01 §67 · 설계 13 §8 R21 · R393).
//
// 🔴 기록 = 한 트랜잭션(`BEGIN IMMEDIATE`): `decision_log` 1 + `ledger_event` 1 + `cash_flow` 0~2 + (지난 날이 바뀌었고 스탬프가 있으면)
//    `ledger_repair` · 상세 1 + `command_inbox` 1. 하나라도 실패하면 전부 되돌린다.
// 🔴 거부 = `command_inbox` 1행만 · 보류(원장 무결성) = 쓰기 0(폼의 원문이 남아 있어 다시 낼 수 있다).
// 🔴 같은 `command_id` 재전달 = 처음 접수 그대로(두 번 적지 않는다).
// 🔴 무효 = 원 줄은 그대로 두고 상쇄 줄을 더한다(append-only) · 한 사건의 무효는 하나(같은 트랜잭션에서 확인).
// 🔴 판정은 core_engine `judgeLedgerEvent`(순수) — 이 파일은 읽기 · 쓰기만 한다(금액 타입 0).
// 🔴 `decision_log.mode` = 연 파일의 [RunMode] — 잘못 연 파일이면 CHECK 가 즉시 실패한다.

import 'package:core_engine/core_engine.dart'
    show
        ExchangeCalendar,
        LedgerEventAccepted,
        LedgerEventCashRow,
        LedgerEventCommand,
        LedgerEventEntry,
        LedgerEventFacts,
        LedgerEventHeld,
        LedgerEventOutcome,
        LedgerEventRejected,
        LedgerRepairPlanRow,
        P0sStrategyIds,
        SelfReportCashFacts,
        StoredLedgerEvent,
        judgeLedgerEvent,
        kLedgerEventDuplicateWindow,
        kstDateText,
        ledgerEventRepairRowOf,
        selfReportStrategiesOf;
import 'package:domain_contracts/domain_contracts.dart'
    show
        CashFlowKind,
        Clock,
        CommandKind,
        CommandReceipt,
        CommandState,
        FlagIds,
        LedgerEventKind,
        LedgerEventRecord,
        OperatingMode,
        RunMode,
        TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database, ResultSet, Row;

import '../market/market_store.dart' show inLedgerTransaction;
import 'cash_close_source.dart' show cashCloseTrailOf;
import 'deposit_ledger.dart' show openingCashTradeDate;
import 'self_report_source.dart' show SqliteSelfReportSource;
import 'sim_ledger_view.dart' show SqliteSimLedgerView;

/// 원장 사건 저장소(원장 한 파일).
class SqliteLedgerEventStore {
  /// 만든다 — [clock] = 기기 시계 · [kr] = KR 거래일 달력.
  SqliteLedgerEventStore(
    this._db, {
    required this.mode,
    required this.clock,
    required this.kr,
  });

  final Database _db;

  /// 이 파일의 실행 모드.
  final RunMode mode;

  /// 기기 시계.
  final Clock clock;

  /// KR 거래일 달력.
  final ExchangeCalendar kr;

  /// 화면이 다시 서는 표(폼 = 최근 기록 · 개시 날 · 보유 종목).
  static const Set<String> watchedTables = <String>{
    'ledger_event',
    'cash_flow',
    'positions',
  };

  static const String _originals =
      'SELECT e.event_id, e.kind, e.effective_date, e.account_alias, e.symbol, e.amount_krw, '
      'e.tax_withheld_krw, e.authored_at, '
      'EXISTS (SELECT 1 FROM ledger_event v WHERE v.reverses_event_id = e.event_id) AS reversed '
      "FROM ledger_event e WHERE e.entry_kind = 'ORIGINAL' ";

  static StoredLedgerEvent _stored(Row r) => StoredLedgerEvent.fromColumns(
    eventId: r['event_id'] as String,
    kind: r['kind'] as String,
    effectiveDate: r['effective_date'] as String,
    accountAlias: r['account_alias'] as String,
    authoredAt: r['authored_at'] as String,
    reversed: r['reversed'] != 0,
    symbol: r['symbol'] as String?,
    amountKrw: r['amount_krw'] as num?,
    taxWithheldKrw: r['tax_withheld_krw'] as num?,
  );

  /// 원장 개시 날(개시 행이 없으면 null).
  TradeDate? openedOn() => switch (openingCashTradeDate(_db)) {
    final String d => TradeDate(d),
    null => null,
  };

  /// 원 사건 한 건(무효 행 · 없는 id = null).
  StoredLedgerEvent? originalOf(String eventId) {
    final ResultSet rs = _db.select(
      '${_originals}AND e.event_id = ?',
      <Object?>[eventId],
    );
    return rs.isEmpty ? null : _stored(rs.first);
  }

  /// 최근 원 사건(적은 차례 거꾸로 · [limit] 줄).
  List<StoredLedgerEvent> recent({required int limit}) => <StoredLedgerEvent>[
    for (final Row r in _db.select(
      '${_originals}ORDER BY e.authored_at DESC, e.event_id DESC LIMIT ?',
      <Object?>[limit],
    ))
      _stored(r),
  ];

  /// `LEDGER_INTEGRITY` 가 서 있나(보류 조건).
  bool integrityBroken() => _db.select(
    'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
    <Object?>[FlagIds.ledgerIntegrity],
  ).isNotEmpty;

  /// 🔴 판정하고 적는다 — 접수증을 돌려준다. [command] 의 와이어는 서 있어야 한다 · [configHash] = 지금 전략 해시 ·
  /// [accountByStrategy] = 전략 → 계좌(가상 현금 · 원장 추정의 계좌 축). 달력 끝 · DB 오류 = 던진다(쓰기 0).
  CommandReceipt submit(
    LedgerEventCommand command, {
    required String configHash,
    required Map<String, String> accountByStrategy,
  }) {
    final LedgerEventRecord record = command.record!;
    if (record.context.runMode != mode) {
      throw StateError('다른 원장의 명령이다: ${record.context.runMode} ≠ $mode');
    }
    return inLedgerTransaction(_db, () {
      final CommandReceipt? replay = _replay(command);
      if (replay != null) return replay;
      final DateTime now = clock.nowUtc().toUtc();
      final LedgerEventOutcome outcome = judgeLedgerEvent(
        commandId: command.commandId,
        record: record,
        facts: _facts(record, accountByStrategy, now),
        kr: kr,
        nowUtc: now,
      );
      final CommandReceipt receipt = command.receipt(
        state: outcome.state,
        stateLabel: outcome.stateLabel,
        rejectCode: outcome is LedgerEventRejected ? outcome.code : null,
        retryCode: outcome is LedgerEventRejected ? outcome.retryCode : null,
        retryLabel: outcome is LedgerEventRejected ? outcome.retryLabel : null,
      );
      final String at = now.toIso8601String();
      switch (outcome) {
        case LedgerEventHeld():
          break;
        case LedgerEventRejected():
          _inbox(command, receipt, at, decisionId: null);
        case LedgerEventAccepted(:final LedgerEventEntry entry):
          _write(command, entry, at, now, configHash);
          _inbox(command, receipt, at, decisionId: entry.decisionId);
      }
      return receipt;
    });
  }

  LedgerEventFacts _facts(
    LedgerEventRecord r,
    Map<String, String> accountByStrategy,
    DateTime now,
  ) {
    final bool sim = mode == RunMode.simInternal;
    // 자동매매는 브로커 대조가 잔고를 맞춘다 — 원장 추정과 견주는 것은 투자 안내(실전 · 브로커 모의)만.
    final bool estimated =
        !sim && r.context.operatingMode == OperatingMode.advisory;
    final List<String> strategies = selfReportStrategiesOf(
      accountByStrategy,
      r.accountAlias,
    );
    final String? target = r.voidsEventId;
    return LedgerEventFacts.ofLedger(
      openedOn: openingCashTradeDate(_db),
      recent: _authoredSince(now.subtract(kLedgerEventDuplicateWindow)),
      integrityBroken: integrityBroken(),
      snapshotThrough: sim ? _snapshotThrough() : null,
      // 🆕 R414(미결 234) — 실전 · 브로커 모의의 출금만(무효의 상쇄 줄은 원 줄의 날짜 그대로다).
      closes: !sim && target == null && r.kind == LedgerEventKind.withdrawal
          ? cashCloseTrailOf(_db)
          : null,
      simCashText: sim && target == null
          ? SqliteSimLedgerView(
              _db,
              account: r.accountAlias,
              strategies: strategies.toSet(),
              clock: clock,
            ).orderableCashTextNow()
          : null,
      cashFacts: estimated && target == null ? _cashFacts(r) : null,
      knownSymbols: estimated ? _knownSymbols(strategies) : null,
      voidTarget: target == null ? null : originalOf(target),
      voidTargetCash: target == null
          ? const <LedgerEventCashRow>[]
          : _cashOf(target),
    );
  }

  SelfReportCashFacts _cashFacts(LedgerEventRecord r) => SqliteSelfReportSource(
    _db,
    clock: clock,
  ).cashFactsOf(r.effectiveDate, r.accountAlias);

  /// 지금 보유 + 사고판 적이 있는 종목(그 계좌의 전략).
  Set<String> _knownSymbols(List<String> strategies) {
    final Set<String> mine = strategies.toSet();
    return <String>{
      for (final Row r in _db.select(
        'SELECT strategy_id, symbol FROM positions UNION '
        'SELECT i.strategy_id, i.symbol FROM executions x '
        'JOIN broker_orders b ON b.broker_order_no = x.broker_order_no '
        'JOIN order_intents i ON i.intent_id = b.intent_id',
      ))
        if (mine.contains(r['strategy_id'])) r['symbol'] as String,
    };
  }

  List<StoredLedgerEvent> _authoredSince(DateTime since) => <StoredLedgerEvent>[
    for (final Row r in _db.select(
      '${_originals}AND e.authored_at >= ? ORDER BY e.authored_at, e.event_id',
      <Object?>[since.toIso8601String()],
    ))
      _stored(r),
  ];

  List<LedgerEventCashRow> _cashOf(String eventId) => <LedgerEventCashRow>[
    for (final Row r in _db.select(
      'SELECT flow_id, kind, amount, trade_date, account_alias FROM cash_flow '
      'WHERE source_event_id = ? ORDER BY flow_id',
      <Object?>[eventId],
    ))
      LedgerEventCashRow(
        flowId: r['flow_id'] as String,
        kind: CashFlowKind.values.firstWhere(
          (CashFlowKind k) => k.wire == r['kind'],
        ),
        amount: (r['amount'] as num).toDouble(),
        tradeDate: TradeDate(r['trade_date'] as String),
        accountAlias: r['account_alias'] as String,
      ),
  ];

  /// 이미 쓴 마감 평가의 마지막 날(R260 F-1 과 같은 셈).
  String? _snapshotThrough() =>
      _db.select('SELECT MAX(trade_date) AS d FROM equity_snapshot').first['d']
          as String?;

  CommandReceipt? _replay(LedgerEventCommand c) {
    final ResultSet rows = _db.select(
      'SELECT kind, state, state_label, reject_reason_code FROM command_inbox WHERE command_id = ?',
      <Object?>[c.commandId],
    );
    if (rows.isEmpty) return null;
    final Row r = rows.single;
    if (r['kind'] != CommandKind.ledgerEventRecord.wire) {
      throw StateError('${c.commandId} — 다른 명령(${r['kind']})의 id 다');
    }
    return c.receipt(
      state: CommandState.values.firstWhere(
        (CommandState s) => s.wire == r['state'],
      ),
      stateLabel: r['state_label'] as String,
      rejectCode: r['reject_reason_code'] as String?,
    );
  }

  void _write(
    LedgerEventCommand c,
    LedgerEventEntry e,
    String at,
    DateTime now,
    String configHash,
  ) {
    final LedgerEventRecord r = e.record;
    _db.execute(
      'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, symbol, '
      'reason, reason_code, config_hash) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        e.decisionId,
        at,
        kstDateText(now),
        mode.wire,
        e.decisionKind,
        P0sStrategyIds.deposit,
        r.symbol,
        e.reason,
        e.reasonCode,
        configHash,
      ],
    );
    _db.execute(
      'INSERT INTO ledger_event (event_id, kind, entry_kind, reverses_event_id, effective_date, '
      'account_alias, symbol, amount_krw, tax_withheld_krw, decision_id, command_id, '
      'authored_by_device_id, authored_at, note) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        e.eventId,
        r.kind.wire,
        e.reversesEventId == null ? 'ORIGINAL' : 'REVERSAL',
        e.reversesEventId,
        r.effectiveDate.yyyyMmDd,
        r.accountAlias,
        r.symbol,
        r.amountKrw?.toDouble(),
        r.taxWithheldKrw?.toDouble(),
        e.decisionId,
        c.commandId,
        c.issuedByDeviceId,
        at,
        r.note,
      ],
    );
    for (final LedgerEventCashRow row in e.cash) {
      _db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, recorded_at, '
        "source_event_id, account_alias) VALUES (?, ?, ?, 'KRW', ?, ?, ?, ?)",
        <Object?>[
          row.flowId,
          row.tradeDate.yyyyMmDd,
          row.amount,
          row.kind.wire,
          at,
          e.eventId,
          row.accountAlias,
        ],
      );
    }
    final LedgerRepairPlanRow? repair = ledgerEventRepairRowOf(
      e,
      chainHash: _lastChainHash(),
      atUtc: now,
    );
    if (repair != null) _repair(repair, at);
  }

  String? _lastChainHash() {
    final ResultSet rs = _db.select(
      'SELECT chain_hash FROM ledger_daily_hash ORDER BY authored_date DESC LIMIT 1',
    );
    return rs.isEmpty ? null : rs.first['chain_hash'] as String;
  }

  void _repair(LedgerRepairPlanRow r, String at) {
    _db.execute(
      'INSERT INTO ledger_repair (repair_id, diff_id, direction, origin_code, decision_id, '
      'evidence_hash, supersedes, applied_at) VALUES (?, ?, ?, ?, ?, ?, NULL, ?)',
      <Object?>[
        r.repairId,
        r.diffId,
        r.direction.wire,
        r.originCode,
        r.decisionId,
        r.evidenceHash,
        at,
      ],
    );
    _db.execute(
      'INSERT INTO ledger_repair_detail (repair_id, recomputed_from, chain_hash, target_json, '
      'evidence_json) VALUES (?, ?, ?, ?, ?)',
      <Object?>[
        r.repairId,
        r.recomputedFrom,
        r.chainHash,
        r.targetJson,
        r.evidenceJson,
      ],
    );
  }

  void _inbox(
    LedgerEventCommand c,
    CommandReceipt r,
    String at, {
    required String? decisionId,
  }) {
    final LedgerEventRecord w = c.record!;
    _db.execute(
      'INSERT INTO command_inbox (command_id, kind, ingested_at, state, state_label, '
      'reject_reason_code, decision_id, run_mode, operating_mode, lease_epoch, payload_digest) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        c.commandId,
        CommandKind.ledgerEventRecord.wire,
        at,
        r.state.wire,
        r.stateLabel,
        r.rejectReasonCode,
        decisionId,
        w.context.runMode.wire,
        w.context.operatingMode.wire,
        w.context.leaseEpoch,
        c.payloadDigest,
      ],
    );
  }
}
