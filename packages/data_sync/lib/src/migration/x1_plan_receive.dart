// 🆕 D9f1 — X1 계획 이전 새 폰 받기(설계 13 §8 R341 · 01 §8 미결 228 ⓒ «새 폰 받기 = 논스 클레임» · 계약 v1.37 K324 · K325 ·
// SPEC v2.45 04 §3-1 ③⑧).
//
// 🔴 되돌릴 수 없는 일 = 논스 클레임 하나(서버가 넘김 티켓을 지우고 epoch 을 올린다) — 그 앞에서 다 본다:
//    ① 이 폰에 live 원장 없음(본 파일 · 곁 파일 하나라도 = `X1_LIVE_EXISTS`) ② 티켓 읽기(6키 · 꼴 = `X1_TICKET_UNREADABLE`)
//    ③ 신뢰 시각(모름 = 신뢰 시각 모름 — 만료 판정은 서버 `now()` 가 정본 · 클레임한 기기가 다시 받을 때 막지 않는다)
//    ④ 원격 지점 찾기(매니페스트 sha = 티켓 · 새것부터) → 🔴 «같음만»(체인 · 날 = 티켓 · 아니면 `X1_TICKET_BACKUP_MISMATCH`) ·
//       없음 = `BACKUP_REMOTE_MISSING` · 전송 실패 = `X1_BACKUP_FETCH_FAILED`
//    ⑤ 받기(바이트 sha = 매니페스트) ⑥ 원격 체크포인트 + 복원 검증 4중(sha · integrity · 체인 · 체크포인트 같음만 — 꼴 틀림 = 되감음)
//    ⑦ 지점 안 옛 이전(티켓 id `xt-` 뒤 = 이전 id · OLD_DEVICE · PLAN · D-03 확인 결정 행 · 아니면 `X1_TICKET_BACKUP_MISMATCH`) ·
//       지점에 이 기기 복구가 이미 있으면 `X1_RUN_EXISTS` ⑧ 시작 판정(안내 모드 · 결정 · 신뢰 시각 — 복구 저널과 같은 core 차례)
//    ⑨ 기기 행 등록(201 · 409) → 🔴 논스 클레임(epoch+1) → 새 epoch > 매니페스트 epoch(아니면 `X1_EPOCH_NOT_ADVANCED` · 놓기 0)
//    ⑩ 🆕 R352(01 §8 미결 395 ⓐ) 놓기 + 저널 시작 = 한 걸음 — 검증한 바이트를 `.partial` 에 쓰고(검증 다시) → 그 `.partial` 을 열어
//       한 트랜잭션: 복구 run(결정 = 옛 이전의 D-03 확인) + RESTORED + 리스 세대(`sync_state` SUPABASE = 새 epoch · 봉인 풂) +
//       🆕 옛 이전이 연 유지보수 창 닫기(375 ⓑ) → 닫기(본체까지 내려 씀) → live 자리로 이름 바꾸기(원자 · 운영 앱이 다시 연다).
//       🔴 live 가 생기는 순간 복구 행이 이미 있다 — 그 사이 꺼짐 = live 0(`.partial` 찌꺼기만 · 다음 받기가 지운다) → 같은 QR 다시.
//       복구 행 · 리스 세대 · 창 닫기는 해시 모집단(16표) 밖이라 놓인 원장의 체인 = 매니페스트 체인 그대로.
// 🔴 ⑩ 시작이 거부되면(드묾 — ⑧ 이 먼저 본다) 놓지 않는다(`.partial` 지움 · 옛 원장을 지우는 길 0 그대로).
// 🔴 클레임 뒤 실패 = 다시 하면 같은 기기 클레임(서버 «같은 기기» 갈래 · epoch 그대로 · 티켓 이미 지움) → 같은 QR 로 이어진다.
// 🔴 논스 · 페이로드 = 이 호출 안에서만(원장 · 금고 · 로그 · `toString` 0).
// 🔵 갭 재구성 · 골든 · 승인 = 복구 단계(그대로) · 운영 앱 잇기 · QR 스캔 · core 문 풀기 = D9f2 뒤(R341 나눔).

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:core_engine/core_engine.dart'
    show
        ArchiveCheckpoint,
        BackupManifest,
        LedgerHashError,
        MigrationKind,
        MigrationRole,
        MigrationStartCodes,
        RestoreReason,
        RestoreVerdict,
        TransferTicket,
        TrustedClock,
        kOperatorDeviceLabel,
        migrationStartRejectCode;
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        DecisionReasonCodes,
        LedgerFile,
        OperatingMode,
        RunMode,
        SupabaseTimeResultCodes,
        X1JournalResultCodes,
        X1PlanReceiveResultCodes,
        X1RecoveryResultCodes,
        X1RestoreResultCodes;
