// `seasonal_a` 본체 · SeasonalTargetSource · POT 현금 흐름(설계 13 §8 R49 Q1~Q9).
//
// 🔵 잡는 것: ① 판정 날 = 마지막 3 KR 세션의 첫날만 ② 10월 오름세 = 진입(한 트랜잭션 · 멱등) · 내림세 = 연기 → 11월 재시도
//    ③ HALTED = POT 청산만 ④ 4월 = A 전량 ⑤ 대상 = 첫날 POT 청산 + A 분할 몫(마지막 날 시장가) · 이미 낸 것 뺌
//    ⑥ POT 현금 = 체결에서 다시 셈(POT-LIQ 제외 · 청산 판정 날부터).
// 🔵 KR 달력 2025-10: 마지막 3세션 = 10-29 · 30 · 31(금) — 판정 날 = 10-29 · 직전 세션 = 10-28.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2025, 10, 28, 23);
}

class _At implements Clock {
  _At(this._t);

  final DateTime _t;

  @override
  DateTime nowUtc() => _t;
}

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);
const String _a = '229200';

/// KQ11 수정 종가 800개(달력 날 · [end] 까지) — [up] = 오름세(점수 높음) · 아니면 내림세.
void _kq(Database db, String end, {required bool up}) {
  final DateTime e = DateTime.parse('${end}T00:00:00Z');
  db.execute("DELETE FROM daily_prices WHERE symbol = 'KQ11'");
  for (int k = 0; k < 800; k++) {
    final String d = e
        .subtract(Duration(days: 799 - k))
        .toIso8601String()
        .substring(0, 10);
    final double c = (up ? 500 + k : 1300 - k).toDouble();
    db.execute(
      'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
      "VALUES (?, 'KR', 'KQ11', ?, ?, ?, ?, ?, 1)",
      <Object?>[d, c, c, c, c, c],
    );
  }
}

void _price(Database db, String symbol, String day, double c) => db.execute(
  'INSERT OR REPLACE INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
  "VALUES (?, 'KR', ?, ?, ?, ?, ?, ?, 1)",
  <Object?>[day, symbol, c, c, c, c, c],
);

/// 셈이 깨질 일이 없는 시험 — 깨지면 떨어진다.
Future<void> _unbroken(Object e) async => fail('계절 셈이 깨졌다: $e');

void _position(Database db, String strategy, String symbol, int q) =>
    db.execute(
      'INSERT OR REPLACE INTO positions(market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', ?, ?, ?, 1, '2025-01-01', 'x')",
      <Object?>[symbol, strategy, q],
    );

int _count(Database db, String table) =>
    db.select('SELECT COUNT(*) AS n FROM $table').first['n'] as int;

class _Progress implements CarryLedger {
  int filled = 0;
  final List<(String, String, String, TradeDate)> asked =
      <(String, String, String, TradeDate)>[];

  @override
  Future<List<ExpiredIntent>> expiredIntents(TradeDate tradeDate) async =>
      const <ExpiredIntent>[];

  @override
  Future<SplitProgress> splitProgress(
    String logicalDecisionId, {
    required String strategyId,
    required String symbol,
    required TradeDate before,
  }) async {
    asked.add((logicalDecisionId, strategyId, symbol, before));
    return SplitProgress(planned: filled, filled: filled);
  }
}

/// 분할 진행을 물으면 [error] 를 던지는 원장.
class _Throws extends _Progress {
  _Throws(this.error);

  final Object error;

  @override
  Future<SplitProgress> splitProgress(
    String logicalDecisionId, {
    required String strategyId,
    required String symbol,
    required TradeDate before,
  }) => Future<SplitProgress>.error(error);
}

/// 그날의 다른 주문 하나.
class _Fixed implements TargetSource {
  @override
  Future<List<OrderTarget>> targetsFor(TradeDate today) async => <OrderTarget>[
    OrderTarget(
      logicalDecisionId: 'B-REBAL-2025-09-30',
      strategyId: 'P0S_B',
      symbol: '133690',
      side: OrderSide.buy,
      sizing: const ShareSizing(1),
      instrument: InstrumentKind.etf,
    ),
  ];
}

/// 부른 차례를 적고 [onKr] 로 원장을 채우는 가짜.
class _Refill implements PlanDataRefill {
  _Refill([this.onKr]);

  final void Function()? onKr;
  final List<String> calls = <String>[];

  @override
  Future<void> kr() async {
    calls.add('kr');
    onKr?.call();
  }

  @override
  Future<void> us() async => calls.add('us');
}

/// 현금을 못 읽는 브로커.
class _NoCash extends FakeOrderBroker {
  @override
  Future<Decimal> orderableCashKrw() async => throw StateError('응답 없음');
}

