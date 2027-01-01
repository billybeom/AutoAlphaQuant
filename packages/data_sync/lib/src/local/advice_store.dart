// 🆕 R493 — 투자 안내 원장(`advice_batch` · `advice` · `advice_transition`)과 그 안내를 따른 기록(`executions` `MANUAL`). 앱 안 모의 전용.
//
// 🔴 안내 = 순서기 6.5 단계의 의도를 받아 적는다([AdviceSink] — 의도 행은 이미 커밋됐다) · 같은 의도를 두 번 받아도 한 건.
// 🔴 같은 (계좌 · 종목 · 전략)의 앞날 열린 안내는 새 안내가 닫는다(`SUPERSEDED`) — 새 계획은 장부로 다시 센 것이라 둘 다 따르면 두 번 산다.
// 🔴 기록 = 체결 1행 + 보유 + 안내 상태 + 전이 + 접수함을 한 트랜잭션으로 · 거부 = 접수함 1행 · 장부 점검 중 = 쓰기 0. 판정 · 글자 = core.
// 🔴 만료는 저장값이 아니라 파생이다(`StoredAdvice.effectiveStatus`) — [lapse] 는 뒤따라 적는 정리일 뿐이다.

import 'dart:convert';
import 'dart:math' show max;

import 'package:core_engine/core_engine.dart'
    show
        AdviceBook,
        AdviceCommand,
        AdviceDeferAccepted,
        AdviceDraft,
        AdviceFillAccepted,
        AdviceFillFact,
        AdviceOutcome,
        AdvicePriceFacts,
        AdviceRecordFacts,
        AdviceRecordTexts,
        AdviceRejected,
        AdviceSkipAccepted,
        ExchangeCalendar,
        FillCostRates,
        FillDelta,
        IntentRow,
        OrderIntentDraft,
        OrderTarget,
        StoredAdvice,
        adviceCountsUnrecorded,
        adviceDraftOf,
        advicePlannedShares,
        averagePriceAfterBuy,
        judgeAdviceDefer,
        judgeAdviceFill,
        judgeAdviceSkip,
        kAdviceBatchHeadline,
        kP0sBuyCostRate,
        killSwitchActive,
        kstDateText,
        logicalIdOf,
        orderTargetFromJson,
        promoteRatio,
        sharesDecision;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AdviceKind,
        AdviceRejectCodes,
        AdviceSkipInput,
        AdviceStatus,
        Clock,
        CommandContext,
        CommandReceipt,
        CommandState,
        FlagIds,
        ManualFillSubmission,
        OperatingMode,
        OrderSide,
        RunMode,
        SleeveId,
        TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database, ResultSet, Row;

import '../market/market_store.dart' show inLedgerTransaction;
import 'fill_sign_sql.dart' show signedFillSql;
import 'kill_switch_store.dart' show readKillSwitchRecord;
import 'sim_ledger_view.dart' show SqliteSimLedgerView;

/// 앞 안내와 이어진 것으로 보는 거래일 수 — 그 사이에 낀 날(앞 안내의 기한 뒤 ~ 새 안내 앞)의 매매는 새 안내가 받는다.
const int kAdviceCatchUpSessions = 5;

/// 안내 원장(모의 파일 하나).
class SqliteAdviceStore implements AdviceBook {
  /// 만든다 — 🔴 앱 안 모의가 아니면 열지 않는다(실전 안내 = E18 몫 · 그 규칙은 아직 없다).
  SqliteAdviceStore(
    this._db, {
    required RunMode mode,
    required this.clock,
    required this.kr,
  }) {
    if (mode != RunMode.simInternal) {
      throw ArgumentError.value(mode, 'mode', '안내 원장은 앱 안 모의에만 있다');
    }
  }

  final Database _db;

  /// 기기 시계.
  final Clock clock;

  /// KR 거래일 달력.
  final ExchangeCalendar kr;

  /// 화면이 다시 서는 표.
  static const Set<String> watchedTables = <String>{
    'advice',
    'advice_transition',
    'executions',
    'trading_block',
  };

  static final String _wire = RunMode.simInternal.wire;

  DateTime get _now => clock.nowUtc().toUtc();
  TradeDate get _today => TradeDate(kstDateText(_now));

  // ── 읽기 ──────────────────────────────────────────────────────────────────

