// 🆕 D9g1(설계 13 §8 R360 · 01 §8 미결 322 · 395 ⓒ · R267 «복원 원장의 쥔 epoch = 회수 epoch» · R352 한 걸음) — X1 비상 복원 엔진 몫.
//
// 🔵 잡는 것(실 SQLite · 골든 원장 · 실전 개시 · 스탬프 · 아카이브 · «지금 백업»으로 올린 원격 지점 · sim 회수 · 재발급 기록):
//    ① 🔴 문 닫힘(기본) = `X1_EMERGENCY_RESTORE_CLOSED` · 원격 읽기 0 · 파일 0
//    ② 복원 = live 자리에 가장 새 지점 · 비상 복구(결정 = 선언 · epoch = 회수 epoch) · 리스 세대(sync_state SUPABASE = 회수 epoch ·
//       마지막 원격 성공 = 서버 REVOKED 시각 · 봉인 풂) · 선언 결정 1행(SAFETY · X1_EMERGENCY_DECLARED · 개시 판 · 복원 날) ·
//       찍힌 체인 그대로(체인 판정 통과 · 마지막 스탬프 = 매니페스트) · 다시 = X1_LIVE_EXISTS
//    ③ 🆕 322 손상 원장(머리 깨짐 · 쪽 깨짐 = 여는 길이 붙인 손상) · 찌꺼기(0바이트 본체 · 본체 없는 -wal) = `quarantine/live-<판>` 로 옮김
//       (바이트 그대로 · 덮어쓰기 0 · sim 그대로) → 복원 · 🔴 멀쩡함 = X1_LIVE_EXISTS · 손상 아닌 거부(새 판) = X1_LIVE_REFUSED(파일 그대로)
//    ④ 🔴 격리 앞에서 멈춤(손상 원장 그대로 · 격리 0 · live 0): 회수 없음 · 신뢰 시각 모름 · 펜싱 대기 · 재발급 남음 · 안내 모드 · 원격 없음 ·
//       전송 실패 · 바이트 바뀜 · 체크포인트 꼴 · epoch 안 오름 · 같은 선언 이미 · 복원 날 스탬프
//    ⑤ 같은 폰 — 지점에 이 폰의 지난 복구(전에 받은 원장)가 실려 와도 복원 · 새 복구가 마지막 · 가장 새 지점을 고른다
//    ⑥ 꺼짐 지점(격리 본체만 · 격리 끝 · `.partial` · 저널 커밋 · 닫음 · 놓음) — 그때의 원장 폴더를 베껴 «거기서 꺼진 폰» → 놓기 앞 = 다시 = 통과
//       (복구 · 선언 하나 · 찌꺼기 0 · 남은 곁 파일 = 본체가 간 같은 격리 폴더로) · 놓은 뒤 = X1_LIVE_EXISTS(원격 0)
//    ⑦ 복구 시작 선언 갈래 — 계획 + 선언 = ArgumentError · 개시 없음 · 같은 결정 = 쓰기 0 · 선언 없는 비상 = 앞 그대로 · 판정 함수
//    ⑨ 🆕 R412(미결 530) — 통과 = sim 에 끝 행 하나(거부 = 0) · 끝난 판 + 손상 live = `FENCING_NOT_STARTED`(원격 0 · 원장 그대로) · 새 회수 판 =
//       둘째 복원까지 통과 · 놓기와 끝 행 사이에 꺼짐 = live 의 복구로 잇는다(같은 결정 · 비상일 때만)
//    ⑧ 격리 함수 — 옮길 것 없음 = StateError · 같은 이름이 있으면 새 폴더(-2 · -3) · 본체 먼저.
// 🔴 실 Supabase · GitHub 0(가짜 원격) · 시험 값 = 이어 붙여 만든 합성 값.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/ledger_golden.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

/// 가짜 비공개 아카이브 저장소.
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  int reads = 0;
  bool failReads = false;

  @override
  Future<Uint8List?> read(String path) async {
    if (failReads) throw const SocketException('망 끊김(주입 · 읽기)');
    reads++;
    return files[path];
  }

  @override
  Future<List<String>> list(String dir) async {
    if (failReads) throw const SocketException('망 끊김(주입 · 목록)');
    reads++;
    return <String>[
      for (final String p in files.keys)
        if (p.startsWith('$dir/') && !p.substring(dir.length + 1).contains('/'))
          p.substring(dir.length + 1),
    ];
  }

  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async => files.addAll(add);
}

// 한국 11-03 06:30 — 11-02 까지 스탬프 · 아카이브 / 10:00 «지금 백업» / 11:00 회수(서버 REVOKED) / 한국 11-04 12:00 복원.
final DateTime _t1 = DateTime.utc(2026, 11, 2, 21, 30);
final DateTime _t3 = DateTime.utc(2026, 11, 3, 1);
final DateTime _rv = DateTime.utc(2026, 11, 3, 2);
final DateTime _t5 = DateTime.utc(2026, 11, 4, 3);
const String _old = 'dev-old';
const String _new = 'dev-new';
const int _epoch = 1;
const String _run = 'rec-2026-11-03-1';
const String _decision = 'X1EMG-cmd-1';
final FencingConfig _fence = FencingConfig(margin: const Duration(minutes: 10));

const Map<String, String> _secrets = <String, String>{
  'kis.live.app_key': 'kis-app-key-not-in-ledger-0123',
  'github.archive_token': 'archive-token-not-in-ledger-89ab',
  'supabase.project_url': 'https://proj-test.supabase.co',
  'supabase.publishable_key': 'sb-publishable-test-cdef',
  'supabase.refresh_token': 'refresh-token-test-0246',
};

// 🆕 D9g2(R361 GH1 · 미결 306) — 재발급 끝 = GitHub 토큰까지 넷.
const Map<ReissueItem, String?> _reissueAll = <ReissueItem, String?>{
  ReissueItem.kisAppKey: '0123abcd',
  ReissueItem.watchdogPingKey: '4567cdef',
  ReissueItem.githubPat: '89ab0123',
  ReissueItem.supabaseSession: null,
};