import 'package:sqlite3/sqlite3.dart';

import '../local/ledger_database.dart' show openLedgerDatabase;
import '../local/ledger_presence.dart' show requireLedgerIdentity;
import '../local/ledger_schema.dart' show ensureLedgerSchema;
import '../supabase/supabase_lease.dart'
    show LeaseRpcFailure, LeaseRpcResult, SupabaseLeaseRpc;
import '../supabase/supabase_x1_emergency.dart' show SupabaseX1Emergency;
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
import 'recovery_journal_store.dart' show SqliteRecoveryJournal;

/// 🆕 새 폰 기기 행 등록(운영 = `SupabaseLeaseRpc.registerDevice` · null = 넣음 · 이미 있음).
typedef X1RegisterCall = Future<LeaseRpcFailure?> Function({
  required String deviceId,
});

/// 🆕 새 폰 논스 클레임(운영 = `SupabaseLeaseRpc.claim(ticketNonce:)`) — 🔴 [ticketNonce] = 평문(쥐지 않는다).
typedef X1ClaimCall = Future<LeaseRpcResult> Function({
  required String deviceId,
  required String ticketNonce,
});

/// 🆕 새 폰 받기 거부 코드 — 🆕 계약 v1.52(01 §60 K494 · 01 §8 미결 376) 셋 다 계약 `X1PlanReceiveResultCodes` 참조(새 글자 0 ·
/// core `X1ReceiveLocalCodes` 도 같은 상수 — 글자 = core `X1ScreenTexts.rejected`).
abstract final class X1PlanReceiveCodes {
  /// QR 페이로드가 이전 티켓이 아니다(키 여섯 · 칸 꼴 · JSON).
  static const String ticketUnreadable =
      X1PlanReceiveResultCodes.ticketUnreadable;

  /// 원격 지점이 티켓과 같지 않다(같은 sha 인데 체인 · 날이 다름 · 지점 안에 그 옛 이전 · D-03 확인이 없음).
  static const String ticketBackupMismatch =
      X1PlanReceiveResultCodes.ticketBackupMismatch;

  /// 원격 아카이브 읽기 전송 실패(목록 · 매니페스트 · 바이트 · 체크포인트 — 아무것도 바뀌지 않음 · 다시).
  static const String backupFetchFailed =
      X1PlanReceiveResultCodes.backupFetchFailed;

  /// 전량.
  static const Set<String> values = <String>{
    ticketUnreadable,
    ticketBackupMismatch,
    backupFetchFailed,
  };
}

/// 🆕 새 폰 받기 바깥 재료.
class X1PlanReceivePorts {
  /// 만든다.
  X1PlanReceivePorts({
    required this.remote,
    required this.registerDevice,
    required this.claim,
  });

  /// 🆕 운영 조립 — 리스 RPC 하나로 등록 · 클레임(라벨 = core `kOperatorDeviceLabel`).
  factory X1PlanReceivePorts.supabase(
    SupabaseLeaseRpc rpc, {
    required ArchiveRemote remote,
    String platform = 'android',
  }) => X1PlanReceivePorts(
    remote: remote,
    registerDevice: ({required String deviceId}) => rpc.registerDevice(
      deviceId: deviceId,
      label: kOperatorDeviceLabel,
      platform: platform,
    ),
    claim: ({required String deviceId, required String ticketNonce}) =>
        rpc.claim(deviceId: deviceId, ticketNonce: ticketNonce),
  );

  /// 옛 폰이 올린 비공개 아카이브 저장소(읽기만).
  final ArchiveRemote remote;

  /// 기기 행 등록.
  final X1RegisterCall registerDevice;

  /// 논스 클레임.
  final X1ClaimCall claim;
}

/// 🆕 받기 결과 — 통과 = [runId](새 폰 복구 · RESTORED 끝) · 거부 = [code].
typedef X1PlanReceiveResult = ({String? runId, String? code});

