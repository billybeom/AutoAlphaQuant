// 🆕 일일 아카이브 원격 커밋(D9c · 설계 13 §8 R337 · R330 D9c · E11n · 01 §6-7 · SPEC v2.48 04 §3-1 v2.45 ⑤ ⑧ · 06 M4-5 · M4-6).
// 로컬 몫(스탬프 → JSONL · `checkpoint.json`) = `DailyArchiveJob` · 이 파일 = 그 뒤 원격(비공개 아카이브 저장소)에 싣는 몫.
// Supabase 짝 = `SupabaseStampSyncJob`(같은 판정 · 같은 조치 함수).
//
// 🔵 차례(망 0 인 것 먼저) — ① 리스 없음(기기 id 없음 · epoch 0) = 아무것도 안 함 ② 지금 GITHUB 상태 FORK · 봉인 = 건너뜀
//    ③ 로컬 체크포인트 없음 = 건너뜀 ④ 원격 체크포인트 읽기(없음 = EMPTY · 꼴 틀림 = 던짐) ⑤ 관계(정본 ↔ 원격 · epoch 먼저) →
//    FORK = 기록 + P0 `DERIVED_FORK`(바뀐 때만) ⑥ REBASED = 아래 🆕 R356 바로잡기
//    ⑦ 원격이 로컬 체크포인트 날 이상 = 할 일 없음 → 원격 성공(OK) ⑧ 조치 = `derivedSyncActionOf`(리스 = 이때만 묻는다 · 하루 상한)
//    ⑨ 올릴 날 = 그 첫 날 ~ 로컬 체크포인트 날 — 날마다 로컬 파일로 다시 센 day_hash = 스탬프 · 체크포인트 체인 = 그 날 스탬프
//    (하나라도 어긋나면 올리지 않는다) ⑩ 시크릿 스캔(M4-6 — 바깥으로 나가는 것 전부 · 걸리면 건수만) ⑪ 실전 ∧ `backup_upload` 참 =
//    그날 스냅숏을 따로 둔 칸에 만들어 같은 커밋에(복원 «같음만» 판정이 원격 체크포인트를 본다 — R330 조사 ③) ⑫ **한 커밋**
//    (force 0 · 실패 = 던짐 · 로컬 0 → 다음에 다시 · BEHIND 로 이어 간다) ⑬ `sync_state` GITHUB = OK + `last_ok_at`(백업 나이 →
//    `BACKUP_STALE` 26h 의 원천 · FORK · SEALED 는 덮지 않는다).
// 🔴 🆕 R475(01 §8 미결 667 ⓐ · R337 DC3 을 뒤집음) — 실전 ∧ 올리기 켬에 스냅숏이 거부되면(크기 · 시크릿 · 원장 판정 · 같은 이름 다른
//    글자) 그 회차는 **커밋하지 않는다**(거부 코드만 보고 · `sync_state` 0 · 바깥 지점 기록 0). 복원은 «지점의 머리 = 바깥 체크포인트»일
//    때만 통과한다 — 지점 없이 체크포인트만 올리면 바깥에 남은 지점이 모두 `RESTORE_ROLLBACK` 이 된다(JSONL 만으로는 장부를 되살리지
//    못한다). 안 올린 날은 다음 회차가 바깥 체크포인트 다음 날부터 이어서 한 커밋에 싣는다(그 회차 = 다음 깨어남 — 바깥이 아직 뒤라
//    같은 날에도 다시 해 본다). 올리기 끔 · 모의 = 지점을 만들지 않으므로 아카이브만 올린다(지금 그대로).
// 🔵 스냅숏 칸 = [kArchiveSnapshotSlot] 하위 폴더 · 돌 때마다 비우고 끝나면 지운다(폰에 쌓이지 않는다 · 보관 개수 = 발주자 199 ⓓ).
// 🔴 원격에 쓰는 것 = 덧붙이기 · 덮어쓰기만(같은 경로) — 지우기 0 · force 0(포트 `ArchiveRemote`).
// 🆕 D9c ⑭(R338 D9d) «지금 백업» 지점 [ArchiveRemoteSyncJob.run] `point` — 새로 뜨지 않고 그 지점을 싣는다 · 지점 머리(날 · 체인 ·
//    epoch) = 로컬 체크포인트일 때만(아니면 `RESTORE_ROLLBACK` — 원격에서 복원되지 않을 지점은 올리지 않는다) · 원격 아카이브가
//    최신이면 **지점만 한 커밋**(같은 머리 → 복원 «같음만» 그대로 · 리스 유효일 때만) · 원격이 뒤면 날 JSONL + 체크포인트 + 지점
//    한 커밋(⑫ 그대로). [ArchiveRemoteSyncJob.backupNow] = 이 폰에 지점을 만들고(take) 곧바로 이 길로 올린다(S09 «지금 백업» 몸통).
// 🆕 R353(01 §8 미결 365 · 368) — 부르는 곳 = 운영 앱 깨어남 뒤 칸(`DailyArchiveRun` — 로컬 하루 한 번 → 이 일 · 잡 표 등록 =
//    미결 408) · S09 «지금 백업»([backupNow] → [backupUploadStepOf] → core `backupNowResultOf`) · 🆕 [ArchivePushReport.remotePoint] =
//    바깥에 있다고 확인한 지점(실은 커밋 뒤 · 같은 매니페스트 확인 뒤) → `backupDir` 의 `remote_point.json`(S09 둘째 원천 ·
//    `BACKUP_STALE` 기준 — 더 새 이름만 · 적기 실패 = 보고 그대로 · 다음에 «이미 있음»으로 다시 적힌다).
// 🆕 R356(01 §8 미결 366 · 결정 W2~W6) — REBASED 원격(정본에 새 기준점 · 원격은 옛 체인) 바로잡기 = 로컬 `regenerateFrom` 의 거울:
//    ⓐ 로컬 아카이브가 아직 새 체인이 아니거나(로컬 체크포인트 체인 ≠ 정본 · 로컬 몫 = `DailyArchiveJob` · 하루 상한) 원격 날이 로컬보다
//    뒤 = 건너뜀(로컬이 따라잡은 뒤 다시) ⓑ 조치 = `derivedSyncActionOf`(REBASED → 첫 날 = 원격 날 이하 새 기준점 중 가장 이른 날 ·
//    리스 · 하루 상한 그대로) ⓒ 올릴 날 = 그 첫 날 ~ 로컬 체크포인트 날(⑨ 대조 · ⑩ 시크릿 그대로) ⓓ 남는 옛 파일 = 그 날 원격 폴더
//    [ArchiveRemote.list] 의 `.jsonl` 중 이번에 싣지 않는 것(행이 없어진 표 · 로컬 `regenerateFrom` 지우기와 같은 줄) ⓔ 지울 것 0 =
//    여느 [ArchiveRemote.commit] · 있음 = [ArchiveRemoteReplace.commitReplacing] 한 커밋(날 + 체크포인트 + 스냅숏 + 지우기) · 지우기를
//    못 하는 원격 = 건너뜀(닫힌 쪽) ⓕ 커밋 뒤 = OK + `last_ok_at` · 재생성 기록 `recordArchiveResync(GITHUB)`(같은 첫 날 · 체인 =
//    로컬 재생성과 같은 id — 다시 적어도 한 행).
// 🆕 R497(01 §8 미결 728) — 커밋은 됐는데 답만 못 받으면(던짐) 다음 깨어남은 «이미 같다»(⑦)로 끝나 그 지점이 폰에 적히지 않았고, 26h 뒤
//    `BACKUP_STALE` 이 거짓으로 섰다. ⑦ 에서 폰의 기록이 바깥 체크포인트보다 옛것이면 바깥의 가장 새 지점을 찾아 적는다 — 🔴 체크포인트와 짝이고
//    온전한 것만([pairedRemoteBackupOf]) · 적는 것은 그 지점의 이름(= 만든 시각)이라 옛 백업은 옛 나이 그대로다. 기록이 이미 새로우면 바깥을 더 부르지
//    않는다(평소 깨어남 = 그대로).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show BackupResultCodes, Clock, RunMode, RunModeIsSim;
import 'package:sqlite3/sqlite3.dart';

