// 🆕 R340 D9e2 — 옛 폰 계획 이전 4~9단계 몸통(설계 13 §8 R340 · 01 §8 미결 228 ⓒⓓ · 계약 v1.37 K324 · K326).
//
// 🔵 잡는 것: ① 4 = 지점 + 한 커밋 + 🔴 원격 확인(매니페스트 · 바이트 sha · 원격 체크포인트 머리) → 끝(사실 = 그 매니페스트 · 칸 = 이름 ·
//    sha · 체인 · 날) · 지점 못 만듦 = 그 코드 · 전송 · 읽기 실패 = X1_BACKUP_PUSH_FAILED · 원격 없음 = 스냅숏 거부 코드(없으면
//    X1_BACKUP_NOT_UPLOADED) · 원격 다름 = X1_BACKUP_NOT_CONFIRMED · 거부 = 들어간 채 · 그만두기 됨 · 다시 = 통과
//    (꼴 맞는 매니페스트 칸 하나 다름 포함)
//    ② 5 = 리스 봉인 ③ 6 = Supabase 셋 빼고 지움(값 읽기 0 · 칸 = 수만) ④ 7 = 해시 · 이전 epoch · TTL 을 서버에 · 실패 = Supabase 사전
//    글자 · 서버 코드 그대로 · 만료 없음 = 응답 꼴 · 🔴 HTTP 404 = X1_RETIRE_NOT_MIGRATED(이주 SQL 전) · epoch 0 = LEASE_LOST(호출 0)
//    ⑤ 8 = 서비스 종료 포트
//    ⑥ 9 = 티켓(④ 칸 + 서버 만료 + 7 과 다른 새 논스) · 🔴 원장에 논스 · 페이로드 0 · 재발급 = 새 논스 · 저널 쓰기 0 · 끝나기 전 =
//    X1_STEP_OUT_OF_ORDER · 실패 = 티켓 그대로 ⑦ 포트 없음 = StateError(쓰기 0) · 기본 문 = UnsupportedError · TTL 1 미만 = ArgumentError.
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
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

/// 가짜 비공개 아카이브 저장소(한 커밋 = 전부 또는 0 · 커밋 뒤 손대기 · 커밋 뒤 읽기 실패).
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  int commits = 0;
  int reads = 0;
  bool failCommit = false;
  bool failReadsAfterCommit = false;
  void Function(Map<String, Uint8List> files)? afterCommit;

  @override
  Future<Uint8List?> read(String path) async {
    if (failReadsAfterCommit && commits > 0) {
      throw const SocketException('망 끊김(주입 · 읽기)');
    }
    reads++;
    return files[path];
  }

  @override
  Future<List<String>> list(String dir) async => <String>[
    for (final String p in files.keys)
      if (p.startsWith('$dir/') && !p.substring(dir.length + 1).contains('/'))
        p.substring(dir.length + 1),
  ];

  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async {
    if (failCommit) throw const SocketException('망 끊김(주입)');
    files.addAll(add);
    commits++;
    afterCommit?.call(files);
  }
}

/// 가짜 `device_retire`(부른 값 기록 · 다음 답 고정).
class _Retire {
  final List<({String deviceId, int epoch, String hash, int ttl})> calls =
      <({String deviceId, int epoch, String hash, int ttl})>[];
  LeaseRpcResult next = LeaseRpcResult.answered(
    code: null,
    epoch: _epoch,
    expiresAtUtc: _exp,
  );

  Future<LeaseRpcResult> call({
    required String deviceId,
    required int epoch,
    required String ticketNonceHash,
    required int ticketTtlMinutes,
  }) async {
    calls.add((
      deviceId: deviceId,
      epoch: epoch,
      hash: ticketNonceHash,
      ttl: ticketTtlMinutes,
    ));
    return next;
  }
}

// 한국 11-03 06:30 — 11-02 까지 끝났다(스탬프 · 아카이브) · 한국 11-03 10:00 — 이전 시작 · 단계.
final DateTime _t1 = DateTime.utc(2026, 11, 2, 21, 30);
final DateTime _t3 = DateTime.utc(2026, 11, 3, 1);
final DateTime _exp = DateTime.utc(2026, 11, 3, 1, 30);
const String _dev = 'dev-old';
const int _epoch = 1;
const int _ttl = 45;
const String _checkpoint = 'archive/checkpoint.json';
final RegExp _hex64 = RegExp(r'^[0-9a-f]{64}$');

const Map<String, String> _secrets = <String, String>{
  'kis.live.app_key': 'kis-app-key-not-in-ledger-0123',
  'kis.live.app_secret': 'kis-app-secret-not-in-ledger-4567',
  'github.archive_token': 'archive-token-not-in-ledger-89ab',
  'supabase.project_url': 'https://proj-test.supabase.co',
  'supabase.publishable_key': 'sb-publishable-test-cdef',
  'supabase.refresh_token': 'refresh-token-test-0246',
};

