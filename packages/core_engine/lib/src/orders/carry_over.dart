// 이월 — 일 마감 실효 수량을 다음 세션 대상으로(계절 밖 D6) · 계절 분할 진행(D8). 03 §5-3-1 v2.38 · §5-4 v2.38 ·
// 04 §3-1 ③ ④ v2.38 · 설계 13 §8 R33 D6 · D8 · R39 T2~T4 · R417.
//
// 🔴 계절 밖(B · C · POT · 입금)은 첫 세션 포함 **총 3세션**까지 — 그래도 남으면 버리고 P1 · 다음 월말 판정이 흡수한다.
//    지정가는 매일 다시 매긴다(초안기가 그날 시세로).
// 🔴 계절 분할(`SEAS-A-IN` · `SEAS-A-OUT`)은 이월하지 않는다 — 다음 분할 날의 몫이 «앞날 계획 합 · 체결 합»으로 정해지고
//    마지막 날 «목표 − 누적 체결»이 남은 것을 모은다(`splitDay`).
// 🔴 🆕 R417(01 §8 미결 535 ⓑ) 상한은 «낸 날 수»가 아니라 **첫 집행일부터 센 세션**이다 — 가운데 하루를 놓쳐도 셋째 세션에는 다시 내고,
//    넷째 세션으로 늘어나지는 않는다. 그래서 앞 세션 하나가 아니라 상한 안의 실효를 모두 본다([carryOverOn]).
// 🔴 두 번 사지 않는다 — 뒷날 같은 몫을 이미 다시 냈거나 새 월말 계획이 섰으면([ExpiredIntent.superseded]) 다시 내지 않는다.
// 🆕 R433(01 §8 미결 575 ⓑ) — 다시 내려다 브로커에 닿기 전에 «잠깐 막힌» 의도(`isTemporaryOrderBlock`)는 다시 낸 것이 아니다: 상한 안의
//    다음 세션에 또 낸다(막힌 그날 안에는 아니다 — [ExpiredIntent.blockedOn]). 상한은 그대로 첫 집행일부터 센다.
// 🆕 R435(01 §8 미결 578) — 실효된 주문만이 아니라 **같은 계좌의 매도가 덜 팔려 못 산 매수 몫**도 같은 상한으로 넘긴다: 배치가 그 매수를 내기
//    직전에 건너뜀(SKIPPED) 행 하나로 적고([sellUnfilledRow]), 다음 세션은 «사려던 수량 − 그날 같은 결정으로 적힌 주문 수량»만 낸다.
//    나갔는지 모르는 주문도 빼므로 두 번 사지 않고, 매수를 내다 앱이 죽어도 몫이 남는다.
// 🔴 이월 의도도 NR-1 1~9 를 처음부터 탄다 — 결정 id = `{논리 id}@{다음 집행일}`(날마다 새 키).

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';

import '../calendar/exchange_calendar.dart';
import '../risk/limits.dart';
import 'execute_intent.dart' show isTemporaryOrderBlock;
import 'order_draft.dart';
import 'order_ports.dart' show IntentRow, IntentStatus;
import 'split_execution.dart';

/// 계절 밖 이월의 세션 상한(첫 세션 포함 — D6).
const int kCarrySessionLimit = 3;

/// 🆕 R435 — 같은 계좌의 매도가 덜 팔려 못 산 몫을 적은 건너뜀(SKIPPED) 행의 사유 머리.
const String kSellUnfilledPrefix = 'SELL_UNFILLED: ';

final RegExp _sellUnfilled = RegExp(
  '^$kSellUnfilledPrefix'
  r'(\d+)주 가운데 ',
);

/// 그 행의 decision_id 접미 — 그날 실제로 낸 매수와 멱등키가 다르다(논리 id · 집행일은 같다).
const String _sellUnfilledSuffix = '#SELL_UNFILLED';

