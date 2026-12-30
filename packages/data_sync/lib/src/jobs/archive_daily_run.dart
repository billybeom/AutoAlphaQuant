// 🆕 일일 아카이브 한 번 — 로컬(하루 한 번) → 원격(깨어남마다) → 경보(설계 13 §8 R353 Z2 · Z3 · Z5 · Z9 · 01 §8 미결 365).
// 부르는 곳 = 운영 앱 깨어남 뒤 칸(읽기 모델 → 운영 폰 공유 표 → 이 일 · 잡 표 등록 = 🆕 미결 408 — 달력일 주기 · 감시 체크 · SPEC 창).
//
// 🔵 차례 — ① 기기 id 없음 · epoch 0(첫 클레임 전) = 아무것도 안 함 ② 로컬(`DailyArchiveJob` — 스탬프 → 무결성 → 아카이브) =
//    어제(한국)까지 스탬프가 아직이거나, 체크포인트가 마지막 스탬프보다 뒤이고 사람 몫 막힘(GITHUB FORK · 봉인 · `LEDGER_INTEGRITY`
//    서 있음)이 아닐 때만(깨어남마다 돌면 무결성 검사 행이 하루 몇 번씩 불어난다) · 로컬이 실패하면 원격 0(365 ⓐ 차례 — 반쯤 쓴
//    아카이브를 싣지 않는다) ③ 원격(`ArchiveRemoteSyncJob`) = 연결이 있을 때 깨어남마다(체크포인트 없음 · FORK · 봉인 = 그쪽이
//    건너뜀 · 전송 실패 = 보고 · 다음 깨어남에 다시 — FORK 를 빨리 본다) ④ 경보 = 무결성 · `DERIVED_FORK`(로컬 · 원격 · 바뀐 때만) ·
//    `BACKUP_STALE` = 원격 **뒤** 판정(앞에서 재면 주말 뒤 첫 깨어남에 거짓 P1).
// 🔴 `BACKUP_STALE` 기준(Z9) = 실전 ∧ 올리기 켬 → 바깥에 있는 마지막 지점(백업 폴더 `remote_point.json` · 없음 = 첫 스탬프) ·
//    그 밖 = GITHUB `last_ok_at`(없음 = 첫 스탬프) — 지점이 바깥에 못 가면(크기 · 시크릿 · 충돌) 26h 뒤 P1(닫힌 쪽 · 🆕 R475 그날은
//    아카이브도 올리지 않는다 — 바깥의 마지막 «지점 + 체크포인트» 짝을 지킨다).
// 🆕 계약 v1.52(01 §60 K495 · K496 · 01 §8 미결 409) — 그 거부 **그 순간** = 전용 알림 셋([backupUploadAlertCodeOf] · P1 · S09):
//    스냅숏 `BACKUP_TOO_LARGE` · `BACKUP_SECRET_BLOCKED` · `BACKUP_REMOTE_CONFLICT` + 아카이브 기록 줄 시크릿 막음(할 일이 같다 →
//    시크릿 코드). 🔴 경보 피로 = 같은 코드는 **바깥 지점이 새로 생길 때까지 한 번** — 기준점 = `BACKUP_STALE` 과 같은 «마지막 바깥 시각»
//    (그 뒤에 같은 출처 · 같은 코드 행이 이미 있으면 0 · 기준점 없음 = 한 번 냈으면 0 · 고칠 수 없는 크기를 날마다 울리지 않는다).
//    «지금 백업» · X1 4단계 = 화면 결과 줄(알림 0) · 모의 · 올리기 끔 = 스냅숏 거부 0(아카이브 시크릿 막음만).
// 🔴 실패 = 로컬 · 원격 모두 `Exception` 만 받아 보고에 적는다(오류 = 던진다 · 프로그램 잘못) — 경보는 그래도 판정한다(조용한 실패 0).

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, Clock, FlagIds, RunMode, RunModeIsSim;
import 'package:sqlite3/sqlite3.dart';

import '../local/derived_sync_store.dart';
import '../local/ledger_archive_writer.dart';
import '../local/ledger_hash_stamper.dart'
    show LedgerHashStamper, ledgerLinesByDay;
import '../migration/ledger_backup_points.dart' show remoteBackupPointOf;
import '../migration/ledger_backup_remote.dart'
    show ArchiveRemote, BackupRemoteCodes;
