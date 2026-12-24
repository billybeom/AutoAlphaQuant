// 🆕 D9g1 — X1 비상 복원 엔진 몫(설계 13 §8 R360 · R330 DA1~DA8 · R244 W1~W12 · R267 L1~L8 «복원 원장의 쥔 epoch = 회수 epoch» ·
// R352 한 걸음 · 01 §8 미결 322 · 395 ⓒ · SPEC v2.45 04 §3-1 ③⑧ · 06 X1-3 · X1-4).
//
// 🔴 문 = 닫힘(`kX1EmergencyRestoreOpen` · 이 조각은 열지 않는다 — 운영 앱 조립 · 화면 · 문 풀기 = D9g3 뒤) · 실 서비스 0.
// 🔴 되돌릴 수 없는 서버 일(`lease_revoke` · epoch+1 · 옛 기기 REVOKED)은 앞 화면이 이미 했다(E16t3c · sim 회수 행) — 여기는 그 뒤 바이트만:
//    ⓪ 문 ① 회수 판(sim `command_inbox` · 없음 = `FENCING_NOT_STARTED`) ② 신뢰 시각 · 펜싱 대기 끝(core `fencingVerdictOf` · 서버 REVOKED 시각 기준)
//    ③ 재발급 체크리스트 끝(아니면 `X1_REISSUE_INCOMPLETE`) ④ 시작 판정(core 차례 — 안내 모드 · 선언 결정 · 신뢰 시각)
//    ⑤ 이 폰 live 자리: 없음 = 그대로 · 🆕 322 손상(여는 길이 붙인 이름표 `LedgerOpenRefusal.damaged`) · 남은 찌꺼기(0바이트 본체 · 본체 없는
//       곁 파일) = 격리 후보 · 멀쩡함(거부 없음) = `X1_LIVE_EXISTS` · 손상 아닌 거부(새 판 · 이주 · 남의 파일) = `X1_LIVE_REFUSED`(건드리지 않음)
//       · 🆕 R412(미결 530) 비었거나 손상인데 이 회수 판의 복원이 이미 끝났다 = `FENCING_NOT_STARTED`(새 비상부터 — 회수 epoch 이 그 뒤 백업보다 크지
//         않을 수 있다)
//    ⑥ 원격 지점 = 가장 새것(매니페스트 꼴인 것 · 없음 = `BACKUP_REMOTE_MISSING` · 전송 실패 = `X1_BACKUP_FETCH_FAILED`) → 받기 → 원격 체크포인트 →
//       복원 검증 4중(sha · integrity · 체인 · 체크포인트 같음만 — 🔵 아카이브가 지점보다 앞서면 더 옛 지점도 같지 않다 → 내려가 찾지 않는다)
//    ⑦ 지점 사본에 선언 행을 넣을 수 있나(같은 결정 id · 개시 판 · 복원 날 스탬프 — 복구 시작과 같은 함수) ⑧ 회수 epoch > 매니페스트 epoch
//    ⑨ 🆕 322 격리 — 위가 다 통과한 뒤에만 · 원장 폴더 `quarantine/live-<판>`(새 자리 · 덮어쓰기 0 · 지우는 길 0) · 🔴 본체 먼저 → 곁 파일
//       (사이 꺼짐 = 본체 없는 곁 파일 = «사라짐»으로 읽힘 · 곁 파일 없는 옛 본체가 멀쩡해 보이는 자리 0) · 다시 하면 같은 판 자리로 잇는다
//    ⑩ R352 한 걸음 — 검증한 바이트 `.partial` → 그 안 한 트랜잭션: 복구 run(비상 · 결정 = 선언) + RESTORED + 리스 세대(`sync_state` SUPABASE =
//       회수 epoch · 마지막 원격 성공 = 서버 REVOKED 시각 · 봉인 풂) + 비상 선언 결정 1행 + 옛 이전 창 닫기 → 닫기 → 이름 바꾸기 하나.
//    ⑪ 🆕 R412(미결 530) sim 에 그 판의 끝 행 하나(→ 이 폰의 다음 비상이 열린다) · 사이 꺼짐 = 다음 복구 단계 앞에서 잇는다(`settleRestored`).
// 🔴 격리 뒤 ⑩ 이 거부 · 꺼짐 = live 0 · 격리본 그대로 → 다시 하면 «live 없음»으로 이어진다(손상 원장은 어차피 쓸 수 없었다 · 바이트는 격리 폴더에).
// 🔴 같은 폰 복원 가능 — 서버 같은 기기 회수 = 그 행 ACTIVE · epoch+1 → 이 폰이 그 epoch 을 쥔다(지점에 실려 온 이 폰의 지난 복구는 막지 않는다).
// 🔴 이 프로세스가 live 를 열어 쥔 채로 부르지 않는다(운영 앱 = `LedgerFiles.liveIfExists` 가 거부한 뒤만 · D9g3) — 여기서 live 를 열지 않는다
//    (손상 판정 = 여는 길이 이미 붙인 이름표 · 다시 열면 남은 `-wal` 이 깨진 본체에 옮겨 써질 수 있다).

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:core_engine/core_engine.dart'
    show
        ArchiveCheckpoint,
        BackupManifest,
        FencingCodes,
        FencingConfig,
        FencingVerdict,
        LedgerHashError,
        MigrationKind,
        RestoreReason,
        RestoreVerdict,
        TrustedClock,
        fencingVerdictOf,
        migrationStartRejectCode,
        reissueChecklistOf;
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        LedgerFile,
        OperatingMode,
        RunMode,
        X1RecoveryResultCodes,
        X1RestoreResultCodes;
