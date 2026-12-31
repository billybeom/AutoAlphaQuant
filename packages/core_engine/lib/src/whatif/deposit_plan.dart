// M3-1 입금 미리보기 계산 — `WhatIfApi.simulateDeposit` 의 본체(06 M3-1 · 01 §14-3~§14-5 · C-38).
//
// 🔵 설계 13 §8 R18 D-1(발주자 2026-10-21 · 추천안): **배분은 03 §5-5b, 주문 초안은 «대기 자리»로만.**
//    · 배분 = [allocateDeposit](부족분 큰 순 · 연금 한도가 남으면 B 먼저 · 한도까지만 · 한도 0 이면 B 제외 · GV-28d)
//    · B 몫 = 연금저축 계좌의 파킹 ETF 매수 1건(트랜치 전개는 다음 월말 B 규칙) — 참조 엔진 `_pension_contribute` 와 같다
//    · A 몫 = 원화 대기(계절 캘린더가 진입 시점을 정한다) · C 몫·잔여 = 원화 대기(다음 정기 리밸런싱 — SPEC v2.28 ② D2)
//    → 납입이 리밸런싱을 일으키지 않는다(03 §5-5b 표 «거래비용이 납입 빈도에 비례해 늘지 않게»).
// 🔵 목표 금액 = 목표 비중 × (현재 평가 합 + 입금액) — 입금 뒤의 총자산 기준(참조 엔진 `_process_deposits` 와 같다).
// 🔴 금액은 원 단위 정수로 끊는다 — 슬리브 몫은 원 미만 버림, 버린 몫은 잔여에 더한다(C-38 ⑤ 합 = 입금액 그대로).
// 🔴 매수 초안은 지정가(as-of 종가 · D-8)를 갖고 «매수액 + 수수료 ≤ 그 슬리브 몫»을 지킨다(D-7 · C-38 ⑥).
//    수수료 = 매수액 × 수수료율 원 미만 버림 · 국내상장 ETF 매수는 거래세 0.
// 🔴 입금 계획의 `fundingSteps` 는 늘 null 이다(D-15 — 입금은 쓸 돈을 스스로 들고 온다 · 조달은 리밸런싱 미리보기 몫).
// 🔴 🆕 R421(미결 555) — 계좌: A 몫 = ISA(`WhatIfAccounts.isaAlias` · 따로 없으면 일반) · B 몫 = 연금저축 · C 몫과 원화 대기 = 일반.
//    등록이 원장에 적는 계좌([depositAccountSplit])와 같은 별칭이다 — 화면이 말한 계좌에 그대로 적힌다.
//    🆕 R425(미결 557) 화면에 그릴 이름은 `accountLabel`(`WhatIfAccounts.labels`)로 따로 싣는다 — 별칭은 바뀌지 않는다.
// 🔴 🆕 R432(미결 577) — «현재 평가»의 B 에는 연금저축에서, A 에는 ISA 에서 노는 돈이 들어 있다(`WhatIfState.beforeDeposit` · 입금 배분만).
//    계좌마다의 현금을 모르면 옛 뜻(노는 돈 = C)대로 나누고 경고 한 줄로 말한다 — 막지 않는다(그 줄이 있는 한 풀 길이 없다).
// 🔴 🆕 R477(미결 706 · 112) — 실전을 시작한 해에는 연금 한도 계산에서 빠진 돈(개시 때 연금저축에 있던 돈 · 다른 금융사 연금)을 경고 한 줄로
//    말한다(`WhatIfState.pensionOpeningThisYear`). 셈 · 배분 · 한도 카드의 숫자는 그대로다. 2단계와 3단계에 다 나오므로 홀로 읽히게 쓴다.
//    ⏸ 시스템 밖 신고값(미결 112)이 생기면 «다른 금융사 연금에 넣은 돈»을 그 값에 맞춰 고친다.
// 🔴 🆕 R499(미결 732) — 남은 돈의 줄도 넣을 계좌를 말한다. 등록은 이 돈을 일반 계좌로 적으므로([depositAccountSplit]) 화면이 말하지 않으면
//    다른 계좌에 넣을 수 있고, 그러면 잔고 대조가 어긋나 주문이 멈춘다. 연금 한도에 다 들어가지 않아 남은 돈이면 그 까닭도 말한다.
// 🔴 🆕 R499(미결 733) — 연금 카드의 «올해»와 남은 날은 계산하는 날(한국 날짜)로 센다 — 기준일로 세면 새해 첫 마감까지 지난해를 말한다.
// 🔴 계획 id · 계산 시각은 받는다 — 스냅샷 저장·조회·만료 재판정은 E7a2-3 몫이다.

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';