  /// 안내 전부(낸 차례) — [on] = 상태를 재는 날(없으면 오늘).
  List<StoredAdvice> all({TradeDate? on}) {
    final TradeDate today = on ?? _today;
    final Map<String, String> deferred = <String, String>{
      for (final Row r in _db.select(
        'SELECT advice_id, MAX(occurred_at) AS at FROM advice_transition '
        "WHERE cause_code = 'DEFER_CONFIRM' GROUP BY advice_id",
      ))
        r['advice_id'] as String: kstDateText(
          DateTime.parse(r['at'] as String),
        ),
    };
    final List<Row> rows = _db
        .select(
          'SELECT a.*, i.strategy_id AS strategy_id, i.limit_price AS limit_price, '
          '(SELECT COALESCE(SUM(${signedFillSql('e', 'quantity')}), 0) FROM executions e '
          'WHERE e.advice_id = a.advice_id) AS recorded '
          'FROM advice a JOIN order_intents i ON i.intent_id = a.intent_id '
          'ORDER BY a.trade_date, a.created_at, a.rowid',
        )
        .toList();
    String key(Row r) =>
        '${r['account_alias']}|${r['symbol']}|${r['strategy_id']}';
    final Map<String, List<Row>> chain = <String, List<Row>>{};
    for (final Row r in rows) {
      (chain[key(r)] ??= <Row>[]).add(r);
    }
    AdviceStatus statusOf(Row r) => AdviceStatus.values.firstWhere(
      (AdviceStatus s) => s.wire == r['status'],
    );
    bool openAt(Row r) =>
        StoredAdvice.isOpenStatus(statusOf(r)) &&
        today.yyyyMmDd.compareTo(r['valid_until_date'] as String) <= 0;
    final Map<String, bool> open = <String, bool>{
      for (final Row r in rows) r['advice_id'] as String: openAt(r),
    };
    // 🆕 R506 안내마다 제 날의 매매만 받는다(어제 산 것은 어제 안내에 적는다). 앞 안내의 기한과 이 안내 사이에 낀 날만은 받을 안내가 따로
    // 없어 이 안내가 받는다(끝까지 적지 않고 끝난 같은 방향의 앞 안내 · 닷새 안).
    String fromOf(Row r) {
      final List<Row> line = chain[key(r)]!;
      final String day = r['trade_date'] as String;
      final int k = line.indexOf(r) - 1;
      if (k < 0) return day;
      final Row p = line[k];
      final AdviceStatus s = statusOf(p);
      final bool unfinished =
          s == AdviceStatus.superseded ||
          s == AdviceStatus.expired ||
          StoredAdvice.isOpenStatus(s);
      if (!unfinished ||
          p['side'] != r['side'] ||
          (p['trade_date'] as String).compareTo(_sessionsBack(day)) < 0) {
        return day;
      }
      final String next = _sessionAfter(p['valid_until_date'] as String);
      return next.compareTo(day) < 0 ? next : day;
    }

    final Map<String, int> credits = _credits(chain.values);
    return <StoredAdvice>[
      for (final Row r in rows)
        StoredAdvice(
          adviceId: r['advice_id'] as String,
          batchId: r['batch_id'] as String,
          intentId: r['intent_id'] as String,
          decisionId: r['decision_id'] as String,
          issuedAtUtc: DateTime.parse(r['created_at'] as String).toUtc(),
          tradeDate: TradeDate(r['trade_date'] as String),
          validUntil: TradeDate(r['valid_until_date'] as String),
          recordableFrom: TradeDate(fromOf(r)),
          kind: AdviceKind.values.firstWhere(
            (AdviceKind k) => k.wire == r['kind'],
          ),
          symbol: r['symbol'] as String,
          strategyId: r['strategy_id'] as String,
          sleeve: SleeveId.values.firstWhere(
            (SleeveId s) => s.wire == r['sleeve'],
          ),
          side: OrderSide.values.firstWhere(
            (OrderSide s) => s.wire == r['side'],
          ),
          quantity: r['quantity'] as int,
          recorded: r['recorded'] as int,
          priceLow: (r['price_low'] as num?)?.toDouble(),
          priceHigh: (r['price_high'] as num?)?.toDouble(),
          priceRef: (r['price_ref'] as num?)?.toDouble(),
          limited: r['limit_price'] != null,
          isUrgent: r['is_urgent'] == 1,
          reason: r['reason'] as String,
          reasonCode: r['reason_code'] as String,
          sizingLabel: r['sizing_label'] as String,
          accountAlias: r['account_alias'] as String,
          configHash: r['config_hash'] as String,
          status: statusOf(r),
          closeReasonCode: r['close_reason_code'] as String?,
          dependsOn: r['depends_on_advice_id'] as String?,
          dependencyOpen: open[r['depends_on_advice_id']] ?? false,
          replacedBy:
              r['superseded_by'] as String? ??
              switch (chain[key(r)]!) {
                final List<Row> line
                    when (line.last['trade_date'] as String).compareTo(
                          r['trade_date'] as String,
                        ) >
                        0 =>
                  line.last['advice_id'] as String,
                _ => null,
              },
          deferredOn: deferred[r['advice_id']],
          credited: credits[r['advice_id']] ?? 0,
        ),
    ];
  }

