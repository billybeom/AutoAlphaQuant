// 🆕 D9f2c — X1 옛 폰 4~9단계 재료 잇기 · 넘김 티켓 보관 운영 앱 조립 시험(설계 13 §8 R355 · 01 §8 미결 374 ⓐ ⓑ) — 실 SQLite(live
// 원장) · 실 data_sync 진행기 · 실 `OperatorArchive.backupNow`(R353) · 🔴 원격 = 메모리 가짜 · `device_retire` = 가짜(실 GitHub ·
// Supabase 0).
//
// ① 🔴 운영 문(core `kX1PlanOpenThrough`) = 재료가 다 있어도 4단계 = 오류(쓰기 0 · 백업 0 · 은퇴 0) · 재발급도 «끝나지 않음»
// ② 시험 문(9까지) = 1~9 끝까지: 4 = 일일 아카이브와 같은 인스턴스 백업 + 원격 확인 · 6 = Supabase 셋만 남김 · 7 · 9 = TTL = 운영
//    설정 · 8 = 서비스 종료 한 번 · 6 뒤 원격 연결 없음 = 5~9 그대로(원격 읽기 0) · 9 = 메모리 티켓 → 화면 카드 + QR 칸
// ③ 재발급 = 메모리 티켓을 덮는다(새 만료 · 새 논스 · 저널 쓰기 0) → 화면이 다시 낸다 · 404 = 이주 SQL 전 글자 · 티켓 그대로
// ④ 앱을 다시 열었다(새 인스턴스) = 메모리 티켓 0 · 화면 카드 = 저널 칸 · QR 칸 그대로(다시 받기)
// ⑤ 재료 하나라도 없음(플랫폼 · 금고 · TTL · 4단계 원격) = 4단계 오류 · 진행기 부름 0 · 쓰기 0
// ⑥ 슬롯 = 넘김 QR 칸(재료 인스턴스 있을 때만 · 없으면 자리 부재).

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:app_operator_android/app/operator_archive.dart';
import 'package:app_operator_android/app/operator_migration.dart';
import 'package:app_operator_android/app/operator_pledge.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show operatorX1Slot;
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/app/operator_x1_plan.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/safety/x1_ticket_qr_field.dart';
import 'package:core_engine/core_engine.dart'
    show
        LeaseGate,
        LeaseVerdict,
        OperationsConfig,
        PlanStep,
        SecretId,
        TrustedClock,
        X1ScreenTexts,
        backupSnapshotNameOf,
        kX1PlanOpenThrough,
        transferTicketNonceHash;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        GithubArchiveRemote,
        LeaseRpcFailure,
        LeaseRpcResult,
        ModeAxis,
        SqliteModeStore,
        X1PlanStepCodes,
        backupRemoteManifestPath,
        kLeaseSyncTarget,
        kX1KeepSecretIds;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

/// 가짜 비공개 아카이브 저장소(경로 → 바이트 · 한 커밋 = 전부 · 읽기를 센다).
class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  int commits = 0;
  int reads = 0;

  @override
  Future<Uint8List?> read(String path) async {
    reads++;
    return files[path];
  }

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
    files.addAll(add);
    commits++;
  }
}

class _Lease implements LeaseGate {
  @override
  Future<LeaseVerdict> check() async => LeaseVerdict.valid;
}

class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final FakeClock clock;
  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

