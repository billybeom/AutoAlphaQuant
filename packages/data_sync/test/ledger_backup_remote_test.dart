// R330 D9a — X1 원장 백업 바깥 올리기 · 받기(원격 무관 몫 · SPEC v2.48 04 §3-1 v2.45 ⑧ · 02 §4 backup_upload).
//
// 🔵 잡는 것: ① 올리기 차례 = 설정 → 리스 → FORK · 봉인 → 로컬 sha → 크기 → 시크릿 스캔 → 원격 같은 이름(같음 = 멱등 · 다름 = 거부)
//    → 한 커밋(스냅숏 + 매니페스트) · 거부 = 원격을 부르지 않는다(설정 · 리스 · 파생 · 로컬 몫)
//    ② 실패한 커밋 = 원격 그대로 · 다시 하면 올라간다 ③ 원격 목록 = 백업 꼴 이름 ∧ 두 파일 다 · 새것부터
//    ④ 원격 체크포인트 = 없음 null · 꼴 틀림 = 던짐 ⑤ 받기 = sha 가 맞을 때만 받은 자리에 놓는다
//    ⑥ 옛 폰 → 원격 → 새 폰: 받은 지점 + 원격 체크포인트로 `restoreLiveLedger` 통과(체크포인트 없음 = RESTORE_ROLLBACK).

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
  int lists = 0;
  bool failCommit = false;

  int get commits => messages.length;

  @override
  Future<Uint8List?> read(String path) async {
    reads++;
    return files[path];
  }

  @override
  Future<List<String>> list(String dir) async {
    lists++;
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
  }
}

