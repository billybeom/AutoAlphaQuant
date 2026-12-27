// `kr_order` 2단계 배치 — 매도 → 예수금 → 매수(예수금 안으로 축소). 04 §3-4 v2.38 · 03 §5-4 v2.38 ·
// 설계 13 §8 R33 D10 · D18 · R35 V8.
//
// 🔴 계좌(= 앱키 = 브로커 한 벌)마다 따로 돈다 — 계좌 사이 이체(연금 납입)는 API 밖이라 그 계좌 예수금만 본다.
// 🔴 매수 축소 = **비례**(수량 × 예수금 ÷ 필요액 · 비용 포함 · 내림) — 한 종목을 통째로 빼지 않고 목표 비중을 지킨다.
//    🆕 R417(01 §8 미결 535 ⓒ) 내림으로 남은 돈은 한 주씩 더 담는다 — 살 수 있는데 0주가 되지 않게(원래 수량 · 예수금은 넘지 않는다).
//    0주가 된 매수는 내지 않고 부족분으로 보고한다(🆕 R417 매도와 상관없이 모자란 몫은 이월하지 않는다 — SPEC v2.54 LF10).
// 🆕 R435(01 §8 미결 578 · v2.55) — 매도가 있는 계좌는 매도 체결을 짧게 확인한 뒤 예수금을 읽는다(sell_wait.dart). 그래도 덜 팔려 못 산
//    몫은 그 매수를 내기 직전에 원장에 적어 다음 거래일로 넘긴다(carry_over.dart). 매도가 없는 계좌는 전과 글자 그대로 같다.
// 🔴 한 의도의 결과 불명은 그 의도만 멈춘다 — 배치는 이어 가고, 같은 (시장 · 종목 · 전략)의 다음 의도는 2.5단계가
//    막는다. 알림 코드는 배치당 한 번(04 §5-3 — 발송은 E11).
// 🔴 예수금을 못 읽은 계좌의 매수는 내지 않는다(주문 0 · 원장 행 0 — 다음 배치가 다시 판정한다).
// 🔴 🆕 E10e1 — 계좌마다 첫 주문 앞에 오늘 체결조회로 다음 날 가드를 돈다(지난 날 원주문 = 그 계좌 보류 · 조회 실패도 보류).
// 🔵 체결 기록은 `runFillSync`(fill_sync.dart) · 이월 · 놓친 날(D27)은 E10e2 몫이다.

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';

import '../decimal_rules.dart';
import '../ops/lease_gate.dart' show LeaseGate;
import '../risk/limits.dart';
import '../safety/saf309.dart'
    show PotAccountGate, Saf309Decision, Saf309Verdict;
import 'carry_over.dart' show isSeasonalDecision, sellUnfilledRow;
import 'execute_intent.dart';
import 'fill_sync.dart';
import 'fills.dart' show DailyFillRow;
import 'order_draft.dart';
import 'order_ports.dart';
import 'sell_wait.dart';

/// 잴 수 없었던 한도 입력 — 전부 null(기본값 금지 · NR-4).
const LimitState _unmeasured = LimitState(
  totalEquity: null,
  ordersToday: null,
  riskExposureAfter: null,
  leverageAfter: null,
  positionsAfter: null,
  satellitePositionsAfter: null,
  satelliteSectorCountAfter: null,
  satelliteAllocation: null,
  satelliteExposure: null,
  satelliteDeployedBefore: null,
  dailyPnlPct: null,
  fxRateUsdKrw: null,
  strategyRegistered: null,
  tradingBlocked: null,
  journalMissing: null,
  tierBUnjudged: null,
);

/// 예수금 맞춤으로 줄어든 매수 하나.
class CashShortfall {
  /// 부족분을 만든다.
  const CashShortfall(this.draft, {required this.fittedQuantity});

  /// 원래 초안.
  final OrderIntentDraft draft;

  /// 맞춘 수량(0 이면 내지 않았다).
  final int fittedQuantity;

  /// 못 낸 수량.
  int get missingQuantity => draft.quantity - fittedQuantity;
}

/// 예수금 맞춤 결과.
class CashFit {
  /// 결과를 만든다.
  const CashFit(this.fitted, this.shortfalls);

  /// 낼 매수(수량 ≥ 1).
  final List<OrderIntentDraft> fitted;

  /// 줄어든 매수(0주 포함).
  final List<CashShortfall> shortfalls;
}