void main() {
  late Directory dir;
  late Database db;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_seas_');
    db = openLocalLedger(dir.path, RunMode.live);
    _price(db, _a, '2025-10-28', 10000);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  SeasonalAJob job({
    List<LedgerHolding> held = const <LedgerHolding>[],
    String cash = '10000000',
    PlanDataRefill? refill,
    OrderBroker? broker,
  }) => SeasonalAJob(
    db,
    mode: RunMode.live,
    kr: _kr,
    clock: _Clock(),
    cash: <String, OrderBroker>{
      'main': broker ?? FakeOrderBroker(cashKrw: Decimal.parse(cash)),
    },
    holdings: () async => held,
    aSymbol: _a,
    configHash: 'cfg_seas',
    refill: refill,
  );

  test('판정 날 = 마지막 3 KR 세션의 첫날만 · 그 밖 = 할 일 없음(성공 · 쓰지 않음)', () async {
    for (final String d in <String>[
      '2025-10-28',
      '2025-10-30',
      '2025-10-31',
      '2025-10-25',
    ]) {
      final SeasonalAReport r = await job().run(TradeDate(d));
      expect(r.decisionDay, isFalse, reason: d);
    }
    expect(_count(db, 'rebalance_event'), 0);
  });

  test(
    '10월 오름세 = 진입 · 한 트랜잭션(rebalance_event SEASONAL + decision_log ENTRY) · 멱등',
    () async {
      _kq(db, '2025-10-28', up: true);
      final SeasonalAReport r = await job().run(const TradeDate('2025-10-29'));
      expect(
        (r.decisionDay, r.anchor, r.outcome, r.created, r.liquidatePot),
        (true, '2025-10-31', SeasonalAOutcome.enter, true, true),
      );
      // 램프 = 앞 월말 계획 없음 → 0 → 사지 않는다.
      expect(r.targetShares, 0);
      // 🆕 E14c2(R74 M1) — 분할 집행이 없으면 planned_work 0.
      expect(_count(db, 'planned_work'), 0);
      final Row e = db.select('SELECT * FROM rebalance_event').single;
      expect(
        (e['event_id'], e['kind'], e['decision_id'], e['mode']),
        ('REB-SEAS-2025-10-31', 'SEASONAL', 'SEAS-A-IN-2025-10-31', 'LIVE'),
      );
      final Map<String, Object?> t =
          jsonDecode(e['trigger_snapshot'] as String) as Map<String, Object?>;
      expect(t['execution_days'], <String>[
        '2025-10-29',
        '2025-10-30',
        '2025-10-31',
      ]);
      expect(
        (t['prev_session'], t['breaker'], t['a_symbol']),
        ('2025-10-28', 'NORMAL', _a),
      );
      expect((t['score']! as double) >= 60, isTrue);
      final Row l = db.select('SELECT * FROM decision_log').single;
      expect(
        (
          l['kind'],
          l['reason_code'],
          l['sleeve'],
          l['strategy_id'],
          l['symbol'],
        ),
        ('ENTRY', 'SEASONAL_ENTRY', 'A', 'P0S_A', _a),
      );
      final SeasonalAReport again = await job(cash: '1')
          .run(const TradeDate('2025-10-29'));
      expect((again.created, again.outcome), (false, SeasonalAOutcome.enter));
      expect(_count(db, 'rebalance_event'), 1);
    },
  );

  test('램프 다 찬 뒤 = 목표 주수 = ⌊평가 × 0.2 ÷ 직전 종가⌋', () async {
    _kq(db, '2025-10-28', up: true);
    db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
      "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
      <Object?>[
        jsonEncode(<String, Object?>{
          'month_index': 6,
          'targets': <Object?>[],
          'execution_day': '2025-10-01',
        }),
      ],
    );
    final SeasonalAReport r = await job().run(const TradeDate('2025-10-29'));
    expect(r.targetShares, 200);
    // 🆕 E14c2(R74 M1 · M2) — 같은 트랜잭션에 planned_work 1행 · 마지막 유효 세션 = 기준(마지막 분할 날).
    final Row w = db.select('SELECT * FROM planned_work').single;
    expect(
      (w['work_id'], w['kind'], w['due_by'], w['one_line'], w['state']),
      (
        'PW-SEAS-A-IN-2025-10-31',
        'SEASONAL_WINDOW',
        '2025-10-31',
        '10월 계절 A 진입 나눠서 주문',
        'PLANNED',
      ),
    );
    expect(
      w['digest'],
      plannedWorkDigestOf(
        db
                .select('SELECT trigger_snapshot FROM rebalance_event')
                .single['trigger_snapshot']
            as String,
      ),
    );
    expect(_count(db, 'planned_work_transition'), 1);
  });

  test('🆕 R247 — P0S_A PROBATION(상한 0.5) = 목표 주수 절반(200 → 100) · 판정에 cap_a · RETIRED = 사지 않음(POT 청산만)', () async {
    _kq(db, '2025-10-28', up: true);
    db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
      "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
      <Object?>[
        jsonEncode(<String, Object?>{
          'month_index': 6,
          'targets': <Object?>[],
          'execution_day': '2025-10-01',
        }),
      ],
    );
    db.execute(
      "INSERT INTO strategy_state_current(strategy_id, state, since, capital_cap) VALUES ('P0S_A', 'PROBATION', '2025-09-01', 0.5)",
    );
    final SeasonalAReport r = await job().run(const TradeDate('2025-10-29'));
    expect(r.targetShares, 100);
    final Map<String, Object?> t = jsonDecode(
      db
              .select('SELECT trigger_snapshot FROM rebalance_event')
              .single['trigger_snapshot']
          as String,
    ) as Map<String, Object?>;
    expect(t['cap_a'], 0.5);

    db.execute('DELETE FROM rebalance_event');
    db.execute('DELETE FROM decision_log');
    db.execute('DELETE FROM planned_work_transition');
    db.execute('DELETE FROM planned_work');
    db.execute(
      "UPDATE strategy_state_current SET state = 'RETIRED', capital_cap = 0 WHERE strategy_id = 'P0S_A'",
    );
    final SeasonalAReport z = await job().run(const TradeDate('2025-10-29'));
    expect(
      (z.outcome, z.targetShares, z.liquidatePot),
      (SeasonalAOutcome.enter, 0, true),
    );
  });

  test('10월 내림세 = 연기 · 11월 판정 날 재시도(연기 계수 1 → 내림세면 2)', () async {
    _kq(db, '2025-10-28', up: false);
    final SeasonalAReport oct = await job().run(const TradeDate('2025-10-29'));
    expect((oct.outcome, oct.liquidatePot), (SeasonalAOutcome.defer, false));
    expect(
      db
          .select('SELECT kind, reason_code FROM decision_log')
          .single['reason_code'],
      'F1_ENTRY_DEFER',
    );
    // 11월 마지막 3세션 = 11-26 · 27 · 28 → 판정 날 11-26 · 직전 11-25.
    _price(db, _a, '2025-11-25', 10000);
    _kq(db, '2025-11-25', up: false);
    final SeasonalAJob j = job();
    expect(j.deferCountBefore(const TradeDate('2025-11-26')), 1);
    final SeasonalAReport nov = await j.run(const TradeDate('2025-11-26'));
    expect(nov.outcome, SeasonalAOutcome.defer);
    // 🆕 E14c2(R74 M1) — 보류 = planned_work 0.
    expect(_count(db, 'planned_work'), 0);
    expect(j.deferCountBefore(const TradeDate('2025-12-26')), 2);
  });

  test('HALTED(최신 equity_snapshot) = POT 청산만 · 사지 않음 · 4월 = A 전량 매도', () async {
    _kq(db, '2025-10-28', up: true);
    db.execute(
      'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, breaker_level, mode) '
      "VALUES ('2025-10-28', 70, 70, 0, 100, -0.3, 'HALTED', 'LIVE')",
    );
    final SeasonalAReport h = await job().run(const TradeDate('2025-10-29'));
    expect(
      (h.outcome, h.liquidatePot, h.targetShares),
      (SeasonalAOutcome.breakerSkip, true, 0),
    );
    expect(db.select('SELECT kind FROM decision_log').single['kind'], 'SAFETY');
    // 2026-04 마지막 3세션 = 04-28 · 29 · 30 → 판정 날 04-28 · 직전 04-27.
    _price(db, _a, '2026-04-27', 12000);
    final SeasonalAReport x = await job(
      held: const <LedgerHolding>[LedgerHolding('P0S_A', _a, 37)],
    ).run(const TradeDate('2026-04-28'));
    expect((x.outcome, x.targetShares), (SeasonalAOutcome.exit, 37));
    // 🆕 E14c2(R74 M1 · M2) — 10월 건너뜀 = 0 · 4월 청산(37주) = 1행(청산 한 줄 · 기준 04-30).
    final Row w = db.select('SELECT * FROM planned_work').single;
    expect(
      (w['work_id'], w['due_by'], w['one_line']),
      ('PW-SEAS-A-OUT-2026-04-30', '2026-04-30', '4월 계절 A 청산 나눠서 주문'),
    );
    expect(
      db
          .select(
            "SELECT decision_id FROM rebalance_event WHERE event_id = 'REB-SEAS-2026-04-30'",
          )
          .single['decision_id'],
      'SEAS-A-OUT-2026-04-30',
    );
  });

  test('🆕 E14d2a 낡은 판정 차단 — planned_work BLOCKED · 대체 = A 몫 0 · PLANNED · 재판정 집행 = 낸다 · 행 없음 = 지금처럼(R76 Q3)', () async {
    _kq(db, '2025-10-28', up: true);
    db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
      "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
      <Object?>[
        jsonEncode(<String, Object?>{
          'month_index': 6,
          'targets': <Object?>[],
          'execution_day': '2025-10-01',
        }),
      ],
    );
    await job().run(const TradeDate('2025-10-29'));
    final SeasonalTargetSource src = SeasonalTargetSource(
      db,
      ledger: SqliteOrderLedger(
        db,
        mode: RunMode.live,
        clock: _Clock(),
        kr: _kr,
      ),
      onBroken: _unbroken,
    );
    Future<int> aLeg() async =>
        (await src.targetsFor(const TradeDate('2025-10-29')))
            .where((OrderTarget x) => x.strategyId == 'P0S_A')
            .length;
    void state(String st, String? verdict) => db.execute(
      'UPDATE planned_work SET state = ?, verdict_code = ? WHERE work_id = ?',
      <Object?>[st, verdict, 'PW-SEAS-A-IN-2025-10-31'],
    );
    expect(await aLeg(), 1);
    state('BLOCKED', 'BLOCKED');
    expect(await aLeg(), 0);
    state('REEVALUATED', 'SUPERSEDED');
    expect(await aLeg(), 0);
    state('REEVALUATED', 'EXECUTED_AS_REEVALUATED');
    expect(await aLeg(), 1);
    db.execute('DELETE FROM planned_work');
    expect(await aLeg(), 1);
  });

  test(
    '🆕 E14d2b 사람이 축소 진입 = A 몫 목표 50%(첫날 34 = ⌈100/3⌉ · 원 200 이면 67)',
    () async {
      _kq(db, '2025-10-28', up: true);
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'month_index': 6,
            'targets': <Object?>[],
            'execution_day': '2025-10-01',
          }),
        ],
      );
      await job().run(const TradeDate('2025-10-29'));
      final SeasonalTargetSource src = SeasonalTargetSource(
        db,
        ledger: SqliteOrderLedger(
          db,
          mode: RunMode.live,
          clock: _Clock(),
          kr: _kr,
        ),
        onBroken: _unbroken,
      );
      Future<int> aShares() async {
        final OrderTarget a = (await src.targetsFor(
          const TradeDate('2025-10-29'),
        )).singleWhere((OrderTarget x) => x.strategyId == 'P0S_A');
        return (a.sizing as ShareSizing).shares;
      }

      expect(await aShares(), 67);
      // 그대로 = 축소 아님.
      db.execute(
        'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
        "config_hash, parent_decision_id) VALUES ('D-H0', 'x', '2025-10-29', 'LIVE', 'ENTRY', 'P0S_A', 'r', "
        "'HUMAN_AS_IS', 'c', 'SEAS-A-IN-2025-10-31')",
      );
      expect(await aShares(), 67);
      db.execute(
        'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
        "config_hash, parent_decision_id) VALUES ('D-H1', 'x', '2025-10-29', 'LIVE', 'ENTRY', 'P0S_A', 'r', "
        "'HUMAN_REDUCED', 'c', 'SEAS-A-IN-2025-10-31')",
      );
      expect(await aShares(), 34);
    },
  );

  test(
    '🆕 E14d2a 재판정 실물(계절) — 남은 주수 > 0 = 할 일 있음 · 다 체결 = 없음 · 진행 = 오늘 앞(R76 Q3)',
    () async {
      _kq(db, '2025-10-28', up: true);
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'month_index': 6,
            'targets': <Object?>[],
            'execution_day': '2025-10-01',
          }),
        ],
      );
      await job().run(const TradeDate('2025-10-29'));
      final _Progress carry = _Progress();
      final SqliteResumeReevaluator re = SqliteResumeReevaluator(
        db,
        monthly: MonthlyRebalanceJob(
          db,
          mode: RunMode.live,
          kr: _kr,
          us: frozenExchangeCalendar(Market.us),
          clock: _Clock(),
          cash: <String, OrderBroker>{'main': FakeOrderBroker()},
          holdings: () async => const <LedgerHolding>[],
          pensionAlias: 'pension',
          regimeConfigHash: 'r',
          configHash: 'c',
        ),
        carry: carry,
      );
      const ResumeWorkItem item = ResumeWorkItem(
        workId: 'PW-SEAS-A-IN-2025-10-31',
        kind: ResumeWorkKinds.seasonalWindow,
        oneLine: 'x',
        state: PlannedWorkState.planned,
        plannedOn: TradeDate('2025-10-29'),
        dueBy: TradeDate('2025-10-31'),
        direction: ResumeDirection.defensive,
        sell: true,
      );
      carry.filled = 199;
      expect(
        await re.actionNeeded(item, const TradeDate('2025-10-30')),
        isTrue,
      );
      expect(carry.asked.single, (
        'SEAS-A-IN-2025-10-31',
        'P0S_A',
        _a,
        const TradeDate('2025-10-30'),
      ));
      carry.filled = 200;
      expect(
        await re.actionNeeded(item, const TradeDate('2025-10-30')),
        isFalse,
      );
    },
  );

  test('브레이커 = 오늘 앞 **가장 최근** 행(옛 HALTED · 최근 NORMAL = 진입)', () async {
    _kq(db, '2025-10-28', up: true);
    db.execute(
      'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, breaker_level, mode) '
      "VALUES ('2025-09-01', 70, 70, 0, 100, -0.3, 'HALTED', 'LIVE'), "
      "('2025-10-28', 100, 100, 0, 100, 0, 'NORMAL', 'LIVE'), "
      "('2025-10-29', 60, 60, 0, 100, -0.4, 'STOPPED', 'LIVE')",
    );
    expect(
      (await job().run(const TradeDate('2025-10-29'))).outcome,
      SeasonalAOutcome.enter,
    );
  });

  test('점수 = 직전 세션까지의 KQ11 만(그 뒤 행은 보지 않는다)', () async {
    _kq(db, '2025-10-28', up: true);
    // 직전 세션 뒤 날짜에 급락 행을 300개 — 보면 점수가 무너져 연기된다.
    for (int k = 1; k <= 300; k++) {
      final String d = DateTime.utc(
        2025,
        10,
        28,
      ).add(Duration(days: k)).toIso8601String().substring(0, 10);
      db.execute(
        'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES (?, 'KR', 'KQ11', 1, 1, 1, 1, 1, 1)",
        <Object?>[d],
      );
    }
    expect(
      (await job().run(const TradeDate('2025-10-29'))).outcome,
      SeasonalAOutcome.enter,
    );
  });

  test('4 · 10월이 아니고 연기도 없으면 = 자료를 보지 않고 할 일 없음(A 종가 없어도)', () async {
    db.execute("DELETE FROM daily_prices WHERE symbol = '$_a'");
    // 2026-06 마지막 3세션 = 06-26(금) · 29 · 30 → 판정 날 06-26.
    final SeasonalAReport r = await job().run(const TradeDate('2026-06-26'));
    expect(
      (r.decisionDay, r.outcome, r.created),
      (true, SeasonalAOutcome.nothing, false),
    );
    expect(_count(db, 'rebalance_event'), 0);
  });

  test('🔴 A 직전 종가 없음 · 현금 실패 = SeasonalAError · 아무것도 안 씀', () async {
    db.execute("DELETE FROM daily_prices WHERE symbol = '$_a'");
    await expectLater(
      job().run(const TradeDate('2025-10-29')),
      throwsA(
        isA<SeasonalAError>().having(
          (SeasonalAError e) => e.reason,
          'r',
          'A 종가 없음: $_a',
        ),
      ),
    );
    expect(_count(db, 'rebalance_event'), 0);
  });

  group('🆕 R424(미결 513 · 519 ⓑ) — 계절 판정을 놓치거나 틀리게 하지 않는다', () {
    const TradeDate d1 = TradeDate('2025-10-29');
    const TradeDate d2 = TradeDate('2025-10-30');
    const TradeDate d3 = TradeDate('2025-10-31');
    const TradeDate x1 = TradeDate('2026-04-28');
    const TradeDate x2 = TradeDate('2026-04-29');
    const TradeDate x3 = TradeDate('2026-04-30');
    const String said = 'live-auto-seasonal_a';
    const String entryWork = 'PW-SEAS-A-IN-2025-10-31';
    const List<LedgerHolding> held = <LedgerHolding>[
      LedgerHolding('P0S_A', _a, 100),
    ];

    /// 초기 진입이 끝난 원장(목표 = 평가의 20%).
    void ramped() => db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
      "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
      <Object?>[
        jsonEncode(<String, Object?>{
          'month_index': 6,
          'targets': <Object?>[],
          'execution_day': '2025-10-01',
        }),
      ],
    );

    Future<void> ran(String jobName, TradeDate day) =>
        SqliteJobRunLog(db).record(
          JobRunEntry(
            rid: 'rid-$jobName-${day.yyyyMmDd}',
            checkName: 'live-auto-$jobName',
            sessionDay: day,
            startedAtUtc: DateTime.utc(2025, 10),
            finishedAtUtc: DateTime.utc(2025, 10),
            status: JobRunStatus.success,
          ),
        );

    /// 진입 창 앞날 저녁까지 돌던 원장(오름세 · 창 안 종가 모두 있음).
    Future<void> autumn({bool up = true}) async {
      ramped();
      _kq(db, '2025-10-30', up: up);
      _price(db, _a, '2025-10-29', 10000);
      _price(db, _a, '2025-10-30', 10000);
      await ran('equity_snapshot', const TradeDate('2025-10-28'));
    }

    /// 청산 창 앞날 저녁까지 돌던 원장(A 100주).
    Future<void> spring({int shares = 100}) async {
      _position(db, 'P0S_A', _a, shares);
      for (final String d in <String>[
        '2026-04-27',
        '2026-04-28',
        '2026-04-29',
      ]) {
        _price(db, _a, d, 12000);
      }
      await ran('equity_snapshot', const TradeDate('2026-04-27'));
    }

    Future<SeasonalAReport> missed(
      TradeDate today, {
      bool ordering = true,
      List<LedgerHolding> holding = const <LedgerHolding>[],
      PlanDataRefill? refill,
      OrderBroker? broker,
    }) => job(
      held: holding,
      refill: refill,
      broker: broker,
    ).runMissed(today, ordering: ordering, saidBy: said);

    Future<List<(String, OrderSide, int?, bool)>> targets(
      TradeDate day,
    ) async => <(String, OrderSide, int?, bool)>[
      for (final OrderTarget t in await SeasonalTargetSource(
        db,
        ledger: SqliteOrderLedger(
          db,
          mode: RunMode.live,
          clock: _Clock(),
          kr: _kr,
        ),
        onBroken: _unbroken,
      ).targetsFor(day))
        (
          t.logicalDecisionId,
          t.side,
          t.sizing is ShareSizing ? (t.sizing as ShareSizing).shares : null,
          t.marketOrder,
        ),
    ];

    Map<String, Object?> trigger() => jsonDecode(
      db
              .select('SELECT trigger_snapshot FROM rebalance_event')
              .single['trigger_snapshot']
          as String,
    ) as Map<String, Object?>;

    (Object?, Object?) work() {
      final Row w = db.select('SELECT * FROM planned_work').single;
      return (w['work_id'], w['state']);
    }

    void choose(String state, String verdict) => db.execute(
      'UPDATE planned_work SET state = ?, verdict_code = ?',
      <Object?>[state, verdict],
    );

    void intent(
      String id,
      TradeDate day,
      String status, {
      String decision = 'C-REBAL-2025-09-30',
      String symbol = '0085P0',
      String side = 'BUY',
      bool sent = true,
    }) {
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES '
        "(?, ?, 'x', ?, 'KR', 'main', 'P0S_C', ?, ?, ?, 'LIMIT', 5, ?, 'c', 'x', 'LIVE')",
        <Object?>[
          'i$id',
          'k$id',
          day.yyyyMmDd,
          '$decision@${day.yyyyMmDd}',
          symbol,
          side,
          status,
        ],
      );
      if (sent) {
        db.execute(
          "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES (?, ?, 'x', ?)",
          <Object?>['b$id', 'i$id', status],
        );
      }
    }

    /// POT 체결 둘 — 앞 창 뒤(04-30) · 이 창(10-31).
    void potFills() {
      for (final (int n, String day) in <(int, String)>[
        (1, '2025-04-30'),
        (2, '2025-10-31'),
      ]) {
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', ?, 'KR', "
          "'main', 'P0S_POT', 'POT-SMA-X@x', 'S', 'BUY', 'LIMIT', 1, 'FILLED', 'c', 'x', 'LIVE')",
          <Object?>['f$n', 'fk$n', day],
        );
        db.execute(
          "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES (?, ?, 'x', 'FILLED')",
          <Object?>['fb$n', 'f$n'],
        );
        db.execute(
          'INSERT INTO executions(execution_id, broker_order_no, executed_at, quantity, price, commission, tax) '
          'VALUES (?, ?, ?, 1, 1000, 0, 0)',
          <Object?>['fe$n', 'fb$n', '${day}T01:00:00Z'],
        );
      }
    }

    test('🔴 판정 앞에 빈 종가를 먼저 받는다(R381 과 같은 부품 · KR 만)', () async {
      ramped();
      _kq(db, '2025-10-28', up: true);
      db.execute("DELETE FROM daily_prices WHERE symbol = '$_a'");
      final _Refill r = _Refill(() => _price(db, _a, '2025-10-28', 10000));
      final SeasonalAReport s = await job(refill: r).run(d1);
      expect((s.outcome, s.targetShares), (SeasonalAOutcome.enter, 200));
      expect(r.calls, <String>['kr']);
      // 이미 판정했거나 볼 것이 없는 날에는 받지 않는다.
      await job(refill: r).run(d1);
      await job(refill: r).run(d2);
      await job(refill: r).run(const TradeDate('2026-06-26'));
      expect(r.calls, <String>['kr']);
    });

    test('받아도 비어 있으면 «시세가 비었다» · 현금을 못 읽은 것은 다른 까닭 — 아무것도 안 씀', () async {
      ramped();
      _kq(db, '2025-10-28', up: true);
      await expectLater(
        job(
          held: const <LedgerHolding>[LedgerHolding('P0S_B', '133690', 1)],
          refill: _Refill(),
        ).run(d1),
        throwsA(isA<SeasonalADataGapError>()),
      );
      await expectLater(
        job(broker: _NoCash()).run(d1),
        throwsA(
          allOf(isA<SeasonalAError>(), isNot(isA<SeasonalADataGapError>())),
        ),
      );
      expect(_count(db, 'rebalance_event'), 0);
    });

    test(
      '🔴 519 ⓑ — 체결을 확인하지 못한 지난 주문이 있으면 판정하지 않는다(월말 계획과 같은 문) · 오늘 것은 아니다',
      () async {
        ramped();
        _kq(db, '2025-10-28', up: true);
        intent('1', const TradeDate('2025-10-28'), 'SUBMITTED');
        await expectLater(
          job().run(d1),
          throwsA(
            isA<SeasonalAError>().having(
              (SeasonalAError e) => e.reason,
              'r',
              contains('2025-10-28'),
            ),
          ),
        );
        expect(_count(db, 'rebalance_event'), 0);
        db.execute("UPDATE order_intents SET status = 'FILLED'");
        intent('2', d1, 'SUBMITTED');
        expect((await job().run(d1)).created, isTrue);
      },
    );

    test(
      '🔴 청산을 놓쳤다 = 남은 이틀로 판다(자동 · 둘째 날 절반 · 마지막 날 나머지 전부 시장가) · «놓쳤다»를 말한다',
      () async {
        await spring();
        final SeasonalAReport r = await missed(x2, holding: held);
        expect(
          (r.outcome, r.created, r.targetShares),
          (SeasonalAOutcome.exit, true, 100),
        );
        expect(r.alerts, <String>{AlertCodes.watchdogLate});
        expect(work(), ('PW-SEAS-A-OUT-2026-04-30', 'PLANNED'));
        expect(trigger()['late'], isTrue);
        expect(trigger()['execution_days'], <String>[
          '2026-04-28',
          '2026-04-29',
          '2026-04-30',
        ]);
        expect(await targets(x2), <Object>[
          ('SEAS-A-OUT-2026-04-30', OrderSide.sell, 50, false),
        ]);
        expect(await targets(x3), <Object>[
          ('SEAS-A-OUT-2026-04-30', OrderSide.sell, 100, true),
        ]);
      },
    );

    test('마지막 날 주문 때 알아채도 청산은 판다(전부 시장가)', () async {
      await spring();
      expect((await missed(x3, holding: held)).created, isTrue);
      expect(await targets(x3), <Object>[
        ('SEAS-A-OUT-2026-04-30', OrderSide.sell, 100, true),
      ]);
    });

    test(
      '🔴 진입을 놓쳤다 = 사람이 고를 때까지 사지도 팔지도 않는다(A · POT) · 고르면 남은 날로 산다',
      () async {
        _position(db, 'P0S_POT', '133690', 4);
        await autumn();
        final SeasonalAReport r = await missed(d2);
        expect(
          (r.outcome, r.created, r.targetShares),
          (SeasonalAOutcome.enter, true, 200),
        );
        expect(r.alerts, <String>{AlertCodes.watchdogLate});
        expect(work(), (entryWork, 'BLOCKED'));
        expect(
          db
              .select(
                'SELECT from_state, to_state FROM planned_work_transition ORDER BY transition_id',
              )
              .map((Row t) => (t['from_state'], t['to_state'])),
          <Object>[(null, 'PLANNED'), ('PLANNED', 'BLOCKED')],
        );
        expect(await targets(d2), isEmpty);
        choose('REEVALUATED', 'SUPERSEDED'); // 건너뛰기
        expect(await targets(d3), isEmpty);
        choose('REEVALUATED', 'EXECUTED_AS_REEVALUATED'); // 그대로
        expect(await targets(d3), <Object>[
          ('POT-LIQ-2025-10-31', OrderSide.sell, null, false),
          ('SEAS-A-IN-2025-10-31', OrderSide.buy, 200, true),
        ]);
      },
    );

    test('🔴 늦은 진입의 POT 청산은 그 창에서 한 번만 낸다(남은 것은 이월이 맡는다)', () async {
      _position(db, 'P0S_POT', '133690', 4);
      await autumn();
      await missed(d2);
      choose('REEVALUATED', 'EXECUTED_AS_REEVALUATED');
      expect((await targets(d2)).first.$1, 'POT-LIQ-2025-10-31');
      intent(
        '1',
        d2,
        'EXPIRED',
        decision: 'POT-LIQ-2025-10-31',
        symbol: '133690',
        side: 'SELL',
      );
      expect(
        (await targets(d3)).map(((String, OrderSide, int?, bool) t) => t.$1),
        <String>['SEAS-A-IN-2025-10-31'],
      );
    });

    test('🔴 제때 판정한 진입은 전과 같다 — POT 청산은 첫날에만 · 고르지 않아도 첫날에 나간다', () async {
      _position(db, 'P0S_POT', '133690', 4);
      ramped();
      _kq(db, '2025-10-28', up: true);
      final SeasonalAReport r = await job().run(d1);
      expect(r.alerts, isEmpty);
      expect(trigger().containsKey('late'), isFalse);
      expect((await targets(d1)).first.$1, 'POT-LIQ-2025-10-31');
      expect((await targets(d2)).first.$1, 'SEAS-A-IN-2025-10-31');
      choose('BLOCKED', 'BLOCKED');
      expect((await targets(d1)).single.$1, 'POT-LIQ-2025-10-31');
      // POT 현금도 전과 같다 — 주문이 나갔는지와 상관없이 판정 날부터 센다.
      potFills();
      expect(potCashFlowsSinceLiquidation(db), hasLength(1));
    });

    test('POT 현금 — 제때 한 판정이라도 미루기(POT 를 팔지 않는다)면 새로 세지 않는다', () async {
      await autumn(up: false);
      expect((await job().run(d1)).outcome, SeasonalAOutcome.defer);
      potFills();
      expect(potCashFlowsSinceLiquidation(db), hasLength(2));
    });

    test('마지막 날 주문 때 알아챈 진입 = 골라도 낼 회차가 없다 → 카드를 만들지 않고 말만 한다', () async {
      await autumn();
      final SeasonalAReport r = await missed(d3);
      expect(r.created, isFalse);
      expect(r.alerts, <String>{AlertCodes.watchdogLate});
      expect(_count(db, 'rebalance_event'), 0);
      // 그날 아침(주문 전)에 알아챘으면 고를 시간이 있다.
      expect((await missed(d3, ordering: false)).created, isTrue);
      expect(work(), (entryWork, 'BLOCKED'));
    });

    test('판정 날 당일 = 08:00 잡이 먼저 · 주문 때까지 판정이 없으면 그때 한다', () async {
      await autumn();
      expect((await missed(d1, ordering: false)).created, isFalse);
      expect(_count(db, 'rebalance_event'), 0);
      expect((await missed(d1)).created, isTrue);
      expect(work(), (entryWork, 'BLOCKED'));
    });

    test('놓친 날에 점수가 낮으면 미룬 것으로 적는다 → 11월에 다시 본다', () async {
      await autumn(up: false);
      final SeasonalAReport r = await missed(d3);
      expect((r.outcome, r.created), (SeasonalAOutcome.defer, true));
      expect(_count(db, 'planned_work'), 0);
      expect(job().deferCountBefore(const TradeDate('2025-11-26')), 1);
    });

    test('🔴 10월에 미룬 진입의 11월 판정을 놓쳤다 = 그때도 사람이 고른다', () async {
      await autumn(up: false);
      await job().run(d1);
      _kq(db, '2025-11-26', up: true);
      _price(db, _a, '2025-11-26', 10000);
      final SeasonalAReport r = await missed(const TradeDate('2025-11-27'));
      expect((r.outcome, r.created), (SeasonalAOutcome.lateEnter, true));
      expect(r.alerts, <String>{AlertCodes.watchdogLate});
      expect(work(), ('PW-SEAS-A-IN-2025-11-28', 'BLOCKED'));
    });

    test(
      '🔴 10월에 미룬 진입의 11월 창을 사흘 모두 놓쳤다 = 12월에 그 창을 뒤늦게 판정하지 않는다(말만)',
      () async {
        await autumn(up: false);
        await job().run(d1);
        _kq(db, '2025-11-28', up: true);
        _price(db, _a, '2025-11-28', 10000);
        final SeasonalAReport r = await missed(const TradeDate('2025-12-01'));
        expect((r.decisionDay, r.created), (false, false));
        expect(r.alerts, <String>{AlertCodes.watchdogLate});
        expect(_count(db, 'rebalance_event'), 1);
        expect(_count(db, 'planned_work'), 0);
      },
    );

    test('🔴 할 일이 없던 창은 건드리지 않고 말하지도 않는다', () async {
      Future<void> quiet(
        TradeDate day, {
        List<LedgerHolding> holding = const <LedgerHolding>[],
      }) async {
        final _Refill r = _Refill();
        final SeasonalAReport s = await missed(
          day,
          holding: holding,
          refill: r,
        );
        expect(s.created, isFalse, reason: day.yyyyMmDd);
        expect(s.alerts, isEmpty, reason: day.yyyyMmDd);
        expect(r.calls, isEmpty, reason: day.yyyyMmDd);
      }

      // 창 뒤에 시작한 원장.
      ramped();
      await ran('equity_snapshot', d1);
      await quiet(d2);
      await quiet(const TradeDate('2025-11-03'));
      db.execute('DELETE FROM job_run');
      await ran('equity_snapshot', const TradeDate('2025-10-28'));
      // 그날 판정 잡이 끝났다(할 일 없음).
      await ran('seasonal_a', d1);
      await quiet(d2);
      // 4월인데 A 가 없다 · 미룬 것이 없는 11월.
      await quiet(x2);
      await quiet(const TradeDate('2025-11-27'));
      expect(_count(db, 'rebalance_event'), 0);
    });

    test('제때 판정한 창 = 다시 판정하지 않고 말하지 않는다', () async {
      await autumn();
      await job().run(d1);
      final SeasonalAReport r = await missed(d2);
      expect(r.created, isFalse);
      expect(r.alerts, isEmpty);
      expect(work(), (entryWork, 'PLANNED'));
    });

    test('🔴 사흘을 모두 놓쳤다 = 판정하지 않고 «놓쳤다»를 한 번만 말한다', () async {
      final SqliteAlertSink sink = SqliteAlertSink(
        db,
        clock: _At(DateTime.utc(2025, 11, 3, 0, 10)),
      );
      await autumn();
      const TradeDate later = TradeDate('2025-11-03');
      final SeasonalAReport r = await missed(later);
      expect(r.created, isFalse);
      expect(r.alerts, <String>{AlertCodes.watchdogLate});
      expect(_count(db, 'rebalance_event'), 0);
      // 다른 잡이 말한 것은 이 창을 말한 것이 아니다.
      await sink.emit(kResumeAlertSource, r.alerts);
      expect((await missed(later)).alerts, isNotEmpty);
      await sink.emit(said, r.alerts);
      expect((await missed(later)).alerts, isEmpty);
      expect((await missed(const TradeDate('2025-11-04'))).alerts, isEmpty);
      // 다음 창은 따로 말한다(4월 · A 를 든 채).
      await spring();
      expect(
        (await missed(const TradeDate('2026-05-04'), holding: held)).alerts,
        isNotEmpty,
      );
    });

    test(
      '🔴 창 안에서 판정이 실패해 «놓쳤다»를 말했어도 끝내 놓쳤으면 한 번 더 말한다 · 마지막 날 말했으면 그것이 끝이다',
      () async {
        await spring();
        const TradeDate later = TradeDate('2026-05-04');
        Future<void> say(DateTime at) => SqliteAlertSink(
          db,
          clock: _At(at),
        ).emit(said, const <String>{AlertCodes.watchdogLate});
        await say(DateTime.utc(2026, 4, 28, 0, 10));
        expect((await missed(later, holding: held)).alerts, <String>{
          AlertCodes.watchdogLate,
        });
        await say(DateTime.utc(2026, 4, 30, 0, 10));
        expect((await missed(later, holding: held)).alerts, isEmpty);
      },
    );

    test('창 안에서 실패를 말한 뒤 판정이 됐다 = 더 말하지 않는다(그날도 · 창이 지난 뒤에도)', () async {
      await spring();
      await SqliteAlertSink(
        db,
        clock: _At(DateTime.utc(2026, 4, 28, 0, 10)),
      ).emit(said, const <String>{AlertCodes.watchdogLate});
      final SeasonalAReport r = await missed(x2, holding: held);
      expect((r.created, r.alerts.length), (true, 0));
      // 남은 이틀로 다 팔았다(남았으면 = 아래 R434 그룹).
      expect((await missed(const TradeDate('2026-05-04'))).alerts, isEmpty);
    });

    test('늦게 판정하고 알리기 전에 앱이 죽었다 = 다음 회차가 말한다(다시 판정하지 않는다)', () async {
      await spring();
      await missed(x2, holding: held);
      final SeasonalAReport r = await missed(x3, holding: held);
      expect(r.created, isFalse);
      expect(r.alerts, <String>{AlertCodes.watchdogLate});
      expect(_count(db, 'rebalance_event'), 1);
    });

    test('🔴 늦은 판정도 같은 문 — 열린 지난 주문 · 빈 종가면 던진다(다음 회차가 다시)', () async {
      await spring();
      intent('1', x1, 'PARTIAL');
      await expectLater(
        missed(x2, holding: held),
        throwsA(
          allOf(isA<SeasonalAError>(), isNot(isA<SeasonalADataGapError>())),
        ),
      );
      db.execute("UPDATE order_intents SET status = 'FILLED'");
      db.execute("DELETE FROM daily_prices WHERE trade_date = '2026-04-28'");
      final _Refill r = _Refill();
      await expectLater(
        missed(x2, holding: held, refill: r),
        throwsA(isA<SeasonalADataGapError>()),
      );
      expect(r.calls, <String>['kr']);
      expect(_count(db, 'rebalance_event'), 0);
    });

    test('POT 현금 — 고르지 않은 늦은 진입은 POT 를 판 적이 없다(앞 청산 판정부터 그대로 센다)', () async {
      _position(db, 'P0S_POT', '133690', 4);
      await autumn();
      await missed(d2);
      potFills();
      expect(potCashFlowsSinceLiquidation(db), hasLength(2));
      choose('REEVALUATED', 'SUPERSEDED');
      expect(potCashFlowsSinceLiquidation(db), hasLength(2));
      // 🔴 골랐어도 그 창에서 주문이 나가지 않았으면(마지막 날 주문 뒤에 고름 · 막힘) POT 를 판 적이 없다.
      choose('REEVALUATED', 'EXECUTED_AS_REEVALUATED');
      expect(potCashFlowsSinceLiquidation(db), hasLength(2));
      intent('r1', d3, 'REJECTED', decision: 'POT-LIQ-2025-10-31');
      intent('r2', d3, 'SKIPPED', decision: 'SEAS-A-IN-2025-10-31');
      expect(potCashFlowsSinceLiquidation(db), hasLength(2));
      db.execute(
        "UPDATE order_intents SET status = 'FILLED' WHERE intent_id = 'ir1'",
      );
      expect(potCashFlowsSinceLiquidation(db), hasLength(1));
      // POT 가 비어 A 몫만 나갔다(다른 대상과 합친 의도도 조각으로 본다).
      db.execute(
        "UPDATE order_intents SET status = 'REJECTED' WHERE intent_id = 'ir1'",
      );
      expect(potCashFlowsSinceLiquidation(db), hasLength(2));
      intent('r3', d3, 'SUBMITTED', decision: 'C-X+SEAS-A-IN-2025-10-31');
      expect(potCashFlowsSinceLiquidation(db), hasLength(1));
    });

    group('🆕 R434(미결 581) — 청산의 마지막 날 몫을 못 팔았다', () {
      const String exit = 'SEAS-A-OUT-2026-04-30';
      const TradeDate x4 = TradeDate('2026-05-04');
      const TradeDate x5 = TradeDate('2026-05-06');

      /// [day] 에 낸 A 매도 — [filled] 주 체결.
      void sold(
        TradeDate day,
        int quantity, {
        int? filled,
        String status = 'FILLED',
        String decision = exit,
        String symbol = _a,
      }) {
        final String id = '${day.yyyyMmDd}-$decision-$symbol';
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          'decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES '
          "(?, ?, 'x', ?, 'KR', 'main', 'P0S_A', ?, ?, 'SELL', 'LIMIT', ?, ?, 'c', 'x', 'LIVE')",
          <Object?>[
            'i$id',
            'k$id',
            day.yyyyMmDd,
            '$decision@${day.yyyyMmDd}',
            symbol,
            quantity,
            status,
          ],
        );
        if (const <String>{
          'REJECTED',
          'SKIPPED',
          'UNKNOWN',
          'SUBMITTING',
          'RESERVED',
        }.contains(status)) {
          return;
        }
        db.execute(
          'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty) '
          "VALUES (?, ?, 'x', ?, ?)",
          <Object?>['b$id', 'i$id', status, filled ?? quantity],
        );
      }

      void status(String id, String to) => db.execute(
        'UPDATE order_intents SET status = ? WHERE decision_id = ?',
        <Object?>[to, id],
      );

      /// 사흘 가운데 이틀(34 · 33주)만 판 원장 — 33주가 남았다.
      Future<void> twoDays() async {
        await spring();
        await job(held: held).run(x1);
        sold(x1, 34);
        sold(x2, 33);
        _position(db, 'P0S_A', _a, 33);
      }

      void resumed() => choose('REEVALUATED', 'EXECUTED_AS_REEVALUATED');

      const List<Object> rest = <Object>[(exit, OrderSide.sell, 33, true)];

      test('🔴 재개가 다시 판정하기 전 · 할 일이 없다고 판정한 뒤에는 내지 않는다', () async {
        await twoDays();
        for (final (String state, String verdict) in <(String, String)>[
          ('PLANNED', ''),
          ('BLOCKED', 'BLOCKED'),
          ('EXPIRED', 'EXPIRED'),
          ('REEVALUATED', 'SUPERSEDED'),
        ]) {
          choose(state, verdict);
          expect(await targets(x4), isEmpty, reason: state);
        }
        db.execute('DELETE FROM planned_work');
        expect(await targets(x4), isEmpty, reason: '계획 행 없음');
      });

      test('🔴 다시 판정했으면 남은 주식을 시장가로 낸다 · 그날 냈으면 다시 내지 않는다 · 다 팔리면 끝', () async {
        await twoDays();
        resumed();
        expect(await targets(x4), rest);
        sold(x4, 33, status: 'SUBMITTED', filled: 0);
        expect(await targets(x4), isEmpty);
        status('$exit@${x4.yyyyMmDd}', 'FILLED');
        db.execute(
          'UPDATE broker_orders SET filled_qty = 33 WHERE filled_qty = 0',
        );
        _position(db, 'P0S_A', _a, 0);
        expect(await targets(x5), isEmpty);
      });

      test('거부 · 실효 · 일부 체결로 또 못 팔았으면 다음 거래일에 남은 만큼 낸다', () async {
        await twoDays();
        resumed();
        sold(x4, 33, status: 'REJECTED');
        expect(await targets(x4), isEmpty);
        expect(await targets(x5), rest);
        status('$exit@${x4.yyyyMmDd}', 'EXPIRED');
        db.execute(
          'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty) '
          "SELECT 'late', intent_id, 'x', 'EXPIRED', 13 FROM order_intents WHERE status = 'EXPIRED'",
        );
        // 보유가 아직 안 줄어 보여도 체결 누계로 센다.
        expect(await targets(x5), <Object>[(exit, OrderSide.sell, 20, true)]);
      });

      test('🔴 가진 것보다 많이 내지 않는다(다른 매도와 합쳐 나간 몫 · 직접 판 몫)', () async {
        await twoDays();
        resumed();
        _position(db, 'P0S_A', _a, 5);
        expect(await targets(x4), <Object>[(exit, OrderSide.sell, 5, true)]);
        _position(db, 'P0S_A', _a, 0);
        expect(await targets(x4), isEmpty);
      });

      test('🔴 두 번 팔지 않는다 — 결과를 모르거나 아직 열린 매도가 있으면 내지 않는다 · 풀리면 낸다', () async {
        await twoDays();
        resumed();
        sold(x3, 33, filled: 0);
        for (final String s in <String>[
          'UNKNOWN',
          'SUBMITTING',
          'RESERVED',
          'SUBMITTED',
          'PARTIAL',
        ]) {
          status('$exit@${x3.yyyyMmDd}', s);
          expect(await targets(x4), isEmpty, reason: s);
        }
        status('$exit@${x3.yyyyMmDd}', 'EXPIRED');
        expect(await targets(x4), rest);
        // 다른 결정이 낸 같은 종목 매도도 같다 · 다른 종목은 아니다.
        const String risk = 'RISK-P0S_A-S-2026-03-31';
        sold(x3, 5, status: 'UNKNOWN', decision: risk);
        expect(await targets(x4), isEmpty);
        status('$risk@${x3.yyyyMmDd}', 'REJECTED');
        expect(await targets(x4), rest);
        sold(x3, 5, status: 'UNKNOWN', symbol: '0085P0');
        expect(await targets(x4), rest);
        // 오늘 먼저 나간 다른 결정의 매도가 아직 열려 있어도 같다(그날 다시 도는 회차).
        sold(x4, 5, filled: 0, status: 'SUBMITTED', decision: risk);
        expect(await targets(x4), isEmpty);
      });

      test('🔴 다음 계절 판정이 섰으면 옛 청산은 더 내지 않는다', () async {
        await twoDays();
        resumed();
        db.execute(
          'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, '
          "weights_before, weights_after, config_hash, created_at) VALUES ('REB-X', '2026-10-28', 'LIVE', 'SEASONAL', "
          "'SEAS-A-GATE-2026-10-30', ?, '[]', '[]', 'c', 'x')",
          <Object?>[
            jsonEncode(<String, Object?>{
              'outcome': 'defer',
              'anchor': '2026-10-30',
              'execution_days': <String>['2026-10-28'],
              'a_symbol': _a,
              'side': null,
              'target_shares': 0,
              'liquidate_pot': false,
            }),
          ],
        );
        expect(await targets(const TradeDate('2026-10-29')), isEmpty);
      });

      test('🔴 진입은 사흘이 지나면 내지 않는다(사람이 골랐어도) · 이 알림도 청산만이다', () async {
        await autumn();
        await job().run(d1);
        choose('REEVALUATED', 'EXECUTED_AS_REEVALUATED');
        _position(db, 'P0S_A', _a, 100);
        expect(await targets(d3), hasLength(1));
        const TradeDate later = TradeDate('2025-11-03');
        expect(await targets(later), isEmpty);
        final SeasonalAReport r = await missed(
          later,
          holding: const <LedgerHolding>[LedgerHolding('P0S_A', _a, 100)],
        );
        expect(r.alerts, isEmpty);
      });

      test('재판정 — 기한 뒤에도 남은 주식이 있으면 할 일이 있다 · 가진 것이 없으면 없다', () async {
        await twoDays();
        final SqliteResumeReevaluator re = SqliteResumeReevaluator(
          db,
          monthly: MonthlyRebalanceJob(
            db,
            mode: RunMode.live,
            kr: _kr,
            us: frozenExchangeCalendar(Market.us),
            clock: _Clock(),
            cash: <String, OrderBroker>{'main': FakeOrderBroker()},
            holdings: () async => const <LedgerHolding>[],
            pensionAlias: 'pension',
            regimeConfigHash: 'r',
            configHash: 'c',
          ),
          carry: SqliteOrderLedger(
            db,
            mode: RunMode.live,
            clock: _Clock(),
            kr: _kr,
          ),
        );
        const ResumeWorkItem item = ResumeWorkItem(
          workId: 'PW-$exit',
          kind: ResumeWorkKinds.seasonalWindow,
          oneLine: 'x',
          state: PlannedWorkState.planned,
          plannedOn: x1,
          dueBy: x3,
          direction: ResumeDirection.defensive,
          sell: true,
        );
        expect(await re.actionNeeded(item, x4), isTrue);
        _position(db, 'P0S_A', _a, 0);
        expect(await re.actionNeeded(item, x4), isFalse);
      });

      test('🔴 마지막 날 앱이 돌지 못해 못 팔았다 = «제때 실행되지 않았다»를 한 번 말한다', () async {
        await twoDays();
        const List<LedgerHolding> left = <LedgerHolding>[
          LedgerHolding('P0S_A', _a, 33),
        ];
        expect((await missed(x3, holding: left)).alerts, isEmpty);
        final SeasonalAReport r = await missed(x4, holding: left);
        expect(r.alerts, <String>{AlertCodes.watchdogLate});
        expect(r.created, isFalse);
        await SqliteAlertSink(
          db,
          clock: _At(DateTime.utc(2026, 5, 4, 0, 10)),
        ).emit(said, r.alerts);
        expect((await missed(x4, holding: left)).alerts, isEmpty);
        expect((await missed(x5, holding: left)).alerts, isEmpty);
      });

      test('마지막 날 냈거나(결과는 그 주문이 말한다) 다 팔았으면 말하지 않는다', () async {
        await twoDays();
        const List<LedgerHolding> left = <LedgerHolding>[
          LedgerHolding('P0S_A', _a, 33),
        ];
        expect((await missed(x4)).alerts, isEmpty);
        sold(x3, 33, status: 'REJECTED');
        expect((await missed(x4, holding: left)).alerts, isEmpty);
      });

      test(
        '🔴 마지막 날 주문이 증권사에 닿기 전에 멈췄으면 = 못 낸 것이다(연습 실행 · 접수된 것은 아니다)',
        () async {
          await twoDays();
          const List<LedgerHolding> left = <LedgerHolding>[
            LedgerHolding('P0S_A', _a, 33),
          ];
          sold(x3, 33, status: 'SKIPPED');
          for (final (String s, String? error, bool says)
              in <(String, String?, bool)>[
                ('SKIPPED', 'LEASE_INVALID', true),
                ('SKIPPED', kNeverSubmittedMessage, true),
                ('RESERVED', null, true),
                ('SKIPPED', 'DRY_RUN', false),
                ('SUBMITTING', null, false),
                ('UNKNOWN', null, false),
                ('EXPIRED', null, false),
              ]) {
            db.execute(
              'UPDATE order_intents SET status = ?, error_message = ? WHERE trade_date = ?',
              <Object?>[s, error, x3.yyyyMmDd],
            );
            expect((await missed(x4, holding: left)).alerts, <String>{
              if (says) AlertCodes.watchdogLate,
            }, reason: '$s $error');
          }
        },
      );

      test('늦게 판정한 청산이 마지막 날까지 놓쳤으면 한 번 더 말한다', () async {
        await spring();
        final SeasonalAReport r = await missed(x2, holding: held);
        await SqliteAlertSink(
          db,
          clock: _At(DateTime.utc(2026, 4, 29, 0, 10)),
        ).emit(said, r.alerts);
        sold(x2, 50);
        const List<LedgerHolding> left = <LedgerHolding>[
          LedgerHolding('P0S_A', _a, 50),
        ];
        expect((await missed(x3, holding: left)).alerts, isEmpty);
        expect((await missed(x4, holding: left)).alerts, <String>{
          AlertCodes.watchdogLate,
        });
      });
    });
  });

  group('SeasonalTargetSource · POT 현금(Q5 · Q6)', () {
    Future<void> enter() async {
      _kq(db, '2025-10-28', up: true);
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2025-09-30', 'REBALANCE', 'x', '2025-09-30', '2025-11-03', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'month_index': 6,
            'targets': <Object?>[],
            'execution_day': '2025-10-01',
          }),
        ],
      );
      await job().run(const TradeDate('2025-10-29'));
    }

    SeasonalTargetSource src() => SeasonalTargetSource(
      db,
      ledger: SqliteOrderLedger(
        db,
        mode: RunMode.live,
        clock: _Clock(),
        kr: _kr,
      ),
      onBroken: _unbroken,
    );

    test('첫날 = POT 청산(전량 · POT 보유 종목마다) + A 몫 ⌈200 ÷ 3⌉ · 둘째 날 = A 몫만 · 마지막 날 = 시장가 · 집행일 밖 = 0', () async {
      _position(db, 'P0S_POT', '133690', 4);
      _position(db, 'P0S_POT', '411060', 0);
      await enter();
      final List<OrderTarget> d1 = await src().targetsFor(
        const TradeDate('2025-10-29'),
      );
      expect(
        d1.map(
          (OrderTarget t) =>
              (t.logicalDecisionId, t.strategyId, t.symbol, t.side),
        ),
        <(String, String, String, OrderSide)>[
          ('POT-LIQ-2025-10-31', 'P0S_POT', '133690', OrderSide.sell),
          ('SEAS-A-IN-2025-10-31', 'P0S_A', _a, OrderSide.buy),
        ],
      );
      expect(d1.first.sizing, isA<AllHeldSizing>());
      expect((d1.last.sizing as ShareSizing).shares, 67);
      expect(d1.last.marketOrder, isFalse);
      final List<OrderTarget> d3 = await src().targetsFor(
        const TradeDate('2025-10-31'),
      );
      expect(d3.single.marketOrder, isTrue);
      expect(await src().targetsFor(const TradeDate('2025-11-03')), isEmpty);
      expect(await src().targetsFor(const TradeDate('2025-10-28')), isEmpty);
    });

    test('🔴 그날 이미 낸 몫(논리 id@그날 · 종목 · 방향)은 뺀다', () async {
      await enter();
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('i1', 'k1', 'x', "
        "'2025-10-29', 'KR', 'main', 'P0S_A', 'SEAS-A-IN-2025-10-31@2025-10-29', ?, 'BUY', 'LIMIT', 67, 'SUBMITTED', 'c', 'x', 'LIVE')",
        <Object?>[_a],
      );
      expect(await src().targetsFor(const TradeDate('2025-10-29')), isEmpty);
    });

    group('🔴 R504(미결 624 · 772 ⓑ) — 앞날이 어긋나도 셈이 깨지지 않는다', () {
      // [day] 에 [quantity]주를 내고 [filled]주가 체결된 A 매수(주문 번호 있음).
      void bought(String day, int quantity, int filled) {
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
          "?, 'KR', 'main', 'P0S_A', ?, ?, 'BUY', 'LIMIT', ?, ?, 'c', 'x', 'LIVE')",
          <Object?>[
            'a$day',
            'ka$day',
            day,
            'SEAS-A-IN-2025-10-31@$day',
            _a,
            quantity,
            filled == quantity ? 'FILLED' : 'EXPIRED',
          ],
        );
        db.execute(
          'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
          "VALUES (?, ?, 'x', 'x', ?, ?)",
          <Object?>['b$day', 'a$day', filled, quantity - filled],
        );
      }

      void choseReduced() => db.execute(
        'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
        "config_hash, parent_decision_id) VALUES ('D-H1', 'x', '2025-10-30', 'LIVE', 'ENTRY', 'P0S_A', 'r', "
        "'HUMAN_REDUCED', 'c', 'SEAS-A-IN-2025-10-31')",
      );

      Future<List<(int, bool)>> aLeg(String day) async => <(int, bool)>[
        for (final OrderTarget t in await src().targetsFor(TradeDate(day)))
          if (t.strategyId == 'P0S_A')
            ((t.sizing as ShareSizing).shares, t.marketOrder),
      ];

      for (final (int filled, List<(int, bool)> last)
          in <(int, List<(int, bool)>)>[
            (67, const <(int, bool)>[]),
            (20, const <(int, bool)>[(60, true)]),
          ]) {
        test(
          '목표 200 · 67 + 67 을 낸 뒤 축소 진입(날마다 $filled주 체결) → 마지막 날 $last',
          () async {
            await enter();
            bought('2025-10-29', 67, filled);
            bought('2025-10-30', 67, filled);
            choseReduced();
            expect(await aLeg('2025-10-31'), last);
          },
        );
      }

      test('첫날 안내보다 많이(67 → 90) 샀다 → 둘째 날 · 셋째 날은 남은 110주를 나눈다', () async {
        await enter();
        bought('2025-10-29', 67, 90);
        expect(await aLeg('2025-10-30'), <(int, bool)>[(55, false)]);
        bought('2025-10-30', 55, 55);
        expect(await aLeg('2025-10-31'), <(int, bool)>[(55, true)]);
      });
    });

    group('🔴 R504 — 셈이 예상 밖의 값으로 깨지면 그 몫만 건너뛰고 알린다', () {
      late List<Object> told;
      setUp(() => told = <Object>[]);
      SeasonalTargetSource broken(CarryLedger ledger) => SeasonalTargetSource(
        db,
        ledger: ledger,
        onBroken: (Object e) async => told.add(e),
      );
      Future<List<String>> ids(TargetSource s, String day) async => <String>[
        for (final OrderTarget t in await s.targetsFor(TradeDate(day)))
          t.logicalDecisionId,
      ];

      test('진행 셈이 깨졌다 → A 몫만 빠지고 같은 날의 POT 청산 · 월말 계획은 그대로다', () async {
        _position(db, 'P0S_POT', '133690', 4);
        await enter();
        final CompositeTargetSource all = CompositeTargetSource(<TargetSource>[
          broken(_Throws(ArgumentError('예상 밖의 값'))),
          StoredPlanTargetSource(db),
          _Fixed(),
        ]);
        expect(await ids(all, '2025-10-29'), <String>[
          'POT-LIQ-2025-10-31',
          'B-REBAL-2025-09-30',
        ]);
        expect(told.single, isA<ArgumentError>());
      });

      test('판정 기록을 읽을 수 없다 → 아무것도 내지 않고 알린다', () async {
        await enter();
        db.execute(
          "UPDATE rebalance_event SET trigger_snapshot = json_remove(trigger_snapshot, '\$.anchor')",
        );
        expect(await ids(broken(_Progress()), '2025-10-30'), isEmpty);
        expect(told, hasLength(1));
      });

      test('다 못 판 청산을 잇는 셈이 깨져도 같다(R434)', () async {
        _price(db, _a, '2026-04-27', 12000);
        await job(held: const <LedgerHolding>[LedgerHolding('P0S_A', _a, 30)])
            .run(const TradeDate('2026-04-28'));
        db.execute(
          "UPDATE planned_work SET state = 'REEVALUATED', verdict_code = 'EXECUTED_AS_REEVALUATED'",
        );
        expect(
          await ids(broken(_Throws(StateError('셀 수 없다'))), '2026-05-04'),
          isEmpty,
        );
        expect(told.single, isA<StateError>());
      });

      test('🔴 원장을 못 읽는 것은 종전처럼 던진다(그 회차 실패 → 다시 본다) · 알림 0', () async {
        await enter();
        await expectLater(
          ids(
            broken(
              _Throws(SqliteException(extendedResultCode: 5, message: '잠김')),
            ),
            '2025-10-30',
          ),
          throwsA(isA<SqliteException>()),
        );
        expect(told, isEmpty);
      });

      test('🔴 알리지 못하면 던진다 — 말없이 빠지지 않는다', () async {
        await enter();
        await expectLater(
          SeasonalTargetSource(
            db,
            ledger: _Throws(ArgumentError('예상 밖의 값')),
            onBroken: (Object _) async => throw StateError('알림함 쓰기 실패'),
          ).targetsFor(const TradeDate('2025-10-30')),
          throwsStateError,
        );
      });
    });

    test('🔴 R417 — 그날 다른 대상과 합쳐 낸 몫(`A+B@그날`)도 뺀다(같은 날 다시 돌면 두 번 낸다) · 다른 날 · 다른 종목은 아니다', () async {
      void combined(String id, String day, String symbol, String decision) =>
          db.execute(
            'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
            "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
            "?, 'KR', 'main', 'P0S_A', ?, ?, 'SELL', 'LIMIT', 5, 'SUBMITTED', 'c', 'x', 'LIVE')",
            <Object?>[id, 'k$id', day, '$decision@$day', symbol],
          );
      Future<List<String>> ids() async => <String>[
        for (final OrderTarget t in await src().targetsFor(
          const TradeDate('2025-10-29'),
        ))
          t.logicalDecisionId,
      ];
      _position(db, 'P0S_POT', '133690', 4);
      await enter();
      const String leg = 'RISK-P0S_A-S-2025-10-24+SEAS-A-IN-2025-10-31';
      combined('1', '2025-10-28', _a, leg);
      combined('2', '2025-10-29', '000000', leg);
      combined(
        '3',
        '2025-10-29',
        _a,
        'RISK-P0S_A-S-2025-10-24+XSEAS-A-IN-2025-10-31',
      );
      expect(await ids(), <String>[
        'POT-LIQ-2025-10-31',
        'SEAS-A-IN-2025-10-31',
      ]);
      // 순매매로 방향이 바뀌었어도(A 매수 몫 < 축소 매도) 그 몫은 이미 쓰였다.
      combined('4', '2025-10-29', _a, leg);
      expect(await ids(), <String>['POT-LIQ-2025-10-31']);
      combined(
        '5',
        '2025-10-29',
        '133690',
        'POT-LIQ-2025-10-31+POT-SMA-2025-10-31',
      );
      expect(await ids(), isEmpty);
    });

    test('POT 현금 = 청산 판정 날부터 SEAS-A-OUT 매도 + POT 매도 − POT 매수 · POT-LIQ · 청산 전 체결 제외', () async {
      await enter();
      int n = 0;
      void fill(
        String date,
        String strategy,
        String decision,
        String side,
        int q,
        double px,
        double comm,
        double tax,
      ) {
        n++;
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', ?, 'KR', "
          "'main', ?, ?, 'S', ?, 'LIMIT', ?, 'FILLED', 'c', 'x', 'LIVE')",
          <Object?>['i$n', 'k$n', date, strategy, decision, side, q],
        );
        db.execute(
          "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES (?, ?, 'x', 'FILLED')",
          <Object?>['b$n', 'i$n'],
        );
        db.execute(
          'INSERT INTO executions(execution_id, broker_order_no, executed_at, quantity, price, commission, tax) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          <Object?>['e$n', 'b$n', '${date}T01:00:00Z', q, px, comm, tax],
        );
      }

      fill(
        '2025-10-01',
        'P0S_POT',
        'POT-SMA-2025-09-30@2025-10-01',
        'BUY',
        9,
        1000,
        1,
        0,
      );
      fill(
        '2025-10-29',
        'P0S_POT',
        'POT-LIQ-2025-10-31@2025-10-29',
        'SELL',
        4,
        150000,
        90,
        0,
      );
      fill(
        '2026-04-28',
        'P0S_A',
        'SEAS-A-OUT-2026-04-30@2026-04-28',
        'SELL',
        10,
        12000,
        18,
        0,
      );
      fill(
        '2026-05-04',
        'P0S_POT',
        'POT-SMA-2026-04-30@2026-05-04',
        'BUY',
        1,
        100000,
        15,
        0,
      );
      fill(
        '2026-05-06',
        'P0S_POT',
        'POT-SMA-2026-04-30@2026-05-06',
        'SELL',
        0 + 1,
        1000,
        1,
        2,
      );
      // 계절 청산이 아닌 A 매도는 POT 로 가지 않는다.
      fill(
        '2026-05-07',
        'P0S_A',
        'A-REBAL-2026-05-07@2026-05-07',
        'SELL',
        5,
        12000,
        9,
        0,
      );
      final List<PotCashFlow> f = potCashFlowsSinceLiquidation(db);
      expect(f.map((PotCashFlow x) => x.kind), <PotCashFlowKind>[
        PotCashFlowKind.aExitSell,
        PotCashFlowKind.potBuy,
        PotCashFlowKind.potSell,
      ]);
      expect(
        potCashOf(f),
        Decimal.parse('119982') -
            Decimal.parse('100015') +
            Decimal.parse('997'),
      );
    });

    test('🆕 E16f2 — REVERSAL 행 = 수량 · 수수료 · 세금 음수(되돌린 POT 매수는 현금에서 빠진다 · R128 K2)', () {
      int n = 0;
      void fill(
        String strategy,
        String decision,
        String side,
        int q,
        double px,
        double comm,
        double tax,
      ) {
        n++;
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
          "'2026-05-04', 'KR', 'main', ?, ?, 'S', ?, 'LIMIT', ?, 'FILLED', 'c', 'x', 'LIVE')",
          <Object?>['i$n', 'k$n', strategy, decision, side, q],
        );
        db.execute(
          "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES (?, ?, 'x', 'FILLED')",
          <Object?>['b$n', 'i$n'],
        );
        db.execute(
          'INSERT INTO executions(execution_id, broker_order_no, executed_at, quantity, price, commission, tax) '
          "VALUES (?, ?, '2026-05-04T01:00:00Z', ?, ?, ?, ?)",
          <Object?>['e$n', 'b$n', q, px, comm, tax],
        );
      }

      fill(
        'P0S_A',
        'SEAS-A-OUT-2026-04-30@2026-05-04',
        'SELL',
        10,
        12000,
        18,
        0,
      );
      fill('P0S_POT', 'POT-SMA-2026-04-30@2026-05-04', 'BUY', 1, 100000, 15, 3);
      db.execute(
        'INSERT INTO executions(execution_id, broker_order_no, executed_at, quantity, price, commission, tax, '
        "fill_kind, reverses_fill_id) VALUES ('e2|REV', 'b2', '2026-05-04T01:00:00Z', 1, 100000, 15, 3, 'REVERSAL', 'e2')",
      );
      final List<PotCashFlow> f = potCashFlowsSinceLiquidation(db);
      expect(
        f.map((PotCashFlow x) => (x.kind, x.quantity)),
        <(PotCashFlowKind, int)>[
          (PotCashFlowKind.aExitSell, 10),
          (PotCashFlowKind.potBuy, 1),
          (PotCashFlowKind.potBuy, -1),
        ],
      );
      expect(
        f
            .map(
              (PotCashFlow x) =>
                  (Decimal.parse(x.commissionText), Decimal.parse(x.taxText)),
            )
            .last,
        (Decimal.parse('-15'), Decimal.parse('-3')),
      );
      expect(potCashOf(f), Decimal.parse('119982'));
    });

    test('🆕 R259(리뷰 3차 V1 부수) 🔴 A 청산이 같은 종목 다른 A 대상과 상계된 결합 id(RISK-…+SEAS-A-OUT-…) = A 청산 매도로 센다 · 앞이 같은 다른 id · POT-LIQ 결합 = 빠짐', () {
      int n = 0;
      void fill(String strategy, String decision, String side, int q) {
        n++;
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
          "'2026-05-04', 'KR', 'main', ?, ?, 'S', ?, 'LIMIT', ?, 'FILLED', 'c', 'x', 'LIVE')",
          <Object?>['i$n', 'k$n', strategy, decision, side, q],
        );
        db.execute(
          "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES (?, ?, 'x', 'FILLED')",
          <Object?>['b$n', 'i$n'],
        );
        db.execute(
          'INSERT INTO executions(execution_id, broker_order_no, executed_at, quantity, price, commission, tax) '
          "VALUES (?, ?, '2026-05-04T01:00:00Z', ?, 10000, 0, 0)",
          <Object?>['e$n', 'b$n', q],
        );
      }

      fill(
        'P0S_A',
        'RISK-P0S_A-S-2026-04-30+SEAS-A-OUT-2026-04-30@2026-05-04',
        'SELL',
        7,
      );
      fill('P0S_A', 'XSEAS-A-OUT-2026-04-30@2026-05-04', 'SELL', 1);
      fill('P0S_A', 'RISK-P0S_A-S-2026-04-30@2026-05-04', 'SELL', 2);
      fill(
        'P0S_POT',
        'POT-LIQ-2026-04-30+POT-SMA-2026-04-30@2026-05-04',
        'SELL',
        3,
      );
      final List<PotCashFlow> f = potCashFlowsSinceLiquidation(db);
      expect(
        f.map((PotCashFlow x) => (x.kind, x.quantity)),
        <(PotCashFlowKind, int)>[(PotCashFlowKind.aExitSell, 7)],
      );
    });
  });
}
