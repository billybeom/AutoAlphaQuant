// M9 S09 백업 화면 사실 — 스냅숏 매니페스트 목록 · 원장 판정 · «지금 백업»(E11q-c2 · 설계 13 §8 R201 · 01 §33 K112 · K133 · 미결 199 ⓑⓒⓓ).
//
// 🔴 목록 = [dir] 의 매니페스트 중 이름이 백업 꼴(core `backupSnapshotTimeOf`)이고 정규 표기이며 스냅숏 파일이 있는 것만 —
//    못 읽는 매니페스트 · 파일 없는 지점 = 복원할 수 없으니 보이지 않는다 · 🔴 보관 개수 · 지우기 = 발주자 수치(⬜ — 여기서 지우지 않는다).
// 🔴 원장 판정 = `take` 와 같은 함수 · 같은 차례(application_id → `ledger_daily_hash` → `canonChainOf` ↔ 체크포인트
//    `derivedRelationOf` = `IN_SYNC`) — 화면이 버튼을 보이면 `take` 도 그 자리까지는 받아 준다.
// 🔴 «지금 백업» = X1 스냅숏 `take`(이름 = 만든 시각 · 기기 안만) · 🟡 바깥 올리기 = `ledger_backup_remote.dart`(D9 ✅ 2026-12-03 ·
//    R330 D9a) — 이 화면에서 부르는 배선 = 다음 조각(R330 D9d).
// 🆕 368 ⓐ(설계 13 §8 R353 Z6 · Z7) — 둘째 원천 = 백업 폴더 안 [kRemotePointFile](바깥 저장소에 있다고 이 폰이 확인한 마지막 지점
//    이름 하나 · 쓰는 곳 = `ArchiveRemoteSyncJob` — 지점을 실은 커밋 뒤 · 같은 매니페스트가 이미 있음 확인 뒤 · 더 새 이름만 ·
//    임시 → 이름 바꿈 · DDL 0) · 목록 함수는 매니페스트 꼴만 보므로 이 파일을 지점으로 세지 않는다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' show LedgerFile;
import 'package:sqlite3/sqlite3.dart';

import '../local/derived_sync_store.dart' show canonChainOf;
import 'ledger_snapshot.dart';

const String _manifestSuffix = '.manifest.json';

/// 🔴 [dir] 의 백업 지점(차례 무관 · 엔진이 새것부터 놓는다) — 폴더 없음 = 빈 목록.
List<BackupPointFacts> ledgerBackupPointsOf(Directory dir) {
  if (!dir.existsSync()) return const <BackupPointFacts>[];
  final List<BackupPointFacts> out = <BackupPointFacts>[];
  for (final FileSystemEntity e in dir.listSync(followLinks: false)) {
    if (e is! File) continue;
    final String base = e.path.split(RegExp(r'[/\\]')).last;
    if (!base.endsWith(_manifestSuffix)) continue;
    final String name = base.substring(0, base.length - _manifestSuffix.length);
    final DateTime? at = backupSnapshotTimeOf(name);
    if (at == null) continue;
    final LedgerSnapshot? s;
    try {
      s = readLedgerSnapshot(dir, name);
    } on FormatException {
      continue;
    } on FileSystemException {
      continue;
    }
    if (s == null || !s.file.existsSync()) continue;
    out.add(
      BackupPointFacts(code: name, createdAtUtc: at, manifest: s.manifest),
    );
  }
  return out;
}

/// 🆕 바깥 저장소에 있다고 이 폰이 확인한 마지막 지점 기록(백업 폴더 안 · 368 ⓐ).
const String kRemotePointFile = 'remote_point.json';

/// 🆕 [dir] 의 마지막 바깥 지점 이름(기록 없음 · 못 읽음 · 꼴 밖 = null — 지어내지 않는다).
String? remoteBackupPointOf(Directory dir) {
  final File f = File('${dir.path}/$kRemotePointFile');
  if (!f.existsSync()) return null;
  try {
    final Object? j = jsonDecode(f.readAsStringSync());
    if (j is! Map<String, Object?>) return null;
    final Object? name = j['name'];
    if (name is! String || backupSnapshotTimeOf(name) == null) return null;
    return name;
  } on FormatException {
    return null;
  } on FileSystemException {
    return null;
  }
}

