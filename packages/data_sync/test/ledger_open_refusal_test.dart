// 원장을 열지 않은 까닭의 종류 — 거부한 그 자리에서 붙는다(01 §8 미결 275 ⓐ · 설계 13 §8 R299 LR1 · LR14 · R314).
//
// 🔵 잡는 것: ① 거부 자리마다 종류(sim · live) ② 🔴 거부는 거부 그대로 — 파일 · 새 파일 0 · 연결은 닫힘 ③ 손상 = SQLite 가 말한 것만
//    (열리지 않음에서만) ④ 어떤 던짐도 형 밖으로 새지 않음(입출력 · SQL · 걸음) ⑤ 이주 실패 = 원장 옛 판 그대로 ⑥ 쌓인 자리.

import 'dart:io';

import 'package:core_engine/core_engine.dart' show LedgerOpenKind;
import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/local/ledger_migration.dart';
import 'package:data_sync/src/local/ledger_open_refusal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, RunMode, schemaVersion;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

DateTime _at() => DateTime.utc(2026, 12, 1);

RunMode _modeOf(LedgerFile f) =>
    identical(f, LedgerFile.live) ? RunMode.live : RunMode.simInternal;

LedgerOpenRefusal _refusedBy(Object? Function() open) {
  try {
    open();
  } on LedgerOpenRefusal catch (e) {
    return e;
  }
  throw TestFailure('열렸다');
}

