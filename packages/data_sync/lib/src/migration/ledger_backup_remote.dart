// X1 원장 백업 바깥 올리기 · 받기 — 원격 무관 몫(D9 · 설계 13 §8 R330 D9a · SPEC v2.48 04 §3-1 v2.45 ⑧ ·
// 02 §4 `operations.migration.backup_upload: true` · 06 M4-5 «DB 백업» · 01 §8 미결 199 ⓕ · 218 ⓔ).
//
// 🔴 올리는 곳 = 별도 **비공개** 아카이브 저장소만(SPEC ⑧) — 실물 전송(GitHub · 토큰 = 폰 Keystore) = [ArchiveRemote] 를
//    구현하는 `GithubArchiveRemote`(R336 · R330 D9b) · 여기는 «무엇을 · 어디에 · 언제 거부하나»만 정한다.
// 🔴 원격 자리 = `backup/{이름}.sqlite` + `backup/{이름}.manifest.json`(이름 = 만든 시각 `bk_YYYYMMDDTHHmmZ` · live 만 — X1 = 실전
//    파일만) · 두 파일 = **한 커밋**(매니페스트 = 있음 표식 · 반쪽 지점 0).
// 🔴 올리기 차례(나쁜 쪽 먼저 · 원격을 부르기 전에 다 본다) = 설정 `backup_upload` 가 참 → 리스 유효(파생 쓰기 = 리스) →
//    아카이브 파생 상태가 FORK · 봉인 아님(쓰기 즉시 정지 · SPEC ⑤) → 로컬 바이트 = 매니페스트 sha → 크기(GitHub 파일 상한) →
//    시크릿 스캔(M4-6 — 바깥으로 나가는 것은 전부) → 원격에 같은 이름 매니페스트: 같은 글자 = 이미 올림(멱등) · 다른 글자 =
//    거부(덮지 않는다 · force 0) → 커밋.
// 🔴 받기 = 매니페스트 → 바이트 → sha = 매니페스트(맞지 않으면 아무것도 쓰지 않는다) → 받은 자리(inbox)에 `.partial` → 이름 바꾸기
//    (스냅숏 먼저 · 매니페스트 마지막) · 복원 검증 4중 · live 자리 놓기 = `restoreLiveLedger`(받은 지점 + 원격 체크포인트).
// 🟡 계약 등재(이 글자들 · 알림) = 계약 창(R330 ⓔ) · 부르는 곳(S09 «지금 백업» · 일일 아카이브 커밋 · X1 4단계 · 새 폰 받기 ·
//    비상 복원) = 다음 조각들 — 지금 앱에서 부르는 곳 0.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:domain_contracts/domain_contracts.dart'
    show BackupResultCodes, BackupUploadResultCodes, X1RestoreResultCodes;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../security/ledger_secret_places.dart' show SecretPlace, secretPlacesIn;
import '../security/secret_scan.dart' show SecretScanResult, scanForSecrets;
import 'ledger_snapshot.dart'
    show LedgerSnapshot, manifestFileOf, readSnapshotCopy, snapshotFileOf;

/// 비공개 아카이브 저장소 포트 — 🔴 실물(GitHub) = `GithubArchiveRemote`(R336) · 덧붙이기만(force 0).
abstract interface class ArchiveRemote {
  /// [path](저장소 루트 기준 · `/` 구분)의 바이트 — 없음 = null · 전송 실패 = 던진다.
  Future<Uint8List?> read(String path);

  /// [dir] 바로 아래 파일 이름 — 폴더 없음 = 빈 목록 · 전송 실패 = 던진다.
  Future<List<String>> list(String dir);

  /// [files](경로 → 바이트)를 **한 커밋**으로 더한다(지금 머리 위 · 강제 0) — 실패 = 던진다(아무것도 바뀌지 않음).
  Future<void> commit(Map<String, Uint8List> files, {required String message});
}

