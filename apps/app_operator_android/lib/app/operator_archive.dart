// 🆕 R353 — 일일 아카이브 · 바깥 올리기 운영 앱 몫(설계 13 §8 R353 Z2 · Z4 · Z5 · Z12 · 01 §8 미결 365 · 368).
//
// 🔴 몸통 = data_sync `DailyArchiveRun`(로컬 하루 한 번 → 원격 → 경보 판정) · `ArchiveRemoteSyncJob.backupNow`(S09 «지금 백업» —
//    지점 + 바깥 올리기 한 번). 앱은 잇기만 한다 — 계산 · 판정 · 사유 문구 0.
// 🔴 자리(Z4) = 엔진 원장 폴더(`LedgerFiles.directory`) 아래 — 로컬 아카이브 `ledger_archive/` · 원격 스냅숏 칸 = 원장 폴더 그 자체
//    (그 아래 `archive_daily_snapshot/` 만 쓰고 지운다) · 검증 사본 `backup_scratch/` · 백업 폴더 `backup/`(S09 와 같은 것).
// 🔴 원격(Z5) = o_08 저장소 이름 파일 + 금고 토큰(둘 중 하나라도 없음 = 연결 없음 → 로컬만) · 하루 재생성 상한 = 운영 설정
//    `migration.derived_resync_daily_cap`(못 읽음 = 아무것도 안 함 · 지어내지 않는다) · 올리기 = `migration.backup_upload`.
// 🔴 리스 = 이 기기 id + 그 원장의 리스 epoch(`sync_state` SUPABASE 행 · 0 = 아무것도 안 함 — 모의 내부 · 첫 클레임 전) ·
//    판정 = 할 일이 있을 때만 `operatorLeaseGate(...).check()`(원격 없는 live = 모름 → 미룸).
// 🔴 경보 = 무결성 · `DERIVED_FORK` · `BACKUP_STALE`(원격 뒤 판정) → 출처 `derived_github`(한국 날 · 코드마다 한 건).
// 🔴 겹침 0 = 깨어남 뒤 일일 한 번과 «지금 백업»은 차례로 돈다(검증 사본 · 스냅숏 칸을 같이 쓴다).
// 🔵 부르는 곳 = `OperatorRuntime.attachArchive`(깨어남 뒤 셋째 칸 · `main.dart`) · S09 `OperatorBackup`(같은 인스턴스).

import 'dart:async';
import 'dart:io' show Directory;

import 'package:core_engine/core_engine.dart'
    show ArchiveCheckpoint, LeaseVerdict, SecretVault;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        ArchiveRemoteSyncJob,
        BackupNowResult,
        DailyArchiveRun,
        DailyArchiveRunReport,
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        LedgerArchiveWriter,
        SqliteAlertSink,
        SqliteLeaseGate,
        kArchiveAlertSource,
        takeLedgerBackup;
import 'package:domain_contracts/domain_contracts.dart' show RunMode;
import 'package:http/http.dart' as http;

import '../engine/lease_wiring.dart' show operatorLeaseGate;
import 'operator_backup.dart'
    show kOperatorBackupDir, kOperatorBackupScratchDir;
import 'operator_runtime.dart';
import 'operator_view.dart';

/// 로컬 아카이브 폴더 이름(원장 폴더 아래).
const String kOperatorArchiveDir = 'ledger_archive';

/// 원격 원천(연결 없음 = null) — [client] = 이번 한 번의 HTTP(끝나면 닫는다).
typedef OperatorArchiveRemoteOf = Future<ArchiveRemote?> Function(
  http.Client client,
);

/// 운영 원격 원천 — o_08 저장소 이름 파일 [repo] + 금고 [vault] 토큰(하나라도 없음 = null · 망 0).
OperatorArchiveRemoteOf operatorArchiveRemote({
  required GithubArchiveRepoFile? repo,
  required SecretVault? vault,
}) => (http.Client client) async {
  if (repo == null || vault == null) return null;
  final String? name = await repo.read();
  if (name == null) return null;
  final String? token = await vault.read(GithubArchiveRemote.tokenId);
  if (token == null || token.trim().isEmpty) return null;
  return GithubArchiveRemote(client, vault, repo: name);
};

/// 🆕 R353 — 일일 아카이브 · 바깥 올리기(운영 앱 · 프로세스에 하나).
class OperatorArchive {
  /// 만든다 — [remote] = 원격 원천(기본 = 운영 — 이름 파일 + 금고 토큰) · [_http] = 한 번마다 새 HTTP(끝나면 닫는다).
  OperatorArchive(
    this._rt, {
    OperatorArchiveRemoteOf? remote,
    this._http = http.Client.new,
  }) : _remote =
           remote ??
           operatorArchiveRemote(repo: _rt.githubArchiveRepo, vault: _rt.vault);

  final OperatorRuntime _rt;
  final OperatorArchiveRemoteOf _remote;
  final http.Client Function() _http;
  Future<void> _tail = Future<void>.value();

