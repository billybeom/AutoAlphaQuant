// 🆕 R493 — 저장된 안내 한 줄과 파생 상태(만료는 저장값이 아니라 «오늘 > 유효기한»이다 — 01 §2-11 A4 ③).

import 'package:domain_contracts/domain_contracts.dart'
    show AdviceKind, AdviceStatus, OrderSide, SleeveId, TradeDate;

/// 원장의 안내 한 줄(+ 부모 의도의 전략 · 적힌 수량 · 같은 자리의 앞뒤 안내).
class StoredAdvice {
  /// 만든다.
  const StoredAdvice({
    required this.adviceId,
    required this.batchId,
    required this.intentId,
    required this.decisionId,
    required this.issuedAtUtc,
    required this.tradeDate,
    required this.validUntil,
    required this.recordableFrom,
    required this.kind,
    required this.symbol,
    required this.strategyId,
    required this.sleeve,
    required this.side,
    required this.quantity,
    required this.recorded,
    required this.priceLow,
    required this.priceHigh,
    required this.priceRef,
    required this.limited,
    required this.isUrgent,
    required this.reason,
    required this.reasonCode,
    required this.sizingLabel,
    required this.accountAlias,
    required this.configHash,
    required this.status,
    this.closeReasonCode,
    this.dependsOn,
    this.dependencyOpen = false,
    this.replacedBy,
    this.deferredOn,
  });

  /// id 셋.
  final String adviceId, batchId, intentId;

  /// 결정.
  final String decisionId;

  /// 낸 시각.
  final DateTime issuedAtUtc;

  /// 낸 날 · 유효기한.
  final TradeDate tradeDate, validUntil;

  /// 이 안내에 적을 수 있는 첫 거래일(갈음한 앞 안내가 있으면 그 안내의 첫날).
  final TradeDate recordableFrom;

  /// 종류.
  final AdviceKind kind;

  /// 종목 · 전략.
  final String symbol, strategyId;

  /// 슬리브.
  final SleeveId sleeve;

  /// 방향.
  final OrderSide side;

  /// 안내 수량 · 지금까지 적은 수량.
  final int quantity, recorded;

  /// 가격 폭 · 기준.
  final double? priceLow, priceHigh, priceRef;

  /// 지정가 안내인가(아니면 시장가).
  final bool limited;

  /// 그날 안에 해야 하나.
  final bool isUrgent;

  /// 까닭 · 코드.
  final String reason, reasonCode;

  /// 수량 글자.
  final String sizingLabel;

  /// 계좌 별칭.
  final String accountAlias;

  /// config_hash.
  final String configHash;

  /// 저장된 상태(화면 판정 = [effectiveStatus]).
  final AdviceStatus status;

  /// 닫힌 까닭 코드.
  final String? closeReasonCode;

  /// 먼저 해야 할 안내.
  final String? dependsOn;

  /// 그 안내가 아직 열려 있나.
  final bool dependencyOpen;

  /// 같은 (계좌 · 종목 · 전략)의 뒤 안내(없으면 null) — 있으면 여기에 적지 않는다(이중 매수 방어).
  final String? replacedBy;

  /// 「내일 다시」를 누른 한국 날짜(안 눌렀으면 null · 한 번만).
  final String? deferredOn;

  /// 아직 안 적은 수량.
  int get remaining => recorded >= quantity ? 0 : quantity - recorded;

  /// 🔴 지금 상태 — 저장값이 열려 있어도 기한이 지났으면 만료다.
  AdviceStatus effectiveStatus(TradeDate today) =>
      isOpenStatus(status) && today.yyyyMmDd.compareTo(validUntil.yyyyMmDd) > 0
      ? AdviceStatus.expired
      : status;

  /// 지금 따를 수 있나.
  bool isOpen(TradeDate today) => isOpenStatus(effectiveStatus(today));

  /// 저장 상태가 열린 쪽인가.
  static bool isOpenStatus(AdviceStatus s) =>
      s == AdviceStatus.open || s == AdviceStatus.partial;
}
