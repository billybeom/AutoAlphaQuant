// `seasonal_a` 본체 · 계절 대상 · POT 현금 흐름(설계 13 §8 R49 Q1~Q9 · 🆕 06 M1-28 셋째 몫 · 발주자 결정 2026-11-04).
//
// 🔴 판정 날 = 그 달 마지막 3 KR 세션의 첫날 08:00 — 그 밖의 날은 할 일 없음(성공). 입력 = 직전 세션 값.
// 🔴 판정 1건 = `rebalance_event`(SEASONAL) + `decision_log` 한 트랜잭션 · 같은 기준 월말 판정이 있으면 아무것도 안 함(멱등).
// 🔴 연기 계수 = 이번 시즌(10월 1일부터) 마지막 SEASONAL 판정의 «판정 뒤 연기 횟수» · 새 표 0.
// 🔴 POT 현금 = 체결에서 다시 센다(마지막 POT 청산 판정 날부터 · `SEAS-A-OUT` 매도 순대금 + POT 매도 순대금 − POT 매수 대금) —
//    월말 계획기의 POT 입력. 예약 원화 = 0(S7).
// 🆕 R424(01 §8 미결 513 · 519 ⓑ · 04 §3-1 v2.42 ③) — 놓친 판정은 그 사흘 안의 다음 주문 잡이 다시 본다([SeasonalAJob.runMissed]):
//    청산 = 남은 날로 판다 · 진입 = 사람이 고를 때까지 막아 둔다(BLOCKED). 늦게 한 판정 = `trigger_snapshot` 의 `late: true`.
// 🆕 R504(01 §8 미결 624 · 630 · 567 ⓒ) — 계절 셈이 예상 밖의 값으로 깨져도 그 몫만 건너뛰고 알린다([SeasonalTargetSource]) · 창이 끝나도록
//    못 낸 대상을 센다([unissuedSeasonalTargets] — 말하는 것은 재개).
// 🆕 R247(R50 T10) — 진입 금액 × 계층 B 상한(P0S_A · PROBATION 0.5 · RETIRED 0 · `p0sRiskCapsOf`) · 덜 산 몫 = 원화 = 회수처 C.

import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';

import '../local/advice_sql.dart' show kFillOwnerJoinSql, strandedReservedSql;
import '../local/fill_sign_sql.dart' show signedFillSql;
import '../local/job_run_store.dart' show SqliteJobRunLog;
import '../local/order_ledger.dart' show SqliteOrderLedger, skippedBeforeBroker;
import '../local/planned_work_store.dart'
    show
        movePlannedWork,
        plannedWorkIdOf,
        registerPlannedWork,
        seasonalPlanOneLine;
import '../local/seasonal_exit.dart';
import '../market/market_ids.dart' show MarketSymbols;
import '../market/market_store.dart';
import 'daily_jobs.dart';
import 'plan_data_refill.dart';
import 'tier_b_step.dart' show p0sRiskCapsOf;

/// 판정 실패 — 🔴 사유 = 종목 · 계좌 별칭 · 날짜만(금액 0). 아무것도 쓰지 않았다.
class SeasonalAError implements Exception {
  /// 실패를 만든다.
  const SeasonalAError(this.reason);

  /// 사유.
  final String reason;

  @override
  String toString() => 'SeasonalAError($reason)';
}

/// 🆕 R424(미결 513) — 판정에 쓸 종가(A · 가진 종목)가 비어 있다.
class SeasonalADataGapError extends SeasonalAError {
  /// 실패를 만든다.
  const SeasonalADataGapError(super.reason);

  @override
  String toString() => 'SeasonalADataGapError($reason)';
}

/// 계절 판정 행 id.
String seasonalEventIdOf(String anchor) => 'REB-SEAS-$anchor';

/// 판정 종류 → 논리 결정 id.
String seasonalDecisionIdOf(SeasonalAOutcome o, TradeDate anchor) =>
    switch (o) {
      SeasonalAOutcome.enter ||
      SeasonalAOutcome.lateEnter => DecisionIds.seasonalAEntry(anchor),
      SeasonalAOutcome.exit => DecisionIds.seasonalAExit(anchor),
      SeasonalAOutcome.defer ||
      SeasonalAOutcome.breakerSkip ||
      SeasonalAOutcome.nothing => 'SEAS-A-GATE-${anchor.yyyyMmDd}',
    };

/// `seasonal_a` 보고.
class SeasonalAReport implements DailyJobReport {
  /// 보고를 만든다.
  const SeasonalAReport({
    required this.decisionDay,
    this.anchor,
    this.outcome,
    this.created = false,
    this.targetShares = 0,
    this.liquidatePot = false,
    this.alerts = const <String>{},
  });

  /// 판정 날이었나.
  final bool decisionDay;

  /// 기준 월말.
  final String? anchor;

  /// 판정 종류(할 일 없음 = null 또는 nothing).
  final SeasonalAOutcome? outcome;

  /// 이번에 썼나.
  final bool created;

  /// A 목표 주수.
  final int targetShares;

  /// POT 청산.
  final bool liquidatePot;

  @override
  final Set<String> alerts;

  /// 🆕 R424 — 알림을 단 같은 보고.
  SeasonalAReport withAlerts(Set<String> alerts) => SeasonalAReport(
    decisionDay: decisionDay,
    anchor: anchor,
    outcome: outcome,
    created: created,
    targetShares: targetShares,
    liquidatePot: liquidatePot,
    alerts: alerts,
  );

  @override
  String toString() =>
      'SeasonalAReport(${decisionDay ? '판정 날 $anchor · ${outcome?.reasonCode ?? 'NONE'}${created ? ' · 새로' : ''}' : '할 일 없음'})';
}

