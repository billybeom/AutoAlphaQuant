// 🆕 R421(설계 01 §8 미결 555) — 입금 계획의 세 번째 계좌 역할 ISA(R153 D1 «A · POT = ISA» · D4 ⓐ).
//
// 🔴 주문은 계좌마다 그 계좌의 현금 안에서만 산다 → A 몫을 일반 계좌로 안내 · 기록하면 10월 말 A 를 살 때 ISA 현금이 모자란다.
// 🔵 잡는 것: ① A 몫 = ISA · B = 연금 · C 와 원화 대기 = 일반(안내 = 기록) · 합 = 입금액 ② 두 계좌 설정(A = C) · A 계좌를 모를 때 = 옛 결과 그대로
//    ③ A 의 계좌가 연금이면 옛 뜻(일반) — 연금 납입 한도 셈은 B 몫만 본다 ④ 입력 원값 JSON v2 왕복 · v1 = ISA 없음 ⑤ 연금 한도 소진 제안 글이
//    돈이 가는 계좌를 말한다 ⑥ 리밸런싱 초안의 POT 줄 = ISA ⑦ 현금 줄 셋의 날짜(R414)가 제 계좌에 붙는다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:test/test.dart';

Decimal _d(String s) => Decimal.parse(s);

const WhatIfAccounts _three = WhatIfAccounts(
  pensionAlias: '연금저축',
  generalAlias: '일반',
  sleeveAAlias: 'ISA',
);

/// 옛 상태(A 의 계좌를 모른다).
const WhatIfAccounts _legacy = WhatIfAccounts(
  pensionAlias: '연금저축',
  generalAlias: '일반',
);

final ExchangeCalendar _kr = ExchangeCalendar(
  market: Market.kr,
  sessions: const <TradeDate>[
    TradeDate('2026-08-31'),
    TradeDate('2026-09-01'),
    TradeDate('2026-09-02'),
    TradeDate('2026-09-03'),
  ],
  coverageStart: const TradeDate('2026-08-31'),
  coverageEnd: const TradeDate('2026-09-03'),
);

/// 목표 비중(A 20 · B 42 · C 38) 그대로인 2,000만 원 — 입금이 세 슬리브로 나뉜다.
WhatIfState _state({
  WhatIfAccounts accounts = _three,
  String used = '0',
  String a = '4000000',
  String c = '7600000',
  MonthEndState? monthEnd,
}) => WhatIfState(
  asOfTradeDate: const TradeDate('2026-08-31'),
  configHash: 'cfg_test',
  activeFlags: const <BlockFlag>[],
  recovery: false,
  accounts: accounts,
  pensionUsedThisYear: _d(used),
  observedAt: DateTime.utc(2026, 8, 31, 9),
  source: AsOfSource.localSqlite,
  sleeveValues: <SleeveId, Decimal>{
    SleeveId.a: _d(a),
    SleeveId.b: _d('8400000'),
    SleeveId.c: _d(c),
  },
  prices: <String, Decimal>{
    '214980': _d('104235'),
    '133690': _d('16380'),
    '411060': _d('8940'),
    '0085P0': _d('10250'),
  },
  krCalendar: _kr,
  monthEnd: monthEnd,
);

DepositPlan _plan(WhatIfState s) => simulateDepositPreview(
  s,
  '1000000',
  WhatIfConfig.defaults,
  planId: 'pl_20260901_01',
  computedAt: DateTime.utc(2026, 8, 31, 21, 5),
).plan!;

DepositPlanSnapshot _snap(WhatIfState s) =>
    DepositPlanSnapshot(plan: _plan(s), inputs: PlanInputs.of(s));

List<String> _shown(DepositPlan p) => <String>[
  for (final SleeveAllocation a in p.allocations)
    '${a.sleeve.wire}|${a.accountAlias}|${a.amount}',
];

List<String> _split(DepositPlanSnapshot s) => <String>[
  for (final DepositAccountAmount a in depositAccountSplit(s))
    '${a.role.suffix}|${a.accountAlias}|${a.amount}',
];

