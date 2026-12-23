// M9 S09 백업·복원 VM · «지금 백업» 결과(E11q-c2 · 설계 13 §8 R201 · 01 §33 K110~K112 · K132 · K133 · 미결 199).
//
// 🔴 [backupVmOf] = 두 원천 중 기기 안 몫만 — X1 스냅숏 매니페스트 목록(지점 · 마지막 백업 · 나이). 바깥 올리기(아카이브 push 나이 ·
//    `backup_upload` D9 ✅ 2026-12-03 올린다) = 올리기 배선 전(R330 D9d · 계약 창) → 칸 없음 · 고지 «이 폰 안에만» = 지금 사실
//    (지어내지 않는다 · 미결 199 ⓐ ⓕ).
// 🔴 버튼(`backupRunNow{}`) = `take` 가 받아 줄 때만 — live 원장 ∧ 스탬프 ≥ 1 ∧ 아카이브 `IN_SYNC`(K133 · 미결 199 ⓑ ⓒ) ∧
//    낼 창구 있음 ∧ 잠김 아님. 아니면 버튼 부재 + 까닭 한 줄(고지) — 화면은 분기하지 않는다.
// 🔴 나이 = 가장 새 지점의 만든 시각 · 임계 = `BACKUP_STALE` 와 같은 26h([kBackupStaleAfter]) · 배지 «지금 백업을 눌러 주세요» =
//    누를 수 있는 판(live · 스탬프 · IN_SYNC)에서만.
// 🔴 지점 행 = 받은 매니페스트를 새것부터 · 해시 앞 8 = 엔진이 자른다 · 상태 줄 «복원 검증 통과» = 그 지점 머리(날 · 체인 · epoch)가
//    지금 아카이브 체크포인트와 같다(새 폰 복원 판정의 «같음만» — 만든 때 4중 검증 통과 ∧ 아카이브가 그 뒤 움직이지 않음).
// 🔴 [backupRunResultOf] = 표본(`m9/backup_action_results`) 글자에서 «(합성) » 만 뺀 것 · 코드 = `take` 가 낸 글자 그대로.
// 🔴 스냅숏 이름 = 만든 시각(UTC 분 · [backupSnapshotNameOf]) — 매니페스트에 시각 칸이 없어서(SPEC ⑧) 이름이 시각을 가진다.
// 🆕 368 ⓐ(설계 13 §8 R353 Z7 · 계약 v1.50 §58 K475) — 둘째 원천 = [BackupScreenFacts.remote](바깥 올리기 켬 · 바깥 저장소에 있는
//    마지막 지점 시각 · null = 올리기 배선 없음 → 위 글자 그대로). 켬 = 마지막 백업 = 기기 안 · 바깥 지점 중 새것 + «· 바깥 저장소에
//    올림/못 올림»(올림 = 바깥 지점이 가장 새 지점) · 못 올림 = WATCH + «바깥 저장소에는 {시각} 지점까지만 …» · 꺼짐 = 기기 안만 ·
//    INFO(오래됨 = WATCH) + 꺼짐 고지 · 🔴 새 칸 0(K112 묶음) · «새 폰에서 받을 수 있다» 약속 글자 0(받기 = D9f 뒤 엔진 판정).
// 🆕 368 ⓐ(Z8) — [backupNowResultOf] = 지점 만들기 결과(거부 = [backupRunResultOf] 그대로) 다음 바깥 올리기 갈래 [BackupUploadStep] →
//    표본 `m9/backup_upload_action_results` 7행 글자(«(합성) » 만 뺀 것) · 갈래 고르기 = data_sync(`backupUploadStepOf`).

import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        AppRoutes,
        AsOf,
        AsOfSource,
        BackupUploadResultCodes,
        BackupVm,
        LinkAction,
        RestorePointRow,
        SettingsActionCall,
        SettingsActionId,
        SettingsResultCodes,
        TradeDate,
        UiLevel;

import '../migration/backup_manifest.dart'
    show BackupManifest, RestoreReason, SnapshotCodes;
import '../migration/migration_plan.dart' show MigrationStartCodes;
import 'ledger_archive.dart' show ArchiveCheckpoint, BackupAge;
import 'ledger_views.dart' show kstDateText;

/// 백업 화면 기준 유효 시간(표본 26시간).
const Duration kBackupScreenStaleAfter = Duration(hours: 26);

/// S09 글자(엔진 · 표본 `m9/backup*` 그대로).
abstract final class BackupScreenTexts {
  /// 한 번도 만들지 않았다(live).
  static const String never = '아직 백업한 적이 없습니다';

