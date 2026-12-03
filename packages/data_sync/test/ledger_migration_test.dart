// R289 — 로컬 원장 판 이주 실행기(실물 이주 0개 — 시험 전용 가짜 걸음 · 설계 13 §8 R289 · R20 Q0).
//
// 🔵 잡는 것: ① 성공 = 판 · 표 · 행 · 백업 · 외래키 · 새 설치와 같은 본문 ② 🔴 중간 실패 = 옛 파일 그대로(판 · 본문 · 행) · 다시 열기
//    ③ 두 번 열기 = 쓰기 0 ④ 🔴 해시 모집단 · 스탬프를 바꾸는 걸음 = 거부 ⑤ 백업이 원장과 다르거나 만들 수 없으면 시작하지 않음
//    ⑥ 백업 뒤 다른 연결이 쓰면 물러남 ⑦ 빈틈 있는 걸음 · 제어문 · 다른 본문 = 거부 ⑧ sim · live 파일마다 따로(`@sim` 줄).

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/local/ledger_migration.dart';
import 'package:data_sync/src/local/ledger_schema_body.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/ledger_golden.dart';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 11, 10, 21, 30);
}

DateTime _v1At() => DateTime.utc(2026, 10, 21, 9);
// 🔵 기기 현지 시각으로 준다 — 원장에는 UTC 로 적혀야 한다.
DateTime _at() => DateTime.utc(2027, 1, 5, 0, 30).toLocal();

/// v2 = 모집단 표에 칸 하나(투영 밖) · 새 표(파일별 CHECK).
const LedgerMigrationStep _two = LedgerMigrationStep(
  to: 2,
  description: '시험 v2',
  liveSql: '''
ALTER TABLE executions ADD COLUMN fake_alias TEXT;
CREATE TABLE IF NOT EXISTS fake_note (
    note_id TEXT NOT NULL PRIMARY KEY,
    mode    TEXT NOT NULL CHECK (mode = 'LIVE'),   -- @sim ledger
    body    TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_fake_note ON fake_note(body);
''',
);

/// v3 = 부모 표 다시 만들기(CHECK 넓힘) — 자식 행이 있어도 되는가.
const LedgerMigrationStep _three = LedgerMigrationStep(
  to: 3,
  description: '시험 v3',
  liveSql: '''
CREATE TABLE migration_run__new (
    run_id          TEXT    NOT NULL PRIMARY KEY,
    kind            TEXT    NOT NULL CHECK (kind IN ('PLAN','EMERGENCY','DRILL')),
    role            TEXT    NOT NULL CHECK (role IN ('OLD_DEVICE','NEW_DEVICE')),
    device_id       TEXT    NOT NULL,
    operator_epoch  INTEGER NOT NULL CHECK (operator_epoch >= 0),
    decision_id     TEXT,
    started_at      TEXT    NOT NULL
);
INSERT INTO migration_run__new SELECT * FROM migration_run;
DROP TABLE migration_run;
ALTER TABLE migration_run__new RENAME TO migration_run;
''',
);

LedgerMigrationStep _step(int to, String sql) =>
    LedgerMigrationStep(to: to, description: '시험 v$to', liveSql: sql);

/// 🆕 R314 — 종류가 붙은 거부(감싼 것 = [T]).
Matcher _refusesAs<T>(LedgerOpenKind kind) => throwsA(
  isA<LedgerOpenRefusal>()
      .having((LedgerOpenRefusal e) => e.kind, 'kind', kind)
      .having((LedgerOpenRefusal e) => e.cause, 'cause', isA<T>()),
);

