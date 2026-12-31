// 다 팔지 못한 계절 청산(🆕 R434 · 01 §8 미결 581 · 04 §3-1 v2.42 ③ «4월 청산 날을 놓치면 재판정 뒤 자동»).
//
// 🔴 셈은 여기 한 곳 — 평시 정리(닫을까) · 재개(넘길까) · 대상 원천(몇 주 낼까)이 같은 값을 본다.
// 🔴 끝 = 다음 계절 판정이 섰을 때(그 뒤의 A 보유는 그 판정의 몫이다) — 며칠이라는 새 수치를 두지 않는다.

import 'dart:convert';
import 'dart:math' show max, min;

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show OrderSide, TradeDate;
import 'package:sqlite3/sqlite3.dart';

import 'advice_sql.dart' show strandedReservedSql;

/// 계절 청산 [decisionId] 가 아직 못 판 주수 — 목표 − [before] 앞의 누적 체결과 지금 보유 가운데 작은 쪽.
///
/// 청산이 아니거나 가장 최근 계절 판정이 아니면 0.
/// 🔴 보유로 자르는 까닭 = 다른 매도와 합쳐 나간 몫(결합 id)과 직접 판 몫은 누적 체결에 잡히지 않는다.
Future<int> unsoldSeasonalExit(
  Database db,
  CarryLedger carry,
  String decisionId, {
  required TradeDate before,
}) async {
  final ResultSet last = db.select(
    'SELECT decision_id, trigger_snapshot FROM rebalance_event '
    "WHERE kind = 'SEASONAL' ORDER BY trade_date DESC LIMIT 1",
  );
  if (last.isEmpty || last.first['decision_id'] != decisionId) return 0;
  final Map<String, Object?> t = jsonDecode(
    last.first['trigger_snapshot'] as String,
  ) as Map<String, Object?>;
  if (t['side'] != OrderSide.sell.wire) return 0;
  final String symbol = t['a_symbol']! as String;
  final SplitProgress p = await carry.splitProgress(
    decisionId,
    strategyId: P0sStrategyIds.sleeveA,
    symbol: symbol,
    before: before,
  );
  final int held =
      db.select(
            'SELECT COALESCE(SUM(quantity), 0) AS q FROM positions '
            "WHERE market = 'KR' AND strategy_id = ? AND symbol = ?",
            <Object?>[P0sStrategyIds.sleeveA, symbol],
          ).single['q']!
          as int;
  return max(0, min((t['target_shares']! as int) - p.filled, held));
}

/// 계절 판정 [decisionId] 의 종목에 결과를 아직 모르는 주문이 있나 — 접수 도중 · 결과 모름 · 접수돼 아직 열린 것(어느 결정 · 어느 날이든).
///
/// 🔴 있으면 청산의 남은 몫을 내지 않는다 — 이미 팔렸을 수 있다(두 번 판다).
bool seasonalExitUnsettled(Database db, String decisionId) => db.select(
  'SELECT 1 FROM order_intents i JOIN rebalance_event e '
  "ON e.kind = 'SEASONAL' AND i.symbol = json_extract(e.trigger_snapshot, '\$.a_symbol') "
  "WHERE e.decision_id = ? AND i.market = 'KR' "
  "AND (i.status IN ('UNKNOWN', 'SUBMITTING', 'SUBMITTED', 'PARTIAL') OR ${strandedReservedSql('i')}) LIMIT 1",
  <Object?>[decisionId],
).isNotEmpty;