  /// 🆕 R506 안내 → 그 수량을 정한 뒤 앞 안내에 적힌 같은 방향의 수량(`StoredAdvice.credited`) — 저장하지 않고 읽을 때마다 센다.
  Map<String, int> _credits(Iterable<List<Row>> chains) {
    final Map<String, int> out = <String, int>{};
    final Map<String, List<(DateTime, int)>> fills =
        <String, List<(DateTime, int)>>{};
    for (final Row e in _db.select(
      "SELECT e.advice_id, e.authored_at, ${signedFillSql('e', 'quantity')} AS q "
      'FROM executions e WHERE e.advice_id IS NOT NULL',
    )) {
      (fills[e['advice_id'] as String] ??= <(DateTime, int)>[]).add((
        DateTime.parse(e['authored_at'] as String),
        e['q'] as int,
      ));
    }
    if (fills.isEmpty) return out;
    final List<(DateTime, String)> plans = <(DateTime, String)>[
      for (final Row p in _db.select(
        "SELECT plan_id, computed_at FROM plan_snapshot WHERE kind = 'REBALANCE' ORDER BY computed_at",
      ))
        (DateTime.parse(p['computed_at'] as String), p['plan_id'] as String),
    ];
    for (final List<Row> line in chains) {
      for (int k = 1; k < line.length; k++) {
        final Row r = line[k];
        final DateTime issued = DateTime.parse(r['created_at'] as String);
        final (DateTime, String)? plan = plans
            .where(((DateTime, String) p) => !p.$1.isAfter(issued))
            .lastOrNull;
        final DateTime floor = plan?.$1 ?? issued;
        final List<(DateTime, int)> after = <(DateTime, int)>[
          for (final Row p in line.take(k))
            if (p['side'] == r['side'] &&
                p['trade_date'] != r['trade_date'] &&
                adviceCountsUnrecorded(
                  decisionId: r['decision_id'] as String,
                  limited: r['limit_price'] != null,
                  earlierDecisionId: p['decision_id'] as String,
                ))
              for (final (DateTime, int) e
                  in fills[p['advice_id']] ?? const <(DateTime, int)>[])
                if (e.$1.isAfter(floor)) e,
        ];
        if (after.isEmpty) continue;
        int before = 0; // 계획을 세운 뒤 · 안내가 나기 전.
        int n = 0; // 안내가 난 뒤.
        for (final (DateTime at, int q) in after) {
          if (at.isAfter(issued)) {
            n += q;
          } else {
            before += q;
          }
        }
        // 월말 계획의 안내는 계획을 세운 때의 보유로 셌다 → 그 뒤에 적은 것도 뺀다. 🔴 다만 안내의 수량은 가진 돈에 맞춰 이미 줄었을 수 있다
        // (앞 안내를 적으면 돈이 준다) → 계획이 사려던 수량에서 빼고, 안내의 수량보다 모자란 만큼만 센다. 그 밖의 안내는 낼 때의 보유로 셌다.
        if (before > 0 && plan != null) {
          final int issuedQty = r['quantity'] as int;
          final int? wanted = _wantedBy(plan.$2, r);
          if (wanted != null) n += max(0, issuedQty - max(0, wanted - before));
        }
        if (n > 0) out[r['advice_id'] as String] = n;
      }
    }
    return out;
  }

  // 월말 계획 [planId] 이 안내 [r] 로 사거나 팔려던 수량 — 그 계획의 안내가 아니면 null(금액 · 수량으로 정한 것이 아니면 안내의 수량).
  int? _wantedBy(String planId, Row r) {
    final Object? o = jsonDecode(
      _db.select(
            'SELECT outputs FROM plan_snapshot WHERE plan_id = ?',
            <Object?>[planId],
          ).single['outputs']
          as String,
    );
    final Object? targets = o is Map<String, Object?> ? o['targets'] : null;
    if (targets is! List<Object?>) return null;
    final String id = logicalIdOf(r['decision_id'] as String);
    final List<OrderTarget> mine = <OrderTarget>[
      for (final Object? t in targets)
        if (t is Map<String, Object?> &&
            t['symbol'] == r['symbol'] &&
            t['strategy_id'] == r['strategy_id'] &&
            sharesDecision('${t['logical_decision_id']}', id))
          orderTargetFromJson(t),
    ];
    if (mine.isEmpty) return null;
    final double? limit = (r['limit_price'] as num?)?.toDouble();
    return (limit == null
            ? null
            : advicePlannedShares(
                mine,
                side: OrderSide.values.firstWhere(
                  (OrderSide s) => s.wire == r['side'],
                ),
                limitPrice: promoteRatio(limit),
                buyCostRate: kP0sBuyCostRate,
              )) ??
        r['quantity'] as int;
  }