import 'package:sqlite3/sqlite3.dart';

import '../local/ledger_database.dart' show openLedgerDatabase;
import '../local/ledger_open_refusal.dart' show LedgerOpenRefusal;
import '../local/ledger_presence.dart'
    show kLedgerSidecars, requireLedgerIdentity;
import '../local/ledger_schema.dart' show ensureLedgerSchema;
import 'ledger_backup_remote.dart'
    show
        ArchiveRemote,
        BackupRemoteCodes,
        backupRemoteManifestPath,
        fetchRemoteBackup,
        remoteArchiveCheckpointOf,
        remoteBackupNamesOf;
import 'ledger_restore.dart' show LedgerRestoreResult, restoreLiveLedger;
import 'ledger_snapshot.dart'
    show LedgerSnapshot, readSnapshotCopy, verifyLedgerSnapshot;
import 'recovery_journal_store.dart'
    show SqliteRecoveryJournal, emergencyDeclarationRejectOf;
import 'x1_emergency_codes.dart'
    show X1EmergencyRestoreCodes, kX1EmergencyRestoreOpen;
import 'x1_emergency_store.dart' show SqliteX1EmergencyStore, X1EmergencyRecord;
import 'x1_plan_receive.dart' show X1PlanReceiveCodes;

/// 🆕 격리 폴더 이름(원장 폴더 아래 · 🔴 앱이 지우거나 되돌리는 길 0 — «앱 데이터 지우기»만 함께 지운다).
const String kLedgerQuarantineDir = 'quarantine';

/// 🆕 비상 복원 결과 — 통과 = [runId](복구 · RESTORED 끝) · 거부 = [code] · [quarantinedTo] = 이번에 격리한 폴더(없음 = null · 거부여도 격리 뒤면 있다).
typedef X1EmergencyRestoreResult = ({
  String? runId,
  String? code,
  String? quarantinedTo,
});

/// 🆕 비상 복원 꺼짐 지점(시험 주입 [SqliteX1EmergencyRestorer.placeProbe] · 운영 = 부르지 않음).
enum X1EmergencyRestorePoint {
  /// 격리: 본체를 옮겼다(곁 파일은 아직).
  quarantineMainMoved,

  /// 격리 끝(live 자리 빔).
  quarantined,

  /// 검증한 바이트를 `.partial` 에 썼다.
  partialWritten,

  /// `.partial` 안 복구 저널 · 선언 트랜잭션이 커밋됐다(아직 닫지 않음).
  journalCommitted,

  /// `.partial` 을 닫았다(아직 live 0).
  partialClosed,

  /// live 자리에 놓였다.
  placed,
}

enum _Live { absent, remnant, damaged, healthy, refused }

