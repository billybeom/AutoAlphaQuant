// 🆕 E16j-b — X1 기기 이전 operator 판(01 §42 · 미결 218 ⓐ ⓑ ⓘ · 212 ②) — 실 SQLite(live 원장) · 엔진 VM · 진행기 · 결과 글자.
//
// 🔴 `run` X1 id 6 — 시작 = D-03 결정 id(`D03-<명령 id>`) · 단계 = 열린 단계만(닫힘 = 오류 · 쓰기 0) · 그만두기 = 엔진 판정 ·
//    비상 시작 · 재발급 · 새 폰 복원 = 오류(막힘 · 지어내지 않는다) · 모의 = `X1_LIVE_ONLY` 글자 · 결과 = `watch` 로 다시 읽힌다.
// 🔴 읽기 = 화면 상태 원장(옛 폰) · live 원장(새 폰 — 없으면 막힘 문장) · 안전 상태 hold = 동결 중만.
// 🆕 E16t3c(R244) — 비상 앞쪽: 시작 = 옛 종이 코드(슬롯 칸 · 한 번 쓰고 비움) + 새 카드 → 기기 행 → `lease_revoke`(MockClient · 실 호출 0) →
//    sim 회수 행(결정 id `X1EMG-`) → 화면 = 펜싱 · 재발급 6행 · 재발급 = 값 → 지문만 · 이 폰 금고 옛 지문 = KEY_REUSED · live 있음 = 시작 0.
// 🆕 D9g2(R361 GH2 ~ GH6 · 미결 428) — 옛 지문 = 회수 앞 금고 스냅숏(표식 폴더 · 결정 id · 지문만): 회수 뒤 이은 GitHub 토큰 = 받음 ·
//    회수 앞 토큰 = KEY_REUSED(금고가 덮여도) · 표식 폴더 없음 = 지금 금고 · 못 씀 · 금고 못 읽음 = 회수 0 · 다시 시작 = 덮지 않음.
// 🆕 D9g3(R364 DG5 ~ DG10 · 미결 429 · 322 · 430) — 손상 live = 던지지 않음(화면 · 시작 = 문 닫힘이면 회수 0) · 손상 아닌 거부 = X1_LIVE_REFUSED ·
//    마지막 비상 회수 판의 RESTORED = 문 → live → 조립 → 430 금고 확인(망 0) → 원격 → 복원 몸통(갈아 끼움) · 자리 비움 · 접수 = 깨어남 알림 한 번.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:math';
import 'dart:typed_data' show Uint8List;

import 'package:app_operator_android/app/operator_migration.dart';
import 'package:app_operator_android/app/operator_pledge.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_safety.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/secret_handoff.dart'
    show X1SecretDraftSource;
import 'package:core_engine/core_engine.dart'
    show
        BackupManifest,
        BiometricOutcome,
        LedgerOpenKind,
        MigrationKind,
        OperationsConfig,
        ReissueItem,
        SecretId,
        RecoveryStep,
        SecretVaultError,
        TrustedClock,
        X1EmergencyRestoreCodes,
        X1ScreenTexts,
        kX1D03Card,
        kX1EmergencyRestoreOpen,
        kX1EmergencyRevokeKind,
        kX1ReissueRecordKind,
        secretFingerprint;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        GithubArchiveRepoFile,
        LedgerOpenRefusal,
        SqliteRecoveryJournal,
        SqliteX1EmergencyRestorer,
        SqliteX1EmergencyStore,
        SupabaseAuth,
        SupabaseLeaseRpc,
        SupabaseX1Emergency,
        X1EmergencyRecord,
        X1EmergencyRestoreResult;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database, SqliteException, sqlite3;

import '../engine/support.dart';