/// 🆕 R356(01 §8 미결 366 ⓑ) — 한 커밋에서 옛 파일도 지우는 원격(REBASED 원격 아카이브 바로잡기만 쓴다 · 실물 =
/// `GithubArchiveRemote` — Git Data API 트리 항목 `sha: null`).
///
/// 🔴 [ArchiveRemote](덧붙이기 · 덮어쓰기만)에 더하지 않고 따로 둔다 — 지우기는 «새 기준점 뒤 그 날 표가 줄어 남는 옛 파일»
/// 하나뿐이다. 이것을 구현하지 않은 원격은 지울 것이 생기면 REBASED 를 건너뛴다(닫힌 쪽 · 26h 뒤 `BACKUP_STALE`).
abstract interface class ArchiveRemoteReplace implements ArchiveRemote {
  /// [files] 를 더하고(같은 경로 = 덮음) [remove] 를 지우는 **한 커밋**(지금 머리 위 · 강제 0).
  ///
  /// [remove] = 지금 머리에 **있는** 파일만(없는 파일 = 원격이 거부 → 던짐 — 부르는 쪽은 방금 [list] 로 본 것만 넣는다) ·
  /// [files] 와 같은 경로 = [ArgumentError](망 0) · 실패 = 던진다(아무것도 바뀌지 않음).
  Future<void> commitReplacing(
    Map<String, Uint8List> files, {
    required Set<String> remove,
    required String message,
  });
}

/// 원격 백업 폴더(live 만).
const String kBackupRemoteDir = 'backup';

/// 🔴 한 파일 상한 — GitHub 가 받지 않는 크기(100 MiB · 플랫폼 사실 · 새 수치 아님).
const int kBackupRemoteMaxBytes = 100 * 1024 * 1024;

/// 원격 스냅숏 경로.
String backupRemoteSnapshotPath(String name) =>
    '$kBackupRemoteDir/${_backupName(name)}.sqlite';

/// 원격 매니페스트 경로.
String backupRemoteManifestPath(String name) =>
    '$kBackupRemoteDir/${_backupName(name)}.manifest.json';

String _backupName(String name) {
  if (backupSnapshotTimeOf(name) == null) {
    throw ArgumentError.value(name, 'name', '백업 이름 꼴(bk_YYYYMMDDTHHmmZ)');
  }
  return name;
}

/// 올리기 · 받기 거부 코드 — 🆕 R353(01 §8 미결 381 ⓐ) 올리기 다섯 = 계약 `BackupUploadResultCodes`(v1.50 §58 K473) 참조 ·
/// 나머지 다섯 = 있는 글자 그대로(계약 사전 주석과 같다 · 대조 시험 = `ledger_backup_remote_test`).
abstract final class BackupRemoteCodes {
  /// 설정 `operations.migration.backup_upload` 가 참이 아니다(거짓 · 없음).
  static const String uploadOff = BackupUploadResultCodes.uploadOff;

  /// 리스가 유효하지 않다(파생 쓰기 = 리스).
  static const String leaseInvalid = kLeaseInvalidCode;

  /// 아카이브 파생이 갈라졌다(끈적 · 사람만 해제).
  static const String archiveFork = kDerivedForkAlertCode;

  /// 아카이브 파생 봉인(`DerivedSyncStatus.sealed` 글자).
  static const String archiveSealed = 'SEALED';

  /// 로컬 스냅숏을 읽을 수 없다 · 받은 매니페스트를 읽을 수 없다.
  static const String unreadable = BackupResultCodes.unreadable;

  /// 바이트 sha ≠ 매니페스트.
  static const String shaMismatch = X1RestoreResultCodes.shaMismatch;

  /// 한 파일 상한([kBackupRemoteMaxBytes]) 넘음.
  static const String tooLarge = BackupUploadResultCodes.tooLarge;

  /// 시크릿 스캔이 막았다(🔴 다시 시도하지 않는다 — 부르는 쪽이 알린다).
  static const String secretBlocked = BackupUploadResultCodes.secretBlocked;

  /// 원격에 같은 이름 · 다른 매니페스트(덮지 않는다).
  static const String remoteConflict = BackupUploadResultCodes.remoteConflict;

  /// 원격에 그 지점이 없다(매니페스트 · 스냅숏 하나라도).
  static const String remoteMissing = BackupUploadResultCodes.remoteMissing;
}

/// 올리기 결과 갈래.
enum BackupUploadOutcome {
  /// 이번에 올렸다.
  uploaded,

  /// 같은 매니페스트가 이미 있다(멱등 — 커밋 0).
  alreadyThere,
}

/// 올리기 결과 — 통과 = [outcome] · 거부 = [rejectCode] · 시크릿 막음이면 [secretFindings](건수만 · 값 0).
typedef BackupUploadResult = ({
  BackupUploadOutcome? outcome,
  String? rejectCode,
  int secretFindings,
});

