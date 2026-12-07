// 🆕 일일 아카이브 원격 커밋(D9c · 설계 13 §8 R337 · R330 D9c · E11n · 01 §6-7 · SPEC v2.48 04 §3-1 v2.45 ⑤ ⑧ · 06 M4-5 · M4-6).
// 로컬 몫(스탬프 → JSONL · `checkpoint.json`) = `DailyArchiveJob` · 이 파일 = 그 뒤 원격(비공개 아카이브 저장소)에 싣는 몫.
// Supabase 짝 = `SupabaseStampSyncJob`(같은 판정 · 같은 조치 함수).
//
// 🔵 차례(망 0 인 것 먼저) — ① 리스 없음(기기 id 없음 · epoch 0) = 아무것도 안 함 ② 지금 GITHUB 상태 FORK · 봉인 = 건너뜀
//    ③ 로컬 체크포인트 없음 = 건너뜀 ④ 원격 체크포인트 읽기(없음 = EMPTY · 꼴 틀림 = 던짐) ⑤ 관계(정본 ↔ 원격 · epoch 먼저) →
//    FORK = 기록 + P0 `DERIVED_FORK`(바뀐 때만) ⑥ REBASED = 건너뜀(원격 옛 파일을 지울 길이 포트에 없다 — 01 §8 미결 366)
//    ⑦ 원격이 로컬 체크포인트 날 이상 = 할 일 없음 → 원격 성공(OK) ⑧ 조치 = `derivedSyncActionOf`(리스 = 이때만 묻는다 · 하루 상한)
//    ⑨ 올릴 날 = 그 첫 날 ~ 로컬 체크포인트 날 — 날마다 로컬 파일로 다시 센 day_hash = 스탬프 · 체크포인트 체인 = 그 날 스탬프
//    (하나라도 어긋나면 올리지 않는다) ⑩ 시크릿 스캔(M4-6 — 바깥으로 나가는 것 전부 · 걸리면 건수만) ⑪ 실전 ∧ `backup_upload` 참 =
//    그날 스냅숏을 따로 둔 칸에 만들어 같은 커밋에(복원 «같음만» 판정이 원격 체크포인트를 본다 — R330 조사 ③) ⑫ **한 커밋**
//    (force 0 · 실패 = 던짐 · 로컬 0 → 다음에 다시 · BEHIND 로 이어 간다) ⑬ `sync_state` GITHUB = OK + `last_ok_at`(백업 나이 →
//    `BACKUP_STALE` 26h 의 원천 · FORK · SEALED 는 덮지 않는다).
// 🔴 스냅숏이 거부되면(크기 · 시크릿 · 원장 판정 · 같은 이름 다른 글자) 아카이브만 올리고 거부 코드를 보고한다 — 아카이브가 스냅숏에
//    묶여 멈추지 않게(R337 DC3). 스냅숏 칸 = [kArchiveSnapshotSlot] 하위 폴더 · 돌 때마다 비우고 끝나면 지운다(폰에 쌓이지 않는다 ·
//    보관 개수 = 발주자 199 ⓓ).
// 🔴 원격에 쓰는 것 = 덧붙이기 · 덮어쓰기만(같은 경로) — 지우기 0 · force 0(포트 `ArchiveRemote`).
// 🟡 앱 등록(잡 표 · 하트비트 · 저장소 이름 · 토큰) = 다음 조각(01 §8 미결 365 · R308 · R329 · R331 차례) — 지금 부르는 곳 0.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, RunMode, RunModeIsSim;
import 'package:sqlite3/sqlite3.dart';

import '../local/derived_sync_store.dart';
import '../local/ledger_archive_writer.dart';
import '../migration/ledger_backup_points.dart' show takeLedgerBackup;
import '../migration/ledger_backup_remote.dart';
import '../migration/ledger_snapshot.dart'
    show LedgerSnapshot, SnapshotTakeResult;
import '../security/secret_scan.dart' show SecretScanResult, scanForSecrets;

/// 그날 스냅숏을 만드는 칸 — 부르는 쪽이 준 폴더 아래 이 이름의 하위 폴더(돌 때마다 비우고 끝나면 지운다).
const String kArchiveSnapshotSlot = 'archive_daily_snapshot';

/// 원격 아카이브 커밋을 하지 않은 까닭.
enum ArchivePushSkip {
  /// 리스가 없다(기기 id 없음 · epoch 0).
  noLease('리스 없음'),

  /// GITHUB FORK(끈적 · 사람만 해제).
  fork('FORK'),

  /// 리스 봉인.
  sealed('봉인'),

  /// 로컬 체크포인트가 없다(일일 아카이브가 아직 안 돌았다).
  noCheckpoint('로컬 체크포인트 없음'),

  /// 원격이 새 기준점 전 기록이다(옛 파일 지우기 = 미결 366).
  rebased('REBASED 원격'),

