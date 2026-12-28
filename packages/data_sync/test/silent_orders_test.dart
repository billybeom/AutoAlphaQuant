// 🆕 R452(01 §8 미결 583 ⓑ · 616 · 618) — 계획한 주문이 말없이 그달에 빠지는 자리: 달 끝까지 못 나간 대상 · 다시 낸 날 못 산 몫의 값 ·
// 앱이 취소하지 않았는데 «취소됨»으로 끝난 주문. 모두 `PLANNED_ORDERS_MISSED` 한 번이고, 다시 내지 않는다.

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
        P0sStrategyIds.sleeveC: 'general',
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