  /// 모의 원장.
  static const String simNever = '백업 기록 없음';

  /// 마지막 백업 앞머리(뒤 = 한국 `MM-DD HH:mm`).
  static const String lastPrefix = '마지막 백업 ';

  /// 나이 배지(26h 초과 · 누를 수 있는 판).
  static const String ageBadge = '마지막 백업이 오래됐습니다. 지금 백업을 눌러 주세요.';

  /// 고지 — 기기 안만(바깥 올리기 = D9 미정).
  static const String notice = '백업은 이 폰 안에만 있습니다. 폰을 잃어버리면 백업도 함께 사라집니다.';

  /// 고지 — 모의 원장(`X1_LIVE_ONLY`).
  static const String simNotice =
      '모의투자 장부는 백업하지 않습니다. 실전으로 전환한 뒤 실전 장부에서 만듭니다.';

  /// 고지 — 스탬프 0(`SNAPSHOT_NO_STAMP` 결과 글자와 같다).
  static const String noStampNotice = '아직 마감된 장부가 없어 백업할 것이 없습니다.';

  /// 🆕 고지 — 아카이브 `IN_SYNC` 전(K133 · 표본 없음 — 엔진 글자 · 결과 `RESTORE_ROLLBACK` 과 같은 축).
  static const String archiveWaitNotice =
      '외부 보관 기록과 아직 맞춰지지 않아 지금은 백업할 수 없습니다. 기록 보관이 끝나면 «지금 백업» 버튼이 나타납니다.';

  /// 버튼.
  static const String run = '지금 백업';

  /// 지점 0.
  static const String pointsEmpty = '아직 만든 복원 지점이 없습니다.';

  /// 지점 상태 — 지금 아카이브와 같은 머리.
  static const String pointVerified = '복원 검증 통과';

  /// X1 기기 이전 링크.
  static const String migration = '폰을 바꾸시나요? 기기 이전 안내 보기';

  /// 운영 등급 생체 «보기만»(미결 169 — 조립이 관문을 세울 때 넘긴다 · 지금 0).
  static const String locked = '생체 인증을 하지 않아 보기만 됩니다. 이 화면을 다시 열면 인증할 수 있습니다.';

  /// 🆕 마지막 백업 뒤 — 가장 새 지점이 바깥 저장소에 있다(표본 `m9/backup_uploaded`).
  static const String uploadedSuffix = ' · 외부 저장소에 올림';

  /// 🆕 마지막 백업 뒤 — 가장 새 지점이 바깥 저장소에 없다(표본 `m9/backup_upload_failed`).
  static const String notUploadedSuffix = ' · 외부 저장소에 못 올림';

  /// 🆕 고지 — 가장 새 지점이 바깥 저장소에도 있다(표본 `m9/backup_uploaded`).
  static const String uploadedNotice = '백업은 이 폰과 비공개 기록 저장소에 있습니다.';

  /// 🆕 고지 — 바깥 저장소의 마지막 지점이 가장 새 지점보다 앞(표본 `m9/backup_upload_failed` · 가운데 = 한국 `MM-DD HH:mm`).
  static String remoteBehindNotice(String at) =>
      '외부 저장소에는 $at 지점까지만 있습니다. 지금 백업을 다시 눌러 주세요.';

  /// 🆕 고지 — 바깥 저장소에 올린 지점이 아직 없다(표본 없음 — 엔진 글자 · 못 올림과 같은 축).
  static const String remoteNoneNotice =
      '외부 저장소에는 아직 올린 복원 지점이 없습니다. 지금 백업을 눌러 주세요.';

  /// 🆕 고지 — 바깥 올리기 꺼짐(표본 `m9/backup_upload_off`).
  static const String uploadOffNotice =
      '외부 업로드가 꺼져 있어 백업은 이 폰 안에만 있습니다. 폰을 잃어버리면 백업도 함께 사라집니다.';
}

/// «지금 백업» 결과 글자(표본 `m9/backup_action_results` 에서 «(합성) » 만 뺀 것).
abstract final class BackupRunTexts {
  /// 접수(지점 하나 만듦).
  static const String done = '이 폰 안에 복원 지점을 하나 만들었습니다.';

  /// 생체 없음.
  static const String biometric = '생체 인증이 없어 백업하지 않았습니다.';

  /// `X1_LIVE_ONLY`.
  static const String liveOnly = '모의투자 장부는 백업하지 않습니다. 실전 장부에서만 만듭니다.';

