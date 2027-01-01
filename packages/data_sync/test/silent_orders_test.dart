// 🆕 R452(01 §8 미결 583 ⓑ · 616 · 618) — 계획한 주문이 말없이 그달에 빠지는 자리: 달 끝까지 못 나간 대상 · 다시 낸 날 못 산 몫의 값 ·
// 앱이 취소하지 않았는데 «취소됨»으로 끝난 주문 · 🆕 R504(630 · 567 ⓒ) 계절 매수 창이 끝나도록 못 낸 몫. 모두 `PLANNED_ORDERS_MISSED` 한
// 번이고, 다시 내지 않는다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

// 10월 말 계획 — 집행 11-02 · 마지막으로 낼 수 있는 날 11-30(11월 말) · 다음 계획 12-01.
const String _monthEnd = '2026-10-30';
const String _exec = '2026-11-02';
const String _last = '2026-11-30';
const String _expires = '2026-12-01';

class _Clock implements Clock {
  DateTime now = DateTime.utc(2026, 11, 2);

  @override
  DateTime nowUtc() => now;
}

class _CashBroker extends FakeOrderBroker {
  int asked = 0;

  @override
  Future<Decimal> orderableCashKrw() {
    asked++;
    return super.orderableCashKrw();
  }
}

void main() {
  late Directory dir;
  late Database db;
  late SqliteOrderLedger ledger;
  late _Clock clock;
  late _CashBroker general;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_silent_');
    clock = _Clock();
    db = openLocalLedger(dir.path, RunMode.live, clock: () => clock.now);
    ledger = SqliteOrderLedger(db, mode: RunMode.live, clock: clock, kr: _kr);
    general = _CashBroker()..cashKrw = Decimal.fromInt(900000);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// [day] 의 [kst] 시각에 재개 단계를 돈다 → 낸 알림([tell] = 알림 장부에 적는다).
  Future<Set<String>> at(
    String day,
    String kst, {
    bool tell = true,
    OperatingMode op = OperatingMode.autoTrade,
  }) async {
    clock.now = DateTime.parse('${day}T$kst:00Z')
        .subtract(const Duration(hours: 9));
    final Set<String> alerts = (await ResumeJob(
      db,
      runMode: RunMode.live,
      operatingMode: op,
      kr: _kr,
      clock: clock,
      ledger: ledger,
      brokers: <String, AccountBroker>{'general': general},
      accountByStrategy: const <String, String>{
        P0sStrategyIds.sleeveA: 'general',
        P0sStrategyIds.sleeveC: 'general',
        P0sStrategyIds.pot: 'general',
      },
      fillCosts: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
      lease: FakeLeaseGate(),
      reevaluator: FakeResumeReevaluator(),
      ladder: ResumeLadder.defaults,
      recheckDelay: Duration.zero,
      sleep: (Duration _) async {},
    ).run(TradeDate(day))).alerts;
    if (tell) {
      await SqliteAlertSink(db, clock: clock).emit(kResumeAlertSource, alerts);
    }
    return alerts;
  }

  const Set<String> missed = <String>{AlertCodes.plannedOrdersMissed};

  OrderTarget target(
    String symbol,
    OrderSide side, {
    int krw = 500000,
    String logical = 'C-REBAL-$_monthEnd',
  }) => OrderTarget(
    logicalDecisionId: logical,
    strategyId: P0sStrategyIds.sleeveC,
    symbol: symbol,
    side: side,
    sizing: AmountSizing(Decimal.fromInt(krw)),
    instrument: InstrumentKind.etf,
  );

  /// 월말 계획 하나([state] = `planned_work` 상태 · null = 그 행이 없는 옛 계획).
  void plan(
    List<OrderTarget> targets, {
    String asOf = _monthEnd,
    String exec = _exec,
    String expires = _expires,
    String due = _last,
    String? state = 'PLANNED',
  }) {
    final String outputs = jsonEncode(<String, Object?>{
      'targets': <Object?>[
        for (final OrderTarget t in targets) orderTargetToJson(t),
      ],
      'execution_day': exec,
    });
    db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
      "VALUES (?, 'REBALANCE', 'x', ?, ?, '{}', ?, 'c')",
      <Object?>[rebalancePlanIdOf(asOf), asOf, expires, outputs],
    );
    if (state == null) return;
    db.execute(
      'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
      "VALUES (?, 'x', ?, 'LIVE', 'REBALANCE', ?, 'r', 'MONTHLY_REGULAR', 'c')",
      <Object?>[monthEndDecisionIdOf(asOf), asOf, P0sStrategyIds.deposit],
    );
    inLedgerTransaction(
      db,
      () => registerPlannedWork(
        db,
        kind: ResumeWorkKinds.monthlyPlan,
        decisionId: monthEndDecisionIdOf(asOf),
        dueBy: TradeDate(due),
        oneLine: '월말',
        payloadJson: outputs,
        createdAtUtc: '${asOf}T09:00:00.000Z',
      ),
    );
    db.execute(
      'UPDATE planned_work SET state = ? WHERE decision_id = ?',
      <Object?>[state, monthEndDecisionIdOf(asOf)],
    );
  }

  /// 원 종가 — 확인하는 날들의 앞 세션마다.
  void closes(Map<String, int> price) {
    for (final MapEntry<String, int>(:String key, :int value)
        in price.entries) {
      for (final String day in <String>[
        '2026-11-26',
        '2026-11-27',
        _last,
        _expires,
        '2026-12-02',
      ]) {
        db.execute(
          'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
          "VALUES (?, 'KR', ?, 1, 1, 1, 1, ?, 1)",
          <Object?>[day, key, value],
        );
      }
    }
  }

  void hold(String symbol, int quantity) => db.execute(
    'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
    "VALUES ('KR', ?, ?, ?, 1, '2026-07-01', 'x')",
    <Object?>[symbol, P0sStrategyIds.sleeveC, quantity],
  );

  /// 의도 한 줄([filled] = 브로커 주문의 누적 체결 · null = 브로커 주문 없음).
  void intent(
    String id, {
    String day = _exec,
    String symbol = '0085P0',
    String side = 'BUY',
    String logical = 'C-REBAL-$_monthEnd',
    String type = 'LIMIT',
    String status = 'FILLED',
    String? error,
    String strategy = P0sStrategyIds.sleeveC,
    String updated = '2026-11-02T06:45:00.000Z',
  }) => db.execute(
    'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, decision_id, '
    'symbol, side, order_type, quantity, limit_price, status, error_message, config_hash, updated_at, mode) VALUES '
    "(?, ?, 'x', ?, 'KR', 'general', ?, ?, ?, ?, ?, 3, 10050, ?, ?, 'c', ?, 'LIVE')",
    <Object?>[
      id,
      'k$id',
      day,
      strategy,
      '$logical@$day',
      symbol,
      side,
      type,
      status,
      error,
      updated,
    ],
  );

  group('🔴 달 끝까지 한 번도 못 낸 대상(시세가 내내 비었다)은 말한다(미결 583 ⓑ)', () {
    setUp(() {
      closes(<String, int>{'0085P0': 10000, '411060': 15000});
      hold('411060', 40);
    });

    test('🔴 마지막 날 주문 시각이 지나면 한 번 — 그 앞은 조용하고, 말한 뒤에도 조용하다', () async {
      plan(<OrderTarget>[target('0085P0', OrderSide.buy)]);
      expect(await at('2026-11-27', '15:45'), isEmpty);
      expect(await at(_last, '07:00'), isEmpty);
      expect(await at(_last, '10:30'), isEmpty); // 아직 낼 수 있다.
      expect(await at(_last, '15:45', tell: false), missed);
      // 알리기 전에 죽었으면 다시 말하고, 말했으면 그 뒤로는 조용하다.
      expect(await at(_expires, '07:00'), missed);
      expect(await at(_expires, '07:01'), isEmpty);
      expect(await at('2026-12-02', '07:00'), isEmpty);
    });

    test('팔 종목이 내내 비었어도 같다 · 폰이 꺼져 늦게 봐도 한 번은 말한다', () async {
      plan(<OrderTarget>[target('411060', OrderSide.sell)]);
      expect(await at('2026-12-02', '09:10'), missed);
      expect(await at('2026-12-02', '15:45'), isEmpty);
    });

    test('이달에 다른 일로 이미 말했어도 새로 말한다', () async {
      plan(<OrderTarget>[target('0085P0', OrderSide.buy)]);
      clock.now = DateTime.utc(2026, 11, 5);
      await SqliteAlertSink(db, clock: clock).emit(kResumeAlertSource, missed);
      expect(await at(_last, '15:45'), missed);
    });

    for (final (String? state, bool told) in <(String?, bool)>[
      ('PLANNED', true),
      ('EXPIRED', true),
      ('BLOCKED', true),
      (null, true),
      // 끝남 = 다 냈거나 다시 내도 0주 · 대체 = 그때 이미 말했다 · 재판정 = 새 계획이 맡았다.
      ('DONE', false),
      ('SUPERSEDED', false),
      ('REEVALUATED', false),
    ]) {
      test('계획 상태 $state = ${told ? '말한다' : '조용하다'}', () async {
        plan(<OrderTarget>[target('0085P0', OrderSide.buy)], state: state);
        expect(await at(_expires, '07:00'), told ? missed : isEmpty);
      });
    }

    test('🔴 새 월말 계획이 섰으면 말하지 않는다 — 그 계획이 남은 차이를 셌다', () async {
      plan(<OrderTarget>[target('0085P0', OrderSide.buy)]);
      plan(
        <OrderTarget>[
          target('0085P0', OrderSide.buy, logical: 'C-REBAL-$_last'),
        ],
        asOf: _last,
        exec: _expires,
        expires: '2027-01-04',
        due: '2026-12-31',
      );
      expect(await at(_expires, '09:10'), isEmpty);
    });

    test('다 낸 달(체결 · 거부 · 실효 무엇이든 행이 있다)은 조용하다 · 돈을 묻지도 않는다', () async {
      plan(<OrderTarget>[
        target('0085P0', OrderSide.buy),
        target('411060', OrderSide.sell),
      ]);
      intent('b');
      intent('s', symbol: '411060', side: 'SELL');
      expect(await at(_last, '15:45'), isEmpty);
      expect(await at(_expires, '07:00'), isEmpty);
      expect(general.asked, 0);
      // 하나만 냈으면 나머지를 말한다.
      db.execute("DELETE FROM order_intents WHERE intent_id = 's'");
      expect(await at(_expires, '07:00'), missed);
    });

    test('다시 내도 0주인 대상(한 주 값이 안 되는 금액 · 돈이 모자란 매수)은 말하지 않는다(LF10)', () async {
      plan(<OrderTarget>[target('0085P0', OrderSide.buy, krw: 9000)]);
      expect(await at(_last, '15:45'), isEmpty);
      db
        ..execute('DELETE FROM planned_work_transition')
        ..execute('DELETE FROM planned_work')
        ..execute('DELETE FROM decision_log')
        ..execute('DELETE FROM plan_snapshot');
      plan(<OrderTarget>[target('0085P0', OrderSide.buy)]);
      // 한 주 = 지정가 10,050 × (1 + 비용 0.115%) = 10,061.56원.
      general.cashKrw = Decimal.fromInt(10061);
      expect(await at(_expires, '07:00'), isEmpty);
      general.cashKrw = Decimal.fromInt(10062);
      expect(await at(_expires, '07:00'), missed);
    });

    test(
      '🔴 아직 돈을 넣지 않은 계좌는 돈이 모자란 것이다 = 달마다 말하지 않는다 · 돈이 있는데 못 냈으면 말한다',
      () async {
        db.execute('DELETE FROM positions');
        plan(<OrderTarget>[target('0085P0', OrderSide.buy)]);
        general.cashKrw = Decimal.zero;
        expect(await at(_expires, '07:00'), isEmpty);
        general.cashKrw = Decimal.fromInt(900000);
        expect(await at(_expires, '07:00'), missed);
      },
    );

    test(
      '🔴 다음 날 아침에 봐도 마지막 날의 기준가로 센다 — 밤사이 값이 내려 한 주를 살 수 있게 된 것은 못 낸 주문이 아니다',
      () async {
        plan(<OrderTarget>[target('0085P0', OrderSide.buy, krw: 12000)]);
        // 마지막 날의 기준가(11-27 종가)는 2만 원 = 0주 · 그날 저녁 종가는 1만 원.
        db.execute(
          "UPDATE daily_prices SET close_unadj = 20000 WHERE symbol = '0085P0' AND trade_date = '2026-11-27'",
        );
        expect(await at(_last, '15:45'), isEmpty);
        expect(await at(_expires, '07:00'), isEmpty);
        // 그날 저녁 종가를 못 받았어도 같다.
        db.execute("DELETE FROM daily_prices WHERE trade_date = '$_last'");
        expect(await at(_expires, '07:00'), isEmpty);
      },
    );

    test('안내 모드 = 말하지 않는다(주문을 앱이 내지 않는다)', () async {
      plan(<OrderTarget>[target('0085P0', OrderSide.buy)]);
      expect(
        await at(_expires, '07:00', op: OperatingMode.advisory),
        isNot(contains(AlertCodes.plannedOrdersMissed)),
      );
    });
  });

  group('🔴 R504 — 계절 매수 창이 끝나도록 못 낸 몫은 말한다(미결 630 · 567 ⓒ)', () {
    // 10월 창 = 10-28 · 29 · 30(마지막 날) · 다음 세션 = 11-02.
    const List<String> days = <String>[
      '2026-10-28',
      '2026-10-29',
      '2026-10-30',
    ];
    const String entry = 'SEAS-A-IN-2026-10-30';
    const String kosdaq = '229200';
    const String parked = '133690';

    /// 계절 판정 하나 — [state] = 남은 일의 상태(null = 그 행이 없다) · [from] = 그 상태로 옮기기 앞의 상태.
    void judged({
      String outcome = 'enter',
      String? side = 'BUY',
      int shares = 200,
      bool pot = false,
      bool late = false,
      String? state = 'PLANNED',
      String? verdict,
      String? from,
    }) {
      final String id = side == 'SELL' ? 'SEAS-A-OUT-2026-10-30' : entry;
      final String trigger = jsonEncode(<String, Object?>{
        'outcome': outcome,
        'anchor': days.last,
        'execution_days': days,
        'a_symbol': kosdaq,
        'side': side,
        'target_shares': shares,
        'liquidate_pot': pot,
        if (late) 'late': true,
      });
      db.execute(
        'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, weights_before, '
        "weights_after, config_hash, created_at) VALUES ('E', ?, 'LIVE', 'SEASONAL', ?, ?, '[]', '[]', 'c', 'x')",
        <Object?>[days.first, id, trigger],
      );
      if (state == null) return;
      inLedgerTransaction(
        db,
        () => registerPlannedWork(
          db,
          kind: ResumeWorkKinds.seasonalWindow,
          decisionId: id,
          dueBy: TradeDate(days.last),
          oneLine: '계절',
          payloadJson: trigger,
          createdAtUtc: '2026-10-27T23:00:00.000Z',
        ),
      );
      db.execute(
        'UPDATE planned_work SET state = ?, verdict_code = ? WHERE decision_id = ?',
        <Object?>[state, verdict, id],
      );
      if (from == null) return;
      db.execute(
        'INSERT INTO planned_work_transition(transition_id, work_id, from_state, to_state, occurred_at) '
        "VALUES ('T', ?, ?, ?, 'x')",
        <Object?>[plannedWorkIdOf(id), from, state],
      );
    }

    /// [day] 에 [quantity]주를 내고 [filled]주가 체결된 계절 매수.
    void leg(
      String day,
      int quantity, {
      int? filled,
      String? status,
      String updated = '2026-10-30T06:45:09.000Z',
    }) {
      final int done = filled ?? quantity;
      intent(
        day,
        day: day,
        symbol: kosdaq,
        logical: entry,
        strategy: P0sStrategyIds.sleeveA,
        type: day == days.last ? 'MARKET' : 'LIMIT',
        status: status ?? (done == quantity ? 'FILLED' : 'EXPIRED'),
        updated: updated,
      );
      db
        ..execute(
          'UPDATE order_intents SET quantity = ? WHERE intent_id = ?',
          <Object?>[quantity, day],
        )
        ..execute(
          'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty, raw_response) '
          "VALUES (?, ?, 'x', 'x', ?, ?, ?)",
          <Object?>[
            '$day:1',
            day,
            done,
            quantity - done,
            recordedFillJson(
              DailyFillRow(
                orderDate: TradeDate(day),
                odno: '1',
                isCancelRow: false,
                symbol: kosdaq,
                side: OrderSide.buy,
                orderQty: quantity,
                orderPrice: Decimal.fromInt(10050),
                cumFilledQty: done,
                cumFilledAmount: Decimal.fromInt(done * 10000),
                remainingQty: quantity - done,
              ),
              clock.now,
            ),
          ],
        );
    }

    /// 재개를 앞세운 주문 잡이 [day] 의 [kst] 에 돌았다.
    Future<void> ran(
      String job,
      String day,
      String kst, [
      JobRunStatus status = JobRunStatus.success,
    ]) {
      final DateTime start = DateTime.parse('${day}T$kst:05Z')
          .subtract(const Duration(hours: 9));
      return SqliteJobRunLog(db).record(
        JobRunEntry(
          rid: '$job-$day-$kst',
          checkName: 'live-auto-$job',
          sessionDay: TradeDate(day),
          startedAtUtc: start,
          finishedAtUtc: start.add(const Duration(seconds: 20)),
          status: status,
        ),
      );
    }

    void park(int quantity) => db.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', ?, ?, ?, 1, '2026-05-04', 'x')",
      <Object?>[parked, P0sStrategyIds.pot, quantity],
    );

    setUp(() {
      for (final String day in <String>[
        '2026-10-28',
        '2026-10-29',
        '2026-10-30',
      ]) {
        db.execute(
          'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
          "VALUES (?, 'KR', ?, 1, 1, 1, 1, 10000, 1)",
          <Object?>[day, kosdaq],
        );
      }
    });

    test('🔴 마지막 날 몫이 안 나갔으면 그날 마감 때 한 번 — 그 앞은 조용하고, 말한 뒤로도 조용하다', () async {
      judged();
      leg(days[0], 67);
      leg(days[1], 67);
      expect(await at(days[1], '15:45'), isEmpty);
      expect(await at(days[2], '10:30'), isEmpty); // 아직 낼 수 있다.
      expect(await at(days[2], '15:45', tell: false), missed);
      // 알리기 전에 죽었으면 다시 말한다.
      expect(await at('2026-11-02', '07:00'), missed);
      expect(await at('2026-11-02', '09:10'), isEmpty);
      expect(await at('2026-12-01', '09:10'), isEmpty);
    });

    test('사흘 다 냈으면 조용하다 — 마지막 날 몫이 아직 열려 있어도 · 돈을 묻지도 않는다', () async {
      judged();
      leg(days[0], 67);
      leg(days[1], 67, filled: 60);
      leg(days[2], 73, filled: 0, status: 'SUBMITTED');
      expect(await at(days[2], '15:45'), isEmpty);
      db
        ..execute("UPDATE order_intents SET status = 'FILLED'")
        ..execute(
          'UPDATE broker_orders SET filled_qty = 73, remaining_qty = 0 WHERE intent_id = ?',
          <Object?>[days[2]],
        );
      expect(await at('2026-11-02', '07:00'), isEmpty);
      expect(general.asked, 0);
    });

    test('돈이 모자라 줄여 낸 마지막 날 몫은 «낸 것»이다(LF10)', () async {
      judged();
      leg(days[0], 67);
      leg(days[1], 67);
      leg(days[2], 10);
      expect(await at(days[2], '15:45'), isEmpty);
      expect(await at('2026-11-02', '07:00'), isEmpty);
    });

    test('🔴 마지막 날 시장가가 덜 체결된 채 마감됐으면 다음 거래일 아침에 한 번', () async {
      judged(state: 'DONE');
      leg(days[0], 67);
      leg(days[1], 67);
      leg(days[2], 66, filled: 50);
      await ran('kr_order_close', days[2], '15:45');
      // 남은 몫 = 목표 200 − 사흘의 체결 184.
      final List<(OrderTarget, DateTime)> left = (await unissuedSeasonalTargets(
        db,
        ledger,
        nowUtc: DateTime.utc(2026, 11, 1, 22),
        closesAt: (TradeDate d) => DateTime.parse('${d.yyyyMmDd}T06:00:00Z'),
      ))!.left;
      expect((left.single.$1.sizing as ShareSizing).shares, 16);
      expect(left.single.$2, DateTime.utc(2026, 10, 30, 6, 45, 9));
      expect(await at('2026-11-02', '07:00'), missed);
      expect(await at('2026-11-02', '09:10'), isEmpty);
    });

    for (final (int filled, bool told) in <(int, bool)>[
      (20, true),
      (50, false),
      (67, false),
    ]) {
      test(
        '축소 진입이면 절반(100주)이 목표다 — 날마다 $filled주 체결 = ${told ? '말한다' : '조용하다'}',
        () async {
          judged(state: 'REEVALUATED', verdict: 'EXECUTED_AS_REEVALUATED');
          db.execute(
            'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
            "config_hash, parent_decision_id) VALUES ('D', 'x', ?, 'LIVE', 'ENTRY', 'P0S_A', 'r', 'HUMAN_REDUCED', 'c', ?)",
            <Object?>[days[1], entry],
          );
          leg(days[0], 67, filled: filled);
          leg(days[1], 67, filled: filled);
          expect(await at(days[2], '15:45'), told ? missed : isEmpty);
        },
      );
    }

    for (final (String? state, String? verdict, String? from, bool told)
        in <(String?, String?, String?, bool)>[
          ('PLANNED', null, null, true),
          ('EXPIRED', 'EXPIRED', 'PLANNED', true),
          ('REEVALUATED', 'EXECUTED_AS_REEVALUATED', 'BLOCKED', true),
          (null, null, null, true),
          // 사람에게 물었는데 고르지 않았다 · 건너뛰기를 골랐다 = 사람이 안다.
          ('BLOCKED', 'BLOCKED', 'PLANNED', false),
          ('EXPIRED', 'EXPIRED', 'BLOCKED', false),
          ('SUPERSEDED', 'SUPERSEDED', 'BLOCKED', false),
          ('REEVALUATED', 'SUPERSEDED', 'PLANNED', false),
        ]) {
      test(
        '진입의 상태 $state · $verdict ← $from = ${told ? '말한다' : '조용하다'}',
        () async {
          judged(state: state, verdict: verdict, from: from);
          final Set<String> alerts = await at(days[2], '15:45');
          expect(alerts.containsAll(missed), told, reason: '$alerts');
        },
      );
    }

    test('🔴 한 주도 못 살 돈이면 조용하고(LF10), 그렇게 본 뒤에 들어온 돈으로 뒤늦게 울리지 않는다', () async {
      judged();
      general.cashKrw = Decimal.fromInt(10061);
      expect(await at(days[2], '15:45'), isEmpty);
      await ran('kr_order_close', days[2], '15:45');
      general.cashKrw = Decimal.fromInt(900000);
      general.asked = 0;
      expect(await at('2026-11-02', '07:00'), isEmpty);
      expect(await at('2026-11-25', '09:10'), isEmpty);
      expect(general.asked, 0);
    });

    test(
      '🔴 폰이 꺼져 며칠 뒤에 봐도 한 번은 말한다 — 창 안에서 돈 회차 · 실패한 회차는 «본 것»이 아니다',
      () async {
        judged();
        await ran('kr_order_close', days[1], '15:45');
        await ran('kr_order_close', days[2], '15:45', JobRunStatus.failed);
        expect(await at('2026-11-04', '09:10'), containsAll(missed));
        expect(await at('2026-11-04', '15:45'), isEmpty);
      },
    );

    test('마지막 날 몫이 같은 종목의 다른 주문과 합쳐 나갔으면 «낸 것»이다 · 다른 결정의 주문은 아니다', () async {
      const String merged = 'B-REBAL-2026-09-30+$entry';
      for (final (String logical, String status, bool told)
          in <(String, String, bool)>[
            (merged, 'FILLED', false),
            // 덜 체결된 채 마감됐다 — 계절이 섞인 주문은 이월하지 않는다.
            (merged, 'EXPIRED', true),
            ('B-REBAL-2026-09-30', 'FILLED', true),
          ]) {
        db
          ..execute('DELETE FROM order_intents')
          ..execute('DELETE FROM planned_work_transition')
          ..execute('DELETE FROM planned_work')
          ..execute('DELETE FROM rebalance_event');
        judged();
        intent(
          'x',
          day: days[2],
          symbol: kosdaq,
          logical: logical,
          strategy: P0sStrategyIds.sleeveA,
          type: 'MARKET',
          status: status,
          updated: '2026-10-30T06:45:09.000Z',
        );
        expect(
          await at('2026-11-02', '07:00', tell: false),
          told ? missed : isEmpty,
          reason: '$logical $status',
        );
      }
    });

    test('🔴 늦게 봐도 돈은 마지막 날의 기준가로 센다', () async {
      judged();
      // 그 뒤로 값이 백 배가 됐다 → 오늘 값으로 세면 «한 주도 못 산다»가 되어 말없이 넘어간다.
      db.execute(
        'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES ('2026-11-03', 'KR', ?, 1, 1, 1, 1, 1000000, 1)",
        <Object?>[kosdaq],
      );
      expect(await at('2026-11-04', '09:10'), containsAll(missed));
    });

    test('🔴 판정 기록이 깨져 있어도 재개는 끝까지 돈다 — 그날의 다른 주문을 멈추지 않는다', () async {
      judged();
      db.execute(
        "UPDATE rebalance_event SET trigger_snapshot = json_remove(trigger_snapshot, '\$.outcome')",
      );
      expect(await at(days[2], '15:45'), isEmpty);
    });

    test('🔴 다 못 판 계절 청산은 여기서 말하지 않는다 — 다음 거래일에 이어 판다(R434)', () async {
      judged(outcome: 'exit', side: 'SELL', shares: 30);
      db.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', ?, ?, 30, 1, '2026-05-04', 'x')",
        <Object?>[kosdaq, P0sStrategyIds.sleeveA],
      );
      expect(await at(days[2], '15:45'), isEmpty);
      expect(
        await at('2026-11-02', '07:00'),
        isNot(contains(AlertCodes.plannedOrdersMissed)),
      );
    });

    group('임시 보유(POT)를 파는 주문은 첫날 한 번뿐이다', () {
      // A 몫은 사흘 다 냈다.
      void allBought() {
        leg(days[0], 67);
        leg(days[1], 67);
        leg(days[2], 66);
      }

      void sold(String status) => intent(
        'pot',
        day: days[0],
        symbol: parked,
        side: 'SELL',
        logical: 'POT-LIQ-2026-10-30',
        strategy: P0sStrategyIds.pot,
        status: status,
      );

      test('🔴 내지 못하고 아직 들고 있으면 말한다', () async {
        judged(pot: true);
        allBought();
        park(4);
        expect(await at(days[2], '15:45'), missed);
      });

      for (final (String what, int held, String? status)
          in <(String, int, String?)>[
            ('팔았다', 0, 'FILLED'),
            ('냈는데 거부됐다 = 그때 말했다', 4, 'REJECTED'),
            ('들고 있는 것이 없다', 0, null),
          ]) {
        test('$what = 조용하다', () async {
          judged(pot: true);
          allBought();
          park(held);
          if (status != null) sold(status);
          expect(await at(days[2], '15:45'), isEmpty);
        });
      }

      test('사지 않는 해(차단기)도 POT 는 판다 → 못 냈으면 말한다', () async {
        judged(
          outcome: 'breakerSkip',
          side: null,
          shares: 0,
          pot: true,
          state: null,
        );
        park(4);
        expect(await at(days[2], '15:45'), missed);
      });

      test('늦게 한 진입을 사람이 고르지 않았으면 POT 도 팔 차례가 아니다', () async {
        judged(pot: true, late: true, state: 'BLOCKED', verdict: 'BLOCKED');
        park(4);
        expect(
          await at(days[2], '15:45'),
          isNot(contains(AlertCodes.plannedOrdersMissed)),
        );
      });
    });
  });

  test('이월 후보에 «매도에 묶여 못 산 몫»인지와 그날의 지정가가 실린다(미결 616)', () async {
    intent(
      'later',
      status: 'SKIPPED',
      error: '${kSellUnfilledPrefix}5주 가운데 3주 — 까닭',
    );
    intent('sent', symbol: '411060', status: 'EXPIRED');
    db.execute(
      'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty, raw_response) '
      "VALUES ('$_exec:1', 'sent', 'x', 'EXPIRED', 0, 3, ?)",
      <Object?>[
        recordedFillJson(
          DailyFillRow(
            orderDate: const TradeDate(_exec),
            odno: '1',
            isCancelRow: false,
            symbol: '411060',
            side: OrderSide.buy,
            orderQty: 3,
            orderPrice: Decimal.fromInt(10050),
            cumFilledQty: 0,
            cumFilledAmount: Decimal.zero,
            remainingQty: 3,
          ),
          clock.now,
        ),
      ],
    );
    final Map<String, ExpiredIntent> all = <String, ExpiredIntent>{
      for (final ExpiredIntent e in await ledger.expiredIntents(
        const TradeDate(_exec),
      ))
        e.symbol: e,
    };
    expect((all['0085P0']!.unfunded, all['411060']!.unfunded), (true, false));
    expect(all['0085P0']!.limitPrice, Decimal.fromInt(10050));
    expect(all['411060']!.limitPrice, Decimal.fromInt(10050));
    db.execute('UPDATE order_intents SET limit_price = NULL');
    expect(
      (await ledger.expiredIntents(const TradeDate(_exec)))
          .map((ExpiredIntent e) => e.limitPrice),
      <Decimal?>[null, null],
    );
  });

  test('취소된 매도의 안 팔린 몫을 읽는다 — 그 기간의 «취소됨» 매도만(미결 616)', () async {
    intent('d0', day: '2026-10-30', side: 'SELL', status: 'CANCELLED');
    intent('d1', side: 'SELL', status: 'CANCELLED');
    intent('d2', day: '2026-11-03', side: 'SELL', status: 'CANCELLED');
    intent('d3', day: '2026-11-04', side: 'SELL', status: 'CANCELLED');
    intent('buy', status: 'CANCELLED');
    for (final String status in <String>['FILLED', 'EXPIRED', 'REJECTED']) {
      intent(status, side: 'SELL', status: status);
    }
    db
      ..execute(
        'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
        "VALUES ('$_exec:1', 'd1', 'x', 'CANCELLED', 1, 0)",
      )
      ..execute(
        "UPDATE order_intents SET limit_price = NULL WHERE intent_id = 'd2'",
      );
    expect(
      await ledger.cancelledSells(
        from: const TradeDate(_exec),
        before: const TradeDate('2026-11-04'),
      ),
      unorderedEquals(<CancelledSell>[
        (account: 'general', unsold: 2, limitPrice: Decimal.fromInt(10050)),
        (account: 'general', unsold: 3, limitPrice: null),
      ]),
    );
  });

  group('🔴 앱이 취소하지 않았는데 «취소됨»으로 끝난 주문은 말한다(미결 618)', () {
    /// 킬스위치의 취소 보고 한 줄.
    void report(String intentId, String outcome) => db.execute(
      'INSERT INTO kill_switch_event(event_id, occurred_at, kind, channel, decision_id, summary) '
      "VALUES ('E', 'x', 'CANCEL_REPORT', NULL, NULL, ?)",
      <Object?>[
        jsonEncode(<String, Object?>{
          'items': <Object?>[
            <String, Object?>{
              'intent_id': intentId,
              'symbol': 'x',
              'outcome': outcome,
            },
          ],
        }),
      ],
    );

    test('🔴 다음 날 아침 한 번 — 사든 팔든 · 말한 뒤에는 조용하다', () async {
      for (final String side in <String>['BUY', 'SELL']) {
        db
          ..execute('DELETE FROM order_intents')
          ..execute('DELETE FROM alert_event');
        intent(
          'c$side',
          side: side,
          status: 'CANCELLED',
          error: 'CANCELLED: 취소 확인 2주',
        );
        expect(await at('2026-11-03', '07:00', tell: false), missed);
        expect(await at('2026-11-03', '07:00'), missed);
        expect(await at('2026-11-03', '09:10'), isEmpty);
        expect(await at('2026-11-04', '07:00'), isEmpty);
      }
    });

    for (final (String outcome, bool told) in <(String, bool)>[
      ('CANCELLED', false),
      ('UNKNOWN', false), // 취소를 보냈는데 답을 몰랐다 = 우리 취소다.
      ('FAILED', true),
      ('NOT_CANCELLED_UNKNOWN_INTENT', true),
      ('IN_FLIGHT', true),
    ]) {
      test(
        '킬스위치 취소 보고 = $outcome → ${told ? '말한다' : '사람이 눌렀다 = 조용하다'}',
        () async {
          intent('c', status: 'CANCELLED');
          report('c', outcome);
          expect(await at('2026-11-03', '07:00'), told ? missed : isEmpty);
        },
      );
    }

    test('🔴 읽을 수 없는 보고가 섞여도 던지지 않는다 — 주문 잡 앞의 가드가 멈추면 안 된다', () async {
      intent('c', status: 'CANCELLED');
      for (final (int i, String summary) in <String>[
        '깨진 글',
        '{"items":["c",1,null]}',
        '{"items":[{"outcome":"CANCELLED"},{"intent_id":3,"outcome":"CANCELLED"}]}',
        '{"items":3}',
        '[]',
      ].indexed) {
        db.execute(
          'INSERT INTO kill_switch_event(event_id, occurred_at, kind, channel, decision_id, summary) '
          "VALUES (?, 'x', 'CANCEL_REPORT', NULL, NULL, ?)",
          <Object?>['B$i', summary],
        );
      }
      // 취소 보고가 아닌 줄은 보지 않는다.
      db.execute(
        'INSERT INTO kill_switch_event(event_id, occurred_at, kind, channel, decision_id, summary) '
        "VALUES ('A', 'x', 'ACTIVATED', 'APP', NULL, '{\"items\":[{\"intent_id\":\"c\",\"outcome\":\"CANCELLED\"}]}')",
      );
      expect(killCancelledIntents(db), isEmpty);
      expect(await at('2026-11-03', '07:00', tell: false), missed);
      report('c', 'CANCELLED');
      expect(killCancelledIntents(db), <String>{'c'});
      expect(await at('2026-11-03', '07:00'), isEmpty);
    });

    test('다른 주문의 취소 보고는 이 주문과 상관없다', () async {
      intent('c', status: 'CANCELLED');
      report('other', 'CANCELLED');
      expect(await at('2026-11-03', '07:00'), missed);
    });

    test('규칙이 다시 내는 것(계절 마지막 날 앞 몫 · 계절 청산)은 말하지 않는다 · 위험 축소 매도 · 계절 진입 마지막 날은 말한다', () async {
      for (final (String logical, String type, bool told)
          in <(String, String, bool)>[
            ('SEAS-A-IN-$_monthEnd', 'LIMIT', false),
            ('SEAS-A-IN-$_monthEnd', 'MARKET', true),
            ('SEAS-A-OUT-$_monthEnd', 'MARKET', false),
            // 취소된 축소 매도는 «냄»으로 세어 다시 내지 않는다(거부 · 접수 전 멈춤만 다시 낸다).
            ('RISK-P0S_A-S-$_monthEnd', 'LIMIT', true),
          ]) {
        db
          ..execute('DELETE FROM order_intents')
          ..execute('DELETE FROM alert_event');
        intent(
          'c',
          logical: logical,
          type: type,
          strategy: P0sStrategyIds.sleeveA,
          status: 'CANCELLED',
        );
        expect(
          await at('2026-11-03', '07:00'),
          told ? missed : isEmpty,
          reason: '$logical $type',
        );
      }
    });

    test('새 월말 계획이 섰으면 말하지 않는다', () async {
      intent('c', status: 'CANCELLED');
      plan(
        const <OrderTarget>[],
        asOf: _last,
        exec: _expires,
        expires: '2027-01-04',
        due: '2026-12-31',
      );
      expect(await at(_expires, '09:10'), isEmpty);
    });
  });
}
