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
  }) => SeasonalAJob(
    db,
    mode: RunMode.live,
    kr: _kr,
    clock: _Clock(),
    cash: <String, OrderBroker>{
      'main': FakeOrderBroker(cashKrw: Decimal.parse(cash)),
    },
    holdings: () async => held,
    aSymbol: _a,
    configHash: 'cfg_seas',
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