import '../ops/ledger_views.dart' show kstDateText;
import '../portfolio/deposit.dart';
import 'what_if_config.dart';
import 'what_if_gates.dart';
import 'what_if_state.dart';
import 'what_if_text.dart';

/// 입금 계획 문장(픽스처에 있는 것은 글자 그대로 · 없는 것은 같은 꼴로 지었다).
abstract final class DepositPlanTexts {
  static const String previewNotice = '미리보기입니다. 실제 입금이 확인되면 다시 계산합니다.';
  static const String ordersTitle = '주문 초안';
  static const String ordersEmpty =
      '이번 입금으로 낼 주문 초안이 없습니다. 입금액은 원화 현금으로 대기하고 다음 정기 리밸런싱에서 배분합니다.';
  static const String routingB = '해외 ETF는 연금저축 계좌에서 삽니다(과세 이연).';
  static const String routingA = '계절 규칙에 따라 살 때까지 원화 현금으로 대기합니다.';
  static const String routingC = '다음 정기 리밸런싱에서 채권·금으로 배분할 때까지 원화 현금으로 대기합니다.';
  static const String quotaExhausted =
      '올해 연금 납입한도를 다 써서 이번 달에는 슬리브 B 몫을 채우지 못합니다.';
  static const String suggestionGeneral = '이번 입금액은 일반 계좌에 넣는 것을 제안합니다.';
  static const String suggestionIsa = '이번 입금액은 ISA에 넣는 것을 제안합니다.';
  static const String suggestionIsaAndGeneral =
      '이번 입금액은 ISA와 일반 계좌에 나누어 넣는 것을 제안합니다.';
  static const String pending = '직전 주문 1건이 체결 확인 중이라 수량이 바뀔 수 있습니다.';
  static const String idleCashUnknown =
      '장부만으로는 계좌마다 남은 현금이 얼마인지 알 수 없어, 연금저축과 ISA에 이미 있는 돈은 계산에 넣지 않고 나눴습니다. 입금하기 전에 계좌별 금액을 확인하세요.';

  /// 🆕 R477 — [opening] = 개시 때 연금저축에 있던 돈(글자). 합쳐도 납입한도 안.
  static String pensionMissing(String opening) =>
      '${_pensionMissingHead(opening)} 있습니다. 남은 한도는 증권사 앱에서 확인하세요.';

  /// 🆕 R477 — 이번 입금까지 합치면 납입한도를 넘는다(«모두 썼습니다» 옆에서 «남은 한도»를 말하지 않게 따로 둔다).
  /// 🔴 «넘습니다»가 아니라 «넘을 수 있습니다» — 그 돈을 언제 넣었는지(올해 납입인지) 장부는 모른다.
  static String pensionMissingOver(String opening) =>
      '${_pensionMissingHead(opening)} 있어, 실제로는 올해 납입한도를 넘을 수 있습니다. 입금하기 전에 증권사 앱에서 남은 한도를 확인하세요.';

  static String _pensionMissingHead(String opening) =>
      '연금 한도 계산에는 실전을 시작할 때 연금저축에 있던 $opening과 다른 금융사 연금에 넣은 돈이 빠져';

  /// 🆕 R477 2차분(미결 713) — [band](900만원)는 연금저축 600 + 퇴직연금 300 을 합친 구간이다(소득세법 §59의3).
  /// 🔴 글만이다 — 600만은 어떤 셈 · 판정 · 배분에도 쓰지 않는다. 법이 바뀌면 이 글과 `taxCreditBand` 를 함께 고친다.
  static String taxCreditNote(String band) =>
      '$band은 IRP 같은 퇴직연금까지 합친 값이고, 연금저축만 쓰면 세액공제는 600만원까지입니다.';

