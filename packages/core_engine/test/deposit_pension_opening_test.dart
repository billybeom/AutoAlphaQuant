// 🆕 R477(미결 706 · 112) — 추가 입금 계획이 «연금 한도 계산에서 빠진 돈»을 말한다.
//
// 🔴 셈은 그대로다: 개시 행은 올해 납입 누계에 들지 않는다(SPEC v2.44 · R85 AA5). 이 회차는 글 한 줄만 더한다.
// 🔵 잡는 것: ① 개시한 해에만 말한다(다음 해 · 앞 해 = 없음) ② 다른 계좌의 개시 금액은 섞지 않는다 ③ 연금 개시 0원 · 개시 행 없음(모의) = 없음
//    ④ 합치면 한도를 넘을 때는 «넘을 수 있다»고 말한다 — «한도를 모두 썼습니다» 옆에서 «남은 한도»를 말하지 않는다
//    ⑤ 입금 전 상태로 되돌린 복사본(`beforeDeposit`)에서도 금액이 남는다 ⑥ 줄을 빼면 개시 금액이 없는 계획과 글자까지 같다.

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:test/test.dart';

Decimal _d(String s) => Decimal.parse(s);

const WhatIfAccounts _accounts = WhatIfAccounts(
  pensionAlias: 'pension',
  generalAlias: 'general',
  sleeveAAlias: 'isa',
);

LedgerCashRow _row(String alias, String amount, String day, {DateTime? at}) =>
    LedgerCashRow(
      kind: CashFlowKind.deposit,
      accountAlias: alias,
      amount: _d(amount),
      tradeDate: TradeDate(day),
      recordedAt: at,
    );

/// 2027-01-25 16:00 KST 에 2,000만 원(ISA 400 · 연금 840 · 일반 760)으로 개시.
final List<LedgerCashRow> _opening = <LedgerCashRow>[
  _row('isa', '4000000', '2027-01-25', at: DateTime.utc(2027, 1, 25, 7)),
  _row('pension', '8400000', '2027-01-25', at: DateTime.utc(2027, 1, 25, 7)),
  _row('general', '7600000', '2027-01-25', at: DateTime.utc(2027, 1, 25, 7)),
];

WhatIfState _state({
  String day = '2027-06-01',
  List<LedgerCashRow> opening = const <LedgerCashRow>[],
  List<LedgerCashRow> deposits = const <LedgerCashRow>[],
  Map<String, String>? cash = const <String, String>{
    'isa': '4000000',
    'pension': '8400000',
    'general': '7600000',
  },
}) => whatIfStateFromLedger(
  facts: HoldingsOverviewFacts(
    positions: const <HoldingPositionFact>[],
    closes: <String, Decimal>{'214980': _d('10450')},
    closeDate: TradeDate(day),
    cashKrw: _d('20000000'),
    potCash: Decimal.zero,
    config: WhatIfConfig.defaults,
    accountAliasOf: (String s) => s,
    bTranches: const <String, int?>{},
    nextTrancheDate: null,
    integrityHidden: false,
    reconSuspect: false,
    hasBody: (String _) => false,
    nowUtc: DateTime.parse('${day}T09:00:00Z'),
    fillCounts: const <(String, String), int>{},
  ),
  pensionRows: deposits,
  pensionOpeningRows: opening,
  monthIndex: 3,
  regimeState: null,
  monthlyCloses: const <String, List<double>>{},
  hasNextKrSession: true,
  hasNextUsSession: true,
  configHash: 'cfg_t',
  activeFlags: const <BlockFlag>[],
  recovery: false,
  accounts: _accounts,
  krCalendar: frozenExchangeCalendar(Market.kr),
  accountCashTexts: cash,
  potAlias: 'isa',
  riskCaps: P0sRiskCaps.full,
  sleeveATrimDue: false,
);

DepositPlan _plan(WhatIfState s, String amount) => simulateDepositPreview(
  s,
  amount,
  WhatIfConfig.defaults,
  planId: 'pl_20270601_01',
  computedAt: DateTime.utc(2027, 6, 1, 10),
).plan!;

const String _missing =
    '연금 한도 계산에는 실전을 시작할 때 연금저축에 있던 840만원과 다른 금융사 연금에 넣은 돈이 빠져 있습니다. 남은 한도는 증권사 앱에서 확인하세요.';
const String _over =
    '연금 한도 계산에는 실전을 시작할 때 연금저축에 있던 840만원과 다른 금융사 연금에 넣은 돈이 빠져 있어, 실제로는 올해 납입한도를 넘을 수 있습니다. 입금하기 전에 증권사 앱에서 남은 한도를 확인하세요.';

