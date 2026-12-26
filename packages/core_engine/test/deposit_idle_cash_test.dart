// 🆕 R432(설계 01 §8 미결 577 · 발주자 결정 13 §8 R431 OD1) — 추가 입금을 나눌 때 계좌에서 노는 돈을 그 계좌의 슬리브로 센다.
//
// 🔴 까닭: 주문은 계좌마다 그 계좌의 현금 안에서만 산다. 연금저축에 이미 들어 있는 «B 살 돈»을 C 로 세면 B 가 크게 모자라 보여, 첫 여섯 달의
//    추가 입금이 거의 전부 연금저축으로 간다(그 돈은 거기서 놀고, 연금저축 돈은 되돌리기 어렵다).
// 🔵 잡는 것: ① 2,000만 원으로 시작해 첫 주문을 낸 뒤 9만 · 500만 · 1,000만 원의 답 ② 이미 들어온(등록 안 한) 입금은 노는 돈이 아니다
//    ③ 계좌 역할을 가를 수 없으면 옛 뜻 ④ 계좌마다의 현금을 모르면 옛 뜻 + 경고 한 줄 ⑤ 실제 원화보다 많이 옮기지 않는다
//    ⑥ 리밸런싱 미리보기의 비중은 그대로.

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:test/test.dart';

Decimal _d(String s) => Decimal.parse(s);

const WhatIfAccounts _three = WhatIfAccounts(
  pensionAlias: 'pension',
  generalAlias: 'general',
  sleeveAAlias: 'isa',
);

/// 02-01 첫 주문 뒤 — 2,000만 원(ISA 400 · 연금 840 · 일반 760) 가운데 B 123만 · C 759만을 샀다(수수료 0).
const Map<String, String> _afterFirstOrders = <String, String>{
  'isa': '4000000',
  'pension': '7168950',
  'general': '13380',
};

/// 그 장부의 회계 평가(POT 0 · 원화 전부 C).
MonthEndState _monthEnd({String krw = '11182330'}) => MonthEndState(
  totalEquity: _d('8817670') + _d(krw),
  bAssets: <String, Decimal?>{'133690': _d('963450'), '411060': _d('267600')},
  bParking: Decimal.zero,
  bParkingReclassified: Decimal.zero,
  krwCash: _d(krw),
  reservedKrw: Decimal.zero,
  cBond: _d('6730300'),
  cGold: _d('856320'),
  potCash: Decimal.zero,
  potAssets: <String, Decimal?>{'133690': Decimal.zero, '411060': Decimal.zero},
  pensionUsedThisYear: Decimal.zero,
  monthIndex: 2,
  regimeState: null,
  monthlyCloses: const <String, List<double>>{},
  hasNextKrSession: true,
  hasNextUsSession: true,
);

WhatIfState _state({
  Map<String, String>? cash = _afterFirstOrders,
  WhatIfAccounts accounts = _three,
  String krw = '11182330',
  String used = '0',
  CashCloseTrail? closes,
}) {
  final MonthEndState me = _monthEnd(krw: krw);
  return WhatIfState(
    asOfTradeDate: const TradeDate('2027-02-01'),
    configHash: 'cfg_test',
    activeFlags: const <BlockFlag>[],
    recovery: false,
    accounts: accounts,
    pensionUsedThisYear: _d(used),
    observedAt: DateTime.utc(2027, 2, 1, 12),
    source: AsOfSource.localSqlite,
    sleeveValues: accountingSleeveValuesOf(me),
    prices: <String, Decimal>{
      '214980': _d('104235'),
      '133690': _d('160575'),
      '411060': _d('26760'),
      '0085P0': _d('10700'),
    },
    monthEnd: me,
    cashCloses: closes,
    accountCash: cash == null
        ? null
        : <String, Decimal>{
            for (final MapEntry<String, String> e in cash.entries)
              e.key: _d(e.value),
          },
  );
}

DepositPlan _plan(WhatIfState s, String amount) {
  final DepositPreviewResult r = simulateDepositPreview(
    s,
    amount,
    WhatIfConfig.defaults,
    planId: 'pl_20270201_01',
    computedAt: DateTime.utc(2027, 2, 1, 12),
  );
  expect(
    depositPlanViolations(
      amount,
      r.plan!,
      pensionAliases: const <String>{'pension'},
      allAliases: const <String>{'pension', 'isa', 'general'},
    ),
    isEmpty,
  );
  return r.plan!;
}