String? _anchorIfDecisionDay(ExchangeCalendar kr, TradeDate today, int days) {
  if (!kr.isSession(today)) return null;
  TradeDate d = today;
  final String month = today.yyyyMmDd.substring(0, 7);
  while (!kr.isLastSessionOfMonth(d)) {
    d = kr.nextSession(d);
    if (d.yyyyMmDd.substring(0, 7) != month) return null;
  }
  final List<TradeDate> exec = seasonalExecutionDays(kr, d, days);
  return exec.first == today ? d.yyyyMmDd : null;
}

/// 🆕 R424 — [today] 가 든 판정 창(그 달 마지막 [days] 세션), 아직 그 앞이면 지난달 창.
List<TradeDate> _latestWindow(ExchangeCalendar kr, TradeDate today, int days) {
  TradeDate d = today;
  for (int i = 1; i < days && !kr.isLastSessionOfMonth(d); i++) {
    d = kr.nextSession(d);
  }
  if (!kr.isLastSessionOfMonth(d)) {
    d = kr.nthSessionBefore(today, 1);
    while (!kr.isLastSessionOfMonth(d)) {
      d = kr.nthSessionBefore(d, 1);
    }
  }
  return seasonalExecutionDays(kr, d, days);
}

Map<String, Object?>? _latestSeasonal(
  Database db, {
  String? before,
  String? from,
}) {
  final ResultSet rs = db.select(
    "SELECT trigger_snapshot FROM rebalance_event WHERE kind = 'SEASONAL' "
    'AND trade_date < ? AND trade_date >= ? ORDER BY trade_date DESC LIMIT 1',
    <Object?>[before ?? '9999-12-31', from ?? '0000-01-01'],
  );
  return rs.isEmpty
      ? null
      : jsonDecode(rs.first['trigger_snapshot'] as String)
            as Map<String, Object?>;
}

/// `seasonal_a`(매 KR 평일 08:00 · 판정 날에만 · R49).
class SeasonalAJob {
  /// 잡을 만든다 — [aSymbol] = 슬리브 A 종목(설정 값 · R49 Q7) · [cash] = 계좌 별칭 → 브로커(D+2).
  SeasonalAJob(
    this._db, {
    required this._mode,
    required this._kr,
    required this._clock,
    required Map<String, OrderBroker> cash,
    required this._holdings,
    required this._aSymbol,
    required this._configHash,
    this._config = const SeasonalAConfig(),
    this._refill,
  }) : _cash = Map<String, OrderBroker>.unmodifiable(cash) {
    if (cash.isEmpty) throw ArgumentError('현금 계좌가 없다');
    if (_aSymbol.isEmpty) throw ArgumentError('슬리브 A 종목이 비었다');
  }

  final Database _db;
  final RunMode _mode;
  final ExchangeCalendar _kr;
  final Clock _clock;
  final Map<String, OrderBroker> _cash;
  final Future<List<LedgerHolding>> Function() _holdings;
  final String _aSymbol;
  final String _configHash;
  final SeasonalAConfig _config;
  final PlanDataRefill? _refill;

  /// 이번 시즌(10월 1일부터) 연기 횟수.
  int deferCountBefore(TradeDate today) {
    final int y = int.parse(today.yyyyMmDd.substring(0, 4));
    final int m = int.parse(today.yyyyMmDd.substring(5, 7));
    final int seasonYear = m >= _config.entryMonth ? y : y - 1;
    final Map<String, Object?>? last = _latestSeasonal(
      _db,
      before: today.yyyyMmDd,
      from: '$seasonYear-${_config.entryMonth.toString().padLeft(2, '0')}-01',
    );
    return last == null ? 0 : (last['defer_after'] as int? ?? 0);
  }

  Map<String, String> _closeTexts(String day, Iterable<String> symbols) {
    final Map<String, String> out = <String, String>{};
    for (final String s in symbols) {
      final ResultSet rs = _db.select(
        "SELECT close_unadj FROM daily_prices WHERE market = 'KR' AND symbol = ? AND trade_date = ?",
        <Object?>[s, day],
      );
      final Object? v = rs.isEmpty ? null : rs.first['close_unadj'];
      if (v is num && v > 0) out[s] = v.toString();
    }
    return out;
  }

  double? _score(String prev) {
    final List<double?> closes = <double?>[
      for (final PriceBar b in SqliteMarketStore(
        _db,
      ).readBars('KR', MarketSymbols.kosdaq))
        if (b.tradeDate.compareTo(prev) <= 0) b.close,
    ];
    if (closes.isEmpty) return null;
    return trendScoreKr(closes).last;
  }

  BreakerLevel _breaker(String today) {
    final ResultSet rs = _db.select(
      'SELECT breaker_level FROM equity_snapshot WHERE trade_date < ? ORDER BY trade_date DESC LIMIT 1',
      <Object?>[today],
    );
    return rs.isEmpty
        ? BreakerLevel.normal
        : BreakerLevel.fromCode(rs.first['breaker_level'] as String);
  }

  int _monthCount(String today) {
    final ResultSet rs = _db.select(
      "SELECT outputs FROM plan_snapshot WHERE kind = 'REBALANCE' AND as_of_trade_date < ? "
      'ORDER BY as_of_trade_date DESC LIMIT 1',
      <Object?>[today],
    );
    if (rs.isEmpty) return 0;
    final Object? mi = (jsonDecode(
      rs.first['outputs'] as String,
    ) as Map<String, Object?>)['month_index'];
    return mi is int ? mi : 0;
  }