/// 🆕 R435 — [buy](사려던 매수 · 수량 = [sending] + [later])에서 매도 대금을 못 받아 다음 거래일로 넘기는 [later] 주의 행.
///
/// 🔴 [buy] 를 내기 **전에** 적는다 — 내다가 앱이 죽어도 몫이 남는다. [sending] = 지금 낼 수량(0 = 한 주도 못 낸다).
IntentRow sellUnfilledRow(
  OrderIntentDraft buy, {
  required int sending,
  required int later,
  required String configHash,
  required ExecPolicy execPolicy,
  required OperatingMode operatingMode,
}) => IntentRow.fromDraft(
  OrderIntentDraft(
    executionDate: buy.executionDate,
    account: buy.account,
    strategyId: buy.strategyId,
    symbol: buy.symbol,
    side: buy.side,
    quantity: later,
    orderType: buy.orderType,
    limitPrice: buy.limitPrice,
    sizingPrice: buy.sizingPrice,
    logicalDecisionId: buy.logicalDecisionId,
    decisionId: '${buy.decisionId}$_sellUnfilledSuffix',
    instrument: buy.instrument,
  ),
  status: IntentStatus.skipped,
  configHash: configHash,
  execPolicy: execPolicy,
  operatingMode: operatingMode,
  errorMessage:
      '$kSellUnfilledPrefix${sending + later}주 가운데 $later주 — 같은 계좌의 매도가 다 팔리지 않아 다음 거래일로 넘긴다',
);

/// 🆕 R435 — 매도가 덜 팔려 못 산 몫의 행인가.
bool isSellUnfilled(IntentStatus status, String? message) =>
    status == IntentStatus.skipped &&
    (message ?? '').startsWith(kSellUnfilledPrefix);

/// 🆕 R435 — [day] 의 그 행([message])에 아직 남은 몫 = 사려던 수량 − 그날 같은 결정([sharesDecision]) · 전략 · 종목([same] = 집행일 ·
/// 상태 · 사유 · 수량)으로 적힌 다른 주문의 수량. 원장 구현들이 같이 쓴다(규칙은 여기 하나).
/// 🔴 결과를 몰라도(접수 도중 · 결과 불명) · 거절됐어도 뺀다 = 덜 사는 쪽. 브로커에 닿기 전에 «잠깐 막힌» 것만 빼지 않는다(나가지 않은 것이
/// 확실하다 — [retriesOf] 와 같은 뜻). 꼴이 틀리면 StateError(우리가 적은 행이다).
int sellUnfilledLeft(
  String message,
  TradeDate day,
  Iterable<(TradeDate, IntentStatus, String?, int)> same,
) {
  final RegExpMatch? m = _sellUnfilled.firstMatch(message);
  if (m == null) throw StateError('못 산 몫의 꼴이 틀렸다: $message');
  int left = int.parse(m[1]!);
  for (final (TradeDate d, IntentStatus status, String? why, int quantity)
      in same) {
    if (d == day &&
        !isSellUnfilled(status, why) &&
        !_blockedBeforeBroker(status, why)) {
      left -= quantity;
    }
  }
  return left < 0 ? 0 : left;
}

/// 실효된 의도 하나(이월 후보 · R39 T2) · 🆕 R435 매도가 덜 팔려 못 산 몫도 같은 꼴로 온다.
class ExpiredIntent {
  /// 후보를 만든다.
  const ExpiredIntent({
    required this.intentId,
    required this.logicalDecisionId,
    required this.strategyId,
    required this.symbol,
    required this.side,
    required this.expiredQty,
    required this.firstSession,
    this.superseded = false,
    this.blockedOn,
    this.unfunded = false,
    this.limitPrice,
  });

  /// 의도 id.
  final String intentId;

  /// 논리 id(decision_id 의 `@` 앞 — 순매매 결합 id 그대로).
  final String logicalDecisionId;

  /// strategy_id · 종목.
  final String strategyId, symbol;

  /// 방향.
  final OrderSide side;

  /// 실효 수량(주문 − 누적 체결 − 취소 확인) · 🆕 R435 못 산 몫 = [sellUnfilledLeft].
  final int expiredQty;

  /// 🆕 R417 같은 결정([sharesDecision]) · 전략 · 종목의 첫 집행일(= 이월 상한의 기준).
  final TradeDate firstSession;