import '../local/derived_sync_store.dart';
import '../local/ledger_archive_writer.dart';
import '../migration/ledger_backup_points.dart'
    show recordRemoteBackupPoint, remoteBackupPointOf, takeLedgerBackup;
import '../migration/ledger_backup_remote.dart';
import '../migration/ledger_snapshot.dart'
    show LedgerSnapshot, SnapshotTakeResult;
import '../security/ledger_secret_places.dart'
    show SecretPlace, secretPlacesText;
import '../security/secret_scan.dart' show SecretScanResult, scanForSecrets;

/// 그날 스냅숏을 만드는 칸 — 부르는 쪽이 준 폴더 아래 이 이름의 하위 폴더(돌 때마다 비우고 끝나면 지운다).
const String kArchiveSnapshotSlot = 'archive_daily_snapshot';

/// 원격 아카이브 커밋을 하지 않은 까닭.
enum ArchivePushSkip {
  /// 리스가 없다(기기 id 없음 · epoch 0).
  noLease('운영 권한 없음'),

  /// GITHUB FORK(끈적 · 사람만 해제).
  fork('FORK'),

  /// 리스 봉인.
  sealed('봉인'),

  /// 로컬 체크포인트가 없다(일일 아카이브가 아직 안 돌았다).
  noCheckpoint('로컬 체크포인트 없음'),

