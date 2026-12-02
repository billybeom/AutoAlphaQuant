// 🆕 미결 295(설계 13 §8 R315) — 있는 원장은 새로 만들지 않는다: 원장 파일 자리의 사실 · 옆 이름에서 만들기(실 파일 · 실 SQLite).
//
// 🔴 잡는 것: ① 0바이트 · 본체 없이 곁 파일만 · 식별 없는 빈 DB = 거부(만들지 않음 · 지우지 않음 · 한 바이트도 안 바뀜) ② «못 본 것» ≠
//    «없다» ③ 새 원장은 다 만든 뒤에야 제 이름을 얻는다(만들다 죽어도 제 이름의 반쪽이 남지 않는다) ④ 만드는 사이 생긴 파일을 덮지 않는다
//    ⑤ 닫힌 모의를 지울 때 본체가 마지막.

import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart' show SimLedgerDeleteResult;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, LedgerFile, RunMode;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/fake.dart';
import 'package:test/test.dart';

DateTime _clock() => DateTime.utc(2026, 12, 1, 9);

class _Clock implements Clock {
  const _Clock();

  @override
  DateTime nowUtc() => _clock();
}

RunMode _modeOf(LedgerFile f) =>
    identical(f, LedgerFile.live) ? RunMode.live : RunMode.simInternal;

Matcher _refuses(String text) => throwsA(
  isA<StateError>().having(
    (StateError e) => e.message,
    'message',
    contains(text),
  ),
);

int _tables(Database db) =>
    db
            .select(
              "SELECT count(*) AS n FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
            )
            .first['n']
        as int;

/// 이름이 [blocked] 인 파일만 크기를 못 읽게 한다(권한 · 입출력 — `existsSync` 는 그때도 false 다).
base class _Unreadable extends IOOverrides {
  _Unreadable(this.blocked);

  final String blocked;

  @override
  File createFile(String path) {
    final File real = super.createFile(path);
    return path.endsWith(blocked) ? _BlockedFile(real) : real;
  }
}

class _BlockedFile extends Fake implements File {
  _BlockedFile(this.real);

  final File real;

  @override
  bool existsSync() => false;

  @override
  int lengthSync() =>
      throw FileSystemException('막힘', real.path, const OSError('EACCES', 13));
}

/// 지운 차례를 적는다.
base class _DeleteLog extends IOOverrides {
  final List<String> deleted = <String>[];

  @override
  File createFile(String path) => _LoggedFile(super.createFile(path), deleted);
}

class _LoggedFile extends Fake implements File {
  _LoggedFile(this.real, this.log);

  final File real;
  final List<String> log;

  // 🔵 곁 파일은 «있다»고 답한다 — SQLite 가 닫으며 먼저 지우므로, 실제 유무에 맡기면 차례가 어떻든 본체 하나만 지워진다.
  @override
  bool existsSync() =>
      real.path.endsWith('-wal') ||
      real.path.endsWith('-shm') ||
      real.existsSync();