// 2026-11-04T21:30Z = 한국 11-05 06:30 — 11-04 까지 끝났다.
final DateTime _t0 = DateTime.utc(2026, 11, 4, 21, 30);
const String _name = 'bk_20261104T2130Z';

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  late Directory dir;
  late Directory root;
  late Directory backups;
  late Directory scratch;
  late Database db;
  late LedgerArchiveWriter writer;
  late LedgerSnapshot point;
  late _Remote remote;
  late MemorySecretVault vault;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_bkr_');
    root = Directory('${dir.path}/repo')..createSync();
    backups = Directory('${dir.path}/backup');
    scratch = Directory('${dir.path}/backup_scratch');
    final _Clock clock = _Clock(_t0);
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t0);
    loadLedgerGolden(db);
    LedgerHashStamper(db, clock: clock).stampThrough('2026-11-04');
    writer = LedgerArchiveWriter(
      db,
      root: root.path,
      mode: RunMode.live,
      clock: clock,
      writerDeviceId: 'dev-old',
      operatorEpoch: 0,
    );
    writer.archiveStamped();
    point = takeLedgerBackup(
      db,
      dir: backups,
      scratch: scratch,
      archive: writer.readCheckpoint(),
      deviceId: 'dev-old',
      operatorEpoch: 0,
      nowUtc: _t0,
    ).snapshot!;
    remote = _Remote();
    vault = MemorySecretVault(<String, String>{
      'kis.live.app_key': 'not-in-the-ledger-0123456789',
    });
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  Future<BackupUploadResult> upload({
    bool? enabled = true,
    LeaseVerdict lease = LeaseVerdict.valid,
    DerivedSyncStatus archiveStatus = DerivedSyncStatus.ok,
    LedgerSnapshot? of,
  }) => uploadLedgerBackup(
    of ?? point,
    remote: remote,
    vault: vault,
    uploadEnabled: enabled,
    lease: lease,
    archiveStatus: archiveStatus,
    scratch: scratch,
  );

  group('자리 · 글자', () {
    test('원격 경로 = backup/{이름}.sqlite · .manifest.json · 백업 꼴 이름만', () {
      expect(point.manifestFile.uri.pathSegments.last, '$_name.manifest.json');
      expect(backupRemoteSnapshotPath(_name), 'backup/$_name.sqlite');
      expect(backupRemoteManifestPath(_name), 'backup/$_name.manifest.json');
      expect(() => backupRemoteSnapshotPath('mig-1'), throwsArgumentError);
      expect(() => backupRemoteManifestPath('bk_x'), throwsArgumentError);
    });

    test('🔴 거부 글자 = 있는 글자 그대로 · 상한 = GitHub 100 MiB', () {
      expect(BackupRemoteCodes.leaseInvalid, kLeaseInvalidCode);
      expect(BackupRemoteCodes.archiveFork, AlertCodes.derivedFork);
      expect(BackupRemoteCodes.archiveSealed, DerivedSyncStatus.sealed.wire);
      expect(BackupRemoteCodes.unreadable, BackupResultCodes.unreadable);
      expect(BackupRemoteCodes.shaMismatch, X1RestoreResultCodes.shaMismatch);
      expect(kBackupRemoteMaxBytes, 104857600);
    });

    test('🆕 381 ⓐ(R353) 올리기 다섯 = 계약 BackupUploadResultCodes 전량(엔진 집합 = 계약 values)', () {
      expect(<String>{
        BackupRemoteCodes.uploadOff,
        BackupRemoteCodes.tooLarge,
        BackupRemoteCodes.secretBlocked,
        BackupRemoteCodes.remoteConflict,
        BackupRemoteCodes.remoteMissing,
      }, BackupUploadResultCodes.values);
      expect(
        <String>{
          BackupRemoteCodes.leaseInvalid,
          BackupRemoteCodes.archiveFork,
          BackupRemoteCodes.archiveSealed,
          BackupRemoteCodes.unreadable,
          BackupRemoteCodes.shaMismatch,
        }.intersection(BackupUploadResultCodes.values),
        isEmpty,
        reason: '나머지 다섯 = 있는 글자(새 등재 0)',
      );
    });
  });

  group('올리기', () {
    test('🔴 통과 = 한 커밋에 스냅숏 바이트 + 정규 매니페스트', () async {
      final BackupUploadResult r = await upload();
      expect(r.rejectCode, isNull);
      expect(r.outcome, BackupUploadOutcome.uploaded);
      expect(remote.commits, 1);
      expect(remote.files.keys.toSet(), <String>{
        'backup/$_name.sqlite',
        'backup/$_name.manifest.json',
      });
      expect(
        remote.files['backup/$_name.sqlite'],
        point.file.readAsBytesSync(),
      );
      expect(
        utf8.decode(remote.files['backup/$_name.manifest.json']!),
        point.manifestFile.readAsStringSync(),
      );
      expect(remote.messages.single, contains(_name));
      expect(remote.messages.single, contains('2026-11-04'));
    });

    test('🔴 같은 매니페스트가 이미 있다 = 멱등(커밋 0)', () async {
      await upload();
      final BackupUploadResult again = await upload();
      expect(again.outcome, BackupUploadOutcome.alreadyThere);
      expect(again.rejectCode, isNull);
      expect(remote.commits, 1);
    });

    test('🔴 같은 이름 · 다른 매니페스트 = 거부(덮지 않는다)', () async {
      final String other = point.manifest.toCanonicalJson().replaceFirst(
        '"operator_epoch":0',
        '"operator_epoch":1',
      );
      remote.files['backup/$_name.manifest.json'] = _b(other);
      final BackupUploadResult r = await upload();
      expect(r.rejectCode, BackupRemoteCodes.remoteConflict);
      expect(r.outcome, isNull);
      expect(remote.commits, 0);
      expect(utf8.decode(remote.files['backup/$_name.manifest.json']!), other);
      expect(remote.files.containsKey('backup/$_name.sqlite'), isFalse);
      // 길이도 다른 매니페스트(다른 기기가 쓴 것) — 같은 판정.
      remote.files['backup/$_name.manifest.json'] = _b(
        point.manifest.toCanonicalJson().replaceFirst(
          '"writer_device_id":"dev-old"',
          '"writer_device_id":"dev-another-phone"',
        ),
      );
      expect((await upload()).rejectCode, BackupRemoteCodes.remoteConflict);
      expect(remote.commits, 0);
      // 앞부분만 같은 매니페스트(잘린 것 · 뒤에 덧붙은 것) — 같은 판정(멱등으로 보지 않는다 · 던지지 않는다).
      final String mine = point.manifest.toCanonicalJson();
      for (final String cut in <String>[
        mine.substring(0, mine.length - 1),
        '$mine\n',
      ]) {
        remote.files['backup/$_name.manifest.json'] = _b(cut);
        expect(
          (await upload()).rejectCode,
          BackupRemoteCodes.remoteConflict,
          reason: cut.length.toString(),
        );
      }
      expect(remote.commits, 0);
    });

    test('🔴 설정이 참이 아니면(거짓 · 없음) 원격을 부르지 않는다 · 리스보다 먼저', () async {
      for (final bool? e in <bool?>[false, null]) {
        final BackupUploadResult r = await upload(
          enabled: e,
          lease: LeaseVerdict.invalid,
        );
        expect(r.rejectCode, BackupRemoteCodes.uploadOff, reason: '$e');
      }
      expect(remote.reads + remote.lists + remote.commits, 0);
    });

    test('🔴 리스 유효가 아니면(무효 · 모름) 거부 · FORK 보다 먼저', () async {
      for (final LeaseVerdict l in <LeaseVerdict>[
        LeaseVerdict.invalid,
        LeaseVerdict.unknown,
      ]) {
        final BackupUploadResult r = await upload(
          lease: l,
          archiveStatus: DerivedSyncStatus.fork,
        );
        expect(r.rejectCode, BackupRemoteCodes.leaseInvalid, reason: '$l');
      }
      expect(remote.reads + remote.commits, 0);
    });

    test('🔴 아카이브 FORK · 봉인 = 거부 · 밀림 · 실패는 올린다', () async {
      expect(
        (await upload(archiveStatus: DerivedSyncStatus.fork)).rejectCode,
        BackupRemoteCodes.archiveFork,
      );
      expect(
        (await upload(archiveStatus: DerivedSyncStatus.sealed)).rejectCode,
        BackupRemoteCodes.archiveSealed,
      );
      expect(remote.reads + remote.commits, 0);
      expect(
        (await upload(archiveStatus: DerivedSyncStatus.pushFailed)).outcome,
        BackupUploadOutcome.uploaded,
      );
      expect(
        (await upload(archiveStatus: DerivedSyncStatus.pushLag)).outcome,
        BackupUploadOutcome.alreadyThere,
      );
    });

    test('🔴 로컬 바이트가 매니페스트와 다르면 거부 · 원격 0', () async {
      point.file.writeAsBytesSync(<int>[0], mode: FileMode.append);
      final BackupUploadResult r = await upload();
      expect(r.rejectCode, BackupRemoteCodes.shaMismatch);
      expect(remote.reads + remote.commits, 0);
    });

    test('로컬 스냅숏 파일 없음 = 읽을 수 없음', () async {
      point.file.deleteSync();
      expect((await upload()).rejectCode, BackupRemoteCodes.unreadable);
      expect(remote.commits, 0);
    });

    test('🔴 시크릿 스캔 = 금고 값이 바이트에 있으면 막는다(건수만 · 원격 0)', () async {
      // 스키마 글자는 원장 파일 안(sqlite_master)에 있다 — 금고에 같은 값이 있다고 친다.
      vault = MemorySecretVault(<String, String>{
        'kis.live.app_key': 'ledger_daily_hash',
      });
      final BackupUploadResult r = await upload();
      expect(r.rejectCode, BackupRemoteCodes.secretBlocked);
      expect(r.secretFindings, greaterThan(0));
      expect(r.outcome, isNull);
      expect(remote.reads + remote.commits, 0);
    });

    test('🔴 시크릿 스캔 = 토큰 꼴(값 몰라도) · 매니페스트까지 본다', () {
      final String token = 'ghp_${'A' * 36}';
      // 해시 모집단 밖 표(알림) — 스탬프 · 체인은 그대로라 스냅숏은 만들어진다.
      db.execute(
        'INSERT INTO alert_event (alert_id, raised_at, code, level, source, dedupe_key) '
        "VALUES ('scan-1', '2026-11-04T00:00:00Z', 'X', 'P2', ?, 'scan-1')",
        <Object?>[token],
      );
      final LedgerSnapshot leaked = takeLedgerBackup(
        db,
        dir: backups,
        scratch: scratch,
        archive: writer.readCheckpoint(),
        deviceId: 'dev-old',
        operatorEpoch: 0,
        nowUtc: _t0.add(const Duration(minutes: 1)),
      ).snapshot!;
      final BackupRemoteFiles f = backupRemoteFilesOf(
        leaked,
        secretValues: const <String>[],
        scratch: scratch,
      );
      expect(f.rejectCode, BackupRemoteCodes.secretBlocked);
      expect(f.files, isNull);
      // 골든 원장 그대로 = 통과(스키마 · 표본 글자가 오탐하지 않는다).
      expect(
        backupRemoteFilesOf(
          point,
          secretValues: const <String>[],
          scratch: scratch,
        ).rejectCode,
        isNull,
      );
      // 매니페스트에만 있는 글자(만든 기기 id — 원장 바이트에는 없다)도 본다.
      // 토큰 행을 먼저 걷는다(남아 있으면 그 토큰 때문에 막혀 매니페스트 스캔을 증명하지 못한다).
      db.execute("DELETE FROM alert_event WHERE alert_id = 'scan-1'");
      final LedgerSnapshot byId = takeLedgerBackup(
        db,
        dir: backups,
        scratch: scratch,
        archive: writer.readCheckpoint(),
        deviceId: 'dev-only-in-manifest-77',
        operatorEpoch: 0,
        nowUtc: _t0.add(const Duration(minutes: 2)),
      ).snapshot!;
      expect(
        byId.file.readAsStringSync(encoding: latin1),
        isNot(contains('dev-only-in-manifest-77')),
      );
      expect(
        backupRemoteFilesOf(
          byId,
          secretValues: const <String>[],
          scratch: scratch,
        ).rejectCode,
        isNull,
        reason: '토큰 행을 걷은 판은 금고 값 없이 통과해야 한다',
      );
      expect(
        backupRemoteFilesOf(
          byId,
          secretValues: const <String>['dev-only-in-manifest-77'],
          scratch: scratch,
        ).rejectCode,
        BackupRemoteCodes.secretBlocked,
      );
    });

    test('🔴 🆕 R475 바이트가 «우연»이라 넘긴 숫자 값 = 칸으로 다시 본다 — 칸에서도 우연 = 통과 · 사본을 못 엶 = 막음', () {
      const String account = '87654321';
      LedgerSnapshot take(int minute) => takeLedgerBackup(
        db,
        dir: backups,
        scratch: scratch,
        archive: writer.readCheckpoint(),
        deviceId: 'dev-old',
        operatorEpoch: 0,
        nowUtc: _t0.add(Duration(minutes: minute)),
      ).snapshot!;
      BackupRemoteFiles of(LedgerSnapshot p, {Directory? copy}) =>
          backupRemoteFilesOf(
            p,
            secretValues: const <String>[account],
            scratch: copy ?? scratch,
          );
      db.execute(
        'INSERT INTO alert_event (alert_id, raised_at, code, level, source, dedupe_key) '
        "VALUES ('scan-2', '2026-11-04T00:00:00Z', 'X', 'P2', 's', ?)",
        <Object?>['ab${account}cd'],
      );
      final LedgerSnapshot chance = take(1);
      expect(of(chance).rejectCode, isNull);
      expect(of(chance).files, isNotNull);
      // 사본 자리가 폴더가 아니다(만들 수 없다) = 우연인지 확인하지 못했다 → 닫힌 쪽.
      final File notDir = File('${dir.path}/not_a_dir')..writeAsStringSync('x');
      final BackupRemoteFiles blind = of(chance, copy: Directory(notDir.path));
      expect(blind.rejectCode, BackupRemoteCodes.secretBlocked);
      expect(blind.secretFindings, greaterThan(0));
      expect(blind.secretPlaces, isEmpty);
      // 칸 하나가 통째로 계좌번호 = 막고 · 표 · 날(한국 날)을 남긴다.
      db.execute(
        "UPDATE alert_event SET dedupe_key = ? WHERE alert_id = 'scan-2'",
        <Object?>[account],
      );
      final BackupRemoteFiles real = of(take(2));
      expect(real.rejectCode, BackupRemoteCodes.secretBlocked);
      expect(real.secretPlaces, <SecretPlace>[
        (table: 'alert_event', day: '2026-11-04'),
      ]);
    });

    test('🔴 크기 = 상한까지 통과 · 넘으면 거부', () {
      final int n = point.file.lengthSync();
      expect(
        backupRemoteFilesOf(
          point,
          secretValues: const <String>[],
          scratch: scratch,
          maxBytes: n,
        ).files,
        isNotNull,
      );
      expect(
        backupRemoteFilesOf(
          point,
          secretValues: const <String>[],
          scratch: scratch,
          maxBytes: n - 1,
        ).rejectCode,
        BackupRemoteCodes.tooLarge,
      );
    });

    test('🔴 커밋 실패 = 던짐 · 원격 그대로 → 다시 하면 올라간다', () async {
      remote.failCommit = true;
      await expectLater(upload(), throwsA(isA<SocketException>()));
      expect(remote.files, isEmpty);
      remote.failCommit = false;
      expect((await upload()).outcome, BackupUploadOutcome.uploaded);
      expect(remote.commits, 1);
    });

    test('매니페스트 파일 이름이 백업 꼴이 아니면 = 부르는 쪽 실수(ArgumentError)', () async {
      final LedgerSnapshot mig =
          SqliteLedgerSnapshotter(db, deviceId: 'dev-old', operatorEpoch: 0)
              .take(
                backups,
                'mig-1',
                archive: writer.readCheckpoint(),
                scratch: scratch,
              )
              .snapshot!;
      await expectLater(upload(of: mig), throwsArgumentError);
      expect(remote.commits, 0);
    });
  });

  group('원격 목록 · 체크포인트', () {
    test('🔴 백업 꼴 이름 ∧ 두 파일 다 · 새것부터', () async {
      final Uint8List x = _b('x');
      remote.files
        ..['backup/bk_20261101T0000Z.sqlite'] = x
        ..['backup/bk_20261101T0000Z.manifest.json'] = x
        ..['backup/bk_20261103T0905Z.sqlite'] = x
        ..['backup/bk_20261103T0905Z.manifest.json'] = x
        ..['backup/bk_20261102T0000Z.manifest.json'] =
            x // 스냅숏 없음
        ..['backup/bk_20261105T0000Z.sqlite'] =
            x // 매니페스트 없음
        ..['backup/mig-1.sqlite'] = x
        ..['backup/mig-1.manifest.json'] = x
        ..['backup/old/bk_20261106T0000Z.manifest.json'] = x
        ..['archive/checkpoint.json'] = x;
      expect(await remoteBackupNamesOf(remote), <String>[
        'bk_20261103T0905Z',
        'bk_20261101T0000Z',
      ]);
      expect(await remoteBackupNamesOf(_Remote()), isEmpty);
    });

    test(
      '🔴 원격 체크포인트 = 실전 archive/checkpoint.json · 없음 null · 꼴 틀림 던짐',
      () async {
        expect(await remoteArchiveCheckpointOf(remote), isNull);
        final ArchiveCheckpoint cp = writer.readCheckpoint()!;
        remote.files['sim/checkpoint.json'] = _b(cp.toCanonicalJson());
        expect(await remoteArchiveCheckpointOf(remote), isNull);
        remote.files['archive/checkpoint.json'] = _b(cp.toCanonicalJson());
        expect(
          (await remoteArchiveCheckpointOf(remote))!.toCanonicalJson(),
          cp.toCanonicalJson(),
        );
        remote.files['archive/checkpoint.json'] = _b('{}\n');
        await expectLater(
          remoteArchiveCheckpointOf(remote),
          throwsA(isA<LedgerHashError>()),
        );
        remote.files['archive/checkpoint.json'] = Uint8List.fromList(<int>[
          0xff,
          0xfe,
        ]);
        await expectLater(
          remoteArchiveCheckpointOf(remote),
          throwsA(isA<LedgerHashError>()),
        );
      },
    );
  });

  group('받기', () {
    late Directory inbox;
    setUp(() => inbox = Directory('${dir.path}/restore_inbox'));

    List<String> ls() => inbox.existsSync()
        ? (<String>[
            for (final FileSystemEntity e in inbox.listSync())
              e.uri.pathSegments.last,
          ]..sort())
        : const <String>[];

    test('🔴 통과 = 받은 자리에 같은 바이트 · 정규 매니페스트(.partial 0)', () async {
      await upload();
      final RemoteBackupFetchResult r = await fetchRemoteBackup(
        remote,
        _name,
        inbox: inbox,
      );
      expect(r.rejectCode, isNull);
      expect(r.snapshot!.file.readAsBytesSync(), point.file.readAsBytesSync());
      expect(
        r.snapshot!.manifestFile.readAsStringSync(),
        point.manifestFile.readAsStringSync(),
      );
      expect(r.snapshot!.manifest.sha256, point.manifest.sha256);
      expect(ls(), <String>['$_name.manifest.json', '$_name.sqlite']);
      // 다시 받아도 같다(받은 자리 덮어쓰기 = 받은 자리 안에서만).
      expect(
        (await fetchRemoteBackup(remote, _name, inbox: inbox)).rejectCode,
        isNull,
      );
      expect(ls(), <String>['$_name.manifest.json', '$_name.sqlite']);
    });

    test('🔴 없음 · 못 읽음 · 바이트 바뀜 = 그 코드 · 받은 자리 0', () async {
      expect(
        (await fetchRemoteBackup(remote, _name, inbox: inbox)).rejectCode,
        BackupRemoteCodes.remoteMissing,
      );
      remote.files['backup/$_name.manifest.json'] = _b('{"x":1}\n');
      expect(
        (await fetchRemoteBackup(remote, _name, inbox: inbox)).rejectCode,
        BackupRemoteCodes.unreadable,
      );
      remote.files['backup/$_name.manifest.json'] = _b(
        point.manifest.toCanonicalJson(),
      );
      expect(
        (await fetchRemoteBackup(remote, _name, inbox: inbox)).rejectCode,
        BackupRemoteCodes.remoteMissing,
      );
      final Uint8List bad = Uint8List.fromList(point.file.readAsBytesSync());
      bad[bad.length - 1] ^= 0x01;
      remote.files['backup/$_name.sqlite'] = bad;
      expect(
        (await fetchRemoteBackup(remote, _name, inbox: inbox)).rejectCode,
        BackupRemoteCodes.shaMismatch,
      );
      expect(ls(), isEmpty);
      expect(
        () => fetchRemoteBackup(remote, 'mig-1', inbox: inbox),
        throwsArgumentError,
      );
    });

    test('🔴 옛 폰 → 원격 → 새 폰 = 받은 지점 + 원격 체크포인트로 복원 통과', () async {
      await upload();
      // 일일 아카이브 커밋이 실을 체크포인트(다음 조각) — 지금은 손으로 같은 커밋에 둔다.
      remote.files['archive/checkpoint.json'] = _b(
        writer.readCheckpoint()!.toCanonicalJson(),
      );
      final Directory phone = Directory('${dir.path}/new_phone')..createSync();
      final List<String> names = await remoteBackupNamesOf(remote);
      expect(names, <String>[_name]);
      final RemoteBackupFetchResult got = await fetchRemoteBackup(
        remote,
        names.first,
        inbox: Directory('${phone.path}/restore_inbox'),
      );
      // 체크포인트 없이(EMPTY) = 되돌림 거부(fail-closed).
      final LedgerRestoreResult none = restoreLiveLedger(
        got.snapshot!,
        ledgerDir: phone.path,
        archive: null,
        scratch: Directory('${phone.path}/scratch')..createSync(),
      );
      expect(none.rejectCode, BackupResultCodes.rollback);
      expect(
        File('${phone.path}/${LedgerFile.live.fileName}').existsSync(),
        isFalse,
      );
      final LedgerRestoreResult placed = restoreLiveLedger(
        got.snapshot!,
        ledgerDir: phone.path,
        archive: await remoteArchiveCheckpointOf(remote),
        scratch: Directory('${phone.path}/scratch'),
      );
      expect(placed.rejectCode, isNull);
      expect(
        File(placed.livePath!).readAsBytesSync(),
        point.file.readAsBytesSync(),
      );
    });
  });
}
