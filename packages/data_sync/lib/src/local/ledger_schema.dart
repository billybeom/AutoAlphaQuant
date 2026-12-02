// 로컬 원장 스키마 v1 — 두 파일을 열고 한 트랜잭션으로 만든다(설계 13 §8 R19 E9-2·E9-10 · R20 Q0·Q1 · E9c).
//
// 🔴 v1 = 02 기본 + 배치 A·B·C·F **한 판**(`schemaVersion` = 1). 새 파일이면 전 문장 + `application_id` +
//    `schema_version` 행을 **한 트랜잭션**으로 적용한다 — 파일마다 COMMIT 하면 F 에서 실패할 때 A~C 만 반영된
//    부분 상태가 남는다(01 §6-0). 배치 파일의 `PRAGMA foreign_keys`·`BEGIN`·`COMMIT` 은 그래서 거른다.
// 🔴 이미 있는 파일은 다시 적용하지 않는다(ALTER ADD COLUMN 은 멱등이 아니다). 대신 **파일 식별**
//    (`PRAGMA application_id`)과 번호를 대조하고, 어긋나면 열지 않는다:
//    다른 계열의 파일 · 번호 없는 표 · 더 새 판(앱 되돌림) · 식별 없는 v1 — 전부 [LedgerOpenRefusal](🆕 R314 종류가 붙은 [StateError]).
// 🆕 R289(설계 13 §8 · 01 §8 미결 261) — 🔴 번호가 같아도 **표 본문**이 이 앱과 다르면 열지 않는다(`ledger_schema_body.dart` —
//    번호 그대로 고친 v1 앞에 만든 파일이 조용히 열려 나중에 SQL 오류로 죽던 틈). 낮은 판 = 이주 걸음이 빈틈없이 있을 때만 올린다
//    (`ledger_migration.dart` · 실물 0개 — 그래서 v1 앱에서 낮은 판은 여전히 거부) · 올리기 전에도 옛 판의 본문을 먼저 대조한다.
// 🆕 R315(설계 13 §8 · 01 §8 미결 295) — 🔴 [openLocalLedger] 는 **있는 파일을 새로 만들지 않는다**: 0바이트 · 본체 없이 곁 파일만 남음 ·
//    머리가 깨짐 · 표도 식별도 없는 파일 = 거부(`ledger_presence.dart` — 열기 앞에 본다). 새 원장은 옆 이름(`<원장>.new`)에서 다 만들고 닫은 뒤에야
//    제 이름을 얻는다 — 만들다 죽은 자리가 «잃은 원장»과 섞이지 않게(섞이면 첫 실행에서 죽은 폰이 영영 열리지 않는다).
// 🔴 두 파일을 한 연결에 묶지 않는다(`ATTACH` 0 — 한 트랜잭션이 두 파일에 걸치지 않는다 · 01 §9-2).

import 'dart:io' show File, FileMode;

import 'package:core_engine/core_engine.dart' show LedgerOpenKind;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, RunMode, ledgerDdlFor, schemaVersion;
import 'package:sqlite3/sqlite3.dart';

import 'ledger_database.dart';
import 'ledger_migration.dart';
import 'ledger_open_refusal.dart';
import 'ledger_presence.dart';
import 'ledger_schema_body.dart';
import 'schema_v1_sql.dart';

/// 배치 파일에서 거르는 제어문(줄 전체가 이것일 때만).
const Set<String> _controlLines = <String>{
  'PRAGMA foreign_keys = OFF;',
  'PRAGMA foreign_keys = ON;',
  'BEGIN TRANSACTION;',
  'COMMIT;',
};

/// [sql] 에서 제어문 줄을 지운다. 지운 뒤에도 주석 밖에 `PRAGMA`·`BEGIN`·`COMMIT` 이 남으면 [FormatException] —
/// 꼴이 다른 제어문이 한 트랜잭션을 조용히 쪼개지 않게.
String stripControlStatements(String sql) {
  final List<String> kept = <String>[
    for (final String line in sql.split('\n'))
      if (!_controlLines.contains(line.trim())) line,
  ];
  final String out = kept.join('\n');
  final String code = kept
      .map((String l) => l.replaceAll(RegExp('--.*'), ''))
      .join('\n');
  final RegExpMatch? left = RegExp(
    r'\b(PRAGMA|BEGIN|COMMIT|ROLLBACK|ATTACH)\b',
    caseSensitive: false,
  ).firstMatch(code);
  if (left != null) {
    throw FormatException(
      '스키마 문장에 제어문 «${left.group(0)}» 이 남았다',
      code,
      left.start,
    );
  }
  return out;
}

/// [file] 판 v1 스크립트 — 02 기본 1개 + 배치 4개(적용 순서 · SIM 판은 `ledgerDdlFor`).
///
/// 🆕 E15b(설계 13 §8 R82 W1 · SPEC v2.44) — 02 기본 블록에도 `ledgerDdlFor` 를 건다(`mode_transition.mode` = 기본 블록의 첫 `@sim` 태그).
List<String> ledgerSchemaV1Scripts(LedgerFile file) => <String>[
  stripControlStatements(ledgerDdlFor(file, kBase02Sql)),
  for (final (String _, String sql) in kLocalBatchSql)
    stripControlStatements(ledgerDdlFor(file, sql)),
];

