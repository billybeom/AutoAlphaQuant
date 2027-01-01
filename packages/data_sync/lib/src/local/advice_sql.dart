// 🆕 R493 — 투자 안내가 난 의도 · 안내를 따라 적은 체결을 읽는 SQL 조각(여러 곳이 같은 뜻으로 쓴다).
//
// 🔴 안내 행이 없으면(= 자동 매매) 모든 조각이 종전과 글자 그대로 같은 결과를 낸다.

import 'fill_sign_sql.dart' show signedFillSql;

/// 의도 [a] 에 안내가 났나 — 안내 모드의 의도는 `RESERVED` 로 남고 진행은 `advice` 가 말한다(접수 도중 멈춘 것이 아니다).
String hasAdviceSql(String a) =>
    'EXISTS (SELECT 1 FROM advice av WHERE av.intent_id = $a.intent_id)';

/// 의도 [a] 가 정말 접수 전에 멈췄나(`RESERVED` 이고 안내도 나지 않았다).
String strandedReservedSql(String a) =>
    "($a.status = 'RESERVED' AND NOT ${hasAdviceSql(a)})";

/// 🆕 R506 — 안내 [a] 에 안내한 수량을 모두 적었나(상태와 따로 — 기한이 지났거나 새 안내로 바뀐 안내에도 늦게 적는다).
String fullyRecordedSql(String a) =>
    "((SELECT COALESCE(SUM(${signedFillSql('fr', 'quantity')}), 0) FROM executions fr "
    'WHERE fr.advice_id = $a.advice_id) >= COALESCE($a.quantity, 1))';

/// 체결 `e` 의 주인 `i` — 브로커(가상) 체결 = 그 주문의 의도 · 안내를 따라 적은 체결 = 그 행이 스스로 말하는 칸.
///
/// `i` 의 칸 = `account` · `trade_date` · `market` · `symbol` · `side` · `strategy_id` · `decision_id`. 안내와 이어지지 않은 수기 체결은
/// 종전처럼 빠진다(어느 계획의 것인지 모른다).
const String kFillOwnerJoinSql =
    'JOIN (SELECT x.execution_id AS fill_id, '
    'COALESCE(o.account, x.account_alias) AS account, '
    'COALESCE(o.trade_date, x.trade_date) AS trade_date, '
    'COALESCE(o.market, x.market) AS market, '
    'COALESCE(o.symbol, x.symbol) AS symbol, '
    'COALESCE(o.side, x.side) AS side, '
    'COALESCE(o.strategy_id, x.strategy_id) AS strategy_id, '
    'COALESCE(o.decision_id, x.decision_id) AS decision_id '
    'FROM executions x '
    'LEFT JOIN broker_orders bo ON bo.broker_order_no = x.broker_order_no '
    'LEFT JOIN order_intents o ON o.intent_id = bo.intent_id '
    'WHERE o.intent_id IS NOT NULL '
    'OR (x.broker_order_no IS NULL AND x.advice_id IS NOT NULL)) i '
    'ON i.fill_id = e.execution_id';