/// 가짜 `device_retire`(부른 값 기록 · 다음 답 고정).
class _Retire {
  final List<({String deviceId, int epoch, String hash, int ttl})> calls =
      <({String deviceId, int epoch, String hash, int ttl})>[];
  LeaseRpcResult next = LeaseRpcResult.answered(
    code: null,
    epoch: 1,
    expiresAtUtc: kst(2027, 1, 14, 10, 45),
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

const String _dev = 'dev-old';
const int _ttl = 45;

const FeatureFlags _liveFlags = FeatureFlags(
  satelliteEnabled: false,
  webViewerEnabled: false,
  calendarEnabled: false,
  runMode: RunMode.live,
  operatingMode: OperatingMode.autoTrade,
  configHash: '',
);

const Map<String, String> _secrets = <String, String>{
  'kis.live.app_key': 'kis-app-key-test-0123',
  'github.archive_token': 'archive-token-test-89ab',
  'supabase.project_url': 'https://proj-test.supabase.co',
  'supabase.publishable_key': 'sb-publishable-test-cdef',
  'supabase.refresh_token': 'refresh-token-test-0246',
};

OperationsConfig _ops({int? ttl = _ttl}) =>
    OperationsConfig.fromJson(<String, Object?>{
      'migration': <String, Object?>{
        'derived_resync_daily_cap': 1,
        'backup_upload': true,
        'ticket_ttl_minutes': ?ttl,
      },
    });

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late _Remote remote;
  late MemorySecretVault vault;
  late _Retire retire;
  late int stops;
  late int backups;

  setUp(() {
    // 한국 2027-01-14 07:20 — 01-13 까지 끝났다(일일 아카이브) · 10:00 — 이전 시작.
    clock = FakeClock(kst(2027, 1, 14, 7, 20));
    files = openFiles(tempLedgerDir(), clock);
    remote = _Remote();
    vault = MemorySecretVault(_secrets);
    retire = _Retire();
    stops = 0;
    backups = 0;
  });
  tearDown(() => files.close());

  /// live 원장 — 이틀 전 모드 행 · 실전 개시 결정(스탬프 전) · 리스 epoch 1.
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
      'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
      "VALUES ('open-1', ?, '2027-01-12', 'LIVE', 'MANUAL', 'P0S', '실전 개시', ?, 'cfg')",
      <Object?>[
        clock.nowUtc().toIso8601String(),
        DecisionReasonCodes.openingBalance,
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
    bool platform = true,
    bool withVault = true,
    OperationsConfig? ops,
  }) {
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      trusted: _Trusted(clock),
      vault: withVault ? vault : null,
      deviceId: _dev,
      operations: ops ?? _ops(),
      leaseRemote: (Database _) => _Lease(),
      x1PlanPlatform: platform
          ? OperatorX1PlanPlatform(
              retire: retire.call,
              stopService: () async => stops++,
            )
          : null,
    );
    r.view.value = OperatorView(db: live(), flags: _liveFlags);
    return r;
  }

  /// 운영과 같은 원격 판정 — 금고에 아카이브 토큰이 있어야 연결(6단계 뒤 = 없음).
  OperatorArchiveRemoteOf connected({bool on = true}) =>
      (http.Client _) async =>
          on && await vault.read(GithubArchiveRemote.tokenId) != null
          ? remote
          : null;

  http.Client noNet() =>
      MockClient((http.Request _) async => http.Response('', 599));

  ({OperatorArchive archive, OperatorX1Plan plan}) wire(
    OperatorRuntime r, {
    PlanStep openThrough = PlanStep.ticketIssued,
    bool remoteOn = true,
  }) {
    final OperatorArchive a = OperatorArchive(
      r,
      remote: connected(),
      http: noNet,
    );
    final OperatorX1Plan p = OperatorX1Plan(
      r,
      backupNow: () {
        backups++;
        return a.backupNow();
      },
      remote: connected(on: remoteOn),
      http: noNet,
      random: Random(11),
      openThrough: openThrough,
    );
    addTearDown(p.dispose);
    return (archive: a, plan: p);
  }

  OperatorSafetyActions actions(OperatorRuntime r, OperatorX1Plan p) =>
      OperatorSafetyActions(r, random: Random(7), x1Plan: p);

  Database dbOf(OperatorRuntime r) => r.view.value!.db;

  int stepRows(OperatorRuntime r) =>
      dbOf(r).select('SELECT COUNT(*) AS n FROM migration_step').single['n']
          as int;

  Future<SafetyActionResult> step(
    OperatorSafetyActions a,
    String run,
    PlanStep s,
  ) => a.run(
    SafetyActionId.x1PlanStep,
    args: <String, String>{'run_id': run, 'step': s.wire},
  );

  /// 일일 아카이브(07:20) → 10:00 시작 → 1~3 끝 → run id.
  Future<String> toReconZero(
    OperatorRuntime r,
    OperatorArchive archive,
    OperatorSafetyActions a, {
    bool archived = true,
  }) async {
    final Object? daily = await archive.runDaily();
    // 금고 없음 = 일일 아카이브 0(null) · 있음 = 보고 하나.
    expect(daily, archived ? isNotNull : isNull);
    clock.now = kst(2027, 1, 14, 10, 0);
    final SafetyActionResult s = await a.run(SafetyActionId.x1PlanStart);
    expect(s.reasonCode, isNull);
    final String run =
        dbOf(r).select('SELECT run_id FROM migration_run').single['run_id']
            as String;
    for (final PlanStep st in <PlanStep>[
      PlanStep.freeze,
      PlanStep.ordersCleared,
      PlanStep.reconZero,
    ]) {
      expect((await step(a, run, st)).reasonCode, isNull, reason: st.wire);
    }
    return run;
  }

  test('① 🔴 운영 문(core) = 재료가 다 있어도 4단계부터 오류 · 쓰기 0 · 백업 0 · 은퇴 0 · 재발급 = «끝나지 않음»', () async {
    final OperatorRuntime r = runtime();
    final ({OperatorArchive archive, OperatorX1Plan plan}) w = wire(
      r,
      openThrough: kX1PlanOpenThrough,
    );
    expect(w.plan.openThrough, kX1PlanOpenThrough);
    final OperatorSafetyActions a = actions(r, w.plan);
    final String run = await toReconZero(r, w.archive, a);
    final int rows = stepRows(r);
    final int commits = remote.commits;
    for (final PlanStep s in PlanStep.values.where(
      (PlanStep s) => s.index > PlanStep.reconZero.index,
    )) {
      await expectLater(
        step(a, run, s),
        throwsUnsupportedError,
        reason: s.wire,
      );
    }
    expect(stepRows(r), rows);
    expect(backups, 0);
    expect(remote.commits, commits);
    expect(retire.calls, isEmpty);
    expect(w.plan.held.value, isNull);
    expect(await w.plan.reissue(), (
      level: UiLevel.blocked,
      text: X1ScreenTexts.ticketReissueUnfinished,
    ));
    expect(retire.calls, isEmpty);
  });

  test('② 시험 문 = 1~9 끝까지(4 = 같은 인스턴스 백업 + 원격 확인 · 6 = Supabase 셋 · 7 · 9 = TTL · 8 = 종료 한 번 · 6 뒤 원격 0) → '
      '③ 재발급 = 덮는다 · 화면 다시 냄 · 404 = 그 글자 · ④ 다시 열면 = 저널 카드', () async {
    final OperatorRuntime r = runtime();
    final ({OperatorArchive archive, OperatorX1Plan plan}) w = wire(r);
    final OperatorSafetyActions a = actions(r, w.plan);
    final String run = await toReconZero(r, w.archive, a);

    expect((await step(a, run, PlanStep.backupChecksum)).reasonCode, isNull);
    expect(backups, 1);
    expect(
      remote.files.containsKey(
        backupRemoteManifestPath(backupSnapshotNameOf(clock.nowUtc())),
      ),
      isTrue,
    );

    for (final PlanStep s in <PlanStep>[
      PlanStep.demoted,
      PlanStep.keysDeleted,
    ]) {
      expect((await step(a, run, s)).reasonCode, isNull, reason: s.wire);
    }
    expect(
      (await vault.ids()).map((SecretId i) => i.value).toSet(),
      kX1KeepSecretIds.map((SecretId i) => i.value).toSet(),
      reason: '6 = Supabase 셋만',
    );
    final int readsAfter6 = remote.reads;
    for (final PlanStep s in <PlanStep>[
      PlanStep.retired,
      PlanStep.serviceStopped,
    ]) {
      expect((await step(a, run, s)).reasonCode, isNull, reason: s.wire);
    }
    expect(stops, 1);
    expect(w.plan.held.value, isNull, reason: '9 전 = 티켓 0');

    // 9 — 메모리 티켓 · 화면 카드 + QR 칸.
    final OperatorMigrationRepository repo = OperatorMigrationRepository(
      r,
      plan: w.plan,
    );
    final List<X1PlanWizardVm> seen = <X1PlanWizardVm>[];
    final StreamSubscription<X1PlanWizardVm> sub = repo
        .watchPlanWizard()
        .listen(seen.add);
    addTearDown(sub.cancel);
    final SafetyActionResult t9 = await step(a, run, PlanStep.ticketIssued);
    expect((t9.level, t9.reasonCode), (UiLevel.ok, null));
    expect(retire.calls, hasLength(2));
    for (final ({String deviceId, int epoch, String hash, int ttl}) c
        in retire.calls) {
      expect((c.deviceId, c.epoch, c.ttl), (_dev, 1, _ttl));
    }
    expect(remote.reads, readsAfter6, reason: '6 뒤 원격 읽기 0');
    final X1HeldTicket held = w.plan.held.value!;
    expect(held.runId, run);
    expect(held.ticket.expiresAtUtc, kst(2027, 1, 14, 10, 45));
    expect(retire.calls.last.hash, transferTicketNonceHash(held.ticket.nonce));
    await pumpEventQueue();
    final X1TicketCard card = seen.last.ticket!;
    expect(card.ticketSlotId, X1SlotIds.ticketQrDisplay);
    expect(card.expiresText, '10:45 까지 유효');
    expect('$card', isNot(contains(held.ticket.nonce)));

    // ③ 재발급 = 덮는다 · 저널 쓰기 0 · 화면 다시 냄.
    final int rows = stepRows(r);
    retire.next = LeaseRpcResult.answered(
      code: null,
      epoch: 1,
      expiresAtUtc: kst(2027, 1, 14, 11, 30),
    );
    expect(await w.plan.reissue(), (
      level: UiLevel.ok,
      text: X1ScreenTexts.ticketReissued,
    ));
    final X1HeldTicket second = w.plan.held.value!;
    expect(second.ticket.nonce, isNot(held.ticket.nonce));
    expect(second.ticket.ticketId, held.ticket.ticketId);
    expect(stepRows(r), rows);
    await pumpEventQueue();
    expect(seen.last.ticket!.expiresText, '11:30 까지 유효');

    // 404 = 이주 SQL 전 글자 · 티켓 그대로.
    retire.next = const LeaseRpcResult.failed(
      LeaseRpcFailure.badResponse,
      statusCode: 404,
    );
    expect(await w.plan.reissue(), (
      level: UiLevel.blocked,
      text: X1ScreenTexts.rejected(X1PlanStepCodes.retireNotMigrated),
    ));
    expect(w.plan.held.value, same(second));

    // ④ 다시 열었다 — 새 인스턴스 = 메모리 티켓 0 · 카드 = 저널(⑨ 만료) · 칸 그대로.
    final OperatorX1Plan fresh = wire(r).plan;
    expect(fresh.held.value, isNull);
    final X1PlanWizardVm again = await OperatorMigrationRepository(
      r,
      plan: fresh,
    ).watchPlanWizard().first;
    expect(again.ticket!.expiresText, '10:45 까지 유효');
    expect(again.ticket!.ticketSlotId, X1SlotIds.ticketQrDisplay);
  });

  test('⑤ 재료 하나라도 없음 = 4단계 오류 · 진행기 부름 0 · 쓰기 0 · 백업 0', () async {
    final List<(String, OperatorRuntime Function(), bool)> cases =
        <(String, OperatorRuntime Function(), bool)>[
          ('플랫폼 없음', () => runtime(platform: false), true),
          ('금고 없음', () => runtime(withVault: false), true),
          ('TTL 없음', () => runtime(ops: _ops(ttl: null)), true),
          ('TTL 0', () => runtime(ops: _ops(ttl: 0)), true),
          ('4단계 원격 없음', runtime, false),
        ];
    for (final (String why, OperatorRuntime Function() make, bool on)
        in cases) {
      files.close();
      files = openFiles(tempLedgerDir(), clock);
      clock.now = kst(2027, 1, 14, 7, 20);
      backups = 0;
      final OperatorRuntime r = make();
      final ({OperatorArchive archive, OperatorX1Plan plan}) w = wire(
        r,
        remoteOn: on,
      );
      final OperatorSafetyActions a = actions(r, w.plan);
      // 금고 없음 = 일일 아카이브도 아무것도 안 함(R353 ①).
      final String run = await toReconZero(
        r,
        w.archive,
        a,
        archived: r.vault != null,
      );
      final int rows = stepRows(r);
      await expectLater(
        step(a, run, PlanStep.backupChecksum),
        throwsUnsupportedError,
        reason: why,
      );
      expect(stepRows(r), rows, reason: why);
      expect(backups, 0, reason: why);
    }
    expect(retire.calls, isEmpty);
  });

  test('⑥ 슬롯 = 넘김 QR 칸(재료 인스턴스 있을 때만) · 없으면 자리 부재', () {
    final OperatorRuntime r = runtime();
    final OperatorX1Plan p = wire(r).plan;
    final Widget withPlan = operatorX1Slot(r, plan: p)(
      X1SlotIds.ticketQrDisplay,
    );
    expect(withPlan, isA<X1TicketQrField>());
    expect((withPlan as X1TicketQrField).held, same(p.held));
    final Widget none = operatorX1Slot(r)(X1SlotIds.ticketQrDisplay);
    expect(none, isA<SizedBox>());
    expect(none.key, const Key('x1-slot-absent'));
  });
}
