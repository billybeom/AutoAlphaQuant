// 한도 입력의 원장 사실 — 전일 평가 · 입출금(E11p3b-2 · 설계 13 §8 R91 · core `LimitLedgerFactsSource` 구현).
//
// 🔴 원 단위 REAL 칸을 그대로 넘긴다 — 금액 계산(Decimal)은 core `LimitInputsCollector` 몫
//    (data_sync 허용 의존 = sqlite3 · 01 §1-1).
// 🔴 전일 평가 = 그날 **앞** 마지막 `equity_snapshot.total_equity`(그날 행은 20:30 평가라 주문 시각엔 없다 · 있어도 쓰지 않는다).
// 🔴 입출금 = `cash_flow.amount`(입금 +) — 그날 앞 합 · 전일 평가 뒤 그날까지의 합. 금액 칸이 숫자가 아니면 StateError(지어내지 않는다).
//    🆕 R414(미결 519 ⓐ) — «그날 것만» 빼면 평가가 빠진 날(폰 꺼짐)의 입출금이 그대로 손익으로 보인다: 입금 = 한도가 느슨해지고 출금 = 새
//    매수가 막힌다. 평가가 없으면(첫 주문 전) 앞의 것은 원가라 그날 것만.
//    🆕 미결 495(R393) — 외부 입출금(입금 · 출금)만 센다. 분배금 · 원천징수 · 단주 대금은 번 돈 · 치른 돈이라 손익에 남는다(C-45 ①).

import 'package:core_engine/core_engine.dart'
    show LimitLedgerFacts, LimitLedgerFactsSource;
import 'package:domain_contracts/domain_contracts.dart'
    show CashFlowKind, CashFlowKindIsExternal, TradeDate;
import 'package:sqlite3/sqlite3.dart';

/// 원장 사실 원천.
class SqliteLimitLedgerFacts implements LimitLedgerFactsSource {
  /// 만든다.
  SqliteLimitLedgerFacts(this._db);

  final Database _db;

  /// 🆕 미결 495(R393) — 외부 입출금(입금 · 출금)만.
  static final String _external =
      "SELECT amount FROM cash_flow WHERE kind IN ('${<String>[for (final CashFlowKind k in CashFlowKind.values)
        if (k.isExternal) k.wire].join("', '")}')";

  @override
  LimitLedgerFacts factsFor(TradeDate day) {
    final String d = day.yyyyMmDd;
    final Row? last = _db.select(
      'SELECT trade_date, total_equity FROM equity_snapshot WHERE trade_date < ? '
      'ORDER BY trade_date DESC LIMIT 1',
      <Object?>[d],
    ).firstOrNull;
    return LimitLedgerFacts(
      previousSnapshotEquity: last == null ? null : _real(last['total_equity']),
      flowsBefore: _sum('$_external AND trade_date < ?', <String>[d]),
      flowsToday: last == null
          ? _sum('$_external AND trade_date = ?', <String>[d])
          : _sum('$_external AND trade_date > ? AND trade_date <= ?', <String>[
              last['trade_date'] as String,
              d,
            ]),
    );
  }

  double _sum(String sql, List<String> days) {
    double s = 0;
    for (final Row r in _db.select(sql, days)) {
      s += _real(r['amount']);
    }
    return s;
  }

  static double _real(Object? v) => switch (v) {
    final int i => i.toDouble(),
    final double x => x,
    _ => throw StateError('금액 칸 꼴이 아니다: $v'),
  };
}
