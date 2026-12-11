// R353 — 일일 아카이브 한 번(로컬 하루 한 번 → 원격 → 경보 · 설계 13 §8 R353 Z2 · Z3 · Z5 · Z9 · 01 §8 미결 365).
//
// 🔵 잡는 것: ① 기기 id 없음 · 빈 id · epoch 0 = 아무것도 안 함(스탬프 · 검사 행 · 원격 0) ② 첫 깨어남 = 로컬(스탬프 → 검사 1행 →
//    아카이브) → 원격(날 + 그날 지점) → 바깥 지점 기록 · 같은 날 다시 = 로컬 0(검사 행 그대로) · 원격 최신 · 다음 날 = 다시 로컬
//    ③ 🔴 BACKUP_STALE = 원격 **뒤** 판정(로컬 몫 보고에는 서고 이 보고에는 없다) · 실전 ∧ 올리기 켬 = 바깥 지점 기준(지점이 못 가면
//    아카이브가 올라가도 선다 · 기록이 새로우면 없다) ④ 연결 없음 = 로컬만 · 나이는 첫 스탬프 기준 ⑤ 전송 실패 = 보고 · 다음 깨어남에
//    다시 ⑥ 🔴 로컬 실패 = 원격 0 · 경보는 판정(조용한 실패 0) ⑦ 사람 몫 막힘(LEDGER_INTEGRITY · GITHUB FORK · 봉인) + 체크포인트 뒤 =
//    로컬 0(검사 행이 깨어남마다 불어나지 않는다) · 풀리면 아카이브 ⑧ 무결성 불일치 = 경보 · 다음 깨어남 = 막힘으로 로컬 0
//    ⑨ 원격 FORK = DERIVED_FORK 한 번 ⑩ 하루 상한 1 미만 = ArgumentError.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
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

/// 가짜 비공개 아카이브 저장소(경로 → 바이트 · 한 커밋 = 전부 또는 0).
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> messages = <String>[];
  int reads = 0;
  bool failCommit = false;

  int get commits => messages.length;

  @override
  Future<Uint8List?> read(String path) async {
    reads++;
    return files[path];
  }

  @override
  Future<List<String>> list(String dir) async => <String>[
    for (final String p in files.keys)
      if (p.startsWith('$dir/') && !p.substring(dir.length + 1).contains('/'))
        p.substring(dir.length + 1),
  ];

  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async {
    if (failCommit) throw const SocketException('망 끊김(주입)');
    files.addAll(add);
    messages.add(message);
  }
}