/// 🆕 322 — [ledgerDir] 의 live 원장 파일(본체 · `-wal` · `-shm` · `-journal` 있는 것만)을 `quarantine/live-<tag>` 로 옮긴다 → 그 폴더.
///
/// 🔴 덮어쓰기 0 — 그 폴더에 옮길 이름이 이미 있으면 `-2` · `-3` … 새 폴더(앞서 꺼진 격리의 남은 곁 파일은 본체가 간 같은 폴더로 잇는다) ·
/// 🔴 본체 먼저 → 곁 파일([afterMain] = 본체를 옮긴 직후 한 번 · 시험 주입) · 옮길 것 없음 = [StateError] · 지우는 길 0.
String quarantineLiveLedger(
  String ledgerDir,
  String tag, {
  void Function()? afterMain,
}) {
  final String name = LedgerFile.live.fileName;
  final List<String> moving = <String>[
    for (final String s in <String>['', ...kLedgerSidecars])
      if (_present('$ledgerDir/$name$s')) '$name$s',
  ];
  if (moving.isEmpty) throw StateError('격리할 live 원장 파일이 없다');
  final String base = '$ledgerDir/$kLedgerQuarantineDir/live-$tag';
  String dir = base;
  for (int n = 2; moving.any((String f) => _present('$dir/$f')); n++) {
    dir = '$base-$n';
  }
  Directory(dir).createSync(recursive: true);
  for (final String f in moving) {
    File('$ledgerDir/$f').renameSync('$dir/$f');
    if (f == name) afterMain?.call();
  }
  return dir;
}

bool _present(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false) !=
    FileSystemEntityType.notFound;

/// 🆕 비상 복원(이 기기 · 프로세스에 하나 — 겹쳐 누름 = 한 번).
class SqliteX1EmergencyRestorer {
  /// 만든다 — [sim] = 늘 열린 sim 원장(회수 · 재발급 기록) · [ledgerDir] = 원장 폴더 · [inbox] = 받은 지점 자리 · [scratch] = 검증 사본 자리 ·
  /// [fencing] = 펜싱 대기(운영 설정) · [open] = 문(운영 = 닫힘 상수 · 시험만 true) · [sqliteIntegrity] · [placeProbe] = 시험 주입.
  SqliteX1EmergencyRestorer({
    required this.deviceId,
    required this.ledgerDir,
    required this._sim,
    required this.inbox,
    required this.scratch,
    required this._trusted,
    required this._clock,
    required this._remote,
    required this._fencing,
    this.open = kX1EmergencyRestoreOpen,
    List<String> Function(Database db)? sqliteIntegrity,
    this.placeProbe,
  }) : _integrity = sqliteIntegrity;

  final Database _sim;
  final TrustedClock _trusted;
  final Clock _clock;
  final ArchiveRemote _remote;
  final FencingConfig _fencing;
  final List<String> Function(Database db)? _integrity;

  /// 이 기기(`app_device.device_id`).
  final String deviceId;

  /// 원장 폴더.
  final String ledgerDir;

  /// 받은 지점 자리.
  final Directory inbox;

  /// 검증 사본 자리.
  final Directory scratch;

  /// 🔴 문(닫힘 = 아무것도 읽지도 쓰지도 않고 `X1_EMERGENCY_RESTORE_CLOSED`).
  final bool open;

  /// 꺼짐 지점(시험 주입 · 운영 = null).
  final void Function(X1EmergencyRestorePoint point)? placeProbe;

  Future<X1EmergencyRestoreResult>? _inFlight;

  String get _livePath => '$ledgerDir/${LedgerFile.live.fileName}';

  /// 🔴 복원 — [operatingMode] = 이어받을 운영 방식 · [liveRefusal] = 이 폰 live 를 여는 길이 붙인 거부(운영 앱 `LedgerOpenRefused.cause` ·
  /// 열어 보지 않았거나 열렸으면 null) · 거부 = 그 코드(계약 · 엔진 글자) · 통과 = 복구 id.
  Future<X1EmergencyRestoreResult> restore({
    required OperatingMode operatingMode,
    LedgerOpenRefusal? liveRefusal,
  }) => _inFlight ??= _restore(
    operatingMode,
    liveRefusal,
  ).whenComplete(() => _inFlight = null);

