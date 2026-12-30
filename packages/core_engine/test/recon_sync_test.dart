// 대사 직전의 장중 동기화(01 §8 미결 501 · 582 ⓐ · 637 · 708 · 설계 13 §8 R408 · R433 · R479).

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

const TradeDate _today = TradeDate('2026-11-02');
final DateTime _reserved = DateTime.utc(2026, 11, 2, 0, 10); // 09:10 KST

DailyFillRow _row(String odno, {int cum = 5, String symbol = '133690'}) =>
    DailyFillRow(
      orderDate: _today,
      odno: odno,
      isCancelRow: false,
      symbol: symbol,
      side: OrderSide.buy,
      orderQty: 5,
      orderPrice: Decimal.parse('174180'),
      orderTime: '091001',
      cumFilledQty: cum,
      cumFilledAmount: Decimal.fromInt(174180 * cum),
      remainingQty: 0,
    );

void main() {
  late FakeOrderLedger ledger;
  late FakeOrderBroker broker;

  setUp(() {
    ledger = ledgerOf()..clock = () => _reserved;
    broker = FakeOrderBroker();
  });

  Future<void> sync({bool? interrupted}) => interrupted == null
      ? syncFillsForRecon(
          ledger: ledger,
          brokers: <String, OrderBroker>{'pension': broker},
          today: _today,
          nowUtc: () => _reserved.add(const Duration(minutes: 30)),
          costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
        )
      : syncFillsForRecon(
          ledger: ledger,
          brokers: <String, OrderBroker>{'pension': broker},
          today: _today,
          nowUtc: () => _reserved.add(const Duration(minutes: 30)),
          costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
          interrupted: interrupted,
        );

  FakeIntentRecord rec([int i = 0]) => ledger.records.values.elementAt(i);

  /// 증권사는 접수했는데 앱은 적지 못한 주문(SUBMITTING · 번호 없음).
  Future<void> cut() async {
    await executeIntent(draftOf(), portfolioOk(), ctxOf(ledger, broker));
    rec()
      ..status = IntentStatus.submitting
      ..brokerOrderNo = null;
  }

  test(
    '🔴 기본(배치 직후 · 07:00 대사)은 접수 도중인 주문을 건드리지 않는다 — 지금 보내는 중일 수 있다',
    () async {
      await cut();
      broker.fills[_today.yyyyMmDd] = <DailyFillRow>[_row('0000000001')];
      await sync();
      expect(rec().status, IntentStatus.submitting);
      expect(ledger.executions, isEmpty);
    },
  );

  test('재개(interrupted) = 끊긴 주문을 잇고 체결까지 적는다 · 두 번 불러도 한 번만', () async {
    await cut();
    broker.fills[_today.yyyyMmDd] = <DailyFillRow>[_row('0000000001')];
    await sync(interrupted: true);
    await sync(interrupted: true); // 재확인 앞에서 한 번 더 부른다.
    expect(rec().status, IntentStatus.filled);
    expect(rec().brokerOrderNo, '2026-11-02:0000000001');
    expect(ledger.executions, hasLength(1));
    expect(broker.submitCount, 1);
  });

  test('재개 — 맞는 줄이 없으면 결과 모름으로 남긴다(닫지 않는다)', () async {
    await cut();
    await sync(interrupted: true);
    await sync(interrupted: true);
    expect(rec().status, IntentStatus.unknown);
    expect(rec().errorMessage, contains(kSubmitInterruptedMessage));
  });

  test('🔴 읽을 수 없는 체결 줄 = 다른 주문을 다 적은 뒤에 던진다(대사가 실패로 센다)', () async {
    await executeIntent(draftOf(), portfolioOk(), ctxOf(ledger, broker));
    await executeIntent(
      draftOf(
        strategyId: P0sStrategyIds.sleeveC,
        logical: 'C-REBAL-2026-10-30',
        symbol: '0085P0',
      ),
      portfolioOk(),
      ctxOf(ledger, broker),
    );
    broker.fills[_today.yyyyMmDd] = <DailyFillRow>[
      _row('0000000001', cum: 6),
      _row('0000000002', symbol: '0085P0'),
    ];
    await expectLater(sync(), throwsStateError);
    expect(rec().status, IntentStatus.submitted);
    expect(rec(1).status, IntentStatus.filled);
  });
}