  /// 로컬 파일 · 체크포인트가 스탬프와 다르다.
  localMismatch('로컬 불일치'),

  /// 시크릿 스캔에 걸렸다.
  secretBlocked('시크릿');

  const ArchivePushSkip(this.label);

  /// 보고 글자.
  final String label;
}

/// 한 번의 보고서(🔴 행 값 · 체인 · 비밀 0).
class ArchivePushReport {
  /// 만든다.
  const ArchivePushReport({
    this.skipped,
    this.relation,
    this.forkRaised = false,
    this.hold,
    this.inSync = false,
    this.pushedDays = const <String>[],
    this.snapshotName,
    this.snapshotReject,
    this.secretFindings = 0,
    this.mismatchDay,
  });

  /// 커밋하지 않은 까닭.
  final ArchivePushSkip? skipped;

  /// 원격 ↔ 정본 관계(판정 전 = null).
  final DerivedRelation? relation;

  /// 이번에 FORK 로 바뀌었나(P0 `DERIVED_FORK` 한 번).
  final bool forkRaised;

  /// 미룬 까닭(리스 · 하루 상한).
  final DerivedHoldReason? hold;

  /// 원격이 이미 로컬 체크포인트까지 있다(커밋 0 · 원격 성공으로 적음).
  final bool inSync;

  /// 이번 커밋에 실은 날(커밋했을 때만).
  final List<String> pushedDays;

  /// 이번 커밋에 실은 스냅숏 이름(없으면 null).
  final String? snapshotName;

  /// 스냅숏을 싣지 않은 까닭 코드(실전에서 커밋했는데 스냅숏이 없을 때 · 모의 = null).
  final String? snapshotReject;

  /// 시크릿 스캔 건수(값 0 — [ArchivePushSkip.secretBlocked] · 스냅숏 `BACKUP_SECRET_BLOCKED` 때).
  final int secretFindings;

  /// 어긋난 날([ArchivePushSkip.localMismatch] 때).
  final String? mismatchDay;

  /// 커밋했나.
  bool get committed => pushedDays.isNotEmpty;

  /// 낼 알림 코드.
  Set<String> get alerts => <String>{if (forkRaised) kDerivedForkAlertCode};

  @override
  String toString() {
    final String rel = relation?.wire ?? '-';
    if (skipped != null) {
      return 'ArchivePushReport(건너뜀 ${skipped!.label} · $rel'
          '${secretFindings == 0 ? '' : ' · $secretFindings건'})';
    }
    if (hold != null) return 'ArchivePushReport($rel · 미룸 ${hold!.wire})';
    if (inSync) return 'ArchivePushReport($rel · 원격 최신)';
    return 'ArchivePushReport($rel · 올림 ${pushedDays.length}'
        '${snapshotName == null ? '' : ' + 스냅숏'}'
        '${snapshotReject == null ? '' : ' · 스냅숏 $snapshotReject'})';
  }
}

/// 🆕 일일 아카이브 원격 커밋 일(D9c).
class ArchiveRemoteSyncJob {
  /// 만든다 — [root] = 로컬 아카이브 폴더(`DailyArchiveJob` 과 같은 값) · [derivedResyncDailyCap] = 하루 재생성 상한(운영 설정
  /// `migration.derived_resync_daily_cap` · 1 미만 = [ArgumentError]).
  ArchiveRemoteSyncJob(
    this._db, {
    required this.clock,
    required this.root,
    required this.mode,
    required this.remote,
    required this.vault,
    required int derivedResyncDailyCap,
  }) : dailyCap = derivedResyncDailyCap < 1
           ? throw ArgumentError.value(
               derivedResyncDailyCap,
               'derivedResyncDailyCap',
               '1 이상',
             )
           : derivedResyncDailyCap,
       _prefix = archivePrefix(sim: mode.isSim),
       _derived = SqliteDerivedSyncStore(_db);

  final Database _db;
  final SqliteDerivedSyncStore _derived;
  final String _prefix;

  /// 기기 시계.
  final Clock clock;

  /// 로컬 아카이브 폴더.
  final String root;

  /// 원장 모드(실전 = `archive/` · 모의 = `sim/`).
  final RunMode mode;

  /// 비공개 아카이브 저장소.
  final ArchiveRemote remote;

  /// 금고(시크릿 스캔의 정확 값).
  final SecretVault vault;

  /// 하루 재생성 상한.
  final int dailyCap;