  /// 🆕 R424(01 §8 미결 513) — 가장 최근 판정 창을 놓쳤으면 그날 다시 판정한다(주문 잡의 재개가 부른다).
  ///
  /// 🔴 청산 = 남은 날로 자동(방어 방향) · 진입 = `planned_work` 를 BLOCKED 로 두고 사람이 고른다(04 §3-1 v2.42 ③) · 창이 지났으면
  ///    판정하지 않는다. 할 일이 없던 창(4월에 A 0주 · 미룬 것이 없는 달 · 창이 끝난 뒤 시작한 원장)은 건드리지 않는다.
  /// 🔴 [ordering] = 바로 뒤에 KR 주문을 내는 회차인가 — 판정 날 당일은 그때까지 08:00 잡의 몫이고, 마지막 날에 처음 알아챈 진입은
  ///    골라도 낼 회차가 없어 적지 않고 말만 한다.
  /// 말하기 = `WATCHDOG_LATE` · 창마다 한 번(판정이 실패했다고 말한 뒤 끝내 놓쳤으면 한 번 더 · 🆕 R434 판정은 했는데 청산의 마지막
  /// 날 주문을 못 내 주식이 남았으면 그것도 한 번 — 남은 몫은 재개가 넘긴다 · [saidBy] = 이 알림을 적을 체크 이름) · 실패면
  /// [SeasonalAError](다음 회차가 다시).
  Future<SeasonalAReport> runMissed(
    TradeDate today, {
    required bool ordering,
    required String saidBy,
  }) async {
    const SeasonalAReport none = SeasonalAReport(decisionDay: false);
    if (!_kr.isSession(today)) return none;
    final List<TradeDate> days = _latestWindow(_kr, today, _config.splitDays);
    final TradeDate first = days.first;
    if (first == today && !ordering) return none;
    final bool over = days.last.yyyyMmDd.compareTo(today.yyyyMmDd) < 0;
    final Map<String, Object?>? judged = _judged(days.last);
    // 🆕 R434(01 §8 미결 581) — 판정한 청산의 마지막 날 몫을 내지 못해 주식이 남았다.
    final bool unsold =
        over && judged != null && await _lastDayUnsold(days.last, judged);
    // 🔴 창 안에서 판정이 실패해 이미 말했어도, 끝내 판정이 없으면 한 번 더 말한다(마지막 날 말한 것 = 그 마지막 말).
    final Set<String> say =
        _saidSince(
          over && (judged == null || unsold) ? days.last : first,
          saidBy,
        )
        ? const <String>{}
        : const <String>{AlertCodes.watchdogLate};
    if (judged != null) {
      return judged['late'] == true
          ? _reportOf(days.last, judged).withAlerts(say)
          : unsold
          ? none.withAlerts(say)
          : none;
    }
    if (!await _wasDue(first)) return none;
    if (over) return none.withAlerts(say);
    final SeasonalAReport r = await _judge(
      today,
      days.last,
      late: true,
      choosable: !(ordering && days.last == today),
    );
    return r.withAlerts(say);
  }

  // 🆕 R434 — 청산 판정([judged])이 마지막 날([anchor])에 주문을 한 건도 내지 못했고 A 가 남아 있나(냈으면 그 결과는 그 주문이 말한다 ·
  // 🔴 증권사를 부르기 전에 멈춘 것은 아무도 말하지 않는다 → 못 낸 것으로 센다).
  Future<bool> _lastDayUnsold(
    TradeDate anchor,
    Map<String, Object?> judged,
  ) async {
    if (judged['side'] != OrderSide.sell.wire || !await _holdsA()) return false;
    final String id = seasonalDecisionIdOf(
      SeasonalAOutcome.values.byName(judged['outcome']! as String),
      anchor,
    );
    return !_db
        .select(
          'SELECT i.decision_id, i.error_message, i.status, ${strandedReservedSql('i')} AS stranded '
          'FROM order_intents i WHERE i.trade_date = ? AND i.symbol = ?',
          <Object?>[anchor.yyyyMmDd, _aSymbol],
        )
        .any(
          (Row r) =>
              sharesDecision(id, logicalIdOf(r['decision_id'] as String)) &&
              r['stranded'] == 0 &&
              !(r['status'] == 'SKIPPED' &&
                  skippedBeforeBroker(r['error_message'] as String?)),
        );
  }

  Future<bool> _holdsA() async => (await _holdings()).any(
    (LedgerHolding h) =>
        h.strategyId == P0sStrategyIds.sleeveA &&
        h.symbol == _aSymbol &&
        h.quantity > 0,
  );

  // [first] 창의 판정이 있어야 했나 — 창 앞날까지 돌던 원장 · 그날 잡이 끝나지 않음 · 그 달에 볼 것이 있음.
  Future<bool> _wasDue(TradeDate first) async {
    final SqliteJobRunLog log = SqliteJobRunLog(_db);
    if (log.lastSuccessSession(
              'equity_snapshot',
              through: _kr.nthSessionBefore(first, 1),
            ) ==
            null ||
        log.doneSessions('seasonal_a', from: first).contains(first)) {
      return false;
    }
    final int month = int.parse(first.yyyyMmDd.substring(5, 7));
    if (month == _config.entryMonth || deferCountBefore(first) > 0) return true;
    return month == _config.exitMonth && await _holdsA();
  }

  bool _saidSince(TradeDate first, String source) => _db.select(
    'SELECT 1 FROM alert_event WHERE code = ? AND source = ? AND raised_at >= ? LIMIT 1',
    <Object?>[
      AlertCodes.watchdogLate,
      source,
      DateTime.parse('${first.yyyyMmDd}T00:00:00+09:00')
          .toUtc()
          .toIso8601String(),
    ],
  ).isNotEmpty;