/// 🆕 R352(01 §8 미결 395) — ⑩ 놓기 걸음의 꺼짐 지점(시험 주입 [SqliteX1PlanReceiver.placeProbe] 이 받는다 · 운영 = 부르지 않음).
enum X1ReceivePlacePoint {
  /// 검증한 바이트를 `.partial` 에 썼다(저널 0 · live 0).
  partialWritten,

  /// `.partial` 안 복구 저널 트랜잭션이 커밋됐다(아직 닫지 않음 — 본체 그대로 · `-wal` 에 커밋).
  journalCommitted,

  /// `.partial` 을 닫았다(본체까지 내려 씀 · 아직 live 0).
  partialClosed,

  /// live 자리에 놓였다(이름 바꿈 끝).
  placed,
}

const List<String> _sidecars = <String>['', '-wal', '-shm', '-journal'];

/// 🆕 새 폰 받기(이 기기 · 프로세스에 하나 — 겹쳐 누름 = 한 번).
class SqliteX1PlanReceiver {
  /// 만든다 — [ledgerDir] = 원장 폴더(live 파일 이름 = 계약 `LedgerFile.live`) · [inbox] = 받은 지점 자리(로컬 백업 폴더와 다른 곳) ·
  /// [scratch] = 검증 사본 자리 · [sqliteIntegrity] = 시험 주입 · 🆕 D9f2b2a(R348 · 01 §8 미결 374 ⓔ · 389) [beforeClaim] = 논스 클레임
  /// 바로 앞(클레임 앞 확인을 다 통과한 뒤 · live 없음 포함) 한 번 — 운영 = 원장 밖 «받기가 클레임까지 갔다» 표식 · 🔴 던지면 클레임 0
  /// (그대로 던진다 — 표식 없이 리스를 옮기지 않는다) · 🆕 R352(01 §8 미결 395) [placeProbe] = 시험 주입(⑩ 꺼짐 지점마다 한 번 —
  /// 시험이 그때의 원장 폴더를 베껴 «거기서 꺼진 폰»을 만든다 · 운영 = null).
  SqliteX1PlanReceiver({
    required this.deviceId,
    required this.ledgerDir,
    required this.inbox,
    required this.scratch,
    required this._trusted,
    required this._clock,
    required this._ports,
    List<String> Function(Database db)? sqliteIntegrity,
    this.beforeClaim,
    this.placeProbe,
  }) : _integrity = sqliteIntegrity;

  final TrustedClock _trusted;
  final Clock _clock;
  final X1PlanReceivePorts _ports;
  final List<String> Function(Database db)? _integrity;

  /// 🆕 D9f2b2a — 논스 클레임 바로 앞 한 번(없음 = 아무 일 없음 · 던지면 클레임 0).
  final void Function()? beforeClaim;

  /// 🆕 R352 — ⑩ 꺼짐 지점(시험 주입 · 운영 = null).
  final void Function(X1ReceivePlacePoint point)? placeProbe;

  /// 이 기기(새 폰 · `app_device.device_id`).
  final String deviceId;

  /// 원장 폴더.
  final String ledgerDir;

  /// 받은 지점 자리.
  final Directory inbox;

  /// 검증 사본 자리.
  final Directory scratch;

  Future<X1PlanReceiveResult>? _inFlight;

  String get _livePath => '$ledgerDir/${LedgerFile.live.fileName}';

  /// 🔴 받기 — [payload] = QR 에서 읽은 티켓 글자(평문 · 이 호출에만) · [operatingMode] = 이어받을 운영 방식 ·
  /// 거부 = 그 코드(계약 · 서버 · 엔진 글자) · 통과 = 복구 id.
  Future<X1PlanReceiveResult> receive(
    String payload, {
    required OperatingMode operatingMode,
  }) => _inFlight ??= _receive(
    payload,
    operatingMode,
  ).whenComplete(() => _inFlight = null);