/// 실전 개시 결정(계획 이전 시작 = 그 판 지문을 D-03 확인 결정 행에 붙인다) — 🔴 스탬프 전에 넣는다(decision_log = 해시 표).
void _seedLiveOpening(Database db) => db.execute(
  'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
  "VALUES ('open-1', '2026-11-01T00:00:00.000Z', '2026-11-01', 'LIVE', 'MANUAL', 'P0S', '실전 개시', ?, 'cfg-open')",
  <Object?>[DecisionReasonCodes.openingBalance],
);

void main() {
  late Directory dir;
  late Directory root;
  late Directory staging;
  late Directory scratch;
  late _Clock clock;
  late _Trusted trusted;
  late Database db;
  late _Remote remote;
  late MemorySecretVault vault;
  late _Retire retire;
  late int stops;
  late bool? upload;
  late LeaseVerdict lease;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_x1p_');
    root = Directory('${dir.path}/repo')..createSync();
    staging = Directory('${dir.path}/staging');
    scratch = Directory('${dir.path}/backup_scratch');
    clock = _Clock(_t1);
    trusted = _Trusted(_t3);
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t3);
    loadLedgerGolden(db);
    _seedLiveOpening(db);
    LedgerHashStamper(db, clock: clock).stampThrough('2026-11-02');
    LedgerArchiveWriter(
      db,
      root: root.path,
      mode: RunMode.live,
      clock: clock,
      writerDeviceId: _dev,
      operatorEpoch: _epoch,
    ).archiveStamped();
    // 미체결 0(상태 = 해시 밖 칸) · 리스 세대 = 아카이브 epoch.
    db.execute("UPDATE order_intents SET status = 'FILLED'");
    db.execute(
      "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', ?, 'u0')",
      <Object?>[_epoch],
    );
    clock.at = _t3;
    remote = _Remote();
    vault = MemorySecretVault(_secrets);
    retire = _Retire();
    stops = 0;
    upload = true;
    lease = LeaseVerdict.valid;
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  int count(String sql, [List<Object?> args = const <Object?>[]]) =>
      db.select(sql, args).single['n'] as int;

  int stepRows() => count('SELECT COUNT(*) AS n FROM migration_step');

  X1PlanPorts ports({int ttl = _ttl, int seed = 7}) => X1PlanPorts(
    backupNow: () =>
        ArchiveRemoteSyncJob(
          db,
          clock: clock,
          root: root.path,
          mode: RunMode.live,
          remote: remote,
          vault: vault,
          derivedResyncDailyCap: 1,
        ).backupNow(
          deviceId: _dev,
          epoch: _epoch,
          lease: () async => lease,
          backupUpload: upload,
          dir: Directory('${dir.path}/backup'),
          staging: staging,
          scratch: scratch,
        ),
    remote: remote,
    vault: vault,
    retire: retire.call,
    stopService: () async => stops++,
    ticketTtlMinutes: ttl,
    random: Random(seed),
  );

  SqliteX1PlanStepper stepper({
    bool withPorts = true,
    PlanStep openThrough = PlanStep.ticketIssued,
  }) => SqliteX1PlanStepper(
    db,
    deviceId: _dev,
    runMode: RunMode.live,
    trusted: trusted,
    clock: clock,
    ports: withPorts ? ports() : null,
    openThrough: openThrough,
  );

  Future<String?> go(SqliteX1PlanStepper s, String run, PlanStep step) =>
      s.step(run, step, operatingMode: OperatingMode.autoTrade);

  /// 시작 → 1~3 끝.
  Future<String> toReconZero(SqliteX1PlanStepper s) async {
    final ({String? runId, String? code}) r = s.start(
      operatingMode: OperatingMode.autoTrade,
      decisionId: 'D03-p1',
    );
    expect(r.code, isNull);
    for (final PlanStep st in <PlanStep>[
      PlanStep.freeze,
      PlanStep.ordersCleared,
      PlanStep.reconZero,
    ]) {
      expect(await go(s, r.runId!, st), isNull, reason: st.wire);
    }
    return r.runId!;
  }

  /// [through] 까지 끝(시작부터).
  Future<String> toStep(SqliteX1PlanStepper s, PlanStep through) async {
    final String run = await toReconZero(s);
    for (final PlanStep st in PlanStep.values) {
      if (st.index <= PlanStep.reconZero.index) continue;
      if (st.index > through.index) break;
      expect(await go(s, run, st), isNull, reason: st.wire);
    }
    return run;
  }

  PlanProgress progress(String run) => SqliteMigrationJournal(
    db,
    deviceId: _dev,
    trusted: trusted,
    lease: SqliteLeaseGate(db, mode: RunMode.live, clock: clock),
  ).progressOf(run);

  Map<String, Object?> detailOf(String run, PlanStep step) => jsonDecode(
    db.select(
          "SELECT detail_json FROM migration_step WHERE run_id = ? AND step = ? AND state = 'DONE'",
          <Object?>[run, step.wire],
        ).single['detail_json']
        as String,
  ) as Map<String, Object?>;

  String? stateOf(String run, PlanStep step) {
    final ResultSet rs = db.select(
      'SELECT state FROM migration_step WHERE run_id = ? AND step = ? ORDER BY rowid DESC LIMIT 1',
      <Object?>[run, step.wire],
    );
    return rs.isEmpty ? null : rs.single['state'] as String;
  }

  group('④ 체크섬 백업', () {
    test(
      '🔴 지점 + 한 커밋 + 원격 확인 → 끝 · 칸 = 이름 · sha · 체인 · 날(= 원격 매니페스트 · 지금 체인)',
      () async {
        final SqliteX1PlanStepper s = stepper();
        final String run = await toReconZero(s);
        expect(await go(s, run, PlanStep.backupChecksum), isNull);
        expect(remote.commits, 1);
        final Map<String, Object?> d = detailOf(run, PlanStep.backupChecksum);
        expect(d.keys.toSet(), <String>{'name', 'sha256', 'chain', 'date'});
        final String name = d['name']! as String;
        expect(name, backupSnapshotNameOf(_t3));
        final BackupManifest m = BackupManifest.parse(
          utf8.decode(remote.files[backupRemoteManifestPath(name)]!),
        );
        expect(d['sha256'], m.sha256);
        expect(d['chain'], m.chainHash);
        expect(d['date'], '2026-11-02');
        expect(m.authoredDate, '2026-11-02');
        expect(
          d['chain'],
          db
              .select(
                'SELECT chain_hash FROM ledger_daily_hash ORDER BY authored_date DESC LIMIT 1',
              )
              .single['chain_hash'],
        );
        expect(progress(run).isDone(PlanStep.backupChecksum), isTrue);
      },
    );

    test('지점 못 만듦(아카이브가 스탬프보다 뒤) = 그 거부 코드 · 원격 0 · 들어간 채', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      LedgerHashStamper(
        db,
        clock: _Clock(DateTime.utc(2026, 11, 4, 21, 30)),
      ).stampThrough('2026-11-04');
      expect(
        await go(s, run, PlanStep.backupChecksum),
        BackupResultCodes.rollback,
      );
      expect(remote.reads, 0);
      expect(remote.commits, 0);
      expect(stateOf(run, PlanStep.backupChecksum), 'ENTERED');
    });

    test(
      '전송 실패 = X1_BACKUP_PUSH_FAILED · 들어간 채 · 다시 = 통과(새 지점) · 그만두기도 된다',
      () async {
        final SqliteX1PlanStepper s = stepper();
        final String run = await toReconZero(s);
        remote.failCommit = true;
        expect(
          await go(s, run, PlanStep.backupChecksum),
          X1PlanStepCodes.backupPushFailed,
        );
        expect(stateOf(run, PlanStep.backupChecksum), 'ENTERED');
        expect(progress(run).isDone(PlanStep.backupChecksum), isFalse);
        remote.failCommit = false;
        clock.at = _t3.add(const Duration(minutes: 1));
        expect(await go(s, run, PlanStep.backupChecksum), isNull);
        expect(
          detailOf(run, PlanStep.backupChecksum)['name'],
          backupSnapshotNameOf(clock.at),
        );
      },
    );

    test('🔴 4단계 거부 뒤 그만두기 = FAILED(DEMOTED 앞)', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      remote.failCommit = true;
      expect(
        await go(s, run, PlanStep.backupChecksum),
        X1PlanStepCodes.backupPushFailed,
      );
      expect(s.abort(run, PlanStep.backupChecksum), isNull);
      expect(progress(run).failed, PlanStep.backupChecksum);
    });

    test('원격 확인 읽기 실패 = X1_BACKUP_PUSH_FAILED(던지지 않음)', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      remote.failReadsAfterCommit = true;
      expect(
        await go(s, run, PlanStep.backupChecksum),
        X1PlanStepCodes.backupPushFailed,
      );
      expect(remote.commits, 1);
      expect(stateOf(run, PlanStep.backupChecksum), 'ENTERED');
    });

    test(
      '원격 없음 = 스냅숏 거부 코드(올리기 꺼짐) · 코드 없음(리스 아님 = 미룸) = X1_BACKUP_NOT_UPLOADED',
      () async {
        final SqliteX1PlanStepper s = stepper();
        final String run = await toReconZero(s);
        upload = false;
        expect(
          await go(s, run, PlanStep.backupChecksum),
          BackupRemoteCodes.uploadOff,
        );
        upload = true;
        lease = LeaseVerdict.unknown;
        clock.at = _t3.add(const Duration(minutes: 1));
        expect(
          await go(s, run, PlanStep.backupChecksum),
          X1PlanStepCodes.backupNotUploaded,
        );
        expect(progress(run).isDone(PlanStep.backupChecksum), isFalse);
      },
    );

    test('🆕 R475(667 ⓐ) 지점이 시크릿으로 막힘 = 그 코드 그대로 · 원격 커밋 0 · 들어간 채', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      db.execute(
        'INSERT INTO read_model_push(table_name, last_pushed_key, last_ok_at, row_version, status) '
        "VALUES ('x', ?, NULL, 0, 'OK')",
        <Object?>['ghp_${'a' * 36}'],
      );
      final int before = remote.commits;
      expect(
        await go(s, run, PlanStep.backupChecksum),
        BackupRemoteCodes.secretBlocked,
      );
      expect(remote.commits, before);
      expect(stateOf(run, PlanStep.backupChecksum), 'ENTERED');
    });

    test('🔴 원격 매니페스트 다름(같은 이름) = X1_BACKUP_NOT_CONFIRMED', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      remote.files[backupRemoteManifestPath(backupSnapshotNameOf(_t3))] =
          Uint8List.fromList(utf8.encode('{"other":true}\n'));
      expect(
        await go(s, run, PlanStep.backupChecksum),
        X1PlanStepCodes.backupNotConfirmed,
      );
    });

    test('🔴 원격 매니페스트 꼴 틀림 = X1_BACKUP_NOT_CONFIRMED(던지지 않음)', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      remote.afterCommit = (Map<String, Uint8List> f) =>
          f[backupRemoteManifestPath(backupSnapshotNameOf(_t3))] =
              Uint8List.fromList(utf8.encode('not json'));
      expect(
        await go(s, run, PlanStep.backupChecksum),
        X1PlanStepCodes.backupNotConfirmed,
      );
    });

    final String name3 = backupSnapshotNameOf(_t3);
    ArchiveCheckpoint cp(Map<String, Uint8List> f) =>
        ArchiveCheckpoint.parse(utf8.decode(f[_checkpoint]!));
    Uint8List cpBytes(
      ArchiveCheckpoint c, {
      String? date,
      String? chain,
      int? epoch,
    }) => Uint8List.fromList(
      utf8.encode(
        ArchiveCheckpoint(
          schemaVersion: c.schemaVersion,
          hashFormatVersion: c.hashFormatVersion,
          authoredDate: date ?? c.authoredDate,
          chainHash: chain ?? c.chainHash,
          operatorEpoch: epoch ?? c.operatorEpoch,
          writerDeviceId: c.writerDeviceId,
          committedAt: c.committedAt,
        ).toCanonicalJson(),
      ),
    );
    final Map<String, void Function(Map<String, Uint8List>)> tampers =
        <String, void Function(Map<String, Uint8List>)>{
          // 꼴은 맞고(바이트 · 체크포인트 그대로) 매니페스트만 다름 — 기기 칸 하나.
          '매니페스트 기기 칸만 다름': (Map<String, Uint8List> f) {
            final String path = backupRemoteManifestPath(name3);
            final BackupManifest m = BackupManifest.parse(
              utf8.decode(f[path]!),
            );
            f[path] = Uint8List.fromList(
              utf8.encode(
                BackupManifest(
                  sha256: m.sha256,
                  chainHash: m.chainHash,
                  authoredDate: m.authoredDate,
                  schemaVersion: m.schemaVersion,
                  hashFormatVersion: m.hashFormatVersion,
                  operatorEpoch: m.operatorEpoch,
                  writerDeviceId: 'dev-other',
                ).toCanonicalJson(),
              ),
            );
          },
          '바이트 한 비트 다름': (Map<String, Uint8List> f) {
            final String path = backupRemoteSnapshotPath(name3);
            final Uint8List b = Uint8List.fromList(f[path]!);
            b[b.length - 1] ^= 1;
            f[path] = b;
          },
          '바이트 없음': (Map<String, Uint8List> f) =>
              f.remove(backupRemoteSnapshotPath(name3)),
          '체크포인트 날 다름': (Map<String, Uint8List> f) =>
              f[_checkpoint] = cpBytes(cp(f), date: '2026-11-01'),
          '체크포인트 체인 다름': (Map<String, Uint8List> f) =>
              f[_checkpoint] = cpBytes(cp(f), chain: 'a' * 64),
          '체크포인트 epoch 다름': (Map<String, Uint8List> f) =>
              f[_checkpoint] = cpBytes(cp(f), epoch: _epoch + 1),
          '체크포인트 없음': (Map<String, Uint8List> f) => f.remove(_checkpoint),
          '체크포인트 꼴 틀림': (Map<String, Uint8List> f) =>
              f[_checkpoint] = Uint8List.fromList(utf8.encode('{"x":1}\n')),
        };
    for (final MapEntry<String, void Function(Map<String, Uint8List>)> e
        in tampers.entries) {
      test('🔴 커밋 뒤 원격 ${e.key} = X1_BACKUP_NOT_CONFIRMED · 들어간 채', () async {
        final SqliteX1PlanStepper s = stepper();
        final String run = await toReconZero(s);
        remote.afterCommit = e.value;
        expect(
          await go(s, run, PlanStep.backupChecksum),
          X1PlanStepCodes.backupNotConfirmed,
        );
        expect(remote.commits, 1);
        expect(stateOf(run, PlanStep.backupChecksum), 'ENTERED');
      });
    }
  });

  group('⑤~⑧', () {
    test(
      '🔴 5 DEMOTED = 리스 봉인(되돌릴 수 없는 점) · 그 뒤 그만두기 = X1_PAST_NO_RETURN',
      () async {
        final SqliteX1PlanStepper s = stepper();
        final String run = await toStep(s, PlanStep.backupChecksum);
        final SqliteLeaseGate gate = SqliteLeaseGate(
          db,
          mode: RunMode.live,
          clock: clock,
        );
        expect(gate.sealed(), isFalse);
        expect(await go(s, run, PlanStep.demoted), isNull);
        expect(gate.sealed(), isTrue);
        expect(
          s.abort(run, PlanStep.keysDeleted),
          X1JournalResultCodes.pastNoReturn,
        );
      },
    );

    test('🔴 6 키 삭제 = Supabase 셋만 남김 · 값 읽기 0 · 칸 = 지운 수만', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.demoted);
      vault.calls.clear();
      expect(await go(s, run, PlanStep.keysDeleted), isNull);
      expect((await vault.ids()).map((SecretId i) => i.value).toSet(), <String>{
        'supabase.project_url',
        'supabase.publishable_key',
        'supabase.refresh_token',
      });
      expect(vault.calls.where((String c) => c.startsWith('read:')), isEmpty);
      expect(
        vault.calls.where((String c) => c.startsWith('delete:')).toSet(),
        <String>{
          'delete:kis.live.app_key',
          'delete:kis.live.app_secret',
          'delete:github.archive_token',
        },
      );
      expect(detailOf(run, PlanStep.keysDeleted), <String, Object?>{
        'deleted': 3,
      });
      final String all =
          db
                  .select(
                    'SELECT group_concat(detail_json) AS d FROM migration_step',
                  )
                  .single['d']!
              as String;
      for (final String v in _secrets.values) {
        expect(all, isNot(contains(v)));
      }
      expect(kX1KeepSecretIds, <SecretId>{
        SupabaseSecretIds.projectUrl,
        SupabaseSecretIds.publishableKey,
        SupabaseSecretIds.refreshToken,
      });
    });

    test('🔴 7 RETIRED = 논스 해시(16진 64) · 이전 epoch · TTL 을 서버에 → 칸 = 서버 만료 · 8 = 서비스 종료 포트', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.keysDeleted);
      expect(retire.calls, isEmpty);
      // 🔴 epoch = 이전 시작 때 세대(migration_run) — 지금 리스 행이 달라도 그것을 보낸다.
      db.execute(
        "UPDATE sync_state SET operator_epoch = 9 WHERE target = 'SUPABASE'",
      );
      expect(await go(s, run, PlanStep.retired), isNull);
      final ({String deviceId, int epoch, String hash, int ttl}) c =
          retire.calls.single;
      expect(c.deviceId, _dev);
      expect(c.epoch, _epoch);
      expect(c.ttl, _ttl);
      expect(_hex64.hasMatch(c.hash), isTrue);
      expect(detailOf(run, PlanStep.retired), <String, Object?>{
        'ticket_expires_at': _exp.toIso8601String(),
      });
      expect(stops, 0);
      expect(await go(s, run, PlanStep.serviceStopped), isNull);
      expect(stops, 1);
      expect(progress(run).isDone(PlanStep.serviceStopped), isTrue);
    });

    test('7 실패 = Supabase 사전 글자 · 서버 거부 = 그 코드 그대로 · 만료 없음 = 응답 꼴 · 404 = 이주 SQL 전 · 들어간 채', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.keysDeleted);
      final List<(LeaseRpcResult, String)> cases = <(LeaseRpcResult, String)>[
        (
          const LeaseRpcResult.failed(LeaseRpcFailure.network),
          SupabaseTimeResultCodes.network,
        ),
        (
          const LeaseRpcResult.failed(LeaseRpcFailure.notSignedIn),
          SupabaseAuthResultCodes.notSignedIn,
        ),
        (
          const LeaseRpcResult.answered(
            code: LeaseRpcResultCodes.lost,
            epoch: null,
            expiresAtUtc: null,
          ),
          LeaseRpcResultCodes.lost,
        ),
        (
          const LeaseRpcResult.answered(
            code: 'LEASE_SOMETHING_NEW',
            epoch: null,
            expiresAtUtc: null,
          ),
          'LEASE_SOMETHING_NEW',
        ),
        (
          const LeaseRpcResult.answered(
            code: null,
            epoch: _epoch,
            expiresAtUtc: null,
          ),
          SupabaseTimeResultCodes.badResponse,
        ),
        // 🔴 이주 SQL 전 서버 = `device_retire` 없음(HTTP 404) — 그 밖 꼴 틀림(400)은 응답 꼴 그대로.
        (
          const LeaseRpcResult.failed(
            LeaseRpcFailure.badResponse,
            statusCode: 404,
          ),
          X1PlanStepCodes.retireNotMigrated,
        ),
        (
          const LeaseRpcResult.failed(
            LeaseRpcFailure.badResponse,
            statusCode: 400,
          ),
          SupabaseTimeResultCodes.badResponse,
        ),
        (
          const LeaseRpcResult.failed(LeaseRpcFailure.server, statusCode: 404),
          SupabaseTimeResultCodes.server,
        ),
      ];
      for (final (LeaseRpcResult answer, String code) in cases) {
        retire.next = answer;
        expect(await go(s, run, PlanStep.retired), code);
        expect(stateOf(run, PlanStep.retired), 'ENTERED');
      }
      retire.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch,
        expiresAtUtc: _exp,
      );
      expect(await go(s, run, PlanStep.retired), isNull);
      expect(retire.calls, hasLength(cases.length + 1));
    });

    test('🔴 7 이전 epoch 0 = LEASE_LOST · 서버 호출 0', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.keysDeleted);
      db.execute('UPDATE migration_run SET operator_epoch = 0');
      expect(await go(s, run, PlanStep.retired), LeaseRpcResultCodes.lost);
      expect(retire.calls, isEmpty);
    });
  });

  group('⑨ 티켓 · 재발급', () {
    test('🔴 9 = 강등 영수증 + ④ 칸 + 서버 만료 + 7 과 다른 새 논스 · 원장 = id · 만료만(논스 · 페이로드 0) · 끝 = hold 꺼짐', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.serviceStopped);
      expect(s.ticket, isNull);
      final Map<String, Object?> b = detailOf(run, PlanStep.backupChecksum);
      final DateTime exp9 = _exp.add(const Duration(minutes: 5));
      retire.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch,
        expiresAtUtc: exp9,
      );
      expect(await go(s, run, PlanStep.ticketIssued), isNull);
      final TransferTicket t = s.ticket!;
      expect(t.ticketId, 'xt-$run');
      expect(t.backupSha256, b['sha256']);
      expect(t.chainHash, b['chain']);
      expect(t.authoredDate, b['date']);
      expect(t.expiresAtUtc, exp9);
      expect(retire.calls, hasLength(2));
      expect(retire.calls.last.hash, transferTicketNonceHash(t.nonce));
      expect(retire.calls.first.hash, isNot(retire.calls.last.hash));
      expect(retire.calls.last.epoch, _epoch);
      expect(detailOf(run, PlanStep.ticketIssued), <String, Object?>{
        'ticket_id': t.ticketId,
        'expires_at': exp9.toIso8601String(),
      });
      final String dump = <String>[
        for (final String table in <String>[
          'migration_step',
          'migration_run',
          'decision_log',
        ])
          for (final Row r in db.select('SELECT * FROM $table'))
            r.values.join('|'),
      ].join('\n');
      expect(dump, isNot(contains(t.nonce)));
      expect(dump, isNot(contains(retire.calls.last.hash)));
      expect(progress(run).complete, isTrue);
      expect(migrationInProgressOf(db, _dev), isFalse);
      expect(TransferTicket.parse(t.toPayload()).nonce, t.nonce);
    });

    test('9 실패 = 그 코드 · 티켓 없음 · 들어간 채 · 다시 = 통과', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.serviceStopped);
      retire.next = const LeaseRpcResult.failed(LeaseRpcFailure.server);
      expect(
        await go(s, run, PlanStep.ticketIssued),
        SupabaseTimeResultCodes.server,
      );
      expect(s.ticket, isNull);
      expect(stateOf(run, PlanStep.ticketIssued), 'ENTERED');
      retire.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch,
        expiresAtUtc: _exp,
      );
      expect(await go(s, run, PlanStep.ticketIssued), isNull);
      expect(s.ticket, isNotNull);
    });

    test('🔴 9 의 ④ 칸이 깨졌으면 StateError', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.serviceStopped);
      db.execute(
        "UPDATE migration_step SET detail_json = '{\"name\":\"x\"}' WHERE step = ? AND state = 'DONE'",
        <Object?>[PlanStep.backupChecksum.wire],
      );
      await expectLater(go(s, run, PlanStep.ticketIssued), throwsStateError);
    });

    test(
      '🔴 재발급 = 끝난 뒤만 · 새 논스 · 새 만료 · 저널 쓰기 0 · 실패 = 티켓 그대로 · 새 진행기도 된다(앱 재시작)',
      () async {
        final SqliteX1PlanStepper s = stepper();
        final String run = await toStep(s, PlanStep.serviceStopped);
        expect(await s.reissueTicket(run), X1JournalResultCodes.stepOutOfOrder);
        expect(retire.calls, hasLength(1));
        expect(await go(s, run, PlanStep.ticketIssued), isNull);
        final TransferTicket first = s.ticket!;
        final int rows = stepRows();
        final DateTime later = _exp.add(const Duration(hours: 1));
        retire.next = LeaseRpcResult.answered(
          code: null,
          epoch: _epoch,
          expiresAtUtc: later,
        );
        expect(await s.reissueTicket(run), isNull);
        final TransferTicket second = s.ticket!;
        expect(second.nonce, isNot(first.nonce));
        expect(second.ticketId, first.ticketId);
        expect(second.backupSha256, first.backupSha256);
        expect(second.expiresAtUtc, later);
        expect(retire.calls.last.hash, transferTicketNonceHash(second.nonce));
        expect(stepRows(), rows);
        retire.next = const LeaseRpcResult.failed(LeaseRpcFailure.network);
        expect(await s.reissueTicket(run), SupabaseTimeResultCodes.network);
        expect(s.ticket, same(second));
        retire.next = LeaseRpcResult.answered(
          code: null,
          epoch: _epoch,
          expiresAtUtc: later,
        );
        final SqliteX1PlanStepper fresh = stepper();
        expect(fresh.ticket, isNull);
        expect(await fresh.reissueTicket(run), isNull);
        expect(fresh.ticket!.ticketId, first.ticketId);
        expect(stepRows(), rows);
      },
    );

    test('🆕 D9f2c(374 ⓑ) 화면 카드 = 메모리 티켓(같은 run) > 저널 칸(⑨ 만료 + ④ 날 · 체인) · 다른 run 티켓 = 저널 · 칸 깨짐 = 카드 0 · '
        '끝나기 전 = 카드 0 · 🔴 화면에 페이로드 · 논스 0 · 마지막 run = latestRunId', () async {
      X1PlanWizardVm wizard({({String runId, TransferTicket ticket})? held}) =>
          SqliteX1Screens(
            db,
            deviceId: _dev,
            runMode: RunMode.live,
            operatingMode: OperatingMode.autoTrade,
            trusted: trusted,
            clock: clock,
          ).planWizard(held: held);

      final SqliteX1PlanStepper s = stepper();
      final String run = await toStep(s, PlanStep.serviceStopped);
      expect(s.latestRunId(), run);
      expect(wizard().ticket, isNull, reason: '끝나기 전');
      // 🔴 끝나기 전 = 같은 run 메모리 티켓이 넘어와도 카드 0(9단계가 끝나야 QR 이 선다).
      final TransferTicket early = TransferTicket.parse(
        '{"id":"xt-early","sha256":"${'a' * 64}","chain":"${'b' * 64}",'
        '"date":"2026-11-02","nonce":"${'n' * 43}","exp":"2026-11-03T01:40:00.000Z"}',
      );
      expect(
        wizard(held: (runId: run, ticket: early)).ticket,
        isNull,
        reason: '끝나기 전 · 메모리 티켓',
      );
      final DateTime exp9 = DateTime.utc(2026, 11, 3, 1, 40);
      retire.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch,
        expiresAtUtc: exp9,
      );
      expect(await go(s, run, PlanStep.ticketIssued), isNull);
      final Map<String, Object?> b = detailOf(run, PlanStep.backupChecksum);
      final String chain8 = (b['chain']! as String).substring(0, 8);

      // 저널 칸만(앱을 다시 열었다 — 메모리 티켓 없음).
      final X1TicketCard j = wizard().ticket!;
      expect(j.ticketSlotId, X1SlotIds.ticketQrDisplay);
      expect(j.expiresText, '10:40까지 유효');
      expect(j.lines, <String>['백업 ${b['date']} · 확인값 $chain8']);

      // 재발급(저널 쓰기 0) → 메모리 티켓 = 새 만료 → 카드 = 메모리.
      retire.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch,
        expiresAtUtc: DateTime.utc(2026, 11, 3, 2, 55),
      );
      expect(await s.reissueTicket(run), isNull);
      final TransferTicket t = s.ticket!;
      final X1TicketCard h = wizard(held: (runId: run, ticket: t)).ticket!;
      expect(h.expiresText, '11:55까지 유효');
      expect(h.lines, j.lines);
      expect('${h.expiresText}${h.lines}', isNot(contains(t.nonce)));
      // 다른 run 의 메모리 티켓 = 쓰지 않는다(저널 칸).
      expect(
        wizard(held: (runId: 'run-other', ticket: t)).ticket!.expiresText,
        j.expiresText,
      );

      // 칸 깨짐 = 카드 0(지어내지 않는다).
      for (final String bad in <String>[
        '{"ticket_id":"x"}',
        '{"ticket_id":"x","expires_at":"아님"}',
        'not-json',
      ]) {
        db.execute(
          "UPDATE migration_step SET detail_json = ? WHERE step = ? AND state = 'DONE'",
          <Object?>[bad, PlanStep.ticketIssued.wire],
        );
        expect(wizard().ticket, isNull, reason: bad);
      }
      db.execute(
        "UPDATE migration_step SET detail_json = ? WHERE step = ? AND state = 'DONE'",
        <Object?>[
          '{"ticket_id":"x","expires_at":"${exp9.toIso8601String()}"}',
          PlanStep.ticketIssued.wire,
        ],
      );
      expect(wizard().ticket, isNotNull);
      db.execute(
        "UPDATE migration_step SET detail_json = '{\"name\":\"x\",\"chain\":\"abc\",\"date\":\"2026-11-02\"}' "
        "WHERE step = ? AND state = 'DONE'",
        <Object?>[PlanStep.backupChecksum.wire],
      );
      expect(wizard().ticket, isNull, reason: '체인 8자 미만');
    });

    test('그만둔 이전 재발급 = X1_STEP_OUT_OF_ORDER(호출 0)', () async {
      final SqliteX1PlanStepper s = stepper();
      final String run = await toReconZero(s);
      expect(s.abort(run, PlanStep.backupChecksum), isNull);
      expect(await s.reissueTicket(run), X1JournalResultCodes.stepOutOfOrder);
      expect(retire.calls, isEmpty);
    });
  });

  group('문 · 재료', () {
    test('🔴 포트 없음 = 4단계부터 StateError(들어가기 전 · 쓰기 0) · 재발급도', () async {
      final SqliteX1PlanStepper s = stepper(withPorts: false);
      final String run = await toReconZero(s);
      final int rows = stepRows();
      await expectLater(go(s, run, PlanStep.backupChecksum), throwsStateError);
      expect(stepRows(), rows);
      await expectLater(s.reissueTicket(run), throwsStateError);
    });

    test(
      '🔴 기본 문(core kX1PlanOpenThrough) = 4단계 UnsupportedError(포트 있어도 · 쓰기 0)',
      () async {
        final SqliteX1PlanStepper s = SqliteX1PlanStepper(
          db,
          deviceId: _dev,
          runMode: RunMode.live,
          trusted: trusted,
          clock: clock,
          ports: ports(),
        );
        expect(s.openThrough, kX1PlanOpenThrough);
        final String run = await toReconZero(s);
        final int rows = stepRows();
        await expectLater(
          go(s, run, PlanStep.backupChecksum),
          throwsUnsupportedError,
        );
        expect(stepRows(), rows);
        expect(remote.commits, 0);
      },
    );

    test('TTL 1 미만 = ArgumentError', () {
      expect(() => ports(ttl: 0), throwsArgumentError);
      expect(ports(ttl: 1).ticketTtlMinutes, 1);
    });

    test('새 코드 넷 = 전량 · X1_ 머리', () {
      expect(X1PlanStepCodes.values, <String>{
        'X1_BACKUP_PUSH_FAILED',
        'X1_BACKUP_NOT_UPLOADED',
        'X1_BACKUP_NOT_CONFIRMED',
        'X1_RETIRE_NOT_MIGRATED',
      });
    });

    test('🆕 381 ⓐ(R355) 넷 = 계약 X1PlanStepResultCodes 전량(이름마다 같은 글자 · 엔진 집합 = 계약 values)', () {
      expect(
        X1PlanStepCodes.backupPushFailed,
        X1PlanStepResultCodes.backupPushFailed,
      );
      expect(
        X1PlanStepCodes.backupNotUploaded,
        X1PlanStepResultCodes.backupNotUploaded,
      );
      expect(
        X1PlanStepCodes.backupNotConfirmed,
        X1PlanStepResultCodes.backupNotConfirmed,
      );
      expect(
        X1PlanStepCodes.retireNotMigrated,
        X1PlanStepResultCodes.retireNotMigrated,
      );
      expect(X1PlanStepCodes.values, X1PlanStepResultCodes.values);
    });
  });
}
