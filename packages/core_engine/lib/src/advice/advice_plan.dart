// 🆕 R493 — 투자 안내(X7) 한 건의 규칙: 종류 · 유효기한 · 가격 폭 · 글자. 이 회차의 범위 = 앱 안 모의(`simInternal × advisory`).
//
// 🔴 안내는 주문 의도의 자식이다(04 §3-1 ② · 01 §10-4) — 얼마를 사고팔지는 자동 매매와 같은 순서기가 정하고, 여기서는 사람에게 건넬 꼴만 만든다.
// 🔴 유효기한 = 거래일 달력(01 §10-4): 파는 결정 = 그날 · 계절 진입 = 다음 거래일 · 그 밖 = 두 거래일 뒤.
// 🔴 못 따른 안내는 다시 내지 않는다 — 다음 계획이 그때의 장부로 다시 계산한다(이중 매수 방어).

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AdviceKind, OrderSide, SleeveId, TradeDate;

import '../calendar/exchange_calendar.dart' show ExchangeCalendar;
import '../decimal_rules.dart' show divide, multiply, promoteRatio;
import '../orders/carry_over.dart' show logicalIdOf;
import '../orders/order_draft.dart'
    show AllHeldSizing, AmountSizing, OrderTarget, P0sStrategyIds, ShareSizing;
import '../orders/order_ports.dart' show IntentRow;
import '../whatif/what_if_text.dart' show commaWonText;

/// 🆕 R506 계획의 대상들([targets] = 한 종목 · 한 전략)이 사거나 팔려던 수량 — 순서기가 가진 돈에 맞춰 줄이기 **전**의 값이다
/// (`buildOrderDrafts` 와 같은 내림). 방향이 섞였거나 금액 · 수량으로 정하지 않았으면 null.
int? advicePlannedShares(
  Iterable<OrderTarget> targets, {
  required OrderSide side,
  required Decimal limitPrice,
  required double buyCostRate,
}) {
  final Decimal unit = side == OrderSide.buy
      ? multiply(limitPrice, Decimal.one + promoteRatio(buyCostRate))
      : limitPrice;
  int? n;
  for (final OrderTarget t in targets) {
    if (t.side != side) return null;
    switch (t.sizing) {
      case AmountSizing(:final Decimal krw):
        n = (n ?? 0) + divide(krw, unit).floor().toBigInt().toInt();
      case ShareSizing(:final int shares):
        n = (n ?? 0) + shares;
      case AllHeldSizing():
        return null;
    }
  }
  return n;
}

/// 안내 한 건의 까닭(코드 · 글자).
typedef AdviceWhy = ({String code, String label});

/// 새 안내 한 건(저장할 값).
class AdviceDraft {
  /// 만든다.
  const AdviceDraft({
    required this.adviceId,
    required this.intentId,
    required this.decisionId,
    required this.tradeDate,
    required this.validUntil,
    required this.kind,
    required this.symbol,
    required this.strategyId,
    required this.sleeve,
    required this.side,
    required this.quantity,
    required this.priceLow,
    required this.priceHigh,
    required this.priceRef,
    required this.isUrgent,
    required this.why,
    required this.sizingLabel,
    required this.accountAlias,
    required this.configHash,
  });

  /// `advice_id`.
  final String adviceId;

  /// 부모 의도.
  final String intentId;

  /// 결정(`order_intents.decision_id` 와 같은 글자).
  final String decisionId;

  /// 낸 날 · 이 날까지.
  final TradeDate tradeDate, validUntil;

  /// 종류.
  final AdviceKind kind;

  /// 종목 · 전략.
  final String symbol, strategyId;

  /// 슬리브.
  final SleeveId sleeve;

  /// 방향.
  final OrderSide side;

  /// 수량.
  final int quantity;

  /// 가격 폭 · 기준(전 거래일 종가 — 모르면 지정가). REAL 열에 그대로 넣는다.
  final double? priceLow, priceHigh, priceRef;

  /// 그날 안에 해야 하나(목록 맨 앞).
  final bool isUrgent;

  /// 까닭.
  final AdviceWhy why;

  /// 수량 글자.
  final String sizingLabel;

  /// 계좌 별칭.
  final String accountAlias;

  /// config_hash.
  final String configHash;
}

/// 의도 → 안내 id(의도마다 하나 — 같은 의도를 두 번 받아도 같은 id).
String adviceIdOf(String intentId) => 'AD-$intentId';

const Set<String> _exitHeads = <String>{
  'SEAS-A-OUT-',
  'POT-LIQ-',
  'EXIT-',
  'RISK-',
};

bool _any(String logicalId, Iterable<String> heads) =>
    logicalId.split('+').any((String p) => heads.any(p.startsWith));

/// 결정 → 종류([logicalId] = 집행일 꼬리를 뗀 id · 합친 결정은 한 조각이라도 맞으면 그 종류).
AdviceKind adviceKindOf(String logicalId, OrderSide side) {
  if (side == OrderSide.sell && _any(logicalId, _exitHeads)) {
    return AdviceKind.exit;
  }
  if (_any(logicalId, const <String>['SEAS-A-IN-'])) return AdviceKind.entry;
  if (_any(logicalId, const <String>['DEP-'])) return AdviceKind.deposit;
  if (_any(logicalId, const <String>['FUND-'])) return AdviceKind.funding;
  return AdviceKind.rebalance;
}