  /// 🆕 R417 이 실효를 갈음한 것이 있나 — 뒷날 같은 결정([sharesDecision]) · 전략 · 종목의 의도 · 뒷날 집행하는 새 월말 계획.
  /// 🔴 참이면 다시 내지 않는다(그쪽이 남은 몫을 맡는다 — 또 내면 두 번 산다).
  /// 🆕 R433 «잠깐 막힘»으로 끝난 뒷날 의도는 세지 않는다([retriesOf]) — 나갔거나 나갔을 수 있는 것은 모두 센다.
  final bool superseded;

  /// 🆕 R433 이 몫을 다시 내다 «잠깐 막힌» 마지막 날(없으면 null) — 그날 안에는 다시 내지 않는다([carryOverOn]).
  final TradeDate? blockedOn;

  /// 🆕 R452(01 §8 미결 616) 매도 대금이 안 들어와 못 산 몫인가([isSellUnfilled] — 아니면 냈다가 실효된 주문이다).
  final bool unfunded;

  /// 🆕 R452 그날의 지정가(시장가 = null) — 이 몫을 사는 데 얼마가 모자랐나.
  final Decimal? limitPrice;

  /// 계절 분할 결정인가(이월하지 않는다 — 순매매 결합 id 의 한 조각이라도 계절이면 계절이다).
  bool get isSeasonal => isSeasonalDecision(logicalDecisionId);
}

/// 계절 분할 결정인가([ExpiredIntent.isSeasonal]).
bool isSeasonalDecision(String logicalDecisionId) => logicalDecisionId
    .split('+')
    .any(
      (String p) => p.startsWith('SEAS-A-IN-') || p.startsWith('SEAS-A-OUT-'),
    );

/// decision_id(`{논리 id}@{집행일}`)의 논리 id — `@` 가 없으면 ArgumentError.
String logicalIdOf(String decisionId) {
  final int at = decisionId.indexOf('@');
  if (at < 1) {
    throw ArgumentError.value(
      decisionId,
      'decisionId',
      '`{논리 id}@{집행일}` 꼴이 아니다',
    );
  }
  return decisionId.substring(0, at);
}

/// 🆕 R417 두 논리 id 가 같은 결정에서 나왔나 — 순매매 결합 id(`A+B`)는 한 조각이라도 겹치면 같다.
///
/// 🔴 결합 id 는 날마다 짝이 달라질 수 있다(어제 `A` · 오늘 `A+B`) — 글자가 같은지만 보면 어제 몫을 이미 다시 냈는데 모른다.
bool sharesDecision(String logicalA, String logicalB) {
  final Set<String> parts = logicalA.split('+').toSet();
  return logicalB.split('+').any(parts.contains);
}

// 브로커에 닿기 전에 «잠깐 막힌» 의도인가 — 나가지 않은 것이 확실하다.
bool _blockedBeforeBroker(IntentStatus status, String? message) =>
    (status == IntentStatus.rejected || status == IntentStatus.skipped) &&
    isTemporaryOrderBlock(message);

/// 🆕 R433(01 §8 미결 575 ⓑ) — [day] 에 실효된 몫을 뒷날 다시 내려 한 의도들([later] = 같은 결정 · 전략 · 종목의 집행일 · 상태 · 사유)을
/// 본다. 원장 구현들이 같이 쓴다(규칙은 여기 하나).
///
/// `reissued` = 하나라도 나갔거나 나갔을 수 있거나 날이 바뀌어도 같은 거부다 → 그쪽이 남은 몫을 맡는다. `blockedOn` = 브로커에 닿기 전에
/// «잠깐 막힌»([isTemporaryOrderBlock] · 상태 REJECTED · SKIPPED) 마지막 날.
({bool reissued, TradeDate? blockedOn}) retriesOf(
  TradeDate day,
  Iterable<(TradeDate, IntentStatus, String?)> later,
) {
  bool reissued = false;
  TradeDate? blockedOn;
  for (final (TradeDate d, IntentStatus status, String? message) in later) {
    if (d.yyyyMmDd.compareTo(day.yyyyMmDd) <= 0) continue;
    if (!_blockedBeforeBroker(status, message)) {
      reissued = true;
    } else if (blockedOn == null ||
        d.yyyyMmDd.compareTo(blockedOn.yyyyMmDd) > 0) {
      blockedOn = d;
    }
  }
  return (reissued: reissued, blockedOn: blockedOn);
}

