// 🆕 R475(01 §8 미결 665 · 677 G2a-N2) — 원장 사본에서 시크릿이 든 자리(표 · 한국 날)를 칸 단위로 찾는다.
//
// 🔵 왜 칸 단위인가 — SQLite 파일은 칸과 칸 사이에 구분 글자가 없다. 바이트를 이어 읽으면 «계좌번호만 든 칸»도 옆 칸의 글자와 붙어
//    해시 속 우연한 일치처럼 보인다. 그래서 바이트 스캔이 «우연»으로 넘긴 것은 여기서 칸의 처음과 끝을 알고 다시 본다.
// 🔴 결과에 값 · 발췌 · 칸 이름이 없다 — 표 이름과 날만(그 행을 사람이 찾을 만큼만).
// 🔴 글자 칸 · 바이트 칸만 본다 — 숫자 칸은 파일에 글자로 적히지 않아 바이트 스캔도 보지 않는다(둘이 같은 뜻).

import 'dart:convert';

import 'package:core_engine/core_engine.dart'
    show
        LedgerHashError,
        LedgerHashTable,
        authoredKstDate,
        kLedgerHashPopulationV1;
import 'package:sqlite3/sqlite3.dart';

import 'secret_scan.dart' show scanForSecrets;

/// 시크릿이 든 자리 하나 — [table] 표 · [day] = 그 행의 한국 날(시각 칸이 없으면 null).
typedef SecretPlace = ({String table, String? day});

/// 자리 묶음의 보고 글자(`표@날` · 셋까지 · 나머지는 «외 N»).
String secretPlacesText(List<SecretPlace> places) {
  const int shown = 3;
  final String head = places
      .take(shown)
      .map((SecretPlace p) => '${p.table}@${p.day ?? '-'}')
      .join(', ');
  final int rest = places.length - shown;
  return rest > 0 ? '$head 외 $rest' : head;
}

// 칸 · 행을 이을 때 사이에 두는 글자 — 빈칸 둘 사이의 NUL(정확 값 · 토큰 꼴 · 필드 꼴이 칸을 넘어 이어지지 않는다).
const String _gap = ' \u0000 ';

// 이만큼 모이면 한 번에 훑는다(행마다 훑으면 느리고 · 표를 통째로 이으면 메모리가 크다).
const int _batchChars = 1 << 18;

/// [db](원장 사본)의 모든 표를 칸 단위로 훑어 시크릿이 든 자리를 낸다 — 차례 = 표 이름 · 처음 나온 순서 · 같은 자리는 한 번.
///
/// [exactValues] = 금고의 값 전부. 읽다가 실패하면 던진다(부르는 쪽이 막는다).
List<SecretPlace> secretPlacesIn(
  Database db, {
  required Iterable<String> exactValues,
}) {
  final List<String> values = exactValues.toSet().toList();
  final Map<String, String> axes = <String, String>{
    for (final LedgerHashTable t in kLedgerHashPopulationV1)
      if (t.parentTable == null) t.table: t.axis,
  };
  bool hit(String text) => scanForSecrets(text, exactValues: values).blocked;
  final Set<SecretPlace> out = <SecretPlace>{};
  final List<String> tables = <String>[
    for (final Row r in db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    ))
      r['name'] as String,
  ];
  for (final String table in tables) {
    final PreparedStatement all = db.prepare(
      'SELECT * FROM "${table.replaceAll('"', '""')}"',
    );
    try {
      final List<(String, String?)> batch = <(String, String?)>[];
      int chars = 0;
      void flush() {
        if (batch.isNotEmpty &&
            hit(batch.map(((String, String?) r) => r.$1).join(_gap))) {
          for (final (String text, String? day) in batch) {
            if (hit(text)) out.add((table: table, day: day));
          }
        }
        batch.clear();
        chars = 0;
      }

      final IteratingCursor rows = all.selectCursor();
      while (rows.moveNext()) {
        final Row row = rows.current;
        final List<String> cells = <String>[
          for (final Object? v in row.values)
            if (v is String) v else if (v is List<int>) latin1.decode(v),
        ];
        if (cells.isEmpty) continue;
        final String text = cells.join(_gap);
        batch.add((text, _dayOf(row, axes[table])));
        chars += text.length;
        if (chars >= _batchChars) flush();
      }
      flush();
    } finally {
      all.close();
    }
  }
  return out.toList();
}

// 그 행의 한국 날 — 해시 모집단의 축 칸이 먼저 · 없거나 못 읽으면 시각으로 읽히는 첫 칸.
String? _dayOf(Row row, String? axis) {
  for (final Object? v in <Object?>[
    if (axis != null) row[axis],
    ...row.values,
  ]) {
    if (v is! String) continue;
    try {
      return authoredKstDate(v, where: '');
    } on LedgerHashError {
      continue;
    }
  }
  return null;
}