/// 원격 파일 묶음 — 통과 = [files](원격 경로 → 바이트) · 거부 = [rejectCode] · 🆕 R475 시크릿 막음이면 [secretPlaces](표 · 날만 ·
/// 사본을 못 열었거나 매니페스트에서 걸리면 빈 목록).
typedef BackupRemoteFiles = ({
  Map<String, Uint8List>? files,
  String? rejectCode,
  int secretFindings,
  List<SecretPlace> secretPlaces,
});

BackupRemoteFiles _refuse(
  String code, {
  int findings = 0,
  List<SecretPlace> places = const <SecretPlace>[],
}) => (
  files: null,
  rejectCode: code,
  secretFindings: findings,
  secretPlaces: places,
);

String _nameOf(LedgerSnapshot point) {
  final String base = point.manifestFile.uri.pathSegments.last;
  const String suffix = '.manifest.json';
  if (!base.endsWith(suffix)) {
    throw ArgumentError.value(base, 'point', '매니페스트 파일 이름');
  }
  return _backupName(base.substring(0, base.length - suffix.length));
}

/// 🆕 D9e2(R340) — 지점 이름(매니페스트 파일 이름에서 · 백업 꼴 아니면 [ArgumentError]) — X1 4단계 원격 확인 · 저널 칸.
String backupPointNameOf(LedgerSnapshot point) => _nameOf(point);

/// 🔴 [point] 를 올릴 파일 묶음 — 로컬 바이트 sha = 매니페스트 · 크기 · 시크릿 스캔(`secretValues` = 금고 값 전부)을 통과해야.
///
/// 일일 아카이브 커밋(다음 조각)이 이 묶음을 JSONL · 체크포인트와 **같은 커밋**에 싣는다(복원 «같음만» 판정이 원격 체크포인트를 본다).
/// [maxBytes] = 한 파일 상한(기본 [kBackupRemoteMaxBytes] · 경계 시험 주입).
///
/// 🆕 R475(01 §8 미결 665) — 바이트 스캔이 숫자뿐인 값을 «우연»(해시 · 더 긴 숫자 속)으로 넘겼으면 [scratch] 사본을 열어 칸 단위로
/// 다시 본다: 칸에서도 우연뿐 = 지나감 · 제 글자로 든 칸이 있음 · 사본을 못 엶 = 막음(닫힌 쪽).
BackupRemoteFiles backupRemoteFilesOf(
  LedgerSnapshot point, {
  required Iterable<String> secretValues,
  required Directory scratch,
  int maxBytes = kBackupRemoteMaxBytes,
}) {
  final String name = _nameOf(point);
  final Uint8List bytes;
  try {
    bytes = point.file.readAsBytesSync();
  } on FileSystemException {
    return _refuse(BackupRemoteCodes.unreadable);
  }
  if (crypto.sha256.convert(bytes).toString() != point.manifest.sha256) {
    return _refuse(BackupRemoteCodes.shaMismatch);
  }
  if (bytes.length > maxBytes) return _refuse(BackupRemoteCodes.tooLarge);
  final String manifest = point.manifest.toCanonicalJson();
  // 🔴 바이트 그대로 1:1 글자(latin1) — 금고 값 · 토큰 꼴은 ASCII 라 그 자리 그대로 남는다.
  final SecretScanResult scan = scanForSecrets(
    '${latin1.decode(bytes)}\n$manifest',
    exactValues: secretValues,
    source: 'backup:$name',
  );
  if (scan.blocked || scan.coincidences > 0) {
    final List<SecretPlace>? places = _placesOf(point, scratch, secretValues);
    if (scan.blocked || places == null || places.isNotEmpty) {
      return _refuse(
        BackupRemoteCodes.secretBlocked,
        findings: scan.blocked
            ? scan.findings.length
            : places?.length ?? scan.coincidences,
        places: places ?? const <SecretPlace>[],
      );
    }
  }
  return (
    files: <String, Uint8List>{
      backupRemoteSnapshotPath(name): bytes,
      backupRemoteManifestPath(name): Uint8List.fromList(utf8.encode(manifest)),
    },
    rejectCode: null,
    secretFindings: 0,
    secretPlaces: const <SecretPlace>[],
  );
}

// 지점 사본에서 시크릿이 든 자리(못 열거나 읽다가 실패 = null).
List<SecretPlace>? _placesOf(
  LedgerSnapshot point,
  Directory scratch,
  Iterable<String> secretValues,
) => readSnapshotCopy(point, scratch, (Database? db) {
  if (db == null) return null;
  try {
    return secretPlacesIn(db, exactValues: secretValues);
  } on Exception {
    return null;
  }
});