import 'archive_remote_sync_job.dart';
import 'daily_archive_job.dart';

/// 아카이브 경보 출처(`alert_event.source` — Supabase 짝 `derived_supabase`).
const String kArchiveAlertSource = 'derived_github';

/// 🆕 계약 v1.52(01 §60 K496 · 01 §8 미결 409) — 원격 보고 → 바깥 백업 올리기 거부 알림 코드(없음 = null · 순수).
/// 🔴 화면 결과 축(`BackupUploadResultCodes`)과 다른 글자 · 받는 것 = 크기 · 시크릿 · 충돌만(되돌림 · 읽기 실패 · sha 어긋남 · 끔 = 0 —
///    지점 만들기 · 받기 몫 · 설정 · 닫힌 쪽 `BACKUP_STALE`). 아카이브 기록 줄 시크릿 막음 = 시크릿 코드(할 일이 같다).
String? backupUploadAlertCodeOf(ArchivePushReport? report) {
  if (report == null) return null;
  if (report.skipped == ArchivePushSkip.secretBlocked) {
    return AlertCodes.backupUploadSecretBlocked;
  }
  return switch (report.snapshotReject) {
    BackupRemoteCodes.tooLarge => AlertCodes.backupUploadTooLarge,
    BackupRemoteCodes.secretBlocked => AlertCodes.backupUploadSecretBlocked,
    BackupRemoteCodes.remoteConflict => AlertCodes.backupUploadConflict,
    _ => null,
  };
}

/// 로컬 몫을 돌리지 않은 까닭.
enum ArchiveLocalSkip {
  /// 오늘 몫이 끝났다(어제까지 스탬프 ∧ 체크포인트 = 마지막 스탬프).
  upToDate('오늘 몫 끝'),

  /// 체크포인트가 뒤지만 사람 몫 막힘이 서 있다(FORK · 봉인 · 무결성).
  humanBlock('사람 몫 막힘');

  const ArchiveLocalSkip(this.label);

  /// 보고 글자.
  final String label;
}

/// 한 번의 보고(🔴 행 값 · 체인 · 비밀 0).
class DailyArchiveRunReport {
  /// 만든다.
  const DailyArchiveRunReport({
    this.idle = false,
    this.local,
    this.localSkipped,
    this.localFailed = false,
    this.connected = false,
    this.remote,
    this.remoteFailed = false,
    this.backup,
    this.uploadRejectAlert,
  });

  /// 기기 id · epoch 가 없어 아무것도 안 했다.
  final bool idle;

  /// 로컬 몫 보고(돌렸을 때만).
  final DailyArchiveReport? local;

  /// 로컬 몫을 돌리지 않은 까닭.
  final ArchiveLocalSkip? localSkipped;

  /// 로컬 몫이 실패했다(원격 0).
  final bool localFailed;

  /// 원격 연결이 있다(저장소 이름 · 토큰 — 조립이 판정해 넘긴다).
  final bool connected;

  /// 원격 몫 보고(돌렸을 때만).
  final ArchivePushReport? remote;

  /// 원격 전송이 실패했다(원격 그대로 · 다음 깨어남에 다시).
  final bool remoteFailed;

  /// 원격 뒤 백업 나이(스탬프 0 = null).
  final BackupAge? backup;

  /// 🆕 v1.52(미결 409) — 이번에 낼 바깥 백업 올리기 거부 알림(거부 없음 · 이번 바깥 지점 뒤 이미 냄 = null).
  final String? uploadRejectAlert;

  /// 낼 알림 코드(출처 [kArchiveAlertSource]).
  Set<String> get alerts => <String>{
    ...?local?.integrity.alerts,
    if ((local?.forkRaised ?? false) || (remote?.forkRaised ?? false))
      kDerivedForkAlertCode,
    if (backup?.stale ?? false) AlertCodes.backupStale,
    if (uploadRejectAlert case final String code) code,
  };

  @override
  String toString() {
    if (idle) return 'DailyArchiveRunReport(리스 없음)';
    final String l = localFailed
        ? '실패'
        : local?.toString() ?? localSkipped?.label ?? '-';
    final String r = !connected
        ? '연결 없음'
        : remoteFailed
        ? '전송 실패'
        : remote?.toString() ?? '-';
    return 'DailyArchiveRunReport(로컬 $l · 원격 $r · 백업 ${backup?.age.inHours ?? '-'}h)';
  }
}

