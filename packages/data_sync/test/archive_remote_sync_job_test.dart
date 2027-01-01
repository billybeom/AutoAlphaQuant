// R337 D9c — 일일 아카이브 원격 커밋(JSONL + 체크포인트 + 그날 스냅숏 한 커밋 · sync_state GITHUB · SPEC v2.48 D9).
//
// 🔵 잡는 것: ① 빈 원격 = 처음부터 · 뒤처진 원격 = 다음 날부터(빈 날 포함) · 원격 최신 = 커밋 0 · 리스 묻지 않음 · OK 다시 적음
//    ② 망 0 으로 건너뜀(리스 없음 · FORK · 봉인 · 로컬 체크포인트 없음) ③ 리스 아님 = 미룸 ④ 원격 FORK(epoch 앞섬 · 갈라짐) =
//    기록 + P0 한 번 · 다음엔 상태로 건너뜀 ⑤ REBASED 원격 = 건너뜀 ⑥ 로컬 파일 · 체크포인트가 스탬프와 다르면 0
//    ⑦ 시크릿 = 0 · 건수만 ⑧ 스냅숏 = 설정 꺼짐 → 아카이브만 올림 · 🔴 🆕 R475 원장 판정 거부 · 시크릿 · 같은 이름 다른 글자 →
//    커밋 0 + 까닭(바깥의 마지막 «지점 + 체크포인트» 짝을 지킨다)
//    ⑨ 커밋 실패 = 던짐 · sync_state 0 · 다시 하면 올라감 ⑩ 🔴 옛 폰 → 원격 → 새 폰: 마지막 커밋의 스냅숏 + 원격 체크포인트 = 복원 통과 ·
//    앞 커밋의 스냅숏 = RESTORE_ROLLBACK(원격 체크포인트가 앞섰다) ⑪ 스냅숏 칸 = 돌 때마다 비우고 끝나면 지움 · 칸 밖은 그대로
//    ⑫ 하루 상한 = GITHUB 재생성 셈(오늘만) ⑬ 모의 = `sim/` 아카이브만 ⑭ 같은 매니페스트 = 다시 싣지 않음 · 한 글자 다름 = 충돌.
// 🆕 R338 D9d ⑮ «지금 백업» 지점 — 원격 최신 = 지점만 한 커밋 · 원격 뒤 = 날 + 준 지점 한 커밋(새로 뜨지 않음) · 같은 매니페스트 =
//    커밋 0 · 다른 매니페스트 = 충돌 · 리스 아님 = 미룸 · 올리기 꺼짐 = 지점 0 · 머리 다름(날 · 체인 · epoch) = RESTORE_ROLLBACK · 시크릿 ·
//    지점 못 만듦 = 원격 0 · 전송 실패 = pushFailed(지점은 남음) · 모의 = ArgumentError · 🔴 새 폰 복원 통과.
// 🆕 R353 ⑯ 바깥 지점 기록(실음 · 이미 있음 = 기록 · 못 실림 · 원격 최신 · 건너뜀 = 0 · 옛 이름 덮지 않음 · 쓰기 실패 = 보고 그대로)
//    ⑰ `backupUploadStepOf` 갈래(실제 흐름 일곱 · 보고 갈래 표).
// 🆕 R356(01 §8 미결 366) ⑱ REBASED 원격 바로잡기 — 실제 정정(행이 다른 날로 옮겨감 → 새 기준점 → 로컬 재생성) 뒤 원격 = 첫 날부터
//    다시 + 남는 옛 표 파일 지움 한 커밋(원격 파일로 다시 센 day_hash = 스탬프 · 체크포인트 = 로컬 · 새 폰 복원 통과 · OK · 재생성 기록
//    한 행 · 다시 돌면 원격 최신) · 지울 것 0 = 여느 커밋(지우기 없는 원격도) · 지울 것 있는데 지우기 없는 원격 = 건너뜀 · 로컬이 아직
//    옛 체인 · 원격 날이 로컬보다 뒤 = 건너뜀(리스 묻지 않음) · 리스 아님 · 로컬을 다시 쓴 날(하루 상한) = 미룸 → 다음 날 바로잡음 ·
//    커밋 실패 = 던짐 · 기록 0 → 다시 하면 바로잡음 · 목록 실패 = 던짐.
// 🆕 R497(01 §8 미결 728) ⑲ 올라갔는데 답만 못 받은 지점 — 다음 깨어남이 바깥에서 찾아 적는다(커밋 0 · 리스 0 · 적은 뒤에는 다시 찾지 않음) ·
//    🔴 온전하지 않거나(파일 하나 없음 · 못 읽음 · sha 다름) 바깥 체크포인트와 짝이 아니거나 뒷날 이름이면 적지 않음 · 못 읽음 = 보고 그대로.
// 🟡 같은 뜻 변이 1 — FORK 기록의 «바뀌었나»를 늘 참으로: FORK · 봉인 상태는 그 앞에서 이미 건너뛰어 거짓이 나올 길이 없다.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart'
    hide BreakerLevel, scanForSecrets;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/intervention_seed.dart';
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

/// 가짜 비공개 아카이브 저장소(경로 → 바이트 · 한 커밋 = 전부 또는 0).
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> messages = <String>[];
  final List<Map<String, Uint8List>> commitsMade = <Map<String, Uint8List>>[];
  int reads = 0;
  int lists = 0;
  bool failCommit = false;
  bool failList = false;

  /// 🆕 R497 — 커밋은 됐는데 답만 못 받는다.
  bool loseAnswer = false;

  int get commits => messages.length;

  @override
  Future<Uint8List?> read(String path) async {
    reads++;
    return files[path];
  }

  @override
  Future<List<String>> list(String dir) async {
    lists++;
    if (failList) throw const SocketException('망 끊김(주입)');
    return <String>[
      for (final String p in files.keys)
        if (p.startsWith('$dir/') && !p.substring(dir.length + 1).contains('/'))
          p.substring(dir.length + 1),
    ];
  }

  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async {
    if (failCommit) throw const SocketException('망 끊김(주입)');
    files.addAll(add);
    messages.add(message);
    commitsMade.add(Map<String, Uint8List>.of(add));
    if (loseAnswer) throw const SocketException('답을 못 받음(주입)');
  }
}

/// 🆕 R356 — 지우기도 한 커밋에 하는 원격(GitHub 트리 `sha: null` 의 가짜 · 없는 파일 지우기 = 거부 · 겹침 = ArgumentError).
class _Replacing extends _Remote implements ArchiveRemoteReplace {
  final List<Set<String>> removesMade = <Set<String>>[];

  @override
  Future<void> commitReplacing(
    Map<String, Uint8List> add, {
    required Set<String> remove,
    required String message,
  }) async {
    if (failCommit) throw const SocketException('망 끊김(주입)');
    for (final String p in remove) {
      if (add.containsKey(p)) throw ArgumentError.value(p, 'remove');
      if (!files.containsKey(p)) throw StateError('없는 파일 지우기: $p');
    }
    files
      ..removeWhere((String p, _) => remove.contains(p))
      ..addAll(add);
    messages.add(message);
    commitsMade.add(Map<String, Uint8List>.of(add));
    removesMade.add(Set<String>.of(remove));
  }
}

