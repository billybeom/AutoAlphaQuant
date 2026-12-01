// 🆕 계약 v1.47(01 §55 · 미결 255 · 설계 13 §8 R316) 수기 체결(`MANUAL`) 행의 칸 — 시험이 수기 행을 넣을 때 쓴다.

import 'package:sqlite3/sqlite3.dart';

/// 필수 칸 일곱(차례 = 배치 F).
const List<String> kManualFillColumns = <String>[
  'account_alias',
  'trade_date',
  'market',
  'symbol',
  'side',
  'strategy_id',
  'decision_id',
];

/// 없어도 되는 칸 둘(수기 행만 값을 가질 수 있다).
const List<String> kManualFillOptionalColumns = <String>[
  'prefilled_fields',
  'note',
];

/// 칸 열 전부(차례 = 배치 F) — `estimated_costs` = 수기 추정 행이면 반드시 · 그 밖이면 없음.
const List<String> kManualFillAllColumns = <String>[
  ...kManualFillColumns,
  'prefilled_fields',
  'estimated_costs',
  'note',
];

/// INSERT 칸 목록 조각.
final String kManualFillColumnsSql = kManualFillColumns.join(', ');

/// [kManualFillColumnsSql] 자리의 값 조각(시험 값 — [tradeDate] 만 바꿀 수 있다).
String manualFillValuesSql([String tradeDate = '2026-08-24']) =>
    "'연금저축', '$tradeDate', 'KR', '133690', 'BUY', 'P0S_B', 'D-MANUAL'";

/// 수기 체결 한 줄(1주 · 100원 · 거래일 = [tradeDate] · 없으면 [executedAt] 의 날짜 부분) — [reverses] 가 있으면 상쇄.
void insertManualFill(
  Database db,
  String id,
  String executedAt, {
  String? reverses,
  String? tradeDate,
}) => db.execute(
  'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, fill_origin, fill_kind, '
  'reverses_fill_id, $kManualFillColumnsSql) '
  "VALUES (?, NULL, ?, 1, 100, 'MANUAL', ?, ?, ${manualFillValuesSql(tradeDate ?? executedAt.substring(0, 10))})",
  <Object?>[
    id,
    executedAt,
    reverses == null ? 'ORIGINAL' : 'REVERSAL',
    reverses,
  ],
);