BackupUploadResult _reject(String code, [int findings = 0]) =>
    (outcome: null, rejectCode: code, secretFindings: findings);

/// 🔴 로컬 백업 지점 [point] 를 비공개 아카이브 저장소에 올린다(차례 = 머리 주석).
///
/// [uploadEnabled] = `OperationsConfig.backupUpload`(참일 때만) · [lease] = 지금 리스 판정 · [archiveStatus] = 아카이브 파생
/// 상태(`SqliteDerivedSyncStore.statusOf(DerivedTarget.github)`) · [scratch] = 시크릿을 칸 단위로 다시 볼 사본 자리 ·
/// 전송 실패 = 던진다(아무것도 바뀌지 않음 — 다음에 다시).
Future<BackupUploadResult> uploadLedgerBackup(
  LedgerSnapshot point, {
  required ArchiveRemote remote,
  required SecretVault vault,
  required bool? uploadEnabled,
  required LeaseVerdict lease,
  required DerivedSyncStatus archiveStatus,
  required Directory scratch,
}) async {
  if (uploadEnabled != true) return _reject(BackupRemoteCodes.uploadOff);
  if (lease != LeaseVerdict.valid) {
    return _reject(BackupRemoteCodes.leaseInvalid);
  }
  if (archiveStatus == DerivedSyncStatus.fork) {
    return _reject(BackupRemoteCodes.archiveFork);
  }
  if (archiveStatus == DerivedSyncStatus.sealed) {
    return _reject(BackupRemoteCodes.archiveSealed);
  }
  final String name = _nameOf(point);
  final BackupRemoteFiles prepared = backupRemoteFilesOf(
    point,
    secretValues: await readAllSecretValues(vault),
    scratch: scratch,
  );
  final Map<String, Uint8List>? files = prepared.files;
  if (files == null) {
    return _reject(prepared.rejectCode!, prepared.secretFindings);
  }
  final String manifestPath = backupRemoteManifestPath(name);
  final Uint8List? there = await remote.read(manifestPath);
  if (there != null) {
    return _sameBytes(there, files[manifestPath]!)
        ? (
            outcome: BackupUploadOutcome.alreadyThere,
            rejectCode: null,
            secretFindings: 0,
          )
        : _reject(BackupRemoteCodes.remoteConflict);
  }
  await remote.commit(
    files,
    message:
        'backup $name (${point.manifest.authoredDate} · ${point.manifest.chainHash.substring(0, 8)})',
  );
  return (
    outcome: BackupUploadOutcome.uploaded,
    rejectCode: null,
    secretFindings: 0,
  );
}

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// 🔴 원격 백업 지점 이름 — 백업 꼴 이름이고 스냅숏 · 매니페스트가 **둘 다** 있는 것만 · 새것부터(매니페스트는 읽지 않는다).
Future<List<String>> remoteBackupNamesOf(ArchiveRemote remote) async {
  final Set<String> files = (await remote.list(kBackupRemoteDir)).toSet();
  const String suffix = '.manifest.json';
  final List<(DateTime, String)> out = <(DateTime, String)>[];
  for (final String f in files) {
    if (!f.endsWith(suffix)) continue;
    final String name = f.substring(0, f.length - suffix.length);
    final DateTime? at = backupSnapshotTimeOf(name);
    if (at == null || !files.contains('$name.sqlite')) continue;
    out.add((at, name));
  }
  out.sort(
    ((DateTime, String) a, (DateTime, String) b) => b.$1.compareTo(a.$1),
  );
  return <String>[for (final (DateTime, String) e in out) e.$2];
}

/// 원격 실전 아카이브 체크포인트(`archive/checkpoint.json`) — 없음 = null · 꼴 틀림 = [LedgerHashError](fail-closed).
Future<ArchiveCheckpoint?> remoteArchiveCheckpointOf(
  ArchiveRemote remote,
) async {
  final Uint8List? b = await remote.read(
    archiveCheckpointPath(archivePrefix(sim: false)),
  );
  if (b == null) return null;
  final String text;
  try {
    text = utf8.decode(b);
  } on FormatException {
    throw const LedgerHashError('체크포인트를 읽을 수 없다');
  }
  return ArchiveCheckpoint.parse(text);
}

