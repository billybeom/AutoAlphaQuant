// 🆕 R341 D9f1 — X1 계획 이전 새 폰 받기(설계 13 §8 R341 · 01 §8 미결 228 ⓒ · 계약 v1.37 K324 · K325).
//
// 🔵 잡는 것: ① 옛 폰 1~9(실 SQLite · 골든 원장 · 실전 개시 행) → 티켓 → 새 폰 받기 = live 자리에 그 지점 · 복구 RESTORED · 결정 =
//    옛 이전의 D-03 확인 · epoch = 클레임 값 · 리스 세대(sync_state SUPABASE) = 새 epoch · 클레임 = 등록 뒤 티켓 논스 그대로 한 번 ·
//    🔴 원장에 논스 · 페이로드 0 · 다시 = X1_LIVE_EXISTS
//    ② 🔴 클레임 앞에서 멈춤(클레임 0 · live 0): live 있음 · 티켓 꼴 · 신뢰 시각 모름 · 원격 없음 · «같음만»(체인 · 날 · 옛 이전 id) ·
//    전송 실패 · 바이트 바뀜 · 체크포인트 꼴 · 없음 · 안내 모드 · 등록 실패
//    ③ 클레임 거부 = 그 코드 · 실패 = Supabase 사전 글자 · epoch 안 오름 = X1_EPOCH_NOT_ADVANCED · 모두 live 0 · 클레임 실패 뒤 다시 = 통과
//    ④ 겹쳐 누름 = 한 번 · 🆕 R352 놓기 앞 저널 시작 거부 = 놓지 않는다(live · `.partial` 0)
//    ⑤ 복구 저널 리스 세대 — 봉인 = OK 로 풂 · 파생 상태(FORK) 그대로 · null = 바꿈 0.
//    ⑦ 🆕 R352(01 §8 미결 395 ⓐ) ⑩ 꺼짐 지점 넷(`.partial` 씀 · 저널 커밋(-wal) · 닫음 · 놓음) — 지점마다 그때의 원장 폴더를 베껴
//       «거기서 꺼진 폰»을 만든다: 놓기 앞 셋 = live 0 → 같은 QR 다시 = 통과(복구 하나 · 찌꺼기 0 · 남은 -wal 이 실리지 않는다) ·
//       놓은 뒤 = live 안에 계획 복구(R-01 이어 하기 길) · 다시 받기 = X1_LIVE_EXISTS(클레임 0) → 놓았는데 저널 0 인 막다른 길 0
//    ⑧ 🆕 R352(01 §8 미결 375 ⓑ) 옛 폰 1단계가 연 유지보수 창 — 지점에 OPENED 로 실려 와도 받은 원장에서는 닫혀 있다(시각 = 복구 시작 ·
//       새 창 열림 · 부팅 판정 할 일 0) · 복구 시작 = 옛 폰 이전(OLD_DEVICE)의 열린 창만 닫는다(새 폰 판 · 이전 없는 창 · 이미 닫힌 창
//       그대로) · 계획 · 비상 둘 다 · 거부 = 닫기 0.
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
    void Function(X1ReceivePlacePoint point)? placeProbe,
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
    placeProbe: placeProbe,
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

    test('🔴 놓기 앞 저널 시작 거부(신뢰 시각 잃음) = 그 코드 · 🆕 R352 놓지 않는다(live · .partial 0) · 다시 = 통과', () async {
      // 부름 차례: ③ · ⑧ · 복구 저널 시작 — 셋째부터 모름.
      trusted.nullFrom = 3;
      expect((await receive()).code, MigrationStartCodes.trustedTimeUnknown);
      expect(lease.claims, hasLength(1));
      expect(liveAny(), isFalse);
      expect(newDir.listSync(), isEmpty);
      trusted.nullFrom = null;
      final X1PlanReceiveResult again = await receive();
      expect(again.code, isNull);
      expect(lease.claims, hasLength(2));
      expect(File(livePath()).existsSync(), isTrue);
    });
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

    test('새 코드 셋 = 전량 · X1_ 머리 · 🆕 계약 v1.52(376) = 계약 사전 셋 = core 받기 코드', () {
      expect(X1PlanReceiveCodes.values, hasLength(3));
      expect(X1PlanReceiveCodes.values, X1PlanReceiveResultCodes.values);
      expect(X1PlanReceiveCodes.values, X1ReceiveLocalCodes.values);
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

  group('⑦ 🆕 R352 ⑩ 꺼짐 지점(01 §8 미결 395 ⓐ)', () {
    final String liveName = LedgerFile.live.fileName;
    final String partialName = '$liveName.partial';

    String nameOf(FileSystemEntity e) =>
        e.path.substring(newDir.path.length + 1);

    /// 받기 한 번을 끝까지 돌리며 지점마다 그때의 원장 폴더를 베낀다(이름 → 바이트 · `-shm` 빼고 — 꺼지면 공유 메모리는 다시 만든다).
    Future<
      ({String runId, Map<X1ReceivePlacePoint, Map<String, Uint8List>> at})
    >
    receiveCopying() async {
      final Map<X1ReceivePlacePoint, Map<String, Uint8List>> at =
          <X1ReceivePlacePoint, Map<String, Uint8List>>{};
      final X1PlanReceiveResult r = await receiver(
        placeProbe: (X1ReceivePlacePoint p) {
          at[p] = <String, Uint8List>{
            for (final FileSystemEntity e in newDir.listSync())
              if (e is File && !e.path.endsWith('-shm'))
                nameOf(e): e.readAsBytesSync(),
          };
        },
      ).receive(ticket.toPayload(), operatingMode: OperatingMode.autoTrade);
      expect(r.code, isNull);
      return (runId: r.runId!, at: at);
    }

    /// 그 지점에서 꺼진 폰 — 원장 폴더 = 그때 베낀 것 그대로.
    void crashAt(Map<String, Uint8List> files) {
      for (final FileSystemEntity e in newDir.listSync()) {
        e.deleteSync(recursive: true);
      }
      files.forEach(
        (String name, Uint8List b) =>
            File('${newDir.path}/$name').writeAsBytesSync(b, flush: true),
      );
    }

    test('🔴 지점 = 넷 차례대로 · 폴더 = .partial → .partial + -wal(커밋) → .partial(닫음 · 곁 0) → live 만', () async {
      final Map<X1ReceivePlacePoint, Map<String, Uint8List>> at =
          (await receiveCopying()).at;
      expect(at.keys, X1ReceivePlacePoint.values);
      Set<String> names(X1ReceivePlacePoint p) => at[p]!.keys.toSet();
      expect(names(X1ReceivePlacePoint.partialWritten), <String>{partialName});
      expect(names(X1ReceivePlacePoint.journalCommitted), <String>{
        partialName,
        '$partialName-wal',
      });
      expect(names(X1ReceivePlacePoint.partialClosed), <String>{partialName});
      expect(names(X1ReceivePlacePoint.placed), <String>{liveName});
      // 놓기 = 이름만 바뀜(닫은 `.partial` 바이트 그대로).
      expect(
        at[X1ReceivePlacePoint.placed]![liveName],
        at[X1ReceivePlacePoint.partialClosed]![partialName],
      );
    });

    for (final X1ReceivePlacePoint p in <X1ReceivePlacePoint>[
      X1ReceivePlacePoint.partialWritten,
      X1ReceivePlacePoint.journalCommitted,
      X1ReceivePlacePoint.partialClosed,
    ]) {
      test(
        '🔴 놓기 앞 꺼짐(${p.name}) = live 0 · 같은 QR 다시 = 통과 · 복구 하나(남은 -wal 안 실림) · 찌꺼기 0',
        () async {
          crashAt((await receiveCopying()).at[p]!);
          expect(liveAny(), isFalse);
          final X1PlanReceiveResult again = await receive();
          expect(again.code, isNull);
          expect(lease.claims, hasLength(2));
          expect(newDir.listSync().map(nameOf).toSet(), <String>{liveName});
          final Database l = openLocalLedger(newDir.path, RunMode.live);
          try {
            final ResultSet runs = l.select(
              "SELECT run_id, operator_epoch, decision_id FROM migration_run WHERE role = 'NEW_DEVICE'",
            );
            expect(runs, hasLength(1));
            expect(runs.single.values, <Object?>[
              again.runId,
              _epoch + 1,
              'D03-p1',
            ]);
            expect(latestRecoveryOf(l, _new)!.runId, again.runId);
            expect(migrationInProgressOf(l, _new), isTrue);
          } finally {
            l.close();
          }
        },
      );
    }

    test(
      '🔴 놓은 뒤 꺼짐 = live 안에 계획 복구(이어 하기) · 다시 받기 = X1_LIVE_EXISTS(원격 · 클레임 0)',
      () async {
        final ({
          String runId,
          Map<X1ReceivePlacePoint, Map<String, Uint8List>> at,
        })
        first = await receiveCopying();
        crashAt(first.at[X1ReceivePlacePoint.placed]!);
        final Database l = openLocalLedger(newDir.path, RunMode.live);
        try {
          final RecoveryRun run = latestRecoveryOf(l, _new)!;
          expect(run.runId, first.runId);
          expect(run.kind, MigrationKind.plan);
          expect(run.operatorEpoch, _epoch + 1);
          expect(migrationInProgressOf(l, _new), isTrue);
        } finally {
          l.close();
        }
        final int reads = remote.reads;
        expect((await receive()).code, X1RestoreResultCodes.liveExists);
        expect(remote.reads, reads);
        expect(lease.claims, hasLength(1));
      },
    );
  });

  group('⑧ 🆕 R352 옛 폰 유지보수 창(01 §8 미결 375 ⓑ)', () {
    SqliteMaintenanceWindowStore windowsOf(Database l) =>
        SqliteMaintenanceWindowStore(
          l,
          trusted: trusted,
          alerts: SqliteAlertSink(l, clock: clock),
        );

    List<(String, DateTime)> eventsOf(Database l, String windowId) =>
        <(String, DateTime)>[
          for (final WindowEventRow e in windowEventRowsOf(l, windowId))
            (e.event, e.atUtc),
        ];

    test('🔴 지점에 OPENED 로 실려 온 옛 창 = 받은 원장에서 닫힘(시각 = 복구 시작) · 부팅 판정 할 일 0 · 새 창 열림', () async {
      // 옛 폰 1단계가 연 창 = 옛 원장에서 아직 열림(지점 = 4단계라 그대로 싣는다).
      final Row opened = db.select(
        "SELECT window_id, at FROM maintenance_window WHERE run_id = ? AND event = 'OPENED'",
        <Object?>[oldRun],
      ).single;
      final String windowId = opened['window_id'] as String;
      expect(windowsOf(db).openWindowId(), windowId);
      final X1PlanReceiveResult r = await receive();
      expect(r.code, isNull);
      final Database l = openLocalLedger(newDir.path, RunMode.live);
      try {
        expect(eventsOf(l, windowId), <(String, DateTime)>[
          ('OPENED', DateTime.parse(opened['at'] as String).toUtc()),
          ('CLOSED', _t4),
        ]);
        final SqliteMaintenanceWindowStore w = windowsOf(l);
        expect(w.openWindowId(), isNull);
        expect(
          w.tick(overdueAfter: const Duration(hours: 72), booting: true),
          isEmpty,
        );
        expect(
          w
              .open(
                checkSlugs: const <String>[],
                runMode: RunMode.live,
                operatingMode: OperatingMode.autoTrade,
              )
              .rejectCode,
          isNull,
        );
      } finally {
        l.close();
      }
    });

    group('복구 시작 = 옛 폰 이전의 열린 창만', () {
      late Database l;
      final BackupManifest m = BackupManifest(
        sha256: _hex('a'),
        chainHash: _hex('b'),
        authoredDate: '2026-11-02',
        schemaVersion: 1,
        hashFormatVersion: 1,
        operatorEpoch: 3,
        writerDeviceId: _old,
      );
      final DateTime later = _t4.add(const Duration(minutes: 5));

      setUp(() {
        l = openLocalLedger(
          (Directory('${dir.path}/windows')..createSync()).path,
          RunMode.live,
          clock: () => _t4,
        );
        void run(String id, String role, String dev) => l.execute(
          'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
          "VALUES (?, 'PLAN', ?, ?, 1, NULL, '2026-11-03T00:00:00.000Z')",
          <Object?>[id, role, dev],
        );
        void ev(String w, String event, String? runId, DateTime at) =>
            l.execute(
              'INSERT INTO maintenance_window (event_id, window_id, run_id, event, checks_json, at) '
              'VALUES (?, ?, ?, ?, ?, ?)',
              <Object?>[
                '$w:$event',
                w,
                runId,
                event,
                event == 'OPENED' ? '[]' : null,
                at.toIso8601String(),
              ],
            );
        run('mig-o1', 'OLD_DEVICE', _old);
        run('mig-o2', 'OLD_DEVICE', 'dev-older');
        run('mig-x', 'NEW_DEVICE', 'dev-x');
        ev('mw-a', 'OPENED', 'mig-o1', _t3); // 옛 이전 · 열림
        ev('mw-b', 'OPENED', 'mig-o2', _t1); // 옛 이전 · 이미 닫힘
        ev('mw-b', 'CLOSED', null, _t3);
        ev('mw-c', 'OPENED', 'mig-x', _t3); // 새 폰 판이 연 창
        ev('mw-d', 'OPENED', null, _t3); // 이전 밖 창
        ev('mw-e', 'OPENED', 'mig-o2', later); // 옛 이전 · 열린 시각이 시작보다 뒤
      });
      tearDown(() => l.close());

      ({String? runId, String? rejectCode}) start({
        MigrationKind kind = MigrationKind.plan,
        int epoch = 4,
      }) => SqliteRecoveryJournal(l, deviceId: _new, trusted: trusted).start(
        kind: kind,
        operatingMode: OperatingMode.autoTrade,
        decisionId: 'D03-w',
        operatorEpoch: epoch,
        manifest: m,
        leaseClaimedAtUtc: _t4,
      );

      void untouched() {
        expect(eventsOf(l, 'mw-a'), <(String, DateTime)>[('OPENED', _t3)]);
        expect(eventsOf(l, 'mw-e'), <(String, DateTime)>[('OPENED', later)]);
      }

      for (final MigrationKind kind in MigrationKind.values) {
        test(
          '🔴 ${kind.wire} = 옛 이전 열린 창 닫음(시각 = 시작 · 열린 시각 아래로 0) · 새 폰 판 · 이전 밖 · 이미 닫힘 그대로',
          () {
            expect(start(kind: kind).rejectCode, isNull);
            expect(eventsOf(l, 'mw-a'), <(String, DateTime)>[
              ('OPENED', _t3),
              ('CLOSED', _t4),
            ]);
            expect(eventsOf(l, 'mw-b'), <(String, DateTime)>[
              ('OPENED', _t1),
              ('CLOSED', _t3),
            ]);
            expect(eventsOf(l, 'mw-c'), <(String, DateTime)>[('OPENED', _t3)]);
            expect(eventsOf(l, 'mw-d'), <(String, DateTime)>[('OPENED', _t3)]);
            expect(eventsOf(l, 'mw-e'), <(String, DateTime)>[
              ('OPENED', later),
              ('CLOSED', later),
            ]);
          },
        );
      }

      test('🔴 거부(이미 있음 · epoch 안 오름 · 신뢰 시각 모름) = 닫기 0', () {
        expect(
          start(epoch: 3).rejectCode,
          X1RecoveryResultCodes.epochNotAdvanced,
        );
        untouched();
        trusted.nullFrom = 1;
        expect(start().rejectCode, MigrationStartCodes.trustedTimeUnknown);
        trusted.nullFrom = null;
        untouched();
        l.execute(
          'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
          "VALUES ('mig-n', 'PLAN', 'NEW_DEVICE', ?, 4, NULL, '2026-11-03T00:00:00.000Z')",
          <Object?>[_new],
        );
        expect(start().rejectCode, X1JournalResultCodes.runExists);
        untouched();
      });

      test('트랜잭션 밖 = 던짐(옛 이전이 없는 원장도)', () {
        expect(() => closeOpenWindowsOfOldRuns(l, _t4), throwsStateError);
        untouched();
        final Database empty = openLocalLedger(
          (Directory('${dir.path}/windows_empty')..createSync()).path,
          RunMode.live,
          clock: () => _t4,
        );
        try {
          expect(() => closeOpenWindowsOfOldRuns(empty, _t4), throwsStateError);
        } finally {
          empty.close();
        }
      });
    });
  });
}