  @override
  int lengthSync() => real.lengthSync();

  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) =>
      real.openSync(mode: mode);

  @override
  void deleteSync({bool recursive = false}) {
    log.add(real.uri.pathSegments.last);
    if (real.existsSync()) real.deleteSync();
  }
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('aaq_presence_'));
  tearDown(() => dir.deleteSync(recursive: true));

  File at(String name) => File('${dir.path}/$name');

  List<String> names() => <String>[
    for (final FileSystemEntity e in dir.listSync())
      e.uri.pathSegments.lastWhere((String s) => s.isNotEmpty),
  ]..sort();

  Database open(LedgerFile f, {DateTime Function()? clock}) =>
      openLocalLedger(dir.path, _modeOf(f), clock: clock ?? _clock);

  group('ledgerFileExists', () {
    for (final LedgerFile f in LedgerFile.values) {
      test('${f.fileName} — 만든 적 없음 = false · 있음 = true(곁 파일이 있어도)', () {
        expect(ledgerFileExists(dir.path, f), isFalse);
        expect(ledgerFileExists('${dir.path}/없는폴더', f), isFalse);
        open(f).close();
        expect(ledgerFileExists(dir.path, f), isTrue);
        for (final String s in kLedgerSidecars) {
          at('${f.fileName}$s').writeAsStringSync('x');
        }
        expect(ledgerFileExists(dir.path, f), isTrue);
      });

      test('🔴 ${f.fileName} — 0바이트 = 거부 · 파일은 그대로', () {
        at(f.fileName).createSync();
        expect(() => ledgerFileExists(dir.path, f), _refuses('비었다'));
        expect(at(f.fileName).lengthSync(), 0);
        expect(names(), <String>[f.fileName]);
      });

      for (final String s in <String>['-wal', '-shm', '-journal']) {
        test('🔴 ${f.fileName} — 본체 없이 $s 만 = 거부(빈 곁 파일이어도)', () {
          at('${f.fileName}$s').createSync();
          expect(() => ledgerFileExists(dir.path, f), _refuses(s));
          expect(names(), <String>['${f.fileName}$s']);
        });
      }

      test('${f.fileName} — 다른 파일의 자리와 무관하다', () {
        final LedgerFile other = LedgerFile.values.firstWhere(
          (LedgerFile o) => !identical(o, f),
        );
        at(other.fileName).createSync();
        at('${other.fileName}-wal').createSync();
        expect(ledgerFileExists(dir.path, f), isFalse);
      });
    }

    test('곁 파일 목록 = SQLite 가 두는 셋(WAL · 공유 메모리 · 되돌림 저널)', () {
      expect(kLedgerSidecars, <String>['-wal', '-shm', '-journal']);
    });

    for (final String s in <String>['', '-wal', '-shm', '-journal']) {
      test('🔴 볼 수 없음(권한 · 입출력) ≠ 없음 — «ledger.sqlite$s» 를 못 보면 던진다', () {
        expect(
          () => IOOverrides.runWithIOOverrides(
            () => ledgerFileExists(dir.path, LedgerFile.live),
            _Unreadable('ledger.sqlite$s'),
          ),
          throwsA(isA<FileSystemException>()),
        );
      });
    }
  });

  group('openLocalLedger — 있는 파일은 새로 만들지 않는다', () {
    test('🔵 까닭(SQLite 의 사실) — 0바이트 본체를 그냥 열면 남은 -wal 을 지운다', () {
      final Directory a = Directory('${dir.path}/a')..createSync();
      final Database db = openLedgerDatabase('${a.path}/x.sqlite');
      db.execute('CREATE TABLE t (a)');
      final Uint8List wal = File('${a.path}/x.sqlite-wal').readAsBytesSync();
      db.close();
      expect(wal, isNotEmpty);
      at('x.sqlite-wal').writeAsBytesSync(wal);
      at('x.sqlite').createSync();
      final Database raw = sqlite3.open(at('x.sqlite').path);
      expect(_tables(raw), 0);
      raw.close();
      expect(at('x.sqlite-wal').existsSync(), isFalse);
    });

    for (final LedgerFile f in LedgerFile.values) {
      test('🔴 ${f.fileName} — 잘린 본체(0바이트) + 살아 있는 -wal = 거부 · 둘 다 그대로', () {
        final Directory a = Directory('${dir.path}/a')..createSync();
        final Database db = openLocalLedger(a.path, _modeOf(f), clock: _clock);
        db.execute(
          "INSERT INTO schema_version (version, applied_at, description) VALUES (0, 't', 'x')",
        );
        final Uint8List wal = File('${a.path}/${f.fileName}-wal')
            .readAsBytesSync();
        db.close();
        expect(wal, isNotEmpty);
        at(f.fileName).createSync();
        at('${f.fileName}-wal').writeAsBytesSync(wal);
        expect(() => open(f), _refuses('비었다'));
        expect(at(f.fileName).lengthSync(), 0);
        expect(at('${f.fileName}-wal').readAsBytesSync(), wal);
      });

      test('🔴 ${f.fileName} — 본체 없이 -wal 만 = 거부 · 만들지 않는다', () {
        at('${f.fileName}-wal').writeAsBytesSync(<int>[1, 2, 3]);
        expect(() => open(f), _refuses('-wal'));
        expect(names(), <String>['${f.fileName}-wal']);
        expect(at('${f.fileName}-wal').readAsBytesSync(), <int>[1, 2, 3]);
      });

      test('🔴 ${f.fileName} — 표도 식별도 없는 파일(머리만) = 거부 · 채우지 않는다', () {
        openLedgerDatabase(at(f.fileName).path).close();
        final Uint8List before = at(f.fileName).readAsBytesSync();
        expect(before, isNotEmpty);
        expect(() => open(f), _refuses('식별'));
        expect(at(f.fileName).readAsBytesSync(), before);
        final Database raw = sqlite3.open(at(f.fileName).path);
        expect(_tables(raw), 0);
        raw.close();
      });
    }

    test('식별이 있으면 지나간다(다른 계열 · 판 · 본문 = ensureLedgerSchema 몫)', () {
      final Database db = openLedgerDatabase(at('x.sqlite').path);
      addTearDown(db.close);
      expect(
        () => requireLedgerIdentity(db, LedgerFile.live),
        _refuses('ledger.sqlite'),
      );
      db.execute('PRAGMA application_id = 1');
      requireLedgerIdentity(db, LedgerFile.live);
    });
  });

  group('머리가 깨진 본체 — 열기 앞에 거부(열고 닫는 것만으로 원장이 바뀐다)', () {
    /// 살아 있는 -wal 이 있는 원장(프로세스가 죽은 꼴)의 바이트.
    (Uint8List, Uint8List) crashed(LedgerFile f) {
      final Directory a = Directory('${dir.path}/a')..createSync();
      final Database db = openLocalLedger(a.path, _modeOf(f), clock: _clock);
      db.execute(
        "INSERT INTO schema_version (version, applied_at, description) VALUES (0, 't', 'x')",
      );
      final (Uint8List, Uint8List) out = (
        File('${a.path}/${f.fileName}').readAsBytesSync(),
        File('${a.path}/${f.fileName}-wal').readAsBytesSync(),
      );
      db.close();
      return out;
    }

    final Map<String, Uint8List Function(Uint8List)> spoil =
        <String, Uint8List Function(Uint8List)>{
          '0 으로 채워짐': (Uint8List b) => Uint8List(b.length),
          '머리 한 글자': (Uint8List b) => Uint8List.fromList(b)..[0] = 0x73,
          '머리 끝 글자': (Uint8List b) => Uint8List.fromList(b)..[15] = 0x20,
          '머리보다 짧음': (Uint8List b) => Uint8List.sublistView(b, 0, 15),
        };

    test('🔵 까닭(SQLite 의 사실) — 0 으로 채워진 본체를 그냥 열고 닫으면 본체가 바뀌고 -wal 이 사라진다', () {
      final (Uint8List body, Uint8List wal) = crashed(LedgerFile.live);
      at('x.sqlite').writeAsBytesSync(Uint8List(body.length));
      at('x.sqlite-wal').writeAsBytesSync(wal);
      expect(
        () => openLedgerDatabase(at('x.sqlite').path),
        throwsA(
          isA<LedgerOpenRefusal>().having(
            (LedgerOpenRefusal e) => e.cause,
            'cause',
            isA<SqliteException>(),
          ),
        ),
      );
      expect(at('x.sqlite').readAsBytesSync(), isNot(Uint8List(body.length)));
      expect(at('x.sqlite-wal').existsSync(), isFalse);
    });

    for (final LedgerFile f in LedgerFile.values) {
      spoil.forEach((String name, Uint8List Function(Uint8List) break_) {
        test('🔴 ${f.fileName} · $name + 살아 있는 -wal = 거부 · 둘 다 그대로', () {
          final (Uint8List body, Uint8List wal) = crashed(f);
          final Uint8List bad = break_(body);
          at(f.fileName).writeAsBytesSync(bad);
          at('${f.fileName}-wal').writeAsBytesSync(wal);
          expect(() => open(f), _refuses('머리'));
          expect(at(f.fileName).readAsBytesSync(), bad);
          expect(at('${f.fileName}-wal').readAsBytesSync(), wal);
        });
      });

      test('🔴 ${f.fileName} · 죽은 프로세스의 원장(멀쩡한 본체 + -wal)은 열린다 — 행이 그대로다', () {
        final (Uint8List body, Uint8List wal) = crashed(f);
        at(f.fileName).writeAsBytesSync(body);
        at('${f.fileName}-wal').writeAsBytesSync(wal);
        final Database db = open(f);
        addTearDown(db.close);
        expect(
          db.select('SELECT version FROM schema_version ORDER BY version'),
          hasLength(2),
        );
      });
    }

    test('파일을 열어 둔 채로 남기지 않는다(본 뒤 지울 수 있다)', () {
      at('ledger.sqlite').writeAsStringSync('x');
      expect(
        () => requireLedgerHeader(dir.path, LedgerFile.live),
        _refuses('머리'),
      );
      at('ledger.sqlite').deleteSync();
      open(LedgerFile.live).close();
      requireLedgerHeader(dir.path, LedgerFile.live);
      at('ledger.sqlite').deleteSync();
    });
  });

  group('settleLedger — 커밋을 본 파일까지', () {
    test('내려간다 = true · 본체 하나만으로 행이 보인다', () {
      final Database db = open(LedgerFile.live);
      addTearDown(db.close);
      db.execute(
        "INSERT INTO schema_version (version, applied_at, description) VALUES (0, 't', 'x')",
      );
      expect(settleLedger(db), isTrue);
      final Directory copy = Directory('${dir.path}/copy')..createSync();
      at('ledger.sqlite').copySync('${copy.path}/ledger.sqlite');
      final Database again = sqlite3.open('${copy.path}/ledger.sqlite');
      addTearDown(again.close);
      expect(again.select('SELECT * FROM schema_version'), hasLength(2));
    });

    test('🔴 다른 연결이 앞 시점을 읽는 중이면 false(다 내려가지 않았다)', () {
      final Database db = open(LedgerFile.live);
      addTearDown(db.close);
      db.execute('PRAGMA busy_timeout = 1');
      final Database reader = sqlite3.open(at('ledger.sqlite').path)
        ..execute('BEGIN')
        ..select('SELECT count(*) FROM schema_version');
      addTearDown(reader.close);
      db.execute(
        "INSERT INTO schema_version (version, applied_at, description) VALUES (0, 't', 'x')",
      );
      expect(settleLedger(db), isFalse);
      reader.execute('COMMIT');
      expect(settleLedger(db), isTrue);
    });
  });

  group('openLocalLedger — 새 원장은 다 만든 뒤에야 제 이름을 얻는다', () {
    for (final LedgerFile f in LedgerFile.values) {
      test('🔴 ${f.fileName} — 본체 하나만으로 온전하다(곁 파일 없이 열린다) · 옆 이름이 남지 않는다', () {
        final Database db = open(f);
        addTearDown(db.close);
        expect(names().where((String n) => n.contains('.new')), isEmpty);
        final Directory copy = Directory('${dir.path}/copy')..createSync();
        at(f.fileName).copySync('${copy.path}/${f.fileName}');
        final Database again = openLocalLedger(
          copy.path,
          _modeOf(f),
          clock: () => throw StateError('다시 만들면 안 된다'),
        );
        addTearDown(again.close);
        expect(again.select('SELECT * FROM schema_version'), hasLength(1));
        expect(again.select('PRAGMA journal_mode').single.values.single, 'wal');
      });

      test('🔴 ${f.fileName} — 만들다 죽은 옆 이름(곁 파일까지)은 원장이 아니다 → 새로 만든다', () {
        for (final String s in <String>['', '-wal', '-shm', '-journal']) {
          at('${f.fileName}.new$s').writeAsStringSync('반쪽');
        }
        final Database db = open(f);
        addTearDown(db.close);
        expect(_tables(db), greaterThan(80));
        expect(names().where((String n) => n.contains('.new')), isEmpty);
      });

      test('🔴 ${f.fileName} — 만들다 실패 = 제 이름이 생기지 않는다 → 고쳐지면 열린다', () {
        expect(
          () => open(f, clock: () => throw StateError('시계')),
          _refuses('시계'),
        );
        expect(at(f.fileName).existsSync(), isFalse);
        expect(ledgerFileExists(dir.path, f), isFalse);
        final Database db = open(f);
        addTearDown(db.close);
        expect(db.select('SELECT * FROM schema_version'), hasLength(1));
      });

      test('🔴 ${f.fileName} — 만드는 사이 같은 이름이 생기면 덮지 않는다', () {
        expect(
          () => open(
            f,
            clock: () {
              at(f.fileName).writeAsStringSync('남의 것');
              return _clock();
            },
          ),
          _refuses('덮지 않는다'),
        );
        expect(at(f.fileName).readAsStringSync(), '남의 것');
      });

      test('🔴 ${f.fileName} — 본체까지 내려 써지지 않으면(다른 연결이 쥠) 쓰지 않는다', () {
        Database? other;
        expect(
          () => open(
            f,
            clock: () {
              other ??= sqlite3.open(at('${f.fileName}.new').path)
                ..select('SELECT count(*) FROM sqlite_master');
              return _clock();
            },
          ),
          _refuses('내려 써지지 않았다'),
        );
        other!.close();
        expect(at(f.fileName).existsSync(), isFalse);
      });
    }

    test('다시 열기는 만들지 않는다(시계를 부르지 않는다)', () {
      open(LedgerFile.live).close();
      final Database again = open(
        LedgerFile.live,
        clock: () => throw StateError('다시 만들면 안 된다'),
      );
      addTearDown(again.close);
      expect(again.select('SELECT * FROM schema_version'), hasLength(1));
    });

    test('원장 폴더가 없으면 실패 그대로(폴더를 만들지 않는다)', () {
      expect(
        () => openLocalLedger('${dir.path}/없는폴더', RunMode.live),
        throwsA(
          isA<LedgerOpenRefusal>().having(
            (LedgerOpenRefusal e) => e.cause,
            'cause',
            isA<SqliteException>(),
          ),
        ),
      );
      expect(Directory('${dir.path}/없는폴더').existsSync(), isFalse);
    });
  });

  test('🔴 닫힌 모의 지우기 — 본체가 마지막(곁 파일만 남는 자리가 없다)', () {
    final Database sim = open(LedgerFile.sim);
    sim.execute(
      'INSERT INTO mode_transition (transition_id, axis, mode, exec_policy, decision_id, committed_at) VALUES '
      "('MT-000001', 'RUN_MODE', 'SIM_INTERNAL', 'EXECUTE', 'D', '2026-12-01T00:00:00.000Z'), "
      "('MT-000002', 'CLOSE', 'SIM_INTERNAL', 'EXECUTE', 'D', '2026-12-01T00:00:01.000Z')",
    );
    sim.execute(
      'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
      "VALUES ('D1', '2026-12-01T00:00:00.000Z', '2026-12-01', 'SIM_INTERNAL', 'MANUAL', 'P0S', 'x', 'SIM_LEDGER_DISCARD', 'h')",
    );
    sim.close();
    final _DeleteLog log = _DeleteLog();
    final SimLedgerDeleteResult r = IOOverrides.runWithIOOverrides(
      () => deleteClosedSimLedger(dir.path, clock: const _Clock()),
      log,
    );
    expect(r, SimLedgerDeleteResult.deleted);
    expect(log.deleted, <String>[
      'ledger_sim.sqlite-wal',
      'ledger_sim.sqlite-shm',
      'ledger_sim.sqlite',
    ]);
    expect(names(), isEmpty);
  });
}
