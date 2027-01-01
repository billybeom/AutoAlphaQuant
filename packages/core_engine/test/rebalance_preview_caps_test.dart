// 🆕 R499(설계 01 §8 미결 668) — 리밸런싱 미리보기의 계층 B 자금 상한 · 슬리브 A 축소 매도 단위 시험(실제 원장으로는 data_sync
// `rebalance_preview_tier_b_test.dart` 가 월말 작업의 함수와 견준다).
//
// 🔵 잡는 것: ① B 상한과 POT 상한이 서로 자리를 바꾸지 않고 계획기에 들어간다 ② 상한 없음 = 옛 결과와 글자까지 같다
//    ③ 초안이 없어도 A 축소 매도가 있으면 «낼 초안이 없습니다»로 끝내지 않는다 ④ 모름 = 상한 없이 계산 + 모른다는 줄
//    ⑤ 축소 주수 = 같은 종목의 합에서(⌊합 × 상한⌋ 를 남긴다) · 남지 않았으면 빈 목록 ⑥ 입금 전 상태로 되돌린 복사본에도 남는다.

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:test/test.dart';

Decimal _d(String s) => Decimal.parse(s);

const Map<String, String> _px = <String, String>{
  '133690': '16380',
  '411060': '8940',
  '0085P0': '10250',
  '229200': '10000',
};

/// 총자산 1억 · B 파킹 [bPark] · POT 현금 [pot] · 월봉 12개 오름(다 담는다) · C 는 목표대로.
MonthEndState _me({
  String bPark = '42000000',
  String pot = '0',
}) => MonthEndState(
  totalEquity: _d('100000000'),
  bAssets: <String, Decimal?>{'133690': Decimal.zero, '411060': Decimal.zero},
  bParking: _d(bPark),
  bParkingReclassified: Decimal.zero,
  krwCash: _d('5300000'),
  reservedKrw: Decimal.zero,
  cBond: _d('24700000'),
  cGold: _d('8000000'),
  potCash: _d(pot),
  potAssets: <String, Decimal?>{'133690': Decimal.zero, '411060': Decimal.zero},
  pensionUsedThisYear: Decimal.zero,
  monthIndex: 13,
  regimeState: DirectionState.neutral,
  monthlyCloses: <String, List<double>>{
    for (final String t in <String>['133690', '411060'])
      t: <double>[for (int k = 1; k <= 12; k++) 100.0 + k],
  },
  hasNextKrSession: true,
  hasNextUsSession: true,
);

WhatIfState _s(
  MonthEndState me, {
  P0sRiskCaps? caps = P0sRiskCaps.full,
  List<(String, int)> trims = const <(String, int)>[],
}) => WhatIfState(
  asOfTradeDate: const TradeDate('2026-08-31'),
  configHash: 'cfg_test',
  activeFlags: const <BlockFlag>[],
  recovery: false,
  accounts: const WhatIfAccounts(
    pensionAlias: 'pension',
    generalAlias: 'general',
    sleeveAAlias: 'isa',
  ),
  pensionUsedThisYear: Decimal.zero,
  observedAt: DateTime.utc(2026, 8, 31, 9),
  source: AsOfSource.localSqlite,
  sleeveValues: <SleeveId, Decimal>{
    SleeveId.a: _d('20000000'),
    SleeveId.b: _d('42000000'),
    SleeveId.c: _d('38000000'),
  },
  prices: <String, Decimal>{
    for (final MapEntry<String, String> e in _px.entries) e.key: _d(e.value),
  },
  monthEnd: me,
  riskCaps: caps,
  sleeveATrims: trims,
);

RebalancePreview _run(WhatIfState s) {
  final RebalancePreviewResult r = previewRebalancePlan(
    s,
    WhatIfConfig.defaults,
    planned: const TradeDate('2026-09-01'),
    planId: 'pv_re_20260901_01',
  );
  expect(rebalancePreviewResultViolations('r', r), isEmpty);
  return r.preview!;
}

List<String> _drafts(RebalancePreview p) => <String>[
  for (final OrderDraft d in p.orderDrafts)
    '${d.sleeve.wire}|${d.symbol}|${d.side.wire}|${d.quantity}',
];

