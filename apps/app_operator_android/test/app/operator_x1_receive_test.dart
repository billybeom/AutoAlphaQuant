// 🆕 D9f2a(R344 · 01 §8 미결 374 ⓒ) — X1 계획 이전 새 폰 받기 운영 앱 몫 — 실 SQLite(엔진 원장 폴더).
//
// 🔵 잡는 것: ① 포트 없음(GitHub 저장소 연결 전) = 막힘 오류 · 받기 자리 0 ② 🔴 실 몸통(data_sync) 거부 = 엔진 글자 · 클레임 0 ·
//    받기 자리 비움 · live 있음 = X1_LIVE_EXISTS ③ 접수 = 결과 OK · 실행 id = 복구 run · 신호 하나 · 몸통 = 엔진 원장 폴더 · 그 모드
//    ④ 거부 · 오류 = 신호 0 · 자리 비움 · 다시 = 다시 부른다 ⑤ 겹쳐 누름 = 같은 Future ⑥ 포트 조립 = 저장소 이름 + 토큰 둘 다
//    ⑦ 🔴 화면 — 받기 흐름 + 스캔 칸 = 받기 준비(스캔 칸) · 하나라도 없으면 막힘 문장 · 접수 = live 를 다시 찾아 복구 화면으로
//    ⑧ 🆕 D9f2b2a(R348 · 미결 374 ⓔ · 389) 클레임 앞 표식 = 몸통이 클레임 바로 앞에서 쓴다 · 접수 = 지움 · 거부 · 오류 = 그대로 ·
//    못 씀 = 그대로 던진다 · 폴더 없음 = 0 · 화면 = live 있음 ∧ 표식 = 받다 꺼짐 안내 · 접수 = 엔진 깨어남 한 번.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_operator_android/app/operator_migration.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_x1_receive.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show
        BackupManifest,
        MigrationKind,
        RecoveryStep,
        TrustedClock,
        X1ReceiveLocalCodes,
        X1ScreenTexts;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        LeaseRpcResult,
        SqliteRecoveryJournal,
        SqliteX1PlanReceiver,
        SupabaseAuth,
        SupabaseLeaseRpc,
        X1PlanReceivePorts,
        X1PlanReceiveResult,
        openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, VoidCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

/// 가짜 원격(읽기 수를 센다 · 실 호출 0).
class _Remote implements ArchiveRemote {
  int calls = 0;
  @override
  Future<Uint8List?> read(String path) async {
    calls++;
    return null;
  }

  @override
  Future<List<String>> list(String dir) async {
    calls++;
    return const <String>[];
  }

  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async => calls++;
}

const String _dev = 'dev-new';

/// 듣는 수를 세는 신호(받기 흐름 `received` 자리).
class _CountingSignal extends ValueNotifier<int> {
  _CountingSignal() : super(0);
  int listeners = 0;
  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}

/// 신호만 세는 받기 흐름(몸통 = 부르지 않는다).
class _CountingReceive extends OperatorX1PlanReceive {
  _CountingReceive({
    required super.ledgerDir,
    required super.trusted,
    required super.clock,
  }) : super(deviceId: _dev, ports: () async => null);

  final _CountingSignal signal = _CountingSignal();

