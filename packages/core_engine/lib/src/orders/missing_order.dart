// 주문번호가 있는 UNKNOWN 을 끝내는 길(04 §3-1 ③-8 · 01 §8 미결 518 · 설계 13 §8 R410).
//
// 접수 응답(주문번호)은 받았는데 일 마감 조회에 원주문 행이 없던 의도다(`ORDER_MISSING`). 맞출 번호는 있으니 [resolveUnknownOrders]
// (번호 없는 것)의 몫이 아니고, 열린 주문이 아니라 마감(`runFillSync`)도 다시 묻지 않았다 — 풀 길이 없었다.
//
// 🔴 집행일이 지난 것만 본다 — KR 지정가는 그날 장이 끝나면 죽는다. 그날 안에 닫으면 아직 살아 있는 주문을 두고 또 살 수 있다.
// 🔴 행이 나오면 그대로 적는다(체결 · 실효 · 취소 — 마감과 같은 판정). 행이 없다는 것만으로 닫지 않는다: 같은 날 3분 이상 사이를 둔
//    두 번째 놓침 ∧ 적힌 체결 0 ∧ 같은 계좌 · 종목에 반대 방향의 결과 모를 주문 0 ∧ 증권사 보유 = 장부 보유, 넷이 다 맞을 때만.
//    하나라도 아니면 UNKNOWN 그대로(NR-1 2.5단계가 같은 종목 주문을 계속 막는다).
// 🔴 닫을 때 = REJECTED(`UNKNOWN_NOT_FOUND`) — 실효(EXPIRED)로 쓰면 다음 날 이월이 같은 주문을 자동으로 다시 낸다.

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';

import 'fill_sync.dart';
import 'fills.dart';
import 'order_ports.dart';
import 'reconcile.dart';
import 'unknown_resolution.dart';

/// 주문번호가 있는 UNKNOWN 의도 하나.
class MissingOrder {
  /// 의도를 만든다.
  const MissingOrder(this.intent, this.errorMessage);

  /// 의도([OpenIntent.status] = UNKNOWN).
  final OpenIntent intent;

  /// 지금 사유(«놓침» 표시가 앞에 붙어 있을 수 있다).
  final String? errorMessage;
}

/// 끝내는 데 쓰는 원장 포트 — 구현 = data_sync `SqliteOrderLedger`.
abstract interface class MissingOrderLedger
    implements FillLedger, UnknownLedger, ReconLedger {
  /// 집행일이 [before] 앞이고 브로커 주문이 있는 UNKNOWN 의도(집행일 · 예약 차례).
  Future<List<MissingOrder>> missingOrders(TradeDate before);

  /// 그 계좌 · 종목에 [side] 의 **반대** 방향이고 결과를 아직 모르는 주문이 있나(SUBMITTING · SUBMITTED · PARTIAL · UNKNOWN · 날 무관).
  Future<bool> oppositeUnsettled(String account, String symbol, OrderSide side);

  /// 닫기 — 브로커 주문이 있는 UNKNOWN → REJECTED(`UNKNOWN_NOT_FOUND: …`).
  Future<void> rejectMissing(String intentId, String message);
}

/// 실행 결과.
class MissingOrderReport {
  /// 결과를 만든다.
  const MissingOrderReport({
    required this.applied,
    required this.closed,
    required this.waiting,
    required this.kept,
    required this.unavailableAccounts,
  });

  /// 행이 나와 원장에 적은 판정.
  final List<FillVerdict> applied;

  /// 나가지 않은 것으로 닫은 의도.
  final List<OpenIntent> closed;

  /// 이번에도 행이 없다 — 두 번째 놓침을 기다린다.
  final List<OpenIntent> waiting;

  /// 두 번 놓쳤지만 닫을 수 없다(보유가 다르다 · 적힌 체결이 있다 · 반대 방향 주문 · 앞뒤가 안 맞는 응답) — 사람이 본다.
  final List<OpenIntent> kept;

  /// 체결조회나 잔고를 못 읽은 계좌(별칭).
  final Set<String> unavailableAccounts;
}

