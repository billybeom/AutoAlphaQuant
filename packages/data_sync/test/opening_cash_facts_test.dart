// 🆕 R478(설계 01 §8 미결 619) — 오늘 첫 주문 앞의 계좌별 예수금 읽기(대사가 적어 둔 관측값에서).

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const TradeDate _day = TradeDate('2027-03-02');

/// [day] 의 KST [h]시 [m]분.
DateTime _kst(TradeDate day, int h, int m) =>
    DateTime.parse('${day.yyyyMmDd}T00:00:00Z')
        .add(Duration(hours: h - 9, minutes: m));

class _Clock implements Clock {
  _Clock(this.at);

  DateTime at;

  @override
  DateTime nowUtc() => at;
}

/// 매도가 내자마자 다 팔리는 증권사 — 예수금 두 가지(오늘 찾을 수 있는 D+0 · 매수에 쓰는 D+2)를 따로 답한다.
class _Seller extends FakeOrderBroker {
  _Seller({required int settled, required int orderable, this.late = true})
    : super(cashKrw: Decimal.fromInt(orderable), orderDate: _day) {
    settledCashKrw = Decimal.fromInt(settled);
  }

  /// 판 돈이 그날 예수금에 안 보인다.
  final bool late;

  /// 잔고 답에 D+2 칸이 없다.
  bool hidesOrderable = false;

  @override
  Future<BrokerBalance> balance() async {
    final BrokerBalance b = await super.balance();
    return BrokerBalance(
      holdings: b.holdings,
      cashKrw: b.cashKrw,
      orderableCashKrw: hidesOrderable ? null : b.orderableCashKrw,
    );
  }

  /// 앞으로 이만큼의 예수금 조회가 실패한다(1 = 매도 앞에서 읽는 것만).
  int cashFailures = 0;

  @override
  Future<Decimal> orderableCashKrw() async {
    if (cashFailures > 0) {
      cashFailures--;
      throw StateError('HTTP 500');
    }
    return super.orderableCashKrw();
  }

