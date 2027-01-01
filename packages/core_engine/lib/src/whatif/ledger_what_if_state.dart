// 🆕 E11q2 — 원장 사실 → What-if 상태(설계 13 §8 R173 · R18 D-4 «실데이터 어댑터 = E11» · q2 · q3 공유).
//
// 🔴 순수 조립이다(조회 · 저장 0) — 원장 원문은 data_sync 가 모은다(금액 = 글자 · 01 §1-1).
// 🔴 회계 상태 = 월말 잡과 같은 함수(`monthEndStateFromLedger`) · 같은 입력 꼴(보유 · as-of 원가 종가 · 계좌 현금 · POT 현금 ·
//    연금 누계 · 회차 번호 · 국면 · 달마다 마지막 수정 종가 · 다음 세션 유무) — 보유 현황(H6-1 · `HoldingsOverviewFacts`)이
//    모은 장부를 그대로 쓴다(세 화면 + 미리보기 = 한 장부).
// 🔴 슬리브 평가액 = 미리보기 비중과 같은 회계 셈([accountingSleeveValuesOf] — A = POT 포함 · C = 원화 현금 · 채권 · 금 ·
//    재분류 파킹).
//    🆕 R432(미결 577) 계좌마다의 현금은 따로 싣는다 — 입금을 나눌 때만 쓴다(`WhatIfState.beforeDeposit`).
// 🔴 기준일 = 장부 기준일(보유 종목 마지막 원가 종가의 가장 이른 날) · 지정가 기준 = 그날 원가 종가.
// 🔴 🆕 R499(미결 733) — 연금 누계의 해는 둘이다: 추가 입금 화면 = 오늘(한국 날짜)의 해([kstYear] — 등록이 세는 해와 같다) ·
//    월말 계획 = 기준일의 해(실제 월말 작업이 판정일의 해로 센다 — 기준일과 판정일은 늘 같은 달이다). 1월 1일부터 새해 첫 마감까지만 다르다.
// 🔴 🆕 R499(미결 668) — 슬리브 A 축소 매도의 주수 = 월말 작업과 같은 함수([sleeveACapTrim]) · 같은 보유(종목마다 합).

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AsOfSource, BlockFlag;

import '../calendar/exchange_calendar.dart';
import '../ops/cash_close_trail.dart' show CashCloseTrail;
import '../ops/holdings_overview.dart'
    show HoldingPositionFact, HoldingsOverviewFacts;
import '../ops/month_end_inputs.dart' show monthEndStateFromLedger;
import '../ops/tier_b.dart' show P0sRiskCaps, sleeveACapTrim;
import '../orders/order_draft.dart'
    show AllHeldSizing, OrderTarget, P0sStrategyIds, ShareSizing;
import '../orders/reconcile.dart' show LedgerHolding;
import '../portfolio/month_end_plan.dart';
import '../signals/regime_states.dart' show DirectionState;
import 'deposit_register.dart' show LedgerCashRow, kstYear, pensionUsedInYear;
import 'rebalance_preview.dart' show accountingSleeveValuesOf;
import 'what_if_state.dart';

