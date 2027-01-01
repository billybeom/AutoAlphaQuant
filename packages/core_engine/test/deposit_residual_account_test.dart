// 🆕 R499(설계 01 §8 미결 732) — 추가 입금 화면이 «어느 계좌에 얼마»를 빠짐없이 말한다: 슬리브 몫의 줄 + 남은 돈의 줄 = 등록이 장부에 적는 계좌별 금액.
//
// 🔴 까닭: 발주자는 화면이 말한 대로 계좌마다 송금한다. 연금 납입한도에 일부만 들어갈 때 남은 돈의 줄에 계좌가 없으면 다른 계좌에 넣을 수 있고,
//    장부는 일반 계좌로 적으므로 다음 날 잔고 대조가 어긋나 주문이 멈춘다.
// 🔵 잡는 것: ① 남은 돈의 줄에 계좌 이름과 까닭 ② 계좌 설정 · 표시 이름 · 남은 한도 · 금액 · 이미 있는 돈의 모든 짝에서 화면의 계좌별 합 =
//    `depositAccountSplit`(등록이 쓰는 그 함수) ③ 한도 때문이 아닌 1원(원 미만 버림)에는 한도 까닭을 붙이지 않는다 ④ 배분 숫자는 그대로.

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

Decimal _d(String s) => Decimal.parse(s);

const Map<String, String> _labels = <String, String>{
  'isa': 'ISA',
  'pension': '연금저축',
  'general': '일반 위탁',
};

/// 실린 자산 `p0s_human.json` 과 같은 대응(R153 D1).
const WhatIfAccounts _three = WhatIfAccounts(
  pensionAlias: 'pension',
  generalAlias: 'general',
  sleeveAAlias: 'isa',
  labels: _labels,
);

WhatIfState _state({
  WhatIfAccounts accounts = _three,
  String a = '4000000',
  String b = '8400000',
  String c = '7600000',
  String used = '0',
}) => WhatIfState(
  asOfTradeDate: const TradeDate('2027-06-01'),
  configHash: 'cfg_t',
  activeFlags: const <BlockFlag>[],
  recovery: false,
  accounts: accounts,
  pensionUsedThisYear: _d(used),
  observedAt: DateTime.utc(2027, 6, 1, 9),
  source: AsOfSource.localSqlite,
  sleeveValues: <SleeveId, Decimal>{
    SleeveId.a: _d(a),
    SleeveId.b: _d(b),
    SleeveId.c: _d(c),
  },
  prices: <String, Decimal>{'214980': _d('10450')},
);

DepositPlan _plan(WhatIfState s, String amount) => simulateDepositPreview(
  s,
  amount,
  WhatIfConfig.defaults,
  planId: 'pl_20270601_01',
  computedAt: DateTime.utc(2027, 6, 1, 10),
).plan!;

/// 화면이 부르는 계좌 이름(표시 이름이 없으면 별칭이 그대로 그려진다).
String _shownName(WhatIfAccounts a, String alias) => a.labels[alias] ?? alias;

/// 화면이 말하는 계좌별 금액 — 슬리브 줄의 계좌 + 남은 돈의 줄에 적힌 계좌. 남은 돈의 줄이 계좌를 말하지 않으면 '?'.
Map<String, Decimal> _screen(DepositPlan p, WhatIfAccounts acc) {
  final Map<String, Decimal> out = <String, Decimal>{};
  void add(String k, Decimal v) => out[k] = (out[k] ?? Decimal.zero) + v;
  for (final SleeveAllocation x in p.allocations) {
    add(x.accountLabel ?? x.accountAlias!, x.amount);
  }
  final String? line = p.residualKrwCashText;
  if (line != null) {
    expect(line, startsWith(wonText(p.residualKrwCash)));
    final String general = _shownName(acc, acc.generalAlias!);
    final bool named = acc.labels.containsKey(acc.generalAlias)
        ? line.contains('$general 계좌에')
        : line.contains('일반 계좌에');
    add(named ? general : '?', p.residualKrwCash);
  }
  return out;
}

/// 등록이 장부에 적을 계좌별 금액(화면 이름으로).
Map<String, Decimal> _ledger(WhatIfState s, DepositPlan p) {
  final Map<String, Decimal> out = <String, Decimal>{};
  for (final DepositAccountAmount a in depositAccountSplit(
    DepositPlanSnapshot(plan: p, inputs: PlanInputs.of(s)),
  )) {
    final String k = _shownName(s.accounts, a.accountAlias!);
    out[k] = (out[k] ?? Decimal.zero) + a.amount;
  }
  return out;
}