  /// 🆕 R499(미결 732) — 슬리브에 나누고 남은 돈의 줄. [account] = 넣을 계좌의 이름(null = 계좌를 모른다 — 말하지 않는다) ·
  /// [more] = 위의 줄에 그 계좌로 가는 돈이 이미 있다(«더») · [overQuota] = 연금 납입한도에 다 들어가지 않아 남았다.
  static String residual(
    String won, {
    required String? account,
    required bool more,
    required bool overQuota,
  }) {
    if (account == null) return '$won은 원화 현금으로 대기합니다(다음 리밸런싱에 사용).';
    final String into = more ? '$account에 더' : '$account에';
    return overQuota
        ? '$won은 올해 연금 납입한도를 넘는 몫이라 $into 넣습니다. 다음 리밸런싱에 쓸 때까지 원화 현금으로 대기합니다.'
        : '$won은 $into 넣습니다. 다음 리밸런싱에 쓸 때까지 원화 현금으로 대기합니다.';
  }

  static const String sideBuy = '매수';
  static const String reasonLabel = '월 납입 배분';
  static const String reasonLink = 'handbook://plan/deposit';
  static const String costNone = '주문이 없어 예상 비용이 없습니다';
  static const String costSource = '추정치';
  static const String costBasis = '수수료·세금은 접수 전 추정치이며 체결되면 증권사에 기록된 금액으로 바뀝니다.';
}

/// 입금 미리보기 — [amountInput](입력칸 글자 그대로)과 상태로 결과 세 갈래 중 하나를 낸다(C-38 ①).
/// 🔴 계산할 수 없는 상태(가격 없음 · 슬리브 집합 불일치)는 [StateError] — `Future` 에러 = «계산을 못 했다».
DepositPreviewResult simulateDepositPreview(
  WhatIfState s,
  String amountInput,
  WhatIfConfig cfg, {
  required String planId,
  required DateTime computedAt,
}) {
  final DepositPreflight pre = depositPreflight(s, amountInput, cfg);
  if (pre.stop != null) return pre.stop!;
  return DepositPreviewResult(
    plan: buildDepositPlan(
      s.beforeDeposit(pre.amount!),
      pre.amount!,
      cfg,
      gate: pre.gate,
      planId: planId,
      computedAt: computedAt,
    ),
  );
}