  Map<String, Object?>? _judged(TradeDate anchor) {
    final ResultSet rs = _db.select(
      'SELECT trigger_snapshot FROM rebalance_event WHERE event_id = ?',
      <Object?>[seasonalEventIdOf(anchor.yyyyMmDd)],
    );
    return rs.isEmpty
        ? null
        : jsonDecode(rs.first['trigger_snapshot'] as String)
              as Map<String, Object?>;
  }

  static SeasonalAReport _reportOf(TradeDate anchor, Map<String, Object?> t) =>
      SeasonalAReport(
        decisionDay: true,
        anchor: anchor.yyyyMmDd,
        outcome: SeasonalAOutcome.values.byName(t['outcome']! as String),
        targetShares: t['target_shares']! as int,
        liquidatePot: t['liquidate_pot'] == true,
      );

  // 🆕 R424(01 §8 미결 519 ⓑ) — 체결을 아직 확인하지 못한 지난 주문이 있으면 보유를 모르는 것이다(월말 계획과 같은 문 · R389).
  void _requireSettled(TradeDate today) {
    final List<TradeDate> open = SqliteOrderLedger.openDaysBefore(_db, today);
    if (open.isEmpty) return;
    throw SeasonalAError(
      '체결을 확인하지 못한 지난 주문이 있습니다. '
      '(${open.map((TradeDate d) => d.yyyyMmDd).join(' · ')})',
    );
  }

  /// [today] 의 판정 — 판정 날이 아니면 할 일 없음 · 실패면 [SeasonalAError](아무것도 쓰지 않음).
  Future<SeasonalAReport> run(TradeDate today) async {
    final String? anchorText = _anchorIfDecisionDay(
      _kr,
      today,
      _config.splitDays,
    );
    if (anchorText == null) {
      return const SeasonalAReport(decisionDay: false);
    }
    final TradeDate anchor = TradeDate(anchorText);
    final Map<String, Object?>? judged = _judged(anchor);
    return judged != null
        ? _reportOf(anchor, judged)
        : _judge(today, anchor, late: false, choosable: true);
  }

  Future<SeasonalAReport> _judge(
    TradeDate today,
    TradeDate anchor, {
    required bool late,
    required bool choosable,
  }) async {
    final String anchorText = anchor.yyyyMmDd;
    final int month = int.parse(today.yyyyMmDd.substring(5, 7));
    final int deferBefore = deferCountBefore(today);
    if (month != _config.entryMonth &&
        month != _config.exitMonth &&
        deferBefore == 0) {
      return SeasonalAReport(
        decisionDay: true,
        anchor: anchorText,
        outcome: SeasonalAOutcome.nothing,
      );
    }
    _requireSettled(today);
    // 🆕 R424(R381 과 같은 부품) — 판정에 쓸 종가 가운데 빈 것을 먼저 받는다(못 받으면 아래가 던진다).
    await _refill?.kr();
    final String prev = _kr.nthSessionBefore(today, 1).yyyyMmDd;
    final List<LedgerHolding> held = await _holdings();
    final Map<String, String> closes = _closeTexts(prev, <String>{
      _aSymbol,
      for (final LedgerHolding h in held) h.symbol,
    });
    final Set<String> gap = <String>{
      _aSymbol,
      for (final LedgerHolding h in held)
        if (h.quantity > 0) h.symbol,
    }.difference(closes.keys.toSet());
    final double capA = p0sRiskCapsOf(_db).a;
    final SeasonalAInput input;
    try {
      input = await seasonalAInputFromLedger(
        month: month,
        deferCount: deferBefore,
        score: _score(prev),
        breaker: _breaker(today.yyyyMmDd),
        holdings: held,
        closeTexts: closes,
        cashAccounts: _cash,
        aSymbol: _aSymbol,
        monthCount: _monthCount(today.yyyyMmDd),
        capA: capA,
      );
    } on SeasonalAInputError catch (e) {
      throw gap.isEmpty
          ? SeasonalAError(e.reason)
          : SeasonalADataGapError(e.reason);
    }
    final SeasonalADecision dec = decideSeasonalA(input, config: _config);
    if (dec.outcome == SeasonalAOutcome.nothing) {
      return SeasonalAReport(
        decisionDay: true,
        anchor: anchorText,
        outcome: dec.outcome,
      );
    }
    final OrderSide? side = dec.side;
    final bool splits = side != null && dec.targetShares > 0;
    final bool asks = late && splits && side == OrderSide.buy;
    if (asks && !choosable) {
      return SeasonalAReport(
        decisionDay: true,
        anchor: anchorText,
        outcome: dec.outcome,
        targetShares: dec.targetShares,
      );
    }
    final List<String> days = <String>[
      for (final TradeDate d in seasonalExecutionDays(
        _kr,
        anchor,
        _config.splitDays,
      ))
        d.yyyyMmDd,
    ];
    final String decisionId = seasonalDecisionIdOf(dec.outcome, anchor);
    final String now = _clock.nowUtc().toIso8601String();
    final Map<String, Object?> trigger = <String, Object?>{
      'outcome': dec.outcome.name,
      'reason_code': dec.outcome.reasonCode,
      'anchor': anchorText,
      'execution_days': days,
      'a_symbol': _aSymbol,
      'side': dec.side?.wire,
      'target_shares': dec.targetShares,
      'liquidate_pot': dec.liquidatePot,
      'defer_before': deferBefore,
      'defer_after': dec.deferCountAfter,
      'score': input.score,
      'gate_score': _config.gateScore,
      'breaker': input.breaker.code,
      'prev_session': prev,
      'prev_equity': input.prevEquity.toString(),
      'a_value': input.aValue.toString(),
      'a_prev_close': input.aPrevClose.toString(),
      'delta_krw': dec.deltaKrw.toString(),
      'month_count': input.monthCount,
      if (capA < 1.0) 'cap_a': capA,
      if (late) 'late': true,
    };
    final String kind = switch (dec.outcome) {
      SeasonalAOutcome.enter || SeasonalAOutcome.lateEnter => 'ENTRY',
      SeasonalAOutcome.exit => 'EXIT',
      _ => 'SAFETY',
    };
    final String triggerJson = jsonEncode(trigger);
    inLedgerTransaction(_db, () {
      _db.execute(
        'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, '
        "weights_before, weights_after, config_hash, created_at) VALUES (?, ?, ?, 'SEASONAL', ?, ?, '[]', '[]', ?, ?)",
        <Object?>[
          seasonalEventIdOf(anchorText),
          today.yyyyMmDd,
          _mode.wire,
          decisionId,
          triggerJson,
          _configHash,
          now,
        ],
      );
      // 🆕 E14c2(R74 M1 · M2) — 분할 집행이 있는 판정만 `planned_work` 1행(보류 · 건너뜀 · 할 일 없음 = 0) ·
      //    낼 수 있는 마지막 세션 = 기준(마지막 분할 날).
      if (splits) {
        registerPlannedWork(
          _db,
          kind: ResumeWorkKinds.seasonalWindow,
          decisionId: decisionId,
          dueBy: TradeDate(anchorText),
          oneLine: seasonalPlanOneLine(anchorText, side),
          payloadJson: triggerJson,
          createdAtUtc: now,
        );
        // 🆕 R424 — 놓친 진입은 사람이 고를 때까지 내지 않는다(재개 카드가 묻는다).
        if (asks) {
          movePlannedWork(
            _db,
            plannedWorkIdOf(decisionId),
            PlannedWorkState.blocked,
            today: today,
            occurredAtUtc: now,
            verdictCode: VerdictCodes.blocked,
          );
        }
      }
      _db.execute(
        'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, sleeve, symbol, '
        "reason, reason_code, config_hash) VALUES (?, ?, ?, ?, ?, ?, 'A', ?, ?, ?, ?)",
        <Object?>[
          decisionId,
          now,
          today.yyyyMmDd,
          _mode.wire,
          kind,
          P0sStrategyIds.sleeveA,
          _aSymbol,
          '계절 A ${dec.outcome.reasonCode}: ${dec.side?.wire ?? '주문 없음'} ${dec.targetShares}주${dec.liquidatePot ? ' · POT 청산' : ''}',
          dec.outcome.reasonCode,
          _configHash,
        ],
      );
    });
    return SeasonalAReport(
      decisionDay: true,
      anchor: anchorText,
      outcome: dec.outcome,
      created: true,
      targetShares: dec.targetShares,
      liquidatePot: dec.liquidatePot,
    );
  }
}