  Future<X1EmergencyRestoreResult> _restore(
    OperatingMode operatingMode,
    LedgerOpenRefusal? liveRefusal,
  ) async {
    X1EmergencyRestoreResult no(String code, [String? quarantinedTo]) =>
        (runId: null, code: code, quarantinedTo: quarantinedTo);
    // ⓪ 문.
    if (!open) return no(X1EmergencyRestoreCodes.closed);
    // ① 회수 판.
    final SqliteX1EmergencyStore store = SqliteX1EmergencyStore(_sim);
    final X1EmergencyRecord? rec = store.latest();
    if (rec == null) return no(FencingCodes.notStarted);
    // ② 신뢰 시각 · 펜싱.
    final DateTime? now = _trusted.trustedNowUtc();
    if (now == null) return no(FencingCodes.trustedTimeUnknown);
    final FencingVerdict fence = fencingVerdictOf(
      revokedAtUtc: rec.revokedAtUtc,
      trustedNowUtc: now,
      config: _fencing,
    );
    if (!fence.passed) return no(fence.code!);
    // ③ 재발급.
    if (!reissueChecklistOf(store.reissues(rec.runId)).complete) {
      return no(X1EmergencyRestoreCodes.reissueIncomplete);
    }
    // ④ 시작 판정(복구 저널과 같은 core 차례 — 격리 앞에서 미리).
    final String? start = migrationStartRejectCode(
      kind: MigrationKind.emergency,
      runMode: RunMode.live,
      operatingMode: operatingMode,
      decisionId: rec.decisionId,
      trustedNowUtc: now,
    );
    if (start != null) return no(start);
    // ⑤ live 자리.
    final _Live live;
    try {
      live = _liveOf(liveRefusal);
    } on FileSystemException {
      return no(X1EmergencyRestoreCodes.liveRefused);
    }
    switch (live) {
      case _Live.healthy:
        return no(X1RestoreResultCodes.liveExists);
      case _Live.refused:
        return no(X1EmergencyRestoreCodes.liveRefused);
      case _Live.absent || _Live.remnant || _Live.damaged:
        break;
    }
    // 🆕 R412(미결 530) — 이 판의 복원은 이미 끝났다(그 원장이 또 망가졌다) = 새 비상부터.
    if (store.openRun() == null) return no(FencingCodes.notStarted);
    // ⑥ 원격 지점 · 받기 · 검증(바꾸는 일 0).
    final ({LedgerSnapshot? snapshot, ArchiveCheckpoint? archive, String? code})
    got;
    try {
      got = await _fetchNewest();
    } on LedgerHashError {
      return no(RestoreReason.rollback.wire);
    } on Exception {
      return no(X1PlanReceiveCodes.backupFetchFailed);
    }
    if (got.code != null) return no(got.code!);
    final LedgerSnapshot snap = got.snapshot!;
    final RestoreVerdict v = verifyLedgerSnapshot(
      snap,
      archive: got.archive,
      scratch: scratch,
      sqliteIntegrity: _integrity,
    );
    if (!v.ok) return no(v.code!);
    // ⑦ 선언 행을 넣을 수 있나(지점 사본 · 복구 시작과 같은 함수).
    final String? declared = readSnapshotCopy(
      snap,
      scratch,
      (Database? db) => db == null
          ? RestoreReason.unreadable.wire
          : emergencyDeclarationRejectOf(
              db,
              decisionId: rec.decisionId,
              trustedNowUtc: now,
            ),
    );
    if (declared != null) return no(declared);
    // ⑧ 회수 epoch > 매니페스트 epoch.
    if (rec.operatorEpoch <= snap.manifest.operatorEpoch) {
      return no(X1RecoveryResultCodes.epochNotAdvanced);
    }
    // ⑨ 🆕 322 격리(앞이 다 통과한 뒤에만).
    String? quarantined;
    if (live != _Live.absent) {
      quarantined = quarantineLiveLedger(
        ledgerDir,
        rec.runId,
        afterMain: () =>
            placeProbe?.call(X1EmergencyRestorePoint.quarantineMainMoved),
      );
      placeProbe?.call(X1EmergencyRestorePoint.quarantined);
    }
    // ⑩ R352 — 놓기 + 복구 시작 + 선언 = 한 걸음.
    String? runId;
    final LedgerRestoreResult placed = restoreLiveLedger(
      snap,
      ledgerDir: ledgerDir,
      archive: got.archive,
      scratch: scratch,
      sqliteIntegrity: _integrity,
      beforePlace: (String partialPath) {
        final ({String? runId, String? rejectCode}) r = _startJournalIn(
          partialPath,
          manifest: snap.manifest,
          operatingMode: operatingMode,
          record: rec,
        );
        runId = r.runId;
        return r.rejectCode;
      },
    );
    if (placed.rejectCode != null) return no(placed.rejectCode!, quarantined);
    placeProbe?.call(X1EmergencyRestorePoint.placed);
    // ⑪ 🆕 R412(미결 530) — 이 판은 끝났다.
    store.recordRestored(runId: rec.runId, restoredAtUtc: now);
    return (runId: runId, code: null, quarantinedTo: quarantined);
  }