  /// 로컬 아카이브 폴더.
  String get root => '${_rt.files.directory}/$kOperatorArchiveDir';

  /// S09 백업 폴더(`OperatorBackup` 과 같은 것).
  Directory get backupDir =>
      Directory('${_rt.files.directory}/$kOperatorBackupDir');

  Directory get _scratch =>
      Directory('${_rt.files.directory}/$kOperatorBackupScratchDir');

  Directory get _staging => Directory(_rt.files.directory);

  // 차례로(앞 것이 실패해도 다음은 돈다).
  Future<T> _serial<T>(Future<T> Function() body) {
    final Future<T> run = _tail.then((_) => body());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  int _epoch(OperatorView v) =>
      SqliteLeaseGate(v.db, mode: v.flags.runMode, clock: _rt.clock).epoch();

  Future<LeaseVerdict> Function() _lease(OperatorView v) => () async {
    try {
      return await operatorLeaseGate(
        v.db,
        mode: v.flags.runMode,
        clock: _rt.clock,
        remote: _rt.leaseRemote,
      ).check();
    } on Object {
      return LeaseVerdict.unknown;
    }
  };

  /// 🔴 지금 로컬 아카이브 체크포인트(화면 상태 없음 = null) — S09 `IN_SYNC` 판정의 원천.
  ArchiveCheckpoint? checkpoint() {
    final OperatorView? v = _rt.view.value;
    if (v == null) return null;
    return LedgerArchiveWriter(
      v.db,
      root: root,
      mode: v.flags.runMode,
      clock: _rt.clock,
      writerDeviceId: _rt.deviceId ?? '',
      operatorEpoch: _epoch(v),
    ).readCheckpoint();
  }

  /// 🔴 깨어남 뒤 한 번(화면 상태 · 금고 · 하루 상한이 없으면 null) — 경보를 낸 뒤 보고를 준다.
  Future<DailyArchiveRunReport?> runDaily() => _serial(() async {
    final OperatorView? v = _rt.view.value;
    final SecretVault? vault = _rt.vault;
    final int? cap = _rt.operations?.derivedResyncDailyCap;
    if (v == null || vault == null || cap == null || cap < 1) return null;
    final RunMode mode = v.flags.runMode;
    final http.Client client = _http();
    try {
      final DailyArchiveRunReport r =
          await DailyArchiveRun(
            v.db,
            clock: _rt.clock,
            root: root,
            mode: mode,
            vault: vault,
            derivedResyncDailyCap: cap,
            remote: await _remote(client),
          ).run(
            deviceId: _rt.deviceId,
            epoch: _epoch(v),
            lease: _lease(v),
            backupUpload: _rt.operations?.backupUpload,
            staging: _staging,
            scratch: _scratch,
            backupDir: backupDir,
          );
      if (r.alerts.isNotEmpty) {
        await SqliteAlertSink(
          v.db,
          clock: _rt.clock,
        ).emit(kArchiveAlertSource, r.alerts);
      }
      return r;
    } finally {
      client.close();
    }
  });

  /// 🔴 S09 «지금 백업»(Z12 · D9f2c 옛 폰 4단계도 이것) — 지점 + 바깥 올리기 한 번 · 연결 · 하루 상한 · 금고 없음 = 기기 안 지점만
  /// (`push` = null → 올리기 켬이면 «못 올림») · 화면 상태 · 기기 id 없음 = 오류.
  Future<BackupNowResult> backupNow() => _serial(() async {
    final OperatorView? v = _rt.view.value;
    if (v == null) throw StateError('백업: 화면 상태 없음(온보딩 전)');
    final String? id = _rt.deviceId;
    if (id == null) throw StateError('백업: 기기 id 없음');
    final SecretVault? vault = _rt.vault;
    final int? cap = _rt.operations?.derivedResyncDailyCap;
    final int epoch = _epoch(v);
    final http.Client client = _http();
    try {
      final ArchiveRemote? remote = vault == null || cap == null || cap < 1
          ? null
          : await _remote(client);
      if (remote == null) {
        return (
          take: takeLedgerBackup(
            v.db,
            dir: backupDir,
            scratch: _scratch,
            archive: checkpoint(),
            deviceId: id,
            operatorEpoch: epoch,
            nowUtc: _rt.clock.nowUtc(),
          ),
          push: null,
          pushFailed: false,
        );
      }
      return await ArchiveRemoteSyncJob(
        v.db,
        clock: _rt.clock,
        root: root,
        mode: v.flags.runMode,
        remote: remote,
        vault: vault!,
        derivedResyncDailyCap: cap!,
      ).backupNow(
        deviceId: id,
        epoch: epoch,
        lease: _lease(v),
        backupUpload: _rt.operations?.backupUpload,
        dir: backupDir,
        staging: _staging,
        scratch: _scratch,
      );
    } finally {
      client.close();
    }
  });
}
