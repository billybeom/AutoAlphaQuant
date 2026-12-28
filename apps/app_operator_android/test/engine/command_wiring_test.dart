// E11m-a — 회차 앞 명령 소비 조립(설계 13 §8 R274 · R272 Y5) — 실 SQLite · 가짜 포트.
//
// 지키는 것: 포트 · 원격 원천 하나라도 없으면 갈고리 0 · 모의 내부 = 소비 0(당김 0 · 리스 판정 0) · 원격 모드 = 그 원장의 SUPABASE 세대 ·
// 리스 = 원격 판정(주문 잡과 같은 `operatorLeaseGate`) · 리스 판정이 던짐 = 모름(🆕 R458 두 번 묻고 막음 — 발주 상한 15:00 앞에서만).
// 🆕 R362(248 ⓑ) ack 보내기의 사람이 볼 실패 = K344 P1 한국 날 한 건(2분 당김에도) · 다음에 다시 · 안 보냄 = 0 · 적기가 던져도 그대로.

import 'package:app_operator_android/engine/command_wiring.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart'
    show UnknownTrustedClock;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart'
    show CommandConsumeHook;
import 'package:core_engine/core_engine.dart' show LeaseGate, LeaseVerdict;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeReport,
        CommandConsumeStop,
        CommandOpenFailure,
        CommandOpenReader,
        CommandOpenResult,
        OpsPushFailure,
        OpsPushOutcome,
        OpsPushResult,
        OpsPusher,
        OpsTablePush,
        kSharedPushAlertSource;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AlertCodes,
        CommandReadLimits,
        DisclosureSurfaceCodes,
        DisclosureViewEvent,
        ExecPolicy,
        LedgerFile,
        OperatingMode,
        OpsPushResultCodes,
        RunMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import 'support.dart';

class _Reader implements CommandOpenReader {
  int calls = 0;
  List<Map<String, Object?>> rows = <Map<String, Object?>>[];

  /// 🆕 R366 — 당김 실패(없음 = 받음).
  CommandOpenFailure? failure;
  @override
  Future<CommandOpenResult> open({
    int limit = CommandReadLimits.openMax,
  }) async {
    calls++;
    final CommandOpenFailure? f = failure;
    return f == null
        ? CommandOpenResult.rows(rows)
        : CommandOpenResult.failed(f);
  }
}

class _Pusher implements OpsPusher {
  _Pusher({this.code});

  /// 🆕 R362 — 서버 거부 코드(없음 = 받아들임).
  final String? code;
  @override
  Future<OpsPushResult> push({
    required String deviceId,
    required int epoch,
    required String table,
    required List<Map<String, Object?>> rows,
  }) async => OpsPushResult.answered(
    code: code,
    epoch: epoch,
    accepted: code == null ? rows.length : 0,
    skipped: 0,
  );
}