  Future<X1PlanReceiveResult> _receive(
    String payload,
    OperatingMode operatingMode,
  ) async {
    X1PlanReceiveResult no(String code) => (runId: null, code: code);
    // ① live 없음.
    if (_liveFilesExist()) return no(X1RestoreResultCodes.liveExists);
    // ② 티켓.
    final TransferTicket t;
    try {
      t = TransferTicket.parse(payload);
    } on FormatException {
      return no(X1PlanReceiveCodes.ticketUnreadable);
    }
    // ③ 신뢰 시각(만료 = 서버가 정본).
    if (_trusted.trustedNowUtc() == null) {
      return no(MigrationStartCodes.trustedTimeUnknown);
    }
    // ④ ~ ⑥ 원격 지점 · 받기 · 검증(바꾸는 일 0).
    final ArchiveRemote remote = _ports.remote;
    final ({LedgerSnapshot? snapshot, ArchiveCheckpoint? archive, String? code})
    got;
    try {
      got = await _fetchSame(remote, t);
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
    // ⑦ 지점 안 옛 이전 · D-03 확인.
    final ({String? decisionId, String? code}) prior = readSnapshotCopy(
      snap,
      scratch,
      (Database? db) => x1PlanPriorDecisionOf(
        db,
        oldRunId: t.ticketId.substring(3),
        deviceId: deviceId,
      ),
    );
    if (prior.code != null) return no(prior.code!);
    final String decisionId = prior.decisionId!;
    // ⑧ 시작 판정(복구 저널과 같은 core 차례 — 클레임 앞에서 미리).
    final String? start = migrationStartRejectCode(
      kind: MigrationKind.plan,
      runMode: RunMode.live,
      operatingMode: operatingMode,
      decisionId: decisionId,
      trustedNowUtc: _trusted.trustedNowUtc(),
    );
    if (start != null) return no(start);
    // ⑨ 등록 → 🔴 논스 클레임.
    final LeaseRpcFailure? reg = await _ports.registerDevice(
      deviceId: deviceId,
    );
    if (reg != null) return no(SupabaseX1Emergency.failureCodeOf(reg));
    // 🆕 D9f2b2a — 클레임 바로 앞 표식(이 뒤로는 서버가 리스를 이 폰에 넘겼을 수 있다 · 앱이 꺼져도 R-01 · 받기 화면이 안다).
    beforeClaim?.call();
    final LeaseRpcResult c = await _ports.claim(
      deviceId: deviceId,
      ticketNonce: t.nonce,
    );
    final LeaseRpcFailure? f = c.failure;
    if (f != null) return no(SupabaseX1Emergency.failureCodeOf(f));
    if (c.code != null) return no(c.code!);
    final int? epoch = c.epoch;
    if (!c.granted || epoch == null) {
      return no(SupabaseTimeResultCodes.badResponse);
    }
    if (epoch <= snap.manifest.operatorEpoch) {
      return no(X1RecoveryResultCodes.epochNotAdvanced);
    }
    final DateTime claimedAt = _clock.nowUtc();
    // ⑩ 🆕 R352 — 놓기 + 복구 시작 = 한 걸음(검증 = 그 함수가 다시 본다 · 저널 = `.partial` 안 한 트랜잭션 · live = 이름 바꾸기 하나).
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
          decisionId: decisionId,
          epoch: epoch,
          claimedAt: claimedAt,
        );
        runId = r.runId;
        return r.rejectCode;
      },
    );
    if (placed.rejectCode != null) return no(placed.rejectCode!);
    placeProbe?.call(X1ReceivePlacePoint.placed);
    return (runId: runId, code: null);
  }

  bool _liveFilesExist() =>
      <String>[for (final String s in _sidecars) '$_livePath$s']
          .any((String p) => File(p).existsSync());

  // 🆕 R352 — 놓기 앞 `.partial` 을 열어(검증한 바이트 · 이 앱의 판 보장) 복구 저널을 시작하고 닫는다(🔴 연결을 열어 둔 채 돌아오지 않는다).
  ({String? runId, String? rejectCode}) _startJournalIn(
    String partialPath, {
    required BackupManifest manifest,
    required OperatingMode operatingMode,
    required String decisionId,
    required int epoch,
    required DateTime claimedAt,
  }) {
    placeProbe?.call(X1ReceivePlacePoint.partialWritten);
    final ({String? runId, String? rejectCode}) r;
    final Database db = openLedgerDatabase(partialPath);
    try {
      requireLedgerIdentity(db, LedgerFile.live);
      ensureLedgerSchema(db, LedgerFile.live, clock: _clock.nowUtc);
      r = SqliteRecoveryJournal(db, deviceId: deviceId, trusted: _trusted)
          .start(
            kind: MigrationKind.plan,
            operatingMode: operatingMode,
            decisionId: decisionId,
            operatorEpoch: epoch,
            manifest: manifest,
            leaseClaimedAtUtc: claimedAt,
          );
      if (r.rejectCode == null) {
        placeProbe?.call(X1ReceivePlacePoint.journalCommitted);
      }
    } finally {
      db.close();
    }
    if (r.rejectCode == null) {
      placeProbe?.call(X1ReceivePlacePoint.partialClosed);
    }
    return r;
  }

  // 원격 지점(sha = 티켓 · 새것부터) → «같음만» → 받기 → 원격 체크포인트 — 전송 실패 = 던진다 · 체크포인트 꼴 = LedgerHashError.
  Future<({LedgerSnapshot? snapshot, ArchiveCheckpoint? archive, String? code})>
  _fetchSame(ArchiveRemote remote, TransferTicket t) async {
    String? name;
    for (final String n in await remoteBackupNamesOf(remote)) {
      final Uint8List? b = await remote.read(backupRemoteManifestPath(n));
      if (b == null) continue;
      final BackupManifest m;
      try {
        m = BackupManifest.parse(utf8.decode(b));
      } on FormatException {
        continue;
      }
      if (m.sha256 != t.backupSha256) continue;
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
        await fetchRemoteBackup(remote, name, inbox: inbox);
    if (f.rejectCode != null) {
      return (snapshot: null, archive: null, code: f.rejectCode);
    }
    final LedgerSnapshot s = f.snapshot!;
    // 🔴 «같음만» — 받은 매니페스트 = 티켓(sha 는 찾을 때 · 받을 때 둘 다 — 그 사이 원격이 바뀌었으면 거부).
    if (s.manifest.sha256 != t.backupSha256 ||
        s.manifest.chainHash != t.chainHash ||
        s.manifest.authoredDate != t.authoredDate) {
      return (
        snapshot: null,
        archive: null,
        code: X1PlanReceiveCodes.ticketBackupMismatch,
      );
    }
    return (
      snapshot: s,
      archive: await remoteArchiveCheckpointOf(remote),
      code: null,
    );
  }

  @override
  String toString() => 'SqliteX1PlanReceiver($deviceId)';
}