void main() {
  test('🔴 연금 몫이 한도에 일부만 들어간다 — 못 들어간 240만 원의 줄이 일반 계좌와 까닭을 말한다', () {
    // 이미 2,000만(목표대로) · 올해 연금 1,200만 · 2,000만 더: A 400 · B 840 가운데 한도 600 · C 760 → 남는 240만.
    final WhatIfState s = _state(used: '12000000');
    final DepositPlan p = _plan(s, '20000000');
    expect(
      <String>[
        for (final SleeveAllocation a in p.allocations)
          '${a.sleeve.wire}|${a.accountAlias}|${a.amount}',
      ],
      <String>['A|isa|4000000', 'B|pension|6000000', 'C|general|7600000'],
    );
    expect(p.residualKrwCash, _d('2400000'));
    expect(p.residualKrwCashText, contains('일반 위탁 계좌에'));
    expect(p.residualKrwCashText, contains('연금 납입한도'));
    expect(_ledger(s, p)['일반 위탁'], _d('10000000'), reason: 'C 760 + 남은 240');
    expect(p.warningLines, isEmpty, reason: '경고 줄은 B 가 통째로 빠질 때만(그대로)');
  });

  test('한도를 이미 다 썼을 때도 남은 돈의 줄이 계좌를 말한다', () {
    final WhatIfState s = _state(used: '18000000');
    final DepositPlan p = _plan(s, '20000000');
    expect(p.residualKrwCash, _d('8400000'));
    expect(p.residualKrwCashText, contains('일반 위탁 계좌에'));
    expect(p.residualKrwCashText, contains('연금 납입한도'));
  });

  test('🔴 원 미만을 버려 남은 1원 — 계좌는 말하고, 한도 때문이라고는 하지 않는다', () {
    final DepositPlan p = _plan(
      _state(a: '1000001', b: '0', c: '0'),
      '1000003',
    );
    expect(p.residualKrwCash, Decimal.one);
    expect(p.residualKrwCashText, contains('일반 위탁 계좌에 더 넣습니다'));
    expect(p.residualKrwCashText, isNot(contains('한도')));
  });

  test('못 들어간 연금 몫을 C 가 다 받으면 남은 돈의 줄이 없다', () {
    final DepositPlan p = _plan(
      _state(a: '18000000', b: '1000000', c: '1000000', used: '17999998'),
      '1000003',
    );
    expect(p.allocations.map((SleeveAllocation a) => a.amount), <Decimal>[
      Decimal.fromInt(2),
      _d('1000001'),
    ]);
    expect(p.residualKrwCash, Decimal.zero);
    expect(p.residualKrwCashText, isNull);
  });

  test('일반 계좌로 가는 줄이 위에 없으면 «더»라고 하지 않는다 · 일반 계좌를 모르면 계좌를 지어내지 않는다', () {
    // A 는 ISA 로 가고 C 는 넘친다 — 일반 계좌로 가는 것은 남은 돈뿐이다.
    final DepositPlan only = _plan(
      _state(a: '2000000', b: '4000000', c: '14000000', used: '18000000'),
      '10000000',
    );
    expect(only.allocations.single.accountAlias, 'isa');
    expect(only.residualKrwCashText, contains('일반 위탁 계좌에 넣습니다'));
    final DepositPlan unknown = _plan(
      _state(
        accounts: const WhatIfAccounts(
          pensionAlias: 'pension',
          generalAlias: null,
          sleeveAAlias: 'isa',
        ),
        used: '18000000',
      ),
      '20000000',
    );
    expect(unknown.residualKrwCashText, isNot(contains('계좌')));
  });

  test('🔴 모든 짝에서 화면이 말한 계좌별 금액 = 장부가 적는 계좌별 금액', () {
    const List<WhatIfAccounts> accounts = <WhatIfAccounts>[
      _three,
      // 표시 이름 없음.
      WhatIfAccounts(
        pensionAlias: 'pension',
        generalAlias: 'general',
        sleeveAAlias: 'isa',
      ),
      // 두 계좌(A = C 의 계좌) · A 의 계좌를 모른다 · A 의 계좌가 연금.
      WhatIfAccounts(
        pensionAlias: 'pension',
        generalAlias: 'general',
        sleeveAAlias: 'general',
        labels: _labels,
      ),
      WhatIfAccounts(
        pensionAlias: 'pension',
        generalAlias: 'general',
        labels: _labels,
      ),
      WhatIfAccounts(
        pensionAlias: 'pension',
        generalAlias: 'general',
        sleeveAAlias: 'pension',
        labels: _labels,
      ),
    ];
    const List<(String, String, String)> held = <(String, String, String)>[
      ('4000000', '8400000', '7600000'), // 목표대로
      ('0', '0', '20000000'), // 전부 C
      ('9000000', '1000000', '10000000'), // A 가 넘친다
      ('0', '15000000', '5000000'), // B 가 넘친다
      ('1000001.5', '3.25', '7'), // 원 미만
    ];
    int partial = 0, exhausted = 0, none = 0;
    for (final WhatIfAccounts acc in accounts) {
      for (final (String a, String b, String c) in held) {
        for (final String used in <String>[
          '0',
          '12000000',
          '17999999',
          '18000000',
          '19000000',
        ]) {
          for (final String amount in <String>[
            '1',
            '90001',
            '1000003',
            '20000000',
            '60000000',
          ]) {
            final WhatIfState s = _state(
              accounts: acc,
              a: a,
              b: b,
              c: c,
              used: used,
            );
            final DepositPlan p = _plan(s, amount);
            final String why =
                '${acc.sleeveAAlias} · $a/$b/$c · 누계 $used · 입금 $amount · ${p.residualKrwCashText}';
            expect(_screen(p, acc), _ledger(s, p), reason: why);
            if (p.residualKrwCash == Decimal.zero) {
              none++;
            } else if (p.pensionLimitConsumed > _d(used)) {
              partial++;
            } else {
              exhausted++;
            }
          }
        }
      }
    }
    expect(<int>[partial, exhausted, none], everyElement(greaterThan(10)));
  });
}