  /// `SNAPSHOT_NO_STAMP`.
  static const String noStamp = BackupScreenTexts.noStampNotice;

  /// `SNAPSHOT_EXISTS`.
  static const String exists = '같은 시각의 복원 지점이 이미 있습니다. 잠시 뒤 다시 눌러 주세요.';

  /// `RESTORE_UNREADABLE`.
  static const String unreadable = '만든 백업을 다시 읽을 수 없어 지웠습니다. 저장 공간을 확인해 주세요.';

  /// `RESTORE_SCHEMA_SKEW`.
  static const String schemaSkew = '장부 형식이 앱과 맞지 않아 백업을 멈췄습니다. 앱을 업데이트해 주세요.';

  /// `RESTORE_SQLITE_INTEGRITY`.
  static const String sqliteIntegrity = '장부 파일 점검에서 오류가 나와 백업을 멈췄습니다.';

  /// `RESTORE_CHAIN_INVALID`.
  static const String chainInvalid =
      '장부의 날짜별 확인값이 이어지지 않아 백업을 멈췄습니다. 진단 화면에서 장부를 확인해 주세요.';

  /// `RESTORE_ROLLBACK`.
  static const String rollback =
      '외부 보관 기록과 아직 맞춰지지 않아 백업을 미뤘습니다. 그날 기록 보관이 끝난 뒤 다시 눌러 주세요.';
}

/// 🆕 «지금 백업» 바깥 올리기 결과 글자(표본 `m9/backup_upload_action_results` 에서 «(합성) » 만 뺀 것 · 368 ⓐ).
abstract final class BackupNowTexts {
  /// 올림(이번 커밋 · 또는 같은 지점이 이미 바깥에 있음).
  static const String uploaded = '복원 지점을 만들어 외부 저장소에 올렸습니다.';

  /// 못 올림(전송 실패 · 연결 없음 · 아카이브 건너뜀 · 검증 실패).
  static const String failed =
      '복원 지점은 만들었지만 외부 저장소에 올리지 못했습니다. 만든 백업은 이 폰에 남아 있습니다. 잠시 뒤 다시 눌러 주세요.';

  /// 미룸(리스 · 하루 상한).
  static const String deferred = '복원 지점을 만들었습니다. 외부 저장소에는 다음 백업 때 함께 올립니다.';

  /// `BACKUP_UPLOAD_OFF`.
  static const String off = '복원 지점을 이 폰 안에만 만들었습니다. 외부 업로드가 꺼져 있습니다.';

  /// `BACKUP_TOO_LARGE`.
  static const String tooLarge =
      '복원 지점이 너무 커서 외부 저장소에 올리지 않았습니다. 만든 백업은 이 폰에 남아 있습니다.';

  /// `BACKUP_SECRET_BLOCKED`.
  static const String secretBlocked =
      '복원 지점에서 비밀번호나 키처럼 보이는 글자가 있어 외부 저장소에 올리지 않았습니다. 만든 백업은 이 폰에 남아 있습니다.';

  /// `BACKUP_REMOTE_CONFLICT`.
  static const String remoteConflict =
      '외부 저장소에 같은 이름의 다른 지점이 있어 덮어쓰지 않았습니다. 만든 백업은 이 폰에 남아 있습니다.';
}

/// 🆕 «지금 백업» 바깥 올리기 한 번의 갈래(368 ⓐ · 고르는 곳 = data_sync `backupUploadStepOf` — 화면 · 조립은 고르지 않는다).
enum BackupUploadStep {
  /// 올림(이번 커밋 · 또는 같은 지점이 이미 바깥에 있음 — 멱등).
  uploaded,

  /// 못 올림 — 지점은 이 폰에(전송 실패 · 연결 없음 · 아카이브 건너뜀 · 사본 검증 실패 · 머리 어긋남).
  failed,

  /// 미룸(리스 · 하루 상한) — 다음 백업 때 함께.
  deferred,

  /// `BACKUP_UPLOAD_OFF`.
  off,

  /// `BACKUP_TOO_LARGE`.
  tooLarge,

  /// `BACKUP_SECRET_BLOCKED`(아카이브 · 지점 어느 쪽이든 시크릿 스캔이 막음).
  secretBlocked,

  /// `BACKUP_REMOTE_CONFLICT`.
  remoteConflict,
}

/// 🆕 S09 둘째 원천(368 ⓐ · 조립 = data_sync `backupScreenFactsOf`).
final class BackupRemoteFacts {
  /// 만든다.
  const BackupRemoteFacts({required this.uploadOn, this.lastPointAtUtc});