/// 이월 계획 결과.
class CarryPlan {
  /// 결과를 만든다.
  const CarryPlan({
    required this.targets,
    required this.dropped,
    required this.seasonal,
    this.carried = const <ExpiredIntent>[],
  });

  /// 다음 세션 대상(초안기 입력).
  final List<OrderTarget> targets;

  /// 세션 상한이 지나 버린 것(P1 · 다음 월말이 흡수).
  final List<ExpiredIntent> dropped;

  /// 계절 분할 — 이월하지 않고 분할 규칙이 맡는다.
  final List<ExpiredIntent> seasonal;

  /// 🆕 R452 [targets] 가 나온 실효들(같은 차례) — 배치가 «앞날 못 산 몫의 돈이 이제 들어왔나»를 본다(`runOrderBatch`).
  final List<ExpiredIntent> carried;
}

/// 실효 → 오늘 대상(R39 T3 · 순수). [instruments] 에 없는 종목은 개별주(fail-closed).
///
/// [oldestFirst] = 아직 상한 안인 가장 이른 첫 집행일(오늘이 상한째 세션인 것) — 그 앞에 시작한 것은 버린다.
CarryPlan planCarryOver(
  Iterable<ExpiredIntent> expired, {
  required TradeDate oldestFirst,
  Map<String, InstrumentKind> instruments = const <String, InstrumentKind>{},
}) {
  final List<OrderTarget> targets = <OrderTarget>[];
  final List<ExpiredIntent> dropped = <ExpiredIntent>[];
  final List<ExpiredIntent> seasonal = <ExpiredIntent>[];
  final List<ExpiredIntent> carried = <ExpiredIntent>[];
  for (final ExpiredIntent e in expired) {
    if (e.expiredQty < 1 || e.superseded) continue;
    if (e.isSeasonal) {
      seasonal.add(e);
    } else if (e.firstSession.yyyyMmDd.compareTo(oldestFirst.yyyyMmDd) < 0) {
      dropped.add(e);
    } else {
      carried.add(e);
      targets.add(
        OrderTarget(
          logicalDecisionId: e.logicalDecisionId,
          strategyId: e.strategyId,
          symbol: e.symbol,
          side: e.side,
          sizing: ShareSizing(e.expiredQty),
          instrument: instruments[e.symbol] ?? InstrumentKind.stock,
        ),
      );
    }
  }
  return CarryPlan(
    targets: targets,
    dropped: dropped,
    seasonal: seasonal,
    carried: carried,
  );
}

/// 🆕 R417 오늘([today])의 이월 — 상한 안의 앞 세션마다 실효를 모아 판정한다(하루를 놓쳐도 셋째 세션에 다시 낸다).
///
/// 🔵 같은 몫이 두 날에 실효됐으면 앞날 것은 [ExpiredIntent.superseded] 라 뒷날 것만 남는다.
/// 🔴 🆕 R433 — 오늘 다시 내려다 막힌 몫은 오늘 또 내지 않는다(같은 날 두 번째 회차 · 멱등키가 같다).
Future<CarryPlan> carryOverOn(
  CarryLedger ledger, {
  required TradeDate today,
  required ExchangeCalendar kr,
  Map<String, InstrumentKind> instruments = const <String, InstrumentKind>{},
}) async => planCarryOver(
  <ExpiredIntent>[
    for (int back = kCarrySessionLimit - 1; back >= 1; back--)
      for (final ExpiredIntent e in await ledger.expiredIntents(
        kr.nthSessionBefore(today, back),
      ))
        if (e.blockedOn != today) e,
  ],
  oldestFirst: kr.nthSessionBefore(today, kCarrySessionLimit - 1),
  instruments: instruments,
);

/// 계절 분할의 앞날 진행(R39 T4) — 그 논리 id 의 앞 집행일 의도 수량 합 · 체결 합.
class SplitProgress {
  /// 진행을 만든다.
  const SplitProgress({required this.planned, required this.filled});

  /// 앞날에 낸 수량 합(SKIPPED · 1~5단계 거부 제외).
  final int planned;