/// 유효기한까지의 거래일 수(0 = 그날).
int adviceValidSessionsOf(AdviceKind kind) => switch (kind) {
  AdviceKind.exit => 0,
  AdviceKind.entry => 1,
  _ => 2,
};

/// [day] 에 낸 [kind] 안내의 유효기한 — 달력 끝을 넘으면 그날(지어내지 않는다).
TradeDate adviceValidUntilOf(
  AdviceKind kind,
  TradeDate day,
  ExchangeCalendar kr,
) {
  final int n = adviceValidSessionsOf(kind);
  if (n == 0) return day;
  try {
    return kr.nthSessionAfter(day, n);
  } on StateError {
    return day;
  }
}

/// 까닭 — 합친 결정은 받은 차례의 첫 조각이 말한다.
AdviceWhy adviceWhyOf(String logicalId) {
  final String head = logicalId.split('+').first;
  for (final (String prefix, AdviceWhy why) in _whys) {
    if (head.startsWith(prefix)) return why;
  }
  return (code: 'MONTHLY_REGULAR', label: '매달 한 번 하는 정기 리밸런싱입니다');
}

const List<(String, AdviceWhy)> _whys = <(String, AdviceWhy)>[
  ('SEAS-A-IN-', (code: 'SEASONAL_ENTRY', label: '계절 전략에 따라 국내 주식을 살 때입니다')),
  ('SEAS-A-OUT-', (code: 'SEASONAL_EXIT', label: '계절 전략에 따라 국내 주식을 팔 때입니다')),
  ('POT-LIQ-', (code: 'POT_LIQUIDATE', label: '계절 전략에 쓸 돈을 마련하려고 대기 자금을 뺍니다')),
  ('POT-SMA-', (code: 'POT_TREND', label: '계절 전략을 쉬는 동안 대기 자금을 굴립니다')),
  ('DEP-', (code: 'DEPOSIT_ROUTING', label: '새로 넣은 돈을 목표 비중에 맞춰 나눕니다')),
  ('FUND-', (code: 'FUNDING', label: '계좌에 필요한 돈을 마련합니다')),
  ('BAND-', (code: 'REBALANCE_BAND', label: '비중이 정해 둔 범위를 벗어나 되돌립니다')),
  ('EXIT-', (code: 'EXIT_RULE', label: '파는 규칙에 닿았습니다')),
  ('RISK-', (code: 'RISK_CUT', label: '위험을 줄이는 규칙에 닿아 비중을 낮춥니다')),
];

/// 전략 → 슬리브(모르는 전략 = 던진다 — 순서기가 등록된 전략만 넘긴다).
SleeveId adviceSleeveOf(String strategyId) => switch (strategyId) {
  P0sStrategyIds.sleeveA => SleeveId.a,
  P0sStrategyIds.sleeveB => SleeveId.b,
  P0sStrategyIds.sleeveC => SleeveId.c,
  P0sStrategyIds.pot => SleeveId.pot,
  _ => throw StateError('$strategyId: 안내로 낼 수 없는 전략이다'),
};

/// 의도 한 행 → 안내([previousClose] = 전 거래일 종가 · 모르면 null).
AdviceDraft adviceDraftOf(
  IntentRow row, {
  required ExchangeCalendar kr,
  double? previousClose,
}) {
  final String logical = logicalIdOf(row.decisionId);
  final AdviceKind kind = adviceKindOf(logical, row.side);
  final double? limit = row.limitPrice?.toDouble();
  final double? ref = previousClose ?? limit;
  final bool buy = row.side == OrderSide.buy;
  double? pick(double? a, double? b, {required bool low}) {
    if (a == null || b == null) return a ?? b;
    return (a < b) == low ? a : b;
  }

  return AdviceDraft(
    adviceId: adviceIdOf(row.intentId),
    intentId: row.intentId,
    decisionId: row.decisionId,
    tradeDate: row.tradeDate,
    validUntil: adviceValidUntilOf(kind, row.tradeDate, kr),
    kind: kind,
    symbol: row.symbol,
    strategyId: row.strategyId,
    sleeve: adviceSleeveOf(row.strategyId),
    side: row.side,
    quantity: row.quantity,
    // 지정가 쪽 끝은 늘 지정가다(사는 쪽 위 · 파는 쪽 아래) · 시장가 = 기준만.
    priceLow: buy ? pick(limit, ref, low: true) : limit ?? ref,
    priceHigh: buy ? limit ?? ref : pick(limit, ref, low: false),
    priceRef: ref,
    isUrgent: kind == AdviceKind.exit,
    why: adviceWhyOf(logical),
    sizingLabel: adviceSizingText(row.quantity, ref),
    accountAlias: row.account,
    configHash: row.configHash,
  );
}

/// «12주(약 459,000원)» — 값을 모르면 수량만.
String adviceSizingText(int quantity, double? price) {
  if (price == null || !price.isFinite || price <= 0) return '$quantity주';
  final Decimal won = Decimal.fromInt((quantity * price).round());
  return '$quantity주(약 ${commaWonText(won)})';
}

/// 그날 묶음의 머리 글자(화면의 머리는 읽을 때 다시 짓는다).
const String kAdviceBatchHeadline = '오늘 따를 안내가 있습니다.';