LedgerMigrationStep _step(int to, String sql) =>
    LedgerMigrationStep(to: to, description: '시험 v$to', liveSql: sql);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('aaq_refuse_'));
  tearDown(() => dir.deleteSync(recursive: true));

  String path(LedgerFile f) => '${dir.path}/${f.fileName}';

  Database open(LedgerFile f) =>
      openLocalLedger(dir.path, _modeOf(f), clock: _at);

  void make(LedgerFile f) => open(f).close();

  void spoil(LedgerFile f, String sql) {
    final Database db = sqlite3.open(path(f));
    try {
      db.execute(sql);
    } finally {
      db.close();
    }
  }

  List<String> names() => <String>[
    for (final FileSystemEntity e in dir.listSync()) e.uri.pathSegments.last,
  ]..sort();

  final Map<String, (LedgerOpenKind, String)>
  cases = <String, (LedgerOpenKind, String)>{
    '다른 계열': (LedgerOpenKind.notOurs, 'PRAGMA application_id = 1'),
    '식별 없음': (LedgerOpenKind.notOurs, 'PRAGMA application_id = 0'),
    '판 행 없음': (LedgerOpenKind.notOurs, 'DELETE FROM schema_version'),
    '판 표 없음': (LedgerOpenKind.notOurs, 'DROP TABLE schema_version'),
    '판 칸 없음': (
      LedgerOpenKind.notOurs,
      'DROP TABLE schema_version; CREATE TABLE schema_version (v TEXT)',
    ),
    '판이 숫자가 아님': (
      LedgerOpenKind.notOurs,
      'DROP TABLE schema_version; CREATE TABLE schema_version (version TEXT); '
          "INSERT INTO schema_version VALUES ('one')",
    ),
    '판 표가 아니라 뷰': (
      LedgerOpenKind.notOurs,
      'DROP TABLE schema_version; CREATE VIEW schema_version AS SELECT 1 AS version',
    ),
    '더 새 판': (
      LedgerOpenKind.newerThanApp,
      "INSERT INTO schema_version VALUES (${schemaVersion + 1}, 't', 'x')",
    ),
    // 🔵 번호가 v1 앞이면 올릴 걸음이 없다.
    '낮은 판 · 걸음 없음': (
      LedgerOpenKind.migrationMissing,
      'UPDATE schema_version SET version = 0',
    ),
    '본문 다름 · 남는 표': (
      LedgerOpenKind.bodyMismatch,
      'CREATE TABLE stray (x INTEGER)',
    ),
    '본문 다름 · 없는 표': (
      LedgerOpenKind.bodyMismatch,
      'DROP TABLE blind_review_score',
    ),
  };

  for (final LedgerFile f in LedgerFile.values) {
    group(f.fileName, () {
      cases.forEach((String name, (LedgerOpenKind, String) c) {
        test('🔴 $name = ${c.$1.wire} · 손상 아님 · 파일 한 바이트도 안 바뀜 · 새 파일 0', () {
          make(f);
          spoil(f, c.$2);
          final List<int> before = File(path(f)).readAsBytesSync();
          final LedgerOpenRefusal r = _refusedBy(() => open(f));
          // 🔴 가장 먼저 본다 — 뒤에 메모리를 쓰면 GC 가 새는 연결을 대신 닫아(-wal · -shm 지움) 못 본다.
          expect(names(), <String>[f.fileName], reason: '연결은 닫혔다');
          expect(r.kind, c.$1);
          expect(r.damaged, isFalse);
          expect(r.cause, isNull, reason: '판정한 거부 — 감싼 것이 없다');
          expect(r.message, isNotEmpty);
          expect(File(path(f)).readAsBytesSync(), before);
        });
      });

      test('🔴 데이터베이스가 아님 = 열리지 않음 · 손상', () {
        File(path(f)).writeAsBytesSync(List<int>.filled(8192, 0x5a));
        final LedgerOpenRefusal r = _refusedBy(() => open(f));
        expect(names(), <String>[f.fileName]);
        expect(r.kind, LedgerOpenKind.openFailed);
        expect(r.damaged, isTrue);
        expect(r.cause, isNull, reason: '열기 앞에 머리를 봤다(R315)');
      });

      test('🔴 머리만 0으로 · -wal 이 남음 = 열리지 않음 · 손상 · 본체 · -wal 그대로', () {
        make(f);
        final File file = File(path(f));
        final List<int> bytes = file.readAsBytesSync();
        for (int i = 0; i < 16; i++) {
          bytes[i] = 0;
        }
        file.writeAsBytesSync(bytes, flush: true);
        final File wal = File('${path(f)}-wal')
          ..writeAsBytesSync(List<int>.filled(64, 7), flush: true);
        final LedgerOpenRefusal r = _refusedBy(() => open(f));
        expect(r.kind, LedgerOpenKind.openFailed);
        expect(r.damaged, isTrue);
        expect(file.readAsBytesSync(), bytes);
        expect(wal.readAsBytesSync(), List<int>.filled(64, 7));
      });

      test('🔴 빈 파일 · 본체 없이 곁 파일만 = 열리지 않음 · 손상이라 하지 않는다 · 만들지 않는다', () {
        File(path(f)).writeAsBytesSync(const <int>[], flush: true);
        final LedgerOpenRefusal empty = _refusedBy(() => open(f));
        expect(names(), <String>[f.fileName]);
        expect(empty.kind, LedgerOpenKind.openFailed);
        expect(empty.damaged, isFalse);
        expect(empty.cause, isA<StateError>());
        File(path(f)).deleteSync();
        File('${path(f)}-wal').writeAsBytesSync(const <int>[1], flush: true);
        final LedgerOpenRefusal left = _refusedBy(() => open(f));
        expect(names(), <String>['${f.fileName}-wal']);
        expect(left.kind, LedgerOpenKind.openFailed);
        expect(left.damaged, isFalse);
      });

      test('🔴 볼 수 없음(원장 이름의 폴더) = 열리지 않음 · 손상 아님 — 사라짐으로 읽히지 않게 사실 함수는 날것 그대로 던진다', () {
        Directory(path(f)).createSync();
        final LedgerOpenRefusal r = _refusedBy(() => open(f));
        expect(r.kind, LedgerOpenKind.openFailed);
        expect(r.damaged, isFalse);
        expect(r.cause, isA<FileSystemException>());
        expect(
          () => ledgerFileExists(dir.path, f),
          throwsA(allOf(isA<FileSystemException>(), isNot(isA<StateError>()))),
        );
      });

      test('🔴 표도 식별도 없는 DB(머리만) = 이 앱의 원장이 아님 · 채우지 않는다', () {
        sqlite3.open(path(f))
          ..execute('PRAGMA journal_mode = WAL')
          ..close();
        final List<int> before = File(path(f)).readAsBytesSync();
        final LedgerOpenRefusal r = _refusedBy(() => open(f));
        expect(names(), <String>[f.fileName]);
        expect(r.kind, LedgerOpenKind.notOurs);
        expect(r.damaged, isFalse);
        expect(File(path(f)).readAsBytesSync(), before);
      });

      test('🔴 쪽이 깨짐(표 목록을 읽지 못함) = 열리지 않음 · 손상', () {
        make(f);
        final File file = File(path(f));
        final List<int> bytes = file.readAsBytesSync();
        // 머리(100바이트)는 두고 첫 쪽의 나무 머리를 부순다 — PRAGMA 는 지나고 sqlite_master 에서 막힌다.
        for (int i = 100; i < 116; i++) {
          bytes[i] = 0xff;
        }
        file.writeAsBytesSync(bytes, flush: true);
        final LedgerOpenRefusal r = _refusedBy(() => open(f));
        expect(names(), <String>[f.fileName], reason: '연결은 닫혔다(-wal · -shm 0)');
        expect(r.kind, LedgerOpenKind.openFailed);
        expect(r.damaged, isTrue);
        expect((r.cause! as SqliteException).resultCode, 11);
        expect(file.readAsBytesSync(), bytes);
      });

      test('🔴 기대 본문을 못 만듦(배포 실수) = 본문 다름 — «열리지 않음»(저장 공간 · 손상)이 아니다', () {
        make(f);
        final Database db = openLedgerDatabase(path(f));
        addTearDown(db.close);
        for (final String bad in <String>[
          'CREATE TABLE broken (',
          'SELECT 1;',
        ]) {
          final LedgerOpenRefusal r = _refusedBy(
            () => ensureLedgerSchema(db, f, clock: _at, scripts: <String>[bad]),
          );
          expect(r.kind, LedgerOpenKind.bodyMismatch, reason: bad);
          expect(r.damaged, isFalse);
        }
        // 🔵 걸음이 잘못된 배포(제어문)도 같다 — 파일의 판까지 이미 올라간 뒤.
        db.execute("INSERT INTO schema_version VALUES (2, 't', 'x')");
        final LedgerOpenRefusal step = _refusedBy(
          () => ensureLedgerSchema(
            db,
            f,
            clock: _at,
            migrations: <LedgerMigrationStep>[_step(2, 'END;')],
            target: 2,
          ),
        );
        expect(step.kind, LedgerOpenKind.bodyMismatch);
        expect(step.cause, isA<FormatException>());
      });

      test('🔴 열 수 없는 자리(폴더 없음) = 열리지 않음 · 손상 아님', () {
        final LedgerOpenRefusal r = _refusedBy(
          () =>
              openLocalLedger('${dir.path}/none/none', _modeOf(f), clock: _at),
        );
        expect(r.kind, LedgerOpenKind.openFailed);
        expect(r.damaged, isFalse);
        expect((r.cause! as SqliteException).resultCode, 14);
        expect(names(), isEmpty);
      });

      test('🔴 이주 걸음이 던짐 = 이주 실패(감싼 것 = SQL) · 원장은 옛 판 그대로', () {
        make(f);
        final Database db = openLedgerDatabase(path(f));
        addTearDown(db.close);
        final LedgerOpenRefusal r = _refusedBy(
          () => ensureLedgerSchema(
            db,
            f,
            clock: _at,
            migrations: <LedgerMigrationStep>[
              _step(2, 'INSERT INTO nowhere VALUES (1);'),
            ],
            target: 2,
          ),
        );
        expect(r.kind, LedgerOpenKind.migrationFailed);
        expect(r.cause, isA<SqliteException>());
        expect(r.damaged, isFalse);
        expect(
          db.select('SELECT max(version) AS v FROM schema_version').single['v'],
          1,
        );
        ensureLedgerSchema(db, f, clock: _at);
      });

      test('🔴 트랜잭션 안에서는 이주하지 않는다 = 이주 실패 · 백업 0', () {
        make(f);
        final Database db = openLedgerDatabase(path(f));
        addTearDown(db.close);
        // 🔵 이미 트랜잭션 안 = 백업을 시작하지 않는다.
        db.execute('BEGIN');
        final LedgerOpenRefusal r = _refusedBy(
          () => ensureLedgerSchema(
            db,
            f,
            clock: _at,
            migrations: <LedgerMigrationStep>[
              _step(2, 'CREATE TABLE ok (x INTEGER);'),
            ],
            target: 2,
          ),
        );
        db.execute('ROLLBACK');
        expect(r.kind, LedgerOpenKind.migrationFailed);
        expect(names().where((String n) => n.endsWith('.bak')), isEmpty);
      });

      test('🔴 낮은 판인데 걸음에 빈틈 = 걸음 없음(이주 실패가 아니다)', () {
        make(f);
        final Database db = openLedgerDatabase(path(f));
        addTearDown(db.close);
        for (final List<LedgerMigrationStep> steps
            in <List<LedgerMigrationStep>>[
              const <LedgerMigrationStep>[],
              <LedgerMigrationStep>[_step(3, 'CREATE TABLE gap (x INTEGER);')],
            ]) {
          final LedgerOpenRefusal r = _refusedBy(
            () => ensureLedgerSchema(
              db,
              f,
              clock: _at,
              migrations: steps,
              target: 3,
            ),
          );
          expect(r.kind, LedgerOpenKind.migrationMissing);
        }
      });

      test('🔴 새 설치가 실패 = 열리지 않음(원장이 아직 없다 · 표 0)', () {
        final Database db = openLedgerDatabase(path(f));
        addTearDown(db.close);
        final LedgerOpenRefusal r = _refusedBy(
          () => ensureLedgerSchema(
            db,
            f,
            clock: _at,
            scripts: <String>['CREATE TABLE broken ('],
          ),
        );
        expect(r.kind, LedgerOpenKind.openFailed);
        expect(r.damaged, isFalse);
        expect(
          db.select('SELECT count(*) AS n FROM sqlite_master').single['n'],
          0,
        );
      });

      test('🔴 새 설치인데 걸음에 빈틈 = 걸음 없음', () {
        final Database db = openLedgerDatabase(path(f));
        addTearDown(db.close);
        final LedgerOpenRefusal r = _refusedBy(
          () => ensureLedgerSchema(
            db,
            f,
            clock: _at,
            migrations: const <LedgerMigrationStep>[],
            target: 2,
          ),
        );
        expect(r.kind, LedgerOpenKind.migrationMissing);
      });
    });
  }

  test('🔴 :memory: (PRAGMA 되읽기 다름) = 열리지 않음 · 손상 아님 · 글자는 그대로', () {
    final LedgerOpenRefusal r = _refusedBy(
      () => openLedgerDatabase(':memory:'),
    );
    expect(r.kind, LedgerOpenKind.openFailed);
    expect(r.damaged, isFalse);
    expect(r.cause, isA<StateError>());
    expect(r.message, contains('PRAGMA journal_mode = memory'));
  });

  test('🔴 닫힌 연결 = 열리지 않음(어떤 던짐도 형 밖으로 새지 않는다)', () {
    final Database db = openLedgerDatabase(path(LedgerFile.live))..close();
    expect(
      _refusedBy(() => ensureLedgerSchema(db, LedgerFile.live)).kind,
      LedgerOpenKind.openFailed,
    );
  });

  group('LedgerOpenRefusal', () {
    SqliteException sql(int code) =>
        SqliteException(extendedResultCode: code, message: 'x');

    test('🔴 손상 = SQLITE_CORRUPT · SQLITE_NOTADB(확장 코드 포함) ∧ 열리지 않음뿐', () {
      for (final LedgerOpenKind k in LedgerOpenKind.values) {
        for (final (int code, bool damage) in <(int, bool)>[
          (11, true),
          (26, true),
          (11 | (1 << 8), true),
          (5, false), // BUSY
          (8, false), // READONLY
          (10, false), // IOERR
          (13, false), // FULL
          (14, false), // CANTOPEN
        ]) {
          expect(
            LedgerOpenRefusal(k, 'x', cause: sql(code)).damaged,
            damage && k == LedgerOpenKind.openFailed,
            reason: '${k.wire} · $code',
          );
        }
        expect(LedgerOpenRefusal(k, 'x').damaged, isFalse);
        expect(
          LedgerOpenRefusal(k, 'x', headerBroken: true).damaged,
          k == LedgerOpenKind.openFailed,
          reason: k.wire,
        );
        expect(
          LedgerOpenRefusal(k, 'x', cause: StateError('손상 11')).damaged,
          isFalse,
          reason: '글자를 들여다보지 않는다',
        );
      }
    });

    test('감싸기 — 성공은 그대로 · 이미 거부면 종류를 바꾸지 않는다 · 쌓인 자리를 잃지 않는다', () {
      expect(ledgerOpenGuarded(LedgerOpenKind.openFailed, () => 7), 7);
      final LedgerOpenRefusal inner = LedgerOpenRefusal(
        LedgerOpenKind.bodyMismatch,
        '안쪽',
      );
      expect(
        identical(
          _refusedBy(
            () =>
                ledgerOpenGuarded(LedgerOpenKind.openFailed, () => throw inner),
          ),
          inner,
        ),
        isTrue,
      );
      StackTrace? at;
      try {
        ledgerOpenGuarded(LedgerOpenKind.migrationFailed, _throwHere);
      } on LedgerOpenRefusal catch (e, s) {
        at = s;
        expect(e.kind, LedgerOpenKind.migrationFailed);
        expect(e.cause, isA<FormatException>());
      }
      expect('$at', contains('_throwHere'));
    });
  });
}

Never _throwHere() => throw const FormatException('걸음');