// 한 주 값(매수 비용 포함) · 매수들의 필요액.
Decimal _unitCost(OrderIntentDraft d, double buyCostRate) =>
    multiply(d.sizingPrice, Decimal.one + promoteRatio(buyCostRate));
Decimal _costOf(Iterable<OrderIntentDraft> buys, double buyCostRate) =>
    buys.fold(
      Decimal.zero,
      (Decimal s, OrderIntentDraft d) =>
          s + multiply(Decimal.fromInt(d.quantity), _unitCost(d, buyCostRate)),
    );

/// 매수 초안을 예수금 안으로 비례 축소한다(R35 V8). 매도가 섞이면 [ArgumentError].
///
/// 필요액 = Σ 수량 × 잰 가격 × (1 + 매수 비용률). 필요액 ≤ 예수금이면 그대로다.
/// 🆕 R417 모자라면 비례 내림 뒤 남은 돈으로 한 주씩 더 담는다 — 내림에서 많이 깎인 것부터(같으면 받은 차례) · 원래 수량까지 ·
/// 더 살 수 있는 한 주가 없을 때까지.
CashFit fitBuysToCash(
  List<OrderIntentDraft> buys,
  Decimal cashKrw,
  double buyCostRate,
) {
  if (buys.any((OrderIntentDraft d) => d.side != OrderSide.buy)) {
    throw ArgumentError.value(buys, 'buys', '매도가 섞였다');
  }
  Decimal unit(OrderIntentDraft d) => _unitCost(d, buyCostRate);
  final Decimal need = _costOf(buys, buyCostRate);
  if (need <= cashKrw) {
    return CashFit(List<OrderIntentDraft>.of(buys), const <CashShortfall>[]);
  }

  // 곱셈 먼저, 나눗셈 나중(규약 ④) — 수량 × 예수금 ÷ 필요액.
  final List<int> qty = <int>[
    for (final OrderIntentDraft d in buys)
      cashKrw <= Decimal.zero
          ? 0
          : mulDiv(
              Decimal.fromInt(d.quantity),
              cashKrw,
              need,
            ).floor().toBigInt().toInt(),
  ];
  Decimal left = cashKrw;
  for (final (int i, OrderIntentDraft d) in buys.indexed) {
    left -= multiply(Decimal.fromInt(qty[i]), unit(d));
  }
  // 내림에서 잘린 몫(× 필요액) — 큰 것부터 · 같으면 받은 차례.
  Decimal cut(int i) =>
      multiply(Decimal.fromInt(buys[i].quantity), cashKrw) -
      multiply(Decimal.fromInt(qty[i]), need);
  final List<Decimal> cuts = List<Decimal>.generate(buys.length, cut);
  final List<int> order = List<int>.generate(buys.length, (int i) => i)
    ..sort((int a, int b) {
      final int c = cuts[b].compareTo(cuts[a]);
      return c != 0 ? c : a.compareTo(b);
    });
  for (bool added = true; added;) {
    added = false;
    for (final int i in order) {
      if (qty[i] < buys[i].quantity && unit(buys[i]) <= left) {
        qty[i]++;
        left -= unit(buys[i]);
        added = true;
      }
    }
  }
  return CashFit(
    <OrderIntentDraft>[
      for (final (int i, OrderIntentDraft d) in buys.indexed)
        if (qty[i] >= 1) d.withQuantity(qty[i]),
    ],
    <CashShortfall>[
      for (final (int i, OrderIntentDraft d) in buys.indexed)
        if (qty[i] < d.quantity) CashShortfall(d, fittedQuantity: qty[i]),
    ],
  );
}

// KRX ETF 호가 단위(2천 원 이상) — P0S 계획 종목은 모두 이 구간의 ETF 다.
final Decimal _etfTick = Decimal.fromInt(5);

