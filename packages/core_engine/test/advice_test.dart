// 🆕 R493 — 투자 안내의 규칙(순수): 종류 · 유효기한 · 기록 판정의 차례 · 안내함 · 일지 글자 · «장부를 무엇과 맞춰 보나».

import 'dart:math' show Random;

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:test/test.dart';

const TradeDate _mon = TradeDate('2027-01-04');
const TradeDate _tue = TradeDate('2027-01-05');
const TradeDate _wed = TradeDate('2027-01-06');
const TradeDate _thu = TradeDate('2027-01-07');

/// 한국 시각.
DateTime _kst(int day, int h, [int m = 0]) =>
    DateTime.utc(2027, 1, day, h, m).subtract(const Duration(hours: 9));

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

StoredAdvice _a({
  String id = 'AD-1',
  OrderSide side = OrderSide.buy,
  int quantity = 10,
  int recorded = 0,
  AdviceStatus status = AdviceStatus.open,
  AdviceKind kind = AdviceKind.rebalance,
  TradeDate day = _mon,
  TradeDate until = _wed,
  TradeDate? from,
  double? ref = 10000,
  bool dependencyOpen = false,
  String? replacedBy,
  String? deferredOn,
  String? close,
  int credited = 0,
  String logical = 'C-REBAL-2026-12-30',
  bool limited = true,
}) => StoredAdvice(
  adviceId: id,
  batchId: 'AB-${day.yyyyMmDd}',
  intentId: 'I-$id',
  decisionId: '$logical@${day.yyyyMmDd}',
  issuedAtUtc: DateTime.parse('${day.yyyyMmDd}T00:10:00Z'),
  tradeDate: day,
  validUntil: until,
  recordableFrom: from ?? day,
  kind: kind,
  symbol: '0085P0',
  strategyId: P0sStrategyIds.sleeveC,
  sleeve: SleeveId.c,
  side: side,
  quantity: quantity,
  recorded: recorded,
  credited: credited,
  priceLow: 10000,
  priceHigh: 10050,
  priceRef: ref,
  limited: limited,
  isUrgent: kind == AdviceKind.exit,
  reason: '매달 한 번 하는 정기 리밸런싱입니다',
  reasonCode: 'MONTHLY_REGULAR',
  sizingLabel: '10주(약 100,000원)',
  accountAlias: 'general',
  configHash: 'cfg',
  status: status,
  dependencyOpen: dependencyOpen,
  replacedBy: replacedBy,
  deferredOn: deferredOn,
  closeReasonCode: close,
);

