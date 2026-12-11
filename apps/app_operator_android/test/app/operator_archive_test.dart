// 🆕 R353 — 일일 아카이브 · 바깥 올리기 운영 앱 조립 시험(설계 13 §8 R353 Z2 · Z4 · Z5 · Z7 · Z8 · Z12 · 01 §8 미결 365 · 368) —
// 실 SQLite(live 원장) · 실 data_sync 몸통 · 🔴 원격 = 메모리 가짜(실 GitHub 0).
//
// ① 아무것도 안 함 = 화면 상태 · 금고 · 하루 상한 없음(null · 폴더 0) ② 깨어남 뒤 한 번 = 원장 폴더 `ledger_archive/` 로컬 → 원격 →
//    바깥 지점 기록 → S09 = «… · 바깥 저장소에 올림» OK + 버튼(아카이브 IN_SYNC — 체크포인트 원천 = 같은 인스턴스)
// ③ «지금 백업»(설정 동작) = 지점 + 올림 OK · 꺼짐 INFO `BACKUP_UPLOAD_OFF` · 미룸(리스 모름) INFO · 못 올림(전송 실패 · 연결 없음) WATCH ·
//    S09 = 꺼짐 INFO · 바깥 지점 없음 WATCH
// ④ 경보 = 출처 `derived_github`(BACKUP_STALE — 연결 없음 · 올리기 켬 · 첫 스탬프 이틀 전) ⑤ 겹침 0 = 일일 한 번이 도는 동안
//    «지금 백업»은 기다린다 ⑥ 깨어남 뒤 칸 = 읽기 모델 → 운영 표 → 아카이브 차례 · 던져도 그대로 ⑦ 운영 원격 원천 = 이름 파일 +
//    금고 토큰(하나라도 없음 = null · 망 0).

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_operator_android/app/operator_archive.dart';
import 'package:app_operator_android/app/operator_backup.dart';
import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisRestClient;
import 'package:core_engine/core_engine.dart'
    show
        BackupNowTexts,
        BackupScreenTexts,
        LeaseGate,
        LeaseVerdict,
        OperationsConfig,
        backupSnapshotNameOf;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        BackupRemoteCodes,
        DailyArchiveRunReport,
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        ModeAxis,
        SqliteModeStore,
        kArchiveAlertSource,
        kArchiveSnapshotSlot,
        kLeaseSyncTarget,
        remoteBackupPointOf;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

/// 가짜 비공개 아카이브 저장소(경로 → 바이트 · 한 커밋 = 전부 또는 0 · [hold] = 커밋을 잡아 둔다).
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> messages = <String>[];
  bool failCommit = false;
  Completer<void>? hold;

  @override
  Future<Uint8List?> read(String path) async => files[path];

  @override
  Future<List<String>> list(String dir) async => files.keys
      .where((String p) => p.startsWith('$dir/'))
      .map((String p) => p.substring(dir.length + 1))
      .where((String rest) => !rest.contains('/'))
      .toList();

  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async {
    final Completer<void>? h = hold;
    if (h != null) await h.future;
    if (failCommit) throw const SocketException('망 끊김(주입)');
    files.addAll(add);
    messages.add(message);
  }
}

class _Lease implements LeaseGate {
  _Lease(this.verdict);
  final LeaseVerdict verdict;
  @override
  Future<LeaseVerdict> check() async => verdict;
}

const FeatureFlags _liveFlags = FeatureFlags(
  satelliteEnabled: false,
  webViewerEnabled: false,
  calendarEnabled: false,
  runMode: RunMode.live,
  operatingMode: OperatingMode.autoTrade,
  configHash: '',
);

OperationsConfig _ops({bool? upload = true, int cap = 1}) =>
    OperationsConfig.fromJson(<String, Object?>{
      'migration': <String, Object?>{
        'derived_resync_daily_cap': cap,
        'backup_upload': ?upload,
      },
    });