/// 🆕 R405(01 §8 미결 514) — [targets] 를 지금 다시 내도 나갈 주문이 하나도 없나.
///
/// 0주로 끝난 대상은 의도 행을 남기지 못한다 → 나중에 «왜 안 냈나»를 묻는 쪽(월말 계획의 끝남 판정)이 주문 잡과 같은 셈
/// ([draftOrders] → [fitBuysToCash])을 다시 해 본다: 한 주 값이 안 되는 금액 · 서로 지워진 매수와 매도 · 계좌 돈으로 한 주도 못 사는 매수.
/// [closeTexts] = 오늘 주문 잡이 쓴 전 세션 원 종가(종목 → 글자) · [holdings] 키 = (strategy_id, 종목) · [brokers] 키 = 계좌 별칭(살 것이
/// 남았을 때만 그 계좌 예수금을 묻는다 · 비우면 돈이 모자란 매수도 «나갈 것»이다).
/// 🔴 모르는 것(종가 · 보유 · 계좌 · 예수금)이 있으면 false — «나갈 것이 없다»고 말하지 않는다.
/// 🔴 든 것이 하나도 없는 계좌의 돈 부족도 false — 첫 돈이 아직 안 들어온 것이라 들어오면 산다.
Future<bool> nothingToOrder(
  Iterable<OrderTarget> targets, {
  required Map<String, String> closeTexts,
  required Map<(String, String), int> holdings,
  required DraftConfig config,
  required Map<String, OrderBroker> brokers,
}) async {
  final DraftResult r = draftOrders(
    targets,
    executionDate: const TradeDate('1970-01-01'), // 수량에는 쓰이지 않는다.
    quotes: <String, DraftQuote>{
      for (final MapEntry<String, String>(:String key, :String value)
          in closeTexts.entries)
        key: DraftQuote(
          previousClose: Decimal.parse(value),
          tickSize: _etfTick,
          // 상 · 하한은 지정가(종가 ± 여유)에 걸리지 않게만 둔다.
          upperLimit: Decimal.parse(value) * Decimal.fromInt(2),
          lowerLimit: _etfTick,
        ),
    },
    holdings: holdings,
    config: config,
  );
  if (r.issues.any(
    (DraftIssue i) =>
        i.code != DraftIssueCode.zeroQuantity &&
        i.code != DraftIssueCode.nettedOut,
  )) {
    return false;
  }
  final Map<String, List<OrderIntentDraft>> buys =
      <String, List<OrderIntentDraft>>{};
  for (final OrderIntentDraft d in r.drafts) {
    if (d.side == OrderSide.sell) return false;
    (buys[d.account] ??= <OrderIntentDraft>[]).add(d);
  }
  for (final MapEntry<String, List<OrderIntentDraft>>(
        key: String account,
        value: List<OrderIntentDraft> drafts,
      )
      in buys.entries) {
    final bool funded = holdings.entries.any(
      (MapEntry<(String, String), int> h) =>
          h.value > 0 && config.accountByStrategy[h.key.$1] == account,
    );
    final OrderBroker? broker = brokers[account];
    if (!funded || broker == null) return false;
    final Decimal cash;
    try {
      cash = await broker.orderableCashKrw();
    } on Object {
      return false;
    }
    if (fitBuysToCash(drafts, cash, config.buyCostRate).fitted.isNotEmpty) {
      return false;
    }
  }
  return true;
}

/// 배치 결과.
class BatchOutcome {
  /// 결과를 만든다.
  const BatchOutcome({
    required this.outcomes,
    required this.unknowns,
    required this.shortfalls,
    required this.held,
    required this.alertCodes,
    this.deferred = const <CashShortfall>[],
    this.warnings = const <String>{},
  });

  /// 낸(또는 거부 · 건너뜀 · 차단된) 의도의 결과 — 실행 순서.
  final List<ExecutionOutcome> outcomes;

  /// 결과 불명 — 원장에 UNKNOWN(04 §3-3 · P0).
  final List<OrderOutcomeUnknown> unknowns;

  /// 예수금이 모자라 줄인 매수(🆕 R435 [deferred] 로 넘긴 몫도 들어 있다).
  final List<CashShortfall> shortfalls;

  /// 🆕 R435 — 그 가운데 같은 계좌의 매도가 덜 팔려 다음 거래일로 넘긴 몫(원장에 적었다 · `missingQuantity` = 넘긴 수량).
  final List<CashShortfall> deferred;

  /// 내지 않고 보류한 초안과 사유(`BROKER_UNMAPPED` · `CASH_UNAVAILABLE` · 🆕 `STALE_ORDERS` · `STALE_GUARD_UNAVAILABLE`).
  /// 🆕 R417(01 §8 미결 538) 하나라도 있으면 오전 배치 잡(`KrOrderJobs.runOpen`)이 `STALE_ORDERS_HELD`(P1)를 낸다.
  final List<(OrderIntentDraft, String)> held;