/// 🆕 R497(01 §8 미결 728) — 바깥의 가장 새 지점(이름이 [nowUtc] 보다 뒤인 것은 뺀다) 하나가 바깥 체크포인트 [checkpoint] 와 짝이고
/// 온전하면 그 이름 · 아니면 null. 쓰기 0 · 전송 실패 · 읽을 수 없는 매니페스트 = 던진다(부르는 쪽은 «확인 못 함»으로 둔다).
///
/// 🔴 «온전하다» = 두 파일이 다 있고 · 매니페스트를 읽을 수 있고 · 그 머리(날 · 체인 · epoch)가 체크포인트와 같고(R475 — 이 짝일 때만 복원이
/// 통과한다) · 스냅숏 바이트의 sha 가 매니페스트와 같다. 더 옛 지점은 보지 않는다 — 바깥 체크포인트는 앞으로만 가서 짝이 될 수 없다.
Future<String?> pairedRemoteBackupOf(
  ArchiveRemote remote, {
  required ArchiveCheckpoint checkpoint,
  required DateTime nowUtc,
}) async {
  final String now = backupSnapshotNameOf(nowUtc);
  final String? name = (await remoteBackupNamesOf(remote))
      .where((String n) => n.compareTo(now) <= 0)
      .firstOrNull;
  if (name == null) return null;
  final Uint8List? man = await remote.read(backupRemoteManifestPath(name));
  if (man == null) return null;
  final BackupManifest manifest = BackupManifest.parse(utf8.decode(man));
  if (manifest.authoredDate != checkpoint.authoredDate ||
      manifest.chainHash != checkpoint.chainHash ||
      manifest.operatorEpoch != checkpoint.operatorEpoch) {
    return null;
  }
  final Uint8List? bytes = await remote.read(backupRemoteSnapshotPath(name));
  return bytes != null &&
          crypto.sha256.convert(bytes).toString() == manifest.sha256
      ? name
      : null;
}

/// 받기 결과 — 통과 = [snapshot](받은 자리 · `restoreLiveLedger` 에 넣는다) · 거부 = [rejectCode].
typedef RemoteBackupFetchResult = ({
  LedgerSnapshot? snapshot,
  String? rejectCode,
});

void _place(File target, Uint8List bytes) {
  final File partial = File('${target.path}.partial');
  try {
    partial.writeAsBytesSync(bytes, flush: true);
    partial.renameSync(target.path);
  } finally {
    if (partial.existsSync()) partial.deleteSync();
  }
}

/// 🔴 원격 지점 [name] 을 [inbox](받은 자리 · 로컬 백업 폴더와 다른 곳)로 받는다 — sha = 매니페스트가 아니면 아무것도 쓰지 않는다.
///
/// 🔴 복원 검증 4중 · live 자리 놓기 = `restoreLiveLedger`(아카이브 = [remoteArchiveCheckpointOf]) — 여기는 바이트만 옮긴다.
Future<RemoteBackupFetchResult> fetchRemoteBackup(
  ArchiveRemote remote,
  String name, {
  required Directory inbox,
}) async {
  final Uint8List? man = await remote.read(backupRemoteManifestPath(name));
  if (man == null) {
    return (snapshot: null, rejectCode: BackupRemoteCodes.remoteMissing);
  }
  final BackupManifest manifest;
  try {
    manifest = BackupManifest.parse(utf8.decode(man));
  } on FormatException {
    return (snapshot: null, rejectCode: BackupRemoteCodes.unreadable);
  }
  final Uint8List? bytes = await remote.read(backupRemoteSnapshotPath(name));
  if (bytes == null) {
    return (snapshot: null, rejectCode: BackupRemoteCodes.remoteMissing);
  }
  if (crypto.sha256.convert(bytes).toString() != manifest.sha256) {
    return (snapshot: null, rejectCode: BackupRemoteCodes.shaMismatch);
  }
  inbox.createSync(recursive: true);
  final File snap = snapshotFileOf(inbox, name);
  final File manFile = manifestFileOf(inbox, name);
  if (manFile.existsSync()) manFile.deleteSync();
  _place(snap, bytes);
  _place(manFile, Uint8List.fromList(utf8.encode(manifest.toCanonicalJson())));
  return (
    snapshot: LedgerSnapshot(
      file: snap,
      manifestFile: manFile,
      manifest: manifest,
    ),
    rejectCode: null,
  );
}
