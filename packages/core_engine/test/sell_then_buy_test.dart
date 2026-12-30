// 🆕 R435(01 §8 미결 578 · 13 §8 R431 OD2) — 한 계좌에 매도와 매수가 같이 있는 날: 매도 체결을 짧게 확인하고 · 매도가 덜 팔려 못 산 몫은
// 다음 거래일로 넘긴다(상한 3세션). 매도와 상관없이 돈이 모자란 몫은 전과 같다(SPEC v2.54 LF10 — 이월 · 알림 0).

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

const TradeDate _d1 = kExec; // 2026-11-02(월)
final TradeDate _d2 = _kr.nextSession(_d1);

/// 접수한 주문을 체결조회에 «미체결»로 올리는 가짜 증권사 — 예수금은 체결돼야 움직인다(실전 D+2 예수금 꼴 · R41 실측).
class _Market extends FakeOrderBroker {
  _Market({
    required String cash,
    TradeDate day = _d1,
    this.sellFills = 0,
    super.script,
  }) : super(cashKrw: Decimal.parse(cash), orderDate: day);

  /// 매도를 접수하자마자 체결되는 수량.
  final int sellFills;

  /// 체결조회를 부를 때마다(1 = 첫 주문 앞 확인) 먼저 부른다.
  void Function(int read)? onLook;

  /// 팔린 돈이 아직 예수금에 안 보인다.
  bool cashLags = false;

  @override
  Future<List<DailyFillRow>> dailyFills(TradeDate orderDate) {
    onLook?.call(fillReads + 1);
    return super.dailyFills(orderDate);
  }

  @override
  Future<BrokerSubmitResult> submit(BrokerOrderRequest request) async {
    final BrokerSubmitResult r = await super.submit(request);
    if (r is BrokerAccepted) {
      (fills[orderDate.yyyyMmDd] ??= <DailyFillRow>[]).add(
        _row(
          r.odno,
          request.symbol,
          request.side,
          request.quantity,
          0,
          request.limitPrice!,
        ),
      );
      if (request.side == OrderSide.sell && sellFills > 0) {
        fill(request.symbol, sellFills);
      }
    }
    return r;
  }

  DailyFillRow _row(
    String odno,
    String symbol,
    OrderSide side,
    int qty,
    int cum,
    Decimal price,
  ) => DailyFillRow(
    orderDate: orderDate,
    odno: odno,
    isCancelRow: false,
    symbol: symbol,
    side: side,
    orderQty: qty,
    orderPrice: price,
    cumFilledQty: cum,
    cumFilledAmount: price * Decimal.fromInt(cum),
    remainingQty: qty - cum,
  );

  /// [symbol] 의 주문을 누적 [cum] 주까지 체결시키고 돈을 옮긴다.
  void fill(String symbol, int cum) {
    final List<DailyFillRow> rows = fills[orderDate.yyyyMmDd]!;
    final int i = rows.indexWhere((DailyFillRow r) => r.symbol == symbol);
    final DailyFillRow r = rows[i];
    final Decimal money = r.orderPrice! * Decimal.fromInt(cum - r.cumFilledQty);
    rows[i] = _row(r.odno, symbol, r.side, r.orderQty, cum, r.orderPrice!);
    if (cashLags) return;
    cashKrw += r.side == OrderSide.sell ? money : -money;
  }

  /// 🆕 R448 — 아직 안 팔린 [symbol] 매도를 모두 취소한다(킬스위치 · 사람이 증권사 앱에서). 원주문의 남은 수량이 0 이 되고 취소는 제 번호의
  /// 새 줄로 온다(07 §6-3). [confirmed] = false → 취소 확인 칸이 0 으로 온다(장중에는 추측으로 채우지 않는다 · R442).
  void cancelSell(String symbol, {bool confirmed = true}) {
    final List<DailyFillRow> rows = fills[orderDate.yyyyMmDd]!;
    for (final (int i, DailyFillRow r) in rows.toList().indexed) {
      if (r.symbol != symbol || r.isCancelRow || r.remainingQty == 0) continue;
      rows
        ..[i] = DailyFillRow(
          orderDate: orderDate,
          odno: r.odno,
          isCancelRow: false,
          symbol: symbol,
          side: r.side,
          orderQty: r.orderQty,
          orderPrice: r.orderPrice,
          cumFilledQty: r.cumFilledQty,
          cumFilledAmount: r.cumFilledAmount,
          remainingQty: 0,
          cancelConfirmedQty: confirmed ? r.remainingQty : 0,
        )
        ..add(
          DailyFillRow(
            orderDate: orderDate,
            odno: '8${r.odno.substring(1)}',
            isCancelRow: true,
            originalOdno: r.odno,
            symbol: symbol,
            side: r.side,
            orderQty: r.remainingQty,
            cumFilledQty: 0,
            cumFilledAmount: Decimal.zero,
            remainingQty: 0,
          ),
        );
    }
  }

  /// 🆕 R448 — 사람이 증권사 앱에서 [symbol] 매도의 값을 고친다(정정) — 원주문은 남은 수량 0 이 되고 그 몫은 새 번호의 주문으로 산다.
  /// [quantity] = 새 줄의 주문 수량 칸(없으면 남은 몫).
  void amendSell(String symbol, {required String price, int? quantity}) {
    final List<DailyFillRow> rows = fills[orderDate.yyyyMmDd]!;
    final int i = rows.indexWhere((DailyFillRow r) => r.symbol == symbol);
    final DailyFillRow r = rows[i];
    DailyFillRow row(String odno, int qty, int left, {String? of}) =>
        DailyFillRow(
          orderDate: orderDate,
          odno: odno,
          isCancelRow: false,
          originalOdno: of,
          symbol: symbol,
          side: r.side,
          orderQty: qty,
          orderPrice: Decimal.parse(price),
          cumFilledQty: of == null ? r.cumFilledQty : 0,
          cumFilledAmount: of == null ? r.cumFilledAmount : Decimal.zero,
          remainingQty: left,
        );
    rows
      ..[i] = row(r.odno, r.orderQty, 0)
      ..add(
        row(
          '7000000001',
          quantity ?? r.remainingQty,
          r.remainingQty,
          of: r.odno,
        ),
      );
  }

  /// 사람이 증권사 앱에서 낸 매도(이 배치가 모르는 주문).
  void manualSell(String symbol, int quantity) =>
      (fills[orderDate.yyyyMmDd] ??= <DailyFillRow>[]).add(
        _row(
          '9000000001',
          symbol,
          OrderSide.sell,
          quantity,
          0,
          Decimal.parse('10000'),
        ),
      );

  /// 🆕 R478 — 앞으로 이만큼의 예수금 조회가 실패한다(1 = 매도 앞에서 읽는 것만).
  int cashFailures = 0;

  @override
  Future<Decimal> orderableCashKrw() async {
    if (cashFailures > 0) {
      cashFailures--;
      throw StateError('HTTP 500');
    }
    return super.orderableCashKrw();
  }

  /// 낸 매수 수량 합.
  int bought(String symbol) => submitted
      .where(
        (BrokerOrderRequest r) => r.side == OrderSide.buy && r.symbol == symbol,
      )
      .fold(0, (int s, BrokerOrderRequest r) => s + r.quantity);
}

class _Cancelled implements CancelledSellLedger {
  _Cancelled(this.rows);

  final List<CancelledSell> rows;
  final List<(TradeDate, TradeDate)> asked = <(TradeDate, TradeDate)>[];

  @override
  Future<List<CancelledSell>> cancelledSells({
    required TradeDate from,
    required TradeDate before,
  }) async {
    asked.add((from, before));
    return rows;
  }
}

OrderIntentDraft _sellGold({
  String symbol = 'GOLD',
  int quantity = 50,
  TradeDate day = _d1,
  String price = '10000',
}) => draftOf(
  symbol: symbol,
  side: OrderSide.sell,
  quantity: quantity,
  price: price,
  logical: 'C-REBAL-2026-10-30',
  strategyId: P0sStrategyIds.sleeveC,
  executionDate: day,
);

OrderIntentDraft _buyBond({
  int quantity = 50,
  TradeDate day = _d1,
  String logical = 'B-SMA-2026-10-30',
  String symbol = 'BOND',
  String price = '10000',
}) => draftOf(
  symbol: symbol,
  quantity: quantity,
  price: price,
  logical: logical,
  executionDate: day,
);

Future<BatchOutcome> _run(
  List<OrderIntentDraft> drafts,
  OrderBroker broker, {
  required FakeOrderLedger ledger,
  List<Duration>? sleeps,
  ExecPolicy execPolicy = ExecPolicy.execute,
  OperatingMode mode = OperatingMode.autoTrade,
  double costRate = 0,
  List<ExpiredIntent> carried = const <ExpiredIntent>[],
  Map<String, Decimal?> unsentSells = const <String, Decimal?>{},
  Map<String, Decimal?> cancelledSells = const <String, Decimal?>{},
  String? opening,
}) async => runOrderBatch(
  drafts,
  brokers: <String, OrderBroker>{'pension': broker},
  ledger: ledger,
  limitStateFor: (OrderIntentDraft d) async => portfolioOk(),
  limitConfig: kLimitConfig,
  buyCostRate: costRate,
  execPolicy: execPolicy,
  operatingMode: mode,
  configHash: 'cfg-test',
  lease: FakeLeaseGate(),
  potGate: kPotGateOk,
  advice: RecordingAdviceSink(),
  sellWait: sleeps == null
      ? const SellWait.none()
      : SellWait(sleep: (Duration d) async => sleeps.add(d)),
  carried: carried,
  unsentSells: unsentSells,
  cancelledSells: cancelledSells,
  // 🆕 R478 — 잡(`KrOrderJobs.runOpen`)이 넣는 것과 같다.
  ownOrders: <String>{
    if (drafts.isNotEmpty)
      for (final LedgerOrderFill f in await ledger.orderFills(
        drafts.first.executionDate,
      ))
        f.brokerOrderNo,
  },
  openingCash: <String, Decimal>{
    if (opening != null) 'pension': Decimal.parse(opening),
  },
);

/// 15:45 마감 확인 — 안 팔린 · 못 산 주문을 실효로 닫는다.
Future<void> _close(FakeOrderLedger ledger, _Market b) => runFillSync(
  ledger: ledger,
  brokers: <String, AccountBroker>{'pension': b},
  tradeDate: b.orderDate,
  nowUtc: DateTime.parse('${b.orderDate.yyyyMmDd}T06:45:00Z'),
  dayEnd: true,
  costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
);

/// [today] 에 이월되는 매수(종목 → 수량 합).
Future<Map<String, int>> _carriedBuys(
  FakeOrderLedger ledger,
  TradeDate today,
) async {
  final Map<String, int> out = <String, int>{};
  for (final OrderTarget t in (await carryOverOn(
    ledger,
    today: today,
    kr: _kr,
  )).targets) {
    if (t.side != OrderSide.buy) continue;
    out[t.symbol] = (out[t.symbol] ?? 0) + (t.sizing as ShareSizing).shares;
  }
  return out;
}

