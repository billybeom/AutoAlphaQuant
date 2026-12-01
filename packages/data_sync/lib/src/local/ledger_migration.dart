// 로컬 원장 판 이주 실행기(v1 → v2 …) — 이미 있는 원장 파일을 이 앱의 판으로 올린다(설계 13 §8 R289 · R20 Q0).
//
// 🔴 실물 이주 = 0개([kLedgerMigrationSteps]). v1 은 첫 실기기 설치 때 얼고 그 뒤 표 변경은 여기에 걸음으로 더한다 —
//    얼린 v1 스크립트는 고치지 않는다(새 설치도 «v1 → 걸음»을 그대로 밟는다 = 새 파일과 이주한 파일의 본문이 같다).
// 🔴 차례 = 백업(`VACUUM INTO` · 읽기 전용으로 다시 열어 검증) → 트랜잭션 하나(걸음 전부 + `schema_version` 행) → 커밋 앞 검사
//    (외래키 · `integrity_check` · 표 본문 · **해시 모집단 행 · 스탬프가 그대로**) → 커밋. 하나라도 어긋나면
//    되돌린다 = 옛 파일 그대로(판 번호 · 표 · 행). 백업 없이는 시작하지 않는다.
// 🔴 이주는 해시를 다시 세지 않는다 — 모집단 행이 한 글자라도 바뀌면 거부한다(`hash_format_version` 을 올리는 일은 이 실행기의
//    몫이 아니다: 체인 검사 `verifyLedgerChain` 은 판 하나만 안다).
// 🆕 R314(01 §8 미결 275 ⓐ) — 어디서 던져도 [LedgerOpenRefusal] `migrationFailed`(백업 · 검증 · 걸음 · 커밋 앞 검사 — 커밋 앞이면 원장은 옛 판 그대로).
// 🔴 파일마다 따로(sim · live) — 트랜잭션은 두 파일에 걸치지 않는다(`ATTACH` 0).

import 'dart:convert' show utf8;
import 'dart:io' show File, FileMode, RandomAccessFile;

import 'package:core_engine/core_engine.dart'
    show LedgerHashTable, LedgerOpenKind, canonicalRow, kLedgerHashPopulationV1;
import 'package:crypto/crypto.dart' show sha256;
import 'package:domain_contracts/domain_contracts.dart' show LedgerFile;
import 'package:sqlite3/sqlite3.dart';

import 'ledger_integrity_check.dart' show sqliteIntegrityLines;
import 'ledger_open_refusal.dart';
import 'ledger_schema_body.dart';

/// 이주 한 걸음 — 판 [from] → [to].
class LedgerMigrationStep {
  /// 만든다.
  const LedgerMigrationStep({
    required this.to,
    required this.description,
    required this.liveSql,
  });

  /// 올라갈 판.
  final int to;

  /// 출발 판(늘 하나 아래).
  int get from => to - 1;

  /// `schema_version.description`.
  final String description;

  /// LIVE 판 원문 — SIM 판은 `ledgerDdlFor`(`-- @sim` 줄) · 제어문 줄은 거른다(v1 스크립트와 같은 규칙).
  final String liveSql;
}

/// 🔴 실물 이주 걸음 — v1 이 첫 판이라 0개.
const List<LedgerMigrationStep> kLedgerMigrationSteps = <LedgerMigrationStep>[];

/// [steps] 에서 [from] 다음 판부터 [to] 까지를 차례로 — 하나라도 없거나 두 번 있으면 null(건너뛰지 않는다).
List<LedgerMigrationStep>? ledgerMigrationPath(
  List<LedgerMigrationStep> steps, {
  required int from,
  required int to,
}) {
  if (from < 1) return null;
  final List<LedgerMigrationStep> out = <LedgerMigrationStep>[];
  for (int v = from + 1; v <= to; v++) {
    final List<LedgerMigrationStep> hit = <LedgerMigrationStep>[
      for (final LedgerMigrationStep s in steps)
        if (s.to == v) s,
    ];
    if (hit.length != 1) return null;
    out.add(hit.single);
  }
  return out;
}

/// 이주 앞뒤에 같아야 하는 것 — 해시 모집단 16표(투영 칸) · `ledger_daily_hash` 전 칸(= 체인 판정도 그대로다).
///
/// 🔵 체인 판정이 아니라 **행**을 본다 — 이미 무결성이 깨진 원장(`LEDGER_INTEGRITY`)도 깨진 그대로 옮긴다(새 앱에서 정정해야 하는데
/// 이주를 거부하면 원장을 열 길이 없다).
class LedgerRowGuard {
  const LedgerRowGuard._(this._parts);

  /// [db] 에서 읽는다 — 🔴 읽지 못하면 던진다(근거가 비면 이주하지 않는다).
  factory LedgerRowGuard.read(Database db) => LedgerRowGuard._(<String, String>{
    for (final LedgerHashTable t in kLedgerHashPopulationV1)
      t.table: _digest(db, t.table, t.columns),
    _stamps: _digest(db, _stamps, _stampColumns),
  });