/// 원장 사실 → 미리보기 상태 — [facts] = 보유 현황 장부(현금 포함) · [pensionOutsideText] = 시스템 밖 연금 납입 신고(원 · 글자).
/// 귀속 · 종가 · 현금 실패 = `MonthEndInputError`(Future 에러 = «계산을 못 했다»).
/// 🆕 R477 [pensionOpeningRows] = 실전 개시 행(계획의 글에만 쓴다 · 모의 장부 = 빈 목록 — 가상 초기금은 납입이 아니다).
/// 🆕 R432 [accountCashTexts] = 계좌 별칭 → 그 계좌의 현금(원 · 글자) · null = 모른다 · [potAlias] = POT 이 서는 계좌(그 현금은 이미 A 몫).
/// 🆕 R499 [riskCaps] = 계층 B 자금 상한(null = 읽지 못했다) · [sleeveATrimDue] = 슬리브 A 축소 매도가 아직 남았다(월말 작업이 이번에 낸다).
WhatIfState whatIfStateFromLedger({
  required HoldingsOverviewFacts facts,
  required Iterable<LedgerCashRow> pensionRows,
  Iterable<LedgerCashRow> pensionOpeningRows = const <LedgerCashRow>[],
  required int monthIndex,
  required DirectionState? regimeState,
  required Map<String, List<double>> monthlyCloses,
  required bool hasNextKrSession,
  required bool hasNextUsSession,
  required String configHash,
  required List<BlockFlag> activeFlags,
  required bool recovery,
  required WhatIfAccounts accounts,
  required ExchangeCalendar krCalendar,
  String pensionOutsideText = '0',
  Set<String> unknownSymbols = const <String>{},
  CashCloseTrail? cashCloses,
  required Map<String, String>? accountCashTexts,
  required String? potAlias,
  required P0sRiskCaps? riskCaps,
  required bool sleeveATrimDue,
}) {
  final Decimal? outside = Decimal.tryParse(pensionOutsideText);
  if (outside == null || outside < Decimal.zero) {
    throw ArgumentError.value(pensionOutsideText, 'pensionOutsideText');
  }
  final String? pension = accounts.pensionAlias;
  final int year = kstYear(facts.nowUtc);
  Decimal usedIn(int y) => pension == null
      ? outside
      : pensionUsedInYear(
          pensionRows,
          pensionAlias: pension,
          year: y,
          declaredOutside: outside,
        );
  final MonthEndState st = monthEndStateFromLedger(
    holdings: <LedgerHolding>[
      for (final HoldingPositionFact p in facts.positions)
        if (p.quantity > 0) LedgerHolding(p.strategyId, p.symbol, p.quantity),
    ],
    closes: facts.closes,
    cashKrw: facts.cashKrw,
    potCash: facts.potCash,
    reservedKrw: facts.reservedKrw ?? Decimal.zero,
    pensionUsedThisYear: usedIn(
      int.parse(facts.closeDate.yyyyMmDd.substring(0, 4)),
    ),
    monthIndex: monthIndex,
    regimeState: regimeState,
    monthlyCloses: monthlyCloses,
    hasNextKrSession: hasNextKrSession,
    hasNextUsSession: hasNextUsSession,
    config: facts.config.monthEnd,
    parkingSymbol: facts.config.parkingSymbol,
  );
  return WhatIfState(
    asOfTradeDate: facts.closeDate,
    configHash: configHash,
    activeFlags: activeFlags,
    recovery: recovery,
    accounts: accounts,
    pensionUsedThisYear: usedIn(year),
    // 누계와 같은 자(그해 · 연금 계좌만)로 잰다 — 누계에는 더하지 않는다.
    pensionOpeningThisYear: pension == null
        ? null
        : pensionUsedInYear(
            pensionOpeningRows,
            pensionAlias: pension,
            year: year,
            declaredOutside: Decimal.zero,
          ),
    observedAt: facts.nowUtc.toUtc(),
    source: AsOfSource.localSqlite,
    sleeveValues: accountingSleeveValuesOf(st),
    prices: facts.closes,
    unknownSymbols: unknownSymbols,
    monthEnd: st,
    krCalendar: krCalendar,
    cashCloses: cashCloses,
    accountCash: accountCashTexts == null
        ? null
        : <String, Decimal>{
            for (final MapEntry<String, String> e in accountCashTexts.entries)
              e.key:
                  _won(e.value) -
                  (e.key == potAlias ? facts.potCash : Decimal.zero),
          },
    riskCaps: riskCaps,
    sleeveATrims: riskCaps == null || !sleeveATrimDue
        ? const <(String, int)>[]
        : _sleeveATrims(facts, riskCaps.a),
  );
}

/// 슬리브 A 축소 매도(종목, 주) — 전량 축소 = 가진 주 전부.
List<(String, int)> _sleeveATrims(HoldingsOverviewFacts facts, double capA) {
  final Map<String, int> held = <String, int>{};
  for (final HoldingPositionFact p in facts.positions) {
    if (p.strategyId != P0sStrategyIds.sleeveA) continue;
    held[p.symbol] = (held[p.symbol] ?? 0) + p.quantity;
  }
  return <(String, int)>[
    for (final String s in held.keys.toList()..sort())
      if (sleeveACapTrim(
            symbol: s,
            heldShares: held[s]!,
            capA: capA,
            judgmentDate: facts.closeDate,
          )
          case final OrderTarget t)
        (
          s,
          switch (t.sizing) {
            ShareSizing(:final int shares) => shares,
            AllHeldSizing() => held[s]!,
            _ => throw StateError('슬리브 A 축소 매도의 수량 꼴이 다르다'),
          },
        ),
  ];
}

Decimal _won(String text) =>
    Decimal.tryParse(text) ??
    (throw ArgumentError.value(text, 'accountCashTexts'));