void main() {
  group('🔴 매도가 덜 팔려 못 산 몫은 다음 거래일로 넘어간다(미결 578)', () {
    test('매도 접수 뒤 한 주도 안 팔림 — 살 돈만큼만 사고 나머지 48주는 다음 날 대상', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('일부만 팔림 — 들어온 돈만큼 사고 나머지만 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '0', sellFills: 30);
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 30);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 20});
    });

    test('매도가 다 팔리면 다 사고 넘길 것이 없다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '0', sellFills: 50);
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 50);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('매도와 상관없이 모자란 돈은 넘기지 않는다(LF10 그대로)', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      await _run(<OrderIntentDraft>[_buyBond()], b, ledger: ledger);
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
      expect(ledger.records, hasLength(1));
    });

    test('매도 대금이 다 들어와도 모자랐을 몫은 넘기지 않는다 — 100주 가운데 2주 사고 50주만 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      final BatchOutcome o = await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 100)],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
      expect(o.shortfalls.single.missingQuantity, 98);
      expect(
        (o.deferred.single.draft.quantity, o.deferred.single.missingQuantity),
        (52, 50),
      );
    });

    test('살 것이 여럿이면 넘기는 몫의 값이 안 들어온 매도 대금을 넘지 않는다', () async {
      for (int sold = 0; sold <= 50; sold += 7) {
        final FakeOrderLedger ledger = ledgerOf();
        final _Market b = _Market(cash: '3000', sellFills: sold);
        await _run(
          <OrderIntentDraft>[
            _sellGold(),
            _buyBond(quantity: 31, symbol: 'X', price: '7000'),
            _buyBond(quantity: 23, symbol: 'Y', price: '13000'),
          ],
          b,
          ledger: ledger,
        );
        final Map<String, int> carried = await _carriedBuys(ledger, _d2);
        int won(int x, int y) => x * 7000 + y * 13000;
        final int now = won(b.bought('X'), b.bought('Y'));
        final int next = won(carried['X'] ?? 0, carried['Y'] ?? 0);
        expect(now, lessThanOrEqualTo(3000 + sold * 10000), reason: '$sold');
        expect(now + next, lessThanOrEqualTo(503000), reason: '$sold');
        // 그 이상은 한 주도 더 담을 수 없다(넘길 몫을 빠뜨리지 않았다).
        expect(503000 - now - next, lessThan(13000), reason: '$sold');
        expect(b.bought('X') + (carried['X'] ?? 0), lessThanOrEqualTo(31));
        expect(b.bought('Y') + (carried['Y'] ?? 0), lessThanOrEqualTo(23));
      }
    });

    test('증권사가 거절한 매도는 들어올 돈이 없다 = 넘기지 않는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(
        cash: '20000',
        script: <FakeSubmitStep>[const FakeReject('X', '거절')],
      );
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('나갔는지 모르는 매도 = 안 팔린 것으로 본다(덜 사고 넘긴다)', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(
        cash: '20000',
        script: <FakeSubmitStep>[const FakeUnknown()],
      );
      final BatchOutcome o = await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(o.alertCodes, <String>{AlertCodes.orderOutcomeUnknown});
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('사람이 증권사 앱에서 낸 안 팔린 매도도 같은 계좌의 들어올 돈이다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000')..manualSell('HAND', 10);
      await _run(<OrderIntentDraft>[_buyBond()], b, ledger: ledger);
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 10});
    });

    test('계절 분할 매수는 넘기지 않는다 — 다음 분할 날이 스스로 메운다', () async {
      for (final String logical in <String>[
        'SEAS-A-IN-2026-10-30',
        'B-SMA-2026-10-30+SEAS-A-IN-2026-10-30',
      ]) {
        final FakeOrderLedger ledger = ledgerOf();
        final _Market b = _Market(cash: '20000');
        await _run(
          <OrderIntentDraft>[_sellGold(), _buyBond(logical: logical)],
          b,
          ledger: ledger,
        );
        expect(b.bought('BOND'), 2);
        expect(ledger.records, hasLength(2));
      }
    });
  });

  group('🔴 취소된 매도에 묶여 못 산 몫도 말없이 빠지지 않는다(미결 610)', () {
    Future<(_Market, FakeOrderLedger, List<Duration>)> go(
      void Function(_Market b, FakeOrderLedger ledger, int read) onLook, {
      String cash = '20000',
      List<OrderIntentDraft>? drafts,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      final List<Duration> sleeps = <Duration>[];
      final _Market b = _Market(cash: cash);
      b.onLook = (int read) => onLook(b, ledger, read);
      await _run(
        drafts ?? <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
        sleeps: sleeps,
      );
      return (b, ledger, sleeps);
    }

    void kill(_Market b, FakeOrderLedger ledger) {
      ledger.killSwitch = true;
      b.cancelSell('GOLD');
    }

    test('매도를 기다리는 도중 킬스위치 — 한 주도 안 사고, 사려던 50주가 모두 남는다', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, FakeOrderLedger l, int read) {
        if (read == 3) kill(b, l);
      });
      expect(b.bought('BOND'), 0);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
      expect(sleeps, hasLength(1)); // 취소된 매도는 더 기다려도 팔리지 않는다.
    });

    test('일부만 팔린 뒤 취소 — 들어온 돈으로 샀을 몫과 못 산 몫이 함께 남는다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await go((
        _Market b,
        FakeOrderLedger l,
        int read,
      ) {
        if (read == 2) b.fill('GOLD', 20);
        if (read == 3) kill(b, l);
      });
      expect(b.bought('BOND'), 0);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('돈이 한 푼도 없던 계좌 — 거부된 주문조차 없던 몫도 원장에 남는다', () async {
      final (_Market _, FakeOrderLedger ledger, List<Duration> _) = await go((
        _Market b,
        FakeOrderLedger l,
        int read,
      ) {
        if (read == 3) kill(b, l);
      }, cash: '0');
      expect(ledger.records, hasLength(2)); // 매도 · 못 산 몫.
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('둘째 계좌를 기다릴 때 누르면 두 계좌의 못 산 몫이 다 남는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      OrderIntentDraft general(OrderSide side, String symbol) => draftOf(
        account: 'general',
        strategyId: P0sStrategyIds.sleeveC,
        symbol: symbol,
        side: side,
        quantity: 50,
        price: '10000',
        logical: 'C-REBAL-2026-10-30',
      );
      final _Market first = _Market(cash: '20000');
      final _Market second = _Market(cash: '30000');
      second.onLook = (int read) {
        if (read != 3) return;
        ledger.killSwitch = true;
        first.cancelSell('GOLD2');
        second.cancelSell('GOLD');
      };
      await runOrderBatch(
        <OrderIntentDraft>[
          general(OrderSide.sell, 'GOLD2'),
          _sellGold(),
          general(OrderSide.buy, 'BOND2'),
          _buyBond(),
        ],
        brokers: <String, OrderBroker>{'general': first, 'pension': second},
        ledger: ledger,
        limitStateFor: (OrderIntentDraft d) async => portfolioOk(),
        limitConfig: kLimitConfig,
        buyCostRate: 0,
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
        configHash: 'cfg-test',
        lease: FakeLeaseGate(),
        potGate: kPotGateOk,
        advice: RecordingAdviceSink(),
        sellWait: SellWait(sleep: (Duration _) async {}),
      );
      expect((first.bought('BOND2'), second.bought('BOND')), (2, 0));
      expect(await _carriedBuys(ledger, _d2), <String, int>{
        'BOND2': 48,
        'BOND': 50,
      });
    });

    test('사람이 증권사 앱에서 매도를 취소 — 있는 돈만큼 사고 나머지 48주가 남는다', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, FakeOrderLedger _, int read) {
        if (read == 4) b.cancelSell('GOLD');
      });
      expect((b.bought('BOND'), sleeps.length), (2, 2));
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('취소됐는지 확인하지 못해도(확인 칸 0) 예수금만큼만 사고 나머지를 남긴다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await go((
        _Market b,
        FakeOrderLedger _,
        int read,
      ) {
        if (read == 3) b.cancelSell('GOLD', confirmed: false);
      });
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('남기는 몫은 취소된 매도의 값까지다 — 매도와 상관없이 모자란 몫은 그대로(LF10)', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await go((
        _Market b,
        FakeOrderLedger _,
        int read,
      ) {
        if (read == 2) b.fill('GOLD', 20);
        if (read == 3) b.cancelSell('GOLD');
      }, drafts: <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 100)]);
      expect(b.bought('BOND'), 22);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 30});
    });

    test('매도만 내고 죽은 뒤 같은 날 다시 — 그사이 취소된 앞 회차의 매도도 센다', () async {
      for (final bool before in <bool>[true, false]) {
        final FakeOrderLedger ledger = ledgerOf();
        final _Market b = _Market(cash: '20000');
        await _run(<OrderIntentDraft>[_sellGold()], b, ledger: ledger);
        final int looks = b.fillReads;
        if (before) b.cancelSell('GOLD');
        b.onLook = (int read) {
          if (!before && read == looks + 3) b.cancelSell('GOLD');
        };
        await _run(
          <OrderIntentDraft>[_buyBond()],
          b,
          ledger: ledger,
          sleeps: <Duration>[],
        );
        expect(b.bought('BOND'), 2, reason: '$before');
        expect(await _carriedBuys(ledger, _d2), <String, int>{
          'BOND': 48,
        }, reason: '$before');
      }
    });

    test('값을 고친(정정) 매도는 취소가 아니다 — 새 주문의 몫을 두 번 세지 않는다', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, FakeOrderLedger _, int read) {
        if (read == 3) b.amendSell('GOLD', price: '9000');
      }, drafts: <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 200)]);
      expect(sleeps, hasLength(kSellWaitAttempts)); // 새 주문은 아직 팔릴 수 있다.
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 45});
    });
  });

  group('취소된 몫의 셈(미결 610)', () {
    test('들어왔을 돈은 수수료를 뺀 값이다 — 100만 원어치 취소 · 비용 1% 면 98주까지만 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '0');
      b.onLook = (int read) {
        if (read == 3) b.cancelSell('GOLD');
      };
      await _run(
        <OrderIntentDraft>[_sellGold(quantity: 100), _buyBond(quantity: 200)],
        b,
        ledger: ledger,
        sleeps: <Duration>[],
        costRate: 0.01,
      );
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 98});
    });

    test('정정 줄의 수량 칸이 남은 몫보다 크게 와도 다른 매도의 취소된 몫을 깎지 않는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '0')..manualSell('ETC', 30);
      b.onLook = (int read) {
        if (read == 2) b.fill('GOLD', 20);
        if (read == 3) b.cancelSell('ETC');
        if (read == 4) b.amendSell('GOLD', price: '10000', quantity: 50);
      };
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 200)],
        b,
        ledger: ledger,
        sleeps: <Duration>[],
      );
      // 산 것 20 · 남은 것 = 정정 주문이 팔 30 + 취소된 30.
      expect(b.bought('BOND'), 20);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 60});
    });
  });

  group('🔴 취소된 매도의 몫을 넘긴 뒤 며칠(미결 610)', () {
    /// 첫날 매도를 기다리는 도중 [stop] 하고, 그 뒤 날마다 [cash] 만큼의 돈으로 다시 낸다 → (날마다 낸 주문 수 · 산 수량 합 · 넷째 날 버린 것).
    Future<({List<int> orders, int bought, List<(String, int)> dropped})> days(
      void Function(_Market b, FakeOrderLedger ledger) stop, {
      required void Function(int day, FakeOrderLedger ledger) morning,
      required String cash,
      int runsPerDay = 1,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
      final List<int> orders = <int>[];
      int bought = 0;
      TradeDate day = _d1;
      for (int n = 1; n <= 4; n++) {
        final _Market b = _Market(cash: n == 1 ? '20000' : cash, day: day);
        if (n == 1) {
          b.onLook = (int read) {
            if (read == 3) stop(b, ledger);
          };
        } else {
          morning(n, ledger);
        }
        for (int run = 0; run < runsPerDay; run++) {
          await _run(
            <OrderIntentDraft>[
              if (n == 1) ...<OrderIntentDraft>[_sellGold(), _buyBond()] else
                for (final OrderTarget t in (await carryOverOn(
                  ledger,
                  today: day,
                  kr: _kr,
                )).targets)
                  t.side == OrderSide.sell
                      ? _sellGold(
                          quantity: (t.sizing as ShareSizing).shares,
                          day: day,
                        )
                      : _buyBond(
                          quantity: (t.sizing as ShareSizing).shares,
                          day: day,
                        ),
            ],
            b,
            ledger: ledger,
            sleeps: <Duration>[],
          );
        }
        orders.add(b.submitted.length);
        bought += b.bought('BOND');
        if (b.bought('BOND') > 0) b.fill('BOND', b.bought('BOND'));
        await _close(ledger, b);
        if (n < 4) day = _kr.nextSession(day);
      }
      return (
        orders: orders,
        bought: bought,
        dropped: <(String, int)>[
          for (int back = 3; back >= 1; back--)
            for (final ExpiredIntent e in planCarryOver(
              await ledger.expiredIntents(_kr.nthSessionBefore(day, back)),
              oldestFirst: _kr.nthSessionBefore(day, kCarrySessionLimit - 1),
            ).dropped)
              (e.symbol, e.expiredQty),
        ],
      );
    }

    void kill(_Market b, FakeOrderLedger ledger) {
      ledger.killSwitch = true;
      b.cancelSell('GOLD');
    }

    test('킬스위치가 눌린 채 — 나가는 주문 0 · 넷째 날에 50주가 «버림»으로 남는다(알림이 읽는 자리)', () async {
      final ({int bought, List<(String, int)> dropped, List<int> orders}) r =
          await days(kill, morning: (_, _) {}, cash: '900000');
      expect(r.orders, <int>[1, 0, 0, 0]); // 첫날의 1 = 매도.
      expect(r.bought, 0);
      expect(r.dropped, <(String, int)>[('BOND', 50)]);
    });

    test('셋째 날 다시 켜면 넘긴 50주만 산다 — 같은 날 두 번 돌아도 · 넷째 날에도 더 사지 않는다', () async {
      for (final int runs in <int>[1, 2]) {
        final ({int bought, List<(String, int)> dropped, List<int> orders}) r =
            await days(
              kill,
              morning: (int day, FakeOrderLedger ledger) {
                if (day == 3) ledger.killSwitch = false;
              },
              cash: '900000',
              runsPerDay: runs,
            );
        expect(r.orders, <int>[1, 0, 1, 0], reason: '$runs');
        expect(r.bought, 50, reason: '$runs');
        expect(r.dropped, isEmpty, reason: '$runs');
      }
    });

    test('사람이 취소했고 돈이 끝내 없으면 — 산 2주 + 버린 48주 = 사려던 50주', () async {
      final ({int bought, List<(String, int)> dropped, List<int> orders}) r =
          await days(
            (_Market b, _) => b.cancelSell('GOLD'),
            morning: (_, _) {},
            cash: '0',
          );
      expect(r.orders, <int>[2, 0, 0, 0]);
      expect(r.bought, 2);
      expect(r.dropped, <(String, int)>[('BOND', 48)]);
    });
  });

  group('🔴 다시 낸 날 돈이 일부만 있어도 나머지가 말없이 빠지지 않는다(미결 616)', () {
    /// 첫날 매도가 취소돼(사람이 증권사 앱에서) BOND 48주를 못 산 뒤, 둘째 날부터 [cash] 만큼의 돈 · [price] 값으로 다시 낸다.
    /// [filled] = 첫날 낸 2주가 체결됐나 · [morning] = 그날 주문 앞 · [until] = 며칠째까지 돌리나(그다음 날의 «버림»을 읽는다).
    Future<({List<int> bought, List<int> rows, List<(String, int)> dropped})>
    days({
      required List<String> cash,
      List<String> price = const <String>['10000', '10000', '10000'],
      bool filled = true,
      void Function(int day, FakeOrderLedger ledger)? morning,
      int runsPerDay = 1,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
      final _Market first = _Market(cash: '20000');
      first.onLook = (int read) {
        if (read == 3) first.cancelSell('GOLD');
      };
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        first,
        ledger: ledger,
        sleeps: <Duration>[],
      );
      if (filled) first.fill('BOND', 2);
      await _close(ledger, first);
      final List<int> bought = <int>[first.bought('BOND')];
      final List<int> rows = <int>[];
      TradeDate day = _d1;
      for (final (int i, String won) in cash.indexed) {
        day = _kr.nextSession(day);
        morning?.call(i + 2, ledger);
        final _Market b = _Market(cash: won, day: day);
        final int before = ledger.records.length;
        for (int run = 0; run < runsPerDay; run++) {
          final CarryPlan carry = await carryOverOn(
            ledger,
            today: day,
            kr: _kr,
          );
          await _run(
            <OrderIntentDraft>[
              if (carry.targets.isNotEmpty)
                _buyBond(
                  quantity: carry.targets.fold(
                    0,
                    (int s, OrderTarget t) =>
                        s + (t.sizing as ShareSizing).shares,
                  ),
                  day: day,
                  price: price[i],
                ),
            ],
            b,
            ledger: ledger,
            sleeps: <Duration>[],
            carried: carry.carried,
            cancelledSells: await cancelledSellsOf(ledger, carry, today: day),
          );
        }
        rows.add(ledger.records.length - before);
        bought.add(b.bought('BOND'));
        if (b.bought('BOND') > 0) b.fill('BOND', b.bought('BOND'));
        await _close(ledger, b);
      }
      day = _kr.nextSession(day);
      return (
        bought: bought,
        rows: rows,
        dropped: <(String, int)>[
          for (int back = cash.length + 1; back >= 1; back--)
            for (final ExpiredIntent e in planCarryOver(
              await ledger.expiredIntents(_kr.nthSessionBefore(day, back)),
              oldestFirst: _kr.nthSessionBefore(day, kCarrySessionLimit - 1),
            ).dropped)
              (e.symbol, e.expiredQty),
        ],
      );
    }

    test(
      '🔴 둘째 날 2주 값만 있으면 2주를 사고 46주는 또 넘어간다 — 셋째 날 돈이 있으면 그만큼만 산다',
      () async {
        final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
        r = await days(cash: <String>['20000', '900000']);
        expect(r.bought, <int>[2, 2, 46]);
        expect(r.dropped, isEmpty);
      },
    );

    test('🔴 셋째 날까지 못 채우면 산 것 + «버림»(알림이 읽는 자리) = 사려던 50주', () async {
      for (final (List<String> cash, List<int> bought, int left)
          in <(List<String>, List<int>, int)>[
            (<String>['20000', '0'], <int>[2, 2, 0], 46),
            (<String>['0', '20000'], <int>[2, 0, 2], 46),
            (<String>['20000', '30000'], <int>[2, 2, 3], 43),
            (<String>['470000', '0'], <int>[2, 47, 0], 1),
          ]) {
        final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
        r = await days(cash: cash);
        expect(r.bought, bought, reason: '$cash');
        expect(r.dropped, <(String, int)>[('BOND', left)], reason: '$cash');
      }
    });

    test('돈은 다 들어왔는데 값이 올라 모자란 몫은 넘기지도 말하지도 않는다(LF10 그대로)', () async {
      final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
      r = await days(
        cash: <String>['480000', '900000'],
        price: <String>['11000', '11000'],
      );
      expect(r.bought, <int>[2, 43, 0]);
      expect(r.rows, <int>[1, 0]);
      expect(r.dropped, isEmpty);
    });

    test('돈도 덜 들어오고 값도 올랐으면 — 덜 들어온 돈으로 샀을 만큼만 또 넘긴다', () async {
      // 48만 원 가운데 30만 원만 있다 → 27주(29만 7천)를 사고, 덜 들어온 18만 원 + 남은 3천 원 = 16주를 넘긴다.
      final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
      r = await days(
        cash: <String>['300000', '900000'],
        price: <String>['11000', '11000'],
      );
      expect(r.bought, <int>[2, 27, 16]);
      expect(r.dropped, isEmpty);
    });

    test('돈이 한 주 값도 안 되는 날은 새로 적지 않는다 — 앞날 적은 몫이 그대로 남아 다음 날 낸다', () async {
      final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
      r = await days(cash: <String>['9999', '900000']);
      expect(r.bought, <int>[2, 0, 48]);
      expect(r.rows, <int>[0, 1]);
    });

    test('첫날 낸 2주도 안 체결됐으면 그 2주까지 — 하나도 빠지지 않는다', () async {
      final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
      r = await days(cash: <String>['20000', '900000'], filled: false);
      expect(r.bought, <int>[2, 2, 48]);
      expect(r.dropped, isEmpty);
    });

    test('🔴 둘째 날 킬스위치가 눌려 있으면 주문 0 — 풀린 셋째 날 48주만(같은 날 두 번 돌아도)', () async {
      for (final int runs in <int>[1, 2]) {
        final ({List<int> bought, List<(String, int)> dropped, List<int> rows})
        r = await days(
          cash: <String>['20000', '900000'],
          morning: (int day, FakeOrderLedger ledger) =>
              ledger.killSwitch = day == 2,
          runsPerDay: runs,
        );
        expect(r.bought, <int>[2, 0, 48], reason: '$runs');
        expect(r.dropped, isEmpty, reason: '$runs');
      }
    });

    test('🔴 값이 그대로면 돈이 어떻게 들어오든 산 것 + 버린 것 = 50주(한 주도 더 사지 않는다)', () async {
      for (int second = 0; second <= 520000; second += 65000) {
        for (int third = 0; third <= 520000; third += 65000) {
          for (final int runs in <int>[1, 2]) {
            final ({
              List<int> bought,
              List<(String, int)> dropped,
              List<int> rows,
            })
            r = await days(
              cash: <String>['$second', '$third'],
              runsPerDay: runs,
            );
            final int sum = r.bought.fold(0, (int a, int b) => a + b);
            final int lost = r.dropped.fold(
              0,
              (int a, (String, int) d) => a + d.$2,
            );
            expect(sum + lost, 50, reason: '$second · $third · $runs');
          }
        }
      }
    });

    test('이월 계획의 «다시 내는 몫» = 오늘 대상과 같은 것 · 같은 차례(버린 것 · 계절 · 갈음된 것은 없다)', () {
      ExpiredIntent of(
        String id, {
        TradeDate? first,
        String logical = 'B-SMA-2026-10-30',
        bool superseded = false,
      }) => ExpiredIntent(
        intentId: id,
        logicalDecisionId: logical,
        strategyId: P0sStrategyIds.sleeveB,
        symbol: id,
        side: OrderSide.buy,
        expiredQty: 1,
        firstSession: first ?? _d2,
        superseded: superseded,
      );
      final CarryPlan plan = planCarryOver(<ExpiredIntent>[
        of('b'),
        of('old', first: _d1),
        of('season', logical: 'SEAS-A-IN-2026-10-30'),
        of('again', superseded: true),
        of('a'),
      ], oldestFirst: _d2);
      expect(plan.carried.map((ExpiredIntent e) => e.intentId), <String>[
        'b',
        'a',
      ]);
      expect(plan.targets.map((OrderTarget t) => t.symbol), <String>['b', 'a']);
    });

    test('실효된 주문만 다시 내는 날(넘긴 몫 없음)은 돈이 모자라도 적지 않는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market first = _Market(cash: '500000');
      await _run(<OrderIntentDraft>[_buyBond()], first, ledger: ledger);
      await _close(ledger, first);
      final CarryPlan carry = await carryOverOn(ledger, today: _d2, kr: _kr);
      expect(
        (carry.carried.single.unfunded, carry.carried.single.expiredQty),
        (false, 50),
      );
      final _Market b = _Market(cash: '20000', day: _d2);
      await _run(
        <OrderIntentDraft>[_buyBond(day: _d2)],
        b,
        ledger: ledger,
        carried: carry.carried,
        cancelledSells: await cancelledSellsOf(ledger, carry, today: _d2),
      );
      expect((b.bought('BOND'), ledger.records.length), (2, 2));
    });

    test('🔴 같은 매도 대금을 두 번 세지 않는다 — 어제 못 산 몫과 오늘 또 안 팔린 매도는 같은 돈이다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market first = _Market(cash: '0');
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        first,
        ledger: ledger,
      );
      await _close(ledger, first);
      final CarryPlan carry = await carryOverOn(ledger, today: _d2, kr: _kr);
      expect(
        carry.carried.map((ExpiredIntent e) => (e.symbol, e.expiredQty)),
        <(String, int)>[('GOLD', 50), ('BOND', 50)],
      );
      final _Market b = _Market(cash: '0', day: _d2);
      final BatchOutcome o = await _run(
        <OrderIntentDraft>[
          _sellGold(day: _d2),
          _buyBond(day: _d2),
          _buyBond(day: _d2, symbol: 'NEW', quantity: 100, logical: 'DEP-1'),
        ],
        b,
        ledger: ledger,
        carried: carry.carried,
        cancelledSells: await cancelledSellsOf(ledger, carry, today: _d2),
      );
      // 안 팔린 50만 원어치까지만 — 어제 몫을 또 더하면 100주가 된다.
      expect(
        o.deferred.fold(0, (int s, CashShortfall c) => s + c.missingQuantity),
        50,
      );
    });

    test(
      '🔴 매도가 다 팔렸으면 돈은 들어온 것이다 — 생각보다 싸게 팔려 모자란 한두 주는 넘기지도 말하지도 않는다',
      () async {
        // 첫날 안 팔려 넘긴 50주 → 매도가 [soldLater] = 그날 오후에 팔렸다 · 아니면 둘째 날 다시 내서 팔렸다. 들어온 돈은 48주 값뿐이다.
        for (final bool soldLater in <bool>[true, false]) {
          final FakeOrderLedger ledger = ledgerOf();
          ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
          final _Market first = _Market(cash: '0');
          await _run(
            <OrderIntentDraft>[_sellGold(), _buyBond()],
            first,
            ledger: ledger,
            sleeps: <Duration>[],
          );
          if (soldLater) first.fill('GOLD', 50);
          await _close(ledger, first);
          expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});

          final CarryPlan carry = await carryOverOn(
            ledger,
            today: _d2,
            kr: _kr,
          );
          final _Market b = _Market(
            cash: soldLater ? '485000' : '0',
            day: _d2,
            sellFills: soldLater ? 0 : 50,
          );
          final BatchOutcome o = await _run(
            <OrderIntentDraft>[
              if (!soldLater) _sellGold(day: _d2, price: '9700'),
              _buyBond(day: _d2),
            ],
            b,
            ledger: ledger,
            sleeps: <Duration>[],
            carried: carry.carried,
            cancelledSells: await cancelledSellsOf(ledger, carry, today: _d2),
          );
          expect(b.bought('BOND'), 48, reason: '$soldLater');
          expect(o.deferred, isEmpty, reason: '$soldLater');
          b.fill('BOND', 48);
          await _close(ledger, b);
          expect(
            await _carriedBuys(ledger, _kr.nextSession(_d2)),
            isEmpty,
            reason: '$soldLater',
          );
        }
      },
    );

    test(
      '🔴 취소된 매도의 돈과 오늘 덜 팔린 매도의 돈은 다른 돈이라 더한다 · 취소된 값까지만(그 사이 넣은 돈은 뺀다)',
      () async {
        // 첫날: GOLD 50주(50만 원)는 취소 · SILVER 30주(30만 원)는 실효 → BOND 80주를 넘긴다. 둘째 날 SILVER 가 또 안 팔린다.
        for (final (String cash, int now, int later) in <(String, int, int)>[
          ('0', 0, 80),
          ('300000', 30, 50),
          ('500000', 50, 30), // 취소된 몫을 사람이 채웠다 → SILVER 의 30주만.
        ]) {
          final FakeOrderLedger ledger = ledgerOf();
          ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
          ledger.positions[(P0sStrategyIds.sleeveC, 'SILVER')] = 30;
          final _Market first = _Market(cash: '0');
          first.onLook = (int read) {
            if (read == 3) first.cancelSell('GOLD');
          };
          await _run(
            <OrderIntentDraft>[
              _sellGold(),
              _sellGold(symbol: 'SILVER', quantity: 30),
              _buyBond(quantity: 80),
            ],
            first,
            ledger: ledger,
            sleeps: <Duration>[],
          );
          await _close(ledger, first);
          final CarryPlan carry = await carryOverOn(
            ledger,
            today: _d2,
            kr: _kr,
          );
          expect(
            carry.carried.map((ExpiredIntent e) => (e.symbol, e.expiredQty)),
            <(String, int)>[('SILVER', 30), ('BOND', 80)],
          );
          final _Market b = _Market(cash: cash, day: _d2);
          final BatchOutcome o = await _run(
            <OrderIntentDraft>[
              _sellGold(symbol: 'SILVER', quantity: 30, day: _d2),
              _buyBond(quantity: 80, day: _d2),
              // 이 매도들과 상관없는 새 매수 — 돈이 없으면 그냥 모자란 것이다(LF10).
              _buyBond(
                quantity: 100,
                day: _d2,
                symbol: 'NEW',
                logical: 'DEP-1',
              ),
            ],
            b,
            ledger: ledger,
            carried: carry.carried,
            cancelledSells: await cancelledSellsOf(ledger, carry, today: _d2),
          );
          expect(b.bought('BOND') + b.bought('NEW'), now, reason: cash);
          expect(
            o.deferred.fold(
              0,
              (int s, CashShortfall c) => s + c.missingQuantity,
            ),
            later,
            reason: cash,
          );
        }
      },
    );

    test(
      '영영 안 들어올 돈 = 못 산 몫의 첫날부터 어제까지 취소된 매도의 안 팔린 값(계좌마다 · 시장가가 끼면 모른다)',
      () async {
        ExpiredIntent left(TradeDate first, {bool unfunded = true}) =>
            ExpiredIntent(
              intentId: 'x',
              logicalDecisionId: 'B-SMA-2026-10-30',
              strategyId: P0sStrategyIds.sleeveB,
              symbol: 'BOND',
              side: OrderSide.buy,
              expiredQty: 1,
              firstSession: first,
              unfunded: unfunded,
            );
        final _Cancelled ledger = _Cancelled(<CancelledSell>[
          (account: 'pension', unsold: 3, limitPrice: Decimal.fromInt(10000)),
          (account: 'isa', unsold: 1, limitPrice: null),
          (account: 'pension', unsold: 2, limitPrice: Decimal.fromInt(500)),
          (account: 'isa', unsold: 1, limitPrice: Decimal.one),
        ]);
        Future<Map<String, Decimal?>> of(List<ExpiredIntent> carried) =>
            cancelledSellsOf(
              ledger,
              CarryPlan(
                targets: const <OrderTarget>[],
                dropped: const <ExpiredIntent>[],
                seasonal: const <ExpiredIntent>[],
                carried: carried,
              ),
              today: _kr.nextSession(_d2),
            );
        expect(
          await of(<ExpiredIntent>[left(_d2), left(_d1), left(_d2)]),
          <String, Decimal?>{'pension': Decimal.fromInt(31000), 'isa': null},
        );
        expect(ledger.asked, <(TradeDate, TradeDate)>[
          (_d1, _kr.nextSession(_d2)),
        ]);
        // 매도에 묶인 몫이 없으면(실효된 주문만) 묻지도 않는다.
        expect(await of(<ExpiredIntent>[left(_d1, unfunded: false)]), isEmpty);
        expect(ledger.asked, hasLength(1));
      },
    );

    test('취소된 매도의 값보다 많이는 넘기지 않는다', () async {
      Future<int> later(
        Map<String, Decimal?> cancelled, {
        String cash = '20000',
        double costRate = 0,
        bool unknown = false,
      }) async {
        final BatchOutcome o = await _run(
          <OrderIntentDraft>[_buyBond()],
          _Market(
            cash: cash,
            script: unknown ? <FakeSubmitStep>[const FakeUnknown()] : null,
          ),
          ledger: ledgerOf(),
          costRate: costRate,
          carried: <ExpiredIntent>[
            ExpiredIntent(
              intentId: 'x',
              logicalDecisionId: 'B-SMA-2026-10-30',
              strategyId: P0sStrategyIds.sleeveB,
              symbol: 'BOND',
              side: OrderSide.buy,
              expiredQty: 50,
              firstSession: _d1,
              unfunded: true,
              limitPrice: Decimal.fromInt(10000),
            ),
          ],
          cancelledSells: cancelled,
        );
        expect(o.unknowns, hasLength(unknown ? 1 : 0));
        return o.deferred.fold<int>(
          0,
          (int s, CashShortfall c) => s + c.missingQuantity,
        );
      }

      expect(await later(<String, Decimal?>{}), 0);
      expect(await later(<String, Decimal?>{'isa': null}), 0);
      expect(
        await later(<String, Decimal?>{'pension': Decimal.fromInt(100000)}),
        10,
      );
      expect(await later(<String, Decimal?>{'pension': null}), 48);
      // 낸 2주가 나갔는지 몰라도 나머지는 남는다.
      expect(
        await later(<String, Decimal?>{'pension': null}, unknown: true),
        48,
      );
      // 그 매도가 들여왔을 돈 = 비용(1%)을 뺀 99,990원 → 한 주 10,100원으로 9주(비용을 빼먹으면 10주).
      expect(
        await later(
          <String, Decimal?>{'pension': Decimal.fromInt(101000)},
          cash: '20200',
          costRate: 0.01,
        ),
        9,
      );
    });

    test('취소된 매수는 «취소된 매도»가 아니다(가짜 원장 = 실물과 같은 규칙)', () async {
      final FakeOrderLedger ledger = ledgerOf();
      ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 1)],
        _Market(cash: '20000'),
        ledger: ledger,
      );
      for (final FakeIntentRecord r in ledger.records.values) {
        r.status = IntentStatus.cancelled;
      }
      expect(
        await ledger.cancelledSells(from: _d1, before: _d2),
        <CancelledSell>[
          (account: 'pension', unsold: 50, limitPrice: Decimal.fromInt(10000)),
        ],
      );
      expect(await ledger.cancelledSells(from: _d2, before: _d2), isEmpty);
      expect(await ledger.cancelledSells(from: _d1, before: _d1), isEmpty);
    });

    test(
      '🔴 오늘 다시 내는 매수의 앞날 몫만 «덜 들어온 돈»이다 — 다른 종목 · 다른 전략 · 매도 · 값 모름은 아니다',
      () async {
        Future<int> carriedQty(
          List<ExpiredIntent> carried, {
          String cash = '20000',
          double costRate = 0,
        }) async {
          final FakeOrderLedger ledger = ledgerOf();
          final _Market b = _Market(cash: cash);
          await _run(
            <OrderIntentDraft>[_buyBond()],
            b,
            ledger: ledger,
            carried: carried,
            costRate: costRate,
            cancelledSells: <String, Decimal?>{'pension': null},
          );
          expect(b.bought('BOND'), 2);
          return (await _carriedBuys(ledger, _d2))['BOND'] ?? 0;
        }

        ExpiredIntent was({
          String symbol = 'BOND',
          String strategyId = P0sStrategyIds.sleeveB,
          OrderSide side = OrderSide.buy,
          int quantity = 10,
          bool unfunded = true,
          int? price = 10000,
        }) => ExpiredIntent(
          intentId: 'x',
          logicalDecisionId: 'B-SMA-2026-10-30',
          strategyId: strategyId,
          symbol: symbol,
          side: side,
          expiredQty: quantity,
          firstSession: _d1,
          unfunded: unfunded,
          limitPrice: price == null ? null : Decimal.fromInt(price),
        );

        // 10주 값 10만 원 가운데 2만 원이 들어왔다 = 8주.
        expect(await carriedQty(<ExpiredIntent>[was()]), 8);
        // 비용(1%)까지 센다 — 10주 10만 1천 − 2만 200 = 8주(비용을 빼먹으면 7주).
        expect(
          await carriedQty(
            <ExpiredIntent>[was()],
            cash: '20200',
            costRate: 0.01,
          ),
          8,
        );
        for (final ExpiredIntent e in <ExpiredIntent>[
          was(symbol: 'OTHER'),
          was(strategyId: P0sStrategyIds.sleeveC),
          was(side: OrderSide.sell),
          was(unfunded: false),
          was(price: null),
        ]) {
          expect(await carriedQty(<ExpiredIntent>[e]), 0, reason: '$e');
          expect(
            await carriedQty(<ExpiredIntent>[was(), e]),
            e.symbol == 'BOND' &&
                    e.strategyId == P0sStrategyIds.sleeveB &&
                    e.side == OrderSide.buy &&
                    e.limitPrice != null
                ? 10 // 실효된 10주도 이 돈으로 산다 → 매도에 묶인 10주 값까지 모자란다.
                : 8,
            reason: '$e',
          );
        }
      },
    );
  });

  group('🔴 팔 종목의 시세가 비어 못 낸 매도도 «안 들어온 매도 대금»이다(미결 583 ⓑ)', () {
    Future<(_Market, FakeOrderLedger)> go(
      Map<String, Decimal?> unsent, {
      String cash = '20000',
      int quantity = 50,
      String logical = 'B-SMA-2026-10-30',
      double costRate = 0,
      ExecPolicy execPolicy = ExecPolicy.execute,
      OperatingMode mode = OperatingMode.autoTrade,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: cash);
      await _run(
        <OrderIntentDraft>[_buyBond(quantity: quantity, logical: logical)],
        b,
        ledger: ledger,
        unsentSells: unsent,
        costRate: costRate,
        execPolicy: execPolicy,
        mode: mode,
      );
      return (b, ledger);
    }

    test('🔴 가진 돈으로 2주를 사고 나머지 48주는 다음 날로 넘어간다', () async {
      final (_Market b, FakeOrderLedger ledger) = await go(<String, Decimal?>{
        'pension': Decimal.fromInt(500000),
      });
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('넘기는 몫은 그 매도의 값(비용을 뺀)까지다 — 그 밖에 모자란 돈은 그대로(LF10)', () async {
      for (final (double rate, int later) in <(double, int)>[
        (0, 50),
        (0.01, 49),
      ]) {
        final (_, FakeOrderLedger ledger) = await go(
          <String, Decimal?>{'pension': Decimal.fromInt(505000)},
          cash: '20200',
          quantity: 200,
          costRate: rate,
        );
        expect(await _carriedBuys(ledger, _d2), <String, int>{
          'BOND': later,
        }, reason: '$rate');
      }
    });

    test('값을 모르는 매도(주수로 정한 것)면 못 산 몫을 모두 넘긴다', () async {
      final (_, FakeOrderLedger ledger) = await go(<String, Decimal?>{
        'pension': null,
      }, quantity: 200);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 198});
    });

    test(
      '🔴 다음 날 그 매도가 팔려 살 수 있는 만큼 샀으면 끝이다 — 주수 내림으로 모자란 몫은 다시 넘기지 않는다',
      () async {
        final (_Market first, FakeOrderLedger ledger) = await go(
          <String, Decimal?>{'pension': Decimal.fromInt(500000)},
        );
        ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
        first.fill('BOND', 2);
        await _close(ledger, first);
        final CarryPlan carry = await carryOverOn(ledger, today: _d2, kr: _kr);
        // 50만 원어치를 팔려 했지만 한 주가 107,075원이라 4주(428,300원)만 팔린다.
        final _Market b = _Market(cash: '0', day: _d2, sellFills: 4);
        final BatchOutcome o = await _run(
          <OrderIntentDraft>[
            _sellGold(quantity: 4, day: _d2, price: '107075'),
            _buyBond(quantity: 48, day: _d2),
          ],
          b,
          ledger: ledger,
          sleeps: <Duration>[],
          carried: carry.carried,
          cancelledSells: await cancelledSellsOf(ledger, carry, today: _d2),
        );
        expect((b.bought('BOND'), o.deferred.length), (42, 0));
      },
    );

    test(
      '🔴 막혀서 안 나간 날에는 적지 않는다 — 적으면 통째로 막힌 계획이 «일부 이월»로 보여 나머지를 다시 계산하지 못한다',
      () async {
        final FakeOrderLedger ledger = ledgerOf()..killSwitch = true;
        final _Market b = _Market(cash: '20000');
        final BatchOutcome o = await _run(
          <OrderIntentDraft>[_buyBond()],
          b,
          ledger: ledger,
          unsentSells: <String, Decimal?>{'pension': Decimal.fromInt(500000)},
        );
        expect((b.submitCount, o.deferred.length), (0, 0));
        expect(
          ledger.records.values.map((FakeIntentRecord r) => r.status),
          <IntentStatus>[IntentStatus.rejected],
        );
      },
    );

    test('한 주도 못 사는 날은 적지 않는다 — 그 달 계획이 날마다 다시 낸다(사흘로 줄지 않는다)', () async {
      for (final Decimal? unsent in <Decimal?>[Decimal.fromInt(500000), null]) {
        final (_Market b, FakeOrderLedger ledger) = await go(<String, Decimal?>{
          'pension': unsent,
        }, cash: '9999');
        expect((b.submitCount, ledger.records.length), (0, 0));
      }
    });

    test('다른 계좌의 매도 · 넉넉한 돈 · 계절 분할 · 연습 실행 · 안내 모드 = 전과 같다', () async {
      final Decimal won = Decimal.fromInt(500000);
      final (_, FakeOrderLedger other) = await go(<String, Decimal?>{
        'general': won,
      });
      expect(other.records, hasLength(1));
      final (_, FakeOrderLedger rich) = await go(<String, Decimal?>{
        'pension': null,
      }, cash: '500000');
      expect(rich.records, hasLength(1));
      final (_, FakeOrderLedger season) = await go(<String, Decimal?>{
        'pension': won,
      }, logical: 'SEAS-A-IN-2026-10-30');
      expect(season.records, hasLength(1));
      final (_, FakeOrderLedger dry) = await go(<String, Decimal?>{
        'pension': won,
      }, execPolicy: ExecPolicy.dryRun);
      expect(dry.records, hasLength(1));
      final (_, FakeOrderLedger advice) = await go(<String, Decimal?>{
        'pension': won,
      }, mode: OperatingMode.advisory);
      expect(advice.records, hasLength(1));
    });

    test('오늘 낸 매도가 덜 팔린 것과 시세가 비어 못 낸 매도는 다른 돈이다 = 더한다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 200)],
        _Market(cash: '20000'),
        ledger: ledger,
        unsentSells: <String, Decimal?>{'pension': Decimal.fromInt(300000)},
      );
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 80});
    });
  });

  group('초안기 — 시세가 비어 못 낸 매도의 값(미결 583 ⓑ)', () {
    final DraftConfig config = DraftConfig(
      limitOffsetPct: 0.005,
      buyCostRate: 0,
      accountByStrategy: const <String, String>{
        P0sStrategyIds.sleeveB: 'pension',
        P0sStrategyIds.sleeveC: 'general',
      },
    );
    OrderTarget target(
      OrderSide side,
      OrderSizing sizing, {
      String symbol = 'GOLD',
      String strategyId = P0sStrategyIds.sleeveC,
    }) => OrderTarget(
      logicalDecisionId: 'C-REBAL-2026-10-30',
      strategyId: strategyId,
      symbol: symbol,
      side: side,
      sizing: sizing,
    );
    OrderSizing krw(int won) => AmountSizing(Decimal.fromInt(won));
    Map<String, Decimal?> unsent(
      List<OrderTarget> targets, {
      Map<String, DraftQuote> quotes = const <String, DraftQuote>{},
      Map<(String, String), int> holdings = const <(String, String), int>{
        (P0sStrategyIds.sleeveC, 'GOLD'): 50,
        (P0sStrategyIds.sleeveC, 'ETC'): 5,
        (P0sStrategyIds.sleeveB, 'KR'): 7,
      },
    }) => draftOrders(
      targets,
      executionDate: _d1,
      quotes: quotes,
      holdings: holdings,
      config: config,
    ).unsentSells;

    DraftQuote quote({String lower = '7000'}) => DraftQuote(
      previousClose: Decimal.fromInt(10000),
      tickSize: Decimal.fromInt(5),
      upperLimit: Decimal.fromInt(13000),
      lowerLimit: Decimal.parse(lower),
    );

    test('계좌마다 더한다 · 값이 틀린 시세(하한 0)도 같다 · 매수는 세지 않는다', () {
      expect(
        unsent(
          <OrderTarget>[
            target(OrderSide.sell, krw(300000)),
            target(OrderSide.sell, krw(40000), symbol: 'ETC'),
            target(OrderSide.buy, krw(900000), symbol: 'BOND'),
            target(
              OrderSide.sell,
              krw(70000),
              symbol: 'KR',
              strategyId: P0sStrategyIds.sleeveB,
            ),
          ],
          quotes: <String, DraftQuote>{'ETC': quote(lower: '0')},
        ),
        <String, Decimal?>{
          'general': Decimal.fromInt(340000),
          'pension': Decimal.fromInt(70000),
        },
      );
    });

    test('같은 종목의 사고팔기는 지운 뒤의 값 · 순매수면 없다', () {
      expect(
        unsent(<OrderTarget>[
          target(OrderSide.sell, krw(300000)),
          target(OrderSide.buy, krw(100000)),
        ]),
        <String, Decimal?>{'general': Decimal.fromInt(200000)},
      );
      expect(
        unsent(<OrderTarget>[
          target(OrderSide.sell, krw(300000)),
          target(OrderSide.buy, krw(300000)),
        ]),
        isEmpty,
      );
      expect(
        unsent(<OrderTarget>[target(OrderSide.buy, const ShareSizing(5))]),
        isEmpty,
      );
    });

    test('주수 · 전량으로 정한 매도가 끼면 값을 모른다(null) — 다른 매도와 섞여도', () {
      for (final OrderSizing sizing in <OrderSizing>[
        const ShareSizing(5),
        const AllHeldSizing(),
      ]) {
        for (final bool first in <bool>[true, false]) {
          final List<OrderTarget> targets = <OrderTarget>[
            target(OrderSide.sell, sizing),
            target(OrderSide.sell, krw(40000), symbol: 'ETC'),
          ];
          expect(
            unsent(first ? targets : targets.reversed.toList()),
            <String, Decimal?>{'general': null},
          );
        }
      }
    });

    test('시세가 있거나 · 가진 것이 없는 매도 · 계좌를 모르는 매도 = 들어올 돈이 없다', () {
      final List<OrderTarget> sell = <OrderTarget>[
        target(OrderSide.sell, krw(300000)),
      ];
      expect(
        unsent(sell, quotes: <String, DraftQuote>{'GOLD': quote()}),
        isEmpty,
      );
      expect(unsent(sell, holdings: const <(String, String), int>{}), isEmpty);
      expect(
        unsent(
          sell,
          holdings: const <(String, String), int>{
            (P0sStrategyIds.sleeveC, 'GOLD'): 0,
          },
        ),
        isEmpty,
      );
      expect(
        unsent(<OrderTarget>[
          target(
            OrderSide.sell,
            krw(300000),
            strategyId: P0sStrategyIds.sleeveA,
          ),
        ]),
        isEmpty,
      );
    });
  });

  group('정상인 날은 한 글자도 달라지지 않는다(R448)', () {
    // 아래 글자는 R448 을 고치기 **전** 코드로 뽑았다(main `5ccba0df`).

    /// 원장에 남은 것 · 증권사에 물은 횟수 · 기다린 횟수를 글자로.
    String story(
      FakeOrderLedger ledger,
      Map<String, _Market> brokers,
      List<Duration> sleeps,
      BatchOutcome o,
    ) => <String>[
      for (final FakeIntentRecord r in ledger.records.values)
        '${r.row.account} ${r.row.side.name} ${r.row.symbol} ${r.row.quantity} '
            '${r.row.limitPrice} ${r.row.decisionId} ${r.status.code} ${r.errorMessage}',
      for (final MapEntry<String, _Market>(:String key, :_Market value)
          in brokers.entries)
        '$key 주문 ${value.submitted.length} · 체결 조회 ${value.fillReads} · 예수금 조회 ${value.cashReads}',
      '기다림 ${sleeps.length} · 모자람 ${o.shortfalls.length} · 미룸 ${o.deferred.length} · 못 냄 ${o.held.length}',
    ].join('\n');

    Future<String> day(
      List<OrderIntentDraft> drafts,
      Map<String, _Market> brokers,
    ) async {
      final FakeOrderLedger ledger = ledgerOf();
      final List<Duration> sleeps = <Duration>[];
      final BatchOutcome o = await runOrderBatch(
        drafts,
        brokers: brokers,
        ledger: ledger,
        limitStateFor: (OrderIntentDraft d) async => portfolioOk(),
        limitConfig: kLimitConfig,
        buyCostRate: 0,
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
        configHash: 'cfg-test',
        lease: FakeLeaseGate(),
        potGate: kPotGateOk,
        advice: RecordingAdviceSink(),
        sellWait: SellWait(sleep: (Duration d) async => sleeps.add(d)),
      );
      return story(ledger, brokers, sleeps, o);
    }

    test('전부 매수(첫 실제 주문 날의 꼴 — 계좌 셋 · 종목 넷 · 돈 넉넉)', () async {
      OrderIntentDraft buy(String account, String symbol, int quantity) =>
          draftOf(account: account, symbol: symbol, quantity: quantity);
      expect(
        await day(
          <OrderIntentDraft>[
            buy('isa', 'US', 20),
            buy('pension', 'BOND', 30),
            buy('pension', 'GOLD', 5),
            buy('general', 'KR', 9),
          ],
          <String, _Market>{
            'isa': _Market(cash: '9000000'),
            'pension': _Market(cash: '9000000'),
            'general': _Market(cash: '9000000'),
          },
        ),
        'general buy KR 9 174180 B-SMA-2026-10-30@2026-11-02 SUBMITTED null\n'
        'isa buy US 20 174180 B-SMA-2026-10-30@2026-11-02 SUBMITTED null\n'
        'pension buy BOND 30 174180 B-SMA-2026-10-30@2026-11-02 SUBMITTED null\n'
        'pension buy GOLD 5 174180 B-SMA-2026-10-30@2026-11-02 SUBMITTED null\n'
        'isa 주문 1 · 체결 조회 1 · 예수금 조회 1\n'
        'pension 주문 2 · 체결 조회 1 · 예수금 조회 1\n'
        'general 주문 1 · 체결 조회 1 · 예수금 조회 1\n'
        '기다림 0 · 모자람 0 · 미룸 0 · 못 냄 0',
      );
    });

    test('매도가 곧바로 다 팔린 날', () async {
      expect(
        await day(
          <OrderIntentDraft>[_sellGold(), _buyBond()],
          <String, _Market>{'pension': _Market(cash: '0', sellFills: 50)},
        ),
        'pension sell GOLD 50 10000 C-REBAL-2026-10-30@2026-11-02 SUBMITTED null\n'
        'pension buy BOND 50 10000 B-SMA-2026-10-30@2026-11-02 SUBMITTED null\n'
        'pension 주문 2 · 체결 조회 2 · 예수금 조회 2\n'
        '기다림 0 · 모자람 0 · 미룸 0 · 못 냄 0',
      );
    });

    test('매도가 끝내 안 팔린 날(취소는 없다)', () async {
      expect(
        await day(
          <OrderIntentDraft>[_sellGold(), _buyBond()],
          <String, _Market>{'pension': _Market(cash: '20000', sellFills: 10)},
        ),
        'pension sell GOLD 50 10000 C-REBAL-2026-10-30@2026-11-02 SUBMITTED null\n'
        'pension buy BOND 38 10000 B-SMA-2026-10-30@2026-11-02#SELL_UNFILLED SKIPPED '
        'SELL_UNFILLED: 50주 가운데 38주 — 같은 계좌의 매도가 다 팔리지 않아 다음 거래일로 넘긴다\n'
        'pension buy BOND 12 10000 B-SMA-2026-10-30@2026-11-02 SUBMITTED null\n'
        'pension 주문 2 · 체결 조회 8 · 예수금 조회 8\n'
        '기다림 6 · 모자람 1 · 미룸 1 · 못 냄 0',
      );
    });
  });

  group('🔴 매도 체결을 짧게 확인한 뒤 산다', () {
    Future<(_Market, FakeOrderLedger, List<Duration>)> go(
      void Function(_Market b, int read)? onLook, {
      String cash = '20000',
      void Function(_Market b)? setUp,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      final List<Duration> sleeps = <Duration>[];
      final _Market b = _Market(cash: cash);
      setUp?.call(b);
      b.onLook = onLook == null ? null : (int read) => onLook(b, read);
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
        sleeps: sleeps,
      );
      return (b, ledger, sleeps);
    }

    test('기다리는 사이 다 팔리면 바로 그치고 그날 다 산다', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, int read) {
        if (read == 4) b.fill('GOLD', 50);
      });
      expect(b.bought('BOND'), 50);
      expect(sleeps, <Duration>[kSellWaitInterval, kSellWaitInterval]);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('🔴 끝내 안 팔리면 상한까지만 기다린다(30초) · 산 것 + 넘긴 것 = 사려던 것', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, int read) {
        if (read == 5) b.fill('GOLD', 20);
      });
      expect(
        sleeps,
        List<Duration>.filled(kSellWaitAttempts, kSellWaitInterval),
      );
      expect(kSellWaitInterval * kSellWaitAttempts, kReconRecheckDelay);
      expect(b.bought('BOND'), 22);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 28});
    });

    test('🔴 체결을 못 읽으면 안 팔린 것으로 본다 — 예수금만큼만 사고 넘긴다', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, int read) {
        if (read > 1) b.fillsError = StateError('조회 실패');
      });
      expect(sleeps, hasLength(kSellWaitAttempts));
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('팔렸는데 돈이 늦게 보이면 기다렸다가 산다 · 끝내 안 보이면 넘긴다', () async {
      final (_Market late, FakeOrderLedger l1, List<Duration> s1) = await go((
        _Market b,
        int read,
      ) {
        if (read == 2) b.fill('GOLD', 50);
        if (read == 4) b.cashKrw += Decimal.parse('500000');
      }, setUp: (_Market b) => b.cashLags = true);
      expect((late.bought('BOND'), s1.length), (50, 2));
      expect(await _carriedBuys(l1, _d2), isEmpty);

      final (_Market never, FakeOrderLedger l2, List<Duration> s2) = await go((
        _Market b,
        int read,
      ) {
        if (read == 2) b.fill('GOLD', 50);
      }, setUp: (_Market b) => b.cashLags = true);
      expect((never.bought('BOND'), s2.length), (2, kSellWaitAttempts));
      expect(await _carriedBuys(l2, _d2), <String, int>{'BOND': 48});
    });

    test('안 팔렸는데 예수금이 다른 까닭으로 줄어도 들어올 돈으로 세지 않는다(넘기는 몫 = 안 팔린 만큼)', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '320000');
      b.onLook = (int read) {
        if (read == 2) b.cashKrw = Decimal.parse('20000');
      };
      await _run(
        <OrderIntentDraft>[_sellGold(quantity: 10), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 10});
    });

    test('🔴 수수료만큼 덜 들어온 것은 «아직 안 들어온 돈»이 아니다(기다리지도 넘기지도 않는다)', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go((_Market b, int read) {
        if (read != 2) return;
        b
          ..fill('GOLD', 50)
          ..cashKrw -= Decimal.fromInt(1000);
      }, cash: '0');
      expect((b.bought('BOND'), sleeps.length), (49, 0));
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test(
      '🔴 매도가 없는 날(02-01 첫 주문)은 전과 똑같다 — 예수금 한 번 · 체결조회 한 번 · 기다림 0',
      () async {
        final FakeOrderLedger ledger = ledgerOf();
        final List<Duration> sleeps = <Duration>[];
        final _Market b = _Market(cash: '20000');
        final BatchOutcome o = await _run(
          <OrderIntentDraft>[_buyBond()],
          b,
          ledger: ledger,
          sleeps: sleeps,
        );
        expect((b.cashReads, b.fillReads, sleeps.length), (1, 1, 0));
        expect((b.bought('BOND'), ledger.records.length), (2, 1));
        expect(o.deferred, isEmpty);
      },
    );

    test('연습 실행 · 안내 모드 = 기다리지 않고 넘기지도 않는다(나간 매도가 없다)', () async {
      for (final (ExecPolicy exec, OperatingMode mode)
          in <(ExecPolicy, OperatingMode)>[
            (ExecPolicy.dryRun, OperatingMode.autoTrade),
            (ExecPolicy.execute, OperatingMode.advisory),
          ]) {
        final FakeOrderLedger ledger = ledgerOf();
        final List<Duration> sleeps = <Duration>[];
        final _Market b = _Market(cash: '20000')..manualSell('HAND', 10);
        await _run(
          <OrderIntentDraft>[_sellGold(), _buyBond()],
          b,
          ledger: ledger,
          sleeps: sleeps,
          execPolicy: exec,
          mode: mode,
        );
        expect((b.submitCount, sleeps.length), (0, 0));
        expect(ledger.records, hasLength(2));
        expect(
          ledger.records.values.any(
            (FakeIntentRecord r) => isSellUnfilled(r.status, r.errorMessage),
          ),
          isFalse,
        );
      }
    });
  });

  group('🆕 R478(미결 619 ⓐ) — 매도 앞 예수금을 못 읽었으면 판 돈은 아직 안 들어온 것으로 본다', () {
    Future<(_Market, FakeOrderLedger, List<Duration>)> go(
      List<OrderIntentDraft> drafts, {
      String cash = '20000',
      int sold = 50,
      bool late = true,
      String? opening,
      void Function(_Market b, int read)? onLook,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      final List<Duration> sleeps = <Duration>[];
      final _Market b = _Market(cash: cash, sellFills: sold)
        ..cashLags = late
        ..cashFailures = 1;
      b.onLook = onLook == null ? null : (int read) => onLook(b, read);
      await _run(drafts, b, ledger: ledger, sleeps: sleeps, opening: opening);
      return (b, ledger, sleeps);
    }

    test('🔴 다 팔렸는데 돈이 끝내 안 보임 — 가진 돈만큼만 사고 나머지 48주를 넘긴다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> sleeps) =
          await go(<OrderIntentDraft>[_sellGold(), _buyBond()]);
      expect((b.bought('BOND'), sleeps.length), (2, kSellWaitAttempts));
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('🔴 돈이 이미 들어와 있으면 기다리지 않고 다 산다 · 넘기는 몫 0', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> sleeps) =
          await go(<OrderIntentDraft>[_sellGold(), _buyBond()], late: false);
      expect((b.bought('BOND'), sleeps.length), (50, 0));
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('🔴 돈은 들어왔고 값 차이로 한 주 모자란 날은 기다리지도 넘기지도 않는다(LF10 그대로)', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go(
        <OrderIntentDraft>[_sellGold(), _buyBond(price: '10050')],
        cash: '0',
        late: false,
      );
      expect((b.bought('BOND'), sleeps.length), (49, 0));
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test(
      '🔴 계획이 돈보다 큰 달 — 아침 예수금을 알면 돈이 들어온 날은 넘기지 않고, 안 들어온 날은 판 만큼만 넘긴다',
      () async {
        for (final (bool late, int bought, int waits, Map<String, int> next)
            in <(bool, int, int, Map<String, int>)>[
              (false, 52, 0, const <String, int>{}),
              (true, 2, kSellWaitAttempts, const <String, int>{'BOND': 50}),
            ]) {
          final (
            _Market b,
            FakeOrderLedger ledger,
            List<Duration> sleeps,
          ) = await go(
            <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 100)],
            late: late,
            opening: '20000',
          );
          expect((b.bought('BOND'), sleeps.length), (bought, waits));
          expect(await _carriedBuys(ledger, _d2), next, reason: '$late');
        }
      },
    );

    test('기다리는 사이 돈이 보이면 바로 그치고 다 산다 · 넘기는 몫 0', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await go(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        onLook: (_Market b, int read) {
          if (read == 4) b.cashKrw += Decimal.parse('500000');
        },
      );
      expect((b.bought('BOND'), sleeps.length), (50, 2));
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('넘기는 몫은 판 돈을 넘지 않는다 — 10주 팔고 50주를 사려던 날은 10주만 넘긴다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await go(
        <OrderIntentDraft>[_sellGold(quantity: 10), _buyBond()],
        sold: 10,
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 10});
    });

    test('살 것보다 많이 팔았으면 못 산 만큼만 넘긴다(산 것 + 넘긴 것 = 사려던 10주)', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await go(
        <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 10)],
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 8});
    });

    test('모의처럼 기다리지 않는 계좌 — 팔린 것이 없으면 전과 같다(안 팔린 매도만큼 넘긴다)', () async {
      for (final int failures in <int>[0, 1]) {
        final FakeOrderLedger ledger = ledgerOf();
        final _Market b = _Market(cash: '20000')..cashFailures = failures;
        await _run(
          <OrderIntentDraft>[_sellGold(quantity: 30), _buyBond()],
          b,
          ledger: ledger,
        );
        expect(b.bought('BOND'), 2, reason: '$failures');
        expect(await _carriedBuys(ledger, _d2), <String, int>{
          'BOND': 30,
        }, reason: '$failures');
      }
    });
  });

  group('🆕 R478(미결 619 ⓑ) — 앞 회차가 판 돈도 들어올 돈이다', () {
    // 앞 회차 = 매도만 내고 꺼졌다([sold] 주 팔림 · 돈은 [late] 면 아직) → 같은 날 [second] 를 다시 낸다.
    Future<(_Market, FakeOrderLedger, List<Duration>)> again(
      List<OrderIntentDraft> second, {
      List<OrderIntentDraft>? first,
      String cash = '20000',
      int sold = 50,
      bool late = true,
      String? opening,
      void Function(_Market b)? between,
      ExecPolicy execPolicy = ExecPolicy.execute,
      OperatingMode mode = OperatingMode.autoTrade,
    }) async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: cash, sellFills: sold)..cashLags = late;
      await _run(first ?? <OrderIntentDraft>[_sellGold()], b, ledger: ledger);
      between?.call(b);
      final List<Duration> sleeps = <Duration>[];
      await _run(
        second,
        b,
        ledger: ledger,
        sleeps: sleeps,
        execPolicy: execPolicy,
        mode: mode,
        opening: opening,
      );
      return (b, ledger, sleeps);
    }

    test(
      '🔴 계획이 돈보다 큰 달 — 아침 예수금을 알면 돈이 들어온 날은 넘기지 않고, 안 들어온 날은 판 만큼만 넘긴다',
      () async {
        for (final (bool late, int bought, Map<String, int> next)
            in <(bool, int, Map<String, int>)>[
              (false, 52, const <String, int>{}),
              (true, 2, const <String, int>{'BOND': 50}),
            ]) {
          final (
            _Market b,
            FakeOrderLedger ledger,
            List<Duration> sleeps,
          ) = await again(
            <OrderIntentDraft>[_buyBond(quantity: 100)],
            late: late,
            opening: '20000',
          );
          expect((b.bought('BOND'), sleeps.length), (bought, 0));
          expect(await _carriedBuys(ledger, _d2), next, reason: '$late');
        }
      },
    );

    test('앞 회차 돈은 들어왔고 이번 매도의 돈만 늦음 — 이번에 판 20주 값만 넘긴다(두 번 세지 않는다)', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000', sellFills: 20);
      await _run(
        <OrderIntentDraft>[_sellGold(quantity: 20)],
        b,
        ledger: ledger,
      );
      b.cashLags = true;
      await _run(
        <OrderIntentDraft>[
          _sellGold(quantity: 20, symbol: 'GOLD2'),
          _buyBond(quantity: 100),
        ],
        b,
        ledger: ledger,
        opening: '20000',
      );
      expect(b.bought('BOND'), 22);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 20});
    });

    test('앞 회차가 산 돈은 «덜 들어온 돈»이 아니다 — 30주 값을 쓴 뒤 20주를 마저 사고 넘기지 않는다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond(quantity: 100, symbol: 'BOND2')],
        first: <OrderIntentDraft>[_sellGold(), _buyBond(quantity: 30)],
        cash: '0',
        late: false,
        opening: '0',
        between: (_Market b) => b
          ..fill('BOND', 30)
          ..cashKrw = Decimal.parse('200000'),
      );
      expect((b.bought('BOND'), b.bought('BOND2')), (30, 20));
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('🔴 다 팔림 · 돈은 아직 — 가진 돈만큼만 사고 나머지 48주를 넘긴다 · 기다리지 않는다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> sleeps) =
          await again(<OrderIntentDraft>[_buyBond()]);
      expect((b.bought('BOND'), sleeps.length), (2, 0));
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('🔴 돈이 이미 들어와 있으면 다 사고 넘기지 않는다(같은 몫을 사고 또 넘기지 않는다)', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> sleeps) =
          await again(<OrderIntentDraft>[_buyBond()], late: false);
      expect((b.bought('BOND'), sleeps.length), (50, 0));
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('🔴 돈은 들어왔고 값 차이로 한 주 모자란 날은 넘기지 않는다(LF10 그대로)', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond(price: '10050')],
        cash: '0',
        late: false,
      );
      expect(b.bought('BOND'), 49);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('한 주도 못 사는 날 — 50주를 모두 넘기고, 같은 날 또 돌아도 그대로다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond()],
        cash: '0',
      );
      expect(b.bought('BOND'), 0);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
      await _run(<OrderIntentDraft>[_buyBond()], b, ledger: ledger);
      expect(b.bought('BOND'), 0);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('넘긴 몫은 다음 날 한 번만 산다 — 합 = 사려던 50주', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond()],
      );
      b
        ..cashLags = false
        ..fill('BOND', 2);
      ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
      await _close(ledger, b);
      final _Market next = _Market(cash: '500000', day: _d2);
      final Map<String, int> carried = await _carriedBuys(ledger, _d2);
      for (int i = 0; i < 2; i++) {
        await _run(
          <OrderIntentDraft>[_buyBond(quantity: carried['BOND']!, day: _d2)],
          next,
          ledger: ledger,
        );
      }
      expect(b.bought('BOND') + next.bought('BOND'), 50);
      expect(await _carriedBuys(ledger, _kr.nextSession(_d2)), isEmpty);
    });

    test('일부만 팔린 채 꺼짐 — 안 팔린 20주는 기다리고, 판 30주 값과 함께 넘긴다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> sleeps) =
          await again(<OrderIntentDraft>[_buyBond()], sold: 30);
      expect((b.bought('BOND'), sleeps.length), (2, kSellWaitAttempts));
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('매도 둘 가운데 하나만 내고 꺼짐 — 새로 낸 매도의 돈만 들어와도 앞 회차 몫을 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000', sellFills: 20)..cashLags = true;
      await _run(
        <OrderIntentDraft>[_sellGold(quantity: 20)],
        b,
        ledger: ledger,
      );
      b.cashLags = false;
      await _run(
        <OrderIntentDraft>[
          _sellGold(quantity: 20, symbol: 'GOLD2'),
          _buyBond(quantity: 42),
        ],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 22);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 20});
    });

    test('넘기는 몫은 판 돈을 넘지 않는다 — 10주 판 날은 10주만', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond()],
        first: <OrderIntentDraft>[_sellGold(quantity: 10)],
        sold: 10,
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 10});
    });

    test('체결조회가 막혀도 앞서 본 매도를 잊지 않는다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond()],
        between: (_Market b) {
          final int seen = b.fillReads;
          b.onLook = (int read) {
            if (read > seen + 1) b.fillsError = StateError('조회 실패');
          };
        },
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('사람이 손으로 판 돈은 세지 않는다(모자란 몫을 넘기지 않는다 — 전과 같다)', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000')
        ..cashLags = true
        ..manualSell('HAND', 10)
        ..fill('HAND', 10);
      await _run(<OrderIntentDraft>[_buyBond()], b, ledger: ledger);
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('앱의 매도와 같이 있어도 사람이 손으로 판 돈은 세지 않는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000', sellFills: 20)
        ..cashLags = true
        ..manualSell('HAND', 10)
        ..fill('HAND', 10)
        ..cashLags = false;
      await _run(
        <OrderIntentDraft>[_sellGold(quantity: 20), _buyBond(quantity: 100)],
        b,
        ledger: ledger,
        opening: '20000',
      );
      expect(b.bought('BOND'), 22);
      expect(await _carriedBuys(ledger, _d2), isEmpty);
    });

    test('정정된 매도 — 판 20주와 새 번호로 사는 30주를 한 번씩만 센다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond(quantity: 100)],
        sold: 20,
        between: (_Market b) => b.amendSell('GOLD', price: '10000'),
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('시장가 매도(단가 0) — 판 돈은 체결 금액으로 세고, 안 팔린 몫은 전과 같이 세지 않는다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond(quantity: 100)],
        sold: 20,
        between: (_Market b) {
          final List<DailyFillRow> rows = b.fills[_d1.yyyyMmDd]!;
          final DailyFillRow r = rows.single;
          rows[0] = DailyFillRow(
            orderDate: r.orderDate,
            odno: r.odno,
            isCancelRow: false,
            symbol: r.symbol,
            side: r.side,
            orderQty: r.orderQty,
            orderPrice: Decimal.zero,
            cumFilledQty: r.cumFilledQty,
            cumFilledAmount: r.cumFilledAmount,
            remainingQty: r.remainingQty,
          );
        },
      );
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 20});
    });

    test('취소된 매도 — 판 20주와 취소된 30주를 한 번씩만 센다 · 기다리지 않는다', () async {
      final (
        _Market b,
        FakeOrderLedger ledger,
        List<Duration> sleeps,
      ) = await again(
        <OrderIntentDraft>[_buyBond(quantity: 100)],
        sold: 20,
        between: (_Market b) => b.cancelSell('GOLD'),
      );
      expect((b.bought('BOND'), sleeps.length), (2, 0));
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('계절 분할 매수는 넘기지 않는다', () async {
      final (_Market b, FakeOrderLedger ledger, List<Duration> _) = await again(
        <OrderIntentDraft>[_buyBond(logical: 'SEAS-A-IN-2026-10-30')],
      );
      expect(b.bought('BOND'), 2);
      expect(ledger.records, hasLength(2));
    });

    test('연습 실행 · 안내 모드 = 넘기지 않는다', () async {
      for (final (ExecPolicy exec, OperatingMode mode)
          in <(ExecPolicy, OperatingMode)>[
            (ExecPolicy.dryRun, OperatingMode.autoTrade),
            (ExecPolicy.execute, OperatingMode.advisory),
          ]) {
        final (
          _Market b,
          FakeOrderLedger ledger,
          List<Duration> sleeps,
        ) = await again(
          <OrderIntentDraft>[_buyBond()],
          execPolicy: exec,
          mode: mode,
        );
        expect((b.bought('BOND'), sleeps.length), (0, 0));
        expect(
          ledger.records.values.any(
            (FakeIntentRecord r) => isSellUnfilled(r.status, r.errorMessage),
          ),
          isFalse,
        );
      }
    });
  });

  group('🔴 같은 것을 두 번 사지 않는다', () {
    test('매수를 내다 앱이 죽어도 몫이 남고 · 나갔는지 모르는 2주는 빼고 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      Map<String, int>? atDeath;
      b.onSubmit = (BrokerOrderRequest r) async {
        // 이 순간(접수 응답 전)에 죽었다면 다음 날 원장에 남아 있는 것.
        if (r.side == OrderSide.buy) atDeath = await _carriedBuys(ledger, _d2);
      };
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(atDeath, <String, int>{'BOND': 48});
    });

    test('넘길 몫을 적고 매수를 적기 전에 죽으면 사려던 50주가 모두 남는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      int inserts = 0;
      ledger.failOn = (String method) =>
          method == 'insertIntent' && ++inserts == 3 ? StateError('죽음') : null;
      final _Market b = _Market(cash: '20000');
      await expectLater(
        _run(<OrderIntentDraft>[_sellGold(), _buyBond()], b, ledger: ledger),
        throwsStateError,
      );
      expect(b.bought('BOND'), 0);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('같은 날 다시 돌아도 더 사지 않고 넘긴 몫도 그대로다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      final List<OrderIntentDraft> drafts = <OrderIntentDraft>[
        _sellGold(),
        _buyBond(),
      ];
      await _run(drafts, b, ledger: ledger);
      b.fill('GOLD', 50); // 그사이 다 팔렸다.
      await _run(drafts, b, ledger: ledger);
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('매도만 내고 죽은 뒤 같은 날 다시 — 앞 회차의 안 팔린 매도도 기다리고 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      await _run(<OrderIntentDraft>[_sellGold()], b, ledger: ledger);
      final List<Duration> sleeps = <Duration>[];
      await _run(
        <OrderIntentDraft>[_buyBond()],
        b,
        ledger: ledger,
        sleeps: sleeps,
      );
      expect(sleeps, hasLength(kSellWaitAttempts));
      expect(b.bought('BOND'), 2);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 48});
    });

    test('다음 날 잠깐 막히면(주문 권한) 셋째 날 다시 낸다 · 나갔으면(결과를 몰라도) 그쪽이 맡는다', () async {
      Future<(FakeOrderLedger, TradeDate)> dayTwo(
        IntentStatus status,
        String? message,
      ) async {
        final FakeOrderLedger ledger = ledgerOf();
        await _run(
          <OrderIntentDraft>[_sellGold(), _buyBond()],
          _Market(cash: '20000'),
          ledger: ledger,
        );
        await ledger.insertIntent(
          IntentRow.fromDraft(
            _buyBond(quantity: 48, day: _d2),
            status: IntentStatus.rejected,
            configHash: 'c',
            execPolicy: ExecPolicy.execute,
            operatingMode: OperatingMode.autoTrade,
            errorMessage: message,
          ),
        );
        ledger.records.values.last.status = status;
        return (ledger, _kr.nextSession(_d2));
      }

      final (FakeOrderLedger blocked, TradeDate d3) = await dayTwo(
        IntentStatus.rejected,
        'LEASE_INVALID',
      );
      expect(await _carriedBuys(blocked, d3), <String, int>{'BOND': 48});
      for (final IntentStatus s in <IntentStatus>[
        IntentStatus.unknown,
        IntentStatus.submitted,
        IntentStatus.filled,
      ]) {
        final (FakeOrderLedger sent, TradeDate _) = await dayTwo(s, null);
        expect(await _carriedBuys(sent, d3), isEmpty, reason: s.code);
      }
    });

    test('내려던 2주가 증권사에 닿기 전에 잠깐 막혔으면(주문 권한) 그 2주도 함께 넘긴다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      final _Market b = _Market(cash: '20000');
      b.onLook = (int read) {
        // 매도를 낸 뒤 매수 앞에서 막힌다.
        if (read == 2) ledger.killSwitch = true;
      };
      await _run(
        <OrderIntentDraft>[_sellGold(), _buyBond()],
        b,
        ledger: ledger,
      );
      expect(b.bought('BOND'), 0);
      expect(await _carriedBuys(ledger, _d2), <String, int>{'BOND': 50});
    });

    test('3세션 동안 산 것 + 버린 것 = 사려던 50주 · 넷째 날은 버림으로 남는다', () async {
      final FakeOrderLedger ledger = ledgerOf();
      ledger.positions[(P0sStrategyIds.sleeveC, 'GOLD')] = 50;
      final List<int> bought = <int>[];
      Decimal cash = Decimal.parse('20000');
      TradeDate day = _d1;
      List<OrderIntentDraft> drafts = <OrderIntentDraft>[
        _sellGold(),
        _buyBond(),
      ];
      for (final int sold in <int>[0, 10, 0]) {
        final _Market b = _Market(cash: '$cash', day: day, sellFills: sold);
        await _run(drafts, b, ledger: ledger);
        bought.add(b.bought('BOND'));
        if (b.bought('BOND') > 0) b.fill('BOND', b.bought('BOND'));
        await _close(ledger, b);
        cash = b.cashKrw;
        day = _kr.nextSession(day);
        final CarryPlan next = await carryOverOn(ledger, today: day, kr: _kr);
        drafts = <OrderIntentDraft>[
          for (final OrderTarget t in next.targets)
            t.side == OrderSide.sell
                ? _sellGold(
                    quantity: (t.sizing as ShareSizing).shares,
                    day: day,
                  )
                : _buyBond(
                    quantity: (t.sizing as ShareSizing).shares,
                    day: day,
                  ),
        ];
      }
      expect(bought, <int>[2, 10, 0]);
      expect(drafts, isEmpty); // 넷째 날 — 다시 내지 않는다.
      final CarryPlan last = planCarryOver(
        await ledger.expiredIntents(_kr.nthSessionBefore(day, 1)),
        oldestFirst: _kr.nthSessionBefore(day, kCarrySessionLimit - 1),
      );
      expect(<(String, int)>[
        for (final ExpiredIntent e in last.dropped) (e.symbol, e.expiredQty),
      ], unorderedEquals(<(String, int)>[('GOLD', 40), ('BOND', 38)]));
      expect(ledger.positions[(P0sStrategyIds.sleeveB, 'BOND')], 12);
    });
  });

  test('남은 몫 = 사려던 수량 − 그날 적힌 다른 주문 · 0 아래로 내려가지 않는다 · 꼴이 틀리면 StateError', () {
    final String message = sellUnfilledRow(
      _buyBond(),
      sending: 2,
      later: 48,
      configHash: 'c',
      execPolicy: ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
    ).errorMessage!;
    int left(List<(TradeDate, IntentStatus, String?, int)> same) =>
        sellUnfilledLeft(message, _d1, same);
    expect(
      left(<(TradeDate, IntentStatus, String?, int)>[
        (_d1, IntentStatus.skipped, message, 48), // 그 행 자신
        (_d2, IntentStatus.filled, null, 7), // 다른 날
        (_d1, IntentStatus.rejected, 'LEASE_INVALID', 2), // 나가지 않은 것이 확실
      ]),
      50,
    );
    for (final (IntentStatus s, String? m) in <(IntentStatus, String?)>[
      (IntentStatus.unknown, null),
      (IntentStatus.submitting, null),
      (IntentStatus.reserved, null),
      (IntentStatus.filled, null),
      (IntentStatus.rejected, 'SAF-402: 한도 위반'),
      (IntentStatus.unknown, 'LEASE_INVALID'),
    ]) {
      expect(
        left(<(TradeDate, IntentStatus, String?, int)>[(_d1, s, m, 2)]),
        48,
        reason: '${s.code} $m',
      );
    }
    expect(
      left(<(TradeDate, IntentStatus, String?, int)>[
        (_d1, IntentStatus.filled, null, 60),
      ]),
      0,
    );
    expect(
      () => sellUnfilledLeft(
        '$kSellUnfilledPrefix몇 주',
        _d1,
        const <(TradeDate, IntentStatus, String?, int)>[],
      ),
      throwsStateError,
    );
  });

  test('넘긴 몫의 행 — 논리 id · 집행일은 같고 멱등키만 다르다 · 수량 = 넘긴 몫', () {
    final IntentRow row = sellUnfilledRow(
      _buyBond(),
      sending: 2,
      later: 48,
      configHash: 'c',
      execPolicy: ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
    );
    expect(logicalIdOf(row.decisionId), 'B-SMA-2026-10-30');
    expect((row.tradeDate, row.quantity, row.side), (_d1, 48, OrderSide.buy));
    expect(row.status, IntentStatus.skipped);
    expect(row.idempotencyKey, isNot(_buyBond().idempotencyKey));
    expect(isTemporaryOrderBlock(row.errorMessage), isFalse);
  });
}
