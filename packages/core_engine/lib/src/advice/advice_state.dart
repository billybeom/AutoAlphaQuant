// 🆕 R493 — 저장된 안내 한 줄과 파생 상태(만료는 저장값이 아니라 «오늘 > 유효기한»이다 — 01 §2-11 A4 ③).

import 'package:domain_contracts/domain_contracts.dart'
    show AdviceKind, AdviceStatus, OrderSide, SleeveId, TradeDate;

import '../orders/carry_over.dart'
    show isSeasonalDecision, logicalIdOf, sharesDecision;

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
    this.credited = 0,
  });

  /// id 셋.
  final String adviceId, batchId, intentId;

  /// 결정.
  final String decisionId;

  /// 낸 시각.
  final DateTime issuedAtUtc;

  /// 낸 날 · 유효기한.
  final TradeDate tradeDate, validUntil;

  /// 이 안내에 적을 수 있는 첫 거래일 — 낸 날(앞 안내의 기한과 이 안내 사이에 낀 날이 있으면 그날부터 — 그날을 받을 안내가 따로 없다).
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

  /// 같은 (계좌 · 종목 · 전략)의 뒤 안내(없으면 null) — 있으면 «했나»를 묻지 않는다. 적을 수는 있다([credited] 가 이중 매수를 막는다).
  final String? replacedBy;

  /// 「내일 다시」를 누른 한국 날짜(안 눌렀으면 null · 한 번만).
  final String? deferredOn;

  /// 🆕 R506 이 안내의 수량을 정한 뒤에 같은 방향의 앞 안내에 적힌 수량([countsUnrecordedOf] 인 앞 안내만) — 이 안내는 그것을 모르고
  /// 수량을 셌으므로 그만큼 덜 따르면 된다.
  final int credited;

  /// 이 안내에 안내한 수량을 모두 적었나([credited] 는 세지 않는다).
  bool get fullyRecorded => recorded >= quantity;

  /// 아직 따라야 할 수량.
  int get remaining {
    final int left = quantity - recorded - credited;
    return left > 0 ? left : 0;
  }

  /// 🆕 R506 더 따를 것이 없나 — 다 적었거나 앞 안내에 적은 매매가 채웠다(기한이 지난 뒤에 채워졌어도 · 건너뛰었거나 회수된 것은 아니다).
  bool get settled =>
      remaining == 0 &&
      status != AdviceStatus.skipped &&
      status != AdviceStatus.revoked;

  /// 🆕 R506 아직 여기에 적을 수 있나 — 🔴 기한이 지났거나 새 안내로 바뀌었어도 그 안내의 날에 한 매매는 그 안내에 적는다. 건너뛰었거나
  /// 회수된 안내 · 다 적은 안내는 아니다.
  bool get canRecord =>
      !fullyRecorded &&
      status != AdviceStatus.skipped &&
      status != AdviceStatus.revoked;

  /// [day] 의 매매를 받는 날짜 창 안인가.
  bool takes(TradeDate day) =>
      day.yyyyMmDd.compareTo(recordableFrom.yyyyMmDd) >= 0 &&
      day.yyyyMmDd.compareTo(validUntil.yyyyMmDd) <= 0;

  /// 이 안내의 수량에 같은 방향의 앞 안내 [earlier] 에 아직 적지 않은 몫이 들어 있나.
  bool countsUnrecordedOf(StoredAdvice earlier) => adviceCountsUnrecorded(
    decisionId: decisionId,
    limited: limited,
    earlierDecisionId: earlier.decisionId,
  );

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

/// 🆕 R506 같은 자리 · 같은 방향의 뒤 안내([decisionId])가 앞 안내([earlierDecisionId])에 아직 적지 않은 몫까지 세어 수량을 정했나.
///
/// 새 계획은 장부의 보유로 다시 센다 → 그렇다(장부가 모르는 매수를 한 번 더 사라고 한다). 🔴 여러 날에 나눠 사는 계절 매매의 가운데 날
/// ([limited] = 지정가)만 아니다 — 앞날 몫은 이미 한 것으로 보고 그날 몫만 낸다. 마지막 날(시장가)은 아직 안 적은 몫을 모두 센다.
bool adviceCountsUnrecorded({
  required String decisionId,
  required bool limited,
  required String earlierDecisionId,
}) {
  final String id = logicalIdOf(decisionId);
  return !(limited &&
      isSeasonalDecision(id) &&
      sharesDecision(id, logicalIdOf(earlierDecisionId)));
}
