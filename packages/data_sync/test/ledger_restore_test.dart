// E16t3a — X1-4 새 폰 복원 적용(설계 13 §8 R145 Y2~Y7).
//
// 🔵 잡는 것: ① 검증된 스냅숏 = live 자리에 같은 바이트 · `.partial` 0 · 사본 0 · 열면 원장 그대로 · 복구 저널 시작 가능
//    ② live 본 파일 · `-wal` · `-shm` · `-journal` 하나라도 있으면 `X1_LIVE_EXISTS`(덮어쓰기 0)
//    ③ 검증 거부(아카이브 없음 · 바이트 바뀜) · 스냅숏 파일 없음 = 그 코드 · 원장 0.
//    ④ 🆕 R352(01 §8 미결 395 ⓐ) 놓기 앞 한 걸음 — `.partial` 안에 쓴 뒤 이름 바꾸기 하나(그때 live 0 · 놓인 원장 = 쓴 행 · 해시 모집단 ·
//       체인 그대로) · 거부 · 던짐 · 곁 파일 남김 · 그 사이 live 생김 = 놓기 0 · 찌꺼기 0 · 🔴 앞서 꺼진 시도의 `.partial` + 커밋된
//       `-wal` = 지우고 쓴다(그 행이 실리지 않는다).
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/ledger_golden.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

final DateTime _t0 = DateTime.utc(2026, 11, 4, 21, 30);

List<String> _ls(Directory d) => <String>[
  for (final FileSystemEntity e in d.listSync()) e.uri.pathSegments.last,
]..sort();