String _stepSql(LedgerFile file, LedgerMigrationStep step) => ledgerStepDdl(
  stripControlStatements(ledgerDdlFor(file, step.liveSql)),
  step.to,
);

// 판마다의 기대 본문(기본 스크립트 · 실물 걸음일 때만 — 시험 주입은 담지 않는다).
final Map<(LedgerFile, int), LedgerBody> _bodies =
    <(LedgerFile, int), LedgerBody>{};

// 🔴 [file] 의 판 [version] 이 가져야 할 표 본문 — v1 스크립트 뒤에 그 판까지의 걸음(시험용 [scripts] · [migrations]).
LedgerBody _expectedBody(
  LedgerFile file,
  int version, {
  List<String>? scripts,
  List<LedgerMigrationStep>? migrations,
}) {
  LedgerBody build() => LedgerBody.ofScripts(<String>[
    ...scripts ?? ledgerSchemaV1Scripts(file),
    for (final LedgerMigrationStep s in migrations ?? kLedgerMigrationSteps)
      if (s.to <= version) _stepSql(file, s),
  ]);
  return scripts != null || migrations != null
      ? build()
      : _bodies[(file, version)] ??= build();
}

/// [db] 를 [file] 의 이 앱 판([schemaVersion])으로 맞춘다. 새 파일이면 만들고, 같은 판이면 식별 · 표 본문만 대조하고,
/// 낮은 판이면 이주 걸음이 빈틈없이 있을 때만 올린다. 🔴 아니면 [LedgerOpenRefusal](종류 = 거부한 자리 · 파일을 못 읽은 것 =
/// [LedgerOpenKind.openFailed]).
///
/// [scripts] · [migrations] · [target] 은 시험용(원자성 실패 주입 · 가짜 걸음 · 그 걸음의 끝 판) — 생략하면 [ledgerSchemaV1Scripts] ·
/// 실물 걸음(0개) · [schemaVersion].
void ensureLedgerSchema(
  Database db,
  LedgerFile file, {
  DateTime Function()? clock,
  List<String>? scripts,
  List<LedgerMigrationStep>? migrations,
  int target = schemaVersion,
}) => ledgerOpenGuarded(
  LedgerOpenKind.openFailed,
  () => _ensure(
    db,
    file,
    clock: clock ?? DateTime.now,
    scripts: scripts,
    migrations: migrations,
    target: target,
  ),
);

void _ensure(
  Database db,
  LedgerFile file, {
  required DateTime Function() clock,
  required List<String>? scripts,
  required List<LedgerMigrationStep>? migrations,
  required int target,
}) {
  final List<LedgerMigrationStep> steps = migrations ?? kLedgerMigrationSteps;
  LedgerBody bodyOf(int version) =>
      _expectedBody(file, version, scripts: scripts, migrations: migrations);
  final int appId =
      db.select('PRAGMA application_id').first.values.first! as int;
  final int tables =
      db
              .select(
                "SELECT count(*) AS n FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
              )
              .first['n']
          as int;
  if (tables == 0 && appId == 0) {
    _install(
      db,
      file,
      clock,
      scripts ?? ledgerSchemaV1Scripts(file),
      _pathOf(steps, from: 1, to: target),
    );
    return;
  }
  if (appId != file.applicationId) {
    throw LedgerOpenRefusal(
      LedgerOpenKind.notOurs,
      appId == 0
          ? '원장 파일에 식별(application_id)이 없다 — 열지 않는다: ${file.fileName}'
          : '다른 계열의 원장 파일이다(application_id $appId ≠ ${file.applicationId}) — 열지 않는다: ${file.fileName}',
    );
  }
  final bool hasVersionTable = db
      .select(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'schema_version'",
      )
      .isNotEmpty;
  // 🔵 표는 있는데 칸이 없거나 숫자가 아닌 것도 «판 행이 없다»(읽다 던져 «열리지 않음»이 되지 않게).
  final bool hasVersionColumn = db
      .select(
        "SELECT 1 FROM pragma_table_info('schema_version') WHERE name = 'version'",
      )
      .isNotEmpty;
  final Object? version = hasVersionTable && hasVersionColumn
      ? db.select('SELECT max(version) AS v FROM schema_version').first['v']
      : null;
  if (version is! int) {
    throw LedgerOpenRefusal(
      LedgerOpenKind.notOurs,
      '원장 파일에 schema_version 행이 없다 — 열지 않는다: ${file.fileName}',
    );
  }
  if (version > target) {
    throw LedgerOpenRefusal(
      LedgerOpenKind.newerThanApp,
      '원장 파일이 더 새 판이다(schema_version $version > $target) — 앱을 되돌린 채 열지 않는다',
    );
  }
  final List<LedgerMigrationStep> path = _pathOf(
    steps,
    from: version,
    to: target,
  );
  // 🔴 기대 본문을 못 만드는 것 = 이 앱의 잘못(배포 실수) — «열리지 않음»(저장 공간 · 손상)으로 읽히지 않게 종류를 붙인다.
  final LedgerBody expected = ledgerOpenGuarded(
    LedgerOpenKind.bodyMismatch,
    () => bodyOf(version),
  );
  final List<String> different = LedgerBody.read(db).differencesFrom(expected);
  if (different.isNotEmpty) {
    throw LedgerOpenRefusal(
      LedgerOpenKind.bodyMismatch,
      '원장 파일의 표 본문이 이 앱의 판 $version 과 다르다(${different.length}곳: '
      '${different.take(5).join(' · ')}) — 열지 않는다: ${file.fileName}',
    );
  }
  if (path.isEmpty) return;
  runLedgerMigration(
    db,
    file,
    path: path,
    sqlOf: (LedgerMigrationStep s) => _stepSql(file, s),
    bodyOf: bodyOf,
    clock: clock,
  );
}

