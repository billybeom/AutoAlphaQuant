// 🆕 R478(설계 01 §8 미결 619 · 13 §8 R478) — 오늘 첫 주문을 내기 앞에 계좌마다 있던 예수금 읽기(읽기만 · 새 표 없음).
//
// 원천 = 대사가 관측만 적어 두는 `reconciliation_log.discrepancies` 의 `cash_krw_observed`(R40 A5 · D+2 · 07:00 `daily_reconcile` 이 거래일마다 적는다).
// 쓰는 곳 = 매도 뒤 매수(core `SellWatch`): 매도 앞 예수금을 못 읽었거나 앞 회차가 팔고 꺼졌을 때, 판 돈이 들어왔는지 견줄 값.
// 🔴 오늘 적은 것만 · 오늘 첫 주문 앞의 것만 쓴다 — 그 뒤의 값에는 판 돈이 섞였을 수 있다. 못 읽은 계좌는 없는 채로 둔다(= 모른다).

import 'dart:convert';

import 'package:core_engine/core_engine.dart' show OpeningCash;
import 'package:domain_contracts/domain_contracts.dart'
    show DecimalStringConverter, TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database, Row;

/// [day](KR 세션일)의 첫 주문 앞에 대사가 마지막으로 읽은 계좌별 예수금.
OpeningCash cashBeforeFirstOrder(Database db, TradeDate day) {
  const DecimalStringConverter money = DecimalStringConverter();
  final Object? first = db.select(
    "SELECT MIN(created_at) AS at FROM order_intents WHERE trade_date = ? AND market = 'KR'",
    <Object?>[day.yyyyMmDd],
  ).single['at'];
  final OpeningCash out = {};
  for (final Row r in db.select(
    "SELECT discrepancies FROM reconciliation_log WHERE recon_id GLOB 'rc-*' "
    "AND recon_id NOT GLOB 'rc-clear-*' AND run_at >= ? AND run_at < ? ORDER BY run_at, recon_id",
    <Object?>[
      // KST 그날 0시.
      DateTime.parse('${day.yyyyMmDd}T00:00:00Z')
          .subtract(const Duration(hours: 9))
          .toIso8601String(),
      first ?? '9999',
    ],
  )) {
    final Object? seen = switch (jsonDecode(
      r['discrepancies'] as String? ?? 'null',
    )) {
      {'cash_krw_observed': final Object? cash} => cash,
      _ => null,
    };
    if (seen is! Map<String, Object?>) continue;
    for (final MapEntry<String, Object?> e in seen.entries) {
      if (e.value case final String won) out[e.key] = money.fromJson(won);
    }
  }
  return out;
}