// 한국 11-03 06:30 — 11-02 까지 끝났다 · 한국 11-05 06:30 — 11-04 까지 끝났다.
final DateTime _t1 = DateTime.utc(2026, 11, 2, 21, 30);
final DateTime _t2 = DateTime.utc(2026, 11, 4, 21, 30);
const String _dev = 'dev-1';
const int _epoch = 1;

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  late Directory dir;
  late Directory root;
  late Directory staging;
  late Directory scratch;
  late _Clock clock;
  late Database db;
  late _Remote remote;
  late MemorySecretVault vault;
  late int leaseCalls;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_ars_');
    root = Directory('${dir.path}/repo')..createSync();
    staging = Directory('${dir.path}/staging');
    scratch = Directory('${dir.path}/backup_scratch');
    clock = _Clock(_t1);
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t2);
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

  /// [through] 까지 스탬프하고 로컬 아카이브를 쓴다(그때 시계).
  void stampAndArchive(String through) {
    LedgerHashStamper(db, clock: clock).stampThrough(through);
    LedgerArchiveWriter(
      db,
      root: root.path,
      mode: RunMode.live,
      clock: clock,
      writerDeviceId: _dev,
      operatorEpoch: _epoch,
    ).archiveStamped();
  }

  ArchiveRemoteSyncJob job({int cap = 1, _Remote? to}) => ArchiveRemoteSyncJob(
    db,
    clock: clock,
    root: root.path,
    mode: RunMode.live,
    remote: to ?? remote,
    vault: vault,
    derivedResyncDailyCap: cap,
  );

  Future<ArchivePushReport> run({
    String? device = _dev,
    int epoch = _epoch,
    LeaseVerdict lease = LeaseVerdict.valid,
    bool? upload = true,
    int cap = 1,
    _Remote? to,
    LedgerSnapshot? point,
    Directory? keep,
  }) => job(cap: cap, to: to).run(
    deviceId: device,
    epoch: epoch,
    lease: () async {
      leaseCalls++;
      return lease;
    },
    backupUpload: upload,
    staging: staging,
    scratch: scratch,
    point: point,
    backupDir: keep,
  );

  Directory backupDir() => Directory('${dir.path}/backup');

  Future<BackupNowResult> backupNow({
    LeaseVerdict lease = LeaseVerdict.valid,
    bool? upload = true,
  }) => job().backupNow(
    deviceId: _dev,
    epoch: _epoch,
    lease: () async {
      leaseCalls++;
      return lease;
    },
    backupUpload: upload,
    dir: backupDir(),
    staging: staging,
    scratch: scratch,
  );

  /// 원격 [name] 을 새 폰에 받아 복원(원격 체크포인트로) — 거부 코드(null = 통과).
  Future<String?> restoreReject(String name) async {
    final Directory phone = dir.createTempSync('phone_');
    final RemoteBackupFetchResult got = await fetchRemoteBackup(
      remote,
      name,
      inbox: Directory('${phone.path}/inbox')..createSync(),
    );
    return restoreLiveLedger(
      got.snapshot!,
      ledgerDir: phone.path,
      archive: await remoteArchiveCheckpointOf(remote),
      scratch: Directory('${phone.path}/scratch')..createSync(),
    ).rejectCode;
  }

  ResultSet github() => db.select(
    "SELECT status, last_ok_at, operator_epoch FROM sync_state WHERE target = 'GITHUB'",
  );

  String local(String rel) => File('${root.path}/$rel').readAsStringSync();

  List<String> backupFiles() => <String>[
    for (final String p in remote.files.keys)
      if (p.startsWith('backup/')) p,
  ]..sort();

  group('🔵 이어 올리기', () {
    test('빈 원격 = 처음부터 한 커밋(날 JSONL + 체크포인트 + 그날 스냅숏) · sync_state GITHUB OK · 스냅숏 칸 지움', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport r = await run();
      expect(r.skipped, isNull);
      expect(r.relation, DerivedRelation.empty);
      expect(r.pushedDays, <String>['2026-11-02']);
      expect(r.committed, isTrue);
      expect(r.snapshotName, backupSnapshotNameOf(_t1));
      expect(r.snapshotReject, isNull);
      expect(r.alerts, isEmpty);
      expect(remote.commits, 1);
      expect(leaseCalls, 1);
      final Map<String, Uint8List> c = remote.commitsMade.single;
      final List<String> day = <String>[
        for (final String p in c.keys)
          if (p.startsWith('archive/2026/2026-11-02/')) p,
      ];
      expect(day, isNotEmpty);
      for (final String p in day) {
        expect(utf8.decode(c[p]!), local(p));
      }
      expect(
        utf8.decode(c['archive/checkpoint.json']!),
        local('archive/checkpoint.json'),
      );
      expect(backupFiles(), <String>[
        backupRemoteManifestPath(r.snapshotName!),
        backupRemoteSnapshotPath(r.snapshotName!),
      ]);
      expect(
        remote.messages.single,
        startsWith('archive archive 2026-11-02..2026-11-02 ('),
      );
      expect(remote.messages.single, endsWith(' + backup ${r.snapshotName}'));
      expect(github().single['status'], 'OK');
      expect(github().single['last_ok_at'], _t1.toIso8601String());
      expect(github().single['operator_epoch'], _epoch);
      expect(
        Directory('${staging.path}/$kArchiveSnapshotSlot').existsSync(),
        isFalse,
      );
    });

    test(
      '뒤처진 원격 = 다음 날부터(빈 날 포함) · 원격 최신 = 커밋 0 · 리스 묻지 않음 · OK 시각만 다시',
      () async {
        stampAndArchive('2026-11-02');
        await run();
        clock.at = _t2;
        stampAndArchive('2026-11-04');
        final ArchivePushReport r = await run();
        expect(r.relation, DerivedRelation.behind);
        expect(r.pushedDays, <String>['2026-11-03', '2026-11-04']);
        expect(remote.commits, 2);
        final Map<String, Uint8List> c = remote.commitsMade.last;
        expect(
          c.keys.where((String p) => p.startsWith('archive/2026/2026-11-02/')),
          isEmpty,
        );
        expect(
          c.keys.where((String p) => p.startsWith('archive/2026/2026-11-03/')),
          isEmpty,
        );
        expect(
          c.keys.where((String p) => p.startsWith('archive/2026/2026-11-04/')),
          isNotEmpty,
        );
        expect(
          utf8.decode(remote.files['archive/checkpoint.json']!),
          local('archive/checkpoint.json'),
        );
        expect(backupFiles(), hasLength(4));
        // 원격 최신 — 커밋 0 · 리스 0 · last_ok_at = 지금.
        clock.at = _t2.add(const Duration(hours: 3));
        final int asked = leaseCalls;
        final ArchivePushReport again = await run();
        expect(again.inSync, isTrue);
        expect(again.relation, DerivedRelation.inSync);
        expect(again.committed, isFalse);
        expect(remote.commits, 2);
        expect(leaseCalls, asked);
        expect(github().single['last_ok_at'], clock.at.toIso8601String());
        expect(again.toString(), contains('원격 최신'));
      },
    );

    test('🔴 옛 폰 → 원격 → 새 폰 = 마지막 커밋의 스냅숏 + 원격 체크포인트로 복원 통과 · 앞 커밋 스냅숏 = RESTORE_ROLLBACK', () async {
      stampAndArchive('2026-11-02');
      final String first = (await run()).snapshotName!;
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      final String last = (await run()).snapshotName!;
      expect(await remoteBackupNamesOf(remote), <String>[last, first]);
      final Directory phone = Directory('${dir.path}/new_phone')..createSync();
      final ArchiveCheckpoint? cp = await remoteArchiveCheckpointOf(remote);
      final RemoteBackupFetchResult got = await fetchRemoteBackup(
        remote,
        last,
        inbox: Directory('${phone.path}/inbox')..createSync(),
      );
      final LedgerRestoreResult placed = restoreLiveLedger(
        got.snapshot!,
        ledgerDir: phone.path,
        archive: cp,
        scratch: Directory('${phone.path}/scratch')..createSync(),
      );
      expect(placed.rejectCode, isNull);
      expect(
        File(placed.livePath!).readAsBytesSync(),
        remote.files[backupRemoteSnapshotPath(last)],
      );
      final Directory old = Directory('${dir.path}/older')..createSync();
      final RemoteBackupFetchResult early = await fetchRemoteBackup(
        remote,
        first,
        inbox: Directory('${old.path}/inbox')..createSync(),
      );
      expect(
        restoreLiveLedger(
          early.snapshot!,
          ledgerDir: old.path,
          archive: cp,
          scratch: Directory('${old.path}/scratch')..createSync(),
        ).rejectCode,
        BackupResultCodes.rollback,
      );
    });
  });

  group('🔴 망 0 으로 건너뜀 · 미룸', () {
    test('리스 없음(기기 id 없음 · 빈 id · epoch 0) · FORK · 봉인 · 로컬 체크포인트 없음 = 원격을 부르지 않는다', () async {
      expect((await run()).skipped, ArchivePushSkip.noCheckpoint);
      stampAndArchive('2026-11-02');
      expect((await run(device: null)).skipped, ArchivePushSkip.noLease);
      expect((await run(device: '')).skipped, ArchivePushSkip.noLease);
      expect((await run(epoch: 0)).skipped, ArchivePushSkip.noLease);
      for (final (String s, ArchivePushSkip k) in <(String, ArchivePushSkip)>[
        ('FORK', ArchivePushSkip.fork),
        ('SEALED', ArchivePushSkip.sealed),
      ]) {
        db.execute(
          'INSERT OR REPLACE INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
          "VALUES ('GITHUB', NULL, ?, 1, '2026-11-02T00:00:00.000Z')",
          <Object?>[s],
        );
        final ArchivePushReport r = await run();
        expect(r.skipped, k);
        expect(r.toString(), contains(k.label));
      }
      expect(remote.reads, 0);
      expect(remote.commits, 0);
      expect(leaseCalls, 0);
      expect(github().single['status'], 'SEALED');
    });

    test('리스 유효 아님 = 미룸(LEASE_NOT_VALID) · 커밋 0 · sync_state 0', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport r = await run(lease: LeaseVerdict.unknown);
      expect(r.hold, DerivedHoldReason.leaseNotValid);
      expect(r.relation, DerivedRelation.empty);
      expect(r.toString(), contains('LEASE_NOT_VALID'));
      expect(remote.commits, 0);
      expect(github(), isEmpty);
    });

    test(
      '하루 상한 = GITHUB 재생성 횟수(한국 날 · 로컬 아카이브 재생성과 같은 셈) · 다 차면 미룸 · 어제 것은 안 셈',
      () async {
        stampAndArchive('2026-11-02');
        void resyncAt(String id, String appliedAt) {
          db.execute(
            'INSERT INTO ledger_repair (repair_id, diff_id, direction, origin_code, decision_id, '
            "evidence_hash, supersedes, applied_at) VALUES (?, 'ld-x', 'DERIVED_RESYNC', 'CHAIN_BROKEN', NULL, "
            "'ev_x', NULL, ?)",
            <Object?>[id, appliedAt],
          );
          db.execute(
            'INSERT INTO ledger_repair_detail (repair_id, recomputed_from, chain_hash, target_json, evidence_json) '
            "VALUES (?, '2026-11-02', ?, '{\"kind\":\"ARCHIVE_DAYS\",\"count\":1}', NULL)",
            <Object?>[id, kChainGenesis],
          );
        }

        // 한국 11-02 23:00(어제) · 11-03 05:00(오늘 — 시계 = 한국 11-03 06:30).
        resyncAt('rp-yday', '2026-11-02T14:00:00.000Z');
        final ArchivePushReport y = await run(cap: 1, to: _Remote());
        expect(y.committed, isTrue);
        db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
        resyncAt('rp-today', '2026-11-02T20:00:00.000Z');
        final ArchivePushReport r = await run(cap: 1);
        expect(r.hold, DerivedHoldReason.dailyCap);
        expect(r.relation, DerivedRelation.empty);
        expect(r.toString(), contains('DAILY_CAP'));
        expect(remote.commits, 0);
        expect(github(), isEmpty);
        final ArchivePushReport ok = await run(cap: 2);
        expect(ok.pushedDays, <String>['2026-11-02']);
      },
    );

    test(
      '🔴 원격 FORK(epoch 앞섬 · 갈라짐) = 기록 + P0 한 번 · 다음엔 상태로 건너뜀(망 0) · 커밋 0',
      () async {
        stampAndArchive('2026-11-02');
        final ArchiveCheckpoint mine = ArchiveCheckpoint.parse(
          local('archive/checkpoint.json'),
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
        final ArchivePushReport r = await run();
        expect(r.skipped, ArchivePushSkip.fork);
        expect(r.relation, DerivedRelation.epochAhead);
        expect(r.forkRaised, isTrue);
        expect(r.alerts, <String>{kDerivedForkAlertCode});
        expect(github().single['status'], 'FORK');
        expect(github().single['last_ok_at'], isNull);
        final int reads = remote.reads;
        final ArchivePushReport again = await run();
        expect(again.skipped, ArchivePushSkip.fork);
        expect(again.forkRaised, isFalse);
        expect(remote.reads, reads);
        expect(remote.commits, 0);
        // 갈라짐(같은 날 · 다른 체인 · 같은 epoch).
        db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
        remote.files['archive/checkpoint.json'] = _b(
          ArchiveCheckpoint(
            schemaVersion: mine.schemaVersion,
            hashFormatVersion: mine.hashFormatVersion,
            authoredDate: mine.authoredDate,
            chainHash: 'ab' * 32,
            operatorEpoch: _epoch,
            writerDeviceId: _dev,
            committedAt: mine.committedAt,
          ).toCanonicalJson(),
        );
        final ArchivePushReport d = await run();
        expect(d.relation, DerivedRelation.diverged);
        expect(d.forkRaised, isTrue);
        // epoch 하나만 앞서도(같은 체인) = FORK.
        db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
        remote.files['archive/checkpoint.json'] = _b(
          ArchiveCheckpoint(
            schemaVersion: mine.schemaVersion,
            hashFormatVersion: mine.hashFormatVersion,
            authoredDate: mine.authoredDate,
            chainHash: mine.chainHash,
            operatorEpoch: _epoch + 1,
            writerDeviceId: 'dev-new',
            committedAt: mine.committedAt,
          ).toCanonicalJson(),
        );
        final ArchivePushReport e = await run();
        expect(e.relation, DerivedRelation.epochAhead);
        expect(e.forkRaised, isTrue);
        expect(remote.commits, 0);
      },
    );

    // 🆕 R356 — 손으로 넣은 새 기준점(11-03 부터) · 원격 체크포인트만 옛 체인(날 파일 0) = 남는 옛 파일 0.
    void syntheticRebase({required String remoteDay}) {
      db.execute(
        'INSERT INTO ledger_repair (repair_id, diff_id, direction, origin_code, decision_id, '
        "evidence_hash, supersedes, applied_at) VALUES ('rp-base', 'li-x', 'CANON_CORRECT', 'CHAIN_BROKEN', 'dec', "
        "'ev_x', NULL, '2026-11-04T00:00:00.000Z')",
      );
      db.execute(
        'INSERT INTO ledger_repair_detail (repair_id, recomputed_from, chain_hash, target_json, evidence_json) '
        "VALUES ('rp-base', '2026-11-03', ?, '{\"kind\":\"LEDGER_INTEGRITY\"}', NULL)",
        <Object?>[kChainGenesis],
      );
      final ArchiveCheckpoint mine = ArchiveCheckpoint.parse(
        local('archive/checkpoint.json'),
      );
      remote.files['archive/checkpoint.json'] = _b(
        ArchiveCheckpoint(
          schemaVersion: mine.schemaVersion,
          hashFormatVersion: mine.hashFormatVersion,
          authoredDate: remoteDay,
          chainHash: 'cd' * 32,
          operatorEpoch: _epoch,
          writerDeviceId: _dev,
          committedAt: mine.committedAt,
        ).toCanonicalJson(),
      );
    }

    test('🆕 R356 REBASED · 남는 옛 파일 0 = 여느 커밋(지우기 없는 원격도) · 새 기준점 첫 날부터 · OK · 재생성 기록', () async {
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      syntheticRebase(remoteDay: '2026-11-04');
      final ArchivePushReport r = await run();
      expect(r.relation, DerivedRelation.rebased);
      expect(r.skipped, isNull);
      expect(r.hold, isNull);
      expect(r.pushedDays, <String>['2026-11-03', '2026-11-04']);
      expect(r.removed, isEmpty);
      expect(remote.commits, 1);
      expect(remote.messages.single, contains('rebased'));
      expect(leaseCalls, 1);
      expect(
        utf8.decode(remote.files['archive/checkpoint.json']!),
        local('archive/checkpoint.json'),
      );
      expect(github().single['status'], 'OK');
      expect(github().single['last_ok_at'], _t2.toIso8601String());
      expect(
        db
            .select(
              'SELECT d.recomputed_from FROM ledger_repair r JOIN ledger_repair_detail d USING (repair_id) '
              "WHERE r.direction = 'DERIVED_RESYNC'",
            )
            .map((Row x) => x['recomputed_from']),
        <String>['2026-11-03'],
      );
      // 다시 돌면 = 원격 최신(커밋 0).
      final ArchivePushReport again = await run();
      expect(again.inSync, isTrue);
      expect(remote.commits, 1);
    });

    test('🆕 R356 REBASED · 원격 날이 로컬 체크포인트보다 뒤 = 건너뜀(로컬이 따라잡은 뒤) · 리스 묻지 않음 · 커밋 0', () async {
      clock.at = _t2;
      stampAndArchive('2026-11-03');
      LedgerHashStamper(db, clock: clock).stampThrough('2026-11-04');
      syntheticRebase(remoteDay: '2026-11-04');
      final ArchivePushReport r = await run();
      expect(r.relation, DerivedRelation.rebased);
      expect(r.skipped, ArchivePushSkip.rebased);
      expect(r.forkRaised, isFalse);
      expect(remote.commits, 0);
      expect(leaseCalls, 0);
      expect(github(), isEmpty);
    });

    test('원격 체크포인트 꼴 틀림 = 던짐(fail-closed) · 커밋 0', () async {
      stampAndArchive('2026-11-02');
      remote.files['archive/checkpoint.json'] = _b('{"x":1}\n');
      await expectLater(run(), throwsA(isA<LedgerHashError>()));
      remote.files['archive/checkpoint.json'] = Uint8List.fromList(<int>[
        0xff,
        0xfe,
      ]);
      await expectLater(run(), throwsA(isA<LedgerHashError>()));
      expect(remote.commits, 0);
    });
  });

  group('🔴 올리기 전 대조 · 스캔', () {
    test('로컬 날 파일이 스탬프와 다르면 0(바뀐 줄 · 빠진 파일 · 끝 LF 없음) · 어긋난 날', () async {
      stampAndArchive('2026-11-02');
      final Directory d = Directory('${root.path}/archive/2026/2026-11-02');
      final File f = d.listSync().whereType<File>().firstWhere(
        (File f) => f.path.endsWith('.jsonl'),
      );
      final String good = f.readAsStringSync();
      f.writeAsStringSync('${good.substring(0, good.length - 2)}X\n');
      ArchivePushReport r = await run();
      expect(r.skipped, ArchivePushSkip.localMismatch);
      expect(r.mismatchDay, '2026-11-02');
      f.writeAsStringSync(good.substring(0, good.length - 1));
      r = await run();
      expect(r.skipped, ArchivePushSkip.localMismatch);
      f.deleteSync();
      r = await run();
      expect(r.skipped, ArchivePushSkip.localMismatch);
      expect(remote.commits, 0);
      expect(github(), isEmpty);
    });

    test('로컬 체크포인트 체인이 그 날 스탬프와 다르면 0', () async {
      stampAndArchive('2026-11-02');
      final ArchiveCheckpoint mine = ArchiveCheckpoint.parse(
        local('archive/checkpoint.json'),
      );
      File('${root.path}/archive/checkpoint.json').writeAsStringSync(
        ArchiveCheckpoint(
          schemaVersion: mine.schemaVersion,
          hashFormatVersion: mine.hashFormatVersion,
          authoredDate: mine.authoredDate,
          chainHash: 'ef' * 32,
          operatorEpoch: mine.operatorEpoch,
          writerDeviceId: mine.writerDeviceId,
          committedAt: mine.committedAt,
        ).toCanonicalJson(),
      );
      final ArchivePushReport r = await run();
      expect(r.skipped, ArchivePushSkip.localMismatch);
      expect(r.mismatchDay, '2026-11-02');
      // 날만 앞섬(정본 스탬프 = 11-02 까지 · 체인 = 11-02 그대로) = 0.
      File('${root.path}/archive/checkpoint.json').writeAsStringSync(
        ArchiveCheckpoint(
          schemaVersion: mine.schemaVersion,
          hashFormatVersion: mine.hashFormatVersion,
          authoredDate: '2026-11-03',
          chainHash: mine.chainHash,
          operatorEpoch: mine.operatorEpoch,
          writerDeviceId: mine.writerDeviceId,
          committedAt: mine.committedAt,
        ).toCanonicalJson(),
      );
      final ArchivePushReport ahead = await run();
      expect(ahead.skipped, ArchivePushSkip.localMismatch);
      expect(ahead.mismatchDay, '2026-11-03');
      expect(remote.commits, 0);
    });

    test('날 폴더의 .jsonl 아닌 찌꺼기(쓰다 만 .tmp) = 셈 · 올리기 둘 다 밖', () async {
      stampAndArchive('2026-11-02');
      File('${root.path}/archive/2026/2026-11-02/cash_flow.jsonl.tmp')
          .writeAsStringSync('partial');
      final ArchivePushReport r = await run();
      expect(r.pushedDays, <String>['2026-11-02']);
      expect(
        remote.files.keys.where(
          (String k) => !k.endsWith('.jsonl') && k.startsWith('archive/2026/'),
        ),
        isEmpty,
      );
    });

    test('🔴 시크릿(금고 값이 아카이브 줄에) = 0 · 건수만 · 값은 보고에 없다', () async {
      stampAndArchive('2026-11-02');
      final String text = local('archive/checkpoint.json');
      final String secret = RegExp(r'"([0-9a-f]{64})"')
          .firstMatch(text)!
          .group(1)!;
      vault = MemorySecretVault(<String, String>{
        'github.archive_token': secret,
      });
      final ArchivePushReport r = await run();
      expect(r.skipped, ArchivePushSkip.secretBlocked);
      expect(r.secretFindings, greaterThan(0));
      expect(r.toString(), isNot(contains(secret)));
      expect(r.toString(), contains('${r.secretFindings}건'));
      expect(remote.commits, 0);
      expect(github(), isEmpty);
    });
  });

  group('🔴 스냅숏이 못 실리면 — 설정 꺼짐 = 아카이브만 · 거부 = 커밋 0', () {
    test(
      '설정 꺼짐(false · null) = BACKUP_UPLOAD_OFF · 스냅숏 0 · 아카이브는 올림',
      () async {
        stampAndArchive('2026-11-02');
        final ArchivePushReport r = await run(upload: null);
        expect(r.committed, isTrue);
        expect(r.snapshotName, isNull);
        expect(r.snapshotReject, BackupRemoteCodes.uploadOff);
        expect(r.toString(), contains('스냅숏 ${BackupRemoteCodes.uploadOff}'));
        expect(backupFiles(), isEmpty);
        expect(remote.messages.single, isNot(contains('backup')));
        expect(github().single['status'], 'OK');
        clock.at = _t2;
        stampAndArchive('2026-11-04');
        expect(
          (await run(upload: false)).snapshotReject,
          BackupRemoteCodes.uploadOff,
        );
        expect(backupFiles(), isEmpty);
      },
    );

    test(
      '🔴 로컬 아카이브가 정본보다 뒤 = 스냅숏 원장 판정 거부 → 커밋 0(R475) · sync_state 0',
      () async {
        stampAndArchive('2026-11-02');
        clock.at = _t2;
        LedgerHashStamper(db, clock: clock).stampThrough('2026-11-04');
        final ArchivePushReport r = await run();
        expect(r.pushedDays, isEmpty);
        expect(r.snapshotName, isNull);
        expect(r.snapshotReject, isNotNull);
        expect(remote.commits, 0);
        expect(github(), isEmpty);
      },
    );

    test('🔴 스냅숏에만 있는 토큰 꼴 = BACKUP_SECRET_BLOCKED(건수 · 표) · 커밋 0(R475)', () async {
      stampAndArchive('2026-11-02');
      db.execute(
        'INSERT INTO read_model_push(table_name, last_pushed_key, last_ok_at, row_version, status) '
        "VALUES ('x', ?, NULL, 0, 'OK')",
        <Object?>['ghp_${'a' * 36}'],
      );
      final ArchivePushReport r = await run();
      expect(r.committed, isFalse);
      expect(r.snapshotReject, BackupRemoteCodes.secretBlocked);
      expect(r.secretFindings, greaterThan(0));
      expect(r.secretPlaces, <SecretPlace>[
        (table: 'read_model_push', day: null),
      ]);
      expect(
        r.toString(),
        allOf(
          contains(
            '올리지 않음 · 스냅숏 ${BackupRemoteCodes.secretBlocked} · read_model_push@-',
          ),
          isNot(contains('ghp_')),
        ),
      );
      expect(remote.commits, 0);
    });

    test('🔴 같은 이름 · 다른 매니페스트가 원격에 = BACKUP_REMOTE_CONFLICT · 덮지 않음 · 커밋 0(R475) → 다음 분 = 새 이름으로 올라감', () async {
      stampAndArchive('2026-11-02');
      final String name = backupSnapshotNameOf(_t1);
      remote.files[backupRemoteManifestPath(name)] = _b('{"other":true}\n');
      final ArchivePushReport r = await run();
      expect(r.committed, isFalse);
      expect(r.snapshotReject, BackupRemoteCodes.remoteConflict);
      expect(r.snapshotName, isNull);
      expect(remote.commits, 0);
      expect(
        utf8.decode(remote.files[backupRemoteManifestPath(name)]!),
        '{"other":true}\n',
      );
      expect(remote.files.containsKey(backupRemoteSnapshotPath(name)), isFalse);
      clock.at = _t1.add(const Duration(minutes: 1));
      final ArchivePushReport next = await run();
      expect(next.pushedDays, <String>['2026-11-02']);
      expect(next.snapshotReject, isNull);
      expect(await restoreReject(next.snapshotName!), isNull);
    });
  });

  // 🆕 R475(01 §8 미결 665 · 667 ⓐ) — 바깥 백업이 우연이나 거부 한 번으로 못 쓰게 되지 않게.
  group('🆕 R475', () {
    const String account = '87654321';
    void plant(String table, String key) => db.execute(
      'INSERT INTO read_model_push(table_name, last_pushed_key, last_ok_at, row_version, status) '
      "VALUES (?, ?, NULL, 0, 'OK')",
      <Object?>[table, key],
    );
    void unplant(String table) => db.execute(
      'DELETE FROM read_model_push WHERE table_name = ?',
      <Object?>[table],
    );
    void useAccount() => vault = MemorySecretVault(<String, String>{
      'kis.live.app_key': 'not-in-the-ledger-0123456789',
      'kis.live.account_no': account,
    });

    test('665 해시 속에 계좌번호와 같은 8자리가 든 장부 = 그대로 올라가고 새 폰이 복원한다', () async {
      useAccount();
      db.execute(
        'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
        "VALUES ('d-665', '2026-11-02T01:00:00.000Z', '2026-11-02', 'LIVE', 'MANUAL', 'P0S', '우연', ?, ?)",
        <Object?>[
          DecisionReasonCodes.openingBalance,
          'ab${account}cd${'0f' * 26}',
        ],
      );
      stampAndArchive('2026-11-02');
      final ArchivePushReport r = await run();
      expect(r.skipped, isNull);
      expect(r.snapshotReject, isNull);
      expect(r.pushedDays, <String>['2026-11-02']);
      expect(await restoreReject(r.snapshotName!), isNull);
    });

    test('667 ⓐ 스냅숏이 거부된 날 = 커밋 0 → 어제 지점으로 새 폰 복원이 그대로 된다', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport ok = await run();
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      plant('x', 'ghp_${'a' * 36}');
      final ArchivePushReport r = await run();
      expect(r.snapshotReject, BackupRemoteCodes.secretBlocked);
      expect(await restoreReject(ok.snapshotName!), isNull);
      expect(r.committed, isFalse);
      expect(r.pushedDays, isEmpty);
      expect(remote.commits, 1);
    });

    test(
      '🔴 667 ⓐ 며칠 이어 거부 → 풀린 날 = 밀린 날 모두 + 지점 한 커밋 · 거부되는 동안도 풀린 뒤도 새 폰 복원 통과',
      () async {
        stampAndArchive('2026-11-02');
        final ArchivePushReport ok = await run(keep: backupDir());
        final Object? okAt = github().single['last_ok_at'];
        plant('x', 'ghp_${'a' * 36}');
        for (int i = 1; i <= 3; i++) {
          clock.at = _t1.add(Duration(days: i));
          stampAndArchive('2026-11-0${2 + i}');
          final ArchivePushReport r = await run(keep: backupDir());
          expect(r.relation, DerivedRelation.behind);
          expect(r.snapshotReject, BackupRemoteCodes.secretBlocked);
          expect(r.remotePoint, isNull);
          expect(remote.commits, 1);
          expect(github().single['last_ok_at'], okAt);
          expect(remoteBackupPointOf(backupDir()), ok.snapshotName);
          expect(await restoreReject(ok.snapshotName!), isNull, reason: '$i일째');
        }
        // 같은 날 뒤 깨어남 — 고쳤다.
        unplant('x');
        clock.at = clock.at.add(const Duration(hours: 2));
        final ArchivePushReport back = await run(keep: backupDir());
        expect(back.pushedDays, <String>[
          '2026-11-03',
          '2026-11-04',
          '2026-11-05',
        ]);
        expect(back.snapshotReject, isNull);
        expect(remote.commits, 2);
        expect(
          remote.commitsMade.last.keys,
          containsAll(<String>[
            'archive/checkpoint.json',
            backupRemoteSnapshotPath(back.snapshotName!),
            backupRemoteManifestPath(back.snapshotName!),
          ]),
        );
        expect(remoteBackupPointOf(backupDir()), back.snapshotName);
        expect(github().single['last_ok_at'], clock.at.toIso8601String());
        expect(await restoreReject(back.snapshotName!), isNull);
        expect(
          remote.files['archive/checkpoint.json'],
          _b(local('archive/checkpoint.json')),
        );
        expect((await run(keep: backupDir())).inSync, isTrue);
      },
    );

    test('667 ⓐ «지금 백업»이 거부돼도(원격 뒤) 밀린 날만 올리지 않는다 → 앞 지점 복원 그대로', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport ok = await run();
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      plant('x', 'ghp_${'a' * 36}');
      final BackupNowResult now = await backupNow();
      expect(now.push!.relation, DerivedRelation.behind);
      expect(now.push!.committed, isFalse);
      expect(
        backupUploadStepOf(now, backupUpload: true),
        BackupUploadStep.secretBlocked,
      );
      expect(remote.commits, 1);
      expect(await restoreReject(ok.snapshotName!), isNull);
    });

    test('667 ⓐ 바깥에 지점이 하나도 없을 때(처음)도 거부 = 커밋 0 → 풀리면 처음부터 한 커밋', () async {
      stampAndArchive('2026-11-02');
      plant('x', 'ghp_${'a' * 36}');
      final ArchivePushReport r = await run();
      expect(r.relation, DerivedRelation.empty);
      expect(r.snapshotReject, BackupRemoteCodes.secretBlocked);
      expect(remote.files, isEmpty);
      unplant('x');
      final ArchivePushReport next = await run();
      expect(next.pushedDays, <String>['2026-11-02']);
      expect(await restoreReject(next.snapshotName!), isNull);
    });

    test(
      '🔴 665 계좌번호만 든 칸 — 옆 칸 글자(16진 · 숫자)와 붙어 있어도 막고 · 어느 표인지 남긴다',
      () async {
        useAccount();
        stampAndArchive('2026-11-02');
        for (final String table in <String>['abc', '20261102']) {
          plant(table, account);
          // 이 시험이 보려는 꼴 그대로인가 — 파일에는 앞 칸의 끝 글자와 구분 없이 이어져 있다.
          final LedgerSnapshot point = takeLedgerBackup(
            db,
            dir: backupDir(),
            scratch: scratch,
            archive: ArchiveCheckpoint.parse(local('archive/checkpoint.json')),
            deviceId: _dev,
            operatorEpoch: _epoch,
            nowUtc: clock.at,
          ).snapshot!;
          final String bytes = point.file.readAsStringSync(encoding: latin1);
          expect(bytes, contains('$table$account'));
          expect(
            scanForSecrets(bytes, exactValues: const <String>[account]).blocked,
            isFalse,
            reason: '바이트만으로는 우연과 구별되지 않는다',
          );
          final ArchivePushReport r = await run();
          expect(r.snapshotReject, BackupRemoteCodes.secretBlocked);
          expect(r.secretFindings, 1);
          expect(r.secretPlaces, <SecretPlace>[
            (table: 'read_model_push', day: null),
          ]);
          expect(r.toString(), isNot(contains(account)));
          expect(remote.commits, 0);
          unplant(table);
          clock.at = clock.at.add(const Duration(minutes: 1));
        }
        expect((await run()).snapshotReject, isNull);
      },
    );

    test(
      '665 상품코드가 붙은 10자리 · 글 속(메모 · JSON) 계좌번호 = 아카이브 줄에서 막고 표 · 날을 남긴다',
      () async {
        useAccount();
        insertLedgerRow(db, 'cash_flow', <String, Object?>{
          'flow_id': 'F-665',
          'trade_date': '2026-11-02',
          'amount': 1.0,
          'currency': 'KRW',
          'kind': 'DEPOSIT',
          'recorded_at': '2026-11-02T01:00:00.000Z',
          'note': '계좌 ${account}01',
        });
        stampAndArchive('2026-11-02');
        final ArchivePushReport r = await run();
        expect(r.skipped, ArchivePushSkip.secretBlocked);
        expect(r.secretPlaces, <SecretPlace>[
          (table: 'cash_flow', day: '2026-11-02'),
        ]);
        expect(
          r.toString(),
          allOf(contains('cash_flow@2026-11-02'), isNot(contains(account))),
        );
        expect(remote.commits, 0);
      },
    );
  });

  group('🔵 모의 · 같은 스냅숏', () {
    test(
      '모의 = sim/ 만(스냅숏 0 · 거부 코드 0 — 설정과 무관) · sync_state 는 모의 원장에',
      () async {
        final Directory d2 = Directory('${dir.path}/simdb')..createSync();
        final Database sim = openLocalLedger(
          d2.path,
          RunMode.simInternal,
          clock: () => _t1,
        );
        try {
          insertLedgerRow(sim, 'cash_flow', <String, Object?>{
            'flow_id': 'F-S',
            'trade_date': '2026-11-02',
            'amount': 1.0,
            'currency': 'KRW',
            'kind': 'DEPOSIT',
            'recorded_at': '2026-11-02T01:00:00.000Z',
          });
          LedgerHashStamper(sim, clock: clock).stampThrough('2026-11-02');
          LedgerArchiveWriter(
            sim,
            root: root.path,
            mode: RunMode.simInternal,
            clock: clock,
            writerDeviceId: _dev,
            operatorEpoch: _epoch,
          ).archiveStamped();
          Future<ArchivePushReport> go() =>
              ArchiveRemoteSyncJob(
                sim,
                clock: clock,
                root: root.path,
                mode: RunMode.simInternal,
                remote: remote,
                vault: vault,
                derivedResyncDailyCap: 1,
              ).run(
                deviceId: _dev,
                epoch: _epoch,
                lease: () async => LeaseVerdict.valid,
                backupUpload: true,
                staging: staging,
                scratch: scratch,
                backupDir: Directory('${dir.path}/backup'),
              );
          final ArchivePushReport r = await go();
          expect(r.pushedDays, <String>['2026-11-02']);
          expect(r.snapshotName, isNull);
          expect(r.snapshotReject, isNull);
          expect(remote.files.keys.toList()..sort(), <String>[
            'sim/2026/2026-11-02/cash_flow.jsonl',
            'sim/checkpoint.json',
          ]);
          expect(
            remote.messages.single,
            startsWith('archive sim 2026-11-02..2026-11-02 ('),
          );
          expect(
            sim
                .select("SELECT status FROM sync_state WHERE target = 'GITHUB'")
                .single['status'],
            'OK',
          );
          expect(github(), isEmpty);
          // 🆕 R497 — 모의는 바깥 지점이 없다 = 원격 최신이어도 찾지 않는다.
          final ArchivePushReport again = await go();
          expect(again.inSync, isTrue);
          expect(again.remotePoint, isNull);
          expect(remote.lists, 0);
        } finally {
          sim.close();
        }
      },
    );

    test('같은 이름 · 같은 길이 · 한 글자 다른 매니페스트 = BACKUP_REMOTE_CONFLICT', () async {
      stampAndArchive('2026-11-02');
      final _Remote first = _Remote();
      await run(to: first);
      db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
      final String path = backupRemoteManifestPath(backupSnapshotNameOf(_t1));
      final Uint8List m = Uint8List.fromList(first.files[path]!);
      final int at = m.length ~/ 2;
      m[at] = m[at] == 0x30 ? 0x31 : 0x30;
      remote.files[path] = m;
      final ArchivePushReport r = await run();
      expect(r.committed, isFalse);
      expect(r.snapshotReject, BackupRemoteCodes.remoteConflict);
      expect(remote.files[path], m);
    });

    test('같은 이름 · 같은 매니페스트가 이미 원격에 = 다시 싣지 않음 · 거부 아님 · 아카이브는 올림', () async {
      stampAndArchive('2026-11-02');
      final _Remote first = _Remote();
      final ArchivePushReport a = await run(to: first);
      expect(a.snapshotName, isNotNull);
      db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
      for (final MapEntry<String, Uint8List> e in first.files.entries) {
        if (e.key.startsWith('backup/')) remote.files[e.key] = e.value;
      }
      final List<String> before = backupFiles();
      final ArchivePushReport r = await run();
      expect(r.committed, isTrue);
      expect(r.snapshotName, isNull);
      expect(r.snapshotReject, isNull);
      expect(backupFiles(), before);
      expect(remote.messages.single, isNot(contains('backup')));
    });
  });

  group('🆕 «지금 백업» 지점(R338 D9d)', () {
    test(
      '원격 최신 = 지점만 한 커밋(날 0 · 리스 1번) · 같은 머리 → 새 폰 복원 통과(일일 커밋 지점도)',
      () async {
        stampAndArchive('2026-11-02');
        final String daily = (await run()).snapshotName!;
        clock.at = _t1.add(const Duration(minutes: 5));
        leaseCalls = 0;
        final BackupNowResult r = await backupNow();
        expect(r.take.rejectCode, isNull);
        expect(r.pushFailed, isFalse);
        final ArchivePushReport p = r.push!;
        final String name = backupSnapshotNameOf(clock.at);
        expect(p.inSync, isTrue);
        expect(p.relation, DerivedRelation.inSync);
        expect(p.pushedDays, isEmpty);
        expect(p.snapshotName, name);
        expect(p.committed, isTrue);
        expect(p.toString(), contains('원격 최신 + 스냅숏)'));
        expect(leaseCalls, 1);
        expect(remote.commits, 2);
        expect(
          remote.commitsMade.last.keys.toList()..sort(),
          <String>[
            backupRemoteManifestPath(name),
            backupRemoteSnapshotPath(name),
          ]..sort(),
        );
        expect(remote.messages.last, startsWith('backup $name (2026-11-02 · '));
        expect(
          remote.files[backupRemoteSnapshotPath(name)],
          File('${backupDir().path}/$name.sqlite').readAsBytesSync(),
        );
        expect(await restoreReject(name), isNull);
        expect(await restoreReject(daily), isNull);
        expect(github().single['status'], 'OK');
        expect(github().single['last_ok_at'], clock.at.toIso8601String());
      },
    );

    test('원격이 뒤 = 날 + **준 지점** 한 커밋(새로 뜨지 않음 — 이름 = 지점 시각) · 복원 통과', () async {
      stampAndArchive('2026-11-02');
      final LedgerSnapshot point = takeLedgerBackup(
        db,
        dir: backupDir(),
        scratch: scratch,
        archive: ArchiveCheckpoint.parse(local('archive/checkpoint.json')),
        deviceId: _dev,
        operatorEpoch: _epoch,
        nowUtc: _t1,
      ).snapshot!;
      clock.at = _t1.add(const Duration(minutes: 3));
      final ArchivePushReport p = await run(point: point);
      final String name = backupSnapshotNameOf(_t1);
      expect(p.relation, DerivedRelation.empty);
      expect(p.pushedDays, <String>['2026-11-02']);
      expect(p.snapshotName, name);
      expect(remote.commits, 1);
      expect(remote.messages.single, endsWith(' + backup $name'));
      expect(backupFiles(), <String>[
        backupRemoteManifestPath(name),
        backupRemoteSnapshotPath(name),
      ]);
      expect(
        remote.files[backupRemoteSnapshotPath(name)],
        point.file.readAsBytesSync(),
      );
      expect(
        Directory('${staging.path}/$kArchiveSnapshotSlot').existsSync(),
        isFalse,
      );
      expect(await restoreReject(name), isNull);
    });

    test('같은 지점을 다시(원격 최신) = 같은 매니페스트 → 커밋 0 · 거부 아님', () async {
      stampAndArchive('2026-11-02');
      final BackupNowResult first = await backupNow();
      expect(first.push!.pushedDays, <String>['2026-11-02']);
      // 🆕 R353 — 이미 있음 = 싣지 않고 이름만 다른 백업 폴더에 기록(변이 D04).
      final Directory other = Directory('${dir.path}/backup_again');
      final ArchivePushReport again = await run(
        point: first.take.snapshot,
        keep: other,
      );
      expect(again.inSync, isTrue);
      expect(again.snapshotName, isNull);
      expect(again.snapshotReject, isNull);
      expect(again.committed, isFalse);
      expect(again.toString(), contains('원격 최신)'));
      expect(remote.commits, 1);
      expect(again.remotePoint, first.push!.remotePoint);
      expect(remoteBackupPointOf(other), first.push!.remotePoint);
    });

    test(
      '원격 최신 · 같은 이름 다른 매니페스트 = BACKUP_REMOTE_CONFLICT · 커밋 0 · 덮지 않음',
      () async {
        stampAndArchive('2026-11-02');
        await run();
        clock.at = _t1.add(const Duration(minutes: 7));
        final String name = backupSnapshotNameOf(clock.at);
        remote.files[backupRemoteManifestPath(name)] = _b('{"other":true}\n');
        final BackupNowResult r = await backupNow();
        expect(r.push!.snapshotReject, BackupRemoteCodes.remoteConflict);
        expect(r.push!.committed, isFalse);
        expect(
          r.push!.toString(),
          contains('원격 최신 · 스냅숏 BACKUP_REMOTE_CONFLICT)'),
        );
        expect(remote.commits, 1);
        expect(
          utf8.decode(remote.files[backupRemoteManifestPath(name)]!),
          '{"other":true}\n',
        );
      },
    );

    test('원격 최신 · 리스 아님 = 미룸 · 커밋 0 · 지점은 이 폰에 · OK 시각은 다시', () async {
      stampAndArchive('2026-11-02');
      await run();
      clock.at = _t1.add(const Duration(minutes: 9));
      final BackupNowResult r = await backupNow(lease: LeaseVerdict.unknown);
      expect(r.push!.hold, DerivedHoldReason.leaseNotValid);
      expect(r.push!.committed, isFalse);
      expect(remote.commits, 1);
      expect(r.take.snapshot!.manifestFile.existsSync(), isTrue);
      expect(github().single['last_ok_at'], clock.at.toIso8601String());
    });

    test('올리기 꺼짐 = 지점 0(원격 뒤 = 아카이브만 · 원격 최신 = 커밋 0 · 리스 묻지 않음) · BACKUP_UPLOAD_OFF', () async {
      stampAndArchive('2026-11-02');
      final BackupNowResult behind = await backupNow(upload: false);
      expect(behind.push!.pushedDays, <String>['2026-11-02']);
      expect(behind.push!.snapshotReject, BackupRemoteCodes.uploadOff);
      expect(backupFiles(), isEmpty);
      clock.at = _t1.add(const Duration(minutes: 2));
      leaseCalls = 0;
      final BackupNowResult same = await backupNow(upload: null);
      expect(same.push!.inSync, isTrue);
      expect(same.push!.snapshotReject, BackupRemoteCodes.uploadOff);
      expect(leaseCalls, 0);
      expect(remote.commits, 1);
      expect(same.take.snapshot, isNotNull);
    });

    test('🔴 지점 머리 ≠ 로컬 체크포인트(날 · 체인 · epoch) = RESTORE_ROLLBACK · 커밋 0(원격 뒤 · 원격 최신)', () async {
      stampAndArchive('2026-11-02');
      final LedgerSnapshot old = takeLedgerBackup(
        db,
        dir: backupDir(),
        scratch: scratch,
        archive: ArchiveCheckpoint.parse(local('archive/checkpoint.json')),
        deviceId: _dev,
        operatorEpoch: _epoch,
        nowUtc: _t1,
      ).snapshot!;
      // 머리 셋 중 하나만 다름(날 · 체인 · epoch).
      LedgerSnapshot withHead({String? date, String? chain, int? epoch}) {
        final BackupManifest m = old.manifest;
        return LedgerSnapshot(
          file: old.file,
          manifestFile: old.manifestFile,
          manifest: BackupManifest(
            sha256: m.sha256,
            chainHash: chain ?? m.chainHash,
            authoredDate: date ?? m.authoredDate,
            schemaVersion: m.schemaVersion,
            hashFormatVersion: m.hashFormatVersion,
            operatorEpoch: epoch ?? m.operatorEpoch,
            writerDeviceId: m.writerDeviceId,
          ),
        );
      }

      for (final LedgerSnapshot off in <LedgerSnapshot>[
        withHead(date: '2026-11-01'),
        withHead(chain: '0' * 64),
        withHead(epoch: _epoch + 1),
      ]) {
        expect(
          (await run(point: off)).snapshotReject,
          BackupResultCodes.rollback,
        );
      }
      expect(remote.commits, 0);
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      final ArchivePushReport a = await run(point: old);
      expect(a.pushedDays, isEmpty);
      expect(a.snapshotReject, BackupResultCodes.rollback);
      expect(a.snapshotName, isNull);
      expect(remote.commits, 0);
      expect((await run()).committed, isTrue);
      final ArchivePushReport b = await run(point: old);
      expect(b.inSync, isTrue);
      expect(b.snapshotReject, BackupResultCodes.rollback);
      expect(remote.commits, 1);
    });

    test('🔴 지점에만 있는 토큰 꼴(원격 최신) = BACKUP_SECRET_BLOCKED(건수) · 커밋 0', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport first = await run();
      db.execute(
        'INSERT INTO read_model_push(table_name, last_pushed_key, last_ok_at, row_version, status) '
        "VALUES ('x', ?, NULL, 0, 'OK')",
        <Object?>['ghp_${'a' * 36}'],
      );
      clock.at = _t1.add(const Duration(minutes: 3));
      final BackupNowResult r = await backupNow();
      expect(r.push!.inSync, isTrue);
      expect(r.push!.snapshotReject, BackupRemoteCodes.secretBlocked);
      expect(r.push!.secretFindings, greaterThan(0));
      expect(r.push!.secretPlaces.single.table, 'read_model_push');
      expect(r.push!.committed, isFalse);
      expect(remote.commits, 1);
      expect(await restoreReject(first.snapshotName!), isNull);
    });

    test('🔴 지점에만 있는 금고 값(원격 최신) = BACKUP_SECRET_BLOCKED · 커밋 0', () async {
      stampAndArchive('2026-11-02');
      await run();
      const String secret = 'vault-only-value-7f3a9c1e5b2d8046';
      vault = MemorySecretVault(<String, String>{
        'github.archive_token': secret,
      });
      db.execute(
        'INSERT INTO read_model_push(table_name, last_pushed_key, last_ok_at, row_version, status) '
        "VALUES ('y', ?, NULL, 0, 'OK')",
        <Object?>[secret],
      );
      clock.at = _t1.add(const Duration(minutes: 4));
      final BackupNowResult r = await backupNow();
      expect(r.push!.snapshotReject, BackupRemoteCodes.secretBlocked);
      expect(r.push!.secretFindings, greaterThan(0));
      expect(r.push!.toString(), isNot(contains(secret)));
      expect(remote.commits, 1);
    });

    test('지점을 못 만들면 원격 0(스탬프 없음 · 아카이브가 정본보다 뒤)', () async {
      final BackupNowResult none = await backupNow();
      expect(none.take.snapshot, isNull);
      expect(none.take.rejectCode, isNotNull);
      expect(none.push, isNull);
      expect(none.pushFailed, isFalse);
      stampAndArchive('2026-11-02');
      clock.at = _t2;
      LedgerHashStamper(db, clock: clock).stampThrough('2026-11-04');
      final BackupNowResult behind = await backupNow();
      expect(behind.take.rejectCode, BackupResultCodes.rollback);
      expect(behind.push, isNull);
      expect(remote.reads, 0);
      expect(leaseCalls, 0);
    });

    test(
      '전송 실패 · 원격 체크포인트 꼴 틀림 = pushFailed(던지지 않음) · 지점은 이 폰에 · sync_state 0',
      () async {
        stampAndArchive('2026-11-02');
        remote.failCommit = true;
        final BackupNowResult r = await backupNow();
        expect(r.pushFailed, isTrue);
        expect(r.push, isNull);
        expect(r.take.snapshot!.file.existsSync(), isTrue);
        expect(github(), isEmpty);
        expect(remote.commits, 0);
        remote.failCommit = false;
        remote.files['archive/checkpoint.json'] = _b('{"x":1}\n');
        clock.at = _t1.add(const Duration(minutes: 1));
        final BackupNowResult bad = await backupNow();
        expect(bad.pushFailed, isTrue);
        expect(bad.take.snapshot, isNotNull);
      },
    );

    test('모의 원장에 지점 = ArgumentError', () async {
      stampAndArchive('2026-11-02');
      final LedgerSnapshot p = (await backupNow(upload: false)).take.snapshot!;
      await expectLater(
        ArchiveRemoteSyncJob(
          db,
          clock: clock,
          root: root.path,
          mode: RunMode.simInternal,
          remote: remote,
          vault: vault,
          derivedResyncDailyCap: 1,
        ).run(
          deviceId: _dev,
          epoch: _epoch,
          lease: () async => LeaseVerdict.valid,
          backupUpload: true,
          staging: staging,
          scratch: scratch,
          point: p,
        ),
        throwsArgumentError,
      );
    });
  });

  group('🆕 R353 바깥 지점 기록(remote_point.json)', () {
    test('일일 커밋이 실은 지점 = 기록 · 같은 매니페스트가 이미 있음 = 이름만 기록(싣지 않음)', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport a = await run(keep: backupDir());
      final String name = backupSnapshotNameOf(_t1);
      expect(a.snapshotName, name);
      expect(a.remotePoint, name);
      expect(remoteBackupPointOf(backupDir()), name);
      // 같은 원격 내용을 다른 폴더 기록으로 다시 — 이미 있음 = 싣지 않고 이름만.
      final _Remote first = remote;
      remote = _Remote();
      for (final MapEntry<String, Uint8List> e in first.files.entries) {
        if (e.key.startsWith('backup/')) remote.files[e.key] = e.value;
      }
      db.execute("DELETE FROM sync_state WHERE target = 'GITHUB'");
      final Directory other = Directory('${dir.path}/backup2');
      final ArchivePushReport b = await run(keep: other);
      expect(b.snapshotName, isNull);
      expect(b.remotePoint, name);
      expect(remote.messages.single, isNot(contains('backup')));
      expect(remoteBackupPointOf(other), name);
    });

    test('지점이 못 실림(꺼짐 · 충돌 · 시크릿) · 원격 최신(지점 없는 깨어남) · 건너뜀 = 기록 0', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport off = await run(upload: false, keep: backupDir());
      expect(off.remotePoint, isNull);
      expect(remoteBackupPointOf(backupDir()), isNull);
      final ArchivePushReport again = await run(keep: backupDir());
      expect(again.inSync, isTrue);
      expect(again.remotePoint, isNull);
      expect(remoteBackupPointOf(backupDir()), isNull);
      final ArchivePushReport none = await run(device: null, keep: backupDir());
      expect(none.remotePoint, isNull);
      expect(
        File('${backupDir().path}/$kRemotePointFile').existsSync(),
        isFalse,
      );
    });

    test('«지금 백업» = 백업 폴더에 기록(원격 최신 · 지점만 커밋) · 더 옛 이름은 덮지 않음', () async {
      stampAndArchive('2026-11-02');
      await run();
      clock.at = _t1.add(const Duration(minutes: 5));
      final BackupNowResult r = await backupNow();
      final String name = backupSnapshotNameOf(clock.at);
      expect(r.push!.remotePoint, name);
      expect(remoteBackupPointOf(backupDir()), name);
      expect(
        recordRemoteBackupPoint(backupDir(), backupSnapshotNameOf(_t1)),
        isFalse,
      );
      expect(remoteBackupPointOf(backupDir()), name);
    });

    test('🔴 기록 쓰기 실패(폴더 자리에 파일) = 보고 · 커밋 그대로(던지지 않음)', () async {
      stampAndArchive('2026-11-02');
      final File blocker = File('${dir.path}/blocked')..writeAsStringSync('x');
      final ArchivePushReport r = await run(keep: Directory(blocker.path));
      expect(r.committed, isTrue);
      expect(r.remotePoint, backupSnapshotNameOf(_t1));
      expect(github().single['status'], 'OK');
      expect(blocker.readAsStringSync(), 'x');
    });
  });

  group('🆕 R497(미결 728) 올라갔는데 답만 못 받은 지점', () {
    /// 11-02 를 올렸는데 답을 못 받았다 → 올라간 지점 이름.
    Future<String> loseAnswer() async {
      stampAndArchive('2026-11-02');
      remote.loseAnswer = true;
      await expectLater(
        run(keep: backupDir()),
        throwsA(isA<SocketException>()),
      );
      remote.loseAnswer = false;
      expect(remote.commits, 1);
      expect(remoteBackupPointOf(backupDir()), isNull);
      clock.at = _t1.add(const Duration(hours: 3));
      leaseCalls = 0;
      return backupSnapshotNameOf(_t1);
    }

    test(
      '🔴 다음 깨어남이 바깥에서 찾아 적는다 · 커밋 0 · 리스 묻지 않음 · 적은 뒤에는 다시 찾지 않는다',
      () async {
        final String name = await loseAnswer();
        final ArchivePushReport r = await run(keep: backupDir());
        expect(r.inSync, isTrue);
        expect(r.remotePoint, name);
        expect(r.snapshotName, isNull);
        expect(remoteBackupPointOf(backupDir()), name);
        expect(remote.commits, 1);
        expect(leaseCalls, 0);
        expect(await restoreReject(name), isNull, reason: '적은 지점은 되살아난다');

        final int lists = remote.lists;
        final int reads = remote.reads;
        final ArchivePushReport again = await run(keep: backupDir());
        expect(again.inSync, isTrue);
        expect(again.remotePoint, isNull);
        expect(remote.lists, lists);
        expect(remote.reads, reads + 1, reason: '체크포인트만 읽는다');
      },
    );

    for (final (String why, void Function(_Remote r, String name) spoil)
        in <(String, void Function(_Remote, String))>[
          (
            '스냅숏 파일이 없다',
            (_Remote r, String n) =>
                r.files.remove(backupRemoteSnapshotPath(n)),
          ),
          (
            '매니페스트가 없다',
            (_Remote r, String n) =>
                r.files.remove(backupRemoteManifestPath(n)),
          ),
          (
            '매니페스트를 읽을 수 없다',
            (_Remote r, String n) =>
                r.files[backupRemoteManifestPath(n)] = _b('{"x":1}\n'),
          ),
          (
            '매니페스트가 글자가 아니다',
            (_Remote r, String n) => r.files[backupRemoteManifestPath(n)] =
                Uint8List.fromList(<int>[0xff, 0xfe]),
          ),
          (
            '스냅숏이 매니페스트와 다르다(sha)',
            (_Remote r, String n) =>
                r.files[backupRemoteSnapshotPath(n)] = _b('반쪽'),
          ),
          (
            '이름이 지금보다 뒤다(앞서간 시계)',
            (_Remote r, String n) {
              final String ahead = backupSnapshotNameOf(
                _t1.add(const Duration(days: 30)),
              );
              r.files[backupRemoteSnapshotPath(ahead)] = r.files.remove(
                backupRemoteSnapshotPath(n),
              )!;
              r.files[backupRemoteManifestPath(ahead)] = r.files.remove(
                backupRemoteManifestPath(n),
              )!;
            },
          ),
        ]) {
      test('🔴 $why = 적지 않는다(보고 = 원격 최신 그대로)', () async {
        final String name = await loseAnswer();
        spoil(remote, name);
        final ArchivePushReport r = await run(keep: backupDir());
        expect(r.inSync, isTrue);
        expect(r.remotePoint, isNull);
        expect(remoteBackupPointOf(backupDir()), isNull);
      });
    }

    test('🔴 바깥의 가장 새 지점이 옛것이면(그 뒤 아카이브만 올라감) 새것이라고 적지 않는다', () async {
      stampAndArchive('2026-11-02');
      final ArchivePushReport old = await run(keep: backupDir());
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      expect(
        (await run(upload: false, keep: backupDir())).pushedDays,
        isNotEmpty,
      );
      // 올리기를 다시 켰다 — 바깥 체크포인트는 11-04 인데 지점은 11-02 것뿐이다.
      final ArchivePushReport r = await run(keep: backupDir());
      expect(r.inSync, isTrue);
      expect(r.remotePoint, isNull);
      expect(remoteBackupPointOf(backupDir()), old.snapshotName);
      // 기록이 없는 폰도 짝이 아닌 지점은 적지 않는다.
      final Directory blank = Directory('${dir.path}/blank');
      expect((await run(keep: blank)).remotePoint, isNull);
      expect(remoteBackupPointOf(blank), isNull);
    });

    test('바깥 목록을 못 읽으면 적지 않고 보고도 그대로다(던지지 않음) → 다음 깨어남에 적는다', () async {
      final String name = await loseAnswer();
      remote.failList = true;
      final ArchivePushReport r = await run(keep: backupDir());
      expect(r.inSync, isTrue);
      expect(r.remotePoint, isNull);
      expect(github().single['status'], 'OK');
      expect(remoteBackupPointOf(backupDir()), isNull);
      remote.failList = false;
      expect((await run(keep: backupDir())).remotePoint, name);
      expect(remoteBackupPointOf(backupDir()), name);
    });

    test('올리기 꺼짐 · 적을 폴더 없음 = 찾지 않는다', () async {
      await loseAnswer();
      expect((await run(upload: false, keep: backupDir())).remotePoint, isNull);
      expect((await run()).remotePoint, isNull);
      expect(remote.lists, 0);
      expect(remoteBackupPointOf(backupDir()), isNull);
    });
  });

  group('🆕 R353 backupUploadStepOf(368 ⓐ · Z8)', () {
    test('실제 흐름 — 올림 · 이미 있음 · 충돌 · 미룸 · 꺼짐 · 전송 실패 · 지점 거부', () async {
      Future<BackupUploadStep?> step({
        LeaseVerdict lease = LeaseVerdict.valid,
        bool? upload = true,
      }) async => backupUploadStepOf(
        await backupNow(lease: lease, upload: upload),
        backupUpload: upload,
      );
      expect(await step(), isNull, reason: '스탬프 0 = 지점 거부');
      stampAndArchive('2026-11-02');
      expect(await step(), BackupUploadStep.uploaded);
      clock.at = _t1.add(const Duration(minutes: 1));
      expect(
        await step(lease: LeaseVerdict.unknown),
        BackupUploadStep.deferred,
      );
      clock.at = _t1.add(const Duration(minutes: 2));
      remote.files[backupRemoteManifestPath(backupSnapshotNameOf(clock.at))] =
          _b('{"other":true}\n');
      expect(await step(), BackupUploadStep.remoteConflict);
      clock.at = _t1.add(const Duration(minutes: 3));
      expect(await step(upload: false), BackupUploadStep.off);
      clock.at = _t1.add(const Duration(minutes: 4));
      expect(await step(upload: null), BackupUploadStep.off);
      clock.at = _t1.add(const Duration(minutes: 5));
      remote.failCommit = true;
      expect(await step(), BackupUploadStep.failed);
    });

    test(
      '보고 갈래 표(지점 있음) — 꺼짐 먼저 · 시크릿 · 건너뜀 · 미룸 · 바깥에 있음 · 사전 셋 · 그 밖 = 못 올림',
      () async {
        stampAndArchive('2026-11-02');
        final SnapshotTakeResult take = (await backupNow()).take;
        BackupUploadStep? of(
          ArchivePushReport? p, {
          bool failed = false,
          bool? upload = true,
        }) => backupUploadStepOf((
          take: take,
          push: p,
          pushFailed: failed,
        ), backupUpload: upload);
        const ArchivePushReport ok = ArchivePushReport(remotePoint: 'bk_x');
        expect(of(ok, upload: false), BackupUploadStep.off);
        expect(of(null, failed: true, upload: false), BackupUploadStep.off);
        expect(of(null, failed: true), BackupUploadStep.failed);
        expect(of(null), BackupUploadStep.failed);
        expect(
          of(const ArchivePushReport(skipped: ArchivePushSkip.secretBlocked)),
          BackupUploadStep.secretBlocked,
        );
        for (final ArchivePushSkip s in ArchivePushSkip.values) {
          if (s == ArchivePushSkip.secretBlocked) continue;
          expect(
            of(ArchivePushReport(skipped: s, remotePoint: 'bk_x')),
            BackupUploadStep.failed,
            reason: s.name,
          );
        }
        expect(
          of(
            const ArchivePushReport(
              hold: DerivedHoldReason.leaseNotValid,
              remotePoint: 'bk_x',
            ),
          ),
          BackupUploadStep.deferred,
        );
        expect(of(ok), BackupUploadStep.uploaded);
        final Map<String, BackupUploadStep> byCode = <String, BackupUploadStep>{
          BackupRemoteCodes.uploadOff: BackupUploadStep.off,
          BackupRemoteCodes.tooLarge: BackupUploadStep.tooLarge,
          BackupRemoteCodes.secretBlocked: BackupUploadStep.secretBlocked,
          BackupRemoteCodes.remoteConflict: BackupUploadStep.remoteConflict,
          BackupResultCodes.rollback: BackupUploadStep.failed,
          BackupRemoteCodes.unreadable: BackupUploadStep.failed,
          BackupRemoteCodes.shaMismatch: BackupUploadStep.failed,
        };
        for (final MapEntry<String, BackupUploadStep> e in byCode.entries) {
          expect(
            of(ArchivePushReport(snapshotReject: e.key)),
            e.value,
            reason: e.key,
          );
        }
        expect(
          of(const ArchivePushReport(inSync: true)),
          BackupUploadStep.failed,
          reason: '바깥에 있다는 확인 0 = 못 올림',
        );
      },
    );
  });

  group('🆕 R356 REBASED 원격 바로잡기(01 §8 미결 366)', () {
    const String gone = 'archive/2026/2026-11-02/decision_log.jsonl';
    const String moved = 'archive/2026/2026-11-04/decision_log.jsonl';
    late _Replacing gh;
    setUp(() => gh = _Replacing());

    LedgerArchiveWriter writer() => LedgerArchiveWriter(
      db,
      root: root.path,
      mode: RunMode.live,
      clock: clock,
      writerDeviceId: _dev,
      operatorEpoch: _epoch,
    );

    /// 11-04 까지 스탬프 · 로컬 아카이브 → [to] 에 처음부터 올림(옛 체인 · 11-02 에 decision_log 있음).
    Future<void> pushedOldChain(_Remote to) async {
      clock.at = _t2;
      stampAndArchive('2026-11-04');
      final ArchivePushReport first = await run(to: to);
      expect(first.relation, DerivedRelation.empty);
      expect(to.files.containsKey(gone), isTrue);
      expect(to.files.containsKey(moved), isFalse);
    }

    /// 🔴 실제 정정 — 결정 D-1 이 11-02 → 11-04 로 옮겨감 → 무결성 깨짐 → 새 기준점(개입 세션 · 11-02 부터 다시 스탬프).
    void correctAndBaseline() {
      db.execute(
        "UPDATE decision_log SET created_at = '2026-11-04T05:00:00Z' WHERE decision_id = 'D-1'",
      );
      expect(LedgerIntegrityCheck(db, clock: clock).run().verdict.ok, isFalse);
      seedExecutableSession(
        db,
        'x5:li-base:1',
        nowUtc: clock.at,
        journalId: 'dec-x5',
      );
      final BaselineResult b =
          SqliteLedgerRepairStore(
            db,
            trusted: _Trusted(clock.at),
          ).applyBaseline(
            repairId: 'rp-base',
            sessionId: 'x5:li-base:1',
            originCode: OriginCodes.chainBroken,
            clearedBy: 'operator',
          );
      expect(b.applied, isTrue);
    }

    /// 로컬 재생성(`DailyArchiveJob` REBASED 갈래와 같은 차례 — [record] = 그 기록까지 · 하루 상한 셈).
    void regenerateLocal({bool record = false}) {
      final SqliteDerivedSyncStore store = SqliteDerivedSyncStore(db);
      final DerivedView view = store.archiveView(
        writer(),
        operatorEpoch: _epoch,
      );
      expect(view.relation, DerivedRelation.rebased);
      final LedgerArchiveReport rep = writer().regenerateFrom('2026-11-02');
      expect(rep.filesDeleted, <String>[gone]);
      if (record) {
        store.recordArchiveResync(
          DerivedTarget.github,
          view,
          fromDate: '2026-11-02',
          days: rep.days.length,
          chainHash: rep.checkpoint!.chainHash,
          atUtc: clock.at,
        );
      }
    }

    /// 원격 파일만으로 다시 센 그 날 day_hash.
    String remoteDayHash(_Remote to, String day) {
      final String dir = archiveDayDir('archive', day);
      return dayHashFromArchive(<String, String>{
        for (final MapEntry<String, Uint8List> e in to.files.entries)
          if (e.key.startsWith('$dir/') && e.key.endsWith('.jsonl'))
            e.key.substring(dir.length + 1).replaceAll('.jsonl', ''): utf8
                .decode(e.value),
      });
    }

    int resyncRows() =>
        db
                .select(
                  "SELECT COUNT(*) AS n FROM ledger_repair WHERE direction = 'DERIVED_RESYNC'",
                )
                .single['n']
            as int;

    test('🔴 정정 → 새 기준점 → 로컬 재생성 → 원격 = 첫 날부터 다시 + 남는 옛 표 파일 지움 한 커밋 · 원격 파일 day_hash = 스탬프 · '
        '체크포인트 = 로컬 · 새 폰 복원 통과 · OK · 재생성 기록 한 행 · 다시 돌면 원격 최신', () async {
      await pushedOldChain(gh);
      expect(gh.commits, 1);
      // 표 아닌 파일(손으로 둔 메모 등)은 지우지 않는다 — 로컬 `regenerateFrom` 과 같은 줄(`.jsonl` 만).
      const String note = 'archive/2026/2026-11-02/README.md';
      gh.files[note] = _b('손으로 둔 메모');
      correctAndBaseline();
      regenerateLocal();
      clock.at = _t2.add(const Duration(hours: 1));
      leaseCalls = 0;
      final ArchivePushReport r = await run(to: gh, keep: backupDir());
      expect(r.relation, DerivedRelation.rebased);
      expect(r.skipped, isNull);
      expect(r.hold, isNull);
      expect(r.pushedDays, <String>['2026-11-02', '2026-11-03', '2026-11-04']);
      expect(r.removed, <String>[gone]);
      expect(r.snapshotName, isNotNull);
      expect(r.remotePoint, r.snapshotName);
      expect(leaseCalls, 1);
      // 한 커밋 = 날 + 체크포인트 + 스냅숏 + 지우기.
      expect(gh.commits, 2);
      expect(gh.removesMade, <Set<String>>[
        <String>{gone},
      ]);
      expect(gh.messages.last, contains('rebased − 1'));
      expect(gh.commitsMade.last.keys, contains(moved));
      expect(gh.commitsMade.last.keys, contains('archive/checkpoint.json'));
      expect(gh.files.containsKey(gone), isFalse);
      expect(gh.files.containsKey(note), isTrue);
      expect(gh.files[moved], File('${root.path}/$moved').readAsBytesSync());
      // 🔴 원격 파일만으로 다시 센 day_hash = 지금 스탬프(날마다).
      for (final Row s in db.select(
        'SELECT authored_date, day_hash FROM ledger_daily_hash ORDER BY authored_date',
      )) {
        expect(
          remoteDayHash(gh, s['authored_date'] as String),
          s['day_hash'],
          reason: s['authored_date'] as String,
        );
      }
      expect(
        utf8.decode(gh.files['archive/checkpoint.json']!),
        local('archive/checkpoint.json'),
      );
      expect(github().single['status'], 'OK');
      expect(github().single['last_ok_at'], clock.at.toIso8601String());
      expect(resyncRows(), 1);
      expect(
        db
            .select(
              'SELECT d.recomputed_from, d.target_json FROM ledger_repair r '
              "JOIN ledger_repair_detail d USING (repair_id) WHERE r.direction = 'DERIVED_RESYNC'",
            )
            .map((Row x) => (x['recomputed_from'], x['target_json'])),
        <(Object?, Object?)>[
          ('2026-11-02', '{"kind":"ARCHIVE_DAYS","count":3}'),
        ],
      );
      // 🔴 새 폰 = 마지막 커밋 스냅숏 + 원격 체크포인트 = 복원 통과.
      remote = gh;
      expect(await restoreReject(r.snapshotName!), isNull);
      // 다시 돌면 = 원격 최신(커밋 · 지우기 · 기록 0 더).
      final ArchivePushReport again = await run(to: gh);
      expect(again.relation, DerivedRelation.inSync);
      expect(again.inSync, isTrue);
      expect(gh.commits, 2);
      expect(resyncRows(), 1);
    });

    test(
      '지울 옛 파일이 있는데 지우기 없는 원격 = 건너뜀(닫힌 쪽) · 커밋 0 · OK 시각 그대로 · 기록 0',
      () async {
        await pushedOldChain(remote);
        final Object? okBefore = github().single['last_ok_at'];
        correctAndBaseline();
        regenerateLocal();
        clock.at = _t2.add(const Duration(hours: 1));
        final ArchivePushReport r = await run();
        expect(r.relation, DerivedRelation.rebased);
        expect(r.skipped, ArchivePushSkip.rebased);
        expect(r.removed, isEmpty);
        expect(remote.commits, 1);
        expect(remote.files.containsKey(gone), isTrue);
        expect(github().single['last_ok_at'], okBefore);
        expect(resyncRows(), 0);
        expect(
          Directory('${staging.path}/$kArchiveSnapshotSlot').existsSync(),
          isFalse,
          reason: '스냅숏 칸을 만들기 전에 건너뛴다',
        );
      },
    );

    test('로컬이 아직 옛 체인(재생성 전) = 건너뜀 · 리스 · 목록 · 커밋 0', () async {
      await pushedOldChain(gh);
      correctAndBaseline();
      leaseCalls = 0;
      final int reads = gh.reads;
      final ArchivePushReport r = await run(to: gh);
      expect(r.relation, DerivedRelation.rebased);
      expect(r.skipped, ArchivePushSkip.rebased);
      expect(leaseCalls, 0);
      expect(gh.reads, reads + 1, reason: '원격 체크포인트 한 번만');
      expect(gh.commits, 1);
      expect(resyncRows(), 0);
    });

    test('리스 아님 = 미룸 · 로컬을 다시 쓴 날(하루 상한 1) = 미룸 DAILY_CAP → 다음 날 바로잡음 · 기록 = 같은 id 한 행', () async {
      await pushedOldChain(gh);
      correctAndBaseline();
      regenerateLocal(record: true);
      expect(resyncRows(), 1);
      final ArchivePushReport notValid = await run(
        to: gh,
        lease: LeaseVerdict.unknown,
      );
      expect(notValid.hold, DerivedHoldReason.leaseNotValid);
      final ArchivePushReport capped = await run(to: gh);
      expect(capped.relation, DerivedRelation.rebased);
      expect(capped.hold, DerivedHoldReason.dailyCap);
      expect(gh.commits, 1);
      expect(gh.files.containsKey(gone), isTrue);
      // 다음 날(한국 11-06) = 상한 새로 · 바로잡음 · 로컬 재생성과 같은 첫 날 · 체인 = 같은 id(INSERT OR IGNORE).
      clock.at = _t2.add(const Duration(days: 1));
      final ArchivePushReport next = await run(to: gh);
      expect(next.removed, <String>[gone]);
      expect(gh.commits, 2);
      expect(gh.files.containsKey(gone), isFalse);
      expect(resyncRows(), 1);
      expect(github().single['last_ok_at'], clock.at.toIso8601String());
    });

    test('커밋 실패 = 던짐 · OK · 기록 0 · 원격 그대로 → 다시 하면 바로잡음 · 목록 실패 = 던짐', () async {
      await pushedOldChain(gh);
      final Object? okBefore = github().single['last_ok_at'];
      correctAndBaseline();
      regenerateLocal();
      clock.at = _t2.add(const Duration(hours: 1));
      gh.failList = true;
      await expectLater(run(to: gh), throwsA(isA<SocketException>()));
      gh
        ..failList = false
        ..failCommit = true;
      await expectLater(run(to: gh), throwsA(isA<SocketException>()));
      expect(gh.commits, 1);
      expect(gh.files.containsKey(gone), isTrue);
      expect(github().single['last_ok_at'], okBefore);
      expect(resyncRows(), 0);
      expect(
        Directory('${staging.path}/$kArchiveSnapshotSlot').existsSync(),
        isFalse,
      );
      gh.failCommit = false;
      final ArchivePushReport r = await run(to: gh);
      expect(r.removed, <String>[gone]);
      expect(gh.files.containsKey(gone), isFalse);
      expect(resyncRows(), 1);
    });
  });

  group('실패 · 칸', () {
    test('커밋 실패 = 던짐 · sync_state 0 · 스냅숏 칸 지움 → 다시 하면 올라감', () async {
      stampAndArchive('2026-11-02');
      remote.failCommit = true;
      await expectLater(run(), throwsA(isA<SocketException>()));
      expect(github(), isEmpty);
      expect(
        Directory('${staging.path}/$kArchiveSnapshotSlot').existsSync(),
        isFalse,
      );
      remote.failCommit = false;
      clock.at = _t1.add(const Duration(minutes: 1));
      final ArchivePushReport r = await run();
      expect(r.pushedDays, <String>['2026-11-02']);
      expect(github().single['status'], 'OK');
    });

    test('스냅숏 칸 = 돌기 전 찌꺼기(이번 이름이어도) 비움 · 칸 밖(같은 폴더의 다른 파일)은 그대로', () async {
      stampAndArchive('2026-11-02');
      final Directory slot = Directory('${staging.path}/$kArchiveSnapshotSlot')
        ..createSync(recursive: true);
      final File junk = File(
        '${slot.path}/${backupSnapshotNameOf(_t1)}.manifest.json',
      )..writeAsStringSync('old');
      final File keep = File('${staging.path}/bk_20261101T0000Z.sqlite')
        ..writeAsStringSync('keep');
      final ArchivePushReport r = await run();
      expect(r.snapshotName, backupSnapshotNameOf(_t1));
      expect(r.snapshotReject, isNull);
      expect(junk.existsSync(), isFalse);
      expect(slot.existsSync(), isFalse);
      expect(keep.readAsStringSync(), 'keep');
    });

    test('하루 상한 1 미만 = ArgumentError', () {
      expect(
        () => ArchiveRemoteSyncJob(
          db,
          clock: clock,
          root: root.path,
          mode: RunMode.live,
          remote: remote,
          vault: vault,
          derivedResyncDailyCap: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
