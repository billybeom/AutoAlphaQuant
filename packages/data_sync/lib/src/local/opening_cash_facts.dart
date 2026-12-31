// 🆕 R478(설계 01 §8 미결 619 · 13 §8 R478) — 오늘 첫 주문을 내기 앞에 계좌마다 있던 예수금 읽기(읽기만 · 새 표 없음).
//
// 원천 = 대사가 관측만 적어 두는 `reconciliation_log.discrepancies` 의 [kReconOrderableCashKey](D+2 · 07:00 `daily_reconcile` 이 거래일마다 적는다).
// 🔴 🆕 R488(01 §8 미결 726) — 같은 줄의 `cash_krw_observed` 는 쓰지 않는다: D+0 이라, 앞 이틀에 사고판 돈이 있으면 매수에 쓸 예수금(D+2)과 다르다.
//    D+2 가 없는 줄(R488 앞의 판이 적은 것 · 그 칸을 못 읽은 대사)은 «모른다» = 못 산 몫을 넘기는 쪽이다.
// 쓰는 곳 = 매도 뒤 매수(core `SellWatch`): 매도 앞 예수금을 못 읽었거나 앞 회차가 팔고 꺼졌을 때, 판 돈이 들어왔는지 견줄 값.
// 🔴 오늘 적은 것만 · 오늘 첫 주문 앞의 것만 쓴다 — 그 뒤의 값에는 판 돈이 섞였을 수 있다. 못 읽은 계좌는 없는 채로 둔다(= 모른다).

import 'dart:convert';

import 'package:core_engine/core_engine.dart'
    show OpeningCash, kReconOrderableCashKey;
import 'package:domain_contracts/domain_contracts.dart'
    show DecimalStringConverter, TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database, Row;

/// [day](KR 세션일)의 첫 주문 앞에 대사가 마지막으로 읽은 계좌별 예수금(D+2 — 매수에 쓸 예수금과 같은 잣대).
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
      {kReconOrderableCashKey: final Object? cash} => cash,
      _ => null,
    };
    if (seen is! Map<String, Object?>) continue;
    for (final MapEntry<String, Object?> e in seen.entries) {
      if (e.value case final String won) out[e.key] = money.fromJson(won);
    }
  }
  return out;
}