// 한국 11-03 06:30 — 11-02 까지 끝났다(골든 = 11-02 · 11-03 · 11-04).
final DateTime _t1 = DateTime.utc(2026, 11, 2, 21, 30);
const String _dev = 'dev-1';
const int _epoch = 1;

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  late Directory dir;
  late Directory root;
  late Directory staging;
  late Directory scratch;
  late Directory backups;
  late _Clock clock;
  late Database db;
  late _Remote remote;
  late MemorySecretVault vault;
  late int leaseCalls;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_adr_');
    root = Directory('${dir.path}/ledger_archive');
    staging = dir;
    scratch = Directory('${dir.path}/backup_scratch');
    backups = Directory('${dir.path}/backup');
    clock = _Clock(_t1);
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t1);
    loadLedgerGolden(db);
    remote = _Remote();
    vault = MemorySecretVault(<String, String>{
      'kis.live.app_key': 'not-in-the-ledger-0123456789',
    });
    leaseCalls = 0;
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  Future<DailyArchiveRunReport> go({
    String? device = _dev,
    int epoch = _epoch,
    LeaseVerdict lease = LeaseVerdict.valid,
    bool? upload = true,
    bool connected = true,
    List<String> Function(Database db)? sqliteIntegrity,
  }) =>
      DailyArchiveRun(
        db,
        clock: clock,
        root: root.path,
        mode: RunMode.live,
        vault: vault,
        derivedResyncDailyCap: 1,
        remote: connected ? remote : null,
        sqliteIntegrity: sqliteIntegrity,
      ).run(
        deviceId: device,
        epoch: epoch,
        lease: () async {
          leaseCalls++;
          return lease;
        },
        backupUpload: upload,
        staging: staging,
        scratch: scratch,
        backupDir: backups,
      );

  int recon() =>
      db.select('SELECT COUNT(*) AS n FROM reconciliation_log').single['n']
          as int;

  int stamps() =>
      db.select('SELECT COUNT(*) AS n FROM ledger_daily_hash').single['n']
          as int;

  ResultSet github() => db.select(
    "SELECT status, last_ok_at FROM sync_state WHERE target = 'GITHUB'",
  );

  // 11-02 를 [_t1] 에 스탬프해 둔다(첫 스탬프 시각 = _t1 — 나이 기준).
  void stampEarly() =>
      LedgerHashStamper(db, clock: _Clock(_t1)).stampThrough('2026-11-02');

  test(
    '🔴 기기 id 없음 · 빈 id · epoch 0 = 아무것도 안 함(스탬프 · 검사 행 · 원격 · 리스 0)',
    () async {
      for (final DailyArchiveRunReport r in <DailyArchiveRunReport>[
        await go(device: null),
        await go(device: ''),
        await go(epoch: 0),
      ]) {
        expect(r.idle, isTrue);
        expect(r.alerts, isEmpty);
        expect(r.toString(), contains('리스 없음'));
      }
      expect(stamps(), 0);
      expect(recon(), 0);
      expect(remote.reads, 0);
      expect(leaseCalls, 0);
      expect(root.existsSync(), isFalse);
    },
  );

  test(
    '🔴 첫 깨어남 = 로컬 → 원격(날 + 그날 지점) → 바깥 지점 기록 · 같은 날 다시 = 로컬 0 · 다음 날 = 다시',
    () async {
      final DailyArchiveRunReport a = await go();
      expect(a.local!.stamped, <String>['2026-11-02']);
      expect(a.local!.archived, <String>['2026-11-02']);
      expect(recon(), 1);
      expect(a.connected, isTrue);
      expect(a.remote!.pushedDays, <String>['2026-11-02']);
      final String name = backupSnapshotNameOf(_t1);
      expect(a.remote!.remotePoint, name);
      expect(remoteBackupPointOf(backups), name);
      expect(a.backup!.stale, isFalse);
      expect(a.alerts, isEmpty);
      expect(github().single['status'], 'OK');
      expect(
        Directory('${staging.path}/$kArchiveSnapshotSlot').existsSync(),
        isFalse,
      );

      clock.at = _t1.add(const Duration(hours: 3));
      final DailyArchiveRunReport b = await go();
      expect(b.local, isNull);
      expect(b.localSkipped, ArchiveLocalSkip.upToDate);
      expect(recon(), 1, reason: '같은 날 = 검사 행 그대로');
      expect(b.remote!.inSync, isTrue);
      expect(remote.commits, 1);
      expect(b.toString(), contains('오늘 몫 끝'));

      clock.at = _t1.add(const Duration(days: 1));
      final DailyArchiveRunReport c = await go();
      expect(c.local!.stamped, <String>['2026-11-03']);
      expect(recon(), 2);
      expect(c.remote!.pushedDays, <String>['2026-11-03']);
      expect(remoteBackupPointOf(backups), backupSnapshotNameOf(clock.at));
      expect(c.alerts, isEmpty);
    },
  );

  test('🔴 BACKUP_STALE = 원격 뒤 판정 — 로컬 몫 보고에는 서지만(앞) 이 보고에는 없다(올리기 꺼짐 = GITHUB last_ok_at 기준)', () async {
    stampEarly();
    db.execute(
      'INSERT INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
      "VALUES ('GITHUB', ?, 'OK', 1, ?)",
      <Object?>[_t1.toIso8601String(), _t1.toIso8601String()],
    );
    clock.at = _t1.add(const Duration(days: 3));
    final DailyArchiveRunReport r = await go(upload: false);
    expect(r.local!.alerts, contains(AlertCodes.backupStale));
    expect(r.remote!.pushedDays, hasLength(4));
    expect(r.remote!.snapshotReject, BackupRemoteCodes.uploadOff);
    expect(r.alerts, isNot(contains(AlertCodes.backupStale)));
    expect(r.backup!.age, Duration.zero);
    expect(github().single['last_ok_at'], clock.at.toIso8601String());
  });

  test(
    '🔴 실전 ∧ 올리기 켬 = 바깥 지점 기준 — 지점이 못 가면(충돌) 아카이브가 올라가도 선다 · 새 기록이면 없다',
    () async {
      stampEarly();
      clock.at = _t1.add(const Duration(days: 3));
      remote.files[backupRemoteManifestPath(backupSnapshotNameOf(clock.at))] =
          _b('{"other":true}\n');
      final DailyArchiveRunReport r = await go();
      expect(r.remote!.pushedDays, hasLength(4));
      expect(r.remote!.snapshotReject, BackupRemoteCodes.remoteConflict);
      expect(r.remote!.remotePoint, isNull);
      expect(github().single['last_ok_at'], clock.at.toIso8601String());
      expect(r.alerts, contains(AlertCodes.backupStale));
      expect(r.backup!.age, const Duration(days: 3));

      recordRemoteBackupPoint(
        backups,
        backupSnapshotNameOf(clock.at.subtract(const Duration(hours: 1))),
      );
      final DailyArchiveRunReport again = await go();
      expect(again.localSkipped, ArchiveLocalSkip.upToDate);
      expect(again.alerts, isEmpty);
      expect(again.backup!.age, const Duration(hours: 1));
    },
  );

  test('🔴 연결 없음 = 로컬만 · 원격 0 · 나이 = 첫 스탬프 기준(26h 넘으면 BACKUP_STALE)', () async {
    final DailyArchiveRunReport a = await go(connected: false);
    expect(a.connected, isFalse);
    expect(a.remote, isNull);
    expect(a.local!.archived, <String>['2026-11-02']);
    expect(a.alerts, isEmpty);
    expect(a.toString(), contains('연결 없음'));
    clock.at = _t1.add(const Duration(days: 2));
    final DailyArchiveRunReport b = await go(connected: false);
    expect(b.local!.stamped, <String>['2026-11-03', '2026-11-04']);
    expect(b.alerts, <String>{AlertCodes.backupStale});
    expect(remote.reads, 0);
  });

  test(
    '전송 실패 = 보고(원격 그대로 · sync_state 0) · 같은 날 다음 깨어남 = 로컬 0 · 원격 다시',
    () async {
      remote.failCommit = true;
      final DailyArchiveRunReport a = await go();
      expect(a.local, isNotNull);
      expect(a.remoteFailed, isTrue);
      expect(a.remote, isNull);
      expect(a.toString(), contains('전송 실패'));
      expect(github(), isEmpty);
      expect(remoteBackupPointOf(backups), isNull);
      remote.failCommit = false;
      clock.at = _t1.add(const Duration(minutes: 30));
      final DailyArchiveRunReport b = await go();
      expect(b.localSkipped, ArchiveLocalSkip.upToDate);
      expect(b.remote!.pushedDays, <String>['2026-11-02']);
      expect(recon(), 1);
    },
  );

  test(
    '🔴 로컬 실패(스탬프 형식 판 다름) = 원격 0 · 경보는 판정(오래된 첫 스탬프 → BACKUP_STALE)',
    () async {
      db.execute(
        'INSERT INTO ledger_daily_hash(authored_date, day_hash, chain_hash, hash_format_version, '
        'row_counts, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          '2026-10-30',
          'a' * 64,
          'b' * 64,
          99,
          '{}',
          '2026-10-30T15:00:00.000Z',
        ],
      );
      final DailyArchiveRunReport r = await go();
      expect(r.localFailed, isTrue);
      expect(r.local, isNull);
      expect(r.remote, isNull);
      expect(r.connected, isTrue);
      expect(remote.reads, 0);
      expect(remote.commits, 0);
      expect(r.alerts, <String>{AlertCodes.backupStale});
      expect(r.toString(), contains('로컬 실패'));
    },
  );

  test('🔴 사람 몫 막힘 + 체크포인트 뒤 = 로컬 0(검사 행 그대로) · 풀리면 아카이브', () async {
    stampEarly();
    db.execute(
      'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
      <Object?>[FlagIds.ledgerIntegrity, _t1.toIso8601String(), 'test'],
    );
    final DailyArchiveRunReport a = await go();
    expect(a.localSkipped, ArchiveLocalSkip.humanBlock);
    expect(a.toString(), contains('사람 몫 막힘'));
    expect(recon(), 0);
    expect(a.remote!.skipped, ArchivePushSkip.noCheckpoint);
    expect(remote.reads, 0);

    db.execute(
      'UPDATE trading_block SET cleared_at = ? WHERE flag_id = ?',
      <Object?>[_t1.toIso8601String(), FlagIds.ledgerIntegrity],
    );
    for (final String status in <String>['FORK', 'SEALED']) {
      db.execute(
        'INSERT INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
        "VALUES ('GITHUB', NULL, ?, 1, ?) "
        'ON CONFLICT(target) DO UPDATE SET status = excluded.status',
        <Object?>[status, _t1.toIso8601String()],
      );
      final DailyArchiveRunReport s = await go();
      expect(s.localSkipped, ArchiveLocalSkip.humanBlock, reason: status);
      expect(recon(), 0, reason: status);
    }
    db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
    final DailyArchiveRunReport b = await go();
    expect(b.local!.stamped, isEmpty);
    expect(b.local!.archived, <String>['2026-11-02']);
    expect(recon(), 1);
    expect(b.remote!.pushedDays, <String>['2026-11-02']);
  });

  test('🔴 무결성 불일치 = 경보 · 아카이브 0 · 다음 깨어남 = 막힘으로 로컬 0(검사 행 1 그대로)', () async {
    final DailyArchiveRunReport a = await go(
      sqliteIntegrity: (_) => <String>['*** broken'],
    );
    expect(a.local!.integrity.verdict.ok, isFalse);
    expect(a.alerts, contains(kLedgerIntegrityAlertCode));
    expect(a.remote!.skipped, ArchivePushSkip.noCheckpoint);
    clock.at = _t1.add(const Duration(hours: 1));
    final DailyArchiveRunReport b = await go(
      sqliteIntegrity: (_) => <String>['*** broken'],
    );
    expect(b.localSkipped, ArchiveLocalSkip.humanBlock);
    expect(recon(), 1);
    expect(b.alerts, isNot(contains(kLedgerIntegrityAlertCode)));
  });

  test('🔴 원격 FORK(epoch 앞섬) = DERIVED_FORK 한 번 · 다음엔 상태로 건너뜀', () async {
    await go();
    final ArchiveCheckpoint mine = ArchiveCheckpoint.parse(
      File('${root.path}/archive/checkpoint.json').readAsStringSync(),
    );
    remote.files['archive/checkpoint.json'] = _b(
      ArchiveCheckpoint(
        schemaVersion: mine.schemaVersion,
        hashFormatVersion: mine.hashFormatVersion,
        authoredDate: mine.authoredDate,
        chainHash: mine.chainHash,
        operatorEpoch: 9,
        writerDeviceId: 'dev-new',
        committedAt: mine.committedAt,
      ).toCanonicalJson(),
    );
    clock.at = _t1.add(const Duration(hours: 1));
    final DailyArchiveRunReport a = await go();
    expect(a.remote!.forkRaised, isTrue);
    expect(a.alerts, <String>{kDerivedForkAlertCode});
    final DailyArchiveRunReport b = await go();
    expect(b.remote!.skipped, ArchivePushSkip.fork);
    expect(b.alerts, isEmpty);
  });

  test('하루 상한 1 미만 = ArgumentError', () {
    expect(
      () => DailyArchiveRun(
        db,
        clock: clock,
        root: root.path,
        mode: RunMode.live,
        vault: vault,
        derivedResyncDailyCap: 0,
      ),
      throwsArgumentError,
    );
  });
}