// 🆕 E14d2a(R76 Q3) — 🔴 낡은 판정 차단: 그 판정의 `planned_work` 가 PLANNED · (REEVALUATED ∧ 재판정 집행)일 때만
// A 몫을 낸다(없으면 = 옛 판정 · 지금처럼 · 사람 결정 대기 BLOCKED = 0).
bool _legAllowed(Database db, String decisionId) =>
    _handedOver(db, decisionId) ||
    db.select(
      "SELECT 1 FROM planned_work WHERE work_id = ? AND state <> 'PLANNED'",
      <Object?>[plannedWorkIdOf(decisionId)],
    ).isEmpty;

// 재개(또는 사람)가 다시 판정해 «낸다»로 넘긴 판정인가.
bool _handedOver(Database db, String decisionId) => db.select(
  "SELECT 1 FROM planned_work WHERE work_id = ? AND state = 'REEVALUATED' AND verdict_code = ?",
  <Object?>[plannedWorkIdOf(decisionId), VerdictCodes.executedAsReevaluated],
).isNotEmpty;

// 🆕 R424 — 이 판정([trigger])이 POT 를 파나. 늦게 한 진입은 사람이 «산다»고 고른 뒤에만 판다(제때 한 판정 = 전과 같다 ·
// 살 주수가 0 인 진입은 고를 것이 없어 묻지 않는다 = 파는 것만 그대로).
bool _liquidatesPot(Database db, Map<String, Object?> trigger) =>
    trigger['liquidate_pot'] == true &&
    (trigger['late'] != true ||
        _legAllowed(
          db,
          seasonalDecisionIdOf(
            SeasonalAOutcome.values.byName(trigger['outcome']! as String),
            TradeDate(trigger['anchor']! as String),
          ),
        ));

// 🆕 R424 — 늦게 한 판정([trigger])의 주문(POT 청산 · A 몫)이 그 창에서 하나라도 나갔나(거부 · 건너뜀 = 나가지 않음).
// 사람이 골랐어도 마지막 날 주문 뒤였거나 막혔으면 나가지 않는다 → POT 는 그대로 있다.
bool _wentOut(Database db, Map<String, Object?> trigger) {
  final TradeDate anchor = TradeDate(trigger['anchor']! as String);
  final String mine =
      '${DecisionIds.potLiquidation(anchor)}+'
      '${seasonalDecisionIdOf(SeasonalAOutcome.values.byName(trigger['outcome']! as String), anchor)}';
  return db
      .select(
        "SELECT decision_id FROM order_intents WHERE trade_date BETWEEN ? AND ? AND status NOT IN ('REJECTED', 'SKIPPED')",
        <Object?>[
          (trigger['execution_days']! as List<Object?>).first,
          anchor.yyyyMmDd,
        ],
      )
      .any(
        (Row r) =>
            sharesDecision(mine, logicalIdOf(r['decision_id'] as String)),
      );
}