/// 🆕 R314 — 글자 + 종류(기본 = 이주 실패).
Matcher _refuses(
  String text, {
  LedgerOpenKind kind = LedgerOpenKind.migrationFailed,
}) => throwsA(
  isA<LedgerOpenRefusal>()
      .having((LedgerOpenRefusal e) => e.message, 'message', contains(text))
      .having((LedgerOpenRefusal e) => e.kind, 'kind', kind)
      .having((LedgerOpenRefusal e) => e.damaged, 'damaged', isFalse),
);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('aaq_mig_'));
  tearDown(() => dir.deleteSync(recursive: true));

  String path(LedgerFile f) => '${dir.path}/${f.fileName}';

  List<String> names() => <String>[
    for (final FileSystemEntity e in dir.listSync())
      if (!e.path.endsWith('-wal') && !e.path.endsWith('-shm'))
        e.uri.pathSegments.last,
  ]..sort();

  List<String> backups() => <String>[
    for (final String n in names())
      if (n.endsWith('.bak')) n,
  ];

  Database reopen(LedgerFile f) {
    final Database db = openLedgerDatabase(path(f));
    addTearDown(db.close);
    return db;
  }

  /// v1 원장 한 벌 — 골든 행 · 스탬프 · 이전 저널(부모 · 자식).
  Database v1(LedgerFile f) {
    final Database db = reopen(f);
    ensureLedgerSchema(db, f, clock: _v1At);
    if (identical(f, LedgerFile.live)) {
      db.execute('PRAGMA foreign_keys = OFF');
      loadLedgerGolden(db);
      db.execute('PRAGMA foreign_keys = ON');
      LedgerHashStamper(db, clock: _Clock()).stampThrough('2026-11-09');
    }
    db.execute(
      "INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, started_at) VALUES ('mig-1', 'PLAN', 'OLD_DEVICE', 'd', 0, 't')",
    );
    db.execute(
      "INSERT INTO migration_step (run_id, step, state, at) VALUES ('mig-1', 'S1', 'DONE', 't')",
    );
    return db;
  }

  void up(
    Database db,
    LedgerFile f,
    List<LedgerMigrationStep> steps, {
    int? target,
  }) => ensureLedgerSchema(
    db,
    f,
    clock: _at,
    migrations: steps,
    target: target ?? steps.last.to,
  );

  List<String> versions(Database db) => <String>[
    for (final Row r in db.select(
      'SELECT version, applied_at, description FROM schema_version ORDER BY version',
    ))
      '${r['version']} ${r['applied_at']} ${r['description']}',
  ];

  /// 원장 전체(표마다 모든 행) — 되돌림 대조용.
  Map<String, List<List<Object?>>> dump(
    Database db,
  ) => <String, List<List<Object?>>>{
    for (final Row t in db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    ))
      t['name'] as String: <List<Object?>>[
        for (final Row r in db.select('SELECT * FROM ${t['name']}')) r.values,
      ],
  };

  int fk(Database db) =>
      db.select('PRAGMA foreign_keys').first.values.first! as int;

  final LedgerBody bodyV1 = LedgerBody.ofScripts(
    ledgerSchemaV1Scripts(LedgerFile.live),
  );

  /// 실패했다 = 옛 파일 그대로 — 판 · 본문 · 모든 행 · 외래키 켜짐 · 트랜잭션 끝.
  void expectUntouched(Database db, Map<String, List<List<Object?>>> before) {
    expect(db.autocommit, isTrue);
    expect(fk(db), 1);
    expect(dump(db), before);
    expect(LedgerBody.read(db).differencesFrom(bodyV1), isEmpty);
    expect(versions(db), hasLength(1));
    expect(names().where((String n) => n.contains('.partial')), isEmpty);
  }

  group('실물 걸음', () {
    test('v1 이 첫 판 — 0개 · 이 앱의 판까지 빈틈이 없다(판을 올리면 걸음도 같이)', () {
      expect(kLedgerMigrationSteps, hasLength(schemaVersion - 1));
      expect(
        ledgerMigrationPath(kLedgerMigrationSteps, from: 1, to: schemaVersion),
        kLedgerMigrationSteps,
      );
    });

    test('길 — 빈틈 · 겹침 · 판 0 = 없음 · 같은 판 = 빈 길', () {
      const List<LedgerMigrationStep> both = <LedgerMigrationStep>[
        _three,
        _two,
      ];
      expect(ledgerMigrationPath(both, from: 1, to: 3), <LedgerMigrationStep>[
        _two,
        _three,
      ]);
      expect(ledgerMigrationPath(both, from: 2, to: 3), <LedgerMigrationStep>[
        _three,
      ]);
      expect(ledgerMigrationPath(both, from: 3, to: 3), isEmpty);
      expect(
        ledgerMigrationPath(
          const <LedgerMigrationStep>[_three],
          from: 1,
          to: 3,
        ),
        isNull,
      );
      expect(
        ledgerMigrationPath(
          const <LedgerMigrationStep>[_two, _two],
          from: 1,
          to: 2,
        ),
        isNull,
      );
      expect(ledgerMigrationPath(both, from: 0, to: 0), isNull);
    });
  });

  group('성공', () {
    test('v1 → v3 한 번에 — 판 세 행 · 옛 행 그대로 · 표 다시 만들기 · 외래키 켜짐 · 체인 판정 그대로', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      final LedgerIntegrityVerdict chain = ledgerChainVerdictOf(db);
      expect(chain.ok, isTrue);
      expect(chain.daysChecked, greaterThan(0));
      expect(before['executions'], isNotEmpty);

      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);

      expect(versions(db), <String>[
        '1 2026-10-21T09:00:00.000Z v1 — 02 기본 + 배치 A·B·C·F 한 판(ledger.sqlite)',
        '2 2027-01-05T00:30:00.000Z 시험 v2',
        '3 2027-01-05T00:30:00.000Z 시험 v3',
      ]);
      expect(db.autocommit, isTrue);
      expect(fk(db), 1);
      final Map<String, List<List<Object?>>> after = dump(db);
      for (final String t in before.keys) {
        if (t == 'schema_version' || t == 'executions') continue;
        expect(after[t], before[t], reason: t);
      }
      expect(after['executions'], <List<Object?>>[
        for (final List<Object?> r in before['executions']!)
          <Object?>[...r, null],
      ]);
      expect(
        after['migration_step'],
        hasLength(1),
        reason: '부모를 다시 만들어도 자식이 남는다',
      );
      expect(ledgerChainVerdictOf(db).summaryJson(), chain.summaryJson());
      // 새 CHECK 가 실제로 걸렸다.
      db.execute("UPDATE migration_run SET kind = 'DRILL'");
      expect(
        () => db.execute(
          "INSERT INTO migration_step (run_id, step, state, at) VALUES ('none', 's', 'DONE', 't')",
        ),
        throwsA(isA<SqliteException>()),
        reason: '외래키가 다시 켜졌다',
      );
    });

    test('백업 하나 — 이름 = 내용 지문 · 판 1 · 옛 본문 · 옛 행 · 찌꺼기 0', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      expect(backups(), hasLength(1));
      expect(
        backups().single,
        matches(RegExp(r'^ledger\.sqlite\.pre-v3-[0-9a-f]{16}\.bak$')),
      );
      expect(names(), <String>['ledger.sqlite', backups().single]);
      final Database bak = sqlite3.open('${dir.path}/${backups().single}');
      addTearDown(bak.close);
      expect(dump(bak), before);
      expect(LedgerBody.read(bak).differencesFrom(bodyV1), isEmpty);
      // 백업은 그대로 v1 앱이 열 수 있는 원장이다.
      ensureLedgerSchema(bak, LedgerFile.live);
    });

    test('앞선 시도의 찌꺼기(.partial · -journal)가 있어도 올린다', () {
      final Database db = v1(LedgerFile.live);
      for (final String s in const <String>['', '-journal', '-wal', '-shm']) {
        File('${path(LedgerFile.live)}.pre-v2.partial$s')
            .writeAsStringSync('찌꺼기');
      }
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]);
      expect(versions(db), hasLength(2));
      expect(names(), <String>['ledger.sqlite', backups().single]);
      expect(
        dir.listSync().where(
          (FileSystemEntity e) => e.path.contains('.partial'),
        ),
        isEmpty,
      );
    });

    test('새 설치 = v1 + 걸음 한 번에 — 이주한 파일과 본문이 같다 · 백업 0', () {
      final Database fresh = openLedgerDatabase('${dir.path}/fresh.sqlite');
      addTearDown(fresh.close);
      up(fresh, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      expect(versions(fresh), hasLength(3));
      expect(backups(), isEmpty);
      final Database moved = v1(LedgerFile.live);
      up(moved, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      expect(
        LedgerBody.read(moved).differencesFrom(LedgerBody.read(fresh)),
        isEmpty,
      );
      expect(
        LedgerBody.read(moved).fingerprint,
        LedgerBody.read(fresh).fingerprint,
      );
    });

    test('새 설치 중간 실패 = 표 0(v1 까지만 남기지 않는다)', () {
      final Database db = reopen(LedgerFile.live);
      expect(
        () => up(db, LedgerFile.live, <LedgerMigrationStep>[
          _two,
          _step(3, 'CREATE TABLE broken ('),
        ]),
        _refusesAs<SqliteException>(LedgerOpenKind.openFailed),
      );
      expect(dump(db), isEmpty);
      expect(db.autocommit, isTrue);
    });

    test('두 번 열기 = 쓰기 0 — 판 · 백업이 늘지 않고 파일 본문도 그대로다', () {
      final Database db = v1(LedgerFile.live);
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      final Map<String, List<List<Object?>>> after = dump(db);
      final List<String> files = names();
      final Database other = reopen(LedgerFile.live);
      final Object? seen = db.select('PRAGMA data_version').first.values.first;
      up(other, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      expect(db.select('PRAGMA data_version').first.values.first, seen);
      expect(dump(other), after);
      expect(names(), files);
    });

    test('v2 에서 v3 만 — 이미 오른 걸음을 다시 밟지 않는다 · 옛 백업을 덮지 않는다', () {
      final Database db = v1(LedgerFile.live);
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]);
      final String first = backups().single;
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      expect(versions(db), hasLength(3));
      expect(backups(), hasLength(2));
      expect(backups(), contains(first));
      expect(backups().last, startsWith('ledger.sqlite.pre-v3-'));
    });

    test('모집단 표를 다른 행 차례로 다시 만들어도 같은 행이면 통과', () {
      final Database db = v1(LedgerFile.live);
      for (final String id in <String>['p', 'q']) {
        db.execute(
          "INSERT INTO cash_flow (flow_id, trade_date, amount, kind, recorded_at) VALUES ('$id', '2026-11-10', 1, 'DEPOSIT', '2026-11-10T00:00:00Z')",
        );
      }
      List<Object?> ids() => <Object?>[
        for (final Row r in db.select(
          'SELECT flow_id FROM cash_flow ORDER BY rowid',
        ))
          r['flow_id'],
      ];
      final List<Object?> before = ids();
      up(db, LedgerFile.live, <LedgerMigrationStep>[
        _step(
          2,
          'CREATE TABLE cash_flow__new AS SELECT * FROM cash_flow ORDER BY rowid DESC;\n'
          'DROP TABLE cash_flow;\n'
          'ALTER TABLE cash_flow__new RENAME TO cash_flow;',
        ),
      ]);
      expect(ids(), before.reversed.toList());
    });

    test('모집단 밖 값은 걸음이 바꿀 수 있다', () {
      final Database db = v1(LedgerFile.live);
      up(db, LedgerFile.live, <LedgerMigrationStep>[
        _step(2, "UPDATE migration_step SET state = 'FAILED';"),
      ]);
      expect(
        db.select('SELECT state FROM migration_step').single['state'],
        'FAILED',
      );
      expect(versions(db), hasLength(2));
    });

    test('🔴 이미 깨진 체인도 깨진 그대로 옮긴다 — 정정은 새 앱에서', () {
      final Database db = v1(LedgerFile.live);
      db.execute(
        "UPDATE ledger_daily_hash SET day_hash = replace(day_hash, substr(day_hash, 1, 1), 'f')",
      );
      final LedgerIntegrityVerdict broken = ledgerChainVerdictOf(db);
      expect(broken.ok, isFalse);
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]);
      expect(ledgerChainVerdictOf(db).summaryJson(), broken.summaryJson());
      expect(versions(db), hasLength(2));
    });
  });

  group('파일마다 따로', () {
    test('sim 파일 = SIM 판 CHECK · live 파일은 그대로', () {
      final Database live = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> liveBefore = dump(live);
      final Database sim = v1(LedgerFile.sim);
      up(sim, LedgerFile.sim, const <LedgerMigrationStep>[_two]);
      sim.execute("INSERT INTO fake_note VALUES ('n1', 'SIM_INTERNAL', 'b')");
      expect(
        () => sim.execute("INSERT INTO fake_note VALUES ('n2', 'LIVE', 'b')"),
        throwsA(isA<SqliteException>()),
      );
      expect(backups().single, startsWith('ledger_sim.sqlite.pre-v2-'));
      expectUntouched(live, liveBefore);
      up(live, LedgerFile.live, const <LedgerMigrationStep>[_two]);
      live.execute("INSERT INTO fake_note VALUES ('n1', 'LIVE', 'b')");
      expect(
        () => live.execute(
          "INSERT INTO fake_note VALUES ('n2', 'SIM_INTERNAL', 'b')",
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(backups(), hasLength(2));
    });
  });

  group('🔴 실패 = 옛 파일 그대로', () {
    test('둘째 걸음이 터지면 첫 걸음도 없다 · 되풀이해도 백업 하나 · 고친 걸음으로 다시 올라간다', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      final List<LedgerMigrationStep> bad = <LedgerMigrationStep>[
        _two,
        _step(
          3,
          'CREATE TABLE half (x INTEGER);\nINSERT INTO nowhere VALUES (1);',
        ),
      ];
      for (int i = 0; i < 2; i++) {
        expect(
          () => up(db, LedgerFile.live, bad),
          _refusesAs<SqliteException>(LedgerOpenKind.migrationFailed),
        );
        expectUntouched(db, before);
        expect(backups(), hasLength(1));
      }
      // v1 앱은 여전히 이 파일을 연다.
      ensureLedgerSchema(reopen(LedgerFile.live), LedgerFile.live);
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two, _three]);
      expect(versions(db), hasLength(3));
      expect(backups(), hasLength(1), reason: '같은 원장 = 같은 백업 이름');
    });

    for (final (String what, String sql, String where)
        in <(String, String, String)>[
          ('모집단 값', 'UPDATE executions SET price = price + 1;', 'executions'),
          (
            '모집단 행 더하기',
            "INSERT INTO cash_flow (flow_id, trade_date, amount, kind, recorded_at) VALUES ('x', '2026-11-01', 1, 'DEPOSIT', '2026-11-01T00:00:00Z');",
            'cash_flow',
          ),
          ('모집단 행 지우기', 'DELETE FROM decision_log;', 'decision_log'),
          (
            '스탬프 체인',
            "UPDATE ledger_daily_hash SET chain_hash = 'x';",
            'ledger_daily_hash',
          ),
          (
            '스탬프 형식 판',
            'UPDATE ledger_daily_hash SET hash_format_version = 2;',
            'ledger_daily_hash',
          ),
          (
            '스탬프 하루 해시',
            "UPDATE ledger_daily_hash SET day_hash = 'x';",
            'ledger_daily_hash',
          ),
          (
            '스탬프 날',
            "UPDATE ledger_daily_hash SET authored_date = '2020' || substr(authored_date, 5);",
            'ledger_daily_hash',
          ),
          (
            '스탬프 쓴 시각',
            "UPDATE ledger_daily_hash SET created_at = 't';",
            'ledger_daily_hash',
          ),
          (
            '스탬프 행 수',
            "UPDATE ledger_daily_hash SET row_counts = '{}';",
            'ledger_daily_hash',
          ),
          (
            '외래키',
            "INSERT INTO migration_step (run_id, step, state, at) VALUES ('none', 's', 'DONE', 't');",
            'foreign_key_check',
          ),
        ]) {
      test('$what 를 바꾸는 걸음 = 거부', () {
        final Database db = v1(LedgerFile.live);
        final Map<String, List<List<Object?>>> before = dump(db);
        expect(
          () => up(db, LedgerFile.live, <LedgerMigrationStep>[
            _two,
            _step(3, sql),
          ]),
          _refuses('이주 결과가 기대와 다르다($where'),
        );
        expectUntouched(db, before);
        expect(backups(), hasLength(1));
      });
    }

    test('모집단 글자 하나 — 낮은 바이트가 같은 한글도 다른 값이다', () {
      final Database db = v1(LedgerFile.live);
      db.execute(
        "INSERT INTO cash_flow (flow_id, trade_date, amount, kind, recorded_at, note) VALUES ('n', '2026-11-10', 1, 'DEPOSIT', '2026-11-10T00:00:00Z', char(44032))",
      );
      final Map<String, List<List<Object?>>> before = dump(db);
      expect(
        () => up(db, LedgerFile.live, <LedgerMigrationStep>[
          _step(
            2,
            "UPDATE cash_flow SET note = char(44288) WHERE flow_id = 'n';",
          ),
        ]),
        _refuses('이주 결과가 기대와 다르다(cash_flow'),
      );
      expectUntouched(db, before);
    });

    test('모집단 칸을 없애는 걸음 = 거부(읽을 수 없으면 닫힌 쪽)', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      expect(
        () => up(db, LedgerFile.live, <LedgerMigrationStep>[
          _step(2, 'ALTER TABLE executions RENAME COLUMN price TO price2;'),
        ]),
        _refusesAs<SqliteException>(LedgerOpenKind.migrationFailed),
      );
      expectUntouched(db, before);
    });

    test('파일에서만 다르게 나온 결과 = 거부(기대 본문과 다르다)', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      // 빈 DB 의 본문과 행이 있는 파일의 결과가 갈리는 걸음은 DDL 만으로 못 만든다 — 기대 본문을 바꿔 같은 자리를 본다.
      expect(
        () => runLedgerMigration(
          db,
          LedgerFile.live,
          path: const <LedgerMigrationStep>[_two],
          sqlOf: (LedgerMigrationStep s) => s.liveSql,
          bodyOf: (int _) => bodyV1,
          clock: _at,
        ),
        _refuses('이주 결과가 기대와 다르다(남음 index ix_fake_note'),
      );
      expectUntouched(db, before);
    });

    test('커밋 앞 integrity_check 가 ok 가 아니면 되돌린다', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      int calls = 0;
      expect(
        () => runLedgerMigration(
          db,
          LedgerFile.live,
          path: <LedgerMigrationStep>[_step(2, 'SELECT 1;')],
          sqlOf: (LedgerMigrationStep s) => s.liveSql,
          bodyOf: (int _) => bodyV1,
          clock: _at,
          sqliteIntegrity: (Database d) =>
              ++calls == 2 ? <String>['ok', 'bad'] : <String>['ok'],
        ),
        _refuses('이주 결과가 기대와 다르다(integrity_check'),
      );
      expect(calls, 2);
      expectUntouched(db, before);
    });
  });

  group('🔴 백업 없이는 시작하지 않는다', () {
    File runWith(
      Database db, {
      List<String> Function(Database)? pragma,
      LedgerBody Function(int)? body,
      List<LedgerMigrationStep>? steps,
      List<int>? ticks,
    }) => runLedgerMigration(
      db,
      LedgerFile.live,
      path: steps ?? <LedgerMigrationStep>[_step(2, 'SELECT 1;')],
      sqlOf: (LedgerMigrationStep s) => s.liveSql,
      bodyOf: body ?? (int _) => bodyV1,
      clock: () {
        ticks?.add(1);
        return _at();
      },
      sqliteIntegrity: pragma ?? sqliteIntegrityLines,
    );

    test('돌려주는 파일 = 그 백업', () {
      final Database db = v1(LedgerFile.live);
      final File out = runWith(db);
      expect(out.existsSync(), isTrue);
      expect(out.path, endsWith(backups().single));
    });

    test('사본 integrity_check 실패 = 걸음 0 · 백업 파일 0', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      final List<int> ticks = <int>[];
      expect(
        () =>
            runWith(db, pragma: (Database _) => <String>['bad'], ticks: ticks),
        _refuses('이주 앞 백업이 원장과 다르다(integrity_check'),
      );
      expect(ticks, isEmpty);
      expectUntouched(db, before);
      expect(backups(), isEmpty);
    });

    test('사본 본문이 다름 = 걸음 0', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      expect(
        () =>
            runWith(db, body: (int _) => const LedgerBody(<String, String>{})),
        _refuses('이주 앞 백업이 원장과 다르다(남음'),
      );
      expectUntouched(db, before);
      expect(backups(), isEmpty);
    });

    test('사본 판이 출발 판이 아님 = 걸음 0', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      expect(
        () => runWith(db, steps: <LedgerMigrationStep>[_step(3, 'SELECT 1;')]),
        _refuses('이주 앞 백업이 원장과 다르다(schema_version'),
      );
      expectUntouched(db, before);
      expect(backups(), isEmpty);
    });

    test('읽은 뒤 사본을 뜨기 전에 다른 연결이 씀 = 사본 행이 다름 → 걸음 0', () {
      final Database db = v1(LedgerFile.live);
      final Database other = reopen(LedgerFile.live);
      bool wrote = false;
      expect(
        () => runWith(
          db,
          body: (int _) {
            if (!wrote) {
              wrote = true;
              other.execute(
                "INSERT INTO cash_flow (flow_id, trade_date, amount, kind, recorded_at) VALUES ('o', '2026-11-01', 1, 'DEPOSIT', '2026-11-01T00:00:00Z')",
              );
            }
            return bodyV1;
          },
        ),
        _refuses('이주 앞 백업이 원장과 다르다(cash_flow'),
      );
      expect(versions(db), hasLength(1));
      expect(backups(), isEmpty);
    });

    test('🔴 백업한 뒤 다른 연결이 씀 = 물러남 — 그 기록이 백업에도 이주에도 없는 일이 없다', () {
      final Database db = v1(LedgerFile.live);
      final Database other = reopen(LedgerFile.live);
      final List<int> ticks = <int>[];
      expect(
        () => runWith(
          db,
          ticks: ticks,
          pragma: (Database _) {
            // 모집단 밖 표 — 행 대조가 아니라 «다른 연결의 커밋»으로 알아본다.
            other.execute("UPDATE migration_step SET detail_json = '{}'");
            return <String>['ok'];
          },
        ),
        _refuses('백업한 뒤 다른 연결이 원장에 썼다'),
      );
      expect(ticks, isEmpty);
      expect(versions(db), hasLength(1));
      expect(fk(db), 1);
      expect(db.autocommit, isTrue);
      expect(
        db
            .select('SELECT detail_json FROM migration_step')
            .single['detail_json'],
        '{}',
      );
    });

    test('파일이 없는 원장(메모리) · 트랜잭션 안 = 거부', () {
      final Database mem = sqlite3.openInMemory();
      addTearDown(mem.close);
      ledgerSchemaV1Scripts(LedgerFile.live).forEach(mem.execute);
      expect(() => runWith(mem), _refuses('백업할 자리 없음'));
      final Database db = v1(LedgerFile.live);
      db.execute('BEGIN');
      expect(() => runWith(db), _refuses('트랜잭션 밖'));
      db.execute('ROLLBACK');
      expect(backups(), isEmpty);
    });
  });

  group('올리지 않는 파일', () {
    test('빈틈 있는 걸음 · 겹친 걸음 = 거부 · 백업 0', () {
      final Database db = v1(LedgerFile.live);
      final Map<String, List<List<Object?>>> before = dump(db);
      for (final List<LedgerMigrationStep> steps in <List<LedgerMigrationStep>>[
        const <LedgerMigrationStep>[_three],
        const <LedgerMigrationStep>[_two, _two, _three],
        const <LedgerMigrationStep>[],
      ]) {
        expect(
          () => up(db, LedgerFile.live, steps, target: 3),
          _refuses(
            'schema_version 1 → 3 마이그레이션이 없다',
            kind: LedgerOpenKind.migrationMissing,
          ),
        );
      }
      expectUntouched(db, before);
      expect(backups(), isEmpty);
    });

    test('판 0 = 거부(걸음이 있어도 — v1 이 첫 판이다)', () {
      final Database db = v1(LedgerFile.live);
      db.execute('UPDATE schema_version SET version = 0');
      expect(
        () => up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]),
        _refuses(
          'schema_version 0 → 2 마이그레이션이 없다',
          kind: LedgerOpenKind.migrationMissing,
        ),
      );
      expect(backups(), isEmpty);
    });

    test('판 1 앱의 낮은 판 · 더 새 판 = 예전과 같은 거부', () {
      final Database db = v1(LedgerFile.live);
      db.execute('UPDATE schema_version SET version = 0');
      expect(
        () => ensureLedgerSchema(db, LedgerFile.live),
        _refuses(
          'schema_version 0 → 1 마이그레이션이 없다(v1 이 첫 판이다)',
          kind: LedgerOpenKind.migrationMissing,
        ),
      );
      db.execute('UPDATE schema_version SET version = 1');
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]);
      expect(
        () => ensureLedgerSchema(db, LedgerFile.live),
        _refuses(
          '더 새 판이다(schema_version 2 > 1)',
          kind: LedgerOpenKind.newerThanApp,
        ),
      );
    });

    test('🔴 v1 본문이 다른 파일은 올리지 않는다(모르는 꼴 위에 걸음을 밟지 않는다)', () {
      final Database db = v1(LedgerFile.live);
      db.execute('DROP INDEX ix_migration_step_at');
      expect(
        () => up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]),
        _refuses(
          '표 본문이 이 앱의 판 1 과 다르다(1곳: 없음 index ix_migration_step_at)',
          kind: LedgerOpenKind.bodyMismatch,
        ),
      );
      expect(versions(db), hasLength(1));
      expect(backups(), isEmpty);
    });

    test('판 2 파일은 판 2 본문과 대조한다(걸음 뒤 본문이 어긋나면 거부)', () {
      final Database db = v1(LedgerFile.live);
      up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]);
      db.execute('DROP TABLE fake_note');
      expect(
        () => up(db, LedgerFile.live, const <LedgerMigrationStep>[_two]),
        _refuses(
          '표 본문이 이 앱의 판 2 과 다르다(2곳: 없음 index ix_fake_note · 없음 table fake_note)',
          kind: LedgerOpenKind.bodyMismatch,
        ),
      );
    });

    for (final String bad in <String>[
      'END;',
      'CREATE TABLE ok1 (x INT); end transaction;',
      'CREATE TABLE ok2 (x INT); /* 주석 */ End;',
      'PRAGMA application_id = 1;',
      'COMMIT;BEGIN;',
      'ROLLBACK;',
    ]) {
      test('제어문 걸음 «$bad» = 거부 · 백업 0 · 파일 그대로', () {
        final Database db = v1(LedgerFile.live);
        final Map<String, List<List<Object?>>> before = dump(db);
        expect(
          () => up(db, LedgerFile.live, <LedgerMigrationStep>[_step(2, bad)]),
          _refusesAs<FormatException>(LedgerOpenKind.migrationFailed),
        );
        expectUntouched(db, before);
        expect(backups(), isEmpty);
      });
    }

    test('END — 문장 첫 낱말만 본다(CASE … END · 글자 값 · 주석은 아니다)', () {
      const String fine =
          "CREATE TABLE t (c TEXT CHECK (CASE WHEN c = 'END' THEN 1 ELSE 0 END)); -- END;\nUPDATE t SET c = '; END';";
      expect(ledgerStepDdl(fine, 2), fine);
      expect(
        () => ledgerStepDdl('$fine END;', 2),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.message,
            'message',
            '이주 걸음(→ 2)에 트랜잭션을 끝내는 문장이 있다',
          ),
        ),
      );
    });

    test('새 설치도 같은 거르기 — 제어문 걸음 = 표 0', () {
      final Database db = reopen(LedgerFile.live);
      expect(
        () => up(db, LedgerFile.live, <LedgerMigrationStep>[_step(2, 'END;')]),
        _refusesAs<FormatException>(LedgerOpenKind.openFailed),
      );
      expect(dump(db), isEmpty);
      expect(db.autocommit, isTrue);
    });
  });
}