/// 🆕 [name] 을 마지막 바깥 지점으로 적는다 — 기록이 없거나 더 옛 이름일 때만(같은 꼴 = 이름 차례 = 시각 차례) · 임시 → 이름 바꿈 ·
/// 적었으면 참 · 꼴 밖 이름 = [ArgumentError].
bool recordRemoteBackupPoint(Directory dir, String name) {
  if (backupSnapshotTimeOf(name) == null) {
    throw ArgumentError.value(name, 'name', '백업 이름 꼴(bk_YYYYMMDDTHHmmZ)');
  }
  final String? was = remoteBackupPointOf(dir);
  if (was != null && was.compareTo(name) >= 0) return false;
  dir.createSync(recursive: true);
  final File tmp = File(
    '${dir.path}/$kRemotePointFile.tmp',
  )..writeAsStringSync(jsonEncode(<String, String>{'name': name}), flush: true);
  tmp.renameSync('${dir.path}/$kRemotePointFile');
  return true;
}

/// 🔴 S09 사실 — [db] = 화면 원장 · [dir] = 백업 폴더 · [archive] = 지금 아카이브 체크포인트(없음 = null → `IN_SYNC` 아님) ·
/// [operatorEpoch] = 이 기기 epoch(`take` 와 같은 값) · 나머지 = 조립(창구 · 레지스트리 · 잠김 · 시각) 그대로.
///
/// 🆕 368 ⓐ — [remoteWired] = 바깥 올리기 배선이 있다(없음 = 둘째 원천 null → 기기 안 글자) · [backupUpload] = 운영 설정
/// `migration.backup_upload`(참만 켬 — 거짓 · 못 읽음 = 꺼짐) · 마지막 바깥 지점 = [dir] 의 [kRemotePointFile].
BackupScreenFacts backupScreenFactsOf(
  Database db, {
  required Directory dir,
  required ArchiveCheckpoint? archive,
  required int operatorEpoch,
  required bool canRun,
  required bool migrationLinkable,
  required DateTime nowUtc,
  String? lockedLabel,
  bool remoteWired = false,
  bool? backupUpload,
}) {
  final bool live =
      db.select('PRAGMA application_id').first.values.first ==
      LedgerFile.live.applicationId;
  final bool stamped =
      live && db.select('SELECT 1 FROM ledger_daily_hash LIMIT 1').isNotEmpty;
  final bool inSync =
      stamped &&
      derivedRelationOf(
            canonChainOf(db, operatorEpoch: operatorEpoch),
            archive == null ? null : DerivedStamp.fromCheckpoint(archive),
          ) ==
          DerivedRelation.inSync;
  return BackupScreenFacts(
    liveLedger: live,
    stamped: stamped,
    archiveInSync: inSync,
    archive: archive,
    points: live ? ledgerBackupPointsOf(dir) : const <BackupPointFacts>[],
    canRun: canRun,
    migrationLinkable: migrationLinkable,
    nowUtc: nowUtc,
    lockedLabel: lockedLabel,
    remote: remoteWired && live ? _remoteFacts(dir, backupUpload) : null,
  );
}

BackupRemoteFacts _remoteFacts(Directory dir, bool? backupUpload) {
  final String? name = remoteBackupPointOf(dir);
  return BackupRemoteFacts(
    uploadOn: backupUpload == true,
    lastPointAtUtc: name == null ? null : backupSnapshotTimeOf(name),
  );
}

/// 🔴 «지금 백업» — 이름 = [nowUtc](분) · [dir] · [scratch] 는 없으면 만든다 · 거부 코드 = `take` 그대로.
SnapshotTakeResult takeLedgerBackup(
  Database db, {
  required Directory dir,
  required Directory scratch,
  required ArchiveCheckpoint? archive,
  required String deviceId,
  required int operatorEpoch,
  required DateTime nowUtc,
}) {
  dir.createSync(recursive: true);
  scratch.createSync(recursive: true);
  return SqliteLedgerSnapshotter(
    db,
    deviceId: deviceId,
    operatorEpoch: operatorEpoch,
  ).take(dir, backupSnapshotNameOf(nowUtc), archive: archive, scratch: scratch);
}