  // live 자리 — 파일만 본다(열지 않는다) · 손상 = 여는 길의 이름표 · 볼 수 없음 = 던짐(부르는 쪽이 «거부»로).
  _Live _liveOf(LedgerOpenRefusal? refusal) {
    final int? main = _lengthOf(_livePath);
    if (main == null) {
      return kLedgerSidecars.any(
            (String s) => _lengthOf('$_livePath$s') != null,
          )
          ? _Live.remnant
          : _Live.absent;
    }
    if (main == 0) return _Live.remnant;
    if (refusal == null) return _Live.healthy;
    return refusal.damaged ? _Live.damaged : _Live.refused;
  }

  static int? _lengthOf(String path) {
    try {
      return File(path).lengthSync();
    } on PathNotFoundException {
      return null;
    }
  }

  // 놓기 앞 `.partial` 을 열어 복구 저널 + 선언을 한 트랜잭션에 쓰고 닫는다(🔴 연결을 열어 둔 채 돌아오지 않는다).
  ({String? runId, String? rejectCode}) _startJournalIn(
    String partialPath, {
    required BackupManifest manifest,
    required OperatingMode operatingMode,
    required X1EmergencyRecord record,
  }) {
    placeProbe?.call(X1EmergencyRestorePoint.partialWritten);
    final ({String? runId, String? rejectCode}) r;
    final Database db = openLedgerDatabase(partialPath);
    try {
      requireLedgerIdentity(db, LedgerFile.live);
      ensureLedgerSchema(db, LedgerFile.live, clock: _clock.nowUtc);
      r = SqliteRecoveryJournal(db, deviceId: deviceId, trusted: _trusted)
          .start(
            kind: MigrationKind.emergency,
            operatingMode: operatingMode,
            decisionId: record.decisionId,
            operatorEpoch: record.operatorEpoch,
            manifest: manifest,
            leaseClaimedAtUtc: record.revokedAtUtc,
            emergencyDeclared: true,
          );
      if (r.rejectCode == null) {
        placeProbe?.call(X1EmergencyRestorePoint.journalCommitted);
      }
    } finally {
      db.close();
    }
    if (r.rejectCode == null) {
      placeProbe?.call(X1EmergencyRestorePoint.partialClosed);
    }
    return r;
  }

  // 가장 새 원격 지점(매니페스트 꼴인 것) → 받기 → 원격 체크포인트 — 전송 실패 = 던진다 · 체크포인트 꼴 = LedgerHashError.
  Future<({LedgerSnapshot? snapshot, ArchiveCheckpoint? archive, String? code})>
  _fetchNewest() async {
    String? name;
    for (final String n in await remoteBackupNamesOf(_remote)) {
      final Uint8List? b = await _remote.read(backupRemoteManifestPath(n));
      if (b == null) continue;
      try {
        BackupManifest.parse(utf8.decode(b));
      } on FormatException {
        continue;
      }
      name = n;
      break;
    }
    if (name == null) {
      return (
        snapshot: null,
        archive: null,
        code: BackupRemoteCodes.remoteMissing,
      );
    }
    final ({LedgerSnapshot? snapshot, String? rejectCode}) f =
        await fetchRemoteBackup(_remote, name, inbox: inbox);
    if (f.rejectCode != null) {
      return (snapshot: null, archive: null, code: f.rejectCode);
    }
    return (
      snapshot: f.snapshot,
      archive: await remoteArchiveCheckpointOf(_remote),
      code: null,
    );
  }

  @override
  String toString() => 'SqliteX1EmergencyRestorer($deviceId)';
}
