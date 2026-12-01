// R289 — 원장 표 본문 관문(01 §8 미결 261 «판 번호는 같은데 표가 다른 파일» · 설계 13 §8 R289).
//
// 🔵 잡는 것: ① v1.42 앞에 만든 파일(261 실제 사례)을 여는 길에서 알아보고 거부 · 파일은 그대로 ② 표 · 칸 · CHECK · 색인 · 트리거 ·
//    뷰의 없음 · 남음 · 다름 ③ 뜻이 같은 것(주석 · 공백 · 대소문자 · 따옴표 · 통계표)은 연다 ④ 낱말 나누기 ⑤ 🔴 v1 본문 지문(동결).

import 'dart:io';

import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/local/ledger_schema_body.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

DateTime _clock() => DateTime.utc(2026, 10, 21, 9);

const String _cashCheckColumn =
    "    cash_check      TEXT    NOT NULL CHECK (cash_check IN ('COMPARED','NO_TOLERANCE','LEDGER_UNKNOWN')";

/// v1.42 앞의 `self_report_balance` — 두 칸이 없다(01 §51 K373 앞 판).
List<String> _beforeV142(LedgerFile file) {
  final List<String> scripts = ledgerSchemaV1Scripts(file);
  final int at = scripts.indexWhere((String s) => s.contains(_cashCheckColumn));
  final String s = scripts[at];
  final int from = s.lastIndexOf(
    'reported_at     TEXT    NOT NULL,',
    s.indexOf(_cashCheckColumn),
  );
  final int to = s.indexOf(
    '\n);',
    s.indexOf('cash_tolerance_krw REAL CHECK', from),
  );
  scripts[at] =
      '${s.substring(0, from)}reported_at     TEXT    NOT NULL${s.substring(to)}';
  return scripts;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('aaq_body_'));
  tearDown(() => dir.deleteSync(recursive: true));

  String path(LedgerFile f) => '${dir.path}/${f.fileName}';

  /// [scripts] 로 만든 파일(판 1 · 제 식별)에 [then] 을 돌리고 닫는다.
  void make(
    LedgerFile f,
    List<String> scripts, [
    List<String> then = const <String>[],
  ]) {
    final Database db = openLedgerDatabase(path(f));
    ensureLedgerSchema(db, f, clock: _clock, scripts: scripts);
    then.forEach(db.execute);
    db.close();
  }

  Database open(LedgerFile f) {
    final Database db = openLocalLedger(
      dir.path,
      identical(f, LedgerFile.sim) ? RunMode.simInternal : RunMode.live,
      clock: _clock,
    );
    addTearDown(db.close);
    return db;
  }

  void expectRefused(LedgerFile f, String detail) => expect(
    () => openLocalLedger(
      dir.path,
      identical(f, LedgerFile.sim) ? RunMode.simInternal : RunMode.live,
      clock: _clock,
    ).close(),
    throwsA(
      isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        '원장 파일의 표 본문이 이 앱의 판 1 과 다르다($detail) — 열지 않는다: ${f.fileName}',
      ),
    ),
  );

  group('미결 261 — v1.42 앞에 만든 파일', () {
    for (final LedgerFile f in LedgerFile.values) {
      test('${f.fileName} — 판 번호는 같다 · 열지 않는다 · 파일은 그대로(행 · 판 · 새 파일 0)', () {
        make(f, _beforeV142(f), <String>[
          'INSERT INTO self_report_balance (report_id, as_of_trade_date, account_alias, session_started_at, '
              'cash_krw, declared_complete, device_id, command_id, reported_at) '
              "VALUES ('r1', '2026-10-20', '일반', 't', 1, 1, 'd', 'c', '2026-10-20T00:00:00Z')",
        ]);
        expectRefused(f, '1곳: 다름 table self_report_balance');
        final Database raw = openLedgerDatabase(path(f));
        expect(raw.select('SELECT * FROM self_report_balance'), hasLength(1));
        expect(
          raw.select('SELECT version FROM schema_version').single['version'],
          schemaVersion,
          reason: '번호로는 못 알아본다 — 그래서 본문을 본다',
        );
        raw.close();
        expect(
          <String>[
            for (final FileSystemEntity e in dir.listSync())
              e.uri.pathSegments.last,
          ],
          <String>[f.fileName],
          reason: '거부한 연결은 닫혔고 백업 · 찌꺼기가 없다',
        );
      });
    }
  });

  group('미결 189 — `@sim fill-origin` 태그(R300) 앞에 만든 파일', () {
    // 앞 판 = 두 파일이 같은 4값 CHECK.
    List<String> before(LedgerFile f) => <String>[
      for (final String s in ledgerSchemaV1Scripts(f))
        s.replaceFirst(
          "fill_origin IN ('BROKER','MANUAL','BROKER_RECOVERED')",
          "fill_origin IN ('BROKER','MANUAL','SIMULATED','BROKER_RECOVERED')",
        ),
    ];

    test('ledger.sqlite = 열지 않는다(표 본문이 다르다)', () {
      make(LedgerFile.live, before(LedgerFile.live));
      expectRefused(LedgerFile.live, '1곳: 다름 table executions');
    });

    test('ledger_sim.sqlite = 그대로 연다(모의 판은 4값 그대로 = 본문이 안 바뀌었다)', () {
      make(LedgerFile.sim, before(LedgerFile.sim));
      expect(
        LedgerBody.read(open(LedgerFile.sim)).objects['table executions'],
        contains("'SIMULATED'"),
      );
    });
  });

  group('미결 255 — 수기 체결 칸 열(R316 · 계약 v1.47) 앞에 만든 파일', () {
    // 앞 판 = `executions` 에 열 칸이 없다.
    List<String> before(LedgerFile f) => <String>[
      for (final String s in ledgerSchemaV1Scripts(f))
        s.replaceAll(
          RegExp(
            r'ALTER TABLE executions ADD COLUMN '
            r'(?:account_alias|trade_date|market|symbol|side|strategy_id|decision_id|prefilled_fields|estimated_costs|note) '
            r'TEXT[^;]*;',
          ),
          '',
        ),
    ];

    for (final LedgerFile f in LedgerFile.values) {
      test('${f.fileName} — 실계좌 · 모의 둘 다 열지 않는다(표 본문이 다르다 · 데이터를 지우고 다시)', () {
        make(f, before(f));
        expectRefused(f, '1곳: 다름 table executions');
      });
    }
  });

  group('다르면 열지 않는다', () {
    final List<(String, List<String>, String)> cases =
        <(String, List<String>, String)>[
          (
            '표 없음',
            <String>['DROP TABLE blind_review_score'],
            '1곳: 없음 table blind_review_score',
          ),
          (
            '색인 없음',
            <String>['DROP INDEX ix_job_run_check'],
            '1곳: 없음 index ix_job_run_check',
          ),
          (
            '표 남음',
            <String>['CREATE TABLE stray (x INTEGER)'],
            '1곳: 남음 table stray',
          ),
          (
            '트리거 남음',
            <String>[
              "CREATE TRIGGER t BEFORE INSERT ON cash_flow BEGIN SELECT RAISE(ABORT, 'x'); END",
            ],
            '1곳: 남음 trigger t',
          ),
          ('뷰 남음', <String>['CREATE VIEW v AS SELECT 1'], '1곳: 남음 view v'),
          (
            '칸 남음',
            <String>['ALTER TABLE cash_flow ADD COLUMN extra TEXT'],
            '1곳: 다름 table cash_flow',
          ),
          (
            '색인이 다른 칸을 본다',
            <String>[
              'DROP INDEX ix_migration_step_at',
              'CREATE INDEX ix_migration_step_at ON migration_step(at, run_id)',
            ],
            '1곳: 다름 index ix_migration_step_at',
          ),
          (
            '색인이 다른 표에 붙었다',
            <String>[
              'DROP INDEX ix_migration_step_at',
              'CREATE INDEX ix_migration_step_at ON migration_run(run_id)',
            ],
            '1곳: 다름 index ix_migration_step_at',
          ),
          (
            '여러 곳 — 앞 다섯 자리만 적는다',
            <String>[
              for (int i = 1; i <= 6; i++) 'CREATE TABLE stray$i (x INTEGER)',
            ],
            '6곳: 남음 table stray1 · 남음 table stray2 · 남음 table stray3 · 남음 table stray4 · 남음 table stray5',
          ),
        ];
    for (final (String what, List<String> then, String detail) in cases) {
      test(what, () {
        make(LedgerFile.live, ledgerSchemaV1Scripts(LedgerFile.live), then);
        expectRefused(LedgerFile.live, detail);
      });
    }

    test('CHECK 글자 값 하나 — 대소문자도 다른 값이다', () {
      make(LedgerFile.live, <String>[
        for (final String s in ledgerSchemaV1Scripts(LedgerFile.live))
          s.replaceFirst(
            _cashCheckColumn,
            _cashCheckColumn.replaceFirst("'COMPARED'", "'Compared'"),
          ),
      ]);
      expectRefused(LedgerFile.live, '1곳: 다름 table self_report_balance');
    });

    test('LIVE 판 본문의 sim 파일 — `@sim` 줄까지 대조한다', () {
      final List<String> liveScripts = ledgerSchemaV1Scripts(LedgerFile.live);
      make(LedgerFile.sim, liveScripts);
      final List<String> different = LedgerBody.ofScripts(liveScripts)
          .differencesFrom(
            LedgerBody.ofScripts(ledgerSchemaV1Scripts(LedgerFile.sim)),
          );
      expect(different, hasLength(greaterThan(5)));
      expectRefused(
        LedgerFile.sim,
        '${different.length}곳: ${different.take(5).join(' · ')}',
      );
    });
  });

  group('뜻이 같으면 연다', () {
    test('주석 · 공백이 다른 DDL', () {
      make(LedgerFile.live, <String>[
        for (final String s in ledgerSchemaV1Scripts(LedgerFile.live))
          s
              .replaceAll(RegExp('--[^\n]*'), '-- 다른 주석')
              .replaceAll('    ', '\t ')
              .replaceAll(' NOT NULL', '  /* c */ NOT NULL'),
      ]);
      open(LedgerFile.live);
    });

    test('키워드 · 이름의 대소문자', () {
      make(LedgerFile.live, <String>[
        for (final String s in ledgerSchemaV1Scripts(LedgerFile.live))
          s.replaceAll(' TEXT ', ' text ').replaceAll('flow_id', 'Flow_ID'),
      ]);
      open(LedgerFile.live);
    });

    test('SQLite 가 스스로 만드는 표(통계) — 이름이 sqlite_ 로 시작', () {
      make(
        LedgerFile.live,
        ledgerSchemaV1Scripts(LedgerFile.live),
        const <String>['ANALYZE'],
      );
      final Database db = open(LedgerFile.live);
      expect(
        db.select("SELECT 1 FROM sqlite_master WHERE name = 'sqlite_stat1'"),
        hasLength(1),
      );
    });

    test('이름이 sqlite 로 시작해도 밑줄이 아니면 우리 표다', () {
      make(
        LedgerFile.live,
        ledgerSchemaV1Scripts(LedgerFile.live),
        const <String>['CREATE TABLE sqlitex (x INTEGER)'],
      );
      expectRefused(LedgerFile.live, '1곳: 남음 table sqlitex');
    });

    test('두 번 · 세 번 열어도 같다(두 파일)', () {
      for (int i = 0; i < 3; i++) {
        for (final LedgerFile f in LedgerFile.values) {
          open(f).close();
        }
      }
    });
  });

  group('본문', () {
    test('차이 — 없음 · 남음 · 다름 · 이름순 · 같으면 빈 목록', () {
      final LedgerBody a = LedgerBody.ofScripts(<String>[
        'CREATE TABLE a (x INT)',
        'CREATE TABLE b (x INT)',
        'CREATE INDEX i ON a(x)',
      ]);
      final LedgerBody b = LedgerBody.ofScripts(<String>[
        'CREATE TABLE b (x TEXT)',
        'CREATE TABLE c (x INT)',
      ]);
      expect(b.differencesFrom(a), <String>[
        '남음 table c',
        '다름 table b',
        '없음 index i',
        '없음 table a',
      ]);
      expect(a.differencesFrom(a), isEmpty);
    });

    test('지문 — 뜻이 같으면 같고 다르면 다르다', () {
      String f(String sql) => LedgerBody.ofScripts(<String>[sql]).fingerprint;
      expect(f('CREATE TABLE a (x INT)'), matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(
        f('CREATE TABLE a (x INT)'),
        f('create table IF NOT EXISTS "a" (\n  X int -- c\n)'),
      );
      expect(f('CREATE TABLE a (x INT)'), isNot(f('CREATE TABLE a (y INT)')));
      expect(
        f("CREATE TABLE a (x INT DEFAULT 'v')"),
        isNot(f("CREATE TABLE a (x INT DEFAULT 'V')")),
      );
    });

    test('낱말 — 주석 · 공백은 버리고 글자 값은 그대로 · 이름 따옴표를 벗긴다', () {
      expect(
        ddlTokens("a\t'b''--c' -- d\n/* e\n */ , \"f\" `g` [h] 1.5 'X'"),
        <String>['A', "'b''--c'", ',', 'F', 'G', 'H', '1.5', "'X'"],
      );
      expect(ddlTokens('"a b" x'), <String>[
        '"a b"',
        'X',
      ], reason: '이름 꼴이 아니면 남긴다');
      expect(ddlTokens('한글칸 TEXT'), <String>['한글칸', 'TEXT']);
      expect(ddlTokens('a /* 안 닫힘'), <String>['A']);
      expect(ddlTokens('a--끝'), <String>['A']);
      expect(ddlTokens('x>=0'), <String>['X', '>', '=', '0']);
    });
  });

  group('🔴 v1 동결(R20 Q0)', () {
    // v1 스크립트(02 기본 + 배치 A·B·C·F·G)가 만드는 본문의 지문. 주석 · 공백만 바뀌면 그대로다.
    // 🔴 이 값이 바뀌었다 = 로컬 표가 바뀌었다:
    //    · 첫 실기기 설치 **전** — v1 을 번호 그대로 고칠 수 있다(그때 이 두 값을 새 값으로 · 앞서 만든 시험 폰 원장은 다시 만든다).
    //    · 첫 실기기 설치 **뒤** — 🔴 이 값을 고치지 않는다. v1 스크립트를 되돌리고 `kLedgerMigrationSteps` 에 v2 걸음을 더한다.
    const Map<String, String> frozen = <String, String>{
      'ledger.sqlite':
          '60f0837ca94d05cdb5438e9a956d192b345dc40e7e1f5c5d6bf85169ee216229',
      'ledger_sim.sqlite':
          '0b59a9037c93bb49493dd2041f3feb77afa544f4ac3987b94f7ed10eb10e1aea',
    };
    for (final LedgerFile f in LedgerFile.values) {
      test('${f.fileName} 지문', () {
        expect(
          LedgerBody.ofScripts(ledgerSchemaV1Scripts(f)).fingerprint,
          frozen[f.fileName],
        );
      });

      test('${f.fileName} — 파일에 만든 본문 = 메모리에 만든 본문', () {
        final Database db = open(f);
        expect(LedgerBody.read(db).fingerprint, frozen[f.fileName]);
      });
    }
  });
}