  /// 바깥 올리기 켬(운영 설정 `migration.backup_upload` 참 — 거짓 · 못 읽음 = 꺼짐).
  final bool uploadOn;

  /// 바깥 저장소에 있다고 이 폰이 확인한 마지막 지점의 만든 시각(이름 · 없음 = null).
  final DateTime? lastPointAtUtc;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 한국 `MM-DD HH:mm`.
String _kstShort(DateTime utc) {
  final DateTime k = utc.toUtc().add(const Duration(hours: 9));
  return '${_two(k.month)}-${_two(k.day)} ${_two(k.hour)}:${_two(k.minute)}';
}

final RegExp _snapshotName = RegExp(
  r'^bk_(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})Z$',
);

/// 🔴 스냅숏 이름 = 만든 시각(UTC · 분) `bk_YYYYMMDDTHHmmZ` — 같은 분에 다시 누르면 `SNAPSHOT_EXISTS`(덮지 않는다).
String backupSnapshotNameOf(DateTime nowUtc) {
  final DateTime u = nowUtc.toUtc();
  return 'bk_${u.year.toString().padLeft(4, '0')}${_two(u.month)}${_two(u.day)}'
      'T${_two(u.hour)}${_two(u.minute)}Z';
}

/// 스냅숏 이름 → 만든 시각(UTC) · 이 꼴이 아니면 null(백업 지점이 아니다).
DateTime? backupSnapshotTimeOf(String name) {
  final RegExpMatch? m = _snapshotName.firstMatch(name);
  if (m == null) return null;
  final List<int> v = <int>[for (int i = 1; i <= 5; i++) int.parse(m[i]!)];
  final DateTime t = DateTime.utc(v[0], v[1], v[2], v[3], v[4]);
  // 달력에 없는 날(02-30 등)은 DateTime 이 넘겨 버린다 — 되쓴 이름이 같아야 지점이다.
  return backupSnapshotNameOf(t) == name ? t : null;
}

/// S09 복원 지점 사실 1(목록 함수가 매니페스트에서 읽는다).
final class BackupPointFacts {
  /// 만든다.
  const BackupPointFacts({
    required this.code,
    required this.createdAtUtc,
    required this.manifest,
  });

  /// 지점 코드(스냅숏 이름 · 화면 미참조).
  final String code;

  /// 만든 시각(이름).
  final DateTime createdAtUtc;

  /// 매니페스트(SPEC ⑧).
  final BackupManifest manifest;
}

/// S09 사실.
final class BackupScreenFacts {
  /// 만든다.
  const BackupScreenFacts({
    required this.liveLedger,
    required this.stamped,
    required this.archiveInSync,
    required this.archive,
    required this.points,
    required this.canRun,
    required this.migrationLinkable,
    required this.nowUtc,
    this.lockedLabel,
    this.remote,
  });

  /// 화면 원장이 live 원장 파일이다(`application_id` — `take` 와 같은 판정).
  final bool liveLedger;

  /// 스탬프(`ledger_daily_hash`)가 하나라도 있다.
  final bool stamped;

  /// 정본 ↔ 아카이브 체크포인트 = `IN_SYNC`(`take` 와 같은 판정).
  final bool archiveInSync;

  /// 지금 아카이브 체크포인트(없음 = null · 지점 상태 줄 재료).
  final ArchiveCheckpoint? archive;

  /// 복원 지점(차례 무관 — 엔진이 새것부터 놓는다).
  final List<BackupPointFacts> points;

  /// «지금 백업»을 낼 창구가 있나(설정 동작 · 이 기기 id).
  final bool canRun;

  /// X1 기기 이전 화면 본문이 있나(조립 앱 레지스트리).
  final bool migrationLinkable;

  /// 지금(기준 줄 · 나이).
  final DateTime nowUtc;

  /// 운영 등급 생체 «보기만»(미결 169 · non-null ⇒ 버튼 · 링크 부재).
  final String? lockedLabel;