  @override
  Future<BrokerSubmitResult> submit(BrokerOrderRequest request) async {
    final BrokerSubmitResult r = await super.submit(request);
    if (r is BrokerAccepted) {
      final int done = request.side == OrderSide.sell ? request.quantity : 0;
      final Decimal money = request.limitPrice! * Decimal.fromInt(done);
      if (!late) cashKrw += money;
      (fills[_day.yyyyMmDd] ??= <DailyFillRow>[]).add(
        DailyFillRow(
          orderDate: _day,
          odno: r.odno,
          isCancelRow: false,
          symbol: request.symbol,
          side: request.side,
          orderQty: request.quantity,
          orderPrice: request.limitPrice,
          cumFilledQty: done,
          cumFilledAmount: money,
          remainingQty: request.quantity - done,
        ),
      );
    }
    return r;
  }
}

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late SqliteOrderLedger ledger;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_opening_cash_');
    clock = _Clock(_kst(_day, 7, 0));
    db = openLocalLedger(dir.path, RunMode.live, clock: () => clock.at);
    ledger = SqliteOrderLedger(
      db,
      mode: RunMode.live,
      clock: clock,
      kr: frozenExchangeCalendar(Market.kr),
    );
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// [day] [h]:[m] 의 대사 한 줄(진짜 대사가 적는 꼴 그대로).
  Future<void> recon(
    int h,
    int m,
    String cash, {
    TradeDate day = _day,
    String extra = '"trade_date":"x"',
  }) => ledger.recordReconciliation(
    ReconRecord(
      runAtUtc: _kst(day, h, m),
      tradeDate: day,
      action: ReconAction.matched,
      blocking: const <ReconDiff>[],
      discrepanciesJson: cash.isEmpty
          ? '{$extra}'
          : '{$extra,"cash_krw_orderable":{$cash}}',
    ),
  );

  Future<void> order(int h, int m, {TradeDate day = _day}) async {
    clock.at = _kst(day, h, m);
    final OrderIntentDraft d = OrderIntentDraft(
      executionDate: day,
      account: 'general',
      strategyId: P0sStrategyIds.sleeveC,
      symbol: '411060',
      side: OrderSide.sell,
      quantity: 15,
      orderType: OrderTypes.limit,
      limitPrice: Decimal.fromInt(107785),
      sizingPrice: Decimal.fromInt(107785),
      logicalDecisionId: 'C-REBAL-2027-02-26',
      decisionId: DecisionIds.forExecution('C-REBAL-2027-02-26', day),
      instrument: InstrumentKind.etf,
    );
    expect(
      await ledger.insertIntent(
        IntentRow.fromDraft(
          d,
          status: IntentStatus.reserved,
          configHash: 'cfg-test',
          execPolicy: ExecPolicy.execute,
          operatingMode: OperatingMode.autoTrade,
        ),
      ),
      isTrue,
    );
  }

  Map<String, String> read() => <String, String>{
    for (final MapEntry<String, Decimal> e in cashBeforeFirstOrder(
      db,
      _day,
    ).entries)
      e.key: '${e.value}',
  };

  test('아침 대사가 적은 계좌별 예수금', () async {
    await recon(7, 0, '"general":"22000","pension":"1310000.5"');
    expect(read(), <String, String>{
      'general': '22000',
      'pension': '1310000.5',
    });
  });

  test('🔴 첫 주문 뒤의 대사는 쓰지 않는다 — 판 돈이 섞였을 수 있다', () async {
    await recon(7, 0, '"general":"22000"');
    await order(9, 10);
    await recon(9, 11, '"general":"1638000"');
    expect(read(), <String, String>{'general': '22000'});
  });

  test('첫 주문 앞의 것이 여럿이면 마지막 값 · 못 읽은 계좌는 앞의 값', () async {
    await recon(7, 0, '"general":"1","pension":"2"');
    await recon(8, 30, '"general":"3","pension":null');
    expect(read(), <String, String>{'general': '3', 'pension': '2'});
  });

  test('🔴 어제 것은 쓰지 않는다 — 그 사이 돈이 오갔을 수 있다 · 어제 주문은 오늘의 «첫 주문»이 아니다', () async {
    const TradeDate before = TradeDate('2027-02-26');
    await order(9, 10, day: before);
    await recon(15, 45, '"general":"9"', day: before);
    expect(read(), isEmpty);
    await recon(7, 0, '"general":"22000"');
    expect(read(), <String, String>{'general': '22000'});
  });

  test(
    '🔴 🆕 R488(미결 726) — D+0 만 적힌 줄(앞 판이 적은 것)은 모른다 · D+0 으로 갈음하지 않는다',
    () async {
      const String old = '"cash_krw_observed":{"general":"22000"}';
      await recon(7, 0, '', extra: old);
      expect(read(), isEmpty);
      await recon(7, 1, '"general":null', extra: old);
      expect(read(), isEmpty);
      await recon(7, 2, '"general":"522000"', extra: old);
      expect(read(), <String, String>{'general': '522000'});
    },
  );

  test('못 읽은 대사 · 예수금 칸이 없는 줄 · 무결성 줄은 건너뛴다', () async {
    await recon(7, 0, '"general":null');
    await recon(7, 1, '');
    db.execute(
      "INSERT INTO reconciliation_log (recon_id, run_at, matched, action_taken) VALUES ('integrity-1', ?, 1, 'INTEGRITY_OK')",
      <Object?>[_kst(_day, 7, 2).toIso8601String()],
    );
    expect(read(), isEmpty);
  });

  group('🔴 🆕 R488(미결 726) — 실제 대사가 적은 아침 예수금은 매수에 쓸 예수금(D+2)과 같은 잣대다', () {
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);

    /// 07:00 대사 → 09:10 금 50주를 팔아 채권 [buy] 주를 산다(1주 1만 원 · 매도 앞 예수금 조회 한 번 실패) →
    /// (산 채권, 다음 거래일로 넘긴 채권).
    Future<(int, int)> day(_Seller b, {int buy = 100}) async {
      db.execute(
        'INSERT INTO strategy_state_current (strategy_id, state, since, capital_cap) VALUES (?, ?, ?, ?)',
        <Object?>[P0sStrategyIds.sleeveC, 'LIVE', '2026-10-01', 1.0],
      );
      db.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', 'GOLD', ?, 50, 1, '2027-02-01', 'x')",
        <Object?>[P0sStrategyIds.sleeveC],
      );
      b.holdings['GOLD'] = 50;
      final ReconReport morning = await runReconciliation(
        ledger: ledger,
        brokers: <String, OrderBroker>{'general': b},
        balances: <String, BrokerBalanceSource>{'general': b},
        accountByStrategy: const <String, String>{
          P0sStrategyIds.sleeveC: 'general',
        },
        tradeDate: _day,
        nowUtc: clock.nowUtc,
      );
      expect(morning.action, ReconAction.matched);

      clock.at = _kst(_day, 9, 10);
      b.cashFailures = 1;
      OrderIntentDraft draft(String symbol, OrderSide side, int quantity) =>
          draftOf(
            symbol: symbol,
            side: side,
            quantity: quantity,
            price: '10000',
            account: 'general',
            strategyId: P0sStrategyIds.sleeveC,
            logical: 'C-REBAL-2027-02-26',
            executionDate: _day,
          );
      await runOrderBatch(
        <OrderIntentDraft>[
          draft('GOLD', OrderSide.sell, 50),
          draft('BOND', OrderSide.buy, buy),
        ],
        brokers: <String, OrderBroker>{'general': b},
        ledger: ledger,
        limitStateFor: (OrderIntentDraft _) async => portfolioOk(),
        limitConfig: kLimitConfig,
        buyCostRate: 0,
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
        configHash: 'cfg-test',
        lease: FakeLeaseGate(),
        potGate: kPotGateOk,
        openingCash: cashBeforeFirstOrder(db, _day),
      );
      int sum(Iterable<int> xs) => xs.fold(0, (int a, int x) => a + x);
      final CarryPlan next = await carryOverOn(
        ledger,
        today: kr.nextSession(_day),
        kr: kr,
      );
      return (
        sum(<int>[
          for (final BrokerOrderRequest r in b.submitted)
            if (r.side == OrderSide.buy) r.quantity,
        ]),
        sum(<int>[
          for (final OrderTarget t in next.targets)
            if (t.side == OrderSide.buy) (t.sizing as ShareSizing).shares,
        ]),
      );
    }

    test('🔴 앞 이틀에 판 돈이 결제되기 앞(D+0 2만 · D+2 52만) — 못 산 48주를 넘긴다', () async {
      final _Seller b = _Seller(settled: 20000, orderable: 520000);
      expect(await day(b), (52, 48));
      expect(read(), <String, String>{'general': '520000'});
    });

    test('🔴 대사가 D+2 를 못 읽었으면 «모른다» — D+0 으로 갈음하지 않고 48주를 넘긴다', () async {
      final _Seller b = _Seller(settled: 20000, orderable: 520000)
        ..hidesOrderable = true;
      expect(await day(b), (52, 48));
      expect(read(), isEmpty);
    });

    test('앞 이틀에 사고판 것이 없으면 두 예수금이 같다 — 넘기는 몫도 같다', () async {
      expect(await day(_Seller(settled: 520000, orderable: 520000)), (52, 48));
    });

    test(
      '🔴 앞 이틀에 산 돈이 결제되기 앞(D+0 152만 · D+2 52만) — 들어온 돈을 «안 들어왔다»고 헛되이 넘기지 않는다',
      () async {
        expect(
          await day(
            _Seller(settled: 1520000, orderable: 520000, late: false),
            buy: 150,
          ),
          (102, 0),
        );
      },
    );
  });
}