void main() {
  test('🔴 개시한 해 — 연금 계좌의 개시 금액만 말한다 · 누계에는 여전히 들지 않는다', () {
    final WhatIfState s = _state(opening: _opening);
    expect(s.pensionUsedThisYear, Decimal.zero);
    expect(s.pensionOpeningThisYear, _d('8400000'), reason: 'ISA · 일반은 섞지 않는다');
    final DepositPlan p = _plan(s, '1000000');
    expect(p.warningLines, <String>[_missing]);
    expect(p.pensionLimitConsumed, _d('420000'));
    expect(
      depositPlanViolations(
        'opening',
        p,
        pensionAliases: const <String>{'pension'},
        allAliases: const <String>{'pension', 'isa', 'general'},
      ),
      isEmpty,
    );
  });

  test('🔴 다음 해부터는 말하지 않는다 — 해는 기준일의 해 · 개시 행의 해는 적은 시각(한국 날짜)', () {
    expect(
      _plan(
        _state(opening: _opening, day: '2027-12-30'),
        '1000000',
      ).warningLines,
      <String>[_missing],
    );
    final WhatIfState next = _state(opening: _opening, day: '2028-01-03');
    expect(next.pensionOpeningThisYear, Decimal.zero);
    expect(_plan(next, '1000000').warningLines, isEmpty);
    // 한국 시각 2028-01-01 00:30 에 적은 개시는 2027년 몫이 아니다(누계와 같은 자).
    final List<LedgerCashRow> late = <LedgerCashRow>[
      _row(
        'pension',
        '8400000',
        '2027-12-31',
        at: DateTime.utc(2027, 12, 31, 15, 30),
      ),
    ];
    expect(
      _state(opening: late, day: '2027-12-30').pensionOpeningThisYear,
      Decimal.zero,
    );
  });

  test('연금 개시 0원 · 개시 행을 받지 않음(모의 장부) = 줄이 없다', () {
    for (final List<LedgerCashRow> none in <List<LedgerCashRow>>[
      const <LedgerCashRow>[],
      <LedgerCashRow>[
        for (final LedgerCashRow r in _opening)
          if (r.accountAlias != 'pension') r,
      ],
    ]) {
      expect(_plan(_state(opening: none), '1000000').warningLines, isEmpty);
    }
  });

  test('🔴 합치면 1,800만 원을 넘는 입금 — «넘을 수 있다»고 말한다 · 딱 1,800만 원까지는 아니다', () {
    // 손셈: 앱의 누계(이번 입금 포함) + 840만 > 1,800만 ⇔ 누계 > 960만 · B 몫 = 입금 × 42%.
    final WhatIfState used540 = _state(
      opening: _opening,
      deposits: <LedgerCashRow>[_row('pension', '5400000', '2027-03-02')],
    );
    final DepositPlan at = _plan(used540, '10000000'); // 540 + 420 = 960만
    expect(at.pensionLimitConsumed, _d('9600000'));
    expect(at.warningLines, <String>[_missing]);

    final DepositPlan over = _plan(used540, '10000100'); // +42원
    expect(over.pensionLimitConsumed, _d('9600042'));
    expect(over.warningLines, <String>[_over]);

    // R472 의 표본 — 2,300만 원을 넣으면 연금 몫 966만 · 진짜 납입 1,806만.
    final DepositPlan r472 = _plan(_state(opening: _opening), '23000000');
    expect(r472.pensionLimitConsumed, _d('9660000'));
    expect(r472.warningLines, <String>[_over]);
  });

  test('🔴 한도를 다 썼을 때 — «모두 썼습니다» · «채우지 못합니다» 뒤에 «남은 한도는 …»으로 끝나지 않는다', () {
    final DepositPlan p = _plan(
      _state(
        opening: _opening,
        deposits: <LedgerCashRow>[_row('pension', '18000000', '2027-03-02')],
      ),
      '1000000',
    );
    expect(p.pensionLimit!.annualLimitText, '올해 연금 합산 납입한도 1,800만원을 모두 썼습니다.');
    expect(p.warningLines, <String>[DepositPlanTexts.quotaExhausted, _over]);
    expect(
      p.allocations.where((SleeveAllocation a) => a.sleeve == SleeveId.b),
      isEmpty,
    );
  });

  test('🔴 입금 전 상태로 되돌린 복사본에도 개시 금액이 남는다(노는 돈을 옮기는 갈래)', () {
    final WhatIfState s = _state(opening: _opening);
    final WhatIfState before = s.beforeDeposit(_d('1000000'));
    expect(before, isNot(same(s)), reason: '복사하는 갈래여야 이 시험이 뜻이 있다');
    expect(before.pensionOpeningThisYear, _d('8400000'));
  });

  test('줄을 빼면 개시 금액이 없는 계획과 글자까지 같다 · 저장하는 입력 원값도 같다', () {
    for (final String amount in <String>[
      '1',
      '90000',
      '1000003',
      '23000000',
      '60000000',
    ]) {
      final WhatIfState on = _state(opening: _opening);
      final WhatIfState off = _state();
      expect(
        _plan(on, amount).copyWith(warningLines: const <String>[]).toJson(),
        _plan(off, amount).toJson(),
        reason: amount,
      );
      expect(PlanInputs.of(on).toJson(), PlanInputs.of(off).toJson());
    }
  });
}