  @override
  ValueNotifier<int> get received => signal;
}

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late _Trusted trusted;
  late _Remote remote;
  late List<String> registered;
  late List<String> claims;
  late int portReads;
  setUp(() {
    clock = FakeClock(kst(2027, 2, 10, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    trusted = _Trusted(DateTime.utc(2027, 2, 10, 1));
    remote = _Remote();
    registered = <String>[];
    claims = <String>[];
    portReads = 0;
  });
  tearDown(() => files.close());

  Future<X1PlanReceivePorts?> ports() async {
    portReads++;
    return X1PlanReceivePorts(
      remote: remote,
      registerDevice: ({required String deviceId}) async {
        registered.add(deviceId);
        return null;
      },
      claim: ({required String deviceId, required String ticketNonce}) async {
        claims.add(ticketNonce);
        return LeaseRpcResult.answered(
          code: null,
          epoch: 3,
          expiresAtUtc: DateTime.utc(2027, 2, 10, 2),
        );
      },
    );
  }

  OperatorX1PlanReceive make({
    X1ReceivePortsOf? portsOf,
    X1ReceiveBody? body,
    String? marker,
  }) => body == null
      ? OperatorX1PlanReceive(
          deviceId: _dev,
          ledgerDir: files.directory,
          trusted: trusted,
          clock: clock,
          ports: portsOf ?? ports,
          markerDirectory: marker,
        )
      : OperatorX1PlanReceive(
          deviceId: _dev,
          ledgerDir: files.directory,
          trusted: trusted,
          clock: clock,
          ports: portsOf ?? ports,
          markerDirectory: marker,
          body: body,
        );

  void litter(OperatorX1PlanReceive r) {
    for (final Directory d in <Directory>[r.inbox, r.scratch]) {
      d.createSync(recursive: true);
      File('${d.path}/junk.bin').writeAsBytesSync(<int>[1, 2, 3]);
    }
  }

  void expectWiped(OperatorX1PlanReceive r) {
    expect(r.inbox.existsSync(), isFalse);
    expect(r.scratch.existsSync(), isFalse);
  }

  test('자리 = 엔진 원장 폴더 아래 두 폴더', () {
    final OperatorX1PlanReceive r = make();
    expect(r.inbox.path, '${files.directory}/$kX1ReceiveInboxDir');
    expect(r.scratch.path, '${files.directory}/$kX1ReceiveScratchDir');
    expect(kX1ReceiveInboxDir, isNot(kX1ReceiveScratchDir));
    expect(r.deviceId, _dev);
    expect(r.ledgerDir, files.directory);
  });

  test('🔴 포트 없음(저장소 연결 전) = 막힘 오류 · 받기 자리 0 · 신호 0 · 다시 = 다시 읽는다', () async {
    int reads = 0;
    final OperatorX1PlanReceive r = make(
      portsOf: () async {
        reads++;
        return null;
      },
    );
    for (int i = 0; i < 2; i++) {
      await expectLater(
        r.receive('qr', operatingMode: OperatingMode.autoTrade),
        throwsUnsupportedError,
      );
    }
    expect(reads, 2);
    expect(r.inbox.existsSync(), isFalse);
    expect(r.received.value, 0);
  });

  test('🔴 실 몸통 — 티켓 꼴 아님 = X1_TICKET_UNREADABLE(엔진 글자) · 등록 · 클레임 · 원격 0 · 자리 비움 · live 0', () async {
    final OperatorX1PlanReceive r = make();
    litter(r);
    final SafetyActionResult res = await r.receive(
      'not-a-ticket',
      operatingMode: OperatingMode.autoTrade,
    );
    expect(res.reasonCode, X1ReceiveLocalCodes.ticketUnreadable);
    expect(
      res.headline,
      X1ScreenTexts.rejected(X1ReceiveLocalCodes.ticketUnreadable),
    );
    expect(res.level, UiLevel.blocked);
    expect(res.id, SafetyActionId.x1RecoveryStep);
    expect(res.actionRunId, kX1ReceiveActionRun);
    expect(res.retryable, isFalse);
    expect(registered, isEmpty);
    expect(claims, isEmpty);
    expect(remote.calls, 0);
    expect(portReads, 1);
    expectWiped(r);
    expect(r.received.value, 0);
    expect(files.liveIfExists(), isNull);
  });

  test('🔴 실 몸통 — 이 폰에 live 원장 있음 = X1_LIVE_EXISTS(티켓을 읽기 전)', () async {
    files.openLive();
    final SafetyActionResult res = await make().receive(
      'not-a-ticket',
      operatingMode: OperatingMode.autoTrade,
    );
    expect(res.reasonCode, X1RestoreResultCodes.liveExists);
    expect(claims, isEmpty);
  });

  test('접수 = OK · 실행 id = 복구 run · 신호 하나 · 몸통 = 엔진 원장 폴더 · 이 기기 · 그 모드 · 자리 비움', () async {
    final List<String> seen = <String>[];
    late final OperatorX1PlanReceive r;
    r = make(
      body:
          (SqliteX1PlanReceiver rec, String payload, OperatingMode mode) async {
            seen.add(
              '${rec.deviceId}|${rec.ledgerDir}|${rec.inbox.path}|'
              '${rec.scratch.path}|$payload|${mode.wire}',
            );
            litter(r);
            return (runId: 'rec-20270210-1', code: null);
          },
    );
    final SafetyActionResult res = await r.receive(
      'qr-text',
      operatingMode: OperatingMode.advisory,
    );
    expect(seen, <String>[
      '$_dev|${files.directory}|${r.inbox.path}|${r.scratch.path}|qr-text|ADVISORY',
    ]);
    expect(res.level, UiLevel.ok);
    expect(res.reasonCode, isNull);
    expect(res.actionRunId, 'rec-20270210-1');
    expect(res.headline, X1ScreenTexts.accepted(SafetyActionId.x1RecoveryStep));
    expect(r.received.value, 1);
    expectWiped(r);
  });

  test('거부 = 신호 0 · 몸통 오류 = 그대로 · 자리 비움 · 다시 = 다시 부른다', () async {
    int calls = 0;
    late OperatorX1PlanReceive r;
    r = make(
      body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
        calls++;
        litter(r);
        if (calls == 2) throw StateError('몸통 오류(주입)');
        return (
          runId: null,
          code: calls == 1
              ? LeaseHandoverResultCodes.ticketExpired
              : X1ReceiveLocalCodes.backupFetchFailed,
        );
      },
    );
    final SafetyActionResult a = await r.receive(
      'q',
      operatingMode: OperatingMode.autoTrade,
    );
    expect(a.reasonCode, LeaseHandoverResultCodes.ticketExpired);
    expect(a.actionRunId, kX1ReceiveActionRun);
    expect(r.received.value, 0);
    expectWiped(r);
    await expectLater(
      r.receive('q', operatingMode: OperatingMode.autoTrade),
      throwsStateError,
    );
    expectWiped(r);
    final SafetyActionResult c = await r.receive(
      'q',
      operatingMode: OperatingMode.autoTrade,
    );
    expect(c.retryable, isTrue);
    expect(calls, 3);
    expect(r.received.value, 0);
  });

  test('🔴 겹쳐 누름 = 같은 Future · 몸통 한 번 · 끝난 뒤 = 새로', () async {
    final Completer<X1PlanReceiveResult> gate =
        Completer<X1PlanReceiveResult>();
    int calls = 0;
    final OperatorX1PlanReceive r = make(
      body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) {
        calls++;
        return calls == 1
            ? gate.future
            : Future<X1PlanReceiveResult>.value((runId: 'rec-2', code: null));
      },
    );
    final Future<SafetyActionResult> f1 = r.receive(
      'a',
      operatingMode: OperatingMode.autoTrade,
    );
    final Future<SafetyActionResult> f2 = r.receive(
      'b',
      operatingMode: OperatingMode.autoTrade,
    );
    expect(identical(f1, f2), isTrue);
    gate.complete((runId: 'rec-1', code: null));
    expect((await f1).actionRunId, 'rec-1');
    expect(calls, 1);
    expect(
      (await r.receive(
        'c',
        operatingMode: OperatingMode.autoTrade,
      )).actionRunId,
      'rec-2',
    );
    expect(calls, 2);
    expect(r.received.value, 2);
  });

  test(
    '🔴 포트 조립 = 저장소 이름 + 금고 토큰 둘 다(하나라도 없음 · 빈 토큰 = null) · 망 = 둘 다 있을 때만',
    () async {
      final GithubArchiveRepoFile repo = GithubArchiveRepoFile(
        '${tempLedgerDir().path}/settings/github_archive.json',
      );
      final http.Client net = MockClient(
        (http.Request q) async => http.Response('', 500),
      );
      int made = 0;
      X1ReceivePortsOf assemble(MemorySecretVault vault) =>
          operatorX1ReceivePorts(
            rpc: SupabaseLeaseRpc(
              net,
              vault,
              SupabaseAuth(net, vault, clock: clock),
            ),
            repo: repo,
            vault: vault,
            http: () {
              made++;
              return net;
            },
          );
      final String token = 'tok-${'T' * 16}';
      expect(
        await assemble(
          MemorySecretVault(<String, String>{'github.archive_token': token}),
        )(),
        isNull,
        reason: '저장소 이름 없음',
      );
      await repo.write('owner-x/archive-y');
      expect(await assemble(MemorySecretVault())(), isNull, reason: '토큰 없음');
      expect(
        await assemble(
          MemorySecretVault(<String, String>{'github.archive_token': '  '}),
        )(),
        isNull,
        reason: '빈 토큰',
      );
      expect(made, 0);
      final X1PlanReceivePorts? p = await assemble(
        MemorySecretVault(<String, String>{'github.archive_token': token}),
      )();
      expect(p, isNotNull);
      expect(p!.remote, isA<GithubArchiveRemote>());
      expect(made, 1);
    },
  );

  group('🆕 받기 준비 화면', () {
    OperatorRuntime rt({OperatorX1PlanReceive? receive}) => OperatorRuntime(
      files: files,
      clock: clock,
      trusted: trusted,
      deviceId: _dev,
      x1PlanReceive: receive,
    );

    test(
      '🔴 받기 흐름 + 스캔 칸 = 받기 준비(스캔 칸) · 하나라도 없으면 막힘 문장 · 비상 갈래 = 그대로',
      () async {
        final OperatorRuntime with_ = rt(receive: make());
        final X1RecoveryVm ready = await OperatorMigrationRepository(
          with_,
          planReceiveScanSlot: true,
        ).watchPlanRecovery().first;
        expect(ready.headline, X1ScreenTexts.planReceive);
        expect(ready.scanSlotId, X1SlotIds.ticketQrScan);
        expect(ready.startAction, isNull);
        expect(
          (await OperatorMigrationRepository(
            with_,
          ).watchPlanRecovery().first).headline,
          X1ScreenTexts.planBlocked,
          reason: '스캔 칸 없음(클래스 기본 — 🆕 R349 셸은 받기 흐름 + 스캐너가 있을 때만 켠다)',
        );
        expect(
          (await OperatorMigrationRepository(
            rt(),
            planReceiveScanSlot: true,
          ).watchPlanRecovery().first).headline,
          X1ScreenTexts.planBlocked,
          reason: '받기 흐름 없음',
        );
        final X1RecoveryVm e = await OperatorMigrationRepository(
          with_,
          planReceiveScanSlot: true,
        ).watchEmergencyRecovery().first;
        expect(e.headline, X1ScreenTexts.emergencyBlocked);
        expect(e.scanSlotId, isNull);
      },
    );

    test('🔴 접수 = 화면이 live 원장을 다시 찾는다(신호 → 바뀜 원천 갈아 끼움 → 곧바로 다시 읽기) · 듣기 끝 = 신호 떼기', () async {
      late OperatorX1PlanReceive receive;
      receive = make(
        body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
          // 몸통이 하는 일(놓기 → 복구 저널 시작)을 같은 폴더에 흉내 낸다 — 엔진 원장 묶음은 아직 live 를 열지 않았다.
          final Database db = openLocalLedger(
            rec.ledgerDir,
            RunMode.live,
            clock: clock.nowUtc,
          );
          try {
            final ({String? runId, String? rejectCode}) s =
                SqliteRecoveryJournal(
                  db,
                  deviceId: _dev,
                  trusted: trusted,
                ).start(
                  kind: MigrationKind.plan,
                  operatingMode: m,
                  decisionId: 'D03-x',
                  operatorEpoch: 3,
                  manifest: BackupManifest(
                    sha256: 'a' * 64,
                    chainHash: '3f9a1c07${'0' * 56}',
                    authoredDate: '2027-02-09',
                    schemaVersion: 1,
                    hashFormatVersion: 1,
                    operatorEpoch: 2,
                    writerDeviceId: 'dev-old',
                  ),
                );
            return (runId: s.runId, code: s.rejectCode);
          } finally {
            db.close();
          }
        },
      );
      final List<X1RecoveryVm> seen = <X1RecoveryVm>[];
      final StreamSubscription<X1RecoveryVm> sub = OperatorMigrationRepository(
        rt(receive: receive),
        planReceiveScanSlot: true,
      ).watchPlanRecovery().listen(seen.add);
      await pumpEventQueue();
      expect(seen.last.headline, X1ScreenTexts.planReceive);
      final SafetyActionResult res = await receive.receive(
        'qr',
        operatingMode: OperatingMode.autoTrade,
      );
      expect(res.reasonCode, isNull);
      await pumpEventQueue();
      expect(seen.last.scanSlotId, isNull);
      expect(seen.last.restore?.chainHashText, '3f9a1c07');
      expect(files.liveIfExists(), isNotNull);
      // 받은 뒤 바뀜 원천 = live(그 원장에 쓴 변화가 화면에 온다 — sim 을 듣던 원천은 끊겼다).
      final int before = seen.length;
      files.liveIfExists()!.execute(
        'INSERT INTO migration_step (run_id, step, state, detail_json, at) '
        "VALUES (?, ?, 'DONE', '{}', ?)",
        <Object?>[
          res.actionRunId,
          RecoveryStep.gapRebuilt.wire,
          '2027-02-10T01:05:00.000Z',
        ],
      );
      await pumpEventQueue();
      expect(seen, hasLength(before + 1));
      expect(seen.last, isNot(seen[before - 1]));
      await sub.cancel();
      final int n = seen.length;
      receive.received.value++;
      await pumpEventQueue();
      expect(seen, hasLength(n), reason: '듣기 끝 = 신호 떼기');
    });

    test('🔴 듣기 = 신호 하나 · 듣기 끝 = 뗌(두 갈래 다)', () async {
      final _CountingReceive cr = _CountingReceive(
        ledgerDir: files.directory,
        trusted: trusted,
        clock: clock,
      );
      final OperatorMigrationRepository repo = OperatorMigrationRepository(
        rt(receive: cr),
        planReceiveScanSlot: true,
      );
      // 🆕 D9f2b2a — 실행 묶음이 늘 듣는 하나(접수 = 엔진 깨어남) · 화면 듣기는 그 위에 늘고 준다.
      expect(cr.signal.listeners, 1);
      final StreamSubscription<X1RecoveryVm> a = repo
          .watchPlanRecovery()
          .listen((_) {});
      final StreamSubscription<X1RecoveryVm> b = repo
          .watchEmergencyRecovery()
          .listen((_) {});
      await pumpEventQueue();
      expect(cr.signal.listeners, 3);
      await a.cancel();
      expect(cr.signal.listeners, 2);
      await b.cancel();
      expect(cr.signal.listeners, 1);
    });
  });

  // 🆕 D9f2b2a(설계 13 §8 R348 · 01 §8 미결 374 ⓔ · 389).
  group('🆕 받다 꺼짐 표식 · 접수 뒤 엔진 깨어남', () {
    late String marker;
    setUp(() => marker = '${tempLedgerDir().path}/no_backup');

    String markerPath() => '$marker/$kX1ReceiveClaimingMarker';

    test('표식 = 원장 밖 폴더의 빈 파일 하나 · 있나 = 그 자리에 무엇이든(폴더 없음 · null = 없다)', () {
      expect(kX1ReceiveClaimingMarker, 'aaq_x1_receive_claiming');
      expect(x1ReceiveClaimed(null), isFalse);
      expect(x1ReceiveClaimed(marker), isFalse);
      Directory(marker).createSync(recursive: true);
      expect(x1ReceiveClaimed(marker), isFalse);
      File(markerPath()).writeAsStringSync('');
      expect(x1ReceiveClaimed(marker), isTrue);
      File(markerPath()).deleteSync();
      Directory(markerPath()).createSync();
      expect(x1ReceiveClaimed(marker), isTrue);
    });

    test('🔴 클레임 앞(몸통이 부름) = 표식 씀(폴더도 만든다) · 접수 = 지움 · 신호 하나', () async {
      final List<bool> during = <bool>[];
      final OperatorX1PlanReceive r = make(
        marker: marker,
        body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
          during.add(x1ReceiveClaimed(marker));
          rec.beforeClaim!();
          during.add(x1ReceiveClaimed(marker));
          expect(File(markerPath()).lengthSync(), 0);
          return (runId: 'rec-1', code: null);
        },
      );
      expect(r.markerDirectory, marker);
      final SafetyActionResult res = await r.receive(
        'qr',
        operatingMode: OperatingMode.autoTrade,
      );
      expect(res.level, UiLevel.ok);
      expect(during, <bool>[false, true]);
      expect(x1ReceiveClaimed(marker), isFalse);
      expect(r.received.value, 1);
    });

    test('🔴 클레임 뒤 거부 · 몸통 오류 = 표식 그대로(서버가 리스를 넘겼을 수 있다) · 클레임 앞 거부 = 표식 0 · 다음 접수 = 지움', () async {
      int calls = 0;
      final OperatorX1PlanReceive r = make(
        marker: marker,
        body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
          calls++;
          switch (calls) {
            case 1:
              return (runId: null, code: X1ReceiveLocalCodes.ticketUnreadable);
            case 2:
              rec.beforeClaim!();
              return (
                runId: null,
                code: LeaseHandoverResultCodes.ticketInvalid,
              );
            case 3:
              rec.beforeClaim!();
              throw StateError('클레임 뒤 오류(주입)');
            default:
              return (runId: 'rec-2', code: null);
          }
        },
      );
      Future<SafetyActionResult> go() =>
          r.receive('q', operatingMode: OperatingMode.autoTrade);
      expect((await go()).reasonCode, X1ReceiveLocalCodes.ticketUnreadable);
      expect(x1ReceiveClaimed(marker), isFalse);
      expect((await go()).reasonCode, LeaseHandoverResultCodes.ticketInvalid);
      expect(x1ReceiveClaimed(marker), isTrue);
      await expectLater(go(), throwsStateError);
      expect(x1ReceiveClaimed(marker), isTrue);
      expect(r.received.value, 0);
      // 같은 QR 다시(서버 같은 기기 갈래) = 접수 → 지움.
      expect((await go()).level, UiLevel.ok);
      expect(x1ReceiveClaimed(marker), isFalse);
      expect(r.received.value, 1);
    });

    test(
      '🔴 표식을 쓰지 못함 = 그대로 던진다(몸통 → 받기 · 클레임 0 은 data_sync) · 신호 0 · 자리 비움 · '
      '🆕 R349 = X1ReceiveMarkerError(FileSystemException 하위 · 경로 그대로)',
      () async {
        Directory(markerPath()).createSync(recursive: true);
        late OperatorX1PlanReceive r;
        r = make(
          marker: marker,
          body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
            litter(r);
            rec.beforeClaim!();
            return (runId: 'rec-x', code: null);
          },
        );
        await expectLater(
          r.receive('q', operatingMode: OperatingMode.autoTrade),
          throwsA(
            isA<X1ReceiveMarkerError>()
                .having((FileSystemException e) => e.path, 'path', markerPath())
                .having(
                  (FileSystemException e) => e.message,
                  'message',
                  contains('클레임 0'),
                ),
          ),
        );
        expect(r.received.value, 0);
        expectWiped(r);
      },
    );

    test('표식 폴더 없음(null) = 쓰지도 지우지도 않는다', () async {
      final OperatorX1PlanReceive r = make(
        body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
          rec.beforeClaim!();
          return (runId: 'rec-1', code: null);
        },
      );
      expect(r.markerDirectory, isNull);
      expect(
        (await r.receive('q', operatingMode: OperatingMode.autoTrade)).level,
        UiLevel.ok,
      );
      expect(
        Directory(files.directory)
            .listSync(recursive: true)
            .where(
              (FileSystemEntity e) => e.path.contains(kX1ReceiveClaimingMarker),
            ),
        isEmpty,
      );
    });

    test(
      '🔴 접수 = 엔진 깨어남 한 번(기다리지 않는다) · 거부 · 오류 = 0 · 창구 없음 = 그대로 접수',
      () async {
        int calls = 0;
        final OperatorX1PlanReceive r = make(
          body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
            calls++;
            if (calls == 2) throw StateError('몸통 오류(주입)');
            return calls == 3
                ? (runId: null, code: X1ReceiveLocalCodes.backupFetchFailed)
                : (runId: 'rec-$calls', code: null);
          },
        );
        final OperatorRuntime runtime = OperatorRuntime(
          files: files,
          clock: clock,
          trusted: trusted,
          deviceId: _dev,
          x1PlanReceive: r,
        );
        // 창구 없음(플랫폼 밖) = 접수는 그대로.
        expect(
          (await r.receive('q', operatingMode: OperatingMode.autoTrade)).level,
          UiLevel.ok,
        );
        final Completer<void> hold = Completer<void>();
        int wakes = 0;
        runtime.attachWake(() {
          wakes++;
          return hold.future;
        });
        await expectLater(
          r.receive('q', operatingMode: OperatingMode.autoTrade),
          throwsStateError,
        );
        expect(
          (await r.receive(
            'q',
            operatingMode: OperatingMode.autoTrade,
          )).reasonCode,
          X1ReceiveLocalCodes.backupFetchFailed,
        );
        expect(wakes, 0);
        // 깨어남이 끝나지 않아도 접수는 끝난다(기다리지 않는다).
        expect(
          (await r.receive(
            'q',
            operatingMode: OperatingMode.autoTrade,
          )).actionRunId,
          'rec-4',
        );
        expect(wakes, 1);
        hold.complete();
        await pumpEventQueue();
        expect(wakes, 1);
      },
    );

    test('🔴 화면 — live 있음 ∧ 표식 = 받다 꺼짐 안내(같은 코드) · 표식 없음 = X1_LIVE_EXISTS 그대로 · live 없음 = 스캔 칸', () async {
      final Directory dir = tempLedgerDir();
      final LedgerFiles marked = LedgerFiles.open(
        dir.path,
        clock: clock,
        markerDirectory: marker,
      );
      addTearDown(marked.close);
      final OperatorRuntime runtime = OperatorRuntime(
        files: marked,
        clock: clock,
        trusted: trusted,
        deviceId: _dev,
        x1PlanReceive: make(marker: marker),
      );
      Future<X1RecoveryVm> read() => OperatorMigrationRepository(
        runtime,
        planReceiveScanSlot: true,
      ).watchPlanRecovery().first;
      Directory(marker).createSync(recursive: true);
      File(markerPath()).writeAsStringSync('');
      expect((await read()).scanSlotId, X1SlotIds.ticketQrScan);
      marked.openLive();
      final X1RecoveryVm cut = await read();
      expect(cut.headline, X1ScreenTexts.planReceiveInterrupted);
      expect(cut.noticeText, X1ScreenTexts.planReceiveInterruptedNotice);
      expect(cut.reasonCode, X1RestoreResultCodes.liveExists);
      File(markerPath()).deleteSync();
      final X1RecoveryVm plain = await read();
      expect(
        plain.headline,
        X1ScreenTexts.rejected(X1RestoreResultCodes.liveExists),
      );
      expect(plain.noticeText, isNull);
    });
  });
}