class _Remote implements LeaseGate {
  _Remote(this.verdict);
  final LeaseVerdict? verdict;
  int checks = 0;
  @override
  Future<LeaseVerdict> check() async {
    checks++;
    final LeaseVerdict? v = verdict;
    if (v == null) throw StateError('remote');
    return v;
  }
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Reader reader;
  setUp(() {
    clock = FakeClock(kst(2026, 12, 8, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    reader = _Reader();
  });
  tearDown(() => files.close());

  EngineReady ready(Database db, RunMode mode) => EngineReady(
    db: db,
    file: LedgerFile.sim,
    runMode: mode,
    operatingMode: OperatingMode.autoTrade,
    execPolicy: ExecPolicy.execute,
    holds: const <String>{},
    repaired: false,
  );

  CommandConsumeHook? hook({
    CommandOpenReader? r,
    OpsPusher? p,
    LeaseGate? Function(Database db)? remote,
    String? device = 'op-1',
  }) => commandConsumeHookOf(
    reader: r,
    pusher: p,
    leaseRemote: remote,
    deviceId: device,
    trusted: const UnknownTrustedClock(),
    clock: clock,
    calendars: calendars(),
  );

  void epoch(Database db, int e) => db.execute(
    "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', ?, 'u0')",
    <Object?>[e],
  );

  test('포트 · 원격 원천 하나라도 없으면 갈고리 0', () {
    LeaseGate? of(Database _) => _Remote(LeaseVerdict.valid);
    expect(hook(p: _Pusher(), remote: of), isNull);
    expect(hook(r: reader, remote: of), isNull);
    expect(hook(r: reader, p: _Pusher()), isNull);
    expect(hook(r: reader, p: _Pusher(), remote: of), isNotNull);
  });

  test('🔴 모의 내부 = 소비 0(당김 0 · 리스 판정 0 · 보고 null = 막음 0)', () async {
    final _Remote remote = _Remote(LeaseVerdict.valid);
    epoch(files.sim, 3);
    final CommandConsumeReport? r = await hook(
      r: reader,
      p: _Pusher(),
      remote: (Database _) => remote,
    )!(ready(files.sim, RunMode.simInternal));
    expect((r, reader.calls, remote.checks), (null, 0, 0));
  });

  test(
    '원격 모드 = 그 원장의 SUPABASE 세대 · 원격 리스 판정 · 쥠 = 당김 · 세대 0 = 당김 전 멈춤',
    () async {
      final _Remote remote = _Remote(LeaseVerdict.valid);
      final CommandConsumeHook h = hook(
        r: reader,
        p: _Pusher(),
        remote: (Database _) => remote,
      )!;
      final CommandConsumeReport? none = await h(
        ready(files.sim, RunMode.live),
      );
      expect((none!.stop, reader.calls), (CommandConsumeStop.noEpoch, 0));
      epoch(files.sim, 3);
      final CommandConsumeReport? ok = await h(ready(files.sim, RunMode.live));
      expect((ok!.stop, reader.calls, remote.checks), (null, 1, 1));
    },
  );

  test(
    '🔴 원격 리스 판정이 던짐 = 모름 — 두 번 묻고 당김 0 · 주문은 발주 상한(15:00) 앞에서만 막는다',
    () async {
      epoch(files.sim, 3);
      for (final (DateTime at, bool blocks) in <(DateTime, bool)>[
        (kst(2026, 12, 8, 9, 10), true),
        (kst(2026, 12, 8, 14, 59), true),
        (kst(2026, 12, 8, 15, 0), false),
        (kst(2026, 12, 8, 15, 45), false),
      ]) {
        clock.now = at;
        final _Remote remote = _Remote(null);
        final CommandConsumeReport? r = await hook(
          r: reader,
          p: _Pusher(),
          remote: (Database _) => remote,
        )!(ready(files.sim, RunMode.simBroker));
        expect(
          (r!.stop, r.blocksOrders, reader.calls, remote.checks),
          (CommandConsumeStop.leaseUnknown, blocks, 0, 2),
          reason: '$at',
        );
      }
    },
  );

  group('🆕 R362(248 ⓑ) — ack 보내기 실패 경보', () {
    List<(String, String, String)> alerts(
      Database db,
    ) => <(String, String, String)>[
      for (final row in db.select(
        'SELECT code, level, source FROM alert_event ORDER BY raised_at, code',
      ))
        (
          row['code'] as String,
          row['level'] as String,
          row['source'] as String,
        ),
    ];
    CommandConsumeReport acked(OpsPushOutcome o, {String? reason}) =>
        CommandConsumeReport(
          acks: OpsTablePush('command_ack', o, rows: 1, reason: reason),
        );

    test('🔴 사람이 볼 실패 = K344 REJECTED P1 · 낸 곳 shared_push · 같은 한국 날 두 번째(2분 뒤 당김) = 그대로 한 건 · 다음 날 = 한 건 더', () async {
      final CommandConsumeReport r = acked(
        OpsPushOutcome.failed,
        reason: OpsPushResultCodes.values.first,
      );
      await commandConsumeAlerts(files.sim, clock: clock, report: r);
      final (String, String, String) one = (
        AlertCodes.readModelPushRejected,
        'P1',
        kSharedPushAlertSource,
      );
      expect(alerts(files.sim), <(String, String, String)>[one]);
      clock.now = clock.now.add(const Duration(minutes: 2));
      await commandConsumeAlerts(files.sim, clock: clock, report: r);
      expect(alerts(files.sim), hasLength(1), reason: '실패 경보 한 번만');
      clock.now = kst(2026, 12, 9, 9, 0);
      await commandConsumeAlerts(files.sim, clock: clock, report: r);
      expect(alerts(files.sim), <(String, String, String)>[one, one]);
    });

    test('🔴 조립 — 당긴 명령의 ack 를 서버가 거부 = 그 원장에 K344 한 건 · 다시 당겨도(2분 뒤) 한 건 · 소비 결과 그대로', () async {
      epoch(files.sim, 3);
      reader.rows = <Map<String, Object?>>[
        <String, Object?>{
          'command_id': '00000000-0000-4000-8000-000000000362',
          'kind': 'DISCLOSURE_VIEW',
          'payload': DisclosureViewEvent(
            surfaceCode: DisclosureSurfaceCodes.values.first,
            viewedAt: DateTime.utc(2026, 12, 7, 23, 58),
          ).toJson(),
          'issued_by_device': 'viewer-ios-1',
          'nonce': 'n' * 32,
          'requested_at': '2026-12-07T23:59:00+00:00',
          'expires_at': '2026-12-24T00:00:00+00:00',
          'owner_uid': 'uid-owner',
          'run_mode': 'LIVE',
          'operating_mode': 'AUTO_TRADE',
          'lease_epoch': 3,
        },
      ];
      final CommandConsumeHook h = hook(
        r: reader,
        p: _Pusher(code: OpsPushResultCodes.values.first),
        remote: (Database _) => _Remote(LeaseVerdict.valid),
      )!;
      final CommandConsumeReport? r = await h(ready(files.sim, RunMode.live));
      expect(
        (r!.executed, r.acks!.outcome, r.blocksOrders),
        (1, OpsPushOutcome.failed, false),
      );
      expect(alerts(files.sim).single.$1, AlertCodes.readModelPushRejected);
      clock.now = clock.now.add(const Duration(minutes: 2));
      await h(ready(files.sim, RunMode.live));
      expect(alerts(files.sim), hasLength(1), reason: '실패 경보 한 번만');
    });

    test('시크릿 차단 = SECRET_BLOCKED(원인 확인 · 글이 다르다)', () async {
      await commandConsumeAlerts(
        files.sim,
        clock: clock,
        report: acked(
          OpsPushOutcome.failed,
          reason: OpsPushFailure.secretBlocked.name,
        ),
      );
      expect(
        alerts(files.sim).single.$1,
        AlertCodes.readModelPushSecretBlocked,
      );
    });

    test(
      '🔴 다음에 다시(lag) · 받아들여짐 · 안 보냄 · ack 없음(당김 전 멈춤) = 경보 0(경보 피로)',
      () async {
        for (final CommandConsumeReport r in <CommandConsumeReport>[
          acked(OpsPushOutcome.lag, reason: 'network'),
          acked(OpsPushOutcome.ok),
          acked(OpsPushOutcome.notTried),
          const CommandConsumeReport(stop: CommandConsumeStop.pullFailed),
        ]) {
          await commandConsumeAlerts(files.sim, clock: clock, report: r);
        }
        expect(alerts(files.sim), isEmpty);
      },
    );

    test('🔴 적기가 던져도 던지지 않는다(소비 결과 · 주문 잡 판정 그대로)', () async {
      files.sim.execute('ALTER TABLE alert_event RENAME TO alert_event_x');
      await expectLater(
        commandConsumeAlerts(
          files.sim,
          clock: clock,
          report: acked(OpsPushOutcome.failed, reason: 'x'),
        ),
        completes,
      );
    });
  });

  group('🆕 R366(433) — 뷰어 명령 소비 알림 둘(계약 v1.53)', () {
    List<(String, String, String)> alerts(
      Database db,
    ) => <(String, String, String)>[
      for (final row in db.select(
        'SELECT code, level, source FROM alert_event ORDER BY raised_at, code',
      ))
        (
          row['code'] as String,
          row['level'] as String,
          row['source'] as String,
        ),
    ];
    CommandConsumeReport pullFailed(CommandOpenFailure f) =>
        CommandConsumeReport(
          stop: CommandConsumeStop.pullFailed,
          pullFailure: f,
        );
    const (String, String, String) blocked = (
      AlertCodes.viewerCommandPullBlocked,
      'P1',
      kCommandConsumeAlertSource,
    );
    const (String, String, String) handler = (
      AlertCodes.viewerCommandHandlerFailed,
      'P2',
      kCommandConsumeAlertSource,
    );

    test('🔴 사람이 손봐야 풀리는 당김 실패 넷 = 받지 못함 · 망 · 서버 오류 = 0 · 리스 · 기기 멈춤 = 0', () {
      for (final CommandOpenFailure f in CommandOpenFailure.values) {
        expect(
          commandConsumeAlertCodes(pullFailed(f)),
          kCommandPullBlockingFailures.contains(f)
              ? <String>{AlertCodes.viewerCommandPullBlocked}
              : isEmpty,
          reason: f.name,
        );
      }
      expect(kCommandPullBlockingFailures, <CommandOpenFailure>{
        CommandOpenFailure.config,
        CommandOpenFailure.notSignedIn,
        CommandOpenFailure.unauthorized,
        CommandOpenFailure.badResponse,
      });
      for (final CommandConsumeStop stop in CommandConsumeStop.values.where(
        (CommandConsumeStop s) => s != CommandConsumeStop.pullFailed,
      )) {
        expect(
          commandConsumeAlertCodes(CommandConsumeReport(stop: stop)),
          isEmpty,
          reason: stop.name,
        );
      }
      expect(
        commandConsumeAlertCodes(const CommandConsumeReport(executed: 2)),
        isEmpty,
      );
    });

    test(
      '🔴 받지 못함 = P1 · 낸 곳 command_consume · 2분 뒤 다시 = 그대로 한 건 · 다음 날 = 한 건 더',
      () async {
        final CommandConsumeReport r = pullFailed(
          CommandOpenFailure.unauthorized,
        );
        await commandConsumeAlerts(files.sim, clock: clock, report: r);
        expect(alerts(files.sim), <(String, String, String)>[blocked]);
        clock.now = clock.now.add(const Duration(minutes: 2));
        await commandConsumeAlerts(files.sim, clock: clock, report: r);
        expect(alerts(files.sim), hasLength(1), reason: '같은 한국 날 한 번만');
        clock.now = kst(2026, 12, 9, 9, 0);
        await commandConsumeAlerts(files.sim, clock: clock, report: r);
        expect(alerts(files.sim), <(String, String, String)>[blocked, blocked]);
      },
    );

    test('🔴 처리기 던짐 = P2 처리 못 함 · ack 거부와 함께면 낸 곳이 달라 둘 다', () async {
      await commandConsumeAlerts(
        files.sim,
        clock: clock,
        report: const CommandConsumeReport(pulled: 2, localFailed: 1),
      );
      expect(alerts(files.sim), <(String, String, String)>[handler]);
      await commandConsumeAlerts(
        files.sim,
        clock: clock,
        report: CommandConsumeReport(
          pulled: 2,
          localFailed: 1,
          acks: OpsTablePush(
            'command_ack',
            OpsPushOutcome.failed,
            rows: 1,
            reason: OpsPushResultCodes.values.first,
          ),
        ),
      );
      expect(
        alerts(files.sim).map(((String, String, String) a) => a.$3).toSet(),
        <String>{kCommandConsumeAlertSource, kSharedPushAlertSource},
      );
      expect(alerts(files.sim), hasLength(2), reason: '처리 못 함 = 같은 날 한 건');
    });

    test(
      '🔴 조립 — 리스를 쥐었는데 401/403 = 주문 잡 막음 + 받지 못함 한 건 · 망 오류 = 막음만(알림 0)',
      () async {
        epoch(files.sim, 3);
        final CommandConsumeHook h = hook(
          r: reader,
          p: _Pusher(),
          remote: (Database _) => _Remote(LeaseVerdict.valid),
        )!;
        reader.failure = CommandOpenFailure.network;
        final CommandConsumeReport? n = await h(ready(files.sim, RunMode.live));
        expect(n!.stop, CommandConsumeStop.pullFailed);
        expect(n.blocksOrders, isTrue);
        expect(alerts(files.sim), isEmpty, reason: '일시 실패 = 알림 0');
        reader.failure = CommandOpenFailure.unauthorized;
        final CommandConsumeReport? u = await h(ready(files.sim, RunMode.live));
        expect(u!.pullFailure, CommandOpenFailure.unauthorized);
        expect(u.blocksOrders, isTrue);
        expect(alerts(files.sim), <(String, String, String)>[blocked]);
      },
    );

    test('🔴 적기가 던져도 던지지 않는다', () async {
      files.sim.execute('ALTER TABLE alert_event RENAME TO alert_event_x');
      await expectLater(
        commandConsumeAlerts(
          files.sim,
          clock: clock,
          report: pullFailed(CommandOpenFailure.config),
        ),
        completes,
      );
    });
  });
}