  /// 앞날에 체결된 수량 합.
  final int filled;
}

/// 이월 원장 포트(R39 T2 · T4) — 구현 = data_sync `SqliteOrderLedger`.
abstract interface class CarryLedger {
  /// 그 집행일의 EXPIRED 의도(실효 수량 · 첫 집행일 · 갈음 여부 포함 — 🆕 R417) · 🆕 R435 매도가 덜 팔려 못 산 몫([isSellUnfilled])도.
  Future<List<ExpiredIntent>> expiredIntents(TradeDate tradeDate);

  /// [logicalDecisionId] 의 [before] 앞 집행일 진행.
  Future<SplitProgress> splitProgress(
    String logicalDecisionId, {
    required String strategyId,
    required String symbol,
    required TradeDate before,
  });
}

/// 🆕 R452(01 §8 미결 616) «취소됨»으로 끝난 매도의 안 팔린 몫 — [limitPrice] = 그날의 지정가(시장가 = null · 값을 모른다).
typedef CancelledSell = ({String account, int unsold, Decimal? limitPrice});

/// 🆕 R452 취소된 매도를 읽는 원장.
abstract interface class CancelledSellLedger {
  /// [from] 부터 [before] 앞까지의 집행일에 «취소됨»으로 끝난 매도들.
  Future<List<CancelledSell>> cancelledSells({
    required TradeDate from,
    required TradeDate before,
  });
}

/// 🆕 R452 [carry] 가 다시 내는 «매도 대금이 안 들어와 못 산 몫» 가운데 영영 안 들어올 돈(계좌 별칭 → 원 · 비용 앞 · 값을 모르면 null).
///
/// 취소된 매도는 다시 내지 않는다. 팔린 매도의 돈은 들어온 것이고, 실효된 매도는 오늘 다시 내므로 오늘의 셈이 본다(둘 다 여기 없다).
Future<Map<String, Decimal?>> cancelledSellsOf(
  CancelledSellLedger ledger,
  CarryPlan carry, {
  required TradeDate today,
}) async {
  TradeDate? from;
  for (final ExpiredIntent e in carry.carried) {
    if (!e.unfunded) continue;
    if (from == null || e.firstSession.yyyyMmDd.compareTo(from.yyyyMmDd) < 0) {
      from = e.firstSession;
    }
  }
  if (from == null) return const <String, Decimal?>{};
  final Map<String, Decimal?> out = <String, Decimal?>{};
  for (final (:String account, :int unsold, :Decimal? limitPrice)
      in await ledger.cancelledSells(from: from, before: today)) {
    final Decimal? sum = out.containsKey(account) ? out[account] : Decimal.zero;
    out[account] = sum == null || limitPrice == null
        ? null
        : sum + Decimal.fromInt(unsold) * limitPrice;
  }
  return out;
}

/// 오늘의 계절 분할 몫 — 원장 진행을 `splitDay` 에 넣는다(R39 T4).
///
/// 🟡 «앞날 계획»은 실제 낸 수량이다(예수금 축소로 줄면 앞이 덜 무거워진다 — 마지막 날이 메운다).
/// 🆕 R504 — 앞날에 낸 · 산 것이 목표를 넘어도(축소 진입 · 안내보다 많이 산 날) 남은 몫만 낸다(`splitDay`).
Future<SplitDay> seasonalShareToday(
  CarryLedger ledger, {
  required String logicalDecisionId,
  required String strategyId,
  required String symbol,
  required int target,
  required List<TradeDate> executionDays,
  required TradeDate today,
}) async {
  final int dayIndex = executionDays.indexOf(today);
  if (dayIndex < 0) {
    throw ArgumentError.value(today, 'today', '분할 집행일이 아니다');
  }
  final SplitProgress p = await ledger.splitProgress(
    logicalDecisionId,
    strategyId: strategyId,
    symbol: symbol,
    before: today,
  );
  return splitDay(
    target: target,
    days: executionDays.length,
    dayIndex: dayIndex,
    plannedBefore: dayIndex == 0 ? 0 : p.planned,
    filledBefore: dayIndex == 0 ? 0 : p.filled,
  );
}