void _seedLiveOpening(Database db) => db.execute(
  'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
  "VALUES ('open-1', '2026-11-01T00:00:00.000Z', '2026-11-01', 'LIVE', 'MANUAL', 'P0S', '실전 개시', ?, 'cfg-open')",
  <Object?>[DecisionReasonCodes.openingBalance],
);

LedgerOpenRefusal _refusedBy(void Function() open) {
  try {
    open();
  } on LedgerOpenRefusal catch (e) {
    return e;
  }
  throw TestFailure('열렸다');
}

void main() {
  late Directory dir;
  late Directory oldDir;
  late Directory newDir;
  late _Clock clock;
  late _Trusted trusted;
  late Database old;
  late Database sim;
  late _Remote remote;
  final List<Database> extraSims = <Database>[];
  int simSeq = 0;

  final String liveName = LedgerFile.live.fileName;
  String livePath() => '${newDir.path}/$liveName';
  String quarantineOf([String suffix = '']) =>
      '${newDir.path}/$kLedgerQuarantineDir/live-$_run$suffix';

  Set<String> manifestPaths() => <String>{
    for (final String p in remote.files.keys)
      if (p.startsWith('backup/') && p.endsWith('.manifest.json')) p,
  };

  BackupManifest manifestAt(String path) =>
      BackupManifest.parse(utf8.decode(remote.files[path]!));

  /// 옛 폰 원장을 그 시각으로 «지금 백업» → 원격(가장 새 지점).
  Future<void> backupOld(DateTime at) async {
    clock.at = at;
    final BackupNowResult r =
        await ArchiveRemoteSyncJob(
          old,
          clock: clock,
          root: '${dir.path}/repo',
          mode: RunMode.live,
          remote: remote,
          vault: MemorySecretVault(_secrets),
          derivedResyncDailyCap: 1,
        ).backupNow(
          deviceId: _old,
          epoch: _epoch,
          lease: () async => LeaseVerdict.valid,
          backupUpload: true,
          dir: Directory('${dir.path}/backup'),
          staging: Directory('${dir.path}/staging'),
          scratch: Directory('${dir.path}/backup_scratch'),
        );
    expect(r.pushFailed, isFalse);
    expect(r.push?.remotePoint, isNotNull, reason: '원격 지점이 올라갔다');
  }

  /// sim 원장에 회수 판 + 재발급 기록.
  Database simWith(
    Database s, {
    bool revoke = true,
    int epoch = _epoch + 1,
    DateTime? revokedAt,
    Map<ReissueItem, String?> reissued = _reissueAll,
  }) {
    if (!revoke) return s;
    final DateTime at = revokedAt ?? _rv;
    final SqliteX1EmergencyStore store = SqliteX1EmergencyStore(s)
      ..recordRevoked(
        runId: _run,
        decisionId: _decision,
        operatorEpoch: epoch,
        revokedAtUtc: at,
        newCodeHash: 'sha256:${'a' * 32}:${'b' * 64}',
      );
    reissued.forEach(
      (ReissueItem i, String? fp) => expect(
        store.recordReissue(
          runId: _run,
          item: i,
          fingerprint: fp,
          priorFingerprints: const <String>{},
          trustedNowUtc: at.add(const Duration(hours: 25)),
        ),
        isNull,
        reason: i.wire,
      ),
    );
    return s;
  }

  Database freshSim({
    bool revoke = true,
    int epoch = _epoch + 1,
    DateTime? revokedAt,
    Map<ReissueItem, String?> reissued = _reissueAll,
  }) {
    final Directory d = Directory('${dir.path}/sim${simSeq++}')..createSync();
    final Database s = openLocalLedger(
      d.path,
      RunMode.simInternal,
      clock: () => _t3,
    );
    extraSims.add(s);
    return simWith(
      s,
      revoke: revoke,
      epoch: epoch,
      revokedAt: revokedAt,
      reissued: reissued,
    );
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('aaq_x1g_');
    Directory('${dir.path}/repo').createSync();
    oldDir = Directory('${dir.path}/old')..createSync();
    newDir = Directory('${dir.path}/new')..createSync();
    Directory('${dir.path}/rscratch').createSync();
    clock = _Clock(_t1);
    trusted = _Trusted(_t5);
    old = openLocalLedger(oldDir.path, RunMode.live, clock: () => _t3);
    loadLedgerGolden(old);
    _seedLiveOpening(old);
    LedgerHashStamper(old, clock: clock).stampThrough('2026-11-02');
    LedgerArchiveWriter(
      old,
      root: '${dir.path}/repo',
      mode: RunMode.live,
      clock: clock,
      writerDeviceId: _old,
      operatorEpoch: _epoch,
    ).archiveStamped();
    old.execute(
      "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', ?, 'u0')",
      <Object?>[_epoch],
    );
    remote = _Remote();
    await backupOld(_t3);
    final Directory simDir = Directory('${dir.path}/simmain')..createSync();
    sim = simWith(
      openLocalLedger(simDir.path, RunMode.simInternal, clock: () => _t3),
    );
    clock.at = _t5;
    remote.reads = 0;
  });

  tearDown(() {
    old.close();
    sim.close();
    for (final Database s in extraSims) {
      s.close();
    }
    extraSims.clear();
    dir.deleteSync(recursive: true);
  });

  SqliteX1EmergencyRestorer restorer({
    Database? withSim,
    void Function(X1EmergencyRestorePoint p)? probe,
  }) => SqliteX1EmergencyRestorer(
    deviceId: _new,
    ledgerDir: newDir.path,
    sim: withSim ?? sim,
    inbox: Directory('${dir.path}/inbox'),
    scratch: Directory('${dir.path}/rscratch'),
    trusted: trusted,
    clock: clock,
    remote: remote,
    fencing: _fence,
    open: true,
    placeProbe: probe,
  );

  Future<X1EmergencyRestoreResult> restore({
    Database? withSim,
    LedgerOpenRefusal? refusal,
    OperatingMode mode = OperatingMode.autoTrade,
  }) =>
      restorer(withSim: withSim)
          .restore(operatingMode: mode, liveRefusal: refusal);

  /// 이 폰에 멀쩡한 live 원장을 만든다(닫음).
  void makeLive() =>
      openLocalLedger(newDir.path, RunMode.live, clock: () => _t3).close();

  /// 🆕 322 — 머리가 0인 live + 남은 -wal(여는 길 = 손상) → 그 거부.
  LedgerOpenRefusal damageHeader() {
    makeLive();
    final File f = File(livePath());
    final Uint8List b = f.readAsBytesSync();
    for (int i = 0; i < 16; i++) {
      b[i] = 0;
    }
    f.writeAsBytesSync(b, flush: true);
    File('${livePath()}-wal')
        .writeAsBytesSync(List<int>.filled(64, 7), flush: true);
    final LedgerOpenRefusal r = _refusedBy(
      () => openLocalLedger(newDir.path, RunMode.live).close(),
    );
    expect(r.damaged, isTrue);
    return r;
  }

  /// 원장 폴더 파일(상대 이름 → 바이트 · 하위 폴더 포함 · `-shm` 빼고 — 꺼지면 공유 메모리는 다시 만든다).
  Map<String, Uint8List> filesOf(Directory d) => <String, Uint8List>{
    for (final FileSystemEntity e in d.listSync(recursive: true))
      if (e is File && !e.path.endsWith('-shm'))
        e.path.substring(d.path.length + 1).replaceAll(r'\', '/'): e
            .readAsBytesSync(),
  };

  Set<String> namesOf(Directory d) => filesOf(d).keys.toSet();

  bool liveAny() => <String>[
    '',
    ...kLedgerSidecars,
  ].any((String s) => File('${livePath()}$s').existsSync());

  /// 격리 앞에서 멈췄다 — 원장 폴더 그대로 · 격리 폴더 0.
  void untouched(Map<String, Uint8List> before) {
    expect(filesOf(newDir), before);
    expect(
      Directory('${newDir.path}/$kLedgerQuarantineDir').existsSync(),
      isFalse,
    );
  }

  /// 복원된 live 를 본다.
  void expectRestored(String runId) {
    final Database l = openLocalLedger(newDir.path, RunMode.live);
    try {
      final RecoveryRun run = latestRecoveryOf(l, _new)!;
      expect(run.runId, runId);
      expect(run.kind, MigrationKind.emergency);
      expect(run.operatorEpoch, _epoch + 1);
      expect(run.decisionId, _decision);
      expect(run.manifest.operatorEpoch, _epoch);
      expect(run.restoredAtUtc, _t5);
      expect(run.gapRebuilt, isFalse);
      final Row ss = l
          .select(
            "SELECT status, operator_epoch, last_ok_at FROM sync_state WHERE target = 'SUPABASE'",
          )
          .single;
      expect(ss.values, <Object?>['OK', _epoch + 1, _rv.toIso8601String()]);
      final ResultSet d = l.select(
        'SELECT created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash '
        'FROM decision_log WHERE decision_id = ?',
        <Object?>[_decision],
      );
      expect(d, hasLength(1));
      expect(d.single.values, <Object?>[
        _t5.toIso8601String(),
        '2026-11-04',
        'LIVE',
        'SAFETY',
        P0sStrategyIds.deposit,
        kX1EmergencyDeclaredReason,
        DecisionReasonCodes.x1EmergencyDeclared,
        'cfg-open',
      ]);
      // 🔴 찍힌 체인 그대로(선언 = 복원 날 · 찍히지 않은 날).
      expect(ledgerChainVerdictOf(l).ok, isTrue);
      expect(
        l
            .select(
              'SELECT chain_hash FROM ledger_daily_hash ORDER BY authored_date DESC LIMIT 1',
            )
            .single['chain_hash'],
        run.manifest.chainHash,
      );
      expect(
        l.select(
          'SELECT 1 FROM migration_run WHERE role = ? AND kind = ?',
          <Object?>[MigrationRole.newDevice.wire, MigrationKind.emergency.wire],
        ),
        hasLength(1),
      );
    } finally {
      l.close();
    }
  }

  group('① 문', () {
    test(
      '🔴 기본 = 닫힘(상수 false) · X1_EMERGENCY_RESTORE_CLOSED · 원격 읽기 0 · 파일 0',
      () async {
        expect(kX1EmergencyRestoreOpen, isFalse);
        final LedgerOpenRefusal refusal = damageHeader();
        final Map<String, Uint8List> before = filesOf(newDir);
        final SqliteX1EmergencyRestorer closed = SqliteX1EmergencyRestorer(
          deviceId: _new,
          ledgerDir: newDir.path,
          sim: sim,
          inbox: Directory('${dir.path}/inbox'),
          scratch: Directory('${dir.path}/rscratch'),
          trusted: trusted,
          clock: clock,
          remote: remote,
          fencing: _fence,
        );
        expect(closed.open, isFalse);
        final X1EmergencyRestoreResult r = await closed.restore(
          operatingMode: OperatingMode.autoTrade,
          liveRefusal: refusal,
        );
        expect(r.code, X1EmergencyRestoreCodes.closed);
        expect(r.runId, isNull);
        expect(r.quarantinedTo, isNull);
        expect(remote.reads, 0);
        untouched(before);
        // 🆕 D9g3(R364 DG3) — 다섯째 = X1_REISSUE_NOT_IN_VAULT(운영 앱 430 확인 · 문 · 코드 = core 로 옮김 · 여기서는 다시 내보냄).
        expect(X1EmergencyRestoreCodes.values, hasLength(5));
        expect(closed.toString(), 'SqliteX1EmergencyRestorer($_new)');
      },
    );
  });

  group('② 복원 · 이 폰에 live 없음', () {
    test('🔴 가장 새 지점 · 비상 복구 · 회수 epoch · REVOKED 시각 · 선언 1행 · 체인 그대로 · 격리 0 · 다시 = LIVE_EXISTS', () async {
      final X1EmergencyRestoreResult r = await restore();
      expect(r.code, isNull);
      expect(r.runId, isNotNull);
      expect(r.quarantinedTo, isNull);
      expect(namesOf(newDir), <String>{liveName});
      expect(
        Directory('${dir.path}/rscratch')
            .listSync()
            .where((FileSystemEntity e) => e.path.contains('.verify')),
        isEmpty,
      );
      expectRestored(r.runId!);
      final int reads = remote.reads;
      expect((await restore()).code, X1RestoreResultCodes.liveExists);
      expect(remote.reads, reads, reason: 'live 있음 = 원격 0');
    });

    test('🆕 R475(667 ⓐ) 다음 날 스냅숏만 거부되고 폰을 잃음 = 그 앞 지점으로 복원된다', () async {
      clock.at = DateTime.utc(2026, 11, 3, 21, 30);
      old.execute(
        'INSERT INTO read_model_push(table_name, last_pushed_key, last_ok_at, row_version, status) '
        "VALUES ('x', ?, NULL, 0, 'OK')",
        <Object?>['ghp_${'a' * 36}'],
      );
      final DailyArchiveRunReport day =
          await DailyArchiveRun(
            old,
            clock: clock,
            root: '${dir.path}/repo',
            mode: RunMode.live,
            vault: MemorySecretVault(_secrets),
            derivedResyncDailyCap: 1,
            remote: remote,
          ).run(
            deviceId: _old,
            epoch: _epoch,
            lease: () async => LeaseVerdict.valid,
            backupUpload: true,
            staging: Directory('${dir.path}/staging'),
            scratch: Directory('${dir.path}/backup_scratch'),
            backupDir: Directory('${dir.path}/backup'),
          );
      expect(day.local!.archived, <String>['2026-11-03']);
      expect(day.remote!.snapshotReject, BackupRemoteCodes.secretBlocked);
      clock.at = _t5;
      final X1EmergencyRestoreResult r = await restore();
      expect(r.code, isNull);
      expectRestored(r.runId!);
    });

    test('겹쳐 누름 = 한 번(같은 결과)', () async {
      final SqliteX1EmergencyRestorer x = restorer();
      final List<X1EmergencyRestoreResult> both = await Future.wait(
        <Future<X1EmergencyRestoreResult>>[
          x.restore(operatingMode: OperatingMode.autoTrade),
          x.restore(operatingMode: OperatingMode.autoTrade),
        ],
      );
      expect(both.first.code, isNull);
      expect(both.last.runId, both.first.runId);
      expectRestored(both.first.runId!);
    });

    test('🔴 이 폰의 live 를 잃음(파일 0 · 거부 = 사라짐) = 그대로 복원', () async {
      final LedgerOpenRefusal lost = LedgerOpenRefusal(
        LedgerOpenKind.openFailed,
        '잃음(합성)',
        cause: StateError('사라짐'),
      );
      final X1EmergencyRestoreResult r = await restore(refusal: lost);
      expect(r.code, isNull);
      expect(r.quarantinedTo, isNull);
      expectRestored(r.runId!);
    });
  });

  group('③ 🆕 322 이 폰의 live 자리', () {
    test(
      '🔴 머리 깨짐 + -wal = 손상 → 격리(본체 · -wal 바이트 그대로 · sim 그대로) → 복원',
      () async {
        final LedgerOpenRefusal refusal = damageHeader();
        final Uint8List main = File(livePath()).readAsBytesSync();
        final Uint8List wal = File('${livePath()}-wal').readAsBytesSync();
        final X1EmergencyRestoreResult r = await restore(refusal: refusal);
        expect(r.code, isNull);
        expect(r.quarantinedTo, quarantineOf());
        expect(File('${quarantineOf()}/$liveName').readAsBytesSync(), main);
        expect(File('${quarantineOf()}/$liveName-wal').readAsBytesSync(), wal);
        expect(namesOf(newDir), <String>{
          liveName,
          '$kLedgerQuarantineDir/live-$_run/$liveName',
          '$kLedgerQuarantineDir/live-$_run/$liveName-wal',
        });
        expectRestored(r.runId!);
        expect(
          sim.select(
            'SELECT 1 FROM command_inbox WHERE command_id = ?',
            <Object?>[_run],
          ),
          hasLength(1),
          reason: 'sim 원장 그대로',
        );
      },
    );

    test('🔴 쪽 깨짐(SQLITE_CORRUPT · 여는 길이 붙인 손상) → 격리 → 복원', () async {
      makeLive();
      final File f = File(livePath());
      final Uint8List b = f.readAsBytesSync();
      for (int i = 100; i < 116; i++) {
        b[i] = 0xff;
      }
      f.writeAsBytesSync(b, flush: true);
      final LedgerOpenRefusal refusal = _refusedBy(
        () => openLocalLedger(newDir.path, RunMode.live).close(),
      );
      expect(refusal.damaged, isTrue);
      expect((refusal.cause! as SqliteException).resultCode, 11);
      final X1EmergencyRestoreResult r = await restore(refusal: refusal);
      expect(r.code, isNull);
      expect(File('${quarantineOf()}/$liveName').readAsBytesSync(), b);
      expectRestored(r.runId!);
    });

    test('🔴 찌꺼기 — 본체 없는 -wal = 격리(거부 없이도) → 복원', () async {
      File('${livePath()}-wal').writeAsBytesSync(<int>[1, 2, 3], flush: true);
      final X1EmergencyRestoreResult r = await restore();
      expect(r.code, isNull);
      expect(r.quarantinedTo, quarantineOf());
      expect(File('${quarantineOf()}/$liveName-wal').readAsBytesSync(), <int>[
        1,
        2,
        3,
      ]);
      expectRestored(r.runId!);
    });

    test('🔴 찌꺼기 — 0바이트 본체 = 격리 → 복원', () async {
      File(livePath()).createSync();
      final X1EmergencyRestoreResult r = await restore();
      expect(r.code, isNull);
      expect(File('${quarantineOf()}/$liveName').lengthSync(), 0);
      expectRestored(r.runId!);
    });

    test('🔴 멀쩡한 live(거부 없음) = X1_LIVE_EXISTS · 원격 0 · 파일 그대로', () async {
      makeLive();
      final Map<String, Uint8List> before = filesOf(newDir);
      expect((await restore()).code, X1RestoreResultCodes.liveExists);
      expect(remote.reads, 0);
      untouched(before);
    });

    test('🔴 손상 아닌 거부(앱보다 새 판) = X1_LIVE_REFUSED · 원격 0 · 파일 한 바이트도 그대로', () async {
      makeLive();
      sqlite3.open(livePath())
        ..execute(
          "INSERT INTO schema_version VALUES (${schemaVersion + 1}, 't', 'x')",
        )
        ..close();
      final LedgerOpenRefusal refusal = _refusedBy(
        () => openLocalLedger(newDir.path, RunMode.live).close(),
      );
      expect(refusal.kind, LedgerOpenKind.newerThanApp);
      expect(refusal.damaged, isFalse);
      final Map<String, Uint8List> before = filesOf(newDir);
      expect(
        (await restore(refusal: refusal)).code,
        X1EmergencyRestoreCodes.liveRefused,
      );
      expect(remote.reads, 0);
      untouched(before);
    });
  });

  group('④ 🔴 격리 앞에서 멈춤(손상 원장 그대로)', () {
    late LedgerOpenRefusal refusal;
    late Map<String, Uint8List> before;
    setUp(() {
      refusal = damageHeader();
      before = filesOf(newDir);
    });

    Future<String?> code({
      Database? withSim,
      OperatingMode mode = OperatingMode.autoTrade,
    }) async {
      final X1EmergencyRestoreResult r = await restore(
        withSim: withSim,
        refusal: refusal,
        mode: mode,
      );
      expect(r.runId, isNull);
      expect(r.quarantinedTo, isNull);
      return r.code;
    }

    test('회수 없음 = FENCING_NOT_STARTED · 원격 0', () async {
      expect(
        await code(withSim: freshSim(revoke: false)),
        X1FencingResultCodes.notStarted,
      );
      expect(remote.reads, 0);
      untouched(before);
    });

    test('신뢰 시각 모름 · 펜싱 대기(끝 1초 앞까지) = 그 코드 · 원격 0', () async {
      trusted.at = null;
      expect(await code(), SafetyCommonResultCodes.trustedTimeUnknown);
      trusted.at = _rv.add(const Duration(hours: 1));
      expect(await code(), X1FencingResultCodes.waiting);
      trusted.at = fencingWaitEndOf(
        _rv,
        _fence,
      ).subtract(const Duration(seconds: 1));
      expect(await code(), X1FencingResultCodes.waiting);
      expect(remote.reads, 0);
      untouched(before);
    });

    test('재발급 남음 = X1_REISSUE_INCOMPLETE · 원격 0', () async {
      expect(
        await code(
          withSim: freshSim(
            reissued: const <ReissueItem, String?>{
              ReissueItem.kisAppKey: '0123abcd',
              ReissueItem.supabaseSession: null,
            },
          ),
        ),
        X1EmergencyRestoreCodes.reissueIncomplete,
      );
      expect(remote.reads, 0);
      untouched(before);
    });

    test('🆕 R361 GH1 — GitHub 토큰만 남음 = X1_REISSUE_INCOMPLETE · 원격 0(옛 폰 토큰 펜싱 구멍)', () async {
      expect(
        await code(
          withSim: freshSim(
            reissued: const <ReissueItem, String?>{
              ReissueItem.kisAppKey: '0123abcd',
              ReissueItem.watchdogPingKey: '4567cdef',
              ReissueItem.supabaseSession: null,
            },
          ),
        ),
        X1EmergencyRestoreCodes.reissueIncomplete,
      );
      expect(remote.reads, 0);
      untouched(before);
    });

    test('안내 모드 = X1_ADVISORY_PENDING · 원격 0', () async {
      expect(
        await code(mode: OperatingMode.advisory),
        MigrationStartCodes.advisoryPending,
      );
      expect(remote.reads, 0);
      untouched(before);
    });

    test('원격 없음 · 매니페스트 꼴 아님 · 전송 실패', () async {
      final Map<String, Uint8List> keep = Map<String, Uint8List>.of(
        remote.files,
      );
      remote.files.removeWhere((String p, _) => p.startsWith('backup/'));
      expect(await code(), BackupRemoteCodes.remoteMissing);
      remote.files
        ..clear()
        ..addAll(keep);
      remote.files[manifestPaths().single] = Uint8List.fromList(
        utf8.encode('{not json'),
      );
      expect(await code(), BackupRemoteCodes.remoteMissing);
      remote.files
        ..clear()
        ..addAll(keep);
      remote.failReads = true;
      expect(await code(), X1PlanReceiveCodes.backupFetchFailed);
      untouched(before);
    });

    test('🔴 원격 바이트 바뀜 = RESTORE_SHA_MISMATCH · 체크포인트 꼴 · 없음 = 되감음', () async {
      final String snap = remote.files.keys.singleWhere(
        (String p) => p.startsWith('backup/') && p.endsWith('.sqlite'),
      );
      final Uint8List keep = remote.files[snap]!;
      final Uint8List b = Uint8List.fromList(keep);
      b[b.length - 1] ^= 0xff;
      remote.files[snap] = b;
      expect(await code(), X1RestoreResultCodes.shaMismatch);
      remote.files[snap] = keep;
      const String cp = 'archive/checkpoint.json';
      final Uint8List cpKeep = remote.files[cp]!;
      remote.files[cp] = Uint8List.fromList(utf8.encode('{"bad":1}'));
      expect(await code(), RestoreReason.rollback.wire);
      remote.files.remove(cp);
      expect(await code(), RestoreReason.rollback.wire);
      remote.files[cp] = cpKeep;
      untouched(before);
    });

    test('🔴 회수 epoch ≤ 매니페스트 epoch = X1_EPOCH_NOT_ADVANCED', () async {
      expect(
        await code(withSim: freshSim(epoch: _epoch)),
        X1RecoveryResultCodes.epochNotAdvanced,
      );
      untouched(before);
    });

    test('🔴 복원 날이 지점에 이미 스탬프 = X1_RESTORE_DAY_STAMPED(시계)', () async {
      // 회수 = 한국 11-01 09:00 · 지금 = 한국 11-02 12:00(펜싱 끝 · 11-02 는 지점에 찍힘).
      trusted.at = DateTime.utc(2026, 11, 2, 3);
      expect(
        await code(withSim: freshSim(revokedAt: DateTime.utc(2026, 11, 1))),
        X1EmergencyRestoreCodes.dayStamped,
      );
      untouched(before);
    });

    test('🔴 같은 선언이 지점에 이미 = X1_RUN_EXISTS', () async {
      old.execute(
        'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
        "VALUES (?, '2026-11-03T03:00:00.000Z', '2026-11-03', 'LIVE', 'SAFETY', 'P0S', '선언(합성)', ?, 'cfg-open')",
        <Object?>[_decision, DecisionReasonCodes.x1EmergencyDeclared],
      );
      await backupOld(DateTime.utc(2026, 11, 3, 4));
      clock.at = _t5;
      expect(await code(), X1JournalResultCodes.runExists);
      untouched(before);
    });
  });

  group('⑤ 같은 폰', () {
    test('🔴 지점에 이 폰의 지난 복구가 있어도 복원 · 새 복구가 마지막 · 가장 새 지점', () async {
      final Set<String> first = manifestPaths();
      old.execute(
        'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
        "VALUES ('mig-2026-10-20-1', ?, ?, ?, 1, 'D03-x', '2026-10-20T01:00:00.000Z')",
        <Object?>[MigrationKind.plan.wire, MigrationRole.newDevice.wire, _new],
      );
      await backupOld(DateTime.utc(2026, 11, 3, 4));
      clock.at = _t5;
      final Set<String> added = manifestPaths().difference(first);
      expect(added, hasLength(1));
      final X1EmergencyRestoreResult r = await restore();
      expect(r.code, isNull);
      expectRestored(r.runId!);
      final Database l = openLocalLedger(newDir.path, RunMode.live);
      try {
        expect(
          l
              .select(
                'SELECT run_id FROM migration_run WHERE device_id = ? AND role = ? ORDER BY started_at',
                <Object?>[_new, MigrationRole.newDevice.wire],
              )
              .map((Row x) => x['run_id']),
          <Object?>['mig-2026-10-20-1', r.runId],
        );
        expect(
          latestRecoveryOf(l, _new)!.manifest.sha256,
          manifestAt(added.single).sha256,
          reason: '가장 새 지점(두 번째 백업)',
        );
      } finally {
        l.close();
      }
    });
  });

  group('⑥ 꺼짐 지점', () {
    /// 손상 원장에서 복원 한 번을 끝까지 돌리며 지점마다 그때의 원장 폴더를 베낀다.
    Future<
      ({String runId, Map<X1EmergencyRestorePoint, Map<String, Uint8List>> at})
    >
    restoreCopying() async {
      final LedgerOpenRefusal refusal = damageHeader();
      final Map<X1EmergencyRestorePoint, Map<String, Uint8List>> at =
          <X1EmergencyRestorePoint, Map<String, Uint8List>>{};
      // 🆕 R412 — 끝까지 도는 것은 딴 sim 에서(꺼진 폰의 [sim] 에는 끝 행이 없다).
      final X1EmergencyRestoreResult r = await restorer(
        withSim: freshSim(),
        probe: (X1EmergencyRestorePoint p) => at[p] = filesOf(newDir),
      ).restore(operatingMode: OperatingMode.autoTrade, liveRefusal: refusal);
      expect(r.code, isNull);
      return (runId: r.runId!, at: at);
    }

    void crashAt(Map<String, Uint8List> files) {
      for (final FileSystemEntity e in newDir.listSync()) {
        e.deleteSync(recursive: true);
      }
      files.forEach((String name, Uint8List b) {
        final File f = File('${newDir.path}/$name');
        f.parent.createSync(recursive: true);
        f.writeAsBytesSync(b, flush: true);
      });
    }

    final String q = '$kLedgerQuarantineDir/live-$_run';
    final String partial = '$liveName.partial';

    test(
      '🔴 지점 = 여섯 차례대로 · 격리 = 본체 먼저 → -wal · .partial → 커밋(-wal) → 닫음 → live',
      () async {
        final Map<X1EmergencyRestorePoint, Map<String, Uint8List>> at =
            (await restoreCopying()).at;
        expect(at.keys, X1EmergencyRestorePoint.values);
        Set<String> names(X1EmergencyRestorePoint p) => at[p]!.keys.toSet();
        expect(names(X1EmergencyRestorePoint.quarantineMainMoved), <String>{
          '$liveName-wal',
          '$q/$liveName',
        });
        expect(names(X1EmergencyRestorePoint.quarantined), <String>{
          '$q/$liveName',
          '$q/$liveName-wal',
        });
        expect(names(X1EmergencyRestorePoint.partialWritten), <String>{
          '$q/$liveName',
          '$q/$liveName-wal',
          partial,
        });
        expect(names(X1EmergencyRestorePoint.journalCommitted), <String>{
          '$q/$liveName',
          '$q/$liveName-wal',
          partial,
          '$partial-wal',
        });
        expect(names(X1EmergencyRestorePoint.partialClosed), <String>{
          '$q/$liveName',
          '$q/$liveName-wal',
          partial,
        });
        expect(names(X1EmergencyRestorePoint.placed), <String>{
          '$q/$liveName',
          '$q/$liveName-wal',
          liveName,
        });
      },
    );

    test('🔴 격리 본체만 옮기고 꺼짐 = 남은 -wal = «사라짐» → 다시 = 같은 격리 폴더로 잇고 복원', () async {
      crashAt(
        (await restoreCopying()).at[X1EmergencyRestorePoint
            .quarantineMainMoved]!,
      );
      expect(File(livePath()).existsSync(), isFalse);
      // 운영 앱은 본체 없는 곁 파일을 «사라짐»으로 읽는다(옛 본체가 멀쩡해 보이는 자리 0).
      expect(
        () => ledgerFileExists(newDir.path, LedgerFile.live),
        throwsStateError,
      );
      final X1EmergencyRestoreResult again = await restore();
      expect(again.code, isNull);
      expect(again.quarantinedTo, quarantineOf());
      expect(namesOf(newDir), <String>{
        liveName,
        '$q/$liveName',
        '$q/$liveName-wal',
      });
      expectRestored(again.runId!);
    });

    for (final X1EmergencyRestorePoint p in <X1EmergencyRestorePoint>[
      X1EmergencyRestorePoint.quarantined,
      X1EmergencyRestorePoint.partialWritten,
      X1EmergencyRestorePoint.journalCommitted,
      X1EmergencyRestorePoint.partialClosed,
    ]) {
      test(
        '🔴 놓기 앞 꺼짐(${p.name}) = live 0 · 다시 = 통과 · 복구 · 선언 하나 · 격리 그대로 · 찌꺼기 0',
        () async {
          crashAt((await restoreCopying()).at[p]!);
          expect(liveAny(), isFalse);
          final Map<String, Uint8List> quarantined = <String, Uint8List>{
            for (final MapEntry<String, Uint8List> e in filesOf(newDir).entries)
              if (e.key.startsWith('$kLedgerQuarantineDir/')) e.key: e.value,
          };
          expect(quarantined, hasLength(2));
          final X1EmergencyRestoreResult again = await restore();
          expect(again.code, isNull);
          expect(again.quarantinedTo, isNull, reason: '이번엔 옮길 것 0');
          expectRestored(again.runId!);
          expect(namesOf(newDir), <String>{liveName, ...quarantined.keys});
          for (final MapEntry<String, Uint8List> e in quarantined.entries) {
            expect(File('${newDir.path}/${e.key}').readAsBytesSync(), e.value);
          }
        },
      );
    }

    test('🔴 놓은 뒤 꺼짐 = live 안에 비상 복구 · 다시 = X1_LIVE_EXISTS(원격 0)', () async {
      final ({
        String runId,
        Map<X1EmergencyRestorePoint, Map<String, Uint8List>> at,
      })
      first = await restoreCopying();
      crashAt(first.at[X1EmergencyRestorePoint.placed]!);
      expectRestored(first.runId);
      final int reads = remote.reads;
      expect((await restore()).code, X1RestoreResultCodes.liveExists);
      expect(remote.reads, reads);
    });
  });

  group('⑨ 🆕 R412(미결 530) 복원을 끝낸 판', () {
    List<Object?> restoredRows([Database? s]) => <Object?>[
      for (final Row r in (s ?? sim).select(
        'SELECT command_id FROM command_inbox WHERE kind = ?',
        <Object?>[kX1EmergencyRestoredKind],
      ))
        r['command_id'],
    ];

    /// 복원한 live 를 다시 망가뜨린다(여는 길 = 손상).
    LedgerOpenRefusal spoil() {
      File(livePath())
          .writeAsBytesSync(List<int>.filled(8192, 0x5a), flush: true);
      final LedgerOpenRefusal r = _refusedBy(
        () => openLocalLedger(newDir.path, RunMode.live).close(),
      );
      expect(r.damaged, isTrue);
      return r;
    }

    test('🔴 통과 = 끝 행 하나 · 거부 = 끝 행 0', () async {
      final Database waiting = freshSim(
        reissued: const <ReissueItem, String?>{
          ReissueItem.kisAppKey: '0123abcd',
        },
      );
      expect(
        (await restore(withSim: waiting)).code,
        X1EmergencyRestoreCodes.reissueIncomplete,
      );
      expect(restoredRows(waiting), isEmpty);
      expect(SqliteX1EmergencyStore(waiting).openRun(), isNotNull);
      expect((await restore()).code, isNull);
      expect(restoredRows(), <Object?>['$_run:RESTORED']);
      expect(SqliteX1EmergencyStore(sim).openRun(), isNull);
    });

    test('🔴 끝난 판으로는 다시 복원하지 않는다(손상 live = FENCING_NOT_STARTED · 원격 0 · 그대로) → 새 회수 판 = 둘째 복원까지 통과', () async {
      expect((await restore()).code, isNull);
      final LedgerOpenRefusal refusal = spoil();
      final Map<String, Uint8List> before = filesOf(newDir);
      final int reads = remote.reads;
      expect((await restore(refusal: refusal)).code, FencingCodes.notStarted);
      expect(remote.reads, reads);
      untouched(before);

      // 같은 폰의 둘째 비상 — 새 회수(epoch + 1) · 재발급 · 펜싱 뒤 복원.
      const String run2 = 'rec-2026-11-04-1';
      final DateTime rv2 = _t5.add(const Duration(hours: 1));
      final SqliteX1EmergencyStore store = SqliteX1EmergencyStore(sim)
        ..recordRevoked(
          runId: run2,
          decisionId: 'X1EMG-cmd-2',
          operatorEpoch: _epoch + 2,
          revokedAtUtc: rv2,
          newCodeHash: 'sha256:${'c' * 32}:${'d' * 64}',
        );
      clock.at = _t5.add(const Duration(days: 2));
      trusted.at = clock.at;
      _reissueAll.forEach(
        (ReissueItem i, String? fp) => expect(
          store.recordReissue(
            runId: run2,
            item: i,
            fingerprint: fp,
            priorFingerprints: const <String>{},
            trustedNowUtc: clock.at,
          ),
          isNull,
        ),
      );
      final X1EmergencyRestoreResult r = await restore(refusal: refusal);
      expect(r.code, isNull);
      expect(r.quarantinedTo, contains('live-$run2'));
      final Database l = openLocalLedger(newDir.path, RunMode.live);
      try {
        final RecoveryRun run = latestRecoveryOf(l, _new)!;
        expect(
          (run.operatorEpoch, run.decisionId),
          (_epoch + 2, 'X1EMG-cmd-2'),
        );
      } finally {
        l.close();
      }
      expect(restoredRows(), <Object?>['$_run:RESTORED', '$run2:RESTORED']);
      expect(store.openRun(), isNull);
    });

    test(
      '🔴 놓기와 끝 행 사이에 꺼짐 = live 의 비상 복구(같은 결정)로 잇는다 · 다른 결정 · 다른 기기 = 쓰기 0',
      () async {
        expect((await restore()).code, isNull);
        final Database l = openLocalLedger(newDir.path, RunMode.live);
        try {
          final Database crashed = freshSim();
          final SqliteX1EmergencyStore store = SqliteX1EmergencyStore(crashed);
          store.settleRestored(l, deviceId: 'dev-else');
          expect(restoredRows(crashed), isEmpty);
          store.settleRestored(l, deviceId: _new);
          store.settleRestored(l, deviceId: _new);
          expect(restoredRows(crashed), <Object?>['$_run:RESTORED']);
          expect(
            crashed.select(
              'SELECT ingested_at FROM command_inbox WHERE kind = ?',
              <Object?>[kX1EmergencyRestoredKind],
            ).single['ingested_at'],
            _t5.toIso8601String(),
          );
          // 그 뒤의 새 회수 판(다른 결정)은 이 live 로 닫히지 않는다.
          store
            ..recordRevoked(
              runId: 'rec-2026-11-04-1',
              decisionId: 'X1EMG-cmd-2',
              operatorEpoch: _epoch + 2,
              revokedAtUtc: _t5,
              newCodeHash: 'x',
            )
            ..settleRestored(l, deviceId: _new);
          expect(store.openRun()!.runId, 'rec-2026-11-04-1');
        } finally {
          l.close();
        }
      },
    );
  });

  group('⑦ 복구 시작 선언 갈래', () {
    late Database l;
    late BackupManifest manifest;
    setUp(() {
      final Directory d = Directory('${dir.path}/journal')..createSync();
      l = openLocalLedger(d.path, RunMode.live, clock: () => _t3);
      manifest = manifestAt(manifestPaths().single);
    });
    tearDown(() => l.close());

    ({String? runId, String? rejectCode}) start({
      MigrationKind kind = MigrationKind.emergency,
      bool declared = true,
    }) => SqliteRecoveryJournal(l, deviceId: _new, trusted: trusted).start(
      kind: kind,
      operatingMode: OperatingMode.autoTrade,
      decisionId: _decision,
      operatorEpoch: _epoch + 1,
      manifest: manifest,
      leaseClaimedAtUtc: _rv,
      emergencyDeclared: declared,
    );

    int rows(String table) =>
        l.select('SELECT COUNT(*) AS n FROM $table').single['n'] as int;

    test('계획 + 선언 = ArgumentError(쓰기 0)', () {
      expect(() => start(kind: MigrationKind.plan), throwsArgumentError);
      expect(rows('migration_run'), 0);
    });

    test(
      '🔴 개시 없음 = OPS_CONFIG_NO_OPENING · 같은 결정 = X1_RUN_EXISTS · 둘 다 쓰기 0',
      () {
        expect(start().rejectCode, OpsConfigCodes.noOpening);
        expect(rows('migration_run'), 0);
        expect(rows('decision_log'), 0);
        _seedLiveOpening(l);
        expect(start().rejectCode, isNull);
        expect(rows('decision_log'), 2);
        final int runs = rows('migration_run');
        expect(start().rejectCode, X1JournalResultCodes.runExists);
        expect(rows('migration_run'), runs);
        expect(rows('decision_log'), 2);
      },
    );

    test('🔴 선언 없는 비상 시작 = 앞 그대로(이 기기 복구가 있으면 X1_RUN_EXISTS · 선언 행 0)', () {
      expect(start(declared: false).rejectCode, isNull);
      expect(rows('decision_log'), 0);
      expect(start(declared: false).rejectCode, X1JournalResultCodes.runExists);
    });

    test('판정 함수 — 같은 결정(선언 행 · 그 결정의 복구) · 개시 · 스탬프 날(같은 날 · 앞 날 = 거부 · 다음 날 = 통과)', () {
      String? of(DateTime at, [String id = _decision]) =>
          emergencyDeclarationRejectOf(l, decisionId: id, trustedNowUtc: at);
      expect(of(_t5), OpsConfigCodes.noOpening);
      _seedLiveOpening(l);
      expect(of(_t5), isNull);
      l.execute(
        'INSERT INTO ledger_daily_hash (authored_date, day_hash, chain_hash, hash_format_version, row_counts, created_at) '
        "VALUES ('2026-11-04', 'd', 'c', 1, '{}', 'x')",
      );
      expect(of(_t5), X1EmergencyRestoreCodes.dayStamped);
      expect(
        of(DateTime.utc(2026, 11, 3, 3)),
        X1EmergencyRestoreCodes.dayStamped,
      );
      expect(of(DateTime.utc(2026, 11, 4, 15, 30)), isNull, reason: '한국 11-05');
      void run(String id, MigrationRole role, String decision) => l.execute(
        'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
        "VALUES (?, ?, ?, 'dev-z', 2, ?, '2026-11-01T00:00:00.000Z')",
        <Object?>[id, MigrationKind.emergency.wire, role.wire, decision],
      );
      run('mig-z', MigrationRole.newDevice, 'X1EMG-z');
      expect(
        of(DateTime.utc(2026, 11, 5), 'X1EMG-z'),
        X1JournalResultCodes.runExists,
      );
      // 옛 폰 이전(OLD_DEVICE)의 같은 결정 id 는 «그 결정의 복구»가 아니다.
      run('mig-y', MigrationRole.oldDevice, 'X1EMG-y');
      expect(of(DateTime.utc(2026, 11, 5), 'X1EMG-y'), isNull);
    });
  });

  group('⑧ 격리 함수', () {
    test('옮길 것 없음 = StateError(폴더 0)', () {
      expect(() => quarantineLiveLedger(newDir.path, 't'), throwsStateError);
      expect(
        Directory('${newDir.path}/$kLedgerQuarantineDir').existsSync(),
        isFalse,
      );
    });

    test('🔴 같은 이름이 이미 있으면 새 폴더(-2 · -3) · 덮어쓰기 0 · 본체 먼저(뒤 부름 = 본체 뒤 · 곁 파일 앞 한 번)', () {
      final String base = '${newDir.path}/$kLedgerQuarantineDir/live-t';
      File(livePath()).writeAsBytesSync(<int>[1], flush: true);
      expect(quarantineLiveLedger(newDir.path, 't'), base);
      File(livePath()).writeAsBytesSync(<int>[2], flush: true);
      File('${livePath()}-journal').writeAsBytesSync(<int>[3], flush: true);
      final List<String> seen = <String>[];
      final String second = quarantineLiveLedger(
        newDir.path,
        't',
        afterMain: () => seen.add(
          '${File(livePath()).existsSync()}·${File('${livePath()}-journal').existsSync()}',
        ),
      );
      expect(second, '$base-2');
      expect(seen, <String>['false·true']);
      expect(File('$base/$liveName').readAsBytesSync(), <int>[1]);
      expect(File('$second/$liveName').readAsBytesSync(), <int>[2]);
      expect(File('$second/$liveName-journal').readAsBytesSync(), <int>[3]);
      File(livePath()).writeAsBytesSync(<int>[4], flush: true);
      expect(quarantineLiveLedger(newDir.path, 't'), '$base-3');
      expect(liveAny(), isFalse);
    });
  });
}