  /// 🆕 바깥 올리기(368 ⓐ · null = 배선 없음 → 기기 안 글자 그대로).
  final BackupRemoteFacts? remote;
}

bool _sameHead(BackupManifest m, ArchiveCheckpoint? cp) =>
    cp != null &&
    m.authoredDate == cp.authoredDate &&
    m.chainHash == cp.chainHash &&
    m.operatorEpoch == cp.operatorEpoch;

// 🆕 368 ⓐ — 바깥 올리기 갈래: 가장 새 지점 · 마지막 백업 뒤 글자 · 고지 · 바깥이 뒤인가 · 꺼짐인가.
typedef _Upload = ({
  DateTime? newest,
  String suffix,
  String notice,
  bool behind,
  bool off,
});

_Upload _uploadOf(BackupRemoteFacts? r, DateTime? local) {
  if (r == null) {
    return (
      newest: local,
      suffix: '',
      notice: BackupScreenTexts.notice,
      behind: false,
      off: false,
    );
  }
  if (!r.uploadOn) {
    return (
      newest: local,
      suffix: '',
      notice: BackupScreenTexts.uploadOffNotice,
      behind: false,
      off: true,
    );
  }
  final DateTime? there = r.lastPointAtUtc;
  final bool uploaded =
      there != null && (local == null || !there.isBefore(local));
  final DateTime? newest = uploaded ? there : local;
  return (
    newest: newest,
    suffix: newest == null
        ? ''
        : uploaded
        ? BackupScreenTexts.uploadedSuffix
        : BackupScreenTexts.notUploadedSuffix,
    notice: uploaded
        ? BackupScreenTexts.uploadedNotice
        : there == null
        ? BackupScreenTexts.remoteNoneNotice
        : BackupScreenTexts.remoteBehindNotice(_kstShort(there)),
    behind: newest != null && !uploaded,
    off: false,
  );
}

/// 🔴 S09 VM.
BackupVm backupVmOf(BackupScreenFacts f) {
  final String day = kstDateText(f.nowUtc);
  final AsOf asOf = AsOf(
    observedAt: f.nowUtc.toUtc(),
    tradeDate: TradeDate(day),
    source: AsOfSource.localSqlite,
    staleAfter: kBackupScreenStaleAfter,
    label: '백업 기준 $day',
  );
  final bool locked = f.lockedLabel != null;
  if (!f.liveLedger) {
    return BackupVm(
      lastBackupText: BackupScreenTexts.simNever,
      level: UiLevel.info,
      noticeText: BackupScreenTexts.simNotice,
      lockedLabel: f.lockedLabel,
      points: const <RestorePointRow>[],
      pointsEmptyLabel: BackupScreenTexts.pointsEmpty,
      asOf: asOf,
    );
  }
  final List<BackupPointFacts> points = <BackupPointFacts>[...f.points]
    ..sort(
      (BackupPointFacts a, BackupPointFacts b) =>
          b.createdAtUtc.compareTo(a.createdAtUtc),
    );
  final DateTime? local = points.isEmpty ? null : points.first.createdAtUtc;
  final _Upload up = _uploadOf(f.remote, local);
  final DateTime? newest = up.newest;
  final bool takeable = f.stamped && f.archiveInSync;
  final bool stale =
      newest != null &&
      BackupAge(f.nowUtc.toUtc().difference(newest.toUtc())).stale;
  return BackupVm(
    lastBackupText: newest == null
        ? BackupScreenTexts.never
        : '${BackupScreenTexts.lastPrefix}${_kstShort(newest)}${up.suffix}',
    ageBadgeText: stale && takeable ? BackupScreenTexts.ageBadge : null,
    level: newest == null
        ? UiLevel.info
        : stale || up.behind
        ? UiLevel.watch
        : up.off
        ? UiLevel.info
        : UiLevel.ok,
    noticeText: !f.stamped
        ? BackupScreenTexts.noStampNotice
        : !f.archiveInSync
        ? BackupScreenTexts.archiveWaitNotice
        : up.notice,
    runAction: takeable && f.canRun && !locked
        ? const SettingsActionCall(
            id: SettingsActionId.backupRunNow,
            args: <String, String>{},
            label: BackupScreenTexts.run,
          )
        : null,
    lockedLabel: f.lockedLabel,
    points: <RestorePointRow>[
      for (final BackupPointFacts p in points)
        RestorePointRow(
          code: p.code,
          label:
              '${_kstShort(p.createdAtUtc)} 만듦 · '
              '${p.manifest.authoredDate.substring(5)} 장부까지',
          chainHashText: p.manifest.chainHash.substring(0, 8),
          stateLabel: _sameHead(p.manifest, f.archive)
              ? BackupScreenTexts.pointVerified
              : null,
        ),
    ],
    pointsEmptyLabel: points.isEmpty ? BackupScreenTexts.pointsEmpty : null,
    migrationLink: f.migrationLinkable && !locked
        ? const LinkAction(
            label: BackupScreenTexts.migration,
            deepLink: AppRoutes.x1Migration,
          )
        : null,
    asOf: asOf,
  );
}

/// 🔴 «지금 백업» 결과 — [rejectCode] null = 접수(OK) · `take` 거부 코드 8 · 생체 = 표본 글자 · 그 밖 = [ArgumentError]
/// (`take` 에서 나올 수 없는 `RESTORE_SHA_MISMATCH` · `RESTORE_MANIFEST_MISMATCH` 포함 — K132 · 지어내지 않는다).
ActionResult backupRunResultOf({
  required String actionRunId,
  required String? rejectCode,
}) {
  final (UiLevel level, String headline) = switch (rejectCode) {
    null => (UiLevel.ok, BackupRunTexts.done),
    SettingsResultCodes.biometricUnavailable => (
      UiLevel.blocked,
      BackupRunTexts.biometric,
    ),
    MigrationStartCodes.liveOnly => (UiLevel.info, BackupRunTexts.liveOnly),
    SnapshotCodes.noStamp => (UiLevel.info, BackupRunTexts.noStamp),
    SnapshotCodes.exists => (UiLevel.info, BackupRunTexts.exists),
    _ when rejectCode == RestoreReason.unreadable.wire => (
      UiLevel.act,
      BackupRunTexts.unreadable,
    ),
    _ when rejectCode == RestoreReason.schemaSkew.wire => (
      UiLevel.act,
      BackupRunTexts.schemaSkew,
    ),
    _ when rejectCode == RestoreReason.sqliteIntegrity.wire => (
      UiLevel.blocked,
      BackupRunTexts.sqliteIntegrity,
    ),
    _ when rejectCode == RestoreReason.chainInvalid.wire => (
      UiLevel.blocked,
      BackupRunTexts.chainInvalid,
    ),
    _ when rejectCode == RestoreReason.rollback.wire => (
      UiLevel.watch,
      BackupRunTexts.rollback,
    ),
    _ => throw ArgumentError.value(rejectCode, 'rejectCode', '백업 결과 사전 밖'),
  };
  return ActionResult(
    actionRunId: actionRunId,
    id: SettingsActionId.backupRunNow,
    level: level,
    headline: headline,
    reasonCode: rejectCode,
    retryable: false,
  );
}

/// 🆕 «지금 백업» 결과 — 바깥 올리기 배선이 있는 판(368 ⓐ · Z8). [takeReject] = 지점 만들기 거부 코드(있으면 [backupRunResultOf]
/// 그대로 · [upload] 무시) · 지점을 만들었으면 [upload] = 바깥 올리기 갈래(없음 = [ArgumentError] — 지어내지 않는다) →
/// 표본 `m9/backup_upload_action_results` 글자 · 레벨 · 코드(사전 넷 = 그 코드 · 나머지 = null) · 재시도 0.
ActionResult backupNowResultOf({
  required String actionRunId,
  required String? takeReject,
  required BackupUploadStep? upload,
}) {
  if (takeReject != null) {
    return backupRunResultOf(actionRunId: actionRunId, rejectCode: takeReject);
  }
  if (upload == null) {
    throw ArgumentError.notNull('upload');
  }
  final (UiLevel level, String headline, String? code) = switch (upload) {
    BackupUploadStep.uploaded => (UiLevel.ok, BackupNowTexts.uploaded, null),
    BackupUploadStep.failed => (UiLevel.watch, BackupNowTexts.failed, null),
    BackupUploadStep.deferred => (UiLevel.info, BackupNowTexts.deferred, null),
    BackupUploadStep.off => (
      UiLevel.info,
      BackupNowTexts.off,
      BackupUploadResultCodes.uploadOff,
    ),
    BackupUploadStep.tooLarge => (
      UiLevel.act,
      BackupNowTexts.tooLarge,
      BackupUploadResultCodes.tooLarge,
    ),
    BackupUploadStep.secretBlocked => (
      UiLevel.blocked,
      BackupNowTexts.secretBlocked,
      BackupUploadResultCodes.secretBlocked,
    ),
    BackupUploadStep.remoteConflict => (
      UiLevel.act,
      BackupNowTexts.remoteConflict,
      BackupUploadResultCodes.remoteConflict,
    ),
  };
  return ActionResult(
    actionRunId: actionRunId,
    id: SettingsActionId.backupRunNow,
    level: level,
    headline: headline,
    reasonCode: code,
    retryable: false,
  );
}