void main() {
  group('종류 · 유효기한', () {
    test('파는 규칙 = 그날 · 계절 진입 = 다음 거래일 · 그 밖 = 두 거래일 뒤(쉬는 날은 건너뛴다)', () {
      for (final (String id, OrderSide side, AdviceKind kind, String until)
          in <(String, OrderSide, AdviceKind, String)>[
            (
              'C-REBAL-2026-12-30',
              OrderSide.buy,
              AdviceKind.rebalance,
              '2027-01-06',
            ),
            (
              'B-SMA-2026-12-30',
              OrderSide.sell,
              AdviceKind.rebalance,
              '2027-01-06',
            ),
            ('DEP-1', OrderSide.buy, AdviceKind.deposit, '2027-01-06'),
            ('FUND-1', OrderSide.sell, AdviceKind.funding, '2027-01-06'),
            (
              'SEAS-A-IN-2026-11-04',
              OrderSide.buy,
              AdviceKind.entry,
              '2027-01-05',
            ),
            (
              'SEAS-A-OUT-2027-04-28',
              OrderSide.sell,
              AdviceKind.exit,
              '2027-01-04',
            ),
            (
              'RISK-P0S_A-S-2026-12-30',
              OrderSide.sell,
              AdviceKind.exit,
              '2027-01-04',
            ),
            (
              'C-REBAL-2026-12-30+DEP-1',
              OrderSide.buy,
              AdviceKind.deposit,
              '2027-01-06',
            ),
          ]) {
        final AdviceKind got = adviceKindOf(id, side);
        expect(got, kind, reason: id);
        expect(adviceValidUntilOf(got, _mon, _kr).yyyyMmDd, until, reason: id);
      }
      // 금요일에 난 정기 안내 = 다음 화요일까지.
      expect(
        adviceValidUntilOf(
          AdviceKind.rebalance,
          const TradeDate('2027-01-08'),
          _kr,
        ).yyyyMmDd,
        '2027-01-12',
      );
    });

    test('만료는 파생이다 — 저장값이 열려 있어도 기한 다음 날이면 만료', () {
      final StoredAdvice a = _a();
      expect(a.effectiveStatus(_wed), AdviceStatus.open);
      expect(a.effectiveStatus(_thu), AdviceStatus.expired);
      expect(
        _a(status: AdviceStatus.filled).effectiveStatus(_thu),
        AdviceStatus.filled,
      );
    });
  });

  group('기록 판정', () {
    AdviceOutcome judge({
      StoredAdvice? a,
      bool known = true,
      String q = '10',
      String price = '10,000',
      TradeDate? day = _mon,
      String commission = '',
      String tax = '',
      String? symbol = '0085P0',
      OrderSide? side,
      String? account = 'general',
      Set<String> retry = const <String>{},
      int held = 100,
      String cash = '1000000',
      List<AdviceFillFact> fills = const <AdviceFillFact>[],
      List<StoredAdvice> others = const <StoredAdvice>[],
      List<AdviceFillFact> otherFills = const <AdviceFillFact>[],
      AdvicePriceFacts? basis,
      DateTime? now,
    }) {
      final StoredAdvice advice = a ?? _a();
      return judgeAdviceFill(
        ManualFillInput(
          tradeDate: day,
          symbol: symbol,
          side: side ?? advice.side,
          quantityText: q,
          priceText: price,
          commissionText: commission,
          taxText: tax,
          accountAlias: account,
        ),
        retryCodes: retry,
        facts: AdviceRecordFacts(
          advice: known ? advice : null,
          held: held,
          cashText: cash,
          fills: fills,
          others: others,
          otherFills: otherFills,
          price: basis,
        ),
        rates: const FillCostRates(commissionRate: 0.001, sellTaxRate: 0.002),
        kr: _kr,
        nowUtc: now ?? _kst(4, 10),
      );
    }

    String code(AdviceOutcome o) =>
        o is AdviceRejected ? o.code : fail('거부가 아니다 — $o');
    AdviceFillAccepted ok(AdviceOutcome o) => o is AdviceFillAccepted
        ? o
        : fail('받지 않았다 — ${(o as AdviceRejected).stateLabel}');

    test('다 적음 = 기록 완료 · 일부 = 일부만 · 비운 비용은 요율로 채우고 추정이라 적는다', () {
      final AdviceFillAccepted full = ok(judge());
      expect((full.toStatus, full.late), (AdviceStatus.filled, false));
      expect((full.commission, full.tax), (100, 0));
      expect(full.estimated, <String>['commission', 'tax']);
      expect(ok(judge(q: '4')).toStatus, AdviceStatus.partial);
      expect(
        ok(
          judge(
            a: _a(recorded: 6, status: AdviceStatus.partial),
            q: '4',
          ),
        ).toStatus,
        AdviceStatus.filled,
      );
      final AdviceFillAccepted sell = ok(
        judge(
          a: _a(side: OrderSide.sell),
          commission: '15',
        ),
      );
      expect((sell.commission, sell.tax), (15, 200));
      expect(sell.estimated, <String>['tax']);
    });

    test('🔴 R506 앞 안내에 적은 매매 때문에 남은 몫의 돈이 모자라면 할 일을 함께 말한다', () {
      final AdviceRejected plain = judge(cash: '99000') as AdviceRejected;
      expect(plain.why, isNot(contains(AdviceRecordTexts.cashAfterCredit)));
      final AdviceRejected late =
          judge(a: _a(credited: 7), q: '3', cash: '29000') as AdviceRejected;
      expect(
        late.why,
        allOf(
          startsWith('가상 현금이 모자랍니다.'),
          endsWith(AdviceRecordTexts.cashAfterCredit),
        ),
      );
    });

    test('🔴 닫힌 안내 = 받지 않는다(건너뜀 · 회수 · 모르는 안내)', () {
      expect(code(judge(known: false)), AdviceRejectCodes.adviceNotOpen);
      for (final AdviceStatus s in <AdviceStatus>[
        AdviceStatus.skipped,
        AdviceStatus.revoked,
      ]) {
        expect(
          code(judge(a: _a(status: s))),
          AdviceRejectCodes.adviceNotOpen,
          reason: '$s',
        );
      }
    });

    test(
      '🔴 R506(미결 773 ⓑ) 새 안내로 바뀐 안내도 제 날짜의 매매를 받는다 · 상태는 그대로 · 늦은 기록이라고 적는다',
      () {
        for (final (StoredAdvice a, AdviceStatus to)
            in <(StoredAdvice, AdviceStatus)>[
              (
                _a(status: AdviceStatus.superseded, replacedBy: 'AD-2'),
                AdviceStatus.superseded,
              ),
              (_a(status: AdviceStatus.expired), AdviceStatus.expired),
              (_a(replacedBy: 'AD-2'), AdviceStatus.expired),
            ]) {
          final AdviceFillAccepted f = ok(judge(a: a, now: _kst(21, 10)));
          expect((f.toStatus, f.late), (to, true));
          expect(f.backdate, 13);
          // 제 창 밖은 여전히 받지 않는다.
          expect(
            code(
              judge(
                a: a,
                day: const TradeDate('2027-01-07'),
                now: _kst(21, 10),
              ),
            ),
            AdviceRejectCodes.fillDateOutsideAdviceWindow,
          );
        }
      },
    );

    test('🔴 R506 그날 매매를 받을 안내가 따로 있으면 어느 안내인지 말한다 · 없으면 까닭과 할 일을 말한다', () {
      String why(AdviceOutcome o) => (o as AdviceRejected).why;
      final StoredAdvice old = _a(
        id: 'AD-old',
        status: AdviceStatus.superseded,
      );
      final StoredAdvice now = _a(id: 'AD-now', day: _tue, until: _thu);
      // 어제 산 것을 오늘 안내에 적으려 했다.
      final AdviceOutcome o = judge(
        a: now,
        others: <StoredAdvice>[old],
        now: _kst(5, 10),
      );
      expect(code(o), AdviceRejectCodes.fillDateOutsideAdviceWindow);
      expect(why(o), contains('1월 4일(월)에 나온 안내'));
      expect(why(o), contains('지난 안내'));
      // 열려 있는 안내를 가리키면 «지난 안내»라고 하지 않는다.
      final AdviceOutcome up = judge(
        a: old,
        day: _thu,
        others: <StoredAdvice>[now],
        now: _kst(7, 10),
      );
      expect(why(up), contains('1월 5일(화)에 나온 안내'));
      expect(why(up), isNot(contains('지난 안내')));
      // 거기서도 받지 못하는 안내는 가리키지 않는다(건너뜀 · 다 적음 · 반대 방향).
      for (final StoredAdvice no in <StoredAdvice>[
        _a(id: 'AD-x', status: AdviceStatus.skipped),
        _a(id: 'AD-x', status: AdviceStatus.filled, recorded: 10),
        _a(id: 'AD-x', side: OrderSide.sell),
      ]) {
        expect(
          why(judge(a: now, others: <StoredAdvice>[no], now: _kst(5, 10))),
          AdviceRecordTexts.outsideWindow(_tue, _thu),
        );
      }
      // 기한이 지난 뒤에 한 매매 = 어느 안내에도 적을 수 없다.
      expect(
        why(judge(day: const TradeDate('2027-01-08'), now: _kst(21, 10))),
        allOf(
          contains('2027-01-04부터 2027-01-06까지'),
          contains(AdviceRecordTexts.afterDeadline),
        ),
      );
    });

    test('🔴 R506 앞 안내에 적은 매매가 채운 몫은 남은 수량에서 빠진다 · 그래도 더 샀으면 되묻고 받는다', () {
      final StoredAdvice some = _a(credited: 7);
      expect(some.remaining, 3);
      expect(ok(judge(a: some, q: '3')).toStatus, AdviceStatus.filled);
      expect(ok(judge(a: some, q: '2')).toStatus, AdviceStatus.partial);
      final AdviceRejected more = judge(a: some) as AdviceRejected;
      expect(more.why, AdviceRecordTexts.quantityDoubt(3, 10));
      // 다 채워져 닫힌 안내.
      final StoredAdvice done = _a(credited: 12, status: AdviceStatus.filled);
      expect(done.remaining, 0);
      final AdviceRejected r = judge(a: done, q: '5') as AdviceRejected;
      expect(r.retryCode, AdviceRetryCodes.duplicateAck);
      expect(r.why, AdviceRecordTexts.creditDoubt(5));
      final AdviceFillAccepted f = ok(
        judge(
          a: done,
          q: '5',
          retry: const <String>{AdviceRetryCodes.duplicateAck},
        ),
      );
      expect((f.toStatus, f.late), (AdviceStatus.filled, false));
      // 그 안내에 이미 다 적었으면 지금처럼 받지 않는다.
      expect(
        (judge(
          a: _a(recorded: 10, credited: 3, status: AdviceStatus.filled),
        ) as AdviceRejected).why,
        AdviceRecordTexts.complete,
      );
    });

    test('🔴 R506 그 매매를 뒤 안내에 이미 적었을 수 있으면 한 번 되묻는다', () {
      final StoredAdvice old = _a(
        status: AdviceStatus.superseded,
        replacedBy: 'AD-2',
      );
      StoredAdvice later({
        int recorded = 10,
        OrderSide side = OrderSide.buy,
        String logical = 'C-REBAL-2027-01-29',
        bool limited = true,
      }) => _a(
        id: 'AD-2',
        day: _tue,
        until: _thu,
        side: side,
        recorded: recorded,
        status: AdviceStatus.filled,
        logical: logical,
        limited: limited,
      );
      AdviceOutcome at(
        StoredAdvice l, {
        StoredAdvice? a,
        String q = '10',
        String cash = '1000000',
        Set<String> retry = const <String>{},
      }) => judge(
        a: a ?? old,
        q: q,
        cash: cash,
        others: <StoredAdvice>[l],
        retry: retry,
        now: _kst(5, 10),
      );
      final AdviceRejected r = at(later()) as AdviceRejected;
      expect(r.retryCode, AdviceRetryCodes.duplicateAck);
      expect(r.why, AdviceRecordTexts.laterRecorded(_tue, 10));
      ok(at(later(), retry: const <String>{AdviceRetryCodes.duplicateAck}));
      // 뒤 안내에 적은 것과 합쳐도 그 안내의 수량 안이다 = 겹친 것이 아니다.
      ok(at(later(recorded: 3), q: '7'));
      ok(at(later(recorded: 0)));
      ok(at(later(side: OrderSide.sell)));
      // 여러 날에 나눠 사는 계절 매매 — 가운데 날 안내는 앞날 몫을 세지 않는다(묻지 않는다) · 마지막 날은 센다.
      const String seas = 'SEAS-A-IN-2026-10-28';
      final StoredAdvice first = _a(
        status: AdviceStatus.superseded,
        replacedBy: 'AD-2',
        logical: seas,
      );
      ok(at(later(logical: seas), a: first));
      expect(
        (at(
          later(logical: seas, limited: false),
          a: first,
        ) as AdviceRejected).why,
        AdviceRecordTexts.laterRecorded(_tue, 10),
      );
      // 가운데 날 안내에 그날 몫보다 많이 적었다 = 이틀 치를 몰아 적었을 수 있다.
      expect(
        (at(
          later(logical: seas, recorded: 16),
          a: first,
        ) as AdviceRejected).why,
        AdviceRecordTexts.laterRecorded(_tue, 16),
      );
      // 그래서 돈이 모자란 것일 수도 있다 — 거절하면서도 말한다.
      final AdviceRejected poor = at(later(), cash: '1000') as AdviceRejected;
      expect(poor.retryCode, isNull);
      expect(poor.why, startsWith('가상 현금이 모자랍니다.'));
      expect(poor.why, endsWith(AdviceRecordTexts.laterRecorded(_tue, 10)));
    });

    test('🔴 R506 겹침 확인은 같은 자리의 다른 안내에 적은 것도 본다', () {
      final List<AdviceFillFact> there = <AdviceFillFact>[
        AdviceFillFact(
          tradeDate: _mon,
          quantity: 10,
          price: 10000,
          authoredAtUtc: _kst(4, 9, 30),
        ),
      ];
      final AdviceRejected r = judge(otherFills: there) as AdviceRejected;
      expect(r.code, AdviceRejectCodes.duplicateSuspected);
      expect(r.why, AdviceRecordTexts.duplicateElsewhere);
      ok(
        judge(
          otherFills: there,
          retry: const <String>{AdviceRetryCodes.duplicateAck},
        ),
      );
      ok(judge(otherFills: there, q: '9'));
    });

    test('종목 · 방향 · 계좌가 안내와 다르면 받지 않는다', () {
      expect(
        code(judge(symbol: '411060')),
        AdviceRejectCodes.adviceFillSymbolMismatch,
      );
      expect(
        code(judge(side: OrderSide.sell)),
        AdviceRejectCodes.adviceFillSymbolMismatch,
      );
      expect(code(judge(account: 'isa')), AdviceRejectCodes.inputInvalid);
    });

    test('날짜 — 빈칸 · 앞날 · 쉬는 날 · 09:00 앞 · 창 밖', () {
      expect(code(judge(day: null)), AdviceRejectCodes.inputInvalid);
      expect(code(judge(day: _tue)), AdviceRejectCodes.inputInvalid);
      expect(
        code(judge(day: const TradeDate('2027-01-03'))),
        AdviceRejectCodes.fillDateNotTradingDay,
      );
      expect(code(judge(now: _kst(4, 8, 59))), AdviceRejectCodes.inputInvalid);
      expect(
        code(judge(day: const TradeDate('2026-12-30'))),
        AdviceRejectCodes.fillDateOutsideAdviceWindow,
      );
      // 앞 안내의 첫날까지 이어지면 받는다.
      ok(
        judge(
          day: const TradeDate('2026-12-30'),
          a: _a(from: const TradeDate('2026-12-30')),
        ),
      );
    });

    test('🔴 기한 안에 산 것을 늦게 적으면 받는다(상태는 만료 그대로) · 기한 뒤에 산 것은 받지 않는다', () {
      final AdviceFillAccepted late = ok(judge(day: _wed, now: _kst(8, 10)));
      expect((late.late, late.toStatus), (true, AdviceStatus.expired));
      expect(late.backdate, 2);
      expect(
        code(judge(day: _thu, now: _kst(8, 10))),
        AdviceRejectCodes.fillDateOutsideAdviceWindow,
      );
    });

    test('수량 · 가격 · 비용 칸', () {
      for (final String q in <String>['', '0', '1.5', '-3', '10000', '열']) {
        expect(
          code(judge(q: q)),
          AdviceRejectCodes.inputInvalid,
          reason: '«$q»',
        );
      }
      for (final String p in <String>['', '0', '-1', '만원']) {
        expect(
          code(judge(price: p)),
          AdviceRejectCodes.inputInvalid,
          reason: '«$p»',
        );
      }
      expect(code(judge(commission: '100000')), AdviceRejectCodes.inputInvalid);
    });

    test('가격 — 그날 일봉 밖 10% 까지는 «장 밖 거래»로만 · 그 밖은 거부 · 당일은 앞 종가 ±30%', () {
      const AdvicePriceFacts bar = AdvicePriceFacts.bar(
        _mon,
        low: 9900,
        high: 10100,
      );
      ok(judge(basis: bar));
      final AdviceRejected near =
          judge(basis: bar, price: '10500') as AdviceRejected;
      expect(near.code, AdviceRejectCodes.priceOutOfRange);
      expect(near.retryCode, AdviceRetryCodes.offHourTrade);
      expect(
        ok(
          judge(
            basis: bar,
            price: '10500',
            retry: <String>{AdviceRetryCodes.offHourTrade},
          ),
        ).offHour,
        isTrue,
      );
      final AdviceRejected far = judge(
        basis: bar,
        price: '20000',
        retry: <String>{AdviceRetryCodes.offHourTrade},
      ) as AdviceRejected;
      expect(
        (far.code, far.retryCode),
        (AdviceRejectCodes.priceOutOfRange, null),
      );
      const AdvicePriceFacts before = AdvicePriceFacts.previousClose(
        TradeDate('2026-12-30'),
        10000,
      );
      // 🆕 R501 — 폭 안이라도 멀면 한 번 묻는다(아래 묶음).
      ok(
        judge(
          basis: before,
          price: '12900',
          q: '1',
          retry: <String>{AdviceRetryCodes.duplicateAck},
        ),
      );
      expect(
        code(judge(basis: before, price: '13100', q: '1')),
        AdviceRejectCodes.priceOutOfRange,
      );
    });

    test('🔴 겹침 의심 = 다시 제출해야 받는다 · 다 적은 안내에 같은 줄이 또 와도 겹침이 먼저 말한다', () {
      final List<AdviceFillFact> fills = <AdviceFillFact>[
        AdviceFillFact(
          tradeDate: _mon,
          quantity: 4,
          price: 10000,
          authoredAtUtc: _kst(4, 9, 50),
        ),
      ];
      final StoredAdvice part = _a(recorded: 4, status: AdviceStatus.partial);
      final AdviceRejected r =
          judge(a: part, q: '4', fills: fills) as AdviceRejected;
      expect(r.code, AdviceRejectCodes.duplicateSuspected);
      expect(r.retryCode, AdviceRetryCodes.duplicateAck);
      ok(
        judge(
          a: part,
          q: '4',
          fills: fills,
          retry: <String>{AdviceRetryCodes.duplicateAck},
        ),
      );
      final StoredAdvice full = _a(
        quantity: 4,
        recorded: 4,
        status: AdviceStatus.filled,
      );
      expect(
        code(judge(a: full, q: '4', fills: fills)),
        AdviceRejectCodes.duplicateSuspected,
      );
      expect(code(judge(a: full, q: '1')), AdviceRejectCodes.inputInvalid);
    });

    group('🔴 R501(미결 771) 안내와 많이 다르게 적은 기록은 한 번 되묻는다', () {
      const Set<String> yes = <String>{AdviceRetryCodes.duplicateAck};
      const AdvicePriceFacts before = AdvicePriceFacts.previousClose(
        TradeDate('2026-12-30'),
        10000,
      );
      AdviceRejected asks(AdviceOutcome o) {
        final AdviceRejected r = o is AdviceRejected ? o : fail('묻지 않고 받았다');
        expect(r.code, AdviceRejectCodes.inputInvalid);
        expect(r.retryCode, AdviceRetryCodes.duplicateAck);
        expect(r.retryLabel, isNotEmpty);
        return r;
      }

      test('수량 — 안내에 남은 것보다 많으면 두 수를 같이 말하고 묻는다 · 맞다고 하면 받는다', () {
        final AdviceRejected r = asks(judge(q: '100', cash: '9000000'));
        expect(r.why, allOf(contains('10주'), contains('100주')));
        final AdviceFillAccepted done = ok(
          judge(q: '100', cash: '9000000', retry: yes),
        );
        expect((done.quantity, done.toStatus), (100, AdviceStatus.filled));
        // 남은 수량이 잣대다 — 6주 적은 안내에 5주.
        final StoredAdvice part = _a(recorded: 6, status: AdviceStatus.partial);
        expect(
          asks(judge(a: part, q: '5')).why,
          allOf(contains('4주'), contains('5주')),
        );
        ok(judge(a: part, q: '4'));
        // 파는 쪽도 같다.
        asks(
          judge(
            a: _a(side: OrderSide.sell),
            q: '11',
          ),
        );
      });

      test('값 — 그날 값을 아직 모를 때 직전 종가에서 5% 넘게 멀면 묻는다 · 그날 일봉이 있으면 그 폭이 잣대다', () {
        for (final String far in <String>['10501', '9499', '12700']) {
          final AdviceRejected r = asks(
            judge(basis: before, price: far, q: '1'),
          );
          expect(r.why, contains('10,000원'), reason: far);
          ok(judge(basis: before, price: far, q: '1', retry: yes));
        }
        for (final String close in <String>['10500', '9500', '10000']) {
          ok(judge(basis: before, price: close, q: '1'));
        }
        // 근거가 없으면 안내의 기준값.
        asks(judge(price: '12700', q: '1'));
        // 원 아래까지 적어도 묻는다(글자를 못 만들어 던지지 않는다).
        expect(
          asks(judge(basis: before, price: '12700.5', q: '1')).why,
          contains('12700.5원'),
        );
        ok(
          judge(
            basis: const AdvicePriceFacts.bar(_mon, low: 9000, high: 13000),
            price: '12700',
            q: '1',
          ),
        );
      });

      test('비용 — 거래 금액의 1% 를 넘으면 묻는다 · 파는 세금은 이익에 붙어 클 수 있어 묻지 않는다', () {
        final AdviceRejected r = asks(judge(commission: '45000'));
        expect(r.why, contains('45,000원'));
        expect(ok(judge(commission: '45000', retry: yes)).commission, 45000);
        ok(judge(commission: '1000'));
        asks(judge(commission: '1001'));
        asks(judge(tax: '1001'));
        ok(
          judge(
            a: _a(side: OrderSide.sell),
            tax: '5000',
          ),
        );
        asks(
          judge(
            a: _a(side: OrderSide.sell),
            commission: '5000',
          ),
        );
      });

      test('여럿이 다르면 한 번에 묻는다 — 한 번 «맞다»고 하면 끝난다', () {
        final AdviceOutcome o = judge(
          basis: before,
          q: '20',
          price: '12700',
          commission: '45000',
        );
        expect(
          asks(o).why,
          allOf(contains('20주'), contains('12,700원'), contains('45,000원')),
        );
        ok(
          judge(
            basis: before,
            q: '20',
            price: '12700',
            commission: '45000',
            retry: yes,
          ),
        );
      });

      test('같은 기록이 또 온 것 같을 때도 다른 의심을 같이 말한다(확인 하나가 말하지 않은 것까지 넘기지 않게)', () {
        final StoredAdvice part = _a(recorded: 6, status: AdviceStatus.partial);
        final AdviceRejected r = judge(
          a: part,
          q: '6',
          fills: <AdviceFillFact>[
            AdviceFillFact(
              tradeDate: _mon,
              quantity: 6,
              price: 10000,
              authoredAtUtc: _kst(4, 9, 50),
            ),
          ],
        ) as AdviceRejected;
        expect(r.code, AdviceRejectCodes.duplicateSuspected);
        expect(r.why, allOf(contains('24시간'), contains('4주'), contains('6주')));
      });

      test('🔴 받을 수 없는 것은 묻지 않고 거부한다 · «맞다»고 해도 받지 않는다', () {
        for (final AdviceOutcome o in <AdviceOutcome>[
          for (final Set<String> retry in <Set<String>>[
            <String>{},
            yes,
          ]) ...<AdviceOutcome>[
            // 돈이 모자란다 · 가진 것보다 많다 · 하루 가격 폭 밖 · 거래 금액보다 큰 비용 · 다 적은 안내.
            judge(q: '100', cash: '100000', retry: retry),
            judge(
              a: _a(side: OrderSide.sell),
              q: '101',
              retry: retry,
            ),
            judge(basis: before, price: '13100', q: '1', retry: retry),
            judge(commission: '100000', retry: retry),
            judge(
              a: _a(recorded: 10, status: AdviceStatus.filled),
              q: '100',
              retry: retry,
            ),
          ],
        ]) {
          expect(o, isA<AdviceRejected>());
          expect((o as AdviceRejected).retryCode, isNull, reason: o.why);
        }
      });
    });

    test('🔴 가상 현금보다 많이 사거나 가진 것보다 많이 판 기록은 받지 않는다(수수료까지 센다)', () {
      expect(code(judge(cash: '100000')), AdviceRejectCodes.inputInvalid);
      ok(judge(cash: '100100'));
      expect(
        code(judge(a: _a(side: OrderSide.sell), held: 9)),
        AdviceRejectCodes.inputInvalid,
      );
    });

    test('건너뜀 = 까닭이 있어야 · 닫힌 것은 안 됨 · 미룸 = 만료된 안내 한 번만', () {
      expect(
        judgeAdviceSkip(_a(), AdviceSkipReason.cashShort, nowUtc: _kst(4, 10)),
        isA<AdviceSkipAccepted>(),
      );
      expect(
        judgeAdviceSkip(_a(), AdviceSkipReason.cashShort, nowUtc: _kst(8, 10)),
        isA<AdviceSkipAccepted>(),
      );
      expect(
        code(judgeAdviceSkip(_a(), null, nowUtc: _kst(4, 10))),
        AdviceRejectCodes.inputInvalid,
      );
      expect(
        code(
          judgeAdviceSkip(
            _a(status: AdviceStatus.filled, recorded: 10),
            AdviceSkipReason.other,
            nowUtc: _kst(4, 10),
          ),
        ),
        AdviceRejectCodes.adviceNotOpen,
      );
      expect(
        code(judgeAdviceDefer(_a(), nowUtc: _kst(4, 10))),
        AdviceRejectCodes.adviceNotOpen,
      );
      expect(
        judgeAdviceDefer(_a(), nowUtc: _kst(7, 10)),
        isA<AdviceDeferAccepted>(),
      );
      expect(
        code(
          judgeAdviceDefer(_a(deferredOn: '2027-01-07'), nowUtc: _kst(8, 10)),
        ),
        AdviceRejectCodes.deferAlreadyUsed,
      );
    });

    test('거부 글 = 입력값이 남는다고 말한다 · 명령 요약에 값이 새지 않는다', () {
      final AdviceRejected r = judge(q: '') as AdviceRejected;
      expect(r.stateLabel, startsWith('거부됨: '));
      expect(r.stateLabel, endsWith('입력값은 그대로 남아 있습니다.'));
      final AdviceCommand c = AdviceCommand.issue(
        kind: CommandKind.adviceSkip,
        payload: const <String, Object?>{'advice_id': 'AD-1'},
        deviceId: 'dev',
        nowUtc: _kst(4, 10),
        random: Random(1),
      );
      expect(c.payloadDigest, matches(RegExp(r'^[0-9a-f]{64}$')));
    });
  });

  group('안내함', () {
    AdviceViewFacts facts(
      List<StoredAdvice> rows, {
      DateTime? now,
      bool broken = false,
    }) => AdviceViewFacts(
      rows: rows,
      nowUtc: now ?? _kst(4, 10),
      symbolLabels: const <String, String>{'0085P0': '채권'},
      accountLabels: const <String, String>{'general': '일반 위탁'},
      hasDecision: true,
      integrityBroken: broken,
    );

    test('차례 = 확인 카드 → 그날 안에 할 것 → 파는 것 → 사는 것 · 머리 = 급한 것부터 말한다', () {
      final AdviceViewFacts f = facts(<StoredAdvice>[
        _a(id: 'AD-buy', day: _wed, until: const TradeDate('2027-01-08')),
        _a(
          id: 'AD-sell',
          side: OrderSide.sell,
          day: _wed,
          until: const TradeDate('2027-01-08'),
        ),
        _a(
          id: 'AD-exit',
          side: OrderSide.sell,
          kind: AdviceKind.exit,
          day: _thu,
          until: _thu,
        ),
        _a(id: 'AD-old', until: _tue),
      ], now: _kst(7, 10));
      final ListResult<AdviceItem> box = adviceInboxOf(f);
      expect(box.rows.map((AdviceItem a) => a.adviceId), <String>[
        'AD-old',
        'AD-exit',
        'AD-sell',
        'AD-buy',
      ]);
      expect(box.rows.first.expiredConfirmLabel, isNotNull);
      expect(box.rows.first.deferAvailable, isTrue);
      final AdviceInboxSummary s = adviceSummaryOf(f);
      expect(
        (s.openCount, s.dueTodayCount, s.overdueUnrecordedCount),
        (3, 1, 1),
      );
      expect(s.level, UiLevel.act);
      expect(s.headline, contains('3건'));
    });

    test('확인 카드 = 셋까지 · 나머지는 지난 안내로 · 새 안내가 났거나 오늘 미룬 것은 묻지 않는다', () {
      final List<StoredAdvice> old = <StoredAdvice>[
        for (int i = 0; i < 5; i++) _a(id: 'AD-$i'),
        _a(id: 'AD-new', replacedBy: 'AD-9'),
        _a(id: 'AD-later', deferredOn: '2027-01-07'),
      ];
      final AdviceViewFacts f = facts(old, now: _kst(7, 10));
      expect(adviceInboxOf(f).rows, hasLength(kAdviceConfirmCards));
      final AdviceInboxSummary s = adviceSummaryOf(f);
      expect(s.overdueUnrecordedCount, 5);
      expect(s.overdueUnrecordedLink?.deepLink, AppRoutes.adviceHistory);
      // 미룬 것은 다음 날 다시 묻되, 한 번 더 미룰 수는 없다.
      final AdviceItem again = adviceInboxOf(
        facts(<StoredAdvice>[_a(deferredOn: '2027-01-07')], now: _kst(8, 10)),
      ).rows.single;
      expect(
        (again.expiredConfirmLabel != null, again.deferAvailable),
        (true, false),
      );
    });

    test('🔴 장부를 점검하는 중이면 버튼이 없다 · 닫힌 안내도 버튼이 없다', () {
      expect(
        adviceInboxOf(facts(<StoredAdvice>[_a()], broken: true))
            .rows
            .single
            .actions,
        isEmpty,
      );
      for (final AdviceStatus s in <AdviceStatus>[
        AdviceStatus.filled,
        AdviceStatus.skipped,
        AdviceStatus.revoked,
      ]) {
        final StoredAdvice a = _a(
          status: s,
          recorded: s == AdviceStatus.filled ? 10 : 0,
        );
        expect(
          adviceItemOf(a, facts(<StoredAdvice>[a])).actions,
          isEmpty,
          reason: '$s',
        );
      }
    });

    test('사는 안내 = «이하로 사세요» · 파는 안내 = «이상으로 파세요» · 앞 매도를 기다리면 까닭을 말한다', () {
      final AdviceItem buy = adviceItemOf(
        _a(dependencyOpen: true),
        facts(const <StoredAdvice>[]),
      );
      expect(buy.priceBand?.label, '1주에 10,050원 이하로 사세요');
      expect((buy.onHold, buy.holdReasonLabel), (true, AdviceViewTexts.hold));
      expect(buy.prefillQuantityText, '10');
      expect(buy.symbolLabel, '채권(0085P0)');
      expect(buy.sizingLabel, '일반 위탁 · 10주(약 100,000원)');
      final AdviceItem sell = adviceItemOf(
        _a(side: OrderSide.sell),
        facts(const <StoredAdvice>[]),
      );
      expect(sell.priceBand?.label, '1주에 10,000원 이상으로 파세요');
    });

    test('🔴 R506(미결 773) 새 안내로 바뀐 안내에도 «기록한다»가 있고, 언제 한 매매를 적는지 말한다', () {
      AdviceItem item(StoredAdvice a) =>
          adviceItemOf(a, facts(<StoredAdvice>[a], now: _kst(21, 10)));
      for (final StoredAdvice a in <StoredAdvice>[
        _a(status: AdviceStatus.superseded, replacedBy: 'AD-2'),
        _a(status: AdviceStatus.expired, replacedBy: 'AD-2'), // 만료로 적어 둔 것.
        _a(replacedBy: 'AD-2'),
      ]) {
        final AdviceItem i = item(a);
        expect(
          i.actions.map((AdviceAction x) => (x.actionId, x.label)),
          <(AdviceActionId, String)>[(AdviceActionId.record, '기록한다')],
        );
        expect(i.closeReasonLabel, AdviceViewTexts.replacedWhy(_mon, _wed));
        expect(i.closeReasonLabel, contains('1월 4일(월)'));
        expect(i.closeReasonLabel, contains('1월 6일(수)'));
        expect(i.validityLabel, '1월 6일(수)까지였습니다');
        expect(i.prefillQuantityText, '10');
      }
      // 하루짜리 · 다 적은 것.
      expect(
        item(
          _a(status: AdviceStatus.superseded, replacedBy: 'AD-2', until: _mon),
        ).closeReasonLabel,
        AdviceViewTexts.replacedWhy(_mon, _mon),
      );
      final AdviceItem full = item(
        _a(status: AdviceStatus.superseded, replacedBy: 'AD-2', recorded: 10),
      );
      expect(full.actions, isEmpty);
      expect(full.closeReasonLabel, AdviceViewTexts.supersededWhy);
    });

    test('🔴 R506 「지난 안내」 — 화면이 부르는 기간보다 오래됐어도 아직 적을 수 있는 안내는 남는다', () {
      final AdviceViewFacts f = facts(<StoredAdvice>[
        _a(id: 'AD-old', status: AdviceStatus.superseded, replacedBy: 'AD-9'),
        _a(id: 'AD-full', status: AdviceStatus.filled, recorded: 10),
        _a(id: 'AD-skip', status: AdviceStatus.skipped),
        _a(
          id: 'AD-new',
          day: const TradeDate('2027-02-01'),
          until: const TradeDate('2027-02-03'),
          status: AdviceStatus.filled,
          recorded: 10,
        ),
      ], now: DateTime.utc(2027, 2, 19, 1));
      expect(
        adviceHistoryOf(
          f,
          range: const DateRange(
            from: TradeDate('2027-01-20'),
            to: TradeDate('2027-02-19'),
          ),
        ).rows.map((AdviceItem a) => a.adviceId),
        <String>['AD-new', 'AD-old'],
      );
      // 같은 날 것은 파는 안내가 위 — 그것부터 적어야 산 것을 적을 돈이 생긴다.
      expect(
        adviceHistoryOf(
          facts(<StoredAdvice>[
            _a(id: 'AD-1buy'),
            _a(id: 'AD-2sell', side: OrderSide.sell),
          ], now: _kst(21, 10)),
          range: const DateRange(from: _mon, to: TradeDate('2027-01-21')),
        ).rows.map((AdviceItem a) => a.adviceId),
        <String>['AD-2sell', 'AD-1buy'],
      );
    });

    test('🔴 R506 앞 안내에 적은 매매가 채운 몫을 카드가 말한다 · 다 채웠으면 묻지 않는다', () {
      final AdviceItem some = adviceItemOf(
        _a(credited: 7),
        facts(const <StoredAdvice>[]),
      );
      expect(some.progressLabel, AdviceViewTexts.credited(10, 0, 7, 3));
      expect(some.progressLabel, allOf(contains('7주'), contains('3주')));
      expect(
        (some.prefillQuantityText, some.prefillQuantityLabel),
        ('3', '남은 수량(3주) 채우기'),
      );
      final StoredAdvice done = _a(credited: 12, status: AdviceStatus.filled);
      final AdviceItem i = adviceItemOf(done, facts(const <StoredAdvice>[]));
      expect(i.progressLabel, AdviceViewTexts.credited(10, 0, 10, 0));
      expect(i.prefillQuantityText, isNull);
      // 정말 둘 다 산 사람이 적을 길은 남긴다.
      expect(i.actions.single.actionId, AdviceActionId.record);
      expect(adviceNeedsConfirm(_a(credited: 10), _thu), isFalse);
      expect(adviceNeedsConfirm(_a(credited: 7), _thu), isTrue);
    });

    test('🔴 폼 사양 — 고를 날 = 적을 수 있는 안내들의 날(오늘까지) · 안내가 오래됐어도 그 안내의 날이 있다', () {
      ManualFillFormSpec spec(List<StoredAdvice> rows, DateTime now) =>
          adviceFormSpecOf(
            facts(rows, now: now),
            kr: _kr,
            symbols: const <SymbolOption>[],
            accounts: const <AccountOption>[],
          );
      List<TradeDate> days(ManualFillFormSpec s) => <TradeDate>[
        for (final TradeDateOption o in s.tradeDateOptions) o.date,
      ];
      final ManualFillFormSpec s = spec(const <StoredAdvice>[], _kst(4, 10));
      expect(days(s), <TradeDate>[_mon]);
      expect(s.maxTradeDate, _mon);
      expect(s.skipReasons, hasLength(AdviceSkipReason.values.length));
      expect(s.blockedText, isNull);
      // 월요일 안내를 수요일에 적는다 — 월 · 화 · 수.
      expect(days(spec(<StoredAdvice>[_a()], _kst(6, 10))), <TradeDate>[
        _mon,
        _tue,
        _wed,
      ]);
      // 다 적은 안내 · 건너뛴 안내는 날짜를 늘리지 않는다.
      expect(
        days(
          spec(<StoredAdvice>[
            _a(status: AdviceStatus.filled, recorded: 10),
            _a(status: AdviceStatus.skipped),
            _a(day: _wed),
          ], _kst(6, 10)),
        ),
        <TradeDate>[_wed],
      );
      // 🔴 773 ⓐ — 1월 4일 안내를 1월 21일에 연다(새 안내가 났어도 같다).
      for (final StoredAdvice a in <StoredAdvice>[
        _a(),
        _a(status: AdviceStatus.superseded, replacedBy: 'AD-2'),
      ]) {
        final ManualFillFormSpec late = spec(<StoredAdvice>[a], _kst(21, 10));
        expect(days(late), <TradeDate>[_mon, _tue, _wed]);
        expect(late.minTradeDate, _mon);
        expect(late.maxTradeDate, const TradeDate('2027-01-21'));
        expect(late.nonTradingDates, contains(const TradeDate('2027-01-09')));
      }
      // 여러 안내의 날을 모은다 — 그 사이의 날은 어느 안내도 받지 않는다.
      expect(
        days(
          spec(<StoredAdvice>[
            _a(until: _tue),
            _a(
              id: 'AD-2',
              day: const TradeDate('2027-01-20'),
              until: const TradeDate('2027-01-22'),
            ),
          ], _kst(21, 10)),
        ),
        <TradeDate>[
          _mon,
          _tue,
          const TradeDate('2027-01-20'),
          const TradeDate('2027-01-21'),
        ],
      );
      // 폼은 어느 안내에 적는지 말한다.
      expect(s.appendOnlyNotice, contains('지난 안내'));
    });

    test('일지가 받는 안내 상태 — 만료 · 건너뜀은 까닭을 함께', () {
      expect(journalAdviceFactOf(_a(), _mon).why, isNull);
      expect(journalAdviceFactOf(_a(), _thu).why?.label, '기록 없이 유효기한이 지났습니다');
      expect(
        journalAdviceFactOf(
          _a(
            status: AdviceStatus.skipped,
            close: AdviceSkipReason.cashShort.wire,
          ),
          _mon,
        ).why?.label,
        '현금이 모자랐습니다',
      );
    });

    test(
      '🔴 R506 일지 — 늦게 다 적은 안내는 «기록 완료» · 앞 안내에 적은 매매로 닫힌 안내는 그 까닭을 말한다',
      () {
        for (final StoredAdvice a in <StoredAdvice>[
          _a(status: AdviceStatus.expired, recorded: 10),
          _a(status: AdviceStatus.superseded, recorded: 10, replacedBy: 'AD-9'),
        ]) {
          final JournalAdviceFact f = journalAdviceFactOf(a, _thu);
          expect((f.status, f.why), (AdviceStatus.filled, null));
        }
        // 덜 적었으면 종전 그대로.
        expect(
          journalAdviceFactOf(
            _a(
              status: AdviceStatus.superseded,
              recorded: 4,
              replacedBy: 'AD-9',
            ),
            _thu,
          ).status,
          AdviceStatus.superseded,
        );
        expect(
          journalAdviceFactOf(
            _a(status: AdviceStatus.filled, credited: 12),
            _mon,
          ).why?.label,
          AdviceViewTexts.credited(10, 0, 10, 0),
        );
        // 기한이 지난 뒤에 앞 안내가 채웠다 — «기록 없이 지났다»가 아니다 · 건너뛴 것은 건너뛴 것이다.
        final JournalAdviceFact after = journalAdviceFactOf(
          _a(status: AdviceStatus.expired, credited: 12),
          _thu,
        );
        expect(
          (after.status, after.why?.label),
          (AdviceStatus.filled, AdviceViewTexts.credited(10, 0, 10, 0)),
        );
        expect(
          journalAdviceFactOf(
            _a(status: AdviceStatus.skipped, credited: 12),
            _thu,
          ).status,
          AdviceStatus.skipped,
        );
        expect(
          journalAdviceFactOf(
            _a(status: AdviceStatus.filled, recorded: 10),
            _mon,
          ).why,
          isNull,
        );
      },
    );
  });

  test('🔴 장부를 무엇과 맞춰 보나 — 앱 안 모의는 늘 증권사 대조 쪽 · 실계좌 안내만 사람 잔고 점검', () {
    for (final OperatingMode op in OperatingMode.values) {
      expect(
        ledgerCheckModeOf(RunMode.simInternal, op),
        OperatingMode.autoTrade,
      );
      expect(ledgerCheckModeOf(RunMode.live, op), op);
    }
  });

  test('🔴 R506 계획이 사려던 수량 — 순서기와 같은 내림 · 모르면 null', () {
    OrderTarget t(OrderSide side, OrderSizing z) => OrderTarget(
      logicalDecisionId: 'C-REBAL-2027-01-29',
      strategyId: P0sStrategyIds.sleeveC,
      symbol: '0085P0',
      side: side,
      sizing: z,
      instrument: InstrumentKind.etf,
    );
    int? shares(OrderSide side, List<OrderTarget> ts) => advicePlannedShares(
      ts,
      side: side,
      limitPrice: Decimal.fromInt(10000),
      buyCostRate: 0.01,
    );
    AmountSizing won(int krw) => AmountSizing(Decimal.fromInt(krw));
    const OrderSide buy = OrderSide.buy;
    const OrderSide sell = OrderSide.sell;
    // 살 때는 비용까지(10,100원) · 팔 때는 값 그대로.
    expect(shares(buy, <OrderTarget>[t(buy, won(100999))]), 9);
    expect(shares(buy, <OrderTarget>[t(buy, won(101000))]), 10);
    expect(shares(sell, <OrderTarget>[t(sell, won(100000))]), 10);
    expect(
      shares(buy, <OrderTarget>[
        t(buy, won(101000)),
        t(buy, const ShareSizing(3)),
      ]),
      13,
    );
    expect(shares(buy, const <OrderTarget>[]), isNull);
    expect(shares(buy, <OrderTarget>[t(sell, won(100000))]), isNull);
    expect(shares(sell, <OrderTarget>[t(sell, const AllHeldSizing())]), isNull);
  });

  test('수량 글자 — 값을 모르면 수량만', () {
    expect(adviceSizingText(12, 38250), '12주(약 459,000원)');
    expect(adviceSizingText(12, null), '12주');
  });
}