  /// 한 번 돈다 — 이 기기 [deviceId] · 쥔 리스 [epoch] · [lease] = 리스 판정(올릴 것이 있을 때만 부른다) ·
  /// [backupUpload] = `OperationsConfig.backupUpload` · [staging] 아래 [kArchiveSnapshotSlot] = 스냅숏 칸 · [scratch] = 검증 사본 자리.
  ///
  /// 전송 실패 = 던진다(로컬 0 · 다음에 다시).
  Future<ArchivePushReport> run({
    required String? deviceId,
    required int epoch,
    required Future<LeaseVerdict> Function() lease,
    required bool? backupUpload,
    required Directory staging,
    required Directory scratch,
  }) async {
    if (deviceId == null || deviceId.isEmpty || epoch <= 0) {
      return const ArchivePushReport(skipped: ArchivePushSkip.noLease);
    }
    final DerivedSyncStatus current = _derived.statusOf(DerivedTarget.github);
    if (current == DerivedSyncStatus.fork) {
      return const ArchivePushReport(skipped: ArchivePushSkip.fork);
    }
    if (current == DerivedSyncStatus.sealed) {
      return const ArchivePushReport(skipped: ArchivePushSkip.sealed);
    }
    final ArchiveCheckpoint? local = LedgerArchiveWriter(
      _db,
      root: root,
      mode: mode,
      clock: clock,
      writerDeviceId: deviceId,
      operatorEpoch: epoch,
    ).readCheckpoint();
    if (local == null) {
      return const ArchivePushReport(skipped: ArchivePushSkip.noCheckpoint);
    }
    final ArchiveCheckpoint? there = await _remoteCheckpoint();
    final CanonChain canon = canonChainOf(_db, operatorEpoch: epoch);
    final DerivedStamp? derived = there == null
        ? null
        : DerivedStamp.fromCheckpoint(there);
    final DerivedView view = (
      canon: canon,
      derived: derived,
      relation: derivedRelationOf(canon, derived),
    );
    final DerivedRelation relation = view.relation;
    final DateTime now = clock.nowUtc();
    if (relation.forks) {
      return ArchivePushReport(
        skipped: ArchivePushSkip.fork,
        relation: relation,
        forkRaised: _derived.recordFork(DerivedTarget.github, view, now),
      );
    }
    if (relation == DerivedRelation.rebased) {
      return ArchivePushReport(
        skipped: ArchivePushSkip.rebased,
        relation: relation,
      );
    }
    if (there != null &&
        there.authoredDate.compareTo(local.authoredDate) >= 0) {
      _markOk(epoch, now);
      return ArchivePushReport(relation: relation, inSync: true);
    }
    final DerivedSyncAction action = derivedSyncActionOf(
      relation: relation,
      current: current,
      lease: await lease(),
      resyncsToday: _derived.archiveResyncsOn(kstDateText(now)),
      dailyCap: dailyCap,
      canon: canon,
      derived: derived,
    );
    final String fromDate;
    switch (action) {
      case DerivedHold(:final DerivedHoldReason reason):
        return ArchivePushReport(relation: relation, hold: reason);
      case DerivedNoop() || DerivedForkStop():
        throw StateError('원격 아카이브 조치가 아니다: $action');
      case DerivedResync(fromDate: final String d):
        fromDate = d;
    }
    final List<StoredDayStamp> days = <StoredDayStamp>[
      for (final StoredDayStamp s in canon.stamps)
        if (s.authoredDate.compareTo(fromDate) >= 0 &&
            s.authoredDate.compareTo(local.authoredDate) <= 0)
          s,
    ];
    if (days.isEmpty ||
        days.last.authoredDate != local.authoredDate ||
        days.last.chainHash != local.chainHash) {
      return ArchivePushReport(
        skipped: ArchivePushSkip.localMismatch,
        relation: relation,
        mismatchDay: local.authoredDate,
      );
    }
    final Map<String, Uint8List> files = <String, Uint8List>{};
    final StringBuffer outgoing = StringBuffer();
    for (final StoredDayStamp s in days) {
      final Map<String, Uint8List> byTable = _localDay(s.authoredDate);
      final String again;
      try {
        again = dayHashFromArchive(<String, String>{
          for (final MapEntry<String, Uint8List> e in byTable.entries)
            e.key: utf8.decode(e.value),
        });
      } on Object {
        return ArchivePushReport(
          skipped: ArchivePushSkip.localMismatch,
          relation: relation,
          mismatchDay: s.authoredDate,
        );
      }
      if (again != s.dayHash) {
        return ArchivePushReport(
          skipped: ArchivePushSkip.localMismatch,
          relation: relation,
          mismatchDay: s.authoredDate,
        );
      }
      for (final MapEntry<String, Uint8List> e in byTable.entries) {
        files[archiveTablePath(_prefix, s.authoredDate, e.key)] = e.value;
        outgoing
          ..write(utf8.decode(e.value))
          ..write('\n');
      }
    }
    final String checkpoint = local.toCanonicalJson();
    files[archiveCheckpointPath(_prefix)] = Uint8List.fromList(
      utf8.encode(checkpoint),
    );
    outgoing.write(checkpoint);
    final List<String> secrets = await readAllSecretValues(vault);
    final SecretScanResult scan = scanForSecrets(
      outgoing.toString(),
      exactValues: secrets,
      source: 'archive:$_prefix',
    );
    if (scan.blocked) {
      return ArchivePushReport(
        skipped: ArchivePushSkip.secretBlocked,
        relation: relation,
        secretFindings: scan.findings.length,
      );
    }
    final Directory slot = Directory('${staging.path}/$kArchiveSnapshotSlot');
    _wipe(slot);
    try {
      String? snapshotName;
      String? snapshotReject;
      int snapshotFindings = 0;
      if (!mode.isSim) {
        if (backupUpload != true) {
          snapshotReject = BackupRemoteCodes.uploadOff;
        } else {
          final SnapshotTakeResult taken = takeLedgerBackup(
            _db,
            dir: slot,
            scratch: scratch,
            archive: local,
            deviceId: deviceId,
            operatorEpoch: epoch,
            nowUtc: now,
          );
          final LedgerSnapshot? point = taken.snapshot;
          if (point == null) {
            snapshotReject = taken.rejectCode;
          } else {
            final BackupRemoteFiles bundle = backupRemoteFilesOf(
              point,
              secretValues: secrets,
            );
            final Map<String, Uint8List>? add = bundle.files;
            if (add == null) {
              snapshotReject = bundle.rejectCode;
              snapshotFindings = bundle.secretFindings;
            } else {
              final String name = backupSnapshotNameOf(now);
              final String manifestPath = backupRemoteManifestPath(name);
              final Uint8List? already = await remote.read(manifestPath);
              if (already == null) {
                files.addAll(add);
                snapshotName = name;
              } else if (!_same(already, add[manifestPath]!)) {
                snapshotReject = BackupRemoteCodes.remoteConflict;
              }
            }
          }
        }
      }
      await remote.commit(
        files,
        message:
            'archive $_prefix ${days.first.authoredDate}..${local.authoredDate} '
            '(${local.chainHash.substring(0, 8)})'
            '${snapshotName == null ? '' : ' + backup $snapshotName'}',
      );
      _markOk(epoch, now);
      return ArchivePushReport(
        relation: relation,
        pushedDays: <String>[
          for (final StoredDayStamp s in days) s.authoredDate,
        ],
        snapshotName: snapshotName,
        snapshotReject: snapshotReject,
        secretFindings: snapshotFindings,
      );
    } finally {
      _wipe(slot);
    }
  }

