// «나가지 않은 주문인가» — 결과 모를 주문을 닫기 전에 보는 조건(04 §3-1 ③-8 · §3-3 · 01 §8 미결 518 · 539 · 설계 13 §8 R410 · R417).
//
// 조회에 없다는 것만으로 닫으면 실제로 산 주문을 «없다»고 적을 수 있다(조회 행이 늦거나 빠진 날). 그러면 장부에는 보유가 없는데 현금만
// 줄어 그날 저녁 평가가 거짓 손실이 되고, 같은 종목을 또 살 수 있다 → 증권사 보유가 장부와 같을 때만 닫는다.
//
// 🔴 번호 있는 주문([resolveMissingOrders])과 번호 없는 주문([resolveUnknownOrders])이 같은 이 판정을 쓴다 — 한쪽만 느슨해지지 않게.
// 🔵 하나 = 한 회차. 계좌마다 잔고를 한 번만 읽는다(다음 회차 = 새로 만든다).

import 'package:domain_contracts/domain_contracts.dart';

import 'reconcile.dart' show BrokerBalanceSource, LedgerHolding;

/// 판정에 쓰는 원장 포트 — 구현 = data_sync `SqliteOrderLedger`.
abstract interface class UnsentOrderLedger {
  /// 그 계좌 · 종목에 [side] 의 **반대** 방향이고 결과를 아직 모르는 주문이 있나(SUBMITTING · SUBMITTED · PARTIAL · UNKNOWN · 날 무관).
  Future<bool> oppositeUnsettled(String account, String symbol, OrderSide side);

  /// KR 보유(전략 · 종목별).
  Future<List<LedgerHolding>> krHoldings();
}

/// 판정.
enum UnsentVerdict {
  /// 증권사 보유 = 장부 보유 — 나가지 않은 것으로 닫아도 된다.
  unsent,

  /// 보유가 다르거나 반대 방향의 결과 모를 주문이 있다 — 닫지 않는다(사람이 본다).
  contradicted,

  /// 잔고를 못 읽었다 — 모른다(다음 회차에 다시).
  unreadable,
}

/// 한 회차의 «나가지 않은 주문인가» 판정기.
class UnsentOrderCheck {
  /// 판정기를 만든다. [balances] = 계좌 별칭 → 잔고 원천 · [accountByStrategy] = 전략 → 계좌 별칭.
  UnsentOrderCheck({
    required this.ledger,
    required this.balances,
    required this.accountByStrategy,
  });

  /// 원장.
  final UnsentOrderLedger ledger;

  /// 계좌 별칭 → 잔고 원천.
  final Map<String, BrokerBalanceSource> balances;

  /// 전략 → 계좌 별칭(장부 보유를 계좌로 모은다).
  final Map<String, String> accountByStrategy;

  final Map<String, Map<String, int>?> _heldAt = <String, Map<String, int>?>{};

  Future<Map<String, int>?> _brokerHoldings(String account) async {
    if (_heldAt.containsKey(account)) return _heldAt[account];
    try {
      return _heldAt[account] = (await balances[account]!.balance()).holdings;
    } on Object {
      return _heldAt[account] = null;
    }
  }

  /// [account] 의 [symbol] [side] 주문이 나가지 않았다고 볼 수 있나.
  Future<UnsentVerdict> verdict(
    String account,
    String symbol,
    OrderSide side,
  ) async {
    if (await ledger.oppositeUnsettled(account, symbol, side)) {
      return UnsentVerdict.contradicted;
    }
    final Map<String, int>? atBroker = await _brokerHoldings(account);
    if (atBroker == null) return UnsentVerdict.unreadable;
    int inLedger = 0;
    for (final LedgerHolding h in await ledger.krHoldings()) {
      if (h.symbol == symbol && accountByStrategy[h.strategyId] == account) {
        inLedger += h.quantity;
      }
    }
    return inLedger == (atBroker[symbol] ?? 0)
        ? UnsentVerdict.unsent
        : UnsentVerdict.contradicted;
  }
}
