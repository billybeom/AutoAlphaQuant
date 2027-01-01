// 🆕 R499(설계 01 §8 미결 733) — 추가 입금 화면의 «올해»는 오늘(한국 날짜)의 해다: 연금 납입 누계 · 개시 금액 · 마감까지 남은 날.
//
// 🔴 까닭: 등록은 명령을 받은 시각의 한국 연도로 한도를 센다. 화면이 마지막 마감일의 해로 세면 1월 1일부터 새해 첫 마감이 들어올 때까지
//    지난해 누계를 «올해»로 보여 주고, 새해 한도가 비어 있는데도 연금 몫을 줄이거나 뺀다.
// 🔵 잡는 것: 12-31 저녁 · 1월 1일 0시 30분 · 새해 첫 거래일 아침 · 그날 저녁(새 마감이 들어온 뒤)에 ① 화면의 해 = 등록이 세는 해
//    ② 남은 날 = 오늘부터 ③ 월말 계획의 누계는 실제 월말 작업처럼 판정하는 달의 해 그대로(R499 가 바꾸지 않는다).

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

Decimal _d(String s) => Decimal.parse(s);

LedgerCashRow _pension(String amount, DateTime at) => LedgerCashRow(
  kind: CashFlowKind.deposit,
  accountAlias: 'pension',
  amount: _d(amount),
  tradeDate: const TradeDate('2027-06-01'),
  recordedAt: at,
);

WhatIfState _state(String closeDate, DateTime nowUtc) => whatIfStateFromLedger(
  facts: HoldingsOverviewFacts(
    positions: const <HoldingPositionFact>[],
    closes: <String, Decimal>{'214980': _d('10450')},
    closeDate: TradeDate(closeDate),
    cashKrw: _d('20000000'),
    potCash: Decimal.zero,
    config: WhatIfConfig.defaults,
    accountAliasOf: (String s) => s,
    bTranches: const <String, int?>{},
    nextTrancheDate: null,
    integrityHidden: false,
    reconSuspect: false,
    hasBody: (String _) => false,
    nowUtc: nowUtc,
    fillCounts: const <(String, String), int>{},
  ),
  // 2027년에 한도를 다 썼다.
  pensionRows: <LedgerCashRow>[
    _pension('18000000', DateTime.utc(2027, 6, 1, 3)),
  ],
  pensionOpeningRows: <LedgerCashRow>[
    _pension('8400000', DateTime.utc(2027, 1, 25, 7)),
  ],
  monthIndex: 12,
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
  accountCashTexts: const <String, String>{
    'isa': '4000000',
    'pension': '8400000',
    'general': '7600000',
  },
  potAlias: 'isa',
  riskCaps: P0sRiskCaps.full,
  sleeveATrimDue: false,
);

void main() {
  // (이름, 마지막 마감일, 지금(UTC), 화면의 해, 마감까지 남은 날)
  final List<(String, String, DateTime, int, int)> moments =
      <(String, String, DateTime, int, int)>[
        ('12-31 저녁', '2027-12-30', DateTime.utc(2027, 12, 31, 10), 2027, 0),
        (
          '1월 1일 0시 30분',
          '2027-12-30',
          DateTime.utc(2027, 12, 31, 15, 30),
          2028,
          365, // 2028년은 윤년
        ),
        ('새해 첫 거래일 아침', '2027-12-30', DateTime.utc(2028, 1, 2, 23), 2028, 363),
        ('새해 첫 거래일 저녁', '2028-01-03', DateTime.utc(2028, 1, 3, 10), 2028, 363),
      ];

  for (final (String name, String close, DateTime now, int year, int days)
      in moments) {
    test('🔴 $name — 누계 · 개시 금액 · 남은 날이 모두 $year년 것이다', () {
      final WhatIfState s = _state(close, now);
      final bool old = year == 2027;
      expect(kstYear(now), year, reason: '등록이 세는 해');
      expect(s.pensionUsedThisYear, old ? _d('18000000') : Decimal.zero);
      expect(s.pensionOpeningThisYear, old ? _d('8400000') : Decimal.zero);

      final DepositPlan p = simulateDepositPreview(
        s,
        '10000000',
        WhatIfConfig.defaults,
        planId: 'pl_20280101_01',
        computedAt: now,
      ).plan!;
      expect(
        p.pensionLimit!.annualLimitText,
        old
            ? '올해 연금 합산 납입한도 1,800만원을 모두 썼습니다.'
            : '올해 연금 합산 납입한도 1,800만원 가운데 420만원을 썼습니다(이번 입금 포함).',
      );
      expect(p.pensionLimit!.deadlineText, contains('까지 $days일 남았습니다'));
      expect(
        p.warningLines.contains(DepositPlanTexts.quotaExhausted),
        old,
        reason: '새해 한도가 비었는데 «채우지 못합니다»라고 하지 않는다',
      );
    });
  }

  test('월말 계획이 보는 누계는 판정하는 달의 해 그대로 — 실제 월말 작업과 같은 자', () {
    // 새해 첫 거래일 아침의 미리보기 = 12-30 판정 회차(그날 집행). 월말 작업은 판정일의 해로 센다.
    expect(
      _state(
        '2027-12-30',
        DateTime.utc(2028, 1, 2, 23),
      ).monthEnd!.pensionUsedThisYear,
      _d('18000000'),
    );
    expect(
      _state(
        '2028-01-03',
        DateTime.utc(2028, 1, 3, 10),
      ).monthEnd!.pensionUsedThisYear,
      Decimal.zero,
    );
  });
}