/// 🆕 R504(01 §8 미결 630 · 567 ⓒ) — 가장 최근 계절 창이 끝나도록([closesAt] = 그날 주문을 더는 못 내는 때 · UTC) 못 낸 대상과 그것이 정해진 때.
/// 창이 아직 열려 있거나 다 냈으면 대상이 비고, 계절 판정이 없으면 null.
///
/// 매수 = 목표(축소 진입이면 절반) − 누적 체결. 마지막 날 몫을 냈으면 남은 것이 없다(돈에 맞춰 줄여 냈어도 · 거부 · 취소는 낸 곳이 말한다).
/// 마지막 날 시장가가 덜 체결된 채 실효됐으면 그만큼 남았다(계절은 이월하지 않는다).
/// 임시 보유(POT) = 첫날 한 번 내는 매도를 내지 못했고 아직 들고 있는 것.
/// 🔵 청산의 남은 몫은 세지 않는다 — 다음 거래일에 이어 판다(R434 `unsoldSeasonalExit`).
/// 🔵 사람이 고르지 않았거나 건너뛴 진입은 낼 차례가 아니었다 — 물었고, 사람이 안다.
Future<({TradeDate last, List<(OrderTarget, DateTime)> left})?>
unissuedSeasonalTargets(
  Database db,
  CarryLedger ledger, {
  required DateTime nowUtc,
  required DateTime Function(TradeDate day) closesAt,
}) async {
  final Map<String, Object?>? s = _latestSeasonal(db);
  if (s == null) return null;
  final TradeDate anchor = TradeDate(s['anchor']! as String);
  final List<(OrderTarget, DateTime)> left = <(OrderTarget, DateTime)>[];
  final DateTime end = closesAt(anchor);
  if (nowUtc.isBefore(end)) return (last: anchor, left: left);
  final String id = seasonalDecisionIdOf(
    SeasonalAOutcome.values.byName(s['outcome']! as String),
    anchor,
  );
  final bool due = _wasDue(db, id);
  if (s['liquidate_pot'] == true && (s['late'] != true || due)) {
    final String potId = DecisionIds.potLiquidation(anchor);
    final String from =
        (s['execution_days']! as List<Object?>).first! as String;
    for (final String sym in _potHeld(db)) {
      if (_issuedSince(db, potId, from, sym, OrderSide.sell)) continue;
      left.add((_potSale(potId, sym), end));
    }
  }
  if (due && s['side'] == OrderSide.buy.wire) {
    final String sym = s['a_symbol']! as String;
    final SplitProgress p = await ledger.splitProgress(
      id,
      strategyId: P0sStrategyIds.sleeveA,
      symbol: sym,
      before: TradeDate(_dayAfter(anchor)),
    );
    final int shares = _targetShares(db, id, s) - p.filled;
    final DateTime? since = _lastLegMissedAt(db, id, anchor, sym, end);
    if (shares > 0 && since != null) {
      left.add((
        OrderTarget(
          logicalDecisionId: id,
          strategyId: P0sStrategyIds.sleeveA,
          symbol: sym,
          side: OrderSide.buy,
          sizing: ShareSizing(shares),
          instrument: InstrumentKind.etf,
          marketOrder: true,
        ),
        since,
      ));
    }
  }
  return (last: anchor, left: left);
}

// 다음 달력 날 — «그날까지»를 «그다음 날 앞»으로 묻는다(주말 · 휴장은 상관없다).
String _dayAfter(TradeDate d) =>
    DateTime.parse('${d.yyyyMmDd}T00:00:00Z')
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);

// 마지막 날 몫이 안 나간 것으로 정해진 때 — 주문이 없다 = [end] · 덜 체결된 채 실효됐다 = 그때(마감이 늦을 수 있다) · 냈다 = null.
DateTime? _lastLegMissedAt(
  Database db,
  String id,
  TradeDate anchor,
  String symbol,
  DateTime end,
) {
  DateTime since = end;
  for (final Row r in db.select(
    'SELECT decision_id, status, updated_at FROM order_intents WHERE trade_date = ? AND symbol = ?',
    <Object?>[anchor.yyyyMmDd, symbol],
  )) {
    if (!sharesDecision(id, logicalIdOf(r['decision_id'] as String))) continue;
    if (r['status'] != 'EXPIRED') return null;
    final DateTime closed = DateTime.parse(r['updated_at'] as String);
    if (closed.isAfter(since)) since = closed;
  }
  return since;
}

// 창이 열려 있는 동안 낼 차례였던 판정인가 — [_legAllowed] 의 지난 뒤 판: 끝남(DONE) · 기한 지남(EXPIRED)도 그때까지는 낼 차례였다.
// 사람의 답을 기다리다(BLOCKED) 기한이 지난 것은 아니다.
bool _wasDue(Database db, String decisionId) {
  final String work = plannedWorkIdOf(decisionId);
  final ResultSet rs = db.select(
    'SELECT state FROM planned_work WHERE work_id = ?',
    <Object?>[work],
  );
  if (rs.isEmpty) return true;
  return switch (rs.first['state']) {
    'PLANNED' || 'DONE' => true,
    'EXPIRED' => db.select(
      "SELECT 1 FROM planned_work_transition WHERE work_id = ? AND from_state = 'BLOCKED' AND to_state = 'EXPIRED'",
      <Object?>[work],
    ).isEmpty,
    _ => _handedOver(db, decisionId),
  };
}