  /// 원격이 새 기준점 전 기록인데 아직 바로잡지 못한다(🆕 R356 — 로컬 아카이브가 아직 새 체인 아님 · 원격 날이 로컬보다 뒤 ·
  /// 지울 옛 파일이 있는데 원격이 지우기를 못 함).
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
    this.secretPlaces = const <SecretPlace>[],
    this.mismatchDay,
    this.remotePoint,
    this.removed = const <String>[],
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

  /// 스냅숏을 싣지 않은 까닭 코드(실전 · 모의 = null) — 🆕 R475 올리기 끔(`BACKUP_UPLOAD_OFF`)만 아카이브를 올렸고 · 그 밖은 커밋 0.
  final String? snapshotReject;

  /// 시크릿 스캔 건수(값 0 — [ArchivePushSkip.secretBlocked] · 스냅숏 `BACKUP_SECRET_BLOCKED` 때).
  final int secretFindings;

  /// 🆕 R475(677 G2a-N2) — 시크릿이 든 자리(표 · 한국 날만 · 값과 글자 0 · 찾지 못했으면 빈 목록).
  final List<SecretPlace> secretPlaces;

  /// 어긋난 날([ArchivePushSkip.localMismatch] 때).
  final String? mismatchDay;

  /// 🆕 R353 — 이번에 바깥 저장소에 있다고 확인한 지점 이름(실은 커밋 · 같은 매니페스트가 이미 있음 · 🆕 R497 답을 못 받은 커밋을 찾아 적음 ·
  /// 없음 = null).
  final String? remotePoint;

  /// 🆕 R356(366) — 이번 커밋에서 지운 원격 옛 파일(REBASED 바로잡기 · 차례 = 경로 · 날 · 표 이름만).
  final List<String> removed;

  /// 커밋했나(날 · 또는 «지금 백업» 지점만).
  bool get committed => pushedDays.isNotEmpty || snapshotName != null;

  /// 낼 알림 코드.
  Set<String> get alerts => <String>{if (forkRaised) kDerivedForkAlertCode};

  @override
  String toString() {
    final String rel = relation?.wire ?? '-';
    final String where = secretPlaces.isEmpty
        ? ''
        : ' · ${secretPlacesText(secretPlaces)}';
    if (skipped != null) {
      return 'ArchivePushReport(건너뜀 ${skipped!.label} · $rel'
          '${secretFindings == 0 ? '' : ' · $secretFindings건'}$where)';
    }
    if (hold != null) return 'ArchivePushReport($rel · 미룸 ${hold!.wire})';
    if (inSync) {
      return 'ArchivePushReport($rel · 원격 최신'
          '${snapshotName == null ? '' : ' + 스냅숏'}'
          '${snapshotReject == null ? '' : ' · 스냅숏 $snapshotReject'}$where)';
    }
    if (!committed && snapshotReject != null) {
      return 'ArchivePushReport($rel · 올리지 않음 · 스냅숏 $snapshotReject$where)';
    }
    return 'ArchivePushReport($rel · 올림 ${pushedDays.length}'
        '${removed.isEmpty ? '' : ' · 지움 ${removed.length}'}'
        '${snapshotName == null ? '' : ' + 스냅숏'}'
        '${snapshotReject == null ? '' : ' · 스냅숏 $snapshotReject'})';
  }
}