/// «슬리브|계좌|금액» · 대기 금액.
List<String> _split(DepositPlan p) => <String>[
  for (final SleeveAllocation a in p.allocations)
    '${a.sleeve.wire}|${a.accountAlias}|${a.amount}',
  if (p.residualKrwCash > Decimal.zero) '대기|${p.residualKrwCash}',
];

/// 옛 뜻 — 노는 돈을 모두 C 로 셌을 때의 답(B 부족분이 커서 전액 연금저축).
const List<String> _allPension = <String>['B|pension|5000000'];

/// 1월 말 평가 뒤 2월 첫 주문까지 원장이 아는 현금 + 등록 안 한 입금 [won].
CashCloseTrail _closes(int won) => CashCloseTrail(<CashClose>[
  const CashClose(
    tradeDate: TradeDate('2027-01-29'),
    cashKrw: 11182330,
    ledger: SelfReportCashFacts(
      cashFlowSum: 11182330,
      executions: <SimExecution>[],
      unattributed: false,
    ),
  ),
  CashClose(
    tradeDate: const TradeDate('2027-02-01'),
    cashKrw: 11182330.0 + won,
    ledger: const SelfReportCashFacts(
      cashFlowSum: 0,
      executions: <SimExecution>[],
      unattributed: false,
    ),
  ),
]);