// 들고 있는 임시 보유(POT) 종목.
List<String> _potHeld(Database db) => <String>[
  for (final Row r in db.select(
    "SELECT symbol, SUM(quantity) AS q FROM positions WHERE market = 'KR' AND strategy_id = ? "
    'GROUP BY symbol ORDER BY symbol',
    <Object?>[P0sStrategyIds.pot],
  ))
    if ((r['q'] as int) > 0) r['symbol'] as String,
];

OrderTarget _potSale(String id, String symbol) => OrderTarget(
  logicalDecisionId: id,
  strategyId: P0sStrategyIds.pot,
  symbol: symbol,
  side: OrderSide.sell,
  sizing: const AllHeldSizing(),
  instrument: InstrumentKind.etf,
);

// 판정([trigger])이 사고팔 주수 — 🆕 E14d2b(R77 · 🔴 발주자 결정) 사람이 축소 진입을 골랐으면 원 목표의 50%(내림).
int _targetShares(
  Database db,
  String decisionId,
  Map<String, Object?> trigger,
) {
  final int shares = trigger['target_shares'] as int? ?? 0;
  final bool reduced = db.select(
    'SELECT 1 FROM decision_log WHERE parent_decision_id = ? AND reason_code = ? LIMIT 1',
    <Object?>[decisionId, ResumeReasonCodes.humanReduced],
  ).isNotEmpty;
  return reduced ? seasonalReducedShares(shares) : shares;
}

// [from] 부터 대상 [id] · [symbol] 의 주문을 냈나.
// 🆕 R417 — 같은 종목의 다른 대상과 합쳐 낸 결합 id(`A+B@일`)도 조각이 [id] 면 «냄»이다([planTargetIssued] 와 같은 눈 · 합친 의도의
// 방향은 순방향이라 보지 않는다). 🔴 글자 그대로만 견주면 같은 날 다시 도는 배치가 같은 몫을 새 키로 또 낸다(두 번 판다).
bool _issuedSince(
  Database db,
  String id,
  String from,
  String symbol,
  OrderSide side,
) => db
    .select(
      'SELECT decision_id, side FROM order_intents WHERE trade_date >= ? AND symbol = ?',
      <Object?>[from, symbol],
    )
    .any((Row r) {
      final String issued = logicalIdOf(r['decision_id'] as String);
      return issued == id
          ? r['side'] == side.wire
          : issued.contains('+') && sharesDecision(id, issued);
    });

/// 계절 대상 출처(R49 Q5) — 최근 SEASONAL 판정의 집행일에만 · A 몫(분할) · 진입 첫날 POT 청산 · 🆕 R434 다 못 판 청산은 그 뒤에도.
///
/// 🆕 R504(01 §8 미결 624) — 계절 셈이 예상 밖의 값으로 깨지면 그 몫만 빼고 [onBroken] 으로 알린다. 그날의 다른 주문(월말 계획 · 이월)은 그대로
/// 나간다. 🔴 알리지 못하면 · 원장을 읽지 못하면([SqliteException]) 종전처럼 던진다(그 회차 실패 → 다음 회차가 다시 본다).
class SeasonalTargetSource implements TargetSource {
  /// 출처를 만든다 — [onBroken] = 셈이 깨져 건너뛴 몫을 알린다(없이 만들 수 없다 — 말없이 빠지지 않게).
  SeasonalTargetSource(
    this._db, {
    required this._ledger,
    required this._onBroken,
  });

  final Database _db;
  final CarryLedger _ledger;
  final Future<void> Function(Object error) _onBroken;

  bool _issued(String id, String from, String symbol, OrderSide side) =>
      _issuedSince(_db, id, from, symbol, side);

  // 🆕 R434(01 §8 미결 581 · 04 §3-1 v2.42 ③) — 청산 창이 지났는데 다 못 팔았다 → 남은 주식을 시장가로 하루 한 번, 다 팔릴 때까지.
  // 🔴 재개가 넘긴 것만(창 안에서 넘긴 것도 같다 — 몇 주를 낼지는 오늘 다시 센다) · 매수는 남은 주수가 늘 0 이라 이 길이 없다.
  // 🔴 그 종목에 결과를 모르거나 아직 열린 주문이 있으면 내지 않는다(두 번 판다 · 다음 회차가 다시 본다).
  Future<List<OrderTarget>> _lateExit(
    String decisionId,
    String symbol,
    TradeDate today,
  ) async {
    if (!_handedOver(_db, decisionId) ||
        _issued(decisionId, today.yyyyMmDd, symbol, OrderSide.sell) ||
        seasonalExitUnsettled(_db, decisionId)) {
      return const <OrderTarget>[];
    }
    final int left = await unsoldSeasonalExit(
      _db,
      _ledger,
      decisionId,
      before: today,
    );
    return <OrderTarget>[
      if (left > 0)
        OrderTarget(
          logicalDecisionId: decisionId,
          strategyId: P0sStrategyIds.sleeveA,
          symbol: symbol,
          side: OrderSide.sell,
          sizing: ShareSizing(left),
          instrument: InstrumentKind.etf,
          marketOrder: true,
        ),
    ];
  }

  @override
  Future<List<OrderTarget>> targetsFor(TradeDate today) async {
    final List<OrderTarget> out = <OrderTarget>[];
    try {
      await _collect(today, out);
    } on SqliteException {
      rethrow;
    } on Object catch (e) {
      await _onBroken(e);
    }
    return out;
  }