  String _sessionAfter(String day) {
    try {
      return kr.nextSession(TradeDate(day)).yyyyMmDd;
    } on StateError {
      return day;
    }
  }

  String _sessionsBack(String day) {
    try {
      return kr
          .nthSessionBefore(TradeDate(day), kAdviceCatchUpSessions)
          .yyyyMmDd;
    } on StateError {
      return day;
    }
  }

  /// 안내 한 건(없으면 null).
  StoredAdvice? byId(String adviceId) =>
      all().where((StoredAdvice a) => a.adviceId == adviceId).firstOrNull;

  /// 장부를 점검하는 중인가(기록을 받지 않는다).
  bool integrityBroken() => _db.select(
    'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
    <Object?>[FlagIds.ledgerIntegrity],
  ).isNotEmpty;

  @override
  int dueOn(TradeDate day) =>
      all(on: day)
          .where((StoredAdvice a) => a.isOpen(day) && a.validUntil == day)
          .length;

  /// 🔴 [account] 에서 아직 따르지 않은 안내가 바꿀 돈(원) — 열린 매도가 들여올 돈 − 열린 매수에 묶인 돈. [issuing] 이 갈음할 매수는 뺀다.
  @override
  double openCashEffect(
    String account,
    List<OrderIntentDraft> issuing, {
    required double costRate,
  }) {
    final TradeDate today = _today;
    final Set<(String, String)> replacing = <(String, String)>{
      for (final OrderIntentDraft d in issuing) (d.strategyId, d.symbol),
    };
    double won = 0;
    for (final StoredAdvice a in all()) {
      if (a.accountAlias != account || !a.isOpen(today)) continue;
      if (a.side == OrderSide.sell) {
        won += a.remaining * _price(a, a.priceLow) * (1 - costRate);
      } else if (!replacing.contains((a.strategyId, a.symbol))) {
        won -= a.remaining * _price(a, a.priceHigh) * (1 + costRate);
      }
    }
    return won;
  }

  @override
  Map<String, int> openSells() {
    final TradeDate today = _today;
    final Map<String, int> out = <String, int>{};
    for (final StoredAdvice a in all()) {
      if (a.side != OrderSide.sell || !a.isOpen(today)) continue;
      out[a.symbol] = (out[a.symbol] ?? 0) + a.remaining;
    }
    return out;
  }

  static double _price(StoredAdvice a, double? p) =>
      p ??
      a.priceRef ??
      (throw StateError('${a.adviceId}: 안내의 가격을 모른다 — 돈을 셀 수 없다'));

  // ── 내기 ──────────────────────────────────────────────────────────────────