/// 계획기를 바로 부른 답 — [capB] · [capPot] 을 이름으로 준다.
List<String> _planned(MonthEndState me, {String? capB, String? capPot}) =>
    <String>[
      for (final MonthEndAction a in planMonthEnd(
        me,
        WhatIfConfig.defaults.monthEnd,
        capB: capB == null ? null : _d(capB),
        capPot: capPot == null ? null : _d(capPot),
      ).actions)
        if (a.symbol != null && a.isBuy != null)
          '${a.kind == MonthEndActionKind.potTrade
                  ? 'POT'
                  : a.symbol == '0085P0'
                  ? 'C'
                  : a.kind == MonthEndActionKind.sleeveCOrder
                  ? 'C'
                  : 'B'}'
              '|${a.symbol}|${a.isBuy! ? 'BUY' : 'SELL'}'
              '|${(a.amount / _d(_px[a.symbol]!)).floor()}',
    ];

void main() {
  test('🔴 B 상한과 POT 상한이 제자리에 들어간다 — 하나만 걸었을 때도 계획기 답과 같다', () {
    final MonthEndState me = _me(pot: '10000000');
    final Set<String> answers = <String>{};
    for (final (P0sRiskCaps caps, String? b, String? pot)
        in const <(P0sRiskCaps, String?, String?)>[
          (P0sRiskCaps.full, null, null),
          (P0sRiskCaps(b: 0.5), '0.5', null),
          (P0sRiskCaps(pot: 0.5), null, '0.5'),
          (P0sRiskCaps(b: 0.5, pot: 0.5), '0.5', '0.5'),
          (P0sRiskCaps(b: 0, pot: 0), '0', '0'),
        ]) {
      final List<String> got = _drafts(_run(_s(me, caps: caps)));
      expect(
        got,
        _planned(me, capB: b, capPot: pot),
        reason: '$caps',
      );
      answers.add(got.join());
    }
    expect(answers, hasLength(5), reason: '다섯 답이 서로 달라야 이 시험이 뜻이 있다');
  });

  test('🔴 초안이 없어도 A 축소 매도가 있으면 그것을 말한다', () {
    // B 가 보호관찰 목표(21%)대로 파킹에만 있고, B · POT 종목은 종가가 없어 계획기가 건너뛴다 — 낼 초안이 없다.
    final MonthEndState me = MonthEndState(
      totalEquity: _d('100000000'),
      bAssets: const <String, Decimal?>{'133690': null, '411060': null},
      bParking: _d('21000000'),
      bParkingReclassified: Decimal.zero,
      krwCash: _d('5300000'),
      reservedKrw: Decimal.zero,
      cBond: _d('24700000'),
      cGold: _d('8000000'),
      potCash: Decimal.zero,
      potAssets: const <String, Decimal?>{'133690': null, '411060': null},
      pensionUsedThisYear: Decimal.zero,
      monthIndex: 13,
      regimeState: DirectionState.neutral,
      monthlyCloses: const <String, List<double>>{},
      hasNextKrSession: true,
      hasNextUsSession: true,
    );
    const P0sRiskCaps half = P0sRiskCaps(a: 0.5, b: 0.5, pot: 0.5);
    final RebalancePreview none = _run(_s(me, caps: half));
    expect(none.orderDrafts, isEmpty);
    expect(none.ordersEmptyText, RebalancePreviewTexts.ordersEmpty);

    final RebalancePreview trim = _run(
      _s(
        me,
        caps: half,
        trims: const <(String, int)>[('229200', 51), ('133690', 1200)],
      ),
    );
    expect(trim.orderDrafts, isEmpty);
    expect(trim.ordersEmptyText, RebalancePreviewTexts.ordersEmptyButTrim);
    expect(
      trim.warningLines,
      contains(
        RebalancePreviewTexts.sleeveATrim(
          '229200 51주 · 133690 TIGER 미국나스닥100 1200주',
        ),
      ),
    );
  });

  test('상한 없음 = 상한을 모르던 때와 같은 결과 · 모름 = 같은 계산에 «모른다» 한 줄', () {
    final MonthEndState me = _me(bPark: '30000000', pot: '10000000');
    final RebalancePreview full = _run(_s(me));
    final RebalancePreview unknown = _run(_s(me, caps: null));
    expect(
      full.warningLines,
      isNot(contains(RebalancePreviewTexts.warnCapsUnknown)),
    );
    expect(
      unknown.warningLines,
      contains(RebalancePreviewTexts.warnCapsUnknown),
    );
    expect(
      unknown.copyWith(warningLines: full.warningLines).toJson(),
      full.toJson(),
    );
  });

  group('원장 → 축소 주수', () {
    WhatIfState of({required P0sRiskCaps? caps, required bool due}) {
      HoldingPositionFact p(String strategy, String symbol, int qty) =>
          HoldingPositionFact(
            strategyId: strategy,
            symbol: symbol,
            quantity: qty,
            avgPrice: _d('10000'),
            entryDate: const TradeDate('2026-08-03'),
            entryDecision: DecisionRef(
              decisionId: 'd_$symbol',
              intentId: 'i_$symbol',
              configHash: 'cfg_t',
            ),
          );
      return whatIfStateFromLedger(
        facts: HoldingsOverviewFacts(
          positions: <HoldingPositionFact>[
            p(P0sStrategyIds.sleeveA, '229200', 70),
            p(P0sStrategyIds.sleeveA, '229200', 31),
            p(P0sStrategyIds.sleeveB, '133690', 200),
          ],
          closes: <String, Decimal>{
            '229200': _d('10000'),
            '133690': _d('21000'),
          },
          closeDate: const TradeDate('2026-08-31'),
          cashKrw: _d('20000000'),
          potCash: Decimal.zero,
          config: WhatIfConfig.defaults,
          accountAliasOf: (String s) => s,
          bTranches: const <String, int?>{},
          nextTrancheDate: null,
          integrityHidden: false,
          reconSuspect: false,
          hasBody: (String _) => false,
          nowUtc: DateTime.utc(2026, 8, 31, 9),
          fillCounts: const <(String, String), int>{},
        ),
        pensionRows: const <LedgerCashRow>[],
        monthIndex: 3,
        regimeState: null,
        monthlyCloses: const <String, List<double>>{},
        hasNextKrSession: true,
        hasNextUsSession: true,
        configHash: 'cfg_t',
        activeFlags: const <BlockFlag>[],
        recovery: false,
        accounts: const WhatIfAccounts(
          pensionAlias: 'pension',
          generalAlias: 'general',
          sleeveAAlias: 'isa',
        ),
        krCalendar: frozenExchangeCalendar(Market.kr),
        accountCashTexts: const <String, String>{'pension': '5000000'},
        potAlias: 'isa',
        riskCaps: caps,
        sleeveATrimDue: due,
      );
    }

    test('🔴 같은 종목은 합쳐서 한 번 — 101주의 절반 = 51주를 판다 · 은퇴 = 101주 전부', () {
      expect(
        of(caps: const P0sRiskCaps(a: 0.5), due: true).sleeveATrims,
        <(String, int)>[('229200', 51)],
      );
      expect(
        of(caps: const P0sRiskCaps(a: 0), due: true).sleeveATrims,
        <(String, int)>[('229200', 101)],
      );
    });

    test('남지 않았거나 상한이 없거나 모르면 빈 목록', () {
      for (final (P0sRiskCaps? caps, bool due) in <(P0sRiskCaps?, bool)>[
        (const P0sRiskCaps(a: 0.5), false),
        (P0sRiskCaps.full, true),
        (null, true),
      ]) {
        expect(of(caps: caps, due: due).sleeveATrims, isEmpty);
      }
    });

    test('입금 전 상태로 되돌린 복사본에도 상한과 축소 매도가 남는다', () {
      final WhatIfState s = of(caps: const P0sRiskCaps(a: 0.5), due: true);
      final WhatIfState before = s.beforeDeposit(_d('1000000'));
      expect(before, isNot(same(s)), reason: '복사하는 갈래여야 이 시험이 뜻이 있다');
      expect(before.riskCaps, s.riskCaps);
      expect(before.sleeveATrims, s.sleeveATrims);
    });
  });
}
