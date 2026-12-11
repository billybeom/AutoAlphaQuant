// 🆕 R341 D9f1 — X1 계획 이전 새 폰 받기(설계 13 §8 R341 · 01 §8 미결 228 ⓒ · 계약 v1.37 K324 · K325).
//
// 🔵 잡는 것: ① 옛 폰 1~9(실 SQLite · 골든 원장 · 실전 개시 행) → 티켓 → 새 폰 받기 = live 자리에 그 지점 · 복구 RESTORED · 결정 =
//    옛 이전의 D-03 확인 · epoch = 클레임 값 · 리스 세대(sync_state SUPABASE) = 새 epoch · 클레임 = 등록 뒤 티켓 논스 그대로 한 번 ·
//    🔴 원장에 논스 · 페이로드 0 · 다시 = X1_LIVE_EXISTS
//    ② 🔴 클레임 앞에서 멈춤(클레임 0 · live 0): live 있음 · 티켓 꼴 · 신뢰 시각 모름 · 원격 없음 · «같음만»(체인 · 날 · 옛 이전 id) ·
//    전송 실패 · 바이트 바뀜 · 체크포인트 꼴 · 없음 · 안내 모드 · 등록 실패
//    ③ 클레임 거부 = 그 코드 · 실패 = Supabase 사전 글자 · epoch 안 오름 = X1_EPOCH_NOT_ADVANCED · 모두 live 0 · 클레임 실패 뒤 다시 = 통과
//    ④ 겹쳐 누름 = 한 번 · 놓은 뒤 시작 거부 = 이번에 놓은 파일을 지운다
//    ⑤ 복구 저널 리스 세대 — 봉인 = OK 로 풂 · 파생 상태(FORK) 그대로 · null = 바꿈 0.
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

/// 신뢰 시각 — [nullFrom] 번째 부름부터 모름(null = 늘 앎).
class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  int calls = 0;
  int? nullFrom;
  @override
  DateTime? trustedNowUtc() {
    calls++;
    final int? n = nullFrom;
    return n != null && calls >= n ? null : at;
  }
}