/// 🆕 지점(받은 스냅숏 사본) 안 옛 이전 — [oldRunId] = 티켓 id 의 `xt-` 뒤 · OLD_DEVICE · PLAN · 결정 id 있음 · 그 결정 = D-03 확인
/// 행(`X1_D03_CONFIRMED`) → 결정 id · 아니면 `X1_TICKET_BACKUP_MISMATCH` · 지점에 [deviceId] 복구가 이미 있음 = `X1_RUN_EXISTS` ·
/// 사본을 못 열었음(null) · 읽다 실패 = 같지 않음.
({String? decisionId, String? code}) x1PlanPriorDecisionOf(
  Database? db, {
  required String oldRunId,
  required String deviceId,
}) {
  const ({String? decisionId, String? code}) mismatch = (
    decisionId: null,
    code: X1PlanReceiveCodes.ticketBackupMismatch,
  );
  if (db == null) return mismatch;
  try {
    final ResultSet r = db.select(
      'SELECT role, kind, decision_id FROM migration_run WHERE run_id = ?',
      <Object?>[oldRunId],
    );
    if (r.length != 1) return mismatch;
    final Row row = r.single;
    final Object? d = row['decision_id'];
    if (row['role'] != MigrationRole.oldDevice.wire ||
        row['kind'] != MigrationKind.plan.wire ||
        d is! String ||
        d.trim().isEmpty) {
      return mismatch;
    }
    if (db.select(
      'SELECT 1 FROM decision_log WHERE decision_id = ? AND reason_code = ?',
      <Object?>[d, DecisionReasonCodes.x1D03Confirmed],
    ).isEmpty) {
      return mismatch;
    }
    if (db.select(
      'SELECT 1 FROM migration_run WHERE device_id = ? AND role = ?',
      <Object?>[deviceId, MigrationRole.newDevice.wire],
    ).isNotEmpty) {
      return (decisionId: null, code: X1JournalResultCodes.runExists);
    }
    return (decisionId: d, code: null);
  } on SqliteException {
    return mismatch;
  }
}