  /// 이 배치의 알림 코드(코드마다 한 번 · 발송은 E11).
  final Set<String> alertCodes;

  /// 🆕 R342 — 막지 않은 경고(모의의 SAF-309 `SAF309_WARN_*` · 코드마다 한 번 · 잡 메모에 남는다).
  final Set<String> warnings;
}

/// `kr_order` 2단계(R33 D10 · R35 V8). [brokers] 키 = 계좌 별칭 · [limitStateFor] = 그 초안의 한도 입력(호출자) ·
/// 🆕 R435 [sellWait] = 살 것도 있는 계좌의 매도 체결을 얼마나 기다리나(안 넣으면 한 번만 본다 — 덜 팔린 몫을 넘기는 것은 같다).
Future<BatchOutcome> runOrderBatch(
  List<OrderIntentDraft> drafts, {
  required Map<String, OrderBroker> brokers,
  required OrderLedger ledger,
  required Future<LimitState> Function(OrderIntentDraft draft) limitStateFor,
  required LimitConfig limitConfig,
  required double buyCostRate,
  required ExecPolicy execPolicy,
  required OperatingMode operatingMode,
  required String configHash,
  required LeaseGate lease,
  required PotAccountGate potGate,
  AdviceSink? advice,
  SellWait sellWait = const SellWait.none(),
}) async {
  final bool real =
      execPolicy == ExecPolicy.execute &&
      operatingMode == OperatingMode.autoTrade;
  final List<ExecutionOutcome> outcomes = <ExecutionOutcome>[];
  final List<OrderOutcomeUnknown> unknowns = <OrderOutcomeUnknown>[];
  final List<CashShortfall> shortfalls = <CashShortfall>[];
  final List<CashShortfall> deferred = <CashShortfall>[];
  final List<(OrderIntentDraft, String)> held = <(OrderIntentDraft, String)>[];
  final Set<String> alerts = <String>{};
  final Set<String> warnings = <String>{};

  final List<String> accounts = <String>{
    for (final OrderIntentDraft d in drafts) d.account,
  }.toList()..sort();
  for (final String account in accounts) {
    final List<OrderIntentDraft> mine = <OrderIntentDraft>[
      for (final OrderIntentDraft d in drafts)
        if (d.account == account) d,
    ];
    final OrderBroker? broker = brokers[account];
    if (broker == null) {
      held.addAll(<(OrderIntentDraft, String)>[
        for (final OrderIntentDraft d in mine) (d, 'BROKER_UNMAPPED'),
      ]);
      continue;
    }
    final ExecutionContext ctx = ExecutionContext(
      ledger: ledger,
      broker: broker,
      limitConfig: limitConfig,
      execPolicy: execPolicy,
      operatingMode: operatingMode,
      configHash: configHash,
      lease: lease,
      potGate: potGate,
      advice: advice,
    );
    // 결과 불명 = null.
    Future<ExecutionOutcome?> run(OrderIntentDraft d) async {
      // 🆕 R342 — 모의 경고만 모은다(막는 자리 = 순서기 3.5 하나).
      final Saf309Verdict? pot = potGate.order(
        strategyId: d.strategyId,
        account: d.account,
        side: d.side,
      );
      if (pot?.decision == Saf309Decision.warnAllow) warnings.add(pot!.code);
      // 한도 입력을 못 재면 빈 입력으로 탄다 — 4단계가 RISK_UNAVAILABLE 로 거부한다(fail-closed · 행이 남는다).
      LimitState state;
      try {
        state = await limitStateFor(d);
      } on Object {
        state = _unmeasured;
      }
      try {
        final ExecutionOutcome o = await executeIntent(d, state, ctx);
        outcomes.add(o);
        final String? code = o.alertCode;
        if (code != null) alerts.add(code);
        return o;
      } on OrderOutcomeUnknown catch (e) {
        unknowns.add(e);
        alerts.add(AlertCodes.orderOutcomeUnknown);
        return null;
      }
    }

    // 🆕 E10e1 다음 날 가드(04 §3-1 ③ ⑤ · R38 Z8) — 첫 주문 앞에 오늘 체결조회 한 번 · 지난 날 원주문이 보이면 보류.
    final TradeDate today = mine.first.executionDate;
    String? guard;
    List<DailyFillRow> before = const <DailyFillRow>[];
    try {
      before = await broker.dailyFills(today);
      if (staleOrderRows(before, today).isNotEmpty) guard = 'STALE_ORDERS';
    } on Object {
      guard = 'STALE_GUARD_UNAVAILABLE'; // fail-closed
    }
    if (guard != null) {
      held.addAll(<(OrderIntentDraft, String)>[
        for (final OrderIntentDraft d in mine) (d, guard),
      ]);
      continue;
    }

    final List<OrderIntentDraft> sells = <OrderIntentDraft>[
      for (final OrderIntentDraft d in mine)
        if (d.side == OrderSide.sell) d,
    ];
    final List<OrderIntentDraft> buys = <OrderIntentDraft>[
      for (final OrderIntentDraft d in mine)
        if (d.side == OrderSide.buy) d,
    ];
    Future<Decimal?> readCash() async {
      try {
        return await broker.orderableCashKrw();
      } on Object {
        return null;
      }
    }

    // ① 매도 전부(🆕 R435 살 것도 있으면 매도 앞 예수금부터 — 팔린 돈이 들어왔는지 견준다).
    final SellWatch watch = SellWatch(
      broker,
      today: today,
      before: before,
      sellCostRate: buyCostRate,
      cashBefore: real && sells.isNotEmpty && buys.isNotEmpty
          ? await readCash()
          : null,
    );
    for (final OrderIntentDraft d in sells) {
      final ExecutionOutcome? o = await run(d);
      if (o == null || o.status == ExecutionStatus.submitted) {
        watch.sent(
          d,
          quantity: o?.quantity ?? d.quantity,
          orderNo: o?.brokerOrderNo,
        );
      }
    }
    if (buys.isEmpty) continue;
    // ② 매도 체결 확인(🆕 R435) → 예수금 → ③ 매수(비례 축소).
    final SellMoney money = real && !watch.isEmpty
        ? await watch.settle(sellWait)
        : (cash: await readCash(), owed: Decimal.zero);
    final Decimal? cash = money.cash;
    if (cash == null) {
      held.addAll(<(OrderIntentDraft, String)>[
        for (final OrderIntentDraft d in buys) (d, 'CASH_UNAVAILABLE'),
      ]);
      continue;
    }
    final CashFit fit = fitBuysToCash(buys, cash, buyCostRate);
    shortfalls.addAll(fit.shortfalls);
    // 🆕 R435 못 산 몫 가운데 아직 안 들어온 매도 대금으로 샀을 만큼 = 다음 거래일로 넘길 몫(나머지 = 매도와 상관없는 부족 · LF10).
    // 🔴 계절 분할은 넘기지 않는다 — 다음 분할 날이 «목표 − 앞날 계획»으로 스스로 메운다(03 §5-3-1 · 결합 id 도 이월하지 않는다).
    final Map<String, int> later = <String, int>{
      if (money.owed > Decimal.zero)
        for (final OrderIntentDraft d in fitBuysToCash(
          <OrderIntentDraft>[
            for (final CashShortfall s in fit.shortfalls)
              s.draft.withQuantity(s.missingQuantity),
          ],
          cash - _costOf(fit.fitted, buyCostRate) + money.owed,
          buyCostRate,
        ).fitted)
          if (!isSeasonalDecision(d.logicalDecisionId))
            d.idempotencyKey: d.quantity,
    };
    final Map<String, OrderIntentDraft> now = <String, OrderIntentDraft>{
      for (final OrderIntentDraft d in fit.fitted) d.idempotencyKey: d,
    };
    for (final OrderIntentDraft d in buys) {
      final OrderIntentDraft? sending = now[d.idempotencyKey];
      if (later[d.idempotencyKey] case final int left) {
        // 🔴 내기 전에 적는다 — 내다가 앱이 죽어도 몫이 남는다.
        final int quantity = sending?.quantity ?? 0;
        await ledger.insertIntent(
          sellUnfilledRow(
            d,
            sending: quantity,
            later: left,
            configHash: configHash,
            execPolicy: execPolicy,
            operatingMode: operatingMode,
          ),
        );
        deferred.add(
          CashShortfall(
            d.withQuantity(quantity + left),
            fittedQuantity: quantity,
          ),
        );
      }
      if (sending != null) await run(sending);
    }
  }
  return BatchOutcome(
    outcomes: outcomes,
    unknowns: unknowns,
    shortfalls: shortfalls,
    held: held,
    alertCodes: alerts,
    deferred: deferred,
    warnings: warnings,
  );
}