/// 🆕 D9g3(R364) — 원격 원천 자리(복원 몸통을 갈아 끼우므로 읽히면 안 된다).
class _NoRemote implements ArchiveRemote {
  @override
  Future<Uint8List?> read(String path) => throw StateError('읽으면 안 된다');
  @override
  Future<List<String>> list(String dir) => throw StateError('읽으면 안 된다');
  @override
  Future<void> commit(
    Map<String, Uint8List> files, {
    required String message,
  }) => throw StateError('쓰면 안 된다');
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

const String _dev = 'dev-op-1';

/// 🆕 E16t3c — 슬롯 칸 대신(값 = 이 객체에만 · 비우기를 센다).
class _Draft implements X1SecretDraftSource {
  _Draft(this.value);
  String? value;
  int clears = 0;
  @override
  String? current() => value;
  @override
  void clear() {
    clears++;
    value = null;
  }
}

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late _Trusted trusted;
  setUp(() {
    clock = FakeClock(kst(2027, 2, 10, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    trusted = _Trusted(DateTime.utc(2027, 2, 10, 1));
  });
  tearDown(() => files.close());

  FeatureFlags flags(RunMode mode) => FeatureFlags(
    satelliteEnabled: false,
    webViewerEnabled: false,
    calendarEnabled: false,
    runMode: mode,
    operatingMode: OperatingMode.autoTrade,
    configHash: 'cfg',
  );

  Database live() {
    final Database db = files.openLive();
    db.execute(
      "INSERT OR IGNORE INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', 2, 'u0')",
    );
    // 🆕 D9e2(R340) — 실전 개시 결정(계획 이전 시작 = 그 판 지문을 D-03 확인 결정 행에 붙인다 · 없음 = OPS_CONFIG_NO_OPENING).
    db.execute(
      'INSERT OR IGNORE INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, config_hash) '
      "VALUES ('open-1', '2027-02-01T00:00:00.000Z', '2027-02-01', 'LIVE', 'MANUAL', 'P0S', '실전 개시', ?, 'cfg')",
      <Object?>[DecisionReasonCodes.openingBalance],
    );
    return db;
  }

  OperatorRuntime rt({bool liveView = true, String? device = _dev}) {
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      trusted: trusted,
      deviceId: device,
    );
    r.view.value = liveView
        ? OperatorView(db: live(), flags: flags(RunMode.live))
        : OperatorView(db: files.sim, flags: flags(RunMode.simInternal));
    return r;
  }

  OperatorSafetyActions actions(OperatorRuntime r) =>
      OperatorSafetyActions(r, random: Random(7));

  Future<T> first<T>(Stream<T> s) => s.first;

  String runId(Database db) =>
      db.select('SELECT run_id FROM migration_run').single['run_id'] as String;

  test('🔴 시작 전 = 엔진 VM(D-03 · 시작) · 시작 = D-03 결정 id · epoch · 결과 글자 · watch 같은 결과 · 화면이 9행으로', () async {
    final OperatorRuntime r = rt();
    final OperatorMigrationRepository repo = OperatorMigrationRepository(r);
    final X1PlanWizardVm before = await first(repo.watchPlanWizard());
    expect(before.d03Card, kX1D03Card);
    expect(before.startAction?.id, SafetyActionId.x1PlanStart);

    // 🆕 리뷰 3차 H1(R261) — 이전 시작 = 표시 hold(`MIGRATION_IN_PROGRESS`) 전이 → 엔진 깨어남 한 번(FGS).
    int wakes = 0;
    r.attachWake(() async => wakes++);
    final OperatorSafetyActions a = actions(r);
    final SafetyActionResult res = await a.run(
      before.startAction!.id,
      args: before.startAction!.args,
    );
    expect((res.level, res.reasonCode), (UiLevel.ok, null));
    expect(wakes, 1);
    expect(res.headline, X1ScreenTexts.accepted(SafetyActionId.x1PlanStart));
    expect(await a.watch(res.actionRunId).first, res);
    final Database db = r.view.value!.db;
    final row = db
        .select(
          'SELECT decision_id, operator_epoch, device_id FROM migration_run',
        )
        .single;
    expect((row['decision_id'] as String).startsWith('D03-'), isTrue);
    expect(row['operator_epoch'], 2);
    expect(row['device_id'], _dev);

    final X1PlanWizardVm after = await first(repo.watchPlanWizard());
    expect(after.rows, hasLength(9));
    expect(after.rows.first.actions.first.args['run_id'], runId(db));
  });

  test(
    '🔴 동결 = 창 열림 · hold · 미체결 막힘 = 다시 가능 글자 · 그만두기 = 창 닫힘 · hold 꺼짐',
    () async {
      final OperatorRuntime r = rt();
      final OperatorSafetyActions a = actions(r);
      await a.run(SafetyActionId.x1PlanStart);
      final Database db = r.view.value!.db;
      final String id = runId(db);
      final SafetyActionResult f = await a.run(
        SafetyActionId.x1PlanStep,
        args: <String, String>{'run_id': id, 'step': 'FREEZE'},
      );
      expect(f.reasonCode, isNull);
      expect(
        db.select('SELECT event FROM maintenance_window').single['event'],
        'OPENED',
      );
      expect(OperatorSafetyRepository(r).state().holds, <String>[
        SafetyHoldCodes.migrationInProgress,
      ]);

      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('i1', 'k1', 'x', "
        "'2027-02-10', 'KR', 'pension', 'P0S_B', 'B@2027-02-10', '133690', 'BUY', 'LIMIT', 1, 'SUBMITTED', 'c', 'x', 'LIVE')",
      );
      final SafetyActionResult blocked = await a.run(
        SafetyActionId.x1PlanStep,
        args: <String, String>{'run_id': id, 'step': 'ORDERS_CLEARED'},
      );
      expect(
        (blocked.level, blocked.reasonCode, blocked.retryable),
        (UiLevel.blocked, X1StepBlockCodes.openOrders, true),
      );
      final SafetyActionResult ab = await a.run(
        SafetyActionId.x1PlanAbort,
        args: <String, String>{'run_id': id, 'step': 'ORDERS_CLEARED'},
      );
      expect(ab.reasonCode, isNull);
      expect(ab.headline, X1ScreenTexts.accepted(SafetyActionId.x1PlanAbort));
      expect(
        db
            .select(
              "SELECT COUNT(*) AS n FROM maintenance_window WHERE event = 'CLOSED'",
            )
            .single['n'],
        1,
      );
      expect(OperatorSafetyRepository(r).state().holds, isEmpty);
    },
  );

  test(
    '🔴 닫힌 단계 · 비상 · 재발급 · 새 폰 복원 = 오류(쓰기 0) · args 없음 = ArgumentError',
    () async {
      final OperatorRuntime r = rt();
      final OperatorSafetyActions a = actions(r);
      await a.run(SafetyActionId.x1PlanStart);
      final Database db = r.view.value!.db;
      final String id = runId(db);
      for (final String s in <String>[
        'FREEZE',
        'ORDERS_CLEARED',
        'RECON_ZERO',
      ]) {
        expect(
          (await a.run(
            SafetyActionId.x1PlanStep,
            args: <String, String>{'run_id': id, 'step': s},
          )).reasonCode,
          isNull,
          reason: s,
        );
      }
      final int steps =
          db.select('SELECT COUNT(*) AS n FROM migration_step').single['n']
              as int;
      await expectLater(
        a.run(
          SafetyActionId.x1PlanStep,
          args: <String, String>{'run_id': id, 'step': 'BACKUP_CHECKSUM'},
        ),
        throwsUnsupportedError,
      );
      await expectLater(
        a.run(SafetyActionId.x1EmergencyStart),
        throwsUnsupportedError,
      );
      // 🆕 E16t3c — 재발급 = 회수 판이 아니면 엔진 거부(쓰기 0) · 비상 시작 = 조립 없음(기기 id · Supabase) = 오류.
      expect(
        (await a.run(
          SafetyActionId.x1ReissueRecord,
          args: <String, String>{'run_id': id, 'item': 'KIS_APP_KEY'},
        )).reasonCode,
        X1FencingResultCodes.notStarted,
      );
      await expectLater(
        a.run(
          SafetyActionId.x1RecoveryStep,
          args: <String, String>{'run_id': id, 'step': 'RESTORED'},
        ),
        throwsUnsupportedError,
      );
      await expectLater(
        a.run(SafetyActionId.x1PlanStep, args: const <String, String>{}),
        throwsArgumentError,
      );
      expect(
        db.select('SELECT COUNT(*) AS n FROM migration_step').single['n'],
        steps,
      );
      final SafetyActionResult past = await a.run(
        SafetyActionId.x1PlanAbort,
        args: <String, String>{'run_id': id, 'step': 'DEMOTED'},
      );
      expect(past.reasonCode, X1JournalResultCodes.pastNoReturn);
    },
  );

  test('모의 화면 = 엔진 X1_LIVE_ONLY(VM · 시작 결과) · 쓰기 0', () async {
    final OperatorRuntime r = rt(liveView: false);
    int wakes = 0;
    r.attachWake(() async => wakes++);
    final X1PlanWizardVm vm = await first(
      OperatorMigrationRepository(r).watchPlanWizard(),
    );
    expect(vm.reasonCode, X1StartResultCodes.liveOnly);
    final SafetyActionResult res = await actions(r)
        .run(SafetyActionId.x1PlanStart);
    expect(
      (res.level, res.reasonCode),
      (UiLevel.info, X1StartResultCodes.liveOnly),
    );
    expect(wakes, 0, reason: '🆕 R261 — 거부 = 깨어남 0');
    expect(
      files.sim.select('SELECT COUNT(*) AS n FROM migration_run').single['n'],
      0,
    );
  });

  test('새 폰 — live 원장 없음 · 복구 없음 = 갈래별 막힘 문장 · 동작 0', () async {
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      trusted: trusted,
      deviceId: 'dev-new',
    );
    final OperatorMigrationRepository repo = OperatorMigrationRepository(r);
    final X1RecoveryVm p = await first(repo.watchPlanRecovery());
    final X1RecoveryVm e = await first(repo.watchEmergencyRecovery());
    expect(p.headline, X1ScreenTexts.planBlocked);
    expect(e.headline, X1ScreenTexts.emergencyBlocked);
    for (final X1RecoveryVm vm in <X1RecoveryVm>[p, e]) {
      expect(vm.startAction, isNull);
      expect(vm.steps, isEmpty);
    }
    live();
    expect(
      (await first(repo.watchPlanRecovery())).noticeText,
      X1ScreenTexts.planBlockedNotice,
    );
  });

  test('기기 id 없음 = 막힘 VM · 동작 = StateError', () async {
    final OperatorRuntime r = rt(device: null);
    final X1PlanWizardVm vm = await first(
      OperatorMigrationRepository(r).watchPlanWizard(),
    );
    expect(vm.headline, X1ScreenTexts.noDevice);
    await expectLater(
      actions(r).run(SafetyActionId.x1PlanStart),
      throwsStateError,
    );
  });

  test(
    'X1 밖 id 는 그대로(규칙 변경 취소 args 없음 = ArgumentError) · X1 id 6 집합',
    () async {
      expect(kX1ActionIds, hasLength(6));
      await expectLater(
        actions(rt()).run(SafetyActionId.ruleChangeCancel),
        throwsArgumentError,
      );
      unawaited(Future<void>.value());
    },
  );