  @override
  Future<void> publish(IntentRow row) async {
    if (row.operatingMode != OperatingMode.advisory) {
      throw StateError('${row.intentId}: 안내 모드의 의도가 아니다');
    }
    inLedgerTransaction(_db, () {
      if (_db.select('SELECT 1 FROM advice WHERE intent_id = ?', <Object?>[
        row.intentId,
      ]).isNotEmpty) {
        return;
      }
      final TradeDate day = row.tradeDate;
      _lapse(day);
      final AdviceDraft d = adviceDraftOf(
        row,
        kr: kr,
        previousClose: _closeBefore(row.symbol, day)?.close,
      );
      final String at = _now.toIso8601String();
      final String batchId = 'AB-${day.yyyyMmDd}';
      _db.execute(
        'INSERT OR IGNORE INTO advice_batch (batch_id, trade_date, mode, operating_mode, '
        'intent_batch_id, issued_at, headline, config_hash) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          batchId,
          day.yyyyMmDd,
          _wire,
          OperatingMode.advisory.wire,
          'KR-${day.yyyyMmDd}',
          at,
          kAdviceBatchHeadline,
          d.configHash,
        ],
      );
      final List<StoredAdvice> before = all(on: day);
      // 사는 안내는 같은 계좌의 열린 매도(가장 큰 것)를 먼저 하라고 말한다.
      StoredAdvice? first;
      if (d.side == OrderSide.buy) {
        double most = -1;
        for (final StoredAdvice a in before) {
          if (a.side != OrderSide.sell ||
              a.accountAlias != d.accountAlias ||
              !a.isOpen(day)) {
            continue;
          }
          final double won = a.remaining * (a.priceRef ?? 0);
          if (won > most) {
            most = won;
            first = a;
          }
        }
      }
      _db.execute(
        'INSERT INTO advice (advice_id, batch_id, intent_id, decision_id, mode, trade_date, '
        'valid_until_date, kind, symbol, sleeve, side, quantity, price_low, price_high, price_ref, '
        'is_urgent, reason, reason_code, depends_on_advice_id, account_alias, status, sizing_label, '
        'config_hash, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          d.adviceId,
          batchId,
          d.intentId,
          d.decisionId,
          _wire,
          day.yyyyMmDd,
          d.validUntil.yyyyMmDd,
          d.kind.wire,
          d.symbol,
          d.sleeve.wire,
          d.side.wire,
          d.quantity,
          d.priceLow,
          d.priceHigh,
          d.priceRef,
          d.isUrgent ? 1 : 0,
          d.why.label,
          d.why.code,
          first?.adviceId,
          d.accountAlias,
          AdviceStatus.open.wire,
          d.sizingLabel,
          d.configHash,
          at,
        ],
      );
      for (final StoredAdvice a in before) {
        if (a.accountAlias == d.accountAlias &&
            a.symbol == d.symbol &&
            a.strategyId == d.strategyId &&
            a.tradeDate != day &&
            StoredAdvice.isOpenStatus(a.status)) {
          _move(
            a.adviceId,
            a.status,
            AdviceStatus.superseded,
            'SUPERSEDE',
            at,
            supersededBy: d.adviceId,
          );
        }
      }
      // 🆕 R506 — 계획이 수량을 정한 뒤 이 안내가 나기 전에 앞 안내에 적은 것이 이미 다 채웠다.
      _closeCredited(at);
    });
  }

  // 🆕 R506 앞 안내에 적은 매매가 다 채운 열린 안내를 닫는다(더 따를 것이 없다 — 열어 두면 또 사라는 말이 된다).
  void _closeCredited(String at, {String? commandId, String? fillId}) {
    for (final StoredAdvice a in all()) {
      if (a.credited > 0 &&
          a.remaining == 0 &&
          StoredAdvice.isOpenStatus(a.status)) {
        _move(
          a.adviceId,
          a.status,
          AdviceStatus.filled,
          'RECORD',
          at,
          commandId: commandId,
          fillId: fillId,
        );
      }
    }
  }

  /// 🔴 기한이 지난 열린 안내를 `EXPIRED` 로 적는다 — 적은 수. 화면은 이것을 기다리지 않는다.
  @override
  int lapse() => inLedgerTransaction(_db, () => _lapse(_today));

  int _lapse(TradeDate today) {
    final String at = _now.toIso8601String();
    final ResultSet rows = _db.select(
      "SELECT advice_id, status FROM advice WHERE status IN ('OPEN', 'PARTIAL') "
      'AND valid_until_date < ? ORDER BY advice_id',
      <Object?>[today.yyyyMmDd],
    );
    for (final Row r in rows) {
      _move(
        r['advice_id'] as String,
        AdviceStatus.values.firstWhere(
          (AdviceStatus s) => s.wire == r['status'],
        ),
        AdviceStatus.expired,
        'LAPSE',
        at,
      );
    }
    return rows.length;
  }

  void _move(
    String adviceId,
    AdviceStatus from,
    AdviceStatus to,
    String cause,
    String at, {
    String? supersededBy,
    String? closeReason,
    String? commandId,
    String? fillId,
  }) {
    if (from != to || supersededBy != null || closeReason != null) {
      _db.execute(
        'UPDATE advice SET status = ?, superseded_by = COALESCE(?, superseded_by), '
        'close_reason_code = COALESCE(?, close_reason_code) WHERE advice_id = ? AND status = ?',
        <Object?>[to.wire, supersededBy, closeReason, adviceId, from.wire],
      );
      if (_db.updatedRows != 1) {
        throw StateError('$adviceId: ${from.wire} 인 안내가 아니다');
      }
    }
    final int n =
        _db.select(
              'SELECT COUNT(*) AS n FROM advice_transition WHERE advice_id = ?',
              <Object?>[adviceId],
            ).single['n']
            as int;
    _db.execute(
      'INSERT INTO advice_transition (transition_id, advice_id, from_status, to_status, cause_code, '
      'command_id, fill_id, occurred_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        'AT-$adviceId-${n + 1}',
        adviceId,
        from.wire,
        to.wire,
        cause,
        commandId,
        fillId,
        at,
      ],
    );
  }

  // ── 가격 근거 ─────────────────────────────────────────────────────────────

  static const String _raw =
      'SELECT trade_date, low, high, close, COALESCE(close_unadj, close) AS raw '
      "FROM daily_prices WHERE market = 'KR' AND symbol = ? ";

  ({TradeDate day, double close})? _closeBefore(String symbol, TradeDate day) {
    final ResultSet rs = _db.select(
      '${_raw}AND trade_date < ? ORDER BY trade_date DESC LIMIT 1',
      <Object?>[symbol, day.yyyyMmDd],
    );
    if (rs.isEmpty) return null;
    return (
      day: TradeDate(rs.first['trade_date'] as String),
      close: (rs.first['raw'] as num).toDouble(),
    );
  }

  AdvicePriceFacts? _priceOf(String symbol, TradeDate day) {
    final ResultSet rs = _db.select('${_raw}AND trade_date = ?', <Object?>[
      symbol,
      day.yyyyMmDd,
    ]);
    if (rs.isNotEmpty) {
      // 고가 · 저가는 수정주가 축이다 — 그날의 진짜 값으로 되돌린다(분할 전 날의 값).
      final Row r = rs.first;
      final double k = (r['raw'] as num) / (r['close'] as num);
      double back(Object? v) => k == 1
          ? (v! as num).toDouble()
          : ((v! as num) * k * 100).round() / 100;
      return AdvicePriceFacts.bar(
        day,
        low: back(r['low']),
        high: back(r['high']),
      );
    }
    final ({TradeDate day, double close})? c = _closeBefore(symbol, day);
    return c == null ? null : AdvicePriceFacts.previousClose(c.day, c.close);
  }

  // ── 기록 · 건너뜀 · 미룸 ──────────────────────────────────────────────────

  /// 🔴 안내를 따른 체결을 적는다 — [accountByStrategy] = 전략 → 계좌(가상 현금의 계좌 축) · [leaseSealed] = 다른 폰이 운영 중.
  CommandReceipt record(
    AdviceCommand command,
    ManualFillSubmission submission, {
    required CommandContext context,
    required FillCostRates rates,
    required Map<String, String> accountByStrategy,
    required bool leaseSealed,
  }) => _submit(command, context, leaseSealed, (DateTime now) {
    final String? id = submission.adviceId;
    final List<StoredAdvice> rows = all();
    final StoredAdvice? a = rows
        .where((StoredAdvice x) => x.adviceId == id)
        .firstOrNull;
    // 🆕 R506 같은 자리의 다른 안내 — 그날을 받는 안내 · 뒤 안내에 이미 적은 것 · 겹친 줄을 본다.
    final List<StoredAdvice> others = <StoredAdvice>[
      for (final StoredAdvice x in rows)
        if (a != null &&
            x.adviceId != a.adviceId &&
            x.accountAlias == a.accountAlias &&
            x.symbol == a.symbol &&
            x.strategyId == a.strategyId)
          x,
    ];
    final TradeDate? day = submission.input.tradeDate;
    return judgeAdviceFill(
      submission.input,
      retryCodes: submission.retryCodes.toSet(),
      facts: AdviceRecordFacts(
        advice: a,
        held: a == null ? 0 : _held(a),
        cashText: a == null ? '0' : _cash(a.accountAlias, accountByStrategy),
        fills: a == null ? const <AdviceFillFact>[] : _fillsOf(a.adviceId),
        price: a == null || day == null ? null : _priceOf(a.symbol, day),
        others: others,
        otherFills: <AdviceFillFact>[
          for (final StoredAdvice x in others)
            if (x.side == a!.side) ..._fillsOf(x.adviceId),
        ],
        sellUnrecorded: rows.any(
          (StoredAdvice x) =>
              x.side == OrderSide.sell &&
              x.accountAlias == a?.accountAlias &&
              x.tradeDate == a?.tradeDate &&
              x.canRecord,
        ),
      ),
      rates: rates,
      kr: kr,
      nowUtc: now,
    );
  });

  /// 🔴 건너뛴다.
  CommandReceipt skip(
    AdviceCommand command,
    String adviceId,
    AdviceSkipInput input, {
    required CommandContext context,
    required bool leaseSealed,
  }) => _submit(
    command,
    context,
    leaseSealed,
    (DateTime now) =>
        judgeAdviceSkip(byId(adviceId), input.reason, nowUtc: now),
  );

  /// 🔴 확인을 하루 미룬다.
  CommandReceipt defer(
    AdviceCommand command,
    String adviceId, {
    required CommandContext context,
    required bool leaseSealed,
  }) => _submit(
    command,
    context,
    leaseSealed,
    (DateTime now) => judgeAdviceDefer(byId(adviceId), nowUtc: now),
  );

  CommandReceipt _submit(
    AdviceCommand c,
    CommandContext context,
    bool leaseSealed,
    AdviceOutcome Function(DateTime now) judge,
  ) => inLedgerTransaction(_db, () {
    final CommandReceipt? replay = _replay(c);
    if (replay != null) return replay;
    final DateTime now = _now;
    final String at = now.toIso8601String();
    if (integrityBroken()) {
      return c.receipt(
        state: CommandState.heldForIntegrity,
        stateLabel: AdviceRecordTexts.held,
      );
    }
    final AdviceOutcome o;
    if (context.runMode != RunMode.simInternal ||
        context.operatingMode != OperatingMode.advisory) {
      o = const AdviceRejected(
        AdviceRejectCodes.operatingModeMismatch,
        AdviceRecordTexts.wrongMode,
      );
    } else if (leaseSealed) {
      o = const AdviceRejected(
        AdviceRejectCodes.leaseExpired,
        AdviceRecordTexts.leaseSealed,
      );
    } else {
      // 저장 상태를 오늘에 맞춰 둔다 — 늦은 기록의 전이가 «만료 → 만료»로 남는다.
      _lapse(_today);
      o = judge(now);
    }
    final CommandReceipt r;
    switch (o) {
      case AdviceRejected():
        r = c.refuse(o);
      case AdviceFillAccepted():
        _writeFill(c, o, at, now);
        r = c.receipt(
          state: CommandState.executed,
          stateLabel: o.backdate > 0
              ? AdviceRecordTexts.recordedLate
              : AdviceRecordTexts.recorded,
        );
      case AdviceSkipAccepted():
        _move(
          o.advice.adviceId,
          o.advice.status,
          AdviceStatus.skipped,
          'SKIP',
          at,
          closeReason: o.reason.wire,
          commandId: c.commandId,
        );
        r = c.receipt(
          state: CommandState.executed,
          stateLabel: AdviceRecordTexts.skipped,
        );
      case AdviceDeferAccepted():
        _move(
          o.advice.adviceId,
          o.advice.status,
          o.advice.status,
          'DEFER_CONFIRM',
          at,
          commandId: c.commandId,
        );
        r = c.receipt(
          state: CommandState.executed,
          stateLabel: AdviceRecordTexts.deferred,
        );
    }
    _inbox(c, context, r, at);
    return r;
  });

  int _held(StoredAdvice a) {
    final ResultSet rs = _db.select(
      "SELECT quantity FROM positions WHERE market = 'KR' AND symbol = ? AND strategy_id = ?",
      <Object?>[a.symbol, a.strategyId],
    );
    return rs.isEmpty ? 0 : rs.first['quantity'] as int;
  }

  String _cash(String account, Map<String, String> accountByStrategy) =>
      SqliteSimLedgerView(
        _db,
        account: account,
        strategies: <String>{
          for (final MapEntry<String, String> e in accountByStrategy.entries)
            if (e.value == account) e.key,
        },
        clock: clock,
      ).orderableCashTextNow();

  List<AdviceFillFact> _fillsOf(String adviceId) => <AdviceFillFact>[
    for (final Row r in _db.select(
      'SELECT trade_date, quantity, price, authored_at FROM executions e '
      "WHERE e.advice_id = ? AND e.fill_kind <> 'REVERSAL' AND NOT EXISTS "
      '(SELECT 1 FROM executions v WHERE v.reverses_fill_id = e.execution_id) ORDER BY e.rowid',
      <Object?>[adviceId],
    ))
      AdviceFillFact(
        tradeDate: TradeDate(r['trade_date'] as String),
        quantity: r['quantity'] as int,
        price: (r['price'] as num).toDouble(),
        authoredAtUtc: DateTime.parse(r['authored_at'] as String).toUtc(),
      ),
  ];

  void _writeFill(
    AdviceCommand c,
    AdviceFillAccepted f,
    String at,
    DateTime now,
  ) {
    final StoredAdvice a = f.advice;
    final String fillId = 'M-${c.commandId}';
    // 거래한 시각은 묻지 않는다 — 지난 날 = 그날 마감(15:30) · 오늘 = 지금(마감 뒤면 마감).
    final DateTime close = DateTime.parse('${f.tradeDate.yyyyMmDd}T06:30:00Z');
    final bool stopped = killSwitchActive(readKillSwitchRecord(_db));
    _db.execute(
      'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, commission, '
      'tax, authored_at, fill_origin, fill_kind, advice_id, authored_by_device_id, '
      'backdate_trading_days, cost_source, off_hour_trade, during_halt, price_range_source_date, '
      'account_alias, trade_date, market, symbol, side, strategy_id, decision_id, prefilled_fields, '
      'estimated_costs) '
      "VALUES (?, NULL, ?, ?, ?, ?, ?, ?, 'MANUAL', 'ORIGINAL', ?, ?, ?, ?, ?, ?, ?, ?, ?, 'KR', ?, ?, ?, ?, ?, ?)",
      <Object?>[
        fillId,
        (now.isBefore(close) ? now : close).toIso8601String(),
        f.quantity,
        f.price,
        f.commission,
        f.tax,
        at,
        a.adviceId,
        c.deviceId,
        f.backdate,
        f.estimated.isEmpty ? 'USER_ENTERED' : 'ESTIMATED',
        f.offHour ? 1 : 0,
        stopped ? 1 : 0,
        f.priceSourceDay?.yyyyMmDd,
        a.accountAlias,
        f.tradeDate.yyyyMmDd,
        a.symbol,
        a.side.wire,
        a.strategyId,
        a.decisionId,
        f.prefilled.isEmpty ? null : jsonEncode(f.prefilled),
        f.estimated.isEmpty ? null : jsonEncode(f.estimated),
      ],
    );
    _position(a, f, at);
    _move(
      a.adviceId,
      a.status,
      f.toStatus,
      f.late ? 'LATE_FILL' : 'RECORD',
      at,
      commandId: c.commandId,
      fillId: fillId,
    );
    _closeCredited(at, commandId: c.commandId, fillId: fillId);
  }

  // 보유 — 주문 원장의 체결 적용과 같은 규칙(매수 = 평단 갱신 · 매도 = 수량만 · 0 = 지운다).
  void _position(StoredAdvice a, AdviceFillAccepted f, String at) {
    final List<Object?> key = <Object?>[a.symbol, a.strategyId];
    final ResultSet rows = _db.select(
      "SELECT quantity, avg_price FROM positions WHERE market = 'KR' AND symbol = ? AND strategy_id = ?",
      key,
    );
    final int q0 = rows.isEmpty ? 0 : rows.single['quantity'] as int;
    if (a.side == OrderSide.buy) {
      if (rows.isEmpty) {
        _db.execute(
          'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, '
          "updated_at, entry_decision_id) VALUES ('KR', ?, ?, ?, ?, ?, ?, ?)",
          <Object?>[
            ...key,
            f.quantity,
            f.price,
            f.tradeDate.yyyyMmDd,
            at,
            a.decisionId,
          ],
        );
        return;
      }
      final double avg = averagePriceAfterBuy(
        heldQty: q0,
        heldAvg: (rows.single['avg_price'] as num).toDouble(),
        buy: FillDelta(
          executionId: 'M',
          brokerOrderNo: 'M',
          symbol: a.symbol,
          side: OrderSide.buy,
          quantity: f.quantity,
          price: promoteRatio(f.price),
          cumulativeQuantity: f.quantity,
          cumulativeAmount: promoteRatio(f.price * f.quantity),
        ),
      );
      _db.execute(
        'UPDATE positions SET quantity = ?, avg_price = ?, updated_at = ? '
        "WHERE market = 'KR' AND symbol = ? AND strategy_id = ?",
        <Object?>[q0 + f.quantity, avg, at, ...key],
      );
      return;
    }
    final int q1 = q0 - f.quantity;
    if (q1 < 0) throw StateError('${a.symbol}: 가진 것보다 많이 판 기록이다');
    if (q1 == 0) {
      _db.execute(
        "DELETE FROM positions WHERE market = 'KR' AND symbol = ? AND strategy_id = ?",
        key,
      );
    } else {
      _db.execute(
        'UPDATE positions SET quantity = ?, updated_at = ? '
        "WHERE market = 'KR' AND symbol = ? AND strategy_id = ?",
        <Object?>[q1, at, ...key],
      );
    }
  }

  CommandReceipt? _replay(AdviceCommand c) {
    final ResultSet rows = _db.select(
      'SELECT kind, state, state_label, reject_reason_code FROM command_inbox WHERE command_id = ?',
      <Object?>[c.commandId],
    );
    if (rows.isEmpty) return null;
    final Row r = rows.single;
    if (r['kind'] != c.kind.wire) {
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

  void _inbox(
    AdviceCommand c,
    CommandContext context,
    CommandReceipt r,
    String at,
  ) => _db.execute(
    'INSERT INTO command_inbox (command_id, kind, ingested_at, state, state_label, '
    'reject_reason_code, decision_id, run_mode, operating_mode, lease_epoch, payload_digest) '
    'VALUES (?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?)',
    <Object?>[
      c.commandId,
      c.kind.wire,
      at,
      r.state.wire,
      r.stateLabel,
      r.rejectReasonCode,
      context.runMode.wire,
      context.operatingMode.wire,
      context.leaseEpoch,
      c.payloadDigest,
    ],
  );
}