/// 집행일이 [today] 앞인 번호 있는 UNKNOWN 을 그 집행일로 다시 묻고 끝낸다(대상이 없으면 조회 0).
Future<MissingOrderReport> resolveMissingOrders({
  required MissingOrderLedger ledger,
  required Map<String, OrderBroker> brokers,
  required Map<String, BrokerBalanceSource> balances,
  required Map<String, String> accountByStrategy,
  required TradeDate today,
  required DateTime nowUtc,
  required FillCostRates costs,
  Duration missGap = kUnknownMissGap,
}) async {
  final DateTime now = nowUtc.toUtc();
  final List<FillVerdict> applied = <FillVerdict>[];
  final List<OpenIntent> closed = <OpenIntent>[];
  final List<OpenIntent> waiting = <OpenIntent>[];
  final List<OpenIntent> kept = <OpenIntent>[];
  final Set<String> unavailable = <String>{};
  final Map<(String, TradeDate), List<DailyFillRow>?> rowsOf =
      <(String, TradeDate), List<DailyFillRow>?>{};
  final Map<String, Map<String, int>?> heldAt = <String, Map<String, int>?>{};

  Future<List<DailyFillRow>?> rowsFor(OpenIntent it) async {
    final (String, TradeDate) key = (it.account, it.tradeDate);
    if (rowsOf.containsKey(key)) return rowsOf[key];
    try {
      return rowsOf[key] = await brokers[it.account]!.dailyFills(it.tradeDate);
    } on Object {
      return rowsOf[key] = null;
    }
  }

  Future<Map<String, int>?> brokerHoldings(String account) async {
    if (heldAt.containsKey(account)) return heldAt[account];
    try {
      return heldAt[account] = (await balances[account]!.balance()).holdings;
    } on Object {
      return heldAt[account] = null;
    }
  }

  for (final MissingOrder o in await ledger.missingOrders(today)) {
    final OpenIntent it = o.intent;
    final List<DailyFillRow>? rows = await rowsFor(it);
    if (rows == null) {
      unavailable.add(it.account);
      continue;
    }
    final RecordedFill? recorded = await ledger.recordedFill(it.brokerOrderNo);
    try {
      final FillVerdict v = reconcileFills(
        intents: <OpenIntent>[it],
        rows: rows,
        recorded: <String, RecordedFill>{it.brokerOrderNo: ?recorded},
        dayEnd: true,
      ).single;
      if (v.row != null) {
        await ledger.applyFill(
          FillApplication(
            verdict: v,
            costs: <({Decimal commission, Decimal tax})>[
              for (final FillDelta d in v.deltas) estimateFillCost(d, costs),
            ],
            seenAtUtc: now,
          ),
        );
        applied.add(v);
        continue;
      }
    } on StateError {
      // 앞뒤가 안 맞는 응답 · 매도가 보유를 넘음 — 적지도 닫지도 않는다(다른 주문의 회차까지 세우지 않는다).
      kept.add(it);
      continue;
    }
    switch (unknownMissStep(o.errorMessage, now, missGap: missGap)) {
      case UnknownMissStep.first:
        await ledger.noteUnknownMiss(
          it.intentId,
          withUnknownMiss(o.errorMessage, now),
        );
        waiting.add(it);
        continue;
      case UnknownMissStep.waiting:
        waiting.add(it);
        continue;
      case UnknownMissStep.second:
        break;
    }
    if ((recorded?.quantity ?? 0) > 0 ||
        await ledger.oppositeUnsettled(it.account, it.symbol, it.side)) {
      kept.add(it);
      continue;
    }
    final Map<String, int>? atBroker = await brokerHoldings(it.account);
    if (atBroker == null) {
      unavailable.add(it.account);
      continue;
    }
    int inLedger = 0;
    for (final LedgerHolding h in await ledger.krHoldings()) {
      if (h.symbol == it.symbol &&
          accountByStrategy[h.strategyId] == it.account) {
        inLedger += h.quantity;
      }
    }
    if (inLedger != (atBroker[it.symbol] ?? 0)) {
      kept.add(it);
      continue;
    }
    await ledger.rejectMissing(
      it.intentId,
      '$kUnknownNotFoundPrefix같은 날 두 번 조회에 없고 증권사 보유가 장부와 같다'
      '(${it.symbol} ${it.side.wire} ${it.quantity})',
    );
    closed.add(it);
  }
  return MissingOrderReport(
    applied: applied,
    closed: closed,
    waiting: waiting,
    kept: kept,
    unavailableAccounts: unavailable,
  );
}