List<String> _sqlite(Directory d) => d.existsSync()
    ? (d
          .listSync()
          .where((FileSystemEntity e) => e.path.endsWith('.sqlite'))
          .map((FileSystemEntity e) => e.uri.pathSegments.last)
          .toList()
        ..sort())
    : const <String>[];

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late _Remote remote;
  setUp(() {
    // 한국 2027-01-14 07:20 — 01-13 까지 끝났다.
    clock = FakeClock(kst(2027, 1, 14, 7, 20));
    files = openFiles(tempLedgerDir(), clock);
    remote = _Remote();
  });
  tearDown(() => files.close());

  /// live 원장 — 이틀 전 모드 행(장부 기록) · 리스 epoch 1(첫 클레임 뒤).
  Database live() {
    final Database db = files.openLive();
    final DateTime now = clock.now;
    clock.now = kst(2027, 1, 12, 9, 0);
    final String? denied = SqliteModeStore(db, LedgerFile.live, clock: clock)
        .record(
          axis: ModeAxis.runMode,
          runMode: RunMode.live,
          execPolicy: ExecPolicy.dryRun,
          operatingMode: OperatingMode.autoTrade,
          handoverSessionValid: true,
          decisionId: 'D-LIVE',
        );
    if (denied != null) throw StateError(denied);
    db.execute(
      'INSERT INTO operating_mode_transition (transition_id, handover_session_id, from_mode, to_mode, decision_id, committed_at) '
      "VALUES ('OT-1', 'HS-1', ?, ?, 'D-LIVE', ?)",
      <Object?>[
        OperatingMode.autoTrade.wire,
        OperatingMode.autoTrade.wire,
        clock.nowUtc().toIso8601String(),
      ],
    );
    clock.now = now;
    db.execute(
      'INSERT INTO sync_state(target, status, operator_epoch, updated_at) VALUES (?, ?, ?, ?)',
      <Object?>[kLeaseSyncTarget, 'OK', 1, clock.nowUtc().toIso8601String()],
    );
    return db;
  }

  OperatorRuntime runtime({
    Database? view,
    OperationsConfig? ops,
    LeaseVerdict? lease = LeaseVerdict.valid,
    bool vault = true,
  }) {
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      vault: vault ? MemorySecretVault() : null,
      kisHttp: MockClient((http.Request _) async => http.Response('{}', 500)),
      deviceId: 'dev-a',
      operations: ops,
      leaseRemote: lease == null ? null : (Database _) => _Lease(lease),
    );
    if (view != null) r.view.value = OperatorView(db: view, flags: _liveFlags);
    return r;
  }

  OperatorArchive archiveOf(OperatorRuntime r, {bool connected = true}) =>
      OperatorArchive(r, remote: (_) async => connected ? remote : null);

  OperatorSettingsActions actions(OperatorRuntime r, OperatorBackup b) =>
      OperatorSettingsActions(
        secrets: r.secrets,
        vault: r.vault!,
        clientOf: (KisCredentials c) =>
            KisRestClient(r.kisHttp!, c, environment: c.environment),
        clock: clock,
        backup: b,
      );

  Future<BackupVm> screen(OperatorRuntime r, OperatorBackup b) =>
      OperatorOpsStatusRepository(r, backup: b).watchBackup().first;

  Directory dirOf(String name) => Directory('${files.directory}/$name');

  test('① 화면 상태 · 금고 · 하루 상한 없음 = 아무것도 안 함(null · 폴더 0)', () async {
    final Database db = live();
    for (final OperatorRuntime r in <OperatorRuntime>[
      runtime(ops: _ops()),
      runtime(view: db, ops: _ops(), vault: false),
      runtime(view: db),
      runtime(view: db, ops: _ops(cap: 0)),
    ]) {
      expect(await archiveOf(r).runDaily(), isNull);
    }
    expect(dirOf(kOperatorArchiveDir).existsSync(), isFalse);
    expect(remote.messages, isEmpty);
  });

  test(
    '② 깨어남 뒤 한 번 = 로컬(원장 폴더 ledger_archive/) → 원격 → 바깥 지점 기록 → S09 올림 OK + 버튼',
    () async {
      final OperatorRuntime r = runtime(view: live(), ops: _ops());
      final OperatorArchive a = archiveOf(r);
      final DailyArchiveRunReport rep = (await a.runDaily())!;
      expect(rep.local!.stamped, <String>['2027-01-12', '2027-01-13']);
      expect(rep.remote!.pushedDays, <String>['2027-01-12', '2027-01-13']);
      expect(rep.alerts, isEmpty);
      final String name = backupSnapshotNameOf(clock.nowUtc());
      expect(rep.remote!.remotePoint, name);
      expect(
        File('${files.directory}/$kOperatorArchiveDir/archive/checkpoint.json')
            .existsSync(),
        isTrue,
      );
      expect(remote.files.containsKey('archive/checkpoint.json'), isTrue);
      expect(remoteBackupPointOf(a.backupDir), name);
      expect(dirOf(kArchiveSnapshotSlot).existsSync(), isFalse);
      expect(a.checkpoint()!.authoredDate, '2027-01-13');

      final OperatorBackup b = OperatorBackup(r, upload: a);
      addTearDown(b.dispose);
      final BackupVm vm = await screen(r, b);
      expect(vm.lastBackupText, '마지막 백업 01-14 07:20 · 바깥 저장소에 올림');
      expect(vm.level, UiLevel.ok);
      expect(vm.noticeText, BackupScreenTexts.uploadedNotice);
      expect(vm.runAction?.id, SettingsActionId.backupRunNow);
    },
  );

  test('③ «지금 백업» = 지점 + 올림 OK(기기 안 지점 · 바깥 기록 · 화면 다시 냄)', () async {
    final OperatorRuntime r = runtime(view: live(), ops: _ops());
    final OperatorArchive a = archiveOf(r);
    await a.runDaily();
    clock.now = clock.now.add(const Duration(minutes: 5));
    final OperatorBackup b = OperatorBackup(r, upload: a);
    addTearDown(b.dispose);
    final int before = b.revision.value;
    final ActionResult res = await actions(
      r,
      b,
    ).run(SettingsActionId.backupRunNow);
    expect(
      (res.id, res.level, res.headline, res.reasonCode, res.retryable),
      (
        SettingsActionId.backupRunNow,
        UiLevel.ok,
        BackupNowTexts.uploaded,
        null,
        false,
      ),
    );
    final String name = backupSnapshotNameOf(clock.nowUtc());
    expect(_sqlite(a.backupDir), <String>['$name.sqlite']);
    expect(remoteBackupPointOf(a.backupDir), name);
    final List<String> carried = remote.files.keys
        .where((String k) => k.contains(name))
        .toList();
    expect(carried, hasLength(2));
    expect(b.revision.value, before + 1);
    final BackupVm vm = await screen(r, b);
    expect(vm.lastBackupText, '마지막 백업 01-14 07:25 · 바깥 저장소에 올림');
    expect(vm.points, hasLength(1));
  });

  test('③ 꺼짐 = 기기 안 지점만 · INFO BACKUP_UPLOAD_OFF · S09 = INFO 꺼짐 고지', () async {
    final OperatorRuntime r = runtime(view: live(), ops: _ops(upload: false));
    final OperatorArchive a = archiveOf(r);
    final DailyArchiveRunReport rep = (await a.runDaily())!;
    expect(rep.remote!.snapshotReject, BackupRemoteCodes.uploadOff);
    final OperatorBackup b = OperatorBackup(r, upload: a);
    addTearDown(b.dispose);
    BackupVm vm = await screen(r, b);
    expect(vm.level, UiLevel.info);
    expect(vm.noticeText, BackupScreenTexts.uploadOffNotice);
    clock.now = clock.now.add(const Duration(minutes: 1));
    final ActionResult res = await actions(
      r,
      b,
    ).run(SettingsActionId.backupRunNow);
    expect(
      (res.level, res.headline, res.reasonCode),
      (UiLevel.info, BackupNowTexts.off, BackupUploadResultCodes.uploadOff),
    );
    expect(_sqlite(a.backupDir), hasLength(1));
    expect(
      remote.files.keys.where((String k) => k.startsWith('backup/')),
      isEmpty,
    );
    vm = await screen(r, b);
    expect(vm.lastBackupText, '마지막 백업 01-14 07:21');
    expect(vm.noticeText, BackupScreenTexts.uploadOffNotice);
  });

  test('③ 미룸(리스 모름) = 지점은 이 폰 · INFO · S09 = 바깥 지점 없음 WATCH', () async {
    final OperatorRuntime r = runtime(view: live(), ops: _ops(), lease: null);
    final OperatorArchive a = archiveOf(r);
    final DailyArchiveRunReport rep = (await a.runDaily())!;
    expect(rep.local, isNotNull);
    expect(rep.remote!.hold, isNotNull);
    expect(remote.messages, isEmpty);
    final OperatorBackup b = OperatorBackup(r, upload: a);
    addTearDown(b.dispose);
    expect((await screen(r, b)).noticeText, BackupScreenTexts.remoteNoneNotice);
    final ActionResult res = await actions(
      r,
      b,
    ).run(SettingsActionId.backupRunNow);
    expect(
      (res.level, res.headline, res.reasonCode),
      (UiLevel.info, BackupNowTexts.deferred, null),
    );
    expect(_sqlite(a.backupDir), hasLength(1));
    expect(remote.messages, isEmpty);
    final BackupVm vm = await screen(r, b);
    expect(vm.level, UiLevel.watch);
    expect(vm.lastBackupText, '마지막 백업 01-14 07:20 · 바깥 저장소에 못 올림');
  });

  test('③ 못 올림 = 전송 실패 · 연결 없음 → WATCH(지점은 이 폰에)', () async {
    final Database db = live();
    final OperatorRuntime r = runtime(view: db, ops: _ops());
    final OperatorArchive a = archiveOf(r);
    await a.runDaily();
    remote.failCommit = true;
    clock.now = clock.now.add(const Duration(minutes: 1));
    final OperatorBackup b = OperatorBackup(r, upload: a);
    addTearDown(b.dispose);
    final OperatorSettingsActions act = actions(r, b);
    ActionResult res = await act.run(SettingsActionId.backupRunNow);
    expect(
      (res.level, res.headline, res.reasonCode),
      (UiLevel.watch, BackupNowTexts.failed, null),
    );
    expect(_sqlite(a.backupDir), hasLength(1));

    final OperatorArchive none = archiveOf(r, connected: false);
    final OperatorBackup b2 = OperatorBackup(r, upload: none);
    addTearDown(b2.dispose);
    clock.now = clock.now.add(const Duration(minutes: 1));
    res = await actions(r, b2).run(SettingsActionId.backupRunNow);
    expect(
      (res.level, res.headline, res.reasonCode),
      (UiLevel.watch, BackupNowTexts.failed, null),
    );
    expect(_sqlite(a.backupDir), hasLength(2));
  });

  test(
    '④ 경보 = 출처 derived_github — 연결 없음 · 올리기 켬 · 첫 스탬프 이틀 전 → BACKUP_STALE 한 건',
    () async {
      final Database db = live();
      final OperatorRuntime r = runtime(view: db, ops: _ops());
      final OperatorArchive a = archiveOf(r, connected: false);
      expect((await a.runDaily())!.alerts, isEmpty);
      clock.now = clock.now.add(const Duration(days: 2));
      final DailyArchiveRunReport rep = (await a.runDaily())!;
      expect(rep.connected, isFalse);
      expect(rep.alerts, <String>{AlertCodes.backupStale});
      await a.runDaily();
      expect(
        <(Object?, Object?)>[
          for (final row in db.select(
            'SELECT code, source FROM alert_event ORDER BY raised_at',
          ))
            (row['code'], row['source']),
        ],
        <(Object?, Object?)>[(AlertCodes.backupStale, kArchiveAlertSource)],
        reason: '한국 날 · 코드마다 한 건',
      );
    },
  );

  test('⑤ 겹침 0 — 일일 한 번이 커밋에서 멈춘 동안 «지금 백업»은 시작하지 않는다', () async {
    final OperatorRuntime r = runtime(view: live(), ops: _ops());
    final OperatorArchive a = archiveOf(r);
    remote.hold = Completer<void>();
    final Future<DailyArchiveRunReport?> daily = a.runDaily();
    for (int i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    // 누른 때 = 다음 분(🟡 같은 분 = 그날 지점과 이름이 같아 BACKUP_REMOTE_CONFLICT — 이름 = 분 · 설계 13 §8 R353 메모).
    clock.now = clock.now.add(const Duration(minutes: 1));
    final OperatorBackup b = OperatorBackup(r, upload: a);
    addTearDown(b.dispose);
    final Future<ActionResult> now = b.run('ar-1', const <String, String>{});
    for (int i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(_sqlite(a.backupDir), isEmpty, reason: '앞 것이 끝나기 전');
    remote.hold!.complete();
    remote.hold = null;
    expect((await daily)!.remote!.pushedDays, hasLength(2));
    expect((await now).level, UiLevel.ok);
    expect(_sqlite(a.backupDir), hasLength(1));
  });

  test('⑥ 깨어남 뒤 칸 = 읽기 모델 → 운영 표 → 아카이브 차례 · 아카이브가 던져도 끝난다', () async {
    final OperatorRuntime r = OperatorRuntime(files: files, clock: clock);
    final List<String> seen = <String>[];
    r.attachArchive(() async {
      seen.add('archive');
      throw StateError('망');
    });
    r.attachOpsPush(() async => seen.add('ops'));
    r.attachReadModelPush(() async => seen.add('rm'));
    await r.pushReadModelsOnce();
    expect(seen, <String>['rm', 'ops', 'archive']);
    await r.pushReadModelsOnce();
    expect(seen, hasLength(6));
  });

  test('⑦ 운영 원격 원천 = 이름 파일 + 금고 토큰(하나라도 없음 = null · 망 0)', () async {
    final GithubArchiveRepoFile repo = GithubArchiveRepoFile(
      '${files.directory}/../repo.json',
    );
    final MemorySecretVault vault = MemorySecretVault();
    final http.Client client = MockClient(
      (http.Request _) async => throw StateError('망 0 이어야 한다'),
    );
    addTearDown(client.close);
    Future<ArchiveRemote?> of({bool withRepo = true, bool withVault = true}) =>
        operatorArchiveRemote(
          repo: withRepo ? repo : null,
          vault: withVault ? vault : null,
        )(client);
    expect(await of(withRepo: false), isNull);
    expect(await of(withVault: false), isNull);
    expect(await of(), isNull, reason: '이름 파일 없음');
    await repo.write('owner/aaq-archive');
    expect(await of(), isNull, reason: '토큰 없음');
    await vault.write(GithubArchiveRemote.tokenId, '   ');
    expect(await of(), isNull, reason: '빈 토큰');
    await vault.write(GithubArchiveRemote.tokenId, 'test-token-not-real');
    final ArchiveRemote? got = await of();
    expect(got, isA<GithubArchiveRemote>());
    expect((got! as GithubArchiveRemote).repo, 'owner/aaq-archive');
  });
}
