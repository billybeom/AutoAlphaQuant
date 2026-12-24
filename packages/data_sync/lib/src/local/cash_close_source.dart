// 🆕 R414(설계 01 §8 미결 234 · 13 §8 R414) — 마감 평가 × 그 구간의 원장 현금 변화 읽기(core `CashCloseTrail` 의 원천 · 읽기만).
//
// 🔴 구간 = (앞 평가 날, 이 평가 날] · 첫 평가 = 개시부터 그날까지. 개시 행이 없는 원장의 첫 평가는 모름(그 앞에 무엇이 있었는지 모른다).
// 🔴 원장이 아는 변화 = 모든 원화 `cash_flow`(개시 · 입금 · 출금 · 분배금 · 세금) + KR 브로커 체결(집행일 · 정정은 음수) — 정기 실사와 같은 줄 ·
//    같은 셈(core `selfReportLedgerCashOf`)을 계좌로 나누지 않고 합으로 본다(평가의 현금이 계좌 합 한 값이다 → 별칭 빈 줄도 센다).
// 🆕 R416(미결 540) — 마지막 평가 **뒤**의 줄도 한 묶음으로 모은다(지금 계좌 현금 = 마지막 평가 + 이 묶음 · core `CashCloseTrail.cashNow`).
// 🔴 셀 수 없는 줄 = 살아 있는 수기 체결(그 대금은 아직 세지 않는다 — 01 §8 미결 255 ⓒ · 327) · 원화 아닌 현금 줄 → 그 평가는 모름.

import 'package:core_engine/core_engine.dart'
    show CashClose, CashCloseTrail, SelfReportCashFacts, SimExecution;
import 'package:domain_contracts/domain_contracts.dart'
    show OrderSide, TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database, Row;

import 'deposit_ledger.dart' show openingCashTradeDate;
import 'fill_sign_sql.dart' show signedFillSql;

/// [db] 의 마감 평가 자취.
CashCloseTrail cashCloseTrailOf(Database db) {
  final String? opening = openingCashTradeDate(db);
  final List<(String, double)> closes = <(String, double)>[
    for (final Row r in db.select(
      'SELECT trade_date, cash_krw FROM equity_snapshot WHERE trade_date >= ? ORDER BY trade_date',
      <Object?>[opening ?? ''],
    ))
      (r['trade_date'] as String, (r['cash_krw'] as num).toDouble()),
  ];
  // 구간마다 하나 + 마지막 평가 뒤 하나(`closes.length`).
  final List<double> flows = List<double>.filled(closes.length + 1, 0);
  final List<List<SimExecution>> fills = <List<SimExecution>>[
    for (int k = 0; k <= closes.length; k++) <SimExecution>[],
  ];
  final List<bool> unknown = <bool>[
    for (int k = 0; k <= closes.length; k++) k == 0 && opening == null,
  ];
  SelfReportCashFacts factsOf(int k) => SelfReportCashFacts(
    cashFlowSum: flows[k],
    executions: fills[k],
    unattributed: unknown[k],
  );

  /// [day] 가 든 구간(그날 이후 첫 평가 · 마지막 평가 뒤 = `closes.length`).
  int closeOf(String day) {
    int lo = 0;
    int hi = closes.length;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (closes[mid].$1.compareTo(day) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  for (final Row r in db.select(
    'SELECT trade_date, amount, currency FROM cash_flow',
  )) {
    final int k = closeOf(r['trade_date'] as String);
    if (r['currency'] == 'KRW') {
      flows[k] += (r['amount'] as num).toDouble();
    } else {
      unknown[k] = true;
    }
  }
  for (final Row r in db.select(
    'SELECT i.trade_date, i.side, ${signedFillSql('e', 'quantity')} AS quantity, e.price, '
    '${signedFillSql('e', 'commission')} AS commission, '
    '${signedFillSql('e', 'tax')} AS tax FROM executions e '
    'JOIN broker_orders b ON b.broker_order_no = e.broker_order_no '
    'JOIN order_intents i ON i.intent_id = b.intent_id '
    "WHERE i.market = 'KR' ORDER BY e.execution_id",
  )) {
    final int k = closeOf(r['trade_date'] as String);
    fills[k].add(
      SimExecution(
        side: OrderSide.values.firstWhere((OrderSide s) => s.wire == r['side']),
        quantity: r['quantity'] as int,
        price: (r['price'] as num).toDouble(),
        commission: (r['commission'] as num).toDouble(),
        tax: (r['tax'] as num).toDouble(),
      ),
    );
  }
  for (final Row r in db.select(
    'SELECT e.trade_date FROM executions e WHERE e.broker_order_no IS NULL '
    "AND e.fill_kind <> 'REVERSAL' "
    'AND NOT EXISTS (SELECT 1 FROM executions v WHERE v.reverses_fill_id = e.execution_id)',
  )) {
    unknown[closeOf(r['trade_date'] as String)] = true;
  }
  return CashCloseTrail(
    <CashClose>[
      for (int k = 0; k < closes.length; k++)
        CashClose(
          tradeDate: TradeDate(closes[k].$1),
          cashKrw: closes[k].$2,
          ledger: factsOf(k),
        ),
    ],
    after: factsOf(closes.length),
    opening: opening == null ? null : TradeDate(opening),
  );
}