/// 가짜 비공개 아카이브 저장소(옛 폰이 올리고 새 폰이 읽는 같은 곳).
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  int reads = 0;
  bool failReads = false;
  final Set<String> hidden = <String>{};

  @override
  Future<Uint8List?> read(String path) async {
    if (failReads) throw const SocketException('망 끊김(주입 · 읽기)');
    reads++;
    return hidden.contains(path) ? null : files[path];
  }

  @override
  Future<List<String>> list(String dir) async {
    if (failReads) throw const SocketException('망 끊김(주입 · 목록)');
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

/// 가짜 `device_retire`(옛 폰 · 늘 통과).
Future<LeaseRpcResult> _retire({
  required String deviceId,
  required int epoch,
  required String ticketNonceHash,
  required int ticketTtlMinutes,
}) async =>
    LeaseRpcResult.answered(code: null, epoch: _epoch, expiresAtUtc: _exp);

/// 가짜 새 폰 등록 · 클레임(부른 값 기록 · 다음 답 고정).
class _Lease {
  final List<String> registered = <String>[];
  final List<({String deviceId, String nonce})> claims =
      <({String deviceId, String nonce})>[];
  LeaseRpcFailure? registerFailure;
  LeaseRpcResult next = LeaseRpcResult.answered(
    code: null,
    epoch: _epoch + 1,
    expiresAtUtc: _leaseExp,
  );

  Future<LeaseRpcFailure?> register({required String deviceId}) async {
    registered.add(deviceId);
    return registerFailure;
  }

  Future<LeaseRpcResult> claim({
    required String deviceId,
    required String ticketNonce,
  }) async {
    claims.add((deviceId: deviceId, nonce: ticketNonce));
    return next;
  }
}

// 한국 11-03 06:30 — 11-02 까지 끝났다(스탬프 · 아카이브) · 한국 11-03 10:00 — 옛 폰 이전 · 10:20 새 폰 받기.
final DateTime _t1 = DateTime.utc(2026, 11, 2, 21, 30);
final DateTime _t3 = DateTime.utc(2026, 11, 3, 1);
final DateTime _t4 = DateTime.utc(2026, 11, 3, 1, 20);
final DateTime _exp = DateTime.utc(2026, 11, 3, 1, 30);
final DateTime _leaseExp = DateTime.utc(2026, 11, 3, 1, 50);
const String _old = 'dev-old';
const String _new = 'dev-new';
const int _epoch = 1;

const Map<String, String> _secrets = <String, String>{
  'kis.live.app_key': 'kis-app-key-not-in-ledger-0123',
  'github.archive_token': 'archive-token-not-in-ledger-89ab',
  'supabase.project_url': 'https://proj-test.supabase.co',
  'supabase.publishable_key': 'sb-publishable-test-cdef',
  'supabase.refresh_token': 'refresh-token-test-0246',
};

/// 실전 개시 결정(계획 이전 시작 = 그 판 지문) — 🔴 스탬프 전에 넣는다.
void _seedLiveOpening(Database db) => db.execute(
  'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
  "VALUES ('open-1', '2026-11-01T00:00:00.000Z', '2026-11-01', 'LIVE', 'MANUAL', 'P0S', '실전 개시', ?, 'cfg-open')",
  <Object?>[DecisionReasonCodes.openingBalance],
);

String _hex(String c) => List<String>.filled(64, c).join();

void main() {
  late Directory dir;
  late Directory root;
  late Directory newDir;
  late _Clock clock;
  late _Trusted trusted;
  late Database db;
  late _Remote remote;
  late _Lease lease;
  // 🆕 D9f2b2a — 클레임 앞 표식을 쓴 때마다 그때의 클레임 수.
  final List<int> marks = <int>[];
  late String oldRun;
  late TransferTicket ticket;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('aaq_x1r_');
    root = Directory('${dir.path}/repo')..createSync();
    newDir = Directory('${dir.path}/new')..createSync();
    Directory('${dir.path}/rscratch').createSync();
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
      writerDeviceId: _old,
      operatorEpoch: _epoch,
    ).archiveStamped();
    db.execute("UPDATE order_intents SET status = 'FILLED'");
    db.execute(
      "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', ?, 'u0')",
      <Object?>[_epoch],
    );
    clock.at = _t3;
    remote = _Remote();
    lease = _Lease();
    // 옛 폰 1~9(문 = 시험으로 넓힘).
    final SqliteX1PlanStepper s = SqliteX1PlanStepper(
      db,
      deviceId: _old,
      runMode: RunMode.live,
      trusted: trusted,
      clock: clock,
      ports: X1PlanPorts(
        backupNow: () =>
            ArchiveRemoteSyncJob(
              db,
              clock: clock,
              root: root.path,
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
            ),
        remote: remote,
        vault: MemorySecretVault(_secrets),
        retire: _retire,
        stopService: () async {},
        ticketTtlMinutes: 30,
        random: Random(7),
      ),
      openThrough: PlanStep.ticketIssued,
    );
    final ({String? runId, String? code}) st = s.start(
      operatingMode: OperatingMode.autoTrade,
      decisionId: 'D03-p1',
    );
    expect(st.code, isNull);
    oldRun = st.runId!;
    for (final PlanStep p in PlanStep.values) {
      expect(
        await s.step(oldRun, p, operatingMode: OperatingMode.autoTrade),
        isNull,
        reason: p.wire,
      );
    }
    ticket = s.ticket!;
    marks.clear();
    // 새 폰 시각.
    clock.at = _t4;
    trusted.at = _t4;
    trusted.calls = 0;
    remote.reads = 0;
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  SqliteX1PlanReceiver receiver({
    List<String> Function(Database db)? integrity,
    void Function()? beforeClaim,
  }) => SqliteX1PlanReceiver(
    deviceId: _new,
    ledgerDir: newDir.path,
    inbox: Directory('${dir.path}/inbox'),
    scratch: Directory('${dir.path}/rscratch'),
    trusted: trusted,
    clock: clock,
    ports: X1PlanReceivePorts(
      remote: remote,
      registerDevice: lease.register,
      claim: lease.claim,
    ),
    sqliteIntegrity: integrity,
    // 🆕 D9f2b2a — 표식을 쓴 때의 클레임 수(클레임 바로 앞이면 그 앞 수).
    beforeClaim: beforeClaim ?? () => marks.add(lease.claims.length),
  );

  Future<X1PlanReceiveResult> receive([
    String? payload,
    OperatingMode mode = OperatingMode.autoTrade,
  ]) => receiver().receive(payload ?? ticket.toPayload(), operatingMode: mode);

  String livePath() => '${newDir.path}/${LedgerFile.live.fileName}';

  bool liveAny() => <String>[
    '',
    '-wal',
    '-shm',
    '-journal',
  ].any((String s) => File('${livePath()}$s').existsSync());

  String payloadWith(Map<String, String> change) {
    final Map<String, Object?> j =
        jsonDecode(ticket.toPayload()) as Map<String, Object?>;
    j.addAll(change);
    return jsonEncode(j);
  }

  /// 클레임 앞에서 멈췄다(클레임 0 · live 0 · 🆕 D9f2b2a 표식 0).
  void stoppedBeforeClaim() {
    expect(lease.claims, isEmpty);
    expect(liveAny(), isFalse);
    expect(marks, isEmpty);
  }

  group('① 받기', () {
    test('🔴 옛 폰 1~9 → 티켓 → 새 폰 = 그 지점 · RESTORED · 결정 = 옛 D-03 · epoch = 클레임 · 리스 세대 · 논스 원장 0 · 다시 = LIVE_EXISTS', () async {
      final X1PlanReceiveResult r = await receive();
      expect(r.code, isNull);
      expect(r.runId, isNotNull);
      expect(lease.registered, <String>[_new]);
      expect(lease.claims, hasLength(1));
      expect(lease.claims.single.deviceId, _new);
      expect(lease.claims.single.nonce, ticket.nonce);
      expect(File(livePath()).existsSync(), isTrue);
      expect(
        Directory('${dir.path}/rscratch')
            .listSync()
            .where((FileSystemEntity e) => e.path.contains('.verify')),
        isEmpty,
      );
      final Database live = openLocalLedger(newDir.path, RunMode.live);
      try {
        final RecoveryRun run = latestRecoveryOf(live, _new)!;
        expect(run.runId, r.runId);
        expect(run.runId, isNot(oldRun));
        expect(run.kind, MigrationKind.plan);
        expect(run.operatorEpoch, _epoch + 1);
        expect(run.decisionId, 'D03-p1');
        expect(run.manifest.sha256, ticket.backupSha256);
        expect(run.manifest.chainHash, ticket.chainHash);
        expect(run.manifest.authoredDate, ticket.authoredDate);
        expect(run.manifest.operatorEpoch, _epoch);
        expect(run.restoredAtUtc, _t4);
        expect(run.gapRebuilt, isFalse);
        final Row ss = live
            .select(
              "SELECT status, operator_epoch, last_ok_at FROM sync_state WHERE target = 'SUPABASE'",
            )
            .single;
        expect(ss['status'], 'OK');
        expect(ss['operator_epoch'], _epoch + 1);
        expect(ss['last_ok_at'], _t4.toIso8601String());
        expect(
          SqliteLeaseGate(live, mode: RunMode.live, clock: clock).epoch(),
          _epoch + 1,
        );
        // 옛 이전은 지점 그대로(옛 폰 기록) · 이 기기 옛 폰 이전 0.
        expect(
          live
              .select(
                'SELECT role, device_id FROM migration_run WHERE run_id = ?',
                <Object?>[oldRun],
              )
              .single
              .values,
          <Object?>['OLD_DEVICE', _old],
        );
        expect(migrationInProgressOf(live, _new), isTrue);
      } finally {
        live.close();
      }
      final String bytes = latin1.decode(File(livePath()).readAsBytesSync());
      expect(bytes, isNot(contains(ticket.nonce)));
      expect(bytes, isNot(contains(transferTicketNonceHash(ticket.nonce))));
      // 다시 = live 있음(원격 · 클레임 0).
      final int reads = remote.reads;
      expect((await receive()).code, X1RestoreResultCodes.liveExists);
      expect(remote.reads, reads);
      expect(lease.claims, hasLength(1));
    });

    test('겹쳐 누름 = 한 번(같은 결과 · 클레임 1)', () async {
      final SqliteX1PlanReceiver r = receiver();
      final Future<X1PlanReceiveResult> a = r.receive(
        ticket.toPayload(),
        operatingMode: OperatingMode.autoTrade,
      );
      final Future<X1PlanReceiveResult> b = r.receive(
        ticket.toPayload(),
        operatingMode: OperatingMode.autoTrade,
      );
      expect(identical(a, b), isTrue);
      expect((await a).code, isNull);
      expect(lease.claims, hasLength(1));
      // 끝난 뒤 = 새로 돈다(같은 객체).
      expect(
        (await r.receive(
          ticket.toPayload(),
          operatingMode: OperatingMode.autoTrade,
        )).code,
        X1RestoreResultCodes.liveExists,
      );
    });

    test('🔴 클레임 뒤 놓기 검증 거부 = 그 코드 · live 0 · 다시 = 통과', () async {
      int n = 0;
      final SqliteX1PlanReceiver r = receiver(
        integrity: (Database db) =>
            ++n >= 2 ? <String>['bad page'] : <String>['ok'],
      );
      expect(
        (await r.receive(
          ticket.toPayload(),
          operatingMode: OperatingMode.autoTrade,
        )).code,
        RestoreReason.sqliteIntegrity.wire,
      );
      expect(n, 2);
      expect(lease.claims, hasLength(1));
      expect(liveAny(), isFalse);
      expect((await receive()).code, isNull);
    });

    test('원격에 꼴 틀린 · 읽으면 없는 · 다른 지점이 더 새것이어도 = 티켓 sha 지점을 찾는다', () async {
      remote.files['backup/bk_20261104T0000Z.manifest.json'] =
          Uint8List.fromList(utf8.encode('{"not":"manifest"}'));
      remote.files['backup/bk_20261104T0000Z.sqlite'] = Uint8List(4);
      remote.files['backup/bk_20261105T0000Z.sqlite'] = Uint8List(4);
      // 목록엔 있는데 읽으면 없음(그 사이 바뀜) = 건너뜀.
      remote.files['backup/bk_20261106T0000Z.sqlite'] = Uint8List(4);
      remote.files['backup/bk_20261106T0000Z.manifest.json'] = Uint8List(4);
      remote.hidden.add('backup/bk_20261106T0000Z.manifest.json');
      expect((await receive()).code, isNull);
    });

    test(
      '🔴 놓은 뒤 시작 거부(신뢰 시각 잃음) = 그 코드 · 이번에 놓은 live 를 지운다 · 다시 = 통과',
      () async {
        // 부름 차례: ③ · ⑧ · 복구 저널 시작 — 셋째부터 모름.
        trusted.nullFrom = 3;
        expect((await receive()).code, MigrationStartCodes.trustedTimeUnknown);
        expect(lease.claims, hasLength(1));
        expect(liveAny(), isFalse);
        trusted.nullFrom = null;
        final X1PlanReceiveResult again = await receive();
        expect(again.code, isNull);
        expect(lease.claims, hasLength(2));
        expect(File(livePath()).existsSync(), isTrue);
      },
    );
  });

  group('② 클레임 앞에서 멈춤', () {
    test('🔴 live 본 파일 · 곁 파일 하나라도 = X1_LIVE_EXISTS(원격 0)', () async {
      for (final String s in <String>['', '-wal', '-shm', '-journal']) {
        final File f = File('${livePath()}$s')..writeAsStringSync('x');
        expect((await receive()).code, X1RestoreResultCodes.liveExists);
        f.deleteSync();
      }
      expect(remote.reads, 0);
      stoppedBeforeClaim();
    });

    test('티켓 꼴 = X1_TICKET_UNREADABLE(원격 0)', () async {
      for (final String p in <String>[
        'not json',
        '[]',
        '{}',
        payloadWith(<String, String>{'extra': 'x'}),
        payloadWith(<String, String>{'nonce': 'short'}),
        payloadWith(<String, String>{'id': 'mig-1'}),
        payloadWith(<String, String>{'exp': 'yesterday'}),
      ]) {
        expect(
          (await receive(p)).code,
          X1PlanReceiveCodes.ticketUnreadable,
          reason: p,
        );
      }
      expect(remote.reads, 0);
      stoppedBeforeClaim();
    });

    test('신뢰 시각 모름 = 그 코드(원격 0)', () async {
      trusted.at = null;
      expect((await receive()).code, MigrationStartCodes.trustedTimeUnknown);
      expect(remote.reads, 0);
      stoppedBeforeClaim();
    });

    test(
      '🔵 지난 티켓도 받기를 막지 않는다(만료 = 서버 정본 · 서버가 LEASE_TICKET_EXPIRED)',
      () async {
        trusted.at = _exp.add(const Duration(hours: 1));
        clock.at = trusted.at!;
        lease.next = const LeaseRpcResult.answered(
          code: LeaseHandoverResultCodes.ticketExpired,
          epoch: null,
          expiresAtUtc: null,
        );
        expect((await receive()).code, LeaseHandoverResultCodes.ticketExpired);
        expect(lease.claims, hasLength(1));
        expect(liveAny(), isFalse);
      },
    );

    test('🔴 sha 가 원격에 없음 = BACKUP_REMOTE_MISSING', () async {
      expect(
        (await receive(payloadWith(<String, String>{'sha256': _hex('a')})))
            .code,
        BackupRemoteCodes.remoteMissing,
      );
      stoppedBeforeClaim();
    });

    test(
      '🔴 «같음만» — 같은 sha · 다른 체인 · 다른 날 · 다른 이전 id = X1_TICKET_BACKUP_MISMATCH',
      () async {
        for (final Map<String, String> c in <Map<String, String>>[
          <String, String>{'chain': _hex('b')},
          <String, String>{'date': '2026-11-01'},
          <String, String>{'id': 'xt-mig-20261103-9'},
        ]) {
          expect(
            (await receive(payloadWith(c))).code,
            X1PlanReceiveCodes.ticketBackupMismatch,
            reason: c.toString(),
          );
        }
        stoppedBeforeClaim();
      },
    );

    test('원격 읽기 전송 실패 = X1_BACKUP_FETCH_FAILED', () async {
      remote.failReads = true;
      expect((await receive()).code, X1PlanReceiveCodes.backupFetchFailed);
      stoppedBeforeClaim();
    });

    test('🔴 원격 바이트 바뀜 = RESTORE_SHA_MISMATCH', () async {
      final String snap = remote.files.keys.singleWhere(
        (String p) => p.startsWith('backup/') && p.endsWith('.sqlite'),
      );
      final Uint8List b = Uint8List.fromList(remote.files[snap]!);
      b[b.length - 1] ^= 0xff;
      remote.files[snap] = b;
      expect((await receive()).code, X1RestoreResultCodes.shaMismatch);
      stoppedBeforeClaim();
    });

    test('🔴 원격 체크포인트 꼴 틀림 · 없음 = 되감음(같음만)', () async {
      const String cp = 'archive/checkpoint.json';
      final Uint8List keep = remote.files[cp]!;
      remote.files[cp] = Uint8List.fromList(utf8.encode('{"bad":1}'));
      expect((await receive()).code, RestoreReason.rollback.wire);
      remote.files.remove(cp);
      expect((await receive()).code, RestoreReason.rollback.wire);
      remote.files[cp] = keep;
      stoppedBeforeClaim();
    });

    test('안내 모드 = X1_ADVISORY_PENDING', () async {
      expect(
        (await receive(null, OperatingMode.advisory)).code,
        MigrationStartCodes.advisoryPending,
      );
      stoppedBeforeClaim();
      expect(lease.registered, isEmpty);
    });

    test('등록 실패 = Supabase 사전 글자(클레임 0)', () async {
      lease.registerFailure = LeaseRpcFailure.notSignedIn;
      expect((await receive()).code, SupabaseAuthResultCodes.notSignedIn);
      lease.registerFailure = LeaseRpcFailure.network;
      expect((await receive()).code, SupabaseTimeResultCodes.network);
      stoppedBeforeClaim();
    });
  });

  group('③ 클레임', () {
    test('서버 거부 = 그 코드 그대로 · live 0', () async {
      for (final String code in <String>[
        LeaseHandoverResultCodes.ticketInvalid,
        LeaseHandoverResultCodes.ticketRequired,
        LeaseRpcResultCodes.heldByOther,
        LeaseRpcResultCodes.deviceNotEligible,
      ]) {
        lease.next = LeaseRpcResult.answered(
          code: code,
          epoch: null,
          expiresAtUtc: null,
        );
        expect((await receive()).code, code);
        expect(liveAny(), isFalse);
      }
    });

    test('실패 = Supabase 사전 글자 · 꼴(epoch 없음) = 응답 꼴 · live 0', () async {
      lease.next = const LeaseRpcResult.failed(LeaseRpcFailure.network);
      expect((await receive()).code, SupabaseTimeResultCodes.network);
      lease.next = const LeaseRpcResult.failed(
        LeaseRpcFailure.badResponse,
        statusCode: 404,
      );
      expect((await receive()).code, SupabaseTimeResultCodes.badResponse);
      lease.next = const LeaseRpcResult.answered(
        code: null,
        epoch: null,
        expiresAtUtc: null,
      );
      expect((await receive()).code, SupabaseTimeResultCodes.badResponse);
      expect(liveAny(), isFalse);
    });

    test('🔴 epoch 이 매니페스트보다 크지 않음 = X1_EPOCH_NOT_ADVANCED · 놓기 0(검증 = 클레임 앞 한 번뿐)', () async {
      lease.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch,
        expiresAtUtc: _leaseExp,
      );
      int n = 0;
      final SqliteX1PlanReceiver r = receiver(
        integrity: (Database db) {
          n++;
          return <String>['ok'];
        },
      );
      expect(
        (await r.receive(
          ticket.toPayload(),
          operatingMode: OperatingMode.autoTrade,
        )).code,
        X1RecoveryResultCodes.epochNotAdvanced,
      );
      // 놓기(`restoreLiveLedger` = 검증 다시)까지 갔다가 저널이 거부하고 지운 것이 아니다 — 클레임 바로 뒤에서 멈춘다.
      expect(n, 1);
      expect(liveAny(), isFalse);
    });

    test('클레임 실패 뒤 다시 = 통과(같은 QR)', () async {
      lease.next = const LeaseRpcResult.failed(LeaseRpcFailure.server);
      expect((await receive()).code, SupabaseTimeResultCodes.server);
      lease.next = LeaseRpcResult.answered(
        code: null,
        epoch: _epoch + 1,
        expiresAtUtc: _leaseExp,
      );
      expect((await receive()).code, isNull);
      expect(lease.claims, hasLength(2));
      expect(
        lease.claims
            .map((({String deviceId, String nonce}) c) => c.nonce)
            .toSet(),
        <String>{ticket.nonce},
      );
    });

    // 🆕 D9f2b2a(R348 · 01 §8 미결 374 ⓔ · 389) — 클레임 바로 앞 표식.
    test('🔴 표식 = 클레임마다 바로 앞 한 번(등록 뒤) · 클레임 뒤 실패에도 남는다(받기 몫 = 쓰기만)', () async {
      expect((await receive()).code, isNull);
      expect(marks, <int>[0]);
      expect(lease.registered, <String>[_new]);
      // 클레임 뒤 실패(서버 거부 · 전송 실패 · 세대 그대로) = 표식은 이미 썼다.
      marks.clear();
      lease.claims.clear();
      File(livePath()).deleteSync();
      for (final LeaseRpcResult next in <LeaseRpcResult>[
        LeaseRpcResult.answered(
          code: LeaseHandoverResultCodes.ticketInvalid,
          epoch: null,
          expiresAtUtc: null,
        ),
        const LeaseRpcResult.failed(LeaseRpcFailure.network),
        LeaseRpcResult.answered(
          code: null,
          epoch: _epoch,
          expiresAtUtc: _leaseExp,
        ),
      ]) {
        for (final String s in <String>['', '-wal', '-shm', '-journal']) {
          final File f = File('${livePath()}$s');
          if (f.existsSync()) f.deleteSync();
        }
        lease.next = next;
        expect((await receive()).code, isNotNull);
      }
      expect(marks, <int>[0, 1, 2]);
      expect(lease.claims, hasLength(3));
    });

    test('🔴 표식을 쓰지 못함(던짐) = 클레임 0 · live 0 · 그대로 던진다 · 다시 = 통과', () async {
      final StateError boom = StateError('표식 자리 없음');
      await expectLater(
        receiver(
          beforeClaim: () => throw boom,
        ).receive(ticket.toPayload(), operatingMode: OperatingMode.autoTrade),
        throwsA(same(boom)),
      );
      expect(lease.registered, <String>[_new]);
      expect(lease.claims, isEmpty);
      expect(liveAny(), isFalse);
      expect((await receive()).code, isNull);
      expect(lease.claims, hasLength(1));
    });

    test('새 코드 셋 = 전량 · X1_ 머리', () {
      expect(X1PlanReceiveCodes.values, hasLength(3));
      for (final String c in X1PlanReceiveCodes.values) {
        expect(c, startsWith('X1_'));
      }
      expect(receiver().toString(), isNot(contains(ticket.nonce)));
    });
  });

  group('⑤ 복구 저널 리스 세대', () {
    late Directory d;
    late Database live;
    final BackupManifest m = BackupManifest(
      sha256: _hex('c'),
      chainHash: _hex('d'),
      authoredDate: '2026-11-02',
      schemaVersion: 1,
      hashFormatVersion: 1,
      operatorEpoch: 3,
      writerDeviceId: _old,
    );
    setUp(() {
      d = Directory('${dir.path}/journal')..createSync();
      live = openLocalLedger(d.path, RunMode.live, clock: () => _t4);
    });
    tearDown(() => live.close());

    ({String? runId, String? rejectCode}) start({DateTime? claimedAt}) =>
        SqliteRecoveryJournal(live, deviceId: _new, trusted: trusted).start(
          kind: MigrationKind.plan,
          operatingMode: OperatingMode.autoTrade,
          decisionId: 'D03-x',
          operatorEpoch: 4,
          manifest: m,
          leaseClaimedAtUtc: claimedAt,
        );

    Row row() => live
        .select(
          "SELECT status, operator_epoch, last_ok_at, updated_at FROM sync_state WHERE target = 'SUPABASE'",
        )
        .single;

    test('🔴 봉인 행 = OK 로 풂 · 새 epoch · 마지막 성공 = 클레임 시각(시작 시각 아님)', () {
      live.execute(
        "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', 'x', 'SEALED', 3, 'u0')",
      );
      final DateTime claimed = _t4.subtract(const Duration(seconds: 7));
      expect(start(claimedAt: claimed).rejectCode, isNull);
      expect(row().values, <Object?>[
        'OK',
        4,
        claimed.toIso8601String(),
        _t4.toIso8601String(),
      ]);
    });

    test('파생 상태(FORK) = 그대로 · epoch · 마지막 성공만 바뀐다', () {
      live.execute(
        "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', 'x', 'FORK', 3, 'u0')",
      );
      expect(start(claimedAt: _t4).rejectCode, isNull);
      expect(row().values, <Object?>[
        'FORK',
        4,
        _t4.toIso8601String(),
        _t4.toIso8601String(),
      ]);
    });

    test('행 없음 = 새 행 OK', () {
      expect(start(claimedAt: _t4).rejectCode, isNull);
      expect(row().values, <Object?>[
        'OK',
        4,
        _t4.toIso8601String(),
        _t4.toIso8601String(),
      ]);
    });

    test('null = 리스 행 바꿈 0 · 거부 = 바꿈 0', () {
      live.execute(
        "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', 'x', 'SEALED', 3, 'u0')",
      );
      expect(start().rejectCode, isNull);
      expect(row().values, <Object?>['SEALED', 3, 'x', 'u0']);
      // 이미 있음 = 거부 · 행 그대로.
      expect(start(claimedAt: _t4).rejectCode, X1JournalResultCodes.runExists);
      expect(row().values, <Object?>['SEALED', 3, 'x', 'u0']);
    });
  });

  group('⑥ 지점 안 옛 이전', () {
    late Database l;
    setUp(() {
      l = openLocalLedger(
        (Directory('${dir.path}/prior')..createSync()).path,
        RunMode.live,
        clock: () => _t4,
      );
      void run(String id, String kind, String role, String dev, String? d) =>
          l.execute(
            'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
            "VALUES (?, ?, ?, ?, 1, ?, '2026-11-03T01:00:00.000Z')",
            <Object?>[id, kind, role, dev, d],
          );
      void decision(String id, String code) => l.execute(
        'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
        "VALUES (?, '2026-11-03T01:00:00.000Z', '2026-11-03', 'LIVE', 'SAFETY', 'P0S', 'x', ?, 'cfg')",
        <Object?>[id, code],
      );
      decision('D03-a', DecisionReasonCodes.x1D03Confirmed);
      decision('D03-e', DecisionReasonCodes.openingBalance);
      // 빈칸 결정 id 도 D-03 확인 행이 있게 둔다 — 빈칸 판정이 그 행 찾기에 기대지 않는지 본다.
      decision('  ', DecisionReasonCodes.x1D03Confirmed);
      run('mig-a', 'PLAN', 'OLD_DEVICE', _old, 'D03-a');
      run('mig-b', 'PLAN', 'NEW_DEVICE', 'dev-x', 'D03-a');
      run('mig-c', 'EMERGENCY', 'OLD_DEVICE', _old, 'D03-a');
      run('mig-d', 'PLAN', 'OLD_DEVICE', _old, null);
      run('mig-e', 'PLAN', 'OLD_DEVICE', _old, 'D03-e');
      run('mig-f', 'PLAN', 'OLD_DEVICE', _old, '  ');
    });
    tearDown(() => l.close());

    ({String? decisionId, String? code}) of(Database? db, String id) =>
        x1PlanPriorDecisionOf(db, oldRunId: id, deviceId: _new);

    test('🔴 옛 폰 · 계획 · D-03 확인 행 = 그 결정 id', () {
      expect(of(l, 'mig-a'), (decisionId: 'D03-a', code: null));
    });

    test('🔴 없음 · 새 폰 판 · 비상 · 결정 없음 · 빈칸 · 다른 결정 · 사본 없음 · 표 없음 = 같지 않음', () {
      const ({String? decisionId, String? code}) no = (
        decisionId: null,
        code: X1PlanReceiveCodes.ticketBackupMismatch,
      );
      for (final String id in <String>[
        'mig-z',
        'mig-b',
        'mig-c',
        'mig-d',
        'mig-e',
        'mig-f',
      ]) {
        expect(of(l, id), no, reason: id);
      }
      expect(of(null, 'mig-a'), no);
      final Database empty = sqlite3.openInMemory();
      expect(of(empty, 'mig-a'), no);
      empty.close();
    });

    test('🔴 지점에 이 기기 복구가 이미 있음 = X1_RUN_EXISTS(다른 기기 새 폰 판은 상관없음)', () {
      l.execute(
        'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
        "VALUES ('mig-n', 'PLAN', 'NEW_DEVICE', ?, 2, 'D03-a', '2026-11-03T02:00:00.000Z')",
        <Object?>[_new],
      );
      expect(of(l, 'mig-a'), (
        decisionId: null,
        code: X1JournalResultCodes.runExists,
      ));
    });

    test('사본 못 읽음(지점 파일 없음) = use(null) — 던지지 않는다', () {
      final LedgerSnapshot s = LedgerSnapshot(
        file: File('${dir.path}/gone.sqlite'),
        manifestFile: File('${dir.path}/gone.manifest.json'),
        manifest: BackupManifest(
          sha256: _hex('e'),
          chainHash: _hex('f'),
          authoredDate: '2026-11-02',
          schemaVersion: 1,
          hashFormatVersion: 1,
          operatorEpoch: 1,
          writerDeviceId: _old,
        ),
      );
      expect(
        readSnapshotCopy(
          s,
          Directory('${dir.path}/gscratch'),
          (Database? db) => db == null ? 'null' : 'db',
        ),
        'null',
      );
      expect(
        readSnapshotCopy(
          s,
          Directory('${dir.path}/gscratch'),
          (Database? db) => of(db, 'mig-a'),
        ),
        (decisionId: null, code: X1PlanReceiveCodes.ticketBackupMismatch),
      );
    });
  });
}