/// 🆕 «지금 백업» 결과(R338 D9d) — [take] = 이 폰 지점(거부면 원격 0) · [push] = 바깥 올리기 보고(지점을 못 만들었거나 전송
/// 실패면 null) · [pushFailed] = 전송 실패(지점은 이 폰에 남는다 · 원격은 바뀌지 않음).
typedef BackupNowResult = ({
  SnapshotTakeResult take,
  ArchivePushReport? push,
  bool pushFailed,
});

/// 🆕 R353(368 ⓐ · Z8) — «지금 백업» 결과 → 바깥 올리기 갈래(core `backupNowResultOf` 재료 · 화면 · 조립은 고르지 않는다).
/// 지점을 못 만들었으면 null(결과 = 지점 거부 코드). [backupUpload] = 그때 넘긴 운영 설정(참이 아니면 갈래 = 꺼짐 — 아카이브 날
/// 커밋이 미뤄지거나 실패해도 지점은 어차피 바깥으로 가지 않는다).
///
/// 차례 = 꺼짐 → 전송 실패 → 아카이브 시크릿 → 그 밖 건너뜀(리스 없음 · FORK · 봉인 · 체크포인트 없음 · REBASED · 로컬 불일치 = 못 올림 —
/// 사람 몫은 경보가 말한다) → 미룸(리스 · 하루 상한) → 바깥에 있음(실음 · 이미 있음) → 지점 거부 코드(사전 셋) → 그 밖(사본 검증 ·
/// 머리 어긋남) = 못 올림.
BackupUploadStep? backupUploadStepOf(
  BackupNowResult r, {
  required bool? backupUpload,
}) {
  if (r.take.snapshot == null) return null;
  if (backupUpload != true) return BackupUploadStep.off;
  final ArchivePushReport? p = r.push;
  if (r.pushFailed || p == null) return BackupUploadStep.failed;
  if (p.skipped == ArchivePushSkip.secretBlocked) {
    return BackupUploadStep.secretBlocked;
  }
  if (p.skipped != null) return BackupUploadStep.failed;
  if (p.hold != null) return BackupUploadStep.deferred;
  if (p.remotePoint != null) return BackupUploadStep.uploaded;
  return switch (p.snapshotReject) {
    BackupRemoteCodes.uploadOff => BackupUploadStep.off,
    BackupRemoteCodes.tooLarge => BackupUploadStep.tooLarge,
    BackupRemoteCodes.secretBlocked => BackupUploadStep.secretBlocked,
    BackupRemoteCodes.remoteConflict => BackupUploadStep.remoteConflict,
    _ => BackupUploadStep.failed,
  };
}

typedef _SnapshotFiles = ({
  Map<String, Uint8List> files,
  String? name,
  String? reject,
  int findings,
  List<SecretPlace> places,
});

const _SnapshotFiles _noSnapshot = (
  files: <String, Uint8List>{},
  name: null,
  reject: null,
  findings: 0,
  places: <SecretPlace>[],
);