void main() {
  test('🔴 안내 = 기록 — A 몫 ISA · B 몫 연금 · C 몫 일반 · 합 = 입금액 · C-38 통과', () {
    final DepositPlanSnapshot s = _snap(_state());
    expect(_shown(s.plan), <String>[
      'A|ISA|200000',
      'B|연금저축|420000',
      'C|일반|380000',
    ]);
    expect(_split(s), <String>[
      'PENSION|연금저축|420000',
      'ISA|ISA|200000',
      'GENERAL|일반|380000',
    ]);
    final DepositLedgerEntry e = depositLedgerEntry(
      s,
      const TradeDate('2026-09-01'),
    );
    expect(e.cash.map((DepositCashRow r) => r.flowId), <String>[
      'DEP-pl_20260901_01-PENSION',
      'DEP-pl_20260901_01-ISA',
      'DEP-pl_20260901_01-GENERAL',
    ]);
    expect(
      e.cash.fold(Decimal.zero, (Decimal t, DepositCashRow r) => t + r.amount),
      s.plan.depositAmount,
    );
    expect(e.reason, contains('연금저축 42만원 · ISA 20만원 · 일반 38만원'));
    expect(
      depositPlanViolations(
        'isa',
        s.plan,
        pensionAliases: const <String>{'연금저축'},
        allAliases: const <String>{'연금저축', 'ISA', '일반'},
      ),
      isEmpty,
    );
  });

  test('🔴 R425(미결 557) 계좌 이름 = 사람 설정의 표시 이름 · 별칭과 장부는 그대로 · 모르는 이름 = 빈 칸', () {
    WhatIfAccounts of(Map<String, String> labels) => WhatIfAccounts(
      pensionAlias: 'pension',
      generalAlias: 'general',
      sleeveAAlias: 'isa',
      labels: labels,
    );
    List<String> named(DepositPlan p) => <String>[
      for (final SleeveAllocation a in p.allocations)
        '${a.sleeve.wire}|${a.accountAlias}|${a.accountLabel}',
      for (final OrderDraft o in p.orderDrafts)
        '주문|${o.accountAlias}|${o.accountLabel}',
    ];

    final DepositPlanSnapshot s = _snap(
      _state(
        accounts: of(const <String, String>{
          'isa': 'ISA',
          'pension': '연금저축',
          'general': '일반 위탁',
        }),
      ),
    );
    expect(named(s.plan), <String>[
      'A|isa|ISA',
      'B|pension|연금저축',
      'C|general|일반 위탁',
      '주문|pension|연금저축',
    ]);
    expect(_split(s), <String>[
      'PENSION|pension|420000',
      'ISA|isa|200000',
      'GENERAL|general|380000',
    ], reason: '장부에 적는 계좌는 별칭이다');
    expect(s.inputs.toJson()['accounts'], <String, Object?>{
      'pension': 'pension',
      'general': 'general',
      'isa': 'isa',
    }, reason: '입력 원값의 꼴(v2)은 그대로다');
    expect(DepositPlan.fromJson(s.plan.toJson()), s.plan);

    expect(
      named(_plan(_state(accounts: of(const <String, String>{'isa': 'ISA'})))),
      <String>[
        'A|isa|ISA',
        'B|pension|null',
        'C|general|null',
        '주문|pension|null',
      ],
    );
  });

  test('표본의 한도 소진 글 = 엔진 글(까닭 · 제안 · 초안 없음)', () {
    DepositPlan of(String path) {
      final Map<String, Object?> env = jsonDecode(
        File('../domain_contracts/fixtures/$path').readAsStringSync(),
      ) as Map<String, Object?>;
      return DepositPreviewResult.fromJson(
        (env['rows']! as List<Object?>).single! as Map<String, Object?>,
      ).plan!;
    }

    final DepositPlan both = of(FixturePaths.m7M7DepositPlanLimit);
    final DepositPlan isa = of(FixturePaths.m7DepositPlanLimitIsa);
    expect(
      both.allocations.map((SleeveAllocation a) => a.routingReasonText),
      <String>[DepositPlanTexts.routingA, DepositPlanTexts.routingC],
    );
    expect(isa.allocations.single.routingReasonText, DepositPlanTexts.routingA);
    expect(
      <String?>[
        for (final DepositPlan p in <DepositPlan>[both, isa])
          p.pensionLimit!.suggestionText,
      ],
      <String>[
        DepositPlanTexts.suggestionIsaAndGeneral,
        DepositPlanTexts.suggestionIsa,
      ],
    );
    for (final DepositPlan p in <DepositPlan>[both, isa]) {
      expect(p.ordersEmptyText, DepositPlanTexts.ordersEmpty);
      expect(p.warningLines, <String>[DepositPlanTexts.quotaExhausted]);
    }
  });

  test('🔴 원화 대기(잔여)는 일반 계좌 그대로 — A 부족분만 ISA', () {
    // 총 2,140만 + 100만 = 2,240만 → A 목표 448만 − 400만 = 48만 · C 목표 851.2만 < 900만 → 잔여 52만(연금 한도는 다 썼다).
    final DepositPlanSnapshot s = _snap(_state(c: '9000000', used: '18000000'));
    expect(_shown(s.plan), <String>['A|ISA|480000']);
    expect(s.plan.residualKrwCash, _d('520000'));
    expect(_split(s), <String>['ISA|ISA|480000', 'GENERAL|일반|520000']);
  });

  test('🔴 두 계좌 설정(A = C) · A 의 계좌를 모를 때 — 계획 · 기록이 옛 결과와 글자까지 같다', () {
    final DepositPlanSnapshot old = _snap(_state(accounts: _legacy));
    expect(_shown(old.plan), <String>[
      'A|일반|200000',
      'B|연금저축|420000',
      'C|일반|380000',
    ]);
    expect(_split(old), <String>['PENSION|연금저축|420000', 'GENERAL|일반|580000']);
    final DepositPlanSnapshot same = _snap(
      _state(
        accounts: const WhatIfAccounts(
          pensionAlias: '연금저축',
          generalAlias: '일반',
          sleeveAAlias: '일반',
        ),
      ),
    );
    expect(same.plan.toJson(), old.plan.toJson());
    expect(same.inputs.toJson(), old.inputs.toJson());
    expect(_split(same), _split(old));
  });

  test('A 의 계좌가 연금이면 옛 뜻(일반) — 한도 셈(B 몫만)을 몰래 넘지 않는다', () {
    final DepositPlanSnapshot s = _snap(
      _state(
        accounts: const WhatIfAccounts(
          pensionAlias: '연금저축',
          generalAlias: '일반',
          sleeveAAlias: '연금저축',
        ),
      ),
    );
    expect(_split(s), <String>['PENSION|연금저축|420000', 'GENERAL|일반|580000']);
  });

  group('입력 원값 JSON', () {
    test('v2 — ISA 칸 · 왕복', () {
      final Map<String, Object?> j = PlanInputs.of(_state()).toJson();
      expect(j['v'], 2);
      expect(j['accounts'], <String, Object?>{
        'pension': '연금저축',
        'general': '일반',
        'isa': 'ISA',
      });
      final PlanInputs back = PlanInputs.fromJson(j);
      expect(back.isaAlias, 'ISA');
      expect(back.toJson(), j);
    });

    test('🔴 v1(이미 저장된 계획) = ISA 없음 — 읽고, 옛 뜻(A 몫도 일반)대로 나눈다', () {
      final Map<String, Object?> v1 =
          PlanInputs.of(_state(accounts: _legacy)).toJson()
            ..['v'] = 1
            ..['accounts'] = <String, Object?>{
              'pension': '연금저축',
              'general': '일반',
            };
      final PlanInputs i = PlanInputs.fromJson(v1);
      expect(
        (i.pensionAlias, i.generalAlias, i.isaAlias),
        ('연금저축', '일반', null),
      );
      expect(
        _split(
          DepositPlanSnapshot(
            plan: _plan(_state(accounts: _legacy)),
            inputs: i,
          ),
        ),
        <String>['PENSION|연금저축|420000', 'GENERAL|일반|580000'],
      );
    });

    test('모르는 판(3 · 0 · 없음)은 읽지 않는다', () {
      for (final Object? v in <Object?>[3, 0, null]) {
        final Map<String, Object?> j = PlanInputs.of(_state()).toJson()
          ..['v'] = v;
        expect(
          () => PlanInputs.fromJson(j),
          throwsA(isA<FormatException>()),
          reason: '$v',
        );
      }
    });
  });

  test('🔴 연금 한도 소진 제안 — 돈이 실제로 가는 계좌를 말한다(ISA · 둘 다 · 일반만)', () {
    String? suggestion(WhatIfState s) => _plan(s).pensionLimit!.suggestionText;
    // A 부족 20만 · C 부족 38만 · 나머지 대기 → 둘 다.
    expect(
      suggestion(_state(used: '18000000')),
      '이번 입금액은 ISA와 일반 계좌에 나누어 넣는 것을 제안합니다.',
    );
    // A 부족이 입금보다 크고 C 는 목표를 넘었다 → ISA 만.
    expect(
      suggestion(_state(used: '18000000', a: '0', c: '30000000')),
      '이번 입금액은 ISA에 넣는 것을 제안합니다.',
    );
    // A 가 목표를 넘었다 → 일반만(옛 문장).
    expect(
      suggestion(_state(used: '18000000', a: '9000000')),
      DepositPlanTexts.suggestionGeneral,
    );
    // 두 계좌 설정 = 옛 문장.
    expect(
      suggestion(_state(used: '18000000', accounts: _legacy)),
      DepositPlanTexts.suggestionGeneral,
    );
    // 한도가 남아 있으면 제안 없음.
    expect(suggestion(_state()), isNull);
  });

  test('🔴 리밸런싱 초안의 POT 줄 = ISA(R153 D1) · ISA 가 따로 없으면 옛 자리(연금)', () {
    final MonthEndState me = MonthEndState(
      totalEquity: _d('100000000'),
      bAssets: <String, Decimal?>{
        '133690': Decimal.zero,
        '411060': Decimal.zero,
      },
      bParking: _d('42000000'),
      bParkingReclassified: Decimal.zero,
      krwCash: _d('5300000'),
      reservedKrw: Decimal.zero,
      cBond: _d('24700000'),
      cGold: _d('8000000'),
      potCash: _d('10000000'),
      potAssets: <String, Decimal?>{
        '133690': Decimal.zero,
        '411060': Decimal.zero,
      },
      pensionUsedThisYear: Decimal.zero,
      monthIndex: 12,
      regimeState: DirectionState.neutral,
      monthlyCloses: <String, List<double>>{
        for (final String t in <String>['133690', '411060'])
          t: <double>[for (int k = 1; k <= 12; k++) 100.0 + k],
      },
      hasNextKrSession: true,
      hasNextUsSession: true,
    );
    Map<SleeveId, Set<String>> accountsOf(WhatIfAccounts a) {
      final RebalancePreview p = previewRebalancePlan(
        _state(accounts: a, monthEnd: me),
        WhatIfConfig.defaults,
        planned: const TradeDate('2026-09-01'),
        planId: 'pv_re_20260901_01',
      ).preview!;
      final Map<SleeveId, Set<String>> out = <SleeveId, Set<String>>{};
      for (final OrderDraft o in p.orderDrafts) {
        (out[o.sleeve] ??= <String>{}).add(
          a.labels.isEmpty ? o.accountAlias : '${o.accountLabel}',
        );
      }
      return out;
    }

    expect(accountsOf(_three)[SleeveId.pot], <String>{'ISA'});
    expect(accountsOf(_three)[SleeveId.b], <String>{'연금저축'});
    expect(accountsOf(_legacy)[SleeveId.pot], <String>{'연금저축'});
    // 🆕 R425(미결 557) — 초안에도 표시 이름.
    final Map<SleeveId, Set<String>> named = accountsOf(
      const WhatIfAccounts(
        pensionAlias: 'pension',
        generalAlias: 'general',
        sleeveAAlias: 'isa',
        labels: <String, String>{'isa': 'ISA', 'pension': '연금저축'},
      ),
    );
    expect(named[SleeveId.pot], <String>{'ISA'});
    expect(named[SleeveId.b], <String>{'연금저축'});
  });

  test('현금 줄 셋의 날짜(R414) — 계좌마다 다른 날 들어온 돈이 제 계좌 줄에 붙는다', () {
    final DepositLedgerEntry e = depositLedgerEntry(
      _snap(_state()),
      const TradeDate('2026-09-03'),
      cashDates: const <TradeDate>[
        TradeDate('2026-08-31'),
        TradeDate('2026-09-01'),
        TradeDate('2026-09-02'),
      ],
    );
    expect(
      <String?, String>{
        for (final DepositCashRow r in e.cash)
          r.accountAlias: e.cashDateOf(r).yyyyMmDd,
      },
      <String?, String>{
        '연금저축': '2026-08-31',
        'ISA': '2026-09-01',
        '일반': '2026-09-02',
      },
    );
  });
}
