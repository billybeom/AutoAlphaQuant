// 주문번호가 있는 UNKNOWN 끝내기(04 §3-1 ③-8 · 01 §8 미결 518 · 설계 13 §8 R410).
//
// 🔴 잡으려는 것 = 두 번 사는 길. 닫는 조건 넷(두 번째 놓침 · 적힌 체결 0 · 반대 방향 0 · 보유 같음)을 하나씩 어기면 닫히지 않아야 한다.

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

const TradeDate _d1 = TradeDate('2026-11-02');
const TradeDate _d2 = TradeDate('2026-11-03');
const TradeDate _d3 = TradeDate('2026-11-04');
const String _symbol = '133690';
const (String, String) _held = (P0sStrategyIds.sleeveB, _symbol);

DateTime _kst(TradeDate d, int h, int m) =>
    DateTime.parse('${d.yyyyMmDd}T00:00:00Z')
        .add(Duration(hours: h - 9, minutes: m));

void main() {
  late FakeOrderLedger ledger;
  late FakeOrderBroker broker;

  setUp(() {
    ledger = ledgerOf()..clock = () => _kst(_d1, 9, 10);
    broker = FakeOrderBroker();
  });

  FakeIntentRecord rec([int i = 0]) => ledger.records.values.elementAt(i);

  DailyFillRow row({
    int cum = 0,
    int remaining = 0,
    int cancelled = 0,
    OrderSide side = OrderSide.buy,
  }) => DailyFillRow(
    orderDate: _d1,
    odno: '0000000001',
    isCancelRow: false,
    symbol: _symbol,
    side: side,
    orderQty: 5,
    orderPrice: Decimal.parse('174180'),
    cumFilledQty: cum,
    cumFilledAmount: Decimal.fromInt(174180 * cum),
    remainingQty: remaining,
    cancelConfirmedQty: cancelled,
  );

  /// 접수 뒤 마감 조회에 행이 없던 주문.
  Future<void> missing({OrderSide side = OrderSide.buy}) async {
    await executeIntent(
      draftOf(side: side),
      portfolioOk(),
      ctxOf(ledger, broker),
    );
    await runFillSync(
      ledger: ledger,
      brokers: <String, OrderBroker>{'pension': broker},
      tradeDate: _d1,
      nowUtc: _kst(_d1, 15, 45),
      dayEnd: true,
      costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
    );
    expect(rec().status, IntentStatus.unknown);
  }

  Future<MissingOrderReport> ask(
    DateTime now, {
    TradeDate today = _d2,
    Map<String, String> accounts = const <String, String>{
      P0sStrategyIds.sleeveB: 'pension',
      P0sStrategyIds.sleeveC: 'pension',
      P0sStrategyIds.pot: 'isa',
    },
  }) => resolveMissingOrders(
    ledger: ledger,
    brokers: <String, OrderBroker>{'pension': broker},
    balances: <String, BrokerBalanceSource>{'pension': broker},
    accountByStrategy: accounts,
    today: today,
    nowUtc: now,
    costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
  );

  /// 07:05 첫 놓침 → 09:10 두 번째.
  Future<MissingOrderReport> twice() async {
    final MissingOrderReport first = await ask(_kst(_d2, 7, 5));
    expect(first.waiting, hasLength(1));
    expect(rec().status, IntentStatus.unknown);
    return ask(_kst(_d2, 9, 10));
  }

  group('행이 나오면 그대로 적는다', () {
    test('🔴 실제로는 다 체결됐다 = FILLED · 체결 한 번 · 다시 물어도 그대로', () async {
      await missing();
      broker
        ..fills['2026-11-02'] = <DailyFillRow>[row(cum: 5)]
        ..holdings[_symbol] = 5;
      final MissingOrderReport r = await ask(_kst(_d2, 7, 5));
      expect(r.applied.single.status, IntentStatus.filled);
      expect((rec().status, ledger.positions[_held]), (IntentStatus.filled, 5));
      expect((await ask(_kst(_d2, 9, 10))).applied, isEmpty);
      expect(ledger.executions, hasLength(1));
    });

    test('못 산 것 = 실효 · 취소된 것 = 취소(마감과 같은 판정)', () async {
      await missing();
      broker.fills['2026-11-02'] = <DailyFillRow>[row(cum: 2, remaining: 3)];
      final MissingOrderReport r = await ask(_kst(_d2, 7, 5));
      expect(r.applied.single.status, IntentStatus.expired);
      expect(ledger.positions[_held], 2);
      expect((await ledger.expiredIntents(_d1)).single.expiredQty, 3);
    });

    test('취소 확인 = CANCELLED(이월 없음)', () async {
      await missing();
      broker.fills['2026-11-02'] = <DailyFillRow>[row(cancelled: 5)];
      await ask(_kst(_d2, 7, 5));
      expect(rec().status, IntentStatus.cancelled);
      expect(await ledger.expiredIntents(_d1), isEmpty);
    });
  });

  group('나가지 않은 것으로 닫는다', () {
    test(
      '🔴 두 번째 놓침 · 보유 같음 = REJECTED(UNKNOWN_NOT_FOUND) — 이월 0 · 낸 것으로 센다',
      () async {
        await missing();
        final MissingOrderReport r = await twice();
        expect(r.closed.single.intentId, rec().row.intentId);
        expect(rec().status, IntentStatus.rejected);
        expect(rec().errorMessage, startsWith(kUnknownNotFoundPrefix));
        // 이월(자동 재매수)이 없다 · 분할 계획은 이미 낸 몫으로 센다.
        expect(await ledger.expiredIntents(_d1), isEmpty);
        final SplitProgress p = await ledger.splitProgress(
          'B-SMA-2026-10-30',
          strategyId: P0sStrategyIds.sleeveB,
          symbol: _symbol,
          before: _d2,
        );
        expect((p.planned, p.filled), (5, 0));
        expect(await ledger.ordersToday(_d1), 1);
        // 같은 종목의 새 주문 길이 열린다.
        expect(
          await ledger.hasUnresolvedUnknown(
            'KR',
            _symbol,
            P0sStrategyIds.sleeveB,
          ),
          isFalse,
        );
        expect(broker.submitCount, 1);
      },
    );

    test('전부터 가진 종목 = 그 계좌 전략들의 장부 합과 견준다(다른 계좌 · 다른 종목은 빼고)', () async {
      await missing();
      ledger.positions[_held] = 3;
      ledger.positions[(P0sStrategyIds.sleeveC, _symbol)] = 4;
      ledger.positions[(P0sStrategyIds.pot, _symbol)] = 9;
      ledger.positions[(P0sStrategyIds.sleeveB, '411060')] = 2;
      broker.holdings.addAll(<String, int>{_symbol: 7, '411060': 2});
      expect((await twice()).closed, hasLength(1));
    });

    test('매도도 같다', () async {
      ledger.positions[_held] = 5;
      broker.holdings[_symbol] = 5;
      await missing(side: OrderSide.sell);
      expect((await twice()).closed, hasLength(1));
      expect(ledger.positions[_held], 5);
    });
  });

  group('🔴 닫지 않는다', () {
    test('집행일 당일 = 묻지도 않는다(주문이 아직 살아 있을 수 있다)', () async {
      await missing();
      final int reads = broker.fillReads;
      for (final int h in <int>[18, 20]) {
        final MissingOrderReport r = await ask(_kst(_d1, h, 0), today: _d1);
        expect(r.waiting, isEmpty);
      }
      expect(broker.fillReads, reads);
      expect(rec().status, IntentStatus.unknown);
    });

    test('첫 놓침 · 3분이 안 찬 두 번째 · 날이 바뀐 첫 번째', () async {
      await missing();
      final DateTime t0 = _kst(_d2, 9, 10);
      await ask(t0);
      final String marked = rec().errorMessage!;
      expect(marked, startsWith(kUnknownMissPrefix));
      expect(marked, contains('ORDER_MISSING'));
      final Duration almost = kUnknownMissGap - const Duration(seconds: 1);
      expect((await ask(t0.add(almost))).waiting, hasLength(1));
      expect(rec().errorMessage, marked);
      expect((await ask(_kst(_d3, 9, 10), today: _d3)).waiting, hasLength(1));
      expect(rec().status, IntentStatus.unknown);
      expect(
        (await ask(_kst(_d3, 9, 10).add(kUnknownMissGap), today: _d3)).closed,
        hasLength(1),
      );
    });

    test('증권사 보유가 장부보다 많다(실제로 산 것) = 며칠을 물어도 그대로 · 같은 종목 새 매수 0', () async {
      await missing();
      broker.holdings[_symbol] = 5;
      expect((await twice()).kept, hasLength(1));
      for (final (TradeDate d, int h) in <(TradeDate, int)>[
        (_d3, 7),
        (_d3, 9),
        (_d3, 15),
      ]) {
        await ask(_kst(d, h, 0), today: d);
      }
      expect(rec().status, IntentStatus.unknown);
      final ExecutionOutcome again = await executeIntent(
        draftOf(logical: 'B-SMA-2026-11-30', executionDate: _d3),
        portfolioOk(),
        ctxOf(ledger, broker),
      );
      expect(again.status, ExecutionStatus.rejected);
      expect(again.message, startsWith('UNKNOWN_UNRESOLVED'));
      expect(broker.submitCount, 1);
    });

    test('매도 — 증권사 보유가 장부보다 적다(실제로 판 것)', () async {
      ledger.positions[_held] = 5;
      await missing(side: OrderSide.sell);
      expect((await twice()).kept, hasLength(1));
      expect(rec().status, IntentStatus.unknown);
    });

    test('체결을 적은 적이 있는데 행이 사라졌다', () async {
      await executeIntent(draftOf(), portfolioOk(), ctxOf(ledger, broker));
      broker.fills['2026-11-02'] = <DailyFillRow>[row(cum: 2, remaining: 3)];
      for (final bool dayEnd in <bool>[false, true]) {
        if (dayEnd) broker.fills.clear();
        await runFillSync(
          ledger: ledger,
          brokers: <String, OrderBroker>{'pension': broker},
          tradeDate: _d1,
          nowUtc: _kst(_d1, 15, 45),
          dayEnd: dayEnd,
          costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
        );
      }
      broker.holdings[_symbol] = 2; // 장부(2)와 같다.
      expect((await twice()).kept, hasLength(1));
      expect(rec().status, IntentStatus.unknown);
    });

    for (final IntentStatus other in <IntentStatus>[
      IntentStatus.submitting,
      IntentStatus.submitted,
      IntentStatus.partial,
      IntentStatus.unknown,
    ]) {
      test(
        '같은 계좌 · 종목에 반대 방향의 결과 모를 주문(${other.code}) — 서로 지워 보유가 같아 보일 수 있다',
        () async {
          await missing();
          await executeIntent(
            draftOf(
              side: OrderSide.sell,
              strategyId: P0sStrategyIds.sleeveC,
              logical: 'C-REBAL-2026-10-30',
              executionDate: _d2,
            ),
            portfolioOk(),
            ctxOf(ledger, broker),
          );
          rec(1).status = other;
          expect((await twice()).kept, hasLength(1));
          expect(rec().status, IntentStatus.unknown);
          // 그쪽이 끝나면 닫힌다.
          rec(1).status = IntentStatus.expired;
          expect((await ask(_kst(_d2, 15, 45))).closed, hasLength(1));
        },
      );
    }

    test('잔고를 못 읽음 · 체결조회 실패 · 브로커 없음 = 다음에 다시', () async {
      await missing();
      broker.balanceError = StateError('잔고 응답 없음');
      final MissingOrderReport noBalance = await twice();
      expect(noBalance.unavailableAccounts, <String>{'pension'});
      broker
        ..balanceError = null
        ..fillsError = StateError('조회 실패');
      final MissingOrderReport noFills = await ask(_kst(_d2, 9, 20));
      expect(noFills.unavailableAccounts, <String>{'pension'});
      expect(rec().status, IntentStatus.unknown);
      broker.fillsError = null;
      expect((await ask(_kst(_d2, 9, 30))).closed, hasLength(1));
    });

    test('앞뒤가 안 맞는 응답 = 적지도 닫지도 않고 다른 주문은 계속 본다', () async {
      await missing();
      broker.fills['2026-11-02'] = <DailyFillRow>[row(cum: 6)];
      final MissingOrderReport r = await ask(_kst(_d2, 7, 5));
      expect(r.unreadable, hasLength(1));
      expect(<OpenIntent>[...r.kept, ...r.waiting], isEmpty);
      expect(rec().status, IntentStatus.unknown);
      expect(rec().errorMessage, startsWith('FILL_ROW_INVALID: '));
      expect(ledger.executions, isEmpty);
    });

    test('🔴 🆕 R479 읽을 수 없는 줄은 «조회에 없다»가 아니다 — 보유가 장부와 같아도 닫지 않는다 · 까닭은 바뀐 때만 새로 적는다', () async {
      await missing();
      broker.fills['2026-11-02'] = <DailyFillRow>[row(cum: 5), row(cum: 5)];
      for (final (int h, int m) in <(int, int)>[(7, 5), (9, 10), (15, 45)]) {
        final MissingOrderReport r = await ask(_kst(_d2, h, m));
        expect(r.unreadable, hasLength(1), reason: '$h:$m');
      }
      expect((await ask(_kst(_d3, 9, 10), today: _d3)).closed, isEmpty);
      expect(rec().status, IntentStatus.unknown);
      expect(
        ledger.calls.where((String c) => c == 'noteUnknownMiss'),
        hasLength(1),
      );
      expect(await ledger.expiredIntents(_d1), isEmpty);
    });

    test('🆕 R479 매도가 장부 보유를 넘는다 = 적지도 닫지도 않는다', () async {
      await missing(side: OrderSide.sell);
      broker.fills['2026-11-02'] = <DailyFillRow>[
        row(cum: 5, side: OrderSide.sell),
      ];
      final MissingOrderReport r = await ask(_kst(_d2, 7, 5));
      expect(r.unreadable, hasLength(1));
      expect(rec().status, IntentStatus.unknown);
      expect(rec().errorMessage, startsWith('FILL_NOT_APPLIED: '));
      expect(ledger.executions, isEmpty);
    });
  });

  test('대상이 없으면 조회 0 · 계좌 · 날짜마다 조회 한 번', () async {
    await ask(_kst(_d2, 7, 5));
    expect(broker.fillReads, 0);
    await missing();
    await executeIntent(
      draftOf(strategyId: P0sStrategyIds.sleeveC, logical: 'C-REBAL'),
      portfolioOk(),
      ctxOf(ledger, broker),
    );
    rec(1).status = IntentStatus.unknown;
    final int reads = broker.fillReads;
    expect((await ask(_kst(_d2, 7, 5))).waiting, hasLength(2));
    expect(broker.fillReads, reads + 1);
  });
}