List<LedgerMigrationStep> _pathOf(
  List<LedgerMigrationStep> steps, {
  required int from,
  required int to,
}) =>
    ledgerMigrationPath(steps, from: from, to: to) ??
    (throw LedgerOpenRefusal(
      LedgerOpenKind.migrationMissing,
      'schema_version $from → $to 마이그레이션이 없다(v1 이 첫 판이다)',
    ));

void _install(
  Database db,
  LedgerFile file,
  DateTime Function() clock,
  List<String> scripts,
  List<LedgerMigrationStep> steps,
) {
  db.execute('BEGIN IMMEDIATE');
  try {
    for (final String sql in scripts) {
      db.execute(sql);
    }
    db.execute('PRAGMA application_id = ${file.applicationId}');
    insertSchemaVersion(
      db,
      1,
      clock(),
      'v1 — 02 기본 + 배치 A·B·C·F 한 판(${file.fileName})',
    );
    for (final LedgerMigrationStep s in steps) {
      db.execute(_stepSql(file, s));
      insertSchemaVersion(db, s.to, clock(), s.description);
    }
    db.execute('COMMIT');
  } catch (_) {
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  }
}

// 새 원장 — 옆 이름에서 다 만들고 닫은 뒤(= 본체까지 내려 쓴 뒤) 제 이름을 준다. 앞서 만들다 죽은 옆 이름은 원장이 된 적이 없어 지운다.
void _createLedger(
  String directory,
  LedgerFile file,
  DateTime Function()? clock,
) {
  final String path = '$directory/${file.fileName}';
  final String part = '$path.new';
  for (final String s in const <String>['', ...kLedgerSidecars]) {
    final File f = File('$part$s');
    if (f.existsSync()) f.deleteSync();
  }
  final Database db = openLedgerDatabase(part);
  try {
    ensureLedgerSchema(db, file, clock: clock);
  } finally {
    db.close();
  }
  for (final String s in kLedgerSidecars) {
    if (File('$part$s').existsSync()) {
      throw StateError('새 원장이 본체까지 내려 써지지 않았다($s) — 쓰지 않는다: ${file.fileName}');
    }
  }
  // 🔴 이름 바꾸기는 있는 파일을 덮는다 — 그 사이 생겼으면 그만둔다.
  if (ledgerFileExists(directory, file)) {
    throw StateError('새 원장을 만드는 사이 같은 이름이 생겼다 — 덮지 않는다: ${file.fileName}');
  }
  File(part).renameSync(path);
  // 🔵 이름까지 디스크에 남긴다 — 정전 뒤 «본체 없이 -wal 만»(= 잃은 원장)으로 읽히지 않게(이 파일에 열린 연결은 아직 없다).
  File(path).openSync(mode: FileMode.append)
    ..flushSync()
    ..closeSync();
}

/// [directory] 안에서 [mode] 가 쓰는 원장 파일(`LedgerFile.of`)을 열고 이 앱의 판을 보장한다 — 한 번도 만든 적 없으면 만든다.
///
/// 🔴 실패하면 연결을 닫고 다시 던진다 — 잘못된 파일을 연 채로 돌려주지 않는다 · 🆕 R314 어떤 까닭이든 [LedgerOpenRefusal](종류).
/// 🔴 🆕 R315 — 있는 파일은 새로 만들지 않는다([ledgerFileExists] · 빈 파일 · 남은 곁 파일 · 식별 없는 빈 DB = 거부).
Database openLocalLedger(
  String directory,
  RunMode mode, {
  DateTime Function()? clock,
}) => ledgerOpenGuarded(
  LedgerOpenKind.openFailed,
  () => _openLocal(directory, LedgerFile.of(mode), clock),
);

Database _openLocal(
  String directory,
  LedgerFile file,
  DateTime Function()? clock,
) {
  if (ledgerFileExists(directory, file)) {
    requireLedgerHeader(directory, file);
  } else {
    _createLedger(directory, file, clock);
  }
  // `/` 는 Windows 에서도 SQLite 가 받는다.
  final Database db = openLedgerDatabase('$directory/${file.fileName}');
  try {
    requireLedgerIdentity(db, file);
    ensureLedgerSchema(db, file, clock: clock);
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}