/// 입금 [amount] 원의 계획을 조립한다(관문을 통과한 뒤 — [gate] 의 등록 불가 문장을 싣는다).
DepositPlan buildDepositPlan(
  WhatIfState s,
  Decimal amount,
  WhatIfConfig cfg, {
  required WhatIfGate gate,
  required String planId,
  required DateTime computedAt,
}) {
  if (!s.sleeveValues.keys.toSet().containsAll(cfg.targetWeights.keys) ||
      s.sleeveValues.length != cfg.targetWeights.length) {
    throw StateError('슬리브 평가액과 목표 비중의 슬리브가 다르다');
  }
  final Decimal total = s.sleeveValues.values.fold(
    Decimal.zero,
    (Decimal a, Decimal b) => a + b,
  );
  final Decimal post = total + amount;
  final Decimal quota = cfg.pensionAnnualLimit - s.pensionUsedThisYear;
  final DepositAllocation alloc = allocateDeposit(
    amount: amount,
    currents: s.sleeveValues,
    targets: <SleeveId, Decimal>{
      for (final MapEntry<SleeveId, Decimal> e in cfg.targetWeights.entries)
        e.key: e.value * post,
    },
    remainingPensionQuota: quota > Decimal.zero ? quota : Decimal.zero,
  );

  // 원 미만 버림 — 버린 몫은 잔여로.
  final Map<SleeveId, Decimal> share = <SleeveId, Decimal>{};
  for (final DepositFill f in alloc.filled) {
    share[f.sleeve] = (share[f.sleeve] ?? Decimal.zero) + f.amount.floor();
  }
  final Decimal shared = share.values.fold(
    Decimal.zero,
    (Decimal a, Decimal b) => a + b,
  );
  final Decimal residual = amount - shared;
  final Decimal bShare = share[SleeveId.b] ?? Decimal.zero;
  final Decimal bGap =
      cfg.targetWeights[SleeveId.b]! * post - s.sleeveValues[SleeveId.b]!;
  final bool quotaBlocksB = quota <= Decimal.zero && bGap > Decimal.zero;
  final String? isa = s.accounts.isaAlias;
  final Decimal isaShare = isa == null
      ? Decimal.zero
      : share[SleeveId.a] ?? Decimal.zero;

  final List<SleeveAllocation> allocations = <SleeveAllocation>[
    for (final (SleeveId sl, String? account) in <(SleeveId, String?)>[
      (SleeveId.a, isa ?? s.accounts.generalAlias),
      (SleeveId.b, s.accounts.pensionAlias),
      (SleeveId.c, s.accounts.generalAlias),
    ])
      if ((share[sl] ?? Decimal.zero) > Decimal.zero)
        SleeveAllocation(
          sleeve: sl,
          label: cfg.sleeveLabels[sl] ?? sl.wire,
          amount: share[sl]!,
          amountText: wonText(share[sl]!),
          accountAlias: account,
          accountLabel: s.accounts.labels[account],
          routingReasonText: switch (sl) {
            SleeveId.b => DepositPlanTexts.routingB,
            SleeveId.a => DepositPlanTexts.routingA,
            _ => DepositPlanTexts.routingC,
          },
        ),
  ];

  // 주문 초안 — B 몫의 파킹 ETF 매수 1건(정수 주 · 지정가 · 수수료 포함 ≤ B 몫).
  final List<OrderDraft> drafts = <OrderDraft>[];
  Decimal commission = Decimal.zero;
  if (bShare > Decimal.zero) {
    final Decimal? price = s.prices[cfg.parkingSymbol];
    if (price == null || price <= Decimal.zero) {
      throw StateError('파킹 ETF ${cfg.parkingSymbol} 의 as-of 종가가 없다');
    }
    int qty = (bShare / price).floor().toInt();
    while (qty > 0 &&
        price * Decimal.fromInt(qty) + _commission(price, qty, cfg) > bShare) {
      qty--;
    }
    if (qty > 0) {
      commission = _commission(price, qty, cfg);
      drafts.add(
        OrderDraft(
          symbol: cfg.parkingSymbol,
          symbolLabel: cfg.symbolLabels[cfg.parkingSymbol] ?? cfg.parkingSymbol,
          sleeve: SleeveId.b,
          accountAlias: s.accounts.pensionAlias!,
          accountLabel: s.accounts.labels[s.accounts.pensionAlias],
          side: OrderSide.buy,
          sideLabel: DepositPlanTexts.sideBuy,
          quantity: qty,
          quantityText: sharesText(qty),
          reasons: const <ReasonChip>[
            ReasonChip(
              code: PlannerReasonCodes.depositRouting,
              label: DepositPlanTexts.reasonLabel,
              tone: ChipTone.neutral,
              detailDeepLink: DepositPlanTexts.reasonLink,
            ),
          ],
          limitPrice: price,
          limitPriceText: commaWonText(price),
          pendingNoteText: s.unknownSymbols.contains(cfg.parkingSymbol)
              ? DepositPlanTexts.pending
              : null,
        ),
      );
    }
  }

  final Decimal consumed = s.pensionUsedThisYear + bShare;
  final Decimal opening = s.pensionOpeningThisYear ?? Decimal.zero;
  return DepositPlan(
    planId: planId,
    computedAt: computedAt,
    asOfTradeDate: s.asOfTradeDate,
    expiresAt: computedAt.add(cfg.planTtl),
    configHash: s.configHash,
    asOf: AsOf(
      observedAt: s.observedAt,
      tradeDate: s.asOfTradeDate,
      source: s.source,
      staleAfter: cfg.asOfStaleAfter,
      label: '계획 기준 ${s.asOfTradeDate.yyyyMmDd} 종가',
    ),
    depositAmount: amount,
    depositAmountText: wonText(amount),
    allocations: allocations,
    pensionLimitConsumed: consumed,
    pensionLimit: _pensionLimit(
      consumed,
      cfg,
      today: TradeDate(kstDateText(computedAt)),
      suggestionText: !quotaBlocksB
          ? null
          : isaShare <= Decimal.zero
          ? DepositPlanTexts.suggestionGeneral
          : isaShare < amount
          ? DepositPlanTexts.suggestionIsaAndGeneral
          : DepositPlanTexts.suggestionIsa,
    ),
    residualKrwCash: residual,
    residualKrwCashText: residual > Decimal.zero
        ? DepositPlanTexts.residual(
            wonText(residual),
            account: _generalAccountName(s.accounts),
            more: allocations.any(
              (SleeveAllocation a) => a.accountAlias == s.accounts.generalAlias,
            ),
            // 부족분의 합은 늘 입금액 이상이다 — 1원 넘게 남는 까닭은 B 가 한도에 걸린 것뿐이다(그 밑은 원 미만을 버린 몫).
            overQuota: alloc.residual >= Decimal.one,
          )
        : null,
    orderDraftsTitle: DepositPlanTexts.ordersTitle,
    orderDrafts: drafts,
    ordersEmptyText: drafts.isEmpty ? DepositPlanTexts.ordersEmpty : null,
    costs: CostEstimate(
      commission: commission,
      tax: Decimal.zero,
      total: commission,
      totalText: drafts.isEmpty
          ? DepositPlanTexts.costNone
          : '약 ${commaWonText(commission)}',
      source: CostSource.estimated,
      sourceLabel: DepositPlanTexts.costSource,
      basisNote: DepositPlanTexts.costBasis,
    ),
    previewNotice: DepositPlanTexts.previewNotice,
    warningLines: <String>[
      ...gate.warningLines,
      if (s.accountCash == null) DepositPlanTexts.idleCashUnknown,
      if (quotaBlocksB) DepositPlanTexts.quotaExhausted,
      if (opening > Decimal.zero)
        consumed + opening > cfg.pensionAnnualLimit
            ? DepositPlanTexts.pensionMissingOver(wonText(opening))
            : DepositPlanTexts.pensionMissing(wonText(opening)),
    ],
    registerBlockedText: gate.registerBlockedText,
  );
}