_SnapshotFiles _snapshotReject(
  String? code, {
  int findings = 0,
  List<SecretPlace> places = const <SecretPlace>[],
}) => (
  files: const <String, Uint8List>{},
  name: null,
  reject: code,
  findings: findings,
  places: places,
);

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
  /// [point] = «지금 백업»이 만든 지점(R338 D9d — 새로 뜨지 않고 이것을 싣는다 · 모의 = [ArgumentError]).
  ///
  /// 🆕 [backupDir] = S09 백업 폴더(바깥 지점 기록 `remote_point.json` 자리 · null = 적지 않음).
  ///
  /// 전송 실패 = 던진다(로컬 0 · 다음에 다시).
  Future<ArchivePushReport> run({
    required String? deviceId,
    required int epoch,
    required Future<LeaseVerdict> Function() lease,
    required bool? backupUpload,
    required Directory staging,
    required Directory scratch,
    LedgerSnapshot? point,
    Directory? backupDir,
  }) async {
    if (point != null && mode.isSim) {
      throw ArgumentError.value(
        point.manifestFile.uri.pathSegments.last,
        'point',
        '모의 원장엔 백업 지점이 없다',
      );
    }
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
    final ArchiveCheckpoint? local = _localCheckpoint(deviceId, epoch);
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
    final bool rebased = relation == DerivedRelation.rebased;
    // 🆕 R356 ⓐ — 로컬이 아직 새 체인이 아니거나 원격 날이 로컬보다 뒤 = 로컬이 따라잡은 뒤(망 · 리스 0).
    if (rebased &&
        (there!.authoredDate.compareTo(local.authoredDate) > 0 ||
            canon.chainAt(local.authoredDate) != local.chainHash)) {
      return ArchivePushReport(
        skipped: ArchivePushSkip.rebased,
        relation: relation,
      );
    }
    if (!rebased &&
        there != null &&
        there.authoredDate.compareTo(local.authoredDate) >= 0) {
      _markOk(epoch, now);
      if (point == null) {
        return ArchivePushReport(
          relation: relation,
          inSync: true,
          remotePoint: await _adoptRemotePoint(
            backupDir,
            backupUpload: backupUpload,
            there: there,
            now: now,
          ),
        );
      }
      // 🆕 «지금 백업» — 원격 아카이브 = 로컬 체크포인트 → 지점만 한 커밋(올리기 참 · 리스 유효일 때만 · 망 0 인 것 먼저).
      if (backupUpload != true) {
        return ArchivePushReport(
          relation: relation,
          inSync: true,
          snapshotReject: BackupRemoteCodes.uploadOff,
        );
      }
      if (await lease() != LeaseVerdict.valid) {
        return ArchivePushReport(
          relation: relation,
          inSync: true,
          hold: DerivedHoldReason.leaseNotValid,
        );
      }
      final _SnapshotFiles only = await _snapshotOf(
        point: point,
        backupUpload: backupUpload,
        slot: null,
        scratch: scratch,
        local: local,
        deviceId: deviceId,
        epoch: epoch,
        now: now,
        secrets: await readAllSecretValues(vault),
      );
      if (only.files.isEmpty) {
        _record(backupDir, only.name);
        return ArchivePushReport(
          relation: relation,
          inSync: true,
          snapshotReject: only.reject,
          secretFindings: only.findings,
          secretPlaces: only.places,
          remotePoint: only.name,
        );
      }
      await remote.commit(
        only.files,
        message:
            'backup ${only.name} (${local.authoredDate} · '
            '${local.chainHash.substring(0, 8)})',
      );
      _record(backupDir, only.name);
      return ArchivePushReport(
        relation: relation,
        inSync: true,
        snapshotName: only.name,
        remotePoint: only.name,
      );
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
    final List<(SecretPlace, String)> lines = <(SecretPlace, String)>[];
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
        final String text = utf8.decode(e.value);
        lines.add(((table: e.key, day: s.authoredDate), text));
        outgoing
          ..write(text)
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
        secretPlaces: <SecretPlace>[
          for (final (SecretPlace at, String text) in lines)
            if (scanForSecrets(text, exactValues: secrets).blocked) at,
        ],
      );
    }
    // 🆕 R356 ⓓ ⓔ — REBASED = 그 날 원격 폴더에 남는 옛 `.jsonl`(이번에 싣지 않는 표) · 지우기를 못 하는 원격 = 건너뜀.
    final Set<String> remove = rebased
        ? await _leftovers(days, files)
        : const <String>{};
    final ArchiveRemote to = remote;
    if (remove.isNotEmpty && to is! ArchiveRemoteReplace) {
      return ArchivePushReport(
        skipped: ArchivePushSkip.rebased,
        relation: relation,
      );
    }
    final Directory slot = Directory('${staging.path}/$kArchiveSnapshotSlot');
    _wipe(slot);
    try {
      final _SnapshotFiles snap = await _snapshotOf(
        point: point,
        backupUpload: backupUpload,
        slot: slot,
        scratch: scratch,
        local: local,
        deviceId: deviceId,
        epoch: epoch,
        now: now,
        secrets: secrets,
      );
      // 🔴 🆕 R475(667 ⓐ) — 지점 없는 커밋 금지: 바깥의 마지막 «지점 + 체크포인트» 짝을 그대로 둔다(머리 주석).
      if (!mode.isSim && backupUpload == true && snap.name == null) {
        return ArchivePushReport(
          relation: relation,
          snapshotReject: snap.reject,
          secretFindings: snap.findings,
          secretPlaces: snap.places,
        );
      }
      files.addAll(snap.files);
      final String? carried = snap.files.isEmpty ? null : snap.name;
      final String message =
          'archive $_prefix ${days.first.authoredDate}..${local.authoredDate} '
          '(${local.chainHash.substring(0, 8)})'
          '${rebased ? ' rebased' : ''}'
          '${remove.isEmpty ? '' : ' − ${remove.length}'}'
          '${carried == null ? '' : ' + backup $carried'}';
      if (remove.isEmpty) {
        await remote.commit(files, message: message);
      } else {
        await (to as ArchiveRemoteReplace).commitReplacing(
          files,
          remove: remove,
          message: message,
        );
      }
      _markOk(epoch, now);
      if (rebased) {
        // 🆕 R356 ⓕ — 재생성 기록(GITHUB · 하루 상한 셈 · 로컬 재생성과 같은 첫 날 · 체인 = 같은 id).
        _derived.recordArchiveResync(
          DerivedTarget.github,
          view,
          fromDate: days.first.authoredDate,
          days: days.length,
          chainHash: local.chainHash,
          atUtc: now,
        );
      }
      _record(backupDir, snap.name);
      return ArchivePushReport(
        relation: relation,
        pushedDays: <String>[
          for (final StoredDayStamp s in days) s.authoredDate,
        ],
        snapshotName: carried,
        snapshotReject: snap.reject,
        remotePoint: snap.name,
        removed: remove.toList()..sort(),
      );
    } finally {
      _wipe(slot);
    }
  }

  /// 🆕 «지금 백업»(R338 D9d · S09 몸통) — 이 폰 [dir] 에 지점을 만들고(take · 아카이브 = 로컬 체크포인트) 곧바로 [run] `point` 로
  /// 올린다. 지점을 못 만들면 원격 0 · 🔴 전송 실패는 던지지 않고 [BackupNowResult.pushFailed](지점은 남는다 — 다음 일일 커밋은
  /// 제 지점을 따로 뜬다).
  Future<BackupNowResult> backupNow({
    required String deviceId,
    required int epoch,
    required Future<LeaseVerdict> Function() lease,
    required bool? backupUpload,
    required Directory dir,
    required Directory staging,
    required Directory scratch,
  }) async {
    final SnapshotTakeResult taken = takeLedgerBackup(
      _db,
      dir: dir,
      scratch: scratch,
      archive: _localCheckpoint(deviceId, epoch),
      deviceId: deviceId,
      operatorEpoch: epoch,
      nowUtc: clock.nowUtc(),
    );
    final LedgerSnapshot? point = taken.snapshot;
    if (point == null) return (take: taken, push: null, pushFailed: false);
    try {
      final ArchivePushReport r = await run(
        deviceId: deviceId,
        epoch: epoch,
        lease: lease,
        backupUpload: backupUpload,
        staging: staging,
        scratch: scratch,
        point: point,
        backupDir: dir,
      );
      return (take: taken, push: r, pushFailed: false);
    } on Exception {
      return (take: taken, push: null, pushFailed: true);
    }
  }

  ArchiveCheckpoint? _localCheckpoint(String deviceId, int epoch) =>
      LedgerArchiveWriter(
        _db,
        root: root,
        mode: mode,
        clock: clock,
        writerDeviceId: deviceId,
        operatorEpoch: epoch,
      ).readCheckpoint();

  // 스냅숏 묶음 — 실전 ∧ 올리기 참일 때만 · [point] 가 있으면 그것(머리 = 로컬 체크포인트일 때만) · 없으면 [slot] 에 새로 뜬다 ·
  // 원격에 같은 이름: 같은 매니페스트 = 실을 것 0(거부 아님) · 다르면 `BACKUP_REMOTE_CONFLICT`.
  Future<_SnapshotFiles> _snapshotOf({
    required LedgerSnapshot? point,
    required bool? backupUpload,
    required Directory? slot,
    required Directory scratch,
    required ArchiveCheckpoint local,
    required String deviceId,
    required int epoch,
    required DateTime now,
    required List<String> secrets,
  }) async {
    if (mode.isSim) return _noSnapshot;
    if (backupUpload != true) {
      return _snapshotReject(BackupRemoteCodes.uploadOff);
    }
    final LedgerSnapshot p;
    if (point != null) {
      if (!_sameHead(point.manifest, local)) {
        return _snapshotReject(BackupResultCodes.rollback);
      }
      p = point;
    } else {
      final SnapshotTakeResult taken = takeLedgerBackup(
        _db,
        dir: slot!,
        scratch: scratch,
        archive: local,
        deviceId: deviceId,
        operatorEpoch: epoch,
        nowUtc: now,
      );
      final LedgerSnapshot? fresh = taken.snapshot;
      if (fresh == null) return _snapshotReject(taken.rejectCode);
      p = fresh;
    }
    final BackupRemoteFiles bundle = backupRemoteFilesOf(
      p,
      secretValues: secrets,
      scratch: scratch,
    );
    final Map<String, Uint8List>? add = bundle.files;
    if (add == null) {
      return _snapshotReject(
        bundle.rejectCode,
        findings: bundle.secretFindings,
        places: bundle.secretPlaces,
      );
    }
    final String name = _pointName(p);
    final String manifestPath = backupRemoteManifestPath(name);
    final Uint8List? already = await remote.read(manifestPath);
    if (already == null) {
      return (
        files: add,
        name: name,
        reject: null,
        findings: 0,
        places: const <SecretPlace>[],
      );
    }
    // 같은 매니페스트 = 실을 것 0 · 이름은 남긴다(바깥에 있다 — 🆕 R353 지점 기록).
    return _same(already, add[manifestPath]!)
        ? (
            files: const <String, Uint8List>{},
            name: name,
            reject: null,
            findings: 0,
            places: const <SecretPlace>[],
          )
        : _snapshotReject(BackupRemoteCodes.remoteConflict);
  }

  // 🆕 R353 — 바깥 지점 기록(더 새 이름만 · 🔴 적기 실패 = 보고를 바꾸지 않는다 — 다음 «이미 있음»이 다시 적는다).
  static void _record(Directory? backupDir, String? name) {
    if (backupDir == null || name == null) return;
    try {
      recordRemoteBackupPoint(backupDir, name);
    } on FileSystemException {
      // 기록 = S09 표시 · 나이 재료뿐 — 원격 커밋은 이미 끝났다.
    }
  }

  // 🆕 R497(728) — 원격 최신인데 폰의 지점 기록이 바깥 체크포인트보다 옛것 = 답을 못 받은 커밋일 수 있다 → 바깥에서 확인한 이름을 적는다
  // (적은 이름 · 적을 것이 없거나 확인하지 못함 = null). 🔴 못 읽음 = 적지 않는다 — 다음 깨어남이 다시 보고, 끝내 못 보면 `BACKUP_STALE` 이 선다.
  Future<String?> _adoptRemotePoint(
    Directory? backupDir, {
    required bool? backupUpload,
    required ArchiveCheckpoint there,
    required DateTime now,
  }) async {
    if (mode.isSim || backupUpload != true || backupDir == null) return null;
    final String? was = remoteBackupPointOf(backupDir);
    final DateTime? committed = DateTime.tryParse(there.committedAt);
    if (was != null &&
        committed != null &&
        was.compareTo(backupSnapshotNameOf(committed)) >= 0) {
      return null;
    }
    final String? name;
    try {
      name = await pairedRemoteBackupOf(remote, checkpoint: there, nowUtc: now);
    } on Exception {
      return null;
    }
    _record(backupDir, name);
    return name;
  }

  // 지점 이름 = 매니페스트 파일 이름 앞(`{이름}.manifest.json` — 꼴이 아니면 원격 경로가 거부한다).
  static String _pointName(LedgerSnapshot p) {
    final String base = p.manifestFile.uri.pathSegments.last;
    return base.substring(0, base.length - '.manifest.json'.length);
  }

  static bool _sameHead(BackupManifest m, ArchiveCheckpoint cp) =>
      m.authoredDate == cp.authoredDate &&
      m.chainHash == cp.chainHash &&
      m.operatorEpoch == cp.operatorEpoch;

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

  // 🆕 R356 ⓓ — 올릴 날마다 원격 날 폴더의 `.jsonl` 중 이번 묶음 [files] 에 없는 것(행이 없어진 표의 옛 파일 · 로컬
  // `regenerateFrom` 지우기와 같은 줄 — 표 아닌 파일은 둔다) · 목록 실패 = 던짐(로컬 0 · 다음에 다시).
  Future<Set<String>> _leftovers(
    List<StoredDayStamp> days,
    Map<String, Uint8List> files,
  ) async {
    final Set<String> out = <String>{};
    for (final StoredDayStamp s in days) {
      final String dir = archiveDayDir(_prefix, s.authoredDate);
      for (final String name in await remote.list(dir)) {
        if (!name.endsWith('.jsonl')) continue;
        final String path = '$dir/$name';
        if (!files.containsKey(path)) out.add(path);
      }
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