void main() {
  late Directory dir;
  late Directory oldDir;
  late Directory newDir;
  late Directory scratch;
  late Database old;
  late LedgerArchiveWriter writer;
  late LedgerSnapshot snap;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_rst_');
    oldDir = Directory('${dir.path}/old')..createSync();
    newDir = Directory('${dir.path}/new')..createSync();
    scratch = Directory('${dir.path}/scratch')..createSync();
    final Directory backups = Directory('${dir.path}/backups')..createSync();
    final Directory root = Directory('${dir.path}/repo')..createSync();
    final _Clock clock = _Clock(_t0);
    old = openLocalLedger(oldDir.path, RunMode.live, clock: () => _t0);
    loadLedgerGolden(old);
    LedgerHashStamper(old, clock: clock).stampThrough('2026-11-04');
    writer = LedgerArchiveWriter(
      old,
      root: root.path,
      mode: RunMode.live,
      clock: clock,
      writerDeviceId: 'dev-old',
      operatorEpoch: 0,
    );
    writer.archiveStamped();
    snap = SqliteLedgerSnapshotter(old, deviceId: 'dev-old', operatorEpoch: 0)
        .take(
          backups,
          'mig-1',
          archive: writer.readCheckpoint(),
          scratch: scratch,
        )
        .snapshot!;
  });
  tearDown(() {
    old.close();
    dir.deleteSync(recursive: true);
  });

  LedgerRestoreResult restore({
    ArchiveCheckpoint? archive,
    bool noArchive = false,
  }) => restoreLiveLedger(
    snap,
    ledgerDir: newDir.path,
    archive: noArchive ? null : (archive ?? writer.readCheckpoint()),
    scratch: scratch,
  );

  final String live = LedgerFile.live.fileName;

  test('🔴 검증된 스냅숏 = live 자리에 같은 바이트 · 찌꺼기 0 · 열면 원장 그대로 · 복구 저널 시작', () {
    final LedgerRestoreResult r = restore();
    expect(r.rejectCode, isNull);
    expect(r.verdict!.ok, isTrue);
    expect(r.livePath, '${newDir.path}/$live');
    expect(_ls(newDir), <String>[live]);
    expect(_ls(scratch), isEmpty);
    expect(File(r.livePath!).readAsBytesSync(), snap.file.readAsBytesSync());
    final Database db = openLocalLedger(
      newDir.path,
      RunMode.live,
      clock: () => _t0,
    );
    addTearDown(db.close);
    for (final String t in <String>['ledger_daily_hash', 'decision_log']) {
      expect(
        db.select('SELECT COUNT(*) AS n FROM $t').single['n'],
        old.select('SELECT COUNT(*) AS n FROM $t').single['n'],
        reason: t,
      );
    }
    expect(
      SqliteRecoveryJournal(db, deviceId: 'dev-new', trusted: _Trusted(_t0))
          .start(
            kind: MigrationKind.plan,
            operatingMode: OperatingMode.autoTrade,
            decisionId: 'd-03',
            operatorEpoch: 1,
            manifest: snap.manifest,
          )
          .rejectCode,
      isNull,
    );
  });

  test(
    '🔴 live 본 파일 · -wal · -shm · -journal 하나라도 = X1_LIVE_EXISTS · 덮어쓰기 0',
    () {
      for (final String s in <String>['', '-wal', '-shm', '-journal']) {
        final File f = File('${newDir.path}/$live$s')..writeAsStringSync('옛 것');
        final LedgerRestoreResult r = restore();
        expect(r.rejectCode, 'X1_LIVE_EXISTS', reason: s);
        expect(r.verdict, isNull);
        expect(r.livePath, isNull);
        expect(f.readAsStringSync(), '옛 것');
        expect(_ls(newDir), <String>['$live$s']);
        f.deleteSync();
      }
    },
  );

  test('검증 거부(아카이브 없음 = RESTORE_ROLLBACK) = 원장 0 · .partial 0', () {
    final LedgerRestoreResult r = restore(noArchive: true);
    expect(r.rejectCode, 'RESTORE_ROLLBACK');
    expect(r.verdict!.archiveRelation, DerivedRelation.empty);
    expect(r.livePath, isNull);
    expect(_ls(newDir), isEmpty);
  });

  group('④ 🆕 R352 놓기 앞 한 걸음(395 ⓐ)', () {
    String partialOf() => '${newDir.path}/$live.partial';

    /// [path] 원장을 열어 복구 저널을 시작한다(결정 [decision]) — 열어 둔 채 [whileOpen] 을 부른 뒤 닫는다.
    String? startIn(
      String path, {
      String decision = 'd-03',
      void Function()? whileOpen,
    }) {
      final Database db = openLedgerDatabase(path);
      try {
        final ({String? runId, String? rejectCode}) r =
            SqliteRecoveryJournal(
              db,
              deviceId: 'dev-new',
              trusted: _Trusted(_t0),
            ).start(
              kind: MigrationKind.plan,
              operatingMode: OperatingMode.autoTrade,
              decisionId: decision,
              operatorEpoch: 1,
              manifest: snap.manifest,
            );
        whileOpen?.call();
        return r.rejectCode;
      } finally {
        db.close();
      }
    }

    LedgerRestoreResult restoreWith(String? Function(String path) before) =>
        restoreLiveLedger(
          snap,
          ledgerDir: newDir.path,
          archive: writer.readCheckpoint(),
          scratch: scratch,
          beforePlace: before,
        );

    test('🔵 저널 · 리스 · 창 표 = 해시 모집단 밖(놓기 앞에 써도 체인 = 매니페스트 체인)', () {
      final Set<String> population = <String>{
        for (final LedgerHashTable t in kLedgerHashPopulationV1) t.table,
      };
      expect(population, hasLength(16));
      for (final String t in <String>[
        'migration_run',
        'migration_step',
        'sync_state',
        'maintenance_window',
      ]) {
        expect(population, isNot(contains(t)), reason: t);
      }
    });

    test('🔴 .partial 안에 쓴 뒤 놓는다 — 그때 live 0 · 놓인 원장 = 쓴 행 · 모집단 · 스탬프 그대로 · 찌꺼기 0', () {
      final List<String> seen = <String>[];
      final LedgerRestoreResult r = restoreWith((String path) {
        seen.add(path);
        expect(File('${newDir.path}/$live').existsSync(), isFalse);
        expect(File(path).readAsBytesSync(), snap.file.readAsBytesSync());
        return startIn(path);
      });
      expect(r.rejectCode, isNull);
      expect(r.verdict!.ok, isTrue);
      expect(seen, <String>[partialOf()]);
      expect(_ls(newDir), <String>[live]);
      expect(_ls(scratch), isEmpty);
      final Database db = openLocalLedger(
        newDir.path,
        RunMode.live,
        clock: () => _t0,
      );
      addTearDown(db.close);
      expect(latestRecoveryOf(db, 'dev-new')!.decisionId, 'd-03');
      for (final LedgerHashTable t in kLedgerHashPopulationV1) {
        expect(
          db.select('SELECT COUNT(*) AS n FROM ${t.table}').single['n'],
          old.select('SELECT COUNT(*) AS n FROM ${t.table}').single['n'],
          reason: t.table,
        );
      }
      String stamps(Database d) => <String>[
        for (final Row x in d.select(
          'SELECT * FROM ledger_daily_hash ORDER BY 1',
        ))
          x.values.join('|'),
      ].join('\n');
      expect(stamps(db), stamps(old));
      expect(stamps(db), isNotEmpty);
    });

    test('🔴 거부 = 그 코드 · 검증 판정 통과 그대로 · live 0 · .partial 0', () {
      final LedgerRestoreResult r = restoreWith((String path) {
        expect(startIn(path), isNull);
        return 'X1_SOME_REJECT';
      });
      expect(r.rejectCode, 'X1_SOME_REJECT');
      expect(r.verdict!.ok, isTrue);
      expect(r.livePath, isNull);
      expect(_ls(newDir), isEmpty);
    });

    test('🔴 던짐 = 그대로 · live 0 · .partial · 곁 파일 0', () {
      expect(
        () => restoreWith((String path) {
          startIn(path);
          throw const FileSystemException('꺼짐(주입)');
        }),
        throwsA(isA<FileSystemException>()),
      );
      expect(_ls(newDir), isEmpty);
    });

    test('🔴 돌아온 뒤 .partial 곁 파일이 남음 = StateError · 놓기 0 · 찌꺼기 0', () {
      for (final String s in <String>['-wal', '-shm', '-journal']) {
        expect(
          () => restoreWith((String path) {
            File('$path$s').writeAsStringSync('남은 것');
            return null;
          }),
          throwsA(isA<StateError>()),
          reason: s,
        );
        expect(_ls(newDir), isEmpty, reason: s);
      }
    });

    test(
      '🔴 그 사이 live 가 생김(본 파일 · 곁 파일) = X1_LIVE_EXISTS · 덮어쓰기 0 · .partial 0',
      () {
        for (final String s in <String>['', '-wal', '-shm', '-journal']) {
          final File f = File('${newDir.path}/$live$s');
          final LedgerRestoreResult r = restoreWith((String path) {
            f.writeAsStringSync('그 사이 생긴 것');
            return null;
          });
          expect(r.rejectCode, 'X1_LIVE_EXISTS', reason: s);
          expect(r.livePath, isNull);
          expect(f.readAsStringSync(), '그 사이 생긴 것');
          expect(_ls(newDir), <String>['$live$s'], reason: s);
          f.deleteSync();
        }
      },
    );

    group('🔴 앞서 꺼진 시도의 찌꺼기', () {
      // 꺼진 꼴 = 커밋은 -wal 에만(본체 그대로) — 열어 둔 채 두 파일을 베낀다(프로세스가 죽은 꼴).
      late Uint8List body;
      late Uint8List wal;
      setUp(() {
        File(partialOf()).writeAsBytesSync(snap.file.readAsBytesSync());
        expect(
          startIn(
            partialOf(),
            decision: 'stale',
            whileOpen: () {
              body = File(partialOf()).readAsBytesSync();
              wal = File('${partialOf()}-wal').readAsBytesSync();
            },
          ),
          isNull,
        );
        File(partialOf()).writeAsBytesSync(body);
        File('${partialOf()}-wal').writeAsBytesSync(wal);
        File('${partialOf()}-shm').writeAsBytesSync(Uint8List(32768));
      });

      test('🔵 까닭 — 그 찌꺼기를 그대로 열면 꺼진 시도의 복구가 살아난다', () {
        final Directory c = Directory('${dir.path}/c')..createSync();
        File('${c.path}/x').writeAsBytesSync(body);
        File('${c.path}/x-wal').writeAsBytesSync(wal);
        final Database db = openLedgerDatabase('${c.path}/x');
        addTearDown(db.close);
        expect(latestRecoveryOf(db, 'dev-new')!.decisionId, 'stale');
      });

      test('🔴 지우고 쓴다 — 놓인 원장 = 이번 저널 하나(꺼진 시도 행 0) · 찌꺼기 0', () {
        final LedgerRestoreResult r = restoreWith((String path) {
          expect(File('$path-wal').existsSync(), isFalse);
          expect(File('$path-shm').existsSync(), isFalse);
          return startIn(path);
        });
        expect(r.rejectCode, isNull);
        expect(_ls(newDir), <String>[live]);
        final Database db = openLocalLedger(
          newDir.path,
          RunMode.live,
          clock: () => _t0,
        );
        addTearDown(db.close);
        expect(latestRecoveryOf(db, 'dev-new')!.decisionId, 'd-03');
        expect(
          db
              .select(
                "SELECT COUNT(*) AS n FROM migration_run WHERE role = 'NEW_DEVICE'",
              )
              .single['n'],
          1,
        );
      });

      test('놓기 앞 한 걸음 없이도 지운다 — 놓인 바이트 = 스냅숏', () {
        final LedgerRestoreResult r = restore();
        expect(r.rejectCode, isNull);
        expect(_ls(newDir), <String>[live]);
        expect(
          File('${newDir.path}/$live').readAsBytesSync(),
          snap.file.readAsBytesSync(),
        );
      });
    });
  });

  test('스냅숏 바이트 바뀜 = RESTORE_SHA_MISMATCH · 파일 없음 = RESTORE_UNREADABLE', () {
    final Uint8List b = snap.file.readAsBytesSync();
    b[b.length - 1] ^= 0x01;
    snap.file.writeAsBytesSync(b);
    expect(restore().rejectCode, 'RESTORE_SHA_MISMATCH');
    snap.file.deleteSync();
    final LedgerRestoreResult r = restore();
    expect(r.rejectCode, 'RESTORE_UNREADABLE');
    expect(r.verdict!.reason, RestoreReason.unreadable);
    expect(_ls(newDir), isEmpty);
  });
}