  static const String _stamps = 'ledger_daily_hash';
  static const List<String> _stampColumns = <String>[
    'authored_date',
    'day_hash',
    'chain_hash',
    'hash_format_version',
    'row_counts',
    'created_at',
  ];

  final Map<String, String> _parts;

  // 🔵 행 차례는 뜻이 아니다(표를 다시 만들면 rowid 가 바뀔 수 있다) — 정규 줄을 정렬해 센다.
  static String _digest(Database db, String table, List<String> columns) {
    final List<String> lines = <String>[
      for (final Row r in db.select('SELECT ${columns.join(', ')} FROM $table'))
        canonicalRow(<String, Object?>{
          for (final String c in columns) c: r[c],
        }, columns),
    ]..sort();
    return sha256.convert(utf8.encode(lines.join('\n'))).toString();
  }

  /// [other] 와 다른 자리 — 같으면 빈 목록.
  List<String> differencesFrom(LedgerRowGuard other) => <String>[
    for (final String k in <String>{..._parts.keys, ...other._parts.keys})
      if (_parts[k] != other._parts[k]) k,
  ];
}

int _dataVersion(Database db) =>
    db.select('PRAGMA data_version').first.values.first! as int;

int? _versionOf(Database db) =>
    db.select('SELECT max(version) AS v FROM schema_version').first['v']
        as int?;

String _mainPath(Database db) => db
    .select('PRAGMA database_list')
    .firstWhere((Row r) => r['name'] == 'main')['file']
    .toString();

void _dropPartial(String path) {
  for (final String suffix in const <String>['', '-journal', '-wal', '-shm']) {
    final File f = File('$path$suffix');
    if (f.existsSync()) f.deleteSync();
  }
}

// 이주 앞 백업 — 다시 열어 판 · 무결성 · 본문 · 행이 원본과 같을 때만 제 이름(`<원장>.pre-v<판>-<sha256 앞 16자>.bak`)을 준다.
// 🔵 이름에 내용 지문이 든다 — 실패를 되풀이해도 같은 원장이면 파일 하나이고, 내용이 다른 백업을 덮지 않는다.
File _backup(
  Database db,
  LedgerFile file, {
  required int from,
  required int to,
  required LedgerBody body,
  required LedgerRowGuard rows,
  required List<String> Function(Database db) pragma,
}) {
  final String path = _mainPath(db);
  if (path.isEmpty) throw StateError('파일이 없는 원장은 이주하지 않는다(백업할 자리 없음)');
  final String partial = '$path.pre-v$to.partial';
  _dropPartial(partial);
  bool kept = false;
  try {
    db.execute('VACUUM INTO ?', <Object?>[partial]);
    final Database copy = sqlite3.open(partial, mode: OpenMode.readOnly);
    final List<String> wrong;
    try {
      wrong = <String>[
        if (_versionOf(copy) != from) 'schema_version',
        if (pragma(copy).join('\n') != 'ok') 'integrity_check',
        ...LedgerBody.read(copy).differencesFrom(body),
        ...LedgerRowGuard.read(copy).differencesFrom(rows),
      ];
    } finally {
      copy.close();
    }
    if (wrong.isNotEmpty) {
      throw StateError(
        '이주 앞 백업이 원장과 다르다(${wrong.take(5).join(' · ')}) — 이주하지 않는다: ${file.fileName}',
      );
    }
    final File done = File(partial);
    // 🔴 전원이 나가도 남게 — `VACUUM INTO` 는 디스크까지 내려쓰는 것을 약속하지 않는다.
    final RandomAccessFile raf = done.openSync(mode: FileMode.append);
    try {
      raf.flushSync();
    } finally {
      raf.closeSync();
    }
    final String digest = sha256.convert(done.readAsBytesSync()).toString();
    final File out = done.renameSync(
      '$path.pre-v$to-${digest.substring(0, 16)}.bak',
    );
    kept = true;
    return out;
  } finally {
    if (!kept) _dropPartial(partial);
  }
}

// 커밋 앞 검사 — 🔴 하나라도 어긋나면 던진다(부르는 쪽이 되돌린다).
void _verifyBeforeCommit(
  Database db,
  LedgerFile file, {
  required LedgerBody body,
  required LedgerRowGuard rows,
  required List<String> Function(Database db) pragma,
}) {
  final List<String> wrong = <String>[
    if (db.select('PRAGMA foreign_key_check').isNotEmpty) 'foreign_key_check',
    if (pragma(db).join('\n') != 'ok') 'integrity_check',
    ...LedgerBody.read(db).differencesFrom(body),
    ...LedgerRowGuard.read(db).differencesFrom(rows),
  ];
  if (wrong.isNotEmpty) {
    throw StateError(
      '이주 결과가 기대와 다르다(${wrong.take(5).join(' · ')}) — 되돌린다: ${file.fileName}',
    );
  }
}