String _kstYesterday(DateTime utc) {
  final DateTime k = utc.toUtc().add(const Duration(hours: 9));
  return DateTime.utc(
    k.year,
    k.month,
    k.day - 1,
  ).toIso8601String().substring(0, 10);
}

/// 🆕 일일 아카이브 한 번(로컬 하루 한 번 → 원격 → 경보).
class DailyArchiveRun {
  /// 만든다 — [root] = 로컬 아카이브 폴더 · [remote] = 비공개 아카이브 저장소(없음 = 연결 없음 → 원격 0) ·
  /// [derivedResyncDailyCap] = 하루 재생성 상한(1 미만 = [ArgumentError]) · [_sqliteIntegrity] = 시험 주입(기본 = `PRAGMA integrity_check`).
  DailyArchiveRun(
    this._db, {
    required this.clock,
    required this.root,
    required this.mode,
    required this.vault,
    required int derivedResyncDailyCap,
    this.remote,
    this._sqliteIntegrity,
  }) : dailyCap = derivedResyncDailyCap < 1
           ? throw ArgumentError.value(
               derivedResyncDailyCap,
               'derivedResyncDailyCap',
               '1 이상',
             )
           : derivedResyncDailyCap;

  final Database _db;
  final List<String> Function(Database db)? _sqliteIntegrity;

  /// 기기 시계.
  final Clock clock;

  /// 로컬 아카이브 폴더.
  final String root;

  /// 원장 모드.
  final RunMode mode;

  /// 금고(시크릿 스캔).
  final SecretVault vault;

  /// 하루 재생성 상한.
  final int dailyCap;

  /// 비공개 아카이브 저장소(없음 = 연결 없음).
  final ArchiveRemote? remote;

  /// 한 번 돈다 — [lease] = 리스 판정(로컬 재생성 · 원격 커밋이 할 일이 있을 때만 부른다) · [backupUpload] = 운영 설정 ·
  /// [staging] · [scratch] = 원격 스냅숏 칸 · 검증 사본 자리 · [backupDir] = S09 백업 폴더(바깥 지점 기록).
  Future<DailyArchiveRunReport> run({
    required String? deviceId,
    required int epoch,
    required Future<LeaseVerdict> Function() lease,
    required bool? backupUpload,
    required Directory staging,
    required Directory scratch,
    required Directory backupDir,
  }) async {
    if (deviceId == null || deviceId.isEmpty || epoch <= 0) {
      return const DailyArchiveRunReport(idle: true);
    }
    final LedgerArchiveWriter writer = LedgerArchiveWriter(
      _db,
      root: root,
      mode: mode,
      clock: clock,
      writerDeviceId: deviceId,
      operatorEpoch: epoch,
    );
    final ArchiveLocalSkip? skip = _localSkip(writer);
    DailyArchiveReport? local;
    if (skip == null) {
      try {
        local = DailyArchiveJob(
          _db,
          clock: clock,
          root: root,
          mode: mode,
          writerDeviceId: deviceId,
          operatorEpoch: epoch,
          derivedResyncDailyCap: dailyCap,
          sqliteIntegrity: _sqliteIntegrity,
        ).run(lease: await lease());
      } on Exception {
        return DailyArchiveRunReport(
          localFailed: true,
          connected: remote != null,
          backup: _backupAge(_lastRemoteAt(backupUpload, backupDir)),
        );
      }
    }
    final ArchiveRemote? port = remote;
    ArchivePushReport? pushed;
    bool failed = false;
    if (port != null) {
      try {
        pushed =
            await ArchiveRemoteSyncJob(
              _db,
              clock: clock,
              root: root,
              mode: mode,
              remote: port,
              vault: vault,
              derivedResyncDailyCap: dailyCap,
            ).run(
              deviceId: deviceId,
              epoch: epoch,
              lease: lease,
              backupUpload: backupUpload,
              staging: staging,
              scratch: scratch,
              backupDir: backupDir,
            );
      } on Exception {
        failed = true;
      }
    }
    final DateTime? lastRemoteAt = _lastRemoteAt(backupUpload, backupDir);
    return DailyArchiveRunReport(
      local: local,
      localSkipped: skip,
      connected: port != null,
      remote: pushed,
      remoteFailed: failed,
      backup: _backupAge(lastRemoteAt),
      uploadRejectAlert: _uploadRejectAlert(pushed, lastRemoteAt),
    );
  }