  Future<ArchiveCheckpoint?> _remoteCheckpoint() async {
    final Uint8List? b = await remote.read(archiveCheckpointPath(_prefix));
    if (b == null) return null;
    final String text;
    try {
      text = utf8.decode(b);
    } on FormatException {
      throw const LedgerHashError('원격 체크포인트를 읽을 수 없다');
    }
    return ArchiveCheckpoint.parse(text);
  }

  // 그 날 로컬 표 파일(표 → 바이트 · 폴더 없음 = 빈 날).
  Map<String, Uint8List> _localDay(String day) {
    final Directory d = Directory('$root/${archiveDayDir(_prefix, day)}');
    final Map<String, Uint8List> out = <String, Uint8List>{};
    if (!d.existsSync()) return out;
    const String suffix = '.jsonl';
    final List<File> tables =
        <File>[
          for (final FileSystemEntity e in d.listSync(followLinks: false))
            if (e is File && e.uri.pathSegments.last.endsWith(suffix)) e,
        ]..sort(
          (File a, File b) =>
              a.uri.pathSegments.last.compareTo(b.uri.pathSegments.last),
        );
    for (final File f in tables) {
      final String base = f.uri.pathSegments.last;
      out[base.substring(0, base.length - suffix.length)] = f.readAsBytesSync();
    }
    return out;
  }

  // 🔴 GITHUB 원격 성공 — OK + `last_ok_at`(FORK · SEALED 는 덮지 않는다).
  void _markOk(int epoch, DateTime atUtc) {
    final String at = atUtc.toUtc().toIso8601String();
    _db.execute(
      'INSERT INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(target) DO UPDATE SET last_ok_at = excluded.last_ok_at, '
      'status = excluded.status, operator_epoch = excluded.operator_epoch, '
      'updated_at = excluded.updated_at '
      'WHERE sync_state.status NOT IN (?, ?)',
      <Object?>[
        DerivedTarget.github.syncTarget,
        at,
        DerivedSyncStatus.ok.wire,
        epoch,
        at,
        DerivedSyncStatus.fork.wire,
        DerivedSyncStatus.sealed.wire,
      ],
    );
  }

  static void _wipe(Directory slot) {
    if (slot.existsSync()) slot.deleteSync(recursive: true);
  }

  static bool _same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