void _foreignKeys(Database db, {required bool on}) {
  db.execute('PRAGMA foreign_keys = ${on ? 'ON' : 'OFF'}');
  final Object? got = db.select('PRAGMA foreign_keys').first.values.first;
  if (got != (on ? 1 : 0)) {
    throw StateError('PRAGMA foreign_keys = $got (기대 ${on ? 1 : 0})');
  }
}

/// [sql] 을 그대로 돌려준다 — `END` 로 시작하는 문장이 있으면 [FormatException](걸음 → [to]).
///
/// 🔴 `END` 는 `COMMIT` 의 다른 이름이라 하나라도 있으면 «실패 = 옛 파일 그대로»가 깨진다. 다른 제어문은 v1 과 같은 거르기
/// (`stripControlStatements`)가 거부하지만 `END` 는 `CASE … END` 때문에 낱말로 막을 수 없어 **문장 첫 낱말**로 본다.
String ledgerStepDdl(String sql, int to) {
  String before = ';';
  for (final String word in ddlTokens(sql)) {
    if (before == ';' && word == 'END') {
      throw FormatException('이주 걸음(→ $to)에 트랜잭션을 끝내는 문장이 있다', sql);
    }
    before = word;
  }
  return sql;
}

/// 🔴 [db] 를 [path] 의 끝 판으로 올린다 — 끝나면 이주 앞 백업 파일을 돌려준다 · 못 올리면 [LedgerOpenRefusal]
/// ([LedgerOpenKind.migrationFailed] · 원장은 옛 판 그대로).
///
/// [path] = 지금 판 다음부터 빈틈없는 걸음(하나 이상 · [ledgerMigrationPath]) · [sqlOf] = 걸음의 이 파일 판 SQL([ledgerStepDdl] 을 지난 것) ·
/// [bodyOf] = 그 판의 기대 본문 · [sqliteIntegrity] = 시험 주입(기본 = `PRAGMA integrity_check`). 부르기 전에 파일 식별 · 지금 판의 본문을 대조해 둔다(`ensureLedgerSchema`).
File runLedgerMigration(
  Database db,
  LedgerFile file, {
  required List<LedgerMigrationStep> path,
  required String Function(LedgerMigrationStep step) sqlOf,
  required LedgerBody Function(int version) bodyOf,
  required DateTime Function() clock,
  List<String> Function(Database db) sqliteIntegrity = sqliteIntegrityLines,
}) => ledgerOpenGuarded(
  LedgerOpenKind.migrationFailed,
  () => _migrate(
    db,
    file,
    path: path,
    sqlOf: sqlOf,
    bodyOf: bodyOf,
    clock: clock,
    sqliteIntegrity: sqliteIntegrity,
  ),
);

File _migrate(
  Database db,
  LedgerFile file, {
  required List<LedgerMigrationStep> path,
  required String Function(LedgerMigrationStep step) sqlOf,
  required LedgerBody Function(int version) bodyOf,
  required DateTime Function() clock,
  required List<String> Function(Database db) sqliteIntegrity,
}) {
  if (!db.autocommit) throw StateError('원장 이주는 트랜잭션 밖에서만');
  // 🔴 걸음의 SQL 을 먼저 만든다 — 틀린 걸음은 백업도 트랜잭션도 시작하지 않는다.
  final List<(LedgerMigrationStep, String)> work =
      <(LedgerMigrationStep, String)>[
        for (final LedgerMigrationStep s in path) (s, sqlOf(s)),
      ];
  final int from = path.first.from;
  final int to = path.last.to;
  final int seen = _dataVersion(db);
  final LedgerRowGuard rows = LedgerRowGuard.read(db);
  final File backup = _backup(
    db,
    file,
    from: from,
    to: to,
    body: bodyOf(from),
    rows: rows,
    pragma: sqliteIntegrity,
  );
  // 🔴 표 다시 만들기는 외래키를 끈 연결에서만 안전하다(트랜잭션 안에서는 바꿀 수 없다) — 커밋 앞에 `foreign_key_check` 로 센다.
  _foreignKeys(db, on: false);
  try {
    db.execute('BEGIN IMMEDIATE');
    try {
      if (_dataVersion(db) != seen) {
        throw StateError(
          '백업한 뒤 다른 연결이 원장에 썼다 — 이번에는 이주하지 않는다: ${file.fileName}',
        );
      }
      for (final (LedgerMigrationStep s, String sql) in work) {
        db.execute(sql);
        insertSchemaVersion(db, s.to, clock(), s.description);
      }
      _verifyBeforeCommit(
        db,
        file,
        body: bodyOf(to),
        rows: rows,
        pragma: sqliteIntegrity,
      );
      db.execute('COMMIT');
    } catch (_) {
      if (!db.autocommit) db.execute('ROLLBACK');
      rethrow;
    }
  } finally {
    _foreignKeys(db, on: true);
  }
  return backup;
}

/// `schema_version` 한 행.
void insertSchemaVersion(
  Database db,
  int version,
  DateTime at,
  String description,
) => db.execute(
  'INSERT INTO schema_version (version, applied_at, description) VALUES (?, ?, ?)',
  <Object>[version, at.toUtc().toIso8601String(), description],
);