  // 🆕 v1.52(01 §60 K496 · 미결 409) — 올리기 거부 알림 · 🔴 경보 피로: 마지막 바깥 시각([since]) 뒤에 같은 출처 · 같은 코드 행이
  // 이미 있으면 0(기준점 없음 = 한 번이라도 냈으면 0 · 읽지 못한 시각 = 낸 것으로 본다 — 되풀이보다 한 번 덜 우는 쪽).
  String? _uploadRejectAlert(ArchivePushReport? pushed, DateTime? since) {
    final String? code = backupUploadAlertCodeOf(pushed);
    if (code == null) return null;
    final ResultSet raised = _db.select(
      'SELECT raised_at FROM alert_event WHERE code = ? AND source = ?',
      <Object?>[code, kArchiveAlertSource],
    );
    for (final Row r in raised) {
      final Object? v = r['raised_at'];
      final DateTime? at = v is String ? DateTime.tryParse(v) : null;
      if (since == null || at == null || !at.isBefore(since)) return null;
    }
    return code;
  }

  // 로컬 몫을 돌릴까(null = 돌린다).
  ArchiveLocalSkip? _localSkip(LedgerArchiveWriter writer) {
    final String yesterday = _kstYesterday(clock.nowUtc());
    final (String, String, int)? last = LedgerHashStamper(
      _db,
      clock: clock,
    ).lastStamp();
    final bool stampDue = last == null
        ? ledgerLinesByDay(_db).keys
              .any((String d) => d.compareTo(yesterday) <= 0)
        : last.$1.compareTo(yesterday) < 0;
    if (stampDue) return null;
    if (last == null) return ArchiveLocalSkip.upToDate;
    final ArchiveCheckpoint? cp = writer.readCheckpoint();
    if (cp != null && cp.authoredDate.compareTo(last.$1) >= 0) {
      return ArchiveLocalSkip.upToDate;
    }
    return _humanBlock() ? ArchiveLocalSkip.humanBlock : null;
  }

  bool _humanBlock() {
    final DerivedSyncStatus s = SqliteDerivedSyncStore(_db)
        .statusOf(DerivedTarget.github);
    if (s == DerivedSyncStatus.fork || s == DerivedSyncStatus.sealed) {
      return true;
    }
    return _db.select(
      'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
      <Object?>[FlagIds.ledgerIntegrity],
    ).isNotEmpty;
  }

  // 🔴 마지막 바깥 시각(Z9 · 원격 뒤에 잰다) — 실전 ∧ 올리기 켬 = 바깥 지점 · 그 밖 = GITHUB `last_ok_at`(없음 = null).
  //    `BACKUP_STALE` 나이와 🆕 v1.52 올리기 거부 알림 한 번(409)이 같은 기준점을 쓴다.
  DateTime? _lastRemoteAt(bool? backupUpload, Directory backupDir) {
    if (!mode.isSim && backupUpload == true) {
      final String? name = remoteBackupPointOf(backupDir);
      return name == null ? null : backupSnapshotTimeOf(name);
    }
    final ResultSet ok = _db.select(
      'SELECT last_ok_at FROM sync_state WHERE target = ?',
      <Object?>[DerivedTarget.github.syncTarget],
    );
    final Object? v = ok.isEmpty ? null : ok.first['last_ok_at'];
    return v is String ? DateTime.parse(v) : null;
  }

  // 🔴 원격 뒤 백업 나이(Z9).
  BackupAge? _backupAge(DateTime? from) {
    final ResultSet first = _db.select(
      'SELECT created_at FROM ledger_daily_hash ORDER BY authored_date LIMIT 1',
    );
    final DateTime? firstAt = first.isEmpty
        ? null
        : DateTime.parse(first.first['created_at'] as String);
    return backupAgeOf(
      nowUtc: clock.nowUtc(),
      lastRemoteOkAtUtc: from,
      firstStampAtUtc: firstAt,
    );
  }
}