  // 오늘의 대상을 [out] 에 담는다 — 도중에 깨져도 앞서 담은 것은 남는다.
  Future<void> _collect(TradeDate today, List<OrderTarget> out) async {
    final String t = today.yyyyMmDd;
    final Map<String, Object?>? s = _latestSeasonal(_db, before: '${t}z');
    if (s == null) return;
    final List<String> days = <String>[
      for (final Object? d in s['execution_days']! as List<Object?>)
        d! as String,
    ];
    final TradeDate anchor = TradeDate(s['anchor']! as String);
    final SeasonalAOutcome outcome = SeasonalAOutcome.values.byName(
      s['outcome']! as String,
    );
    if (!days.contains(t)) {
      if (t.compareTo(anchor.yyyyMmDd) > 0) {
        out.addAll(
          await _lateExit(
            seasonalDecisionIdOf(outcome, anchor),
            s['a_symbol']! as String,
            today,
          ),
        );
      }
      return;
    }
    // 🆕 R424 — 늦게 한 판정은 첫날이 지났다 → 낼 수 있게 된 날 한 번(그 창에서 이미 냈으면 = 남은 몫은 이월이 맡는다).
    final bool late = s['late'] == true;
    if ((late || t == days.first) && _liquidatesPot(_db, s)) {
      final String id = DecisionIds.potLiquidation(anchor);
      for (final String sym in _potHeld(_db)) {
        if (_issued(id, late ? days.first : t, sym, OrderSide.sell)) continue;
        out.add(_potSale(id, sym));
      }
    }
    final String? sideWire = s['side'] as String?;
    final String id = seasonalDecisionIdOf(outcome, anchor);
    final int shares = _targetShares(_db, id, s);
    if (sideWire != null && shares > 0 && _legAllowed(_db, id)) {
      final OrderSide side = OrderSide.values.firstWhere(
        (OrderSide x) => x.wire == sideWire,
      );
      final String sym = s['a_symbol']! as String;
      final SplitDay split = await seasonalShareToday(
        _ledger,
        logicalDecisionId: id,
        strategyId: P0sStrategyIds.sleeveA,
        symbol: sym,
        target: shares,
        executionDays: <TradeDate>[for (final String d in days) TradeDate(d)],
        today: today,
      );
      if (split.quantity > 0 && !_issued(id, t, sym, side)) {
        out.add(
          OrderTarget(
            logicalDecisionId: id,
            strategyId: P0sStrategyIds.sleeveA,
            symbol: sym,
            side: side,
            sizing: ShareSizing(split.quantity),
            instrument: InstrumentKind.etf,
            marketOrder: split.marketOrder,
          ),
        );
      }
    }
  }
}

/// POT 현금 흐름(R49 Q6) — 마지막 POT 청산 판정 날부터의 체결(`SEAS-A-OUT` 매도 · POT 매수 · 매도 · `POT-LIQ` 제외).
/// 🆕 R259(리뷰 3차 V1 부수) — A 청산이 같은 (계좌 · 종목)의 다른 A 대상(예 계층 B 축소 `RISK-P0S_A-…`)과 순매매로 합쳐진
/// 결합 id(`…+SEAS-A-OUT-…@일`)도 A 청산 매도로 센다(접두만 보면 빠져 POT 현금이 모자란다 · 합친 수량 전부를 POT 로 —
/// 조각별 수량은 원장에 없다). `POT-LIQ` 제외는 지금처럼 접두(결합 id 에서 `POT-LIQ` 가 POT 조각 가운데 늘 앞이다).
List<PotCashFlow> potCashFlowsSinceLiquidation(Database db) {
  String since = '0000-01-01';
  for (final Row r in db.select(
    "SELECT trade_date, trigger_snapshot FROM rebalance_event WHERE kind = 'SEASONAL' ORDER BY trade_date DESC",
  )) {
    final Map<String, Object?> t =
        jsonDecode(r['trigger_snapshot'] as String) as Map<String, Object?>;
    if (t['liquidate_pot'] == true && (t['late'] != true || _wentOut(db, t))) {
      since = r['trade_date'] as String;
      break;
    }
  }
  return <PotCashFlow>[
    for (final Row r in db.select(
      // 🆕 E16f2 — REVERSAL = 수량 · 수수료 · 세금 음수(R128 K2).
      'SELECT i.strategy_id, i.side, i.decision_id, ${signedFillSql('e', 'quantity')} AS quantity, '
      'e.price, ${signedFillSql('e', 'commission')} AS commission, '
      '${signedFillSql('e', 'tax')} AS tax '
      'FROM executions e $kFillOwnerJoinSql '
      "WHERE i.trade_date >= ? AND ((i.strategy_id = ? AND i.side = 'SELL' AND (i.decision_id LIKE 'SEAS-A-OUT-%' "
      "OR i.decision_id LIKE '%+SEAS-A-OUT-%')) "
      "OR (i.strategy_id = ? AND i.decision_id NOT LIKE 'POT-LIQ-%')) ORDER BY e.executed_at",
      <Object?>[since, P0sStrategyIds.sleeveA, P0sStrategyIds.pot],
    ))
      PotCashFlow(
        r['strategy_id'] == P0sStrategyIds.sleeveA
            ? PotCashFlowKind.aExitSell
            : (r['side'] == 'SELL'
                  ? PotCashFlowKind.potSell
                  : PotCashFlowKind.potBuy),
        quantity: r['quantity'] as int,
        priceText: (r['price'] as num).toString(),
        commissionText: (r['commission'] as num).toString(),
        taxText: (r['tax'] as num).toString(),
      ),
  ];
}