  test('🆕 미결 243 ⓑ(R276 · K350) — X1 복구 생체 단계 = 대화상자 «이 폰에서 운영 이어받기» · 할 수 없음 = BIOMETRIC_UNAVAILABLE', () async {
    live();
    final List<BiometricPurpose> asked = <BiometricPurpose>[];
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      trusted: trusted,
      deviceId: _dev,
      operations: OperationsConfig.fromJson(<String, Object?>{
        'migration': <String, Object?>{
          'observation_trading_days': <String, Object?>{
            'plan': 5,
            'emergency': 10,
          },
        },
      }),
      biometricSign: (BiometricPurpose p) async {
        asked.add(p);
        return BiometricOutcome.unavailable;
      },
    );
    final SafetyActionResult res = await actions(r).run(
      SafetyActionId.x1RecoveryStep,
      args: <String, String>{'step': 'BIOMETRIC_CONFIRMED'},
    );
    expect(res.reasonCode, SettingsResultCodes.biometricUnavailable);
    expect(asked, <BiometricPurpose>[BiometricPurpose.x1Migration]);
  });

  test('🆕 R308(01 §8 362 ⓑ) — 재발급 옛 지문 칸 = KIS 앱키 넷 · 감시 핑 키 · GitHub o_08 토큰 · 나머지 0', () {
    expect(
      <String, List<String>>{
        for (final ReissueItem i in ReissueItem.values)
          i.wire: <String>[
            for (final SecretId s in x1PriorSecretIdsOf(i)) s.value,
          ],
      },
      <String, List<String>>{
        'KIS_APP_KEY': <String>[
          'kis.paper.app_key',
          'kis.live.app_key',
          'kis.isa.app_key',
          'kis.pension.app_key', // 🆕 R387
        ],
        'MESSENGER_TOKEN': <String>[],
        'WATCHDOG_PING_KEY': <String>['healthchecks.ping_key'],
        'GITHUB_PAT': <String>['github.archive_token'],
        'SUPABASE_SESSION': <String>[],
        'GOOGLE_ACCESS': <String>[],
      },
    );
  });

  test('🆕 R361 GH5 — 스냅숏 읽기: 표식 폴더 없음 · 파일 없음 · 다른 판 · 꼴 틀림 = null · 같은 판 = 항목 → 지문', () {
    final String m = tempLedgerDir().path;
    expect(x1EmergencyPriorOf(null, 'X1EMG-a'), isNull);
    expect(x1EmergencyPriorOf(m, 'X1EMG-a'), isNull);
    writeX1EmergencyPrior(
      m,
      decisionId: 'X1EMG-a',
      prior: <ReissueItem, Set<String>>{
        ReissueItem.githubPat: <String>{'89abcdef', '0123abcd'},
        ReissueItem.kisAppKey: <String>{},
      },
    );
    expect(
      jsonDecode(File('$m/$kX1EmergencyPriorFile').readAsStringSync()),
      <String, Object?>{
        'decision_id': 'X1EMG-a',
        'prior': <String, Object?>{
          'GITHUB_PAT': <String>['0123abcd', '89abcdef'],
          'KIS_APP_KEY': <String>[],
        },
      },
    );
    expect(x1EmergencyPriorOf(m, 'X1EMG-a'), <ReissueItem, Set<String>>{
      ReissueItem.githubPat: <String>{'0123abcd', '89abcdef'},
      ReissueItem.kisAppKey: <String>{},
    });
    expect(x1EmergencyPriorOf(m, 'X1EMG-b'), isNull);
    for (final String bad in <String>[
      '{',
      '[]',
      '{"decision_id":"X1EMG-a"}',
      '{"decision_id":"X1EMG-a","prior":{"NOPE":[]}}',
      '{"decision_id":"X1EMG-a","prior":{"GITHUB_PAT":["XYZ"]}}',
      '{"decision_id":"X1EMG-a","prior":{"GITHUB_PAT":"0123abcd"}}',
    ]) {
      File('$m/$kX1EmergencyPriorFile').writeAsStringSync(bad);
      expect(x1EmergencyPriorOf(m, 'X1EMG-a'), isNull, reason: bad);
    }
  });

  group('🆕 E16t3c 비상 앞쪽', () {
    final String url = 'https://${'q' * 12}${'7' * 8}.supabase.co';
    final String pub = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';
    final String oldKis = 'PS${'k' * 34}';

    // 🆕 D9g2(R361) — [markers] = 표식 폴더(원장 묶음을 그 폴더로 다시 연다 · 스냅숏 자리) · [github] = 회수 앞 금고 GitHub 토큰.
    ({OperatorRuntime rt, SupabaseX1Emergency flow, List<http.Request> calls})
    rig({
      String? markers,
      String? github,
      OperationsConfig? ops,
      GithubArchiveRepoFile? repo,
    }) {
      if (markers != null) {
        files.close();
        files = LedgerFiles.open(
          tempLedgerDir().path,
          clock: clock,
          markerDirectory: markers,
        );
      }
      final List<http.Request> calls = <http.Request>[];
      final MemorySecretVault vault = MemorySecretVault(<String, String>{
        'supabase.project_url': url,
        'supabase.publishable_key': pub,
        'supabase.refresh_token': 'ref-${'R' * 10}-0',
        'kis.live.app_key': oldKis,
        'github.archive_token': ?github,
      });
      final http.Client net = MockClient((http.Request r) async {
        calls.add(r);
        if (r.url.path.startsWith('/auth/')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'access_token': 'acc-${'A' * 10}',
              'expires_in': 3600,
              'refresh_token': 'ref-${'R' * 10}-1',
              'user': <String, Object?>{
                'id': '11111111-2222-4333-8444-555555555555',
              },
            }),
            200,
          );
        }
        if (r.url.path == '/rest/v1/app_device') return http.Response('', 201);
        return http.Response(
          jsonEncode(<Map<String, Object?>>[
            <String, Object?>{
              'code': null,
              'epoch': 3,
              'expires_at': '2027-02-10T01:00:00+00:00',
            },
          ]),
          200,
        );
      });
      final SupabaseLeaseRpc rpc = SupabaseLeaseRpc(
        net,
        vault,
        SupabaseAuth(net, vault, clock: clock),
      );
      final SupabaseX1Emergency flow = SupabaseX1Emergency(
        rpc,
        files.sim,
        deviceId: 'dev-new',
        clock: clock,
        random: Random(3),
      );
      final OperatorRuntime r = OperatorRuntime(
        files: files,
        clock: clock,
        trusted: trusted,
        deviceId: 'dev-new',
        vault: vault,
        x1Emergency: flow,
        operations: ops,
        githubArchiveRepo: repo,
      );
      return (rt: r, flow: flow, calls: calls);
    }

    String newCode(SupabaseX1Emergency f) => f
        .cardLines()
        .firstWhere((String l) => l.startsWith('복구 코드: '))
        .substring('복구 코드: '.length);

    test('🔴 시작 = 옛 코드(한 번 · 비움) + 새 카드 → revoke → 회수 행 → 펜싱 · 재발급 6행 · 재발급 = 지문만 · 이 폰 옛 지문 = KEY_REUSED', () async {
      final ({
        OperatorRuntime rt,
        SupabaseX1Emergency flow,
        List<http.Request> calls,
      })
      g = rig(markers: tempLedgerDir().path);
      final OperatorMigrationRepository repo = OperatorMigrationRepository(
        g.rt,
      );
      final X1RecoveryVm start = await first(repo.watchEmergencyRecovery());
      expect(start.startAction?.id, SafetyActionId.x1EmergencyStart);
      expect(start.recoveryCodeSlotId, X1SlotIds.recoveryCode);

      final OperatorSafetyActions a = actions(g.rt);
      // 새 카드 확인 전 = 엔진 거부 · 옛 코드 칸은 그래도 비운다 · 망 0.
      final _Draft old = _Draft('ABCD-EFGH-JKLM-NPQR-STUV');
      g.rt.secrets.attachX1RecoveryCode(old);
      expect(
        (await a.run(start.startAction!.id)).reasonCode,
        LeaseRpcResultCodes.recoveryCodeRequired,
      );
      expect(old.clears, 1);
      expect(g.calls, isEmpty);

      g.flow.confirmCard(newCode(g.flow));
      old.value = 'ABCD-EFGH-JKLM-NPQR-STUV';
      final SafetyActionResult ok = await a.run(start.startAction!.id);
      expect((ok.level, ok.reasonCode), (UiLevel.ok, null));
      expect(
        ok.headline,
        X1ScreenTexts.accepted(SafetyActionId.x1EmergencyStart),
      );
      expect(old.value, isNull);
      final Map<String, Object?> body = jsonDecode(
        g.calls
            .firstWhere(
              (http.Request r) => r.url.path.endsWith('/lease_revoke'),
            )
            .body,
      ) as Map<String, Object?>;
      expect(body['p_recovery_code'], 'ABCD-EFGH-JKLM-NPQR-STUV');
      expect(body['p_device_id'], 'dev-new');
      final row = files.sim.select(
        'SELECT command_id, decision_id, lease_epoch FROM command_inbox WHERE kind = ?',
        <Object?>[kX1EmergencyRevokeKind],
      ).single;
      expect((row['decision_id'] as String).startsWith('X1EMG-'), isTrue);
      expect(row['lease_epoch'], 3);
      final String runId = row['command_id'] as String;

      final X1RecoveryVm fencing = await first(repo.watchEmergencyRecovery());
      expect(fencing.startAction, isNull);
      expect(fencing.fencing, isNotNull);
      expect(fencing.reissue, hasLength(6));
      final X1ReissueRow kis = fencing.reissue.first;
      expect(kis.reissueSlotId, X1SlotIds.reissueSecret);
      final SafetyActionCall record = kis.recordAction!;
      expect(record.args, <String, String>{
        'run_id': runId,
        'item': 'KIS_APP_KEY',
      });

      // 🆕 R367(439) — 기록 = 금고의 지금 값: 회수 앞 옛 앱키 그대로 = KEY_REUSED · 행 0.
      final SecretId kisId = SecretId('kis.live.app_key');
      expect(
        (await a.run(record.id, args: record.args)).reasonCode,
        X1ReissueResultCodes.keyReused,
      );
      // 금고 칸 비어 있음 = 지문 필요.
      await g.rt.vault!.delete(kisId);
      expect(
        (await a.run(record.id, args: record.args)).reasonCode,
        X1ReissueResultCodes.fingerprintRequired,
      );
      // 새 값이 금고에 있음 = 받음 · 지문만.
      final String fresh = 'PS${'n' * 34}';
      await g.rt.vault!.write(kisId, fresh);
      expect((await a.run(record.id, args: record.args)).reasonCode, isNull);
      final List<Map<String, Object?>> rows = <Map<String, Object?>>[
        for (final r in files.sim.select(
          'SELECT command_id, payload_digest FROM command_inbox WHERE kind = ?',
          <Object?>[kX1ReissueRecordKind],
        ))
          Map<String, Object?>.of(r),
      ];
      expect(rows.single['command_id'], '$runId:KIS_APP_KEY');
      expect(rows.single['payload_digest'], secretFingerprint(fresh));
      final String dump = jsonEncode(<Object?>[
        for (final r in files.sim.select('SELECT * FROM command_inbox'))
          Map<String, Object?>.of(r),
      ]);
      expect(dump, isNot(contains(fresh)));
      expect(dump, isNot(contains('ABCDEFGHJKLMNPQRSTUV')));
      // 확인만 항목(금고를 보지 않는다) · 신뢰 시각 모름 = 거부.
      trusted.at = null;
      expect(
        (await a.run(
          SafetyActionId.x1ReissueRecord,
          args: <String, String>{'run_id': runId, 'item': 'SUPABASE_SESSION'},
        )).reasonCode,
        SafetyCommonResultCodes.trustedTimeUnknown,
      );
      trusted.at = DateTime.utc(2027, 2, 10, 1);
      expect(
        (await a.run(
          SafetyActionId.x1ReissueRecord,
          args: <String, String>{'run_id': runId, 'item': 'SUPABASE_SESSION'},
        )).reasonCode,
        isNull,
      );
      final X1RecoveryVm after = await first(repo.watchEmergencyRecovery());
      expect(
        after.reissue
            .where((X1ReissueRow r) => r.recordAction != null)
            .map((X1ReissueRow r) => r.code),
        <String>['WATCHDOG_PING_KEY'],
      );
      await expectLater(
        a.run(
          SafetyActionId.x1ReissueRecord,
          args: const <String, String>{'run_id': 'x', 'item': 'NOPE'},
        ),
        throwsArgumentError,
      );
    });

    test(
      '🔴 live 원장 있음 = 시작 0(X1_LIVE_EXISTS · 옛 코드 비움 · 망 0) · 화면 = 시작 없음',
      () async {
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig();
        live();
        final X1RecoveryVm vm = await first(
          OperatorMigrationRepository(g.rt).watchEmergencyRecovery(),
        );
        expect(vm.reasonCode, X1RestoreResultCodes.liveExists);
        expect(vm.startAction, isNull);
        g.flow.confirmCard(newCode(g.flow));
        final _Draft old = _Draft('ABCD-EFGH-JKLM-NPQR-STUV');
        g.rt.secrets.attachX1RecoveryCode(old);
        expect(
          (await actions(g.rt).run(SafetyActionId.x1EmergencyStart)).reasonCode,
          X1RestoreResultCodes.liveExists,
        );
        expect(old.value, isNull);
        expect(g.calls, isEmpty);
      },
    );

    group('🆕 D9g2(R361 GH2 ~ GH6 · 미결 428) 옛 지문 = 회수 앞 금고 스냅숏', () {
      // 🔴 시험 값 = 이어 붙인 합성 글자(실토큰 꼴 0).
      final String t0 = 'tok-before-${'o' * 16}';
      final String t1 = 'tok-after-${'n' * 16}';
      final String t2 = 'tok-third-${'z' * 16}';

      MemorySecretVault vaultOf(OperatorRuntime r) =>
          r.vault! as MemorySecretVault;

      Future<String> start(
        ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g,
      ) async {
        g.flow.confirmCard(newCode(g.flow));
        g.rt.secrets.attachX1RecoveryCode(_Draft('ABCD-EFGH-JKLM-NPQR-STUV'));
        final SafetyActionResult ok = await actions(g.rt)
            .run(SafetyActionId.x1EmergencyStart);
        expect((ok.level, ok.reasonCode), (UiLevel.ok, null));
        return files.sim.select(
              'SELECT command_id FROM command_inbox WHERE kind = ?',
              <Object?>[kX1EmergencyRevokeKind],
            ).single['command_id']
            as String;
      }

      Future<String?> reissue(
        OperatorRuntime r,
        String runId,
        String value,
      ) async {
        await vaultOf(r).write(SecretId('github.archive_token'), value);
        return (await actions(r).run(
          SafetyActionId.x1ReissueRecord,
          args: <String, String>{'run_id': runId, 'item': 'GITHUB_PAT'},
        )).reasonCode;
      }

      Iterable<http.Request> revokes(List<http.Request> calls) =>
          calls.where((http.Request q) => q.url.path.endsWith('/lease_revoke'));

      test('🔴 새 폰 — 회수 뒤 이은 GitHub 토큰(307) = 새 값으로 받는다 · 스냅숏 = 회수 행 결정 id + 회수 앞 지문(값 0) · 다시 시작 = 덮지 않음', () async {
        final String markers = tempLedgerDir().path;
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig(markers: markers);
        final String runId = await start(g);
        final File f = File('$markers/$kX1EmergencyPriorFile');
        final String text = f.readAsStringSync();
        final Map<String, Object?> j = jsonDecode(text) as Map<String, Object?>;
        expect(
          j['decision_id'],
          files.sim.select(
            'SELECT decision_id FROM command_inbox WHERE kind = ?',
            <Object?>[kX1EmergencyRevokeKind],
          ).single['decision_id'],
        );
        expect(j['prior'], <String, Object?>{
          'KIS_APP_KEY': <String>[secretFingerprint(oldKis)],
          'WATCHDOG_PING_KEY': <String>[],
          'GITHUB_PAT': <String>[],
        });
        expect(text, isNot(contains(oldKis)));
        expect(File('${f.path}.tmp').existsSync(), isFalse);

        // 307 입구 = 복원 앞에 토큰을 금고에 잇는다(회수 뒤) → 같은 값 = 새 값(🔴 앞 = 늘 KEY_REUSED · 미결 428).
        await vaultOf(g.rt).write(SecretId('github.archive_token'), t1);
        expect(await reissue(g.rt, runId, t1), isNull);
        expect(
          files.sim.select(
            'SELECT payload_digest FROM command_inbox WHERE command_id = ?',
            <Object?>['$runId:GITHUB_PAT'],
          ).single['payload_digest'],
          secretFingerprint(t1),
        );
        // 회수 앞 금고의 KIS 옛 앱키 = 그대로 KEY_REUSED(한 규칙 GH4).
        expect(
          (await actions(g.rt).run(
            SafetyActionId.x1ReissueRecord,
            args: <String, String>{'run_id': runId, 'item': 'KIS_APP_KEY'},
          )).reasonCode,
          X1ReissueResultCodes.keyReused,
        );

        // 회수 판이 있으면 다시 시작 = X1_RUN_EXISTS · 스냅숏은 그대로.
        g.rt.secrets.attachX1RecoveryCode(_Draft('ABCD-EFGH-JKLM-NPQR-STUV'));
        expect(
          (await actions(g.rt).run(SafetyActionId.x1EmergencyStart)).reasonCode,
          X1JournalResultCodes.runExists,
        );
        expect(f.readAsStringSync(), text);
      });

      test('🔴 회수 앞부터 있던 토큰 = KEY_REUSED — 같은 폰이 o_08 로 새 토큰을 다시 이어 금고가 덮여도 옛 토큰은 스냅숏이 잡는다 · 새 토큰 = 받음', () async {
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig(markers: tempLedgerDir().path, github: t0);
        final String runId = await start(g);
        await vaultOf(g.rt).write(SecretId('github.archive_token'), t1);
        // 옛 토큰을 도로 넣음 = 스냅숏이 잡는다.
        expect(await reissue(g.rt, runId, t0), X1ReissueResultCodes.keyReused);
        expect(await reissue(g.rt, runId, t1), isNull);
      });

      test('표식 폴더 없음 = 스냅숏 0 · 옛 지문 = 지금 금고(GH5) → 금고에 있는 값은 늘 KEY_REUSED(R367 — 재발급 칸이 스냅숏을 먼저 둔다)', () async {
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig();
        final String runId = await start(g);
        for (final String t in <String>[t1, t2]) {
          expect(await reissue(g.rt, runId, t), X1ReissueResultCodes.keyReused);
        }
      });

      test(
        '🔴 스냅숏을 못 씀 · 금고 못 읽음 = 던진다 · 회수 부름 0 · 회수 행 0 · 옛 코드 칸 비움',
        () async {
          final String markers = tempLedgerDir().path;
          // tmp 자리에 폴더 → 쓰기 실패.
          Directory('$markers/$kX1EmergencyPriorFile.tmp').createSync();
          final ({
            OperatorRuntime rt,
            SupabaseX1Emergency flow,
            List<http.Request> calls,
          })
          g = rig(markers: markers);
          g.flow.confirmCard(newCode(g.flow));
          final _Draft old = _Draft('ABCD-EFGH-JKLM-NPQR-STUV');
          g.rt.secrets.attachX1RecoveryCode(old);
          await expectLater(
            actions(g.rt).run(SafetyActionId.x1EmergencyStart),
            throwsA(isA<FileSystemException>()),
          );
          expect(old.value, isNull);
          expect(revokes(g.calls), isEmpty);
          expect(
            files.sim.select(
              'SELECT 1 FROM command_inbox WHERE kind = ?',
              <Object?>[kX1EmergencyRevokeKind],
            ),
            isEmpty,
          );
          expect(File('$markers/$kX1EmergencyPriorFile').existsSync(), isFalse);

          Directory('$markers/$kX1EmergencyPriorFile.tmp').deleteSync();
          vaultOf(g.rt).failReadsOf.add('github.archive_token');
          g.rt.secrets.attachX1RecoveryCode(_Draft('ABCD-EFGH-JKLM-NPQR-STUV'));
          await expectLater(
            actions(g.rt).run(SafetyActionId.x1EmergencyStart),
            throwsA(isA<SecretVaultError>()),
          );
          expect(revokes(g.calls), isEmpty);
          expect(File('$markers/$kX1EmergencyPriorFile').existsSync(), isFalse);
        },
      );
    });

    group('🆕 D9g3(R364) 비상 복원 조립 · 손상 live', () {
      const String rec = 'rec-2027-02-10-1';
      final OperationsConfig ops = OperationsConfig.fromJson(<String, Object?>{
        'migration': <String, Object?>{'fencing_margin_minutes': 10},
      });
      final Map<String, String> restored = <String, String>{
        'run_id': rec,
        'step': RecoveryStep.restored.wire,
      };

      /// live 를 만든 뒤 [spoil] 로 망가뜨리고 같은 폴더를 다시 연다(손상 = SQLite 파일이 아님 · 거부 = 낮은 판).
      void spoilLive(void Function(File f) spoil) {
        live();
        final String dir = files.directory;
        files.close();
        spoil(File('$dir/${LedgerFile.live.fileName}'));
        files = LedgerFiles.open(dir, clock: clock);
      }

      void damage() => spoilLive(
        (File f) =>
            f.writeAsBytesSync(List<int>.filled(8192, 0x5a), flush: true),
      );

      void refuse() => spoilLive((File f) {
        final Database db = sqlite3.open(f.path);
        try {
          db.execute('UPDATE schema_version SET version = 0');
        } finally {
          db.close();
        }
      });

      int revokeRows() => files.sim.select(
        'SELECT 1 FROM command_inbox WHERE kind = ?',
        <Object?>[kX1EmergencyRevokeKind],
      ).length;

      /// 비상 회수 행 하나.
      void recordRun() => SqliteX1EmergencyStore(files.sim).recordRevoked(
        runId: rec,
        decisionId: 'X1EMG-1',
        operatorEpoch: 3,
        revokedAtUtc: DateTime.utc(2027, 2, 9),
        newCodeHash: 'sha256:${'a' * 32}:${'b' * 64}',
      );

      /// 비상 회수 행 + 재발급 KIS 새 지문 [kis].
      void recordRunWithKis(String kis) {
        recordRun();
        expect(
          SqliteX1EmergencyStore(files.sim).recordReissue(
            runId: rec,
            item: ReissueItem.kisAppKey,
            fingerprint: kis,
            priorFingerprints: const <String>{},
            trustedNowUtc: DateTime.utc(2027, 2, 10),
          ),
          isNull,
        );
      }

      test('🔴 손상 live = 화면이 던지지 않는다 · 문 닫힘 = X1_EMERGENCY_RESTORE_CLOSED · 시작 0 · 시작 동작 = 회수 0 · 망 0', () async {
        damage();
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig();
        final X1RecoveryVm vm = await first(
          OperatorMigrationRepository(g.rt).watchEmergencyRecovery(),
        );
        expect(vm.reasonCode, X1EmergencyRestoreCodes.closed);
        expect(vm.headline, X1ScreenTexts.emergencyRestoreBlocked);
        expect(vm.startAction, isNull);
        g.flow.confirmCard(newCode(g.flow));
        final _Draft old = _Draft('ABCD-EFGH-JKLM-NPQR-STUV');
        g.rt.secrets.attachX1RecoveryCode(old);
        expect(
          (await actions(g.rt).run(SafetyActionId.x1EmergencyStart)).reasonCode,
          X1EmergencyRestoreCodes.closed,
        );
        expect(old.value, isNull);
        expect(g.calls, isEmpty);
        expect(revokeRows(), 0);
      });

      test('🔴 R367 — 문 기본값 = core 닫힘 상수(읽기 · 동작) · 손상 live · 문 열림 = 화면이 시작 · 복구 코드 칸을 준다', () async {
        expect(kX1EmergencyRestoreOpen, isFalse);
        damage();
        final OperatorRuntime r = rig(ops: ops).rt;
        expect(
          OperatorMigrationRepository(r).emergencyRestoreOpen,
          kX1EmergencyRestoreOpen,
        );
        final X1RecoveryVm vm = await first(
          OperatorMigrationRepository(
            r,
            emergencyRestoreOpen: true,
          ).watchEmergencyRecovery(),
        );
        expect(vm.startAction?.id, SafetyActionId.x1EmergencyStart);
        expect(vm.recoveryCodeSlotId, X1SlotIds.recoveryCode);
      });

      test('🔴 R367 — 셸 배선: 문 한 원천을 화면 읽기 · 안전 동작이 같이 본다(운영 = 닫힘 · 갈아 끼움 = 열림) · 손상 live 시작', () async {
        damage();
        for (final (bool open, List<Override> door) in <(bool, List<Override>)>[
          (false, const <Override>[]),
          (
            true,
            <Override>[operatorX1EmergencyDoorProvider.overrideWithValue(true)],
          ),
        ]) {
          final ({
            OperatorRuntime rt,
            SupabaseX1Emergency flow,
            List<http.Request> calls,
          })
          g = rig();
          final ProviderContainer c = ProviderContainer(
            overrides: <Override>[...operatorShellOverrides(g.rt), ...door],
          );
          addTearDown(c.dispose);
          expect(c.read(operatorMigrationProvider).emergencyRestoreOpen, open);
          g.flow.confirmCard(newCode(g.flow));
          g.rt.secrets.attachX1RecoveryCode(_Draft('ABCD-EFGH-JKLM-NPQR-STUV'));
          expect(
            (await c
                    .read(operatorSafetyActionsProvider)
                    .run(SafetyActionId.x1EmergencyStart))
                .reasonCode,
            open ? isNull : X1EmergencyRestoreCodes.closed,
          );
          expect(revokeRows(), open ? 1 : 0);
        }
      });

      test('🔴 R367 — 거부 화면 비상 링크 = 문 ∧ 실계좌 ∧ 손상 · 하나라도 아니면 0', () {
        LedgerOpenRefused of(
          LedgerFile f,
          LedgerOpenKind k, {
          bool bad = true,
        }) => LedgerOpenRefused(
          f,
          LedgerOpenRefusal(
            k,
            'x',
            cause: bad
                ? SqliteException(extendedResultCode: 26, message: 'x')
                : null,
          ),
        );
        final LedgerOpenRefused damaged = of(
          LedgerFile.live,
          LedgerOpenKind.openFailed,
        );
        expect(x1EmergencyLinkShown(damaged, door: true), isTrue);
        expect(x1EmergencyLinkShown(damaged, door: false), isFalse);
        expect(x1EmergencyLinkShown(null, door: true), isFalse);
        for (final LedgerOpenRefused r in <LedgerOpenRefused>[
          of(LedgerFile.sim, LedgerOpenKind.openFailed),
          of(LedgerFile.live, LedgerOpenKind.openFailed, bad: false),
          of(LedgerFile.live, LedgerOpenKind.newerThanApp),
          LedgerOpenRefused(LedgerFile.live, StateError('x')),
        ]) {
          expect(x1EmergencyLinkShown(r, door: true), isFalse, reason: r.code);
        }
      });

      test('🔴 손상 live · 문 열림 = 시작이 회수까지 간다(복원기가 옮겨 둘 자리)', () async {
        damage();
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig();
        g.flow.confirmCard(newCode(g.flow));
        g.rt.secrets.attachX1RecoveryCode(_Draft('ABCD-EFGH-JKLM-NPQR-STUV'));
        final SafetyActionResult r = await OperatorMigrationActions(
          g.rt,
          Random(7),
          restoreOpen: true,
        ).run(SafetyActionId.x1EmergencyStart, const <String, String>{});
        expect((r.level, r.reasonCode), (UiLevel.ok, null));
        expect(revokeRows(), 1);
      });

      test('🔴 530 — 되살린 원장이 또 손상(앞 판 = 복원 끝) = 화면이 시작 · 새 카드를 준다 · 둘째 회수 · 옛 지문 = 새 판의 회수 앞 금고', () async {
        damage();
        recordRunWithKis('0123abcd');
        SqliteX1EmergencyStore(
          files.sim,
        ).recordRestored(runId: rec, restoredAtUtc: DateTime.utc(2027, 2, 9));
        final String markers = tempLedgerDir().path;
        final String dir = files.directory;
        files.close();
        files = LedgerFiles.open(dir, clock: clock, markerDirectory: markers);
        writeX1EmergencyPrior(
          markers,
          decisionId: 'X1EMG-1',
          prior: const <ReissueItem, Set<String>>{},
        );
        final ({
          OperatorRuntime rt,
          SupabaseX1Emergency flow,
          List<http.Request> calls,
        })
        g = rig(ops: ops);
        final X1RecoveryVm vm = await first(
          OperatorMigrationRepository(
            g.rt,
            emergencyRestoreOpen: true,
          ).watchEmergencyRecovery(),
        );
        expect(vm.startAction?.id, SafetyActionId.x1EmergencyStart);
        expect(vm.recoveryCodeSlotId, X1SlotIds.recoveryCode);
        expect(vm.reissue, isEmpty);
        g.flow.confirmCard(newCode(g.flow));
        g.rt.secrets.attachX1RecoveryCode(_Draft('ABCD-EFGH-JKLM-NPQR-STUV'));
        final OperatorMigrationActions a = OperatorMigrationActions(
          g.rt,
          Random(7),
          restoreOpen: true,
        );
        expect(
          (await a.run(
            SafetyActionId.x1EmergencyStart,
            const <String, String>{},
          )).reasonCode,
          isNull,
        );
        expect(revokeRows(), 2);
        final X1EmergencyRecord now = SqliteX1EmergencyStore(files.sim)
            .openRun()!;
        expect(now.runId, isNot(rec));
        // 🔴 회수 앞 금고 지문을 새 판 것으로 다시 두었다 — 지금 쓰던 앱키를 «새 키»로 받지 않는다.
        expect(
          x1EmergencyPriorOf(markers, now.decisionId)![ReissueItem.kisAppKey],
          <String>{secretFingerprint(oldKis)},
        );
        expect(
          (await a.run(SafetyActionId.x1ReissueRecord, <String, String>{
            'run_id': now.runId,
            'item': 'KIS_APP_KEY',
          })).reasonCode,
          X1ReissueResultCodes.keyReused,
        );
      });

      test(
        '🔴 530 — 끝 행 앞에서 꺼진 판 = 다음 복구 단계를 누를 때 잇는다(열린 판 0) · 다른 판의 복구 = 그대로',
        () async {
          final Database l = live();
          SqliteRecoveryJournal(l, deviceId: 'dev-new', trusted: trusted).start(
            kind: MigrationKind.emergency,
            operatingMode: OperatingMode.autoTrade,
            decisionId: 'X1EMG-1',
            operatorEpoch: 3,
            manifest: BackupManifest(
              sha256: 'a' * 64,
              chainHash: 'b' * 64,
              authoredDate: '2027-02-05',
              schemaVersion: 1,
              hashFormatVersion: 1,
              operatorEpoch: 1,
              writerDeviceId: 'dev-old',
            ),
          );
          recordRun();
          final SqliteX1EmergencyStore store = SqliteX1EmergencyStore(
            files.sim,
          );
          expect(store.openRun()?.runId, rec);
          await expectLater(
            actions(rig(ops: ops).rt).run(
              SafetyActionId.x1RecoveryStep,
              args: const <String, String>{
                'run_id': 'x',
                'step': 'GOLDEN_SELF_TEST',
              },
            ),
            throwsUnsupportedError,
          );
          expect(store.openRun(), isNull);
          expect(store.latest()?.runId, rec);
        },
      );

      test(
        '🔴 손상 아닌 거부(낮은 판) = X1_LIVE_REFUSED(화면 · 시작 · 문 열림이어도) · 회수 0 · 망 0',
        () async {
          refuse();
          final ({
            OperatorRuntime rt,
            SupabaseX1Emergency flow,
            List<http.Request> calls,
          })
          g = rig();
          final X1RecoveryVm vm = await first(
            OperatorMigrationRepository(g.rt).watchEmergencyRecovery(),
          );
          expect(vm.reasonCode, X1EmergencyRestoreCodes.liveRefused);
          expect(vm.startAction, isNull);
          g.flow.confirmCard(newCode(g.flow));
          for (final bool open in <bool>[false, true]) {
            final _Draft old = _Draft('ABCD-EFGH-JKLM-NPQR-STUV');
            g.rt.secrets.attachX1RecoveryCode(old);
            expect(
              (await OperatorMigrationActions(
                    g.rt,
                    Random(7),
                    restoreOpen: open,
                  ).run(
                    SafetyActionId.x1EmergencyStart,
                    const <String, String>{},
                  ))
                  .reasonCode,
              X1EmergencyRestoreCodes.liveRefused,
              reason: '$open',
            );
            expect(old.value, isNull);
          }
          expect(g.calls, isEmpty);
          expect(revokeRows(), 0);
        },
      );

      test('조립 판정 = 기기 id · 펜싱 설정 · 저장소 이름 자리 · 금고(망 0)', () {
        final GithubArchiveRepoFile repo = GithubArchiveRepoFile(
          '${tempLedgerDir().path}/repo.json',
        );
        expect(x1EmergencyRestoreAssembled(rig().rt), isFalse);
        expect(x1EmergencyRestoreAssembled(rig(ops: ops).rt), isFalse);
        expect(x1EmergencyRestoreAssembled(rig(repo: repo).rt), isFalse);
        expect(
          x1EmergencyRestoreAssembled(rig(ops: ops, repo: repo).rt),
          isTrue,
        );
      });

      group('RESTORED = 비상 복원', () {
        late List<
          (SqliteX1EmergencyRestorer, OperatingMode, LedgerOpenRefusal?)
        >
        bodyCalls;
        late int remoteCalls;
        late X1EmergencyRestoreResult answer;
        Completer<void>? gate;
        setUp(() {
          bodyCalls =
              <
                (SqliteX1EmergencyRestorer, OperatingMode, LedgerOpenRefusal?)
              >[];
          remoteCalls = 0;
          answer = (runId: 'run-r364', code: null, quarantinedTo: null);
          gate = null;
        });

        OperatorMigrationActions acts(
          OperatorRuntime r, {
          bool open = true,
          bool remote = true,
        }) => OperatorMigrationActions(
          r,
          Random(7),
          restoreOpen: open,
          restoreRemote: (http.Client c) async {
            remoteCalls++;
            return remote ? _NoRemote() : null;
          },
          restoreHttp: () =>
              MockClient((http.Request q) async => throw StateError('망 0')),
          restoreBody:
              (
                SqliteX1EmergencyRestorer x,
                OperatingMode m,
                LedgerOpenRefusal? refusal,
              ) async {
                bodyCalls.add((x, m, refusal));
                // 복원기가 쓰는 자리를 흉내 — 끝나면 비워져야 한다.
                Directory('${files.directory}/$kX1EmergencyInboxDir')
                    .createSync(recursive: true);
                Directory('${files.directory}/$kX1EmergencyScratchDir')
                    .createSync(recursive: true);
                await gate?.future;
                return answer;
              },
        );

        void noDirs() {
          for (final String d in <String>[
            kX1EmergencyInboxDir,
            kX1EmergencyScratchDir,
          ]) {
            expect(
              Directory('${files.directory}/$d').existsSync(),
              isFalse,
              reason: d,
            );
          }
        }

        test(
          '🔴 문 닫힘(운영 기본) = X1_EMERGENCY_RESTORE_CLOSED · 원격 · 몸통 0',
          () async {
            recordRunWithKis(secretFingerprint('PS${'k' * 34}'));
            final OperatorRuntime r = rig(ops: ops).rt;
            final SafetyActionResult res = await OperatorMigrationActions(
              r,
              Random(7),
            ).run(SafetyActionId.x1RecoveryStep, restored);
            expect(res.reasonCode, X1EmergencyRestoreCodes.closed);
            expect(res.headline, X1ScreenTexts.emergencyRestoreBlocked);
            expect((remoteCalls, bodyCalls.length), (0, 0));
            expect(r.x1EmergencyRestored.value, 0);
          },
        );

        test('🔴 접수 = 몸통 한 번(기기 · 원장 폴더 · 모드 · 거부 0) · 자리 비움 · 깨어남 알림 한 번 · 결과 글자 = 엔진', () async {
          recordRunWithKis(secretFingerprint('PS${'k' * 34}'));
          final OperatorRuntime r = rig(ops: ops).rt;
          int wakes = 0;
          r.attachWake(() async => wakes++);
          final SafetyActionResult res = await acts(r)
              .run(SafetyActionId.x1RecoveryStep, restored);
          expect((res.level, res.reasonCode), (UiLevel.ok, null));
          expect(
            res.headline,
            X1ScreenTexts.accepted(SafetyActionId.x1RecoveryStep),
          );
          final (
            SqliteX1EmergencyRestorer x,
            OperatingMode m,
            LedgerOpenRefusal? f,
          ) = bodyCalls.single;
          expect(x.toString(), 'SqliteX1EmergencyRestorer(dev-new)');
          expect(x.open, isTrue);
          expect(m, OperatingMode.autoTrade);
          expect(f, isNull);
          expect(remoteCalls, 1);
          noDirs();
          expect(r.x1EmergencyRestored.value, 1);
          // 🔴 접수 = 엔진 깨어남 한 번(런타임이 알림을 듣는다 · 기다리지 않는다).
          await Future<void>.delayed(Duration.zero);
          expect(wakes, 1);
        });

        test('🔴 손상 live = 몸통에 거부 cause 를 넘긴다(손상 · 복원기가 옮겨 둔다)', () async {
          recordRun();
          damage();
          final OperatorRuntime r = rig(ops: ops).rt;
          expect(
            (await acts(
              r,
            ).run(SafetyActionId.x1RecoveryStep, restored)).reasonCode,
            isNull,
          );
          expect(bodyCalls.single.$3?.damaged, isTrue);
        });

        test('멀쩡한 live = X1_LIVE_EXISTS · 몸통 0', () async {
          recordRun();
          live();
          final OperatorRuntime r = rig(ops: ops).rt;
          expect(
            (await acts(
              r,
            ).run(SafetyActionId.x1RecoveryStep, restored)).reasonCode,
            X1RestoreResultCodes.liveExists,
          );
          expect(bodyCalls, isEmpty);
        });

        test('손상 아닌 거부 = X1_LIVE_REFUSED · 몸통 0', () async {
          recordRun();
          refuse();
          final OperatorRuntime r = rig(ops: ops).rt;
          expect(
            (await acts(
              r,
            ).run(SafetyActionId.x1RecoveryStep, restored)).reasonCode,
            X1EmergencyRestoreCodes.liveRefused,
          );
          expect(bodyCalls, isEmpty);
        });

        test('🔴 430 — 재발급 새 지문이 이 폰 금고에 없음 = X1_REISSUE_NOT_IN_VAULT · 원격 · 몸통 0 · 확인만 항목은 안 본다', () async {
          recordRunWithKis(secretFingerprint('PS${'n' * 34}'));
          expect(
            SqliteX1EmergencyStore(files.sim).recordReissue(
              runId: rec,
              item: ReissueItem.supabaseSession,
              fingerprint: null,
              priorFingerprints: const <String>{},
              trustedNowUtc: DateTime.utc(2027, 2, 10),
            ),
            isNull,
          );
          final OperatorRuntime r = rig(ops: ops).rt;
          final SafetyActionResult res = await acts(r)
              .run(SafetyActionId.x1RecoveryStep, restored);
          expect(res.reasonCode, X1EmergencyRestoreCodes.reissueNotInVault);
          expect(
            res.headline,
            X1ScreenTexts.rejected(X1EmergencyRestoreCodes.reissueNotInVault),
          );
          expect((remoteCalls, bodyCalls.length), (0, 0));
          // 🆕 R377(미결 446) — 막힘이 그 항목을 다시 연다(확인만 항목은 아님).
          expect(r.x1ReissueStale.value, <ReissueItem>{ReissueItem.kisAppKey});
          // 금고에 새 값을 넣으면 통과.
          await r.vault!.write(SecretId('kis.live.app_key'), 'PS${'n' * 34}');
          expect(
            (await acts(
              r,
            ).run(SafetyActionId.x1RecoveryStep, restored)).reasonCode,
            isNull,
          );
          expect(bodyCalls, hasLength(1));
        });

        test(
          '🔴 조립 없음 — 펜싱 설정 없음 = 막힘 오류 · 원격 연결 없음 = 막힘 오류(자리 비움) · 몸통 0',
          () async {
            recordRun();
            await expectLater(
              acts(rig().rt).run(SafetyActionId.x1RecoveryStep, restored),
              throwsUnsupportedError,
            );
            await expectLater(
              acts(
                rig(ops: ops).rt,
                remote: false,
              ).run(SafetyActionId.x1RecoveryStep, restored),
              throwsUnsupportedError,
            );
            expect(remoteCalls, 1);
            expect(bodyCalls, isEmpty);
            noDirs();
          },
        );

        test('몸통 거부 = 그 글자 · 깨어남 0 · 자리 비움', () async {
          recordRun();
          answer = (
            runId: null,
            code: X1EmergencyRestoreCodes.dayStamped,
            quarantinedTo: null,
          );
          final OperatorRuntime r = rig(ops: ops).rt;
          final SafetyActionResult res = await acts(r)
              .run(SafetyActionId.x1RecoveryStep, restored);
          expect(res.reasonCode, X1EmergencyRestoreCodes.dayStamped);
          expect(
            res.headline,
            X1ScreenTexts.rejected(X1EmergencyRestoreCodes.dayStamped),
          );
          expect(r.x1EmergencyRestored.value, 0);
          noDirs();
        });

        test('🔴 겹쳐 누름 = 같은 한 번(몸통 1) · 끝나면 다시 누를 수 있다', () async {
          recordRun();
          final OperatorRuntime r = rig(ops: ops).rt;
          final OperatorMigrationActions a = acts(r);
          gate = Completer<void>();
          final Future<SafetyActionResult> one = a.run(
            SafetyActionId.x1RecoveryStep,
            restored,
          );
          final Future<SafetyActionResult> two = a.run(
            SafetyActionId.x1RecoveryStep,
            restored,
          );
          await Future<void>.delayed(Duration.zero);
          gate!.complete();
          expect(identical(await one, await two), isTrue);
          expect(bodyCalls, hasLength(1));
          gate = null;
          await a.run(SafetyActionId.x1RecoveryStep, restored);
          expect(bodyCalls, hasLength(2));
        });

        test('다른 판의 RESTORED = 앞 길 그대로(live 없음 = StateError · 몸통 0)', () async {
          recordRun();
          await expectLater(
            acts(rig(ops: ops).rt).run(
              SafetyActionId.x1RecoveryStep,
              <String, String>{'run_id': 'rec-x', 'step': 'RESTORED'},
            ),
            throwsStateError,
          );
          expect(bodyCalls, isEmpty);
        });

        test('🔴 접수 알림 = 화면이 live 를 다시 찾는다(놓은 원장 = X1_LIVE_EXISTS)', () async {
          final OperatorRuntime r = rig(ops: ops).rt;
          final StreamIterator<X1RecoveryVm> it = StreamIterator<X1RecoveryVm>(
            OperatorMigrationRepository(r).watchEmergencyRecovery(),
          );
          addTearDown(it.cancel);
          expect(await it.moveNext(), isTrue);
          expect(it.current.startAction?.id, SafetyActionId.x1EmergencyStart);
          live();
          r.x1EmergencyRestored.value++;
          expect(await it.moveNext(), isTrue);
          expect(it.current.reasonCode, X1RestoreResultCodes.liveExists);
        });
      });
    });
  });
}