/// 🆕 R499 — 원화 대기가 가는 일반 계좌를 부르는 말(계좌 줄에 그리는 표시 이름 + «계좌») · 매핑이 없으면 null.
String? _generalAccountName(WhatIfAccounts a) {
  if (a.generalAlias == null) return null;
  final String name = a.labels[a.generalAlias] ?? '일반';
  return name.endsWith('계좌') ? name : '$name 계좌';
}

/// 수수료 = 매수액 × 수수료율 · 원 미만 버림(D-7).
Decimal _commission(Decimal price, int qty, WhatIfConfig cfg) =>
    (price * Decimal.fromInt(qty) * cfg.commissionRate).floor();

/// 연금 한도 카드 세 줄(+ 한도 소진이면 제안 한 줄 [suggestionText] — 🆕 R421 돈이 실제로 가는 계좌) — 픽스처 꼴.
PensionLimitVm _pensionLimit(
  Decimal consumed,
  WhatIfConfig cfg, {
  required TradeDate today,
  required String? suggestionText,
}) {
  final bool annualFull = consumed >= cfg.pensionAnnualLimit;
  final bool bandFull = consumed >= cfg.taxCreditBand;
  final String limit = wonText(cfg.pensionAnnualLimit);
  final String band = wonText(cfg.taxCreditBand);
  final String bandLine = bandFull
      ? '세액공제 대상 구간 $band${annualFull ? '도' : '을'} 모두 채웠습니다.'
      : '세액공제 대상 구간 $band 가운데 ${wonText(consumed)}을 채웠습니다.';
  return PensionLimitVm(
    annualLimitText: annualFull
        ? '올해 연금 합산 납입한도 $limit을 모두 썼습니다.'
        : '올해 연금 합산 납입한도 $limit 가운데 ${wonText(consumed)}을 썼습니다(이번 입금 포함).',
    taxCreditText: '$bandLine ${DepositPlanTexts.taxCreditNote(band)}',
    deadlineText: '올해 납입 마감(12월 31일)까지 ${daysToYearEnd(today)}일 남았습니다.',
    suggestionText: suggestionText,
  );
}