void main() {
  group(
    '🔴 첫 주문을 낸 뒤의 추가 입금 — 목표 비중(A 20 · B 42 · C 38)대로 세 계좌에 나뉜다(R431 OD1)',
    () {
      test('500만 = ISA 100만 · 연금 210만 · 일반 190만', () {
        expect(_split(_plan(_state(), '5000000')), <String>[
          'A|isa|1000000',
          'B|pension|2100000',
          'C|general|1900000',
        ]);
      });

      test('1,000만 = ISA 200만 · 연금 420만 · 일반 380만', () {
        expect(_split(_plan(_state(), '10000000')), <String>[
          'A|isa|2000000',
          'B|pension|4200000',
          'C|general|3800000',
        ]);
      });

      test('9만 = ISA 18,000 · 연금 37,800 · 일반 34,200', () {
        expect(_split(_plan(_state(), '90000')), <String>[
          'A|isa|18000',
          'B|pension|37800',
          'C|general|34200',
        ]);
      });
    },
  );

  test('🔴 연금 계좌에 남은 돈이 B 목표를 이미 채웠으면 더 보내지 않는다 · «한도 때문»이라고도 하지 않는다', () {
    // 연금 1,100만 + 산 B 123만 = 1,223만 > 500만을 더한 총 2,882만의 42%(1,210만).
    final WhatIfState s = _state(
      cash: const <String, String>{'isa': '4000000', 'pension': '11000000'},
      krw: '15000000',
      used: '18000000',
    );
    final DepositPlan p = _plan(s, '5000000');
    expect(
      p.allocations.map((SleeveAllocation a) => a.sleeve),
      isNot(contains(SleeveId.b)),
    );
    expect(p.warningLines, isEmpty);
    expect(p.orderDrafts, isEmpty);
  });

  test('🔴 이미 계좌에 들어온(아직 등록 안 한) 500만은 노는 돈이 아니다 — 넣기 전 계획과 같은 배분', () {
    final DepositPlan before = _plan(_state(closes: _closes(0)), '5000000');
    final DepositPlan after = _plan(
      _state(krw: '16182330', closes: _closes(5000000)),
      '5000000',
    );
    expect(_split(after), _split(before));
    expect(_split(before), <String>[
      'A|isa|1000000',
      'B|pension|2100000',
      'C|general|1900000',
    ]);
  });

  test('배분이 본 값 = 저장하는 값 — 합은 그대로 · 두 번 불러도 다시 옮기지 않는다', () {
    final WhatIfState s = _state();
    final WhatIfState seen = s.beforeDeposit(_d('5000000'));
    expect(seen.sleeveValues, <SleeveId, Decimal>{
      SleeveId.a: _d('4000000'),
      SleeveId.b: _d('8400000'),
      SleeveId.c: _d('7600000'),
    });
    expect(PlanInputs.of(seen).toJson()['sleeve_values'], <String, String>{
      'A': '4000000',
      'B': '8400000',
      'C': '7600000',
    });
    expect(seen.beforeDeposit(_d('5000000')).sleeveValues, seen.sleeveValues);
    // 원래 상태(보유 화면 · 미리보기 비중의 셈)는 바뀌지 않는다.
    expect(s.sleeveValues, accountingSleeveValuesOf(s.monthEnd!));
    expect(seen.monthEnd, same(s.monthEnd));
  });

  group('계좌 역할을 가를 수 없으면 옛 뜻(R421 IA3)', () {
    test('A 의 계좌를 모른다 · 일반과 같다 — ISA 몫만 옮기지 않고 연금은 센다', () {
      for (final String? a in <String?>[null, 'general']) {
        final WhatIfState seen = _state(
          accounts: WhatIfAccounts(
            pensionAlias: 'pension',
            generalAlias: 'general',
            sleeveAAlias: a,
          ),
        ).beforeDeposit(_d('5000000'));
        expect(seen.sleeveValues, <SleeveId, Decimal>{
          SleeveId.a: Decimal.zero,
          SleeveId.b: _d('8400000'),
          SleeveId.c: _d('11600000'),
        }, reason: '$a');
      }
    });

    test('연금과 일반이 한 계좌면 그 돈이 누구 것인지 모른다 — 옮기지 않는다', () {
      final WhatIfState s = _state(
        cash: const <String, String>{'one': '7182330', 'isa': '4000000'},
        accounts: const WhatIfAccounts(
          pensionAlias: 'one',
          generalAlias: 'one',
          sleeveAAlias: 'isa',
        ),
      );
      final WhatIfState seen = s.beforeDeposit(_d('5000000'));
      expect(seen.sleeveValues[SleeveId.b], s.sleeveValues[SleeveId.b]);
      expect(seen.sleeveValues[SleeveId.a], _d('4000000'));
    });
  });

  test('🔴 계좌마다의 현금을 모르면 옛 뜻대로 나누되 그렇게 나눴다고 말한다', () {
    final DepositPlan p = _plan(_state(cash: null), '5000000');
    expect(_split(p), _allPension);
    expect(p.warningLines, <String>[DepositPlanTexts.idleCashUnknown]);
    // 이번 입금이 이미 계좌에 들어와 있어도 모름은 모름이다.
    expect(
      _plan(
        _state(cash: null, krw: '16182330', closes: _closes(5000000)),
        '5000000',
      ).warningLines,
      <String>[DepositPlanTexts.idleCashUnknown],
    );
    // 아는 때는 말하지 않는다.
    expect(_plan(_state(), '5000000').warningLines, isEmpty);
  });

  test('🔴 실제 원화보다 많이 옮기지 않는다 — 연금 먼저, 남은 만큼만 ISA', () {
    // 장부는 연금 716만 · ISA 400만인데 계좌 합은 800만뿐이다(적지 않은 출금).
    final WhatIfState seen = _state(krw: '8000000')
        .beforeDeposit(_d('5000000'));
    expect(seen.sleeveValues, <SleeveId, Decimal>{
      SleeveId.a: _d('831050'),
      SleeveId.b: _d('8400000'),
      SleeveId.c: _d('7586620'),
    });
    // 이번 입금 500만이 이미 들어와 있으면 그 돈은 상한에 넣지 않는다(어느 계좌 것도 아니다).
    expect(
      _state(
        krw: '13000000',
        closes: _closes(5000000),
      ).beforeDeposit(_d('5000000')).sleeveValues,
      seen.sleeveValues,
    );
    // 음수 현금(장부에만 있는 모자람)은 0 으로 본다.
    final WhatIfState negative = _state(
      cash: const <String, String>{'pension': '-1', 'isa': '-5'},
    );
    expect(
      negative.beforeDeposit(_d('5000000')).sleeveValues,
      negative.sleeveValues,
    );
  });

  test('리밸런싱 미리보기의 비중은 그대로다(노는 돈은 여전히 C · 미결 506)', () {
    List<double> before(WhatIfState s) => <double>[
      for (final SleeveWeight w in previewRebalancePlan(
        s,
        WhatIfConfig.defaults,
        planned: const TradeDate('2027-03-02'),
        planId: 'pv_re_20270302_01',
      ).preview!.before)
        w.weight,
    ];
    expect(before(_state()), before(_state(cash: const <String, String>{})));
    expect(before(_state())[1], closeTo(1231050 / 20000000, 1e-9));
  });
}
