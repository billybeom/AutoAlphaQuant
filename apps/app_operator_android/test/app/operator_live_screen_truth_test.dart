// test/app/operator_live_screen_truth_test.dart — 실전에서 화면이 사실과 다르게 말하던 자리(설계 13 §8 R468 · 미결 672 ⓐⓑⓒ · 693 ⓐ).
//
// 🔴 지키는 것: 엔진 글자가 맞아도 앱이 사실(검사 기록 · 못 읽은 까닭 · 점검 창 · 막음)을 넘기지 않으면 화면은 다시 틀린다 →
//    가짜 없이 실제 읽기 창구 · 실 SQLite 로 본다.
// 이미 있는 시험: core `connections_watch_truth_test` · `settings_home_test` · `account_mapping_test` · `block_board_test`(글자 · 차례) ·
//    `operator_home_kill_card_test`(큰 카드 × 킬스위치).

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_golden.dart';
import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_repository.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:core_engine/core_engine.dart'
    show
        LiveObservationConfig,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        RemoteCheck,
        RemoteCheckStatus,
        kGoldenFailed,
        kGoldenOk;
import 'package:core_engine/testing.dart'
    show FakeWatchdogRemote, MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show ModeAxis, P0sHumanDecision, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'isa',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'isa',
};

P0sOpsConfig _config() => P0sOpsConfig.of(
  P0sHumanInputs(aSymbol: '999990', accountByStrategy: _accounts),
);

OperatorView _view(
  Database db, {
  RunMode run = RunMode.live,
  Set<String> holds = const <String>{},
  List<String> rejected = const <String>[],
}) => OperatorView(
  db: db,
  holds: holds,
  rejected: rejected,
  flags: FeatureFlags(
    satelliteEnabled: false,
    webViewerEnabled: false,
    calendarEnabled: false,
    runMode: run,
    operatingMode: OperatingMode.autoTrade,
    configHash: 'cfg_test',
  ),
);

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late LedgerFiles files;
  late Database live;

  setUp(() {
    clock = FakeClock(kst(2027, 2, 1, 9, 30));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    live = writeLiveMode(dir, clock);
  });
  tearDown(() => files.close());

  /// 관찰이 끝나 실주문이 켜진 실전 장부.
  void execute() => expect(
    SqliteModeStore(live, LedgerFile.live, clock: clock).record(
      axis: ModeAxis.execPolicy,
      runMode: RunMode.live,
      execPolicy: ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
      handoverSessionValid: true,
      decisionId: 'D-UP',
    ),
    isNull,
  );

  void block(String flag) => live.execute(
    'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
    <Object?>[flag, clock.nowUtc().toIso8601String(), '시험'],
  );

  group('🔴 672 ⓐ — S01 · S05 의 칩 = S10 카드와 같은 검사 결과', () {
    late OperatorGolden golden;
    late GoldenPrepared prep;
    late OperatorSettingsRepository repo;
    late OperatorRuntime rt;
    int n = 0;

    setUp(() async {
      golden = OperatorGolden(
        (String key) => File('../../$key').readAsString(),
        clock: clock,
        appBuild: () async => 'build-1',
        isolate: false,
      );
      prep = await golden.prepare();
      rt = OperatorRuntime(
        files: files,
        clock: clock,
        // 🆕 R484 — 기기 번호가 없는 실전 = 모든 회차가 막힌 상태라 칩이 초록일 수 없다.
        deviceId: 'dev-1',
        vault: MemorySecretVault(),
        liveObservation: LiveObservationConfig(requiredTradingDays: 2),
        golden: golden,
      );
      rt.view.value = _view(live);
      repo = OperatorSettingsRepository(rt);
      execute();
    });

    void record({required bool ok, String? digest}) => live.execute(
      'INSERT INTO reconciliation_log (recon_id, run_at, matched, discrepancies, action_taken) VALUES (?, ?, ?, ?, ?)',
      <Object?>[
        'gv-t${++n}',
        clock.nowUtc().toIso8601String(),
        ok ? 1 : 0,
        jsonEncode(<String, Object?>{
          'digest': digest ?? prep.digest,
          'passed': ok ? prep.total : prep.total - 1,
          'total': prep.total,
        }),
        ok ? kGoldenOk : kGoldenFailed,
      ],
    );

    Future<(String, UiLevel)> chip() async {
      final EngineStatusChip home = (await repo.home()).statusChip;
      final EngineStatusChip ops = (await repo.operations()).statusChip;
      expect(ops, home, reason: 'S01 과 S05 는 한 생산');
      return (home.label, home.level);
    }

    test('안 돌림 → 통과 → 실패 → 앱이 바뀜을 저마다 말한다 · 실패는 «할 일» 색', () async {
      const String head = '실전 · 자동 주문 중 · ';
      expect(await chip(), ('$head계산 자가 검사: 아직 실행하지 않았습니다', UiLevel.watch));
      record(ok: true);
      expect(await chip(), ('$head계산 자가 검사 통과', UiLevel.ok));
      expect((await repo.diagnosticsScreen()).golden.level, UiLevel.ok);
      record(ok: false);
      expect(await chip(), ('$head계산 자가 검사 불일치', UiLevel.act));
      record(ok: true, digest: 'old');
      expect(await chip(), ('$head계산 자가 검사: 앱이 바뀌어 다시 돌려야 합니다', UiLevel.watch));
    });

    test('기록을 읽지 못하면 «통과»라 하지 않는다', () async {
      record(ok: true);
      live.execute(
        "UPDATE reconciliation_log SET discrepancies = '{' WHERE recon_id LIKE 'gv-%'",
      );
      expect((await chip()).$2, UiLevel.watch);
      expect((await chip()).$1, isNot(contains('통과')));
    });

    test('검사가 끝나면 열려 있는 설정 홈 · 운용 관리가 따라 바뀐다', () async {
      final List<String> home = <String>[];
      final List<String> ops = <String>[];
      final a = repo.watchHome().listen(
        (SettingsHomeVm v) => home.add(v.statusChip.label),
      );
      final b = repo.watchOperations().listen(
        (OperationsVm v) => ops.add(v.statusChip.label),
      );
      addTearDown(a.cancel);
      addTearDown(b.cancel);
      Future<void> until(bool Function() ok) async {
        for (int i = 0; i < 500 && !ok(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      await until(() => home.isNotEmpty && ops.isNotEmpty);
      record(ok: true);
      await until(() => home.last.contains('통과') && ops.last.contains('통과'));
      expect(
        (home.last, ops.last),
        ('실전 · 자동 주문 중 · 계산 자가 검사 통과', '실전 · 자동 주문 중 · 계산 자가 검사 통과'),
      );
    });

    test('모든 주문이 막혀 있으면 검사를 통과했어도 초록이 아니다(미결 561 의 색만)', () async {
      record(ok: true);
      block(FlagIds.reconMismatch);
      expect(await chip(), ('실전 · 자동 주문 중 · 계산 자가 검사 통과', UiLevel.watch));
    });

    test('🆕 R484 — 기동 거부 · 봉인된 리스도 초록이 아니다(홈 큰 카드와 같은 판단)', () async {
      record(ok: true);
      expect((await chip()).$2, UiLevel.ok, reason: '전제');
      rt.view.value = _view(live, rejected: const <String>['SAF-405']);
      expect((await chip()).$2, UiLevel.watch);
      rt.view.value = _view(live);
      expect((await chip()).$2, UiLevel.ok);
      live.execute(
        'INSERT INTO sync_state (target, status, operator_epoch, updated_at) '
        "VALUES ('SUPABASE', 'SEALED', 3, 'u0')",
      );
      expect((await chip()).$2, UiLevel.watch);
    });
  });

  group('🔴 672 ⓑ — S07 생존 신호', () {
    late FakeWatchdogRemote remote;
    late OperatorRuntime rt;
    late OperatorOpsStatusRepository repo;

    setUp(() {
      remote = FakeWatchdogRemote();
      rt = OperatorRuntime(files: files, clock: clock, watchdogRemote: remote);
      rt.view.value = _view(live);
      repo = OperatorOpsStatusRepository(rt);
    });

    void put(String slug, RemoteCheckStatus s) => remote.store[slug] =
        RemoteCheck(slug: slug, status: s, lastPingUtc: clock.nowUtc());

    Future<(String, UiLevel, String?)> row() async {
      final ConnectionRow r = (await repo.connections()).rows.singleWhere(
        (ConnectionRow r) => r.target == ConnectionTargetCodes.healthchecks,
      );
      return (r.statusLabel, r.level, r.detailLine);
    }

    test('멈춰 둔 모의 체크는 세지 않고, 실전 체크가 멈추면 주의', () async {
      put('sim-auto-kr_order', RemoteCheckStatus.paused);
      put('live-auto-kr_order', RemoteCheckStatus.up);
      put('live-auto-recon', RemoteCheckStatus.paused);
      expect(await row(), (
        '일부 멈춤',
        UiLevel.watch,
        '감시 항목 2개 중 1개 멈춤: 감시하던 작업이 멈춰도 알림이 오지 않습니다',
      ));
    });

    test('점검 창이 열린 동안의 멈춤은 안내 · 시간을 넘기거나 다시 켜기에 실패하면 주의', () async {
      put('live-auto-kr_order', RemoteCheckStatus.paused);
      void event(String window, String e) => live.execute(
        'INSERT INTO maintenance_window (event_id, window_id, event, at) VALUES (?, ?, ?, ?)',
        <Object?>['$window:$e', window, e, clock.nowUtc().toIso8601String()],
      );
      expect((await row()).$2, UiLevel.watch, reason: '창 없음');
      event('mw-1', MaintenanceWindowEventCodes.opened);
      expect(await row(), ('유지보수로 일시정지', UiLevel.info, '유지보수 시간이 끝나면 다시 봅니다'));
      event('mw-1', MaintenanceWindowEventCodes.closed);
      expect((await row()).$2, UiLevel.watch, reason: '닫혔는데 아직 멈춤');
      event('mw-2', MaintenanceWindowEventCodes.opened);
      event('mw-2', MaintenanceWindowEventCodes.overdue);
      expect((await row()).$2, UiLevel.watch, reason: '넘김');
      event('mw-3', MaintenanceWindowEventCodes.opened);
      event('mw-3', MaintenanceWindowEventCodes.resumeFailed);
      expect((await row()).$2, UiLevel.watch, reason: '다시 켜기 실패');
    });

    test('확정 직후 — 5분 동안 쥐고 있던 모의 때 목록으로 «체크 없음»이라 하지 않는다', () async {
      put('sim-auto-kr_order', RemoteCheckStatus.up);
      rt.view.value = _view(files.sim, run: RunMode.simInternal);
      expect((await row()).$1, '정상');
      put('sim-auto-kr_order', RemoteCheckStatus.paused);
      put('live-auto-kr_order', RemoteCheckStatus.up);
      rt.view.value = _view(live);
      expect(await row(), ('정상', UiLevel.ok, '체크 1개 모두 정상'));
    });
  });

  group('🔴 672 ⓒ — S03 이 못 읽은 까닭을 가른다', () {
    /// 등재 판을 손으로 흐트러뜨린 실전 장부의 슬리브 줄(글자 · 색) — 셋이 같다.
    Future<(String?, UiLevel)> line({
      required RunMode run,
      required Database db,
    }) async {
      final OperatorRuntime rt = OperatorRuntime(
        files: files,
        clock: clock,
        vault: MemorySecretVault(),
        // 폰에 깔린 앱처럼 정한 대응표가 들어 있다(그래서 «시작 전»으로 읽혔다).
        humanDecision: P0sHumanDecision(
          inputs: _config().human,
          accountLabels: const <String, String>{'isa': 'ISA'},
          decisionRef: '시험',
        ),
      );
      rt.view.value = _view(db, run: run);
      final AccountMappingVm vm = await OperatorSettingsRepository(rt)
          .accountMapping();
      final Set<(String?, UiLevel)> all = <(String?, UiLevel)>{
        for (final SleeveMappingRow m in vm.mappings) (m.statusLine, m.level),
      };
      return all.single;
    }

    test('등재 판의 SPEC 이 지금 앱과 다름 = «앱의 매매 설정이 장부와 다름» · 할 일 색', () async {
      writeLiveOpening(live, clock, _config());
      expect((await line(run: RunMode.live, db: live)).$2, UiLevel.ok);
      live.execute(
        "UPDATE config_versions SET content = json_set(content, '\$.spec', 'v0.0')",
      );
      final (String? text, UiLevel level) = await line(
        run: RunMode.live,
        db: live,
      );
      expect(text, startsWith('앱의 매매 설정이 장부에 적힌 것과 다릅니다.'));
      expect(text, isNot(contains('시작 전')));
      expect(level, UiLevel.act);
    });

    test(
      '내용 깨짐 = «읽지 못함» · 실전에서 개시 기록 없음 = «기록을 찾지 못함» — 어느 것도 «시작 전»이 아니다',
      () async {
        final (String? none, UiLevel noneLevel) = await line(
          run: RunMode.live,
          db: live,
        );
        expect(none, startsWith('실전을 시작한 기록을 장부에서 찾지 못했습니다.'));
        expect(noneLevel, UiLevel.act);
        writeLiveOpening(live, clock, _config());
        live.execute("UPDATE config_versions SET content = '[]'");
        final (String? broken, UiLevel level) = await line(
          run: RunMode.live,
          db: live,
        );
        expect(broken, startsWith('장부에서 매매 설정을 읽지 못했습니다.'));
        expect(level, UiLevel.act);
      },
    );

    test('모의 장부에 시작 기록이 없음 = 정말 시작 전(안내)', () async {
      expect(await line(run: RunMode.simInternal, db: files.sim), (
        '모의투자 시작 전입니다. 시작하면 이 계좌로 운영합니다.',
        UiLevel.info,
      ));
    });
  });

  group('🔴 693 ⓐ — 모든 주문이 막히면 홈 큰 카드가 «정상»이라 하지 않는다', () {
    /// 큰 카드 안의 글자(위 → 아래).
    Future<List<String>> card(
      WidgetTester tester, {
      List<String> flags = const <String>[],
      Set<String> holds = const <String>{},
      bool kill = false,
      String? breaker,
    }) async {
      // 온보딩을 마친 폰(그러지 않으면 셸 대신 온보딩이 선다).
      files.sim.execute(
        'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
        <Object?>[
          OperatingMode.autoTrade.wire,
          clock.nowUtc().toIso8601String(),
          clock.nowUtc().toIso8601String(),
        ],
      );
      flags.forEach(block);
      if (kill) {
        live.execute(
          'INSERT OR REPLACE INTO kill_switch_state (id, activated_at, activated_by) '
          "VALUES (1, ?, 'app')",
          <Object?>[clock.nowUtc().toIso8601String()],
        );
      }
      if (breaker != null) {
        live.execute(
          'INSERT INTO equity_snapshot (trade_date, mode, total_equity, cash_krw, positions_value, '
          'high_water_mark, drawdown, breaker_level) '
          "VALUES ('2027-01-29', 'LIVE', 1000, 0, 1000, 1000, 0, ?)",
          <Object?>[breaker],
        );
      }
      final OperatorRuntime rt = OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: 'dev-1',
      );
      final ProviderContainer container = ProviderContainer(
        overrides: operatorShellOverrides(rt),
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      await tester.pump();
      rt.view.value = _view(live, holds: holds);
      for (int i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      final List<String> said = <String>[
        for (final Text t in tester.widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('h01-status')),
            matching: find.byType(Text),
          ),
        ))
          t.data ?? '',
      ];
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      return said;
    }

    testWidgets('막힌 것 없음 = «정상»(전제)', (WidgetTester tester) async {
      expect(await card(tester), <String>['정상']);
    });

    testWidgets('잔고 불일치 · 재개 미완 · 장부 이상 = 무거운 차례로 한 줄(차단 보드의 머리와 같은 말)', (
      WidgetTester tester,
    ) async {
      expect(
        await card(
          tester,
          flags: <String>[
            FlagIds.resumeIncomplete,
            FlagIds.reconMismatch,
            FlagIds.ledgerIntegrity,
          ],
        ),
        <String>['막힌 것 3: 장부 이상 · 잔고 불일치 · 재개 점검'],
      );
    });

    testWidgets('매수만 막는 표시(일지)와 표식(서머타임)만 있으면 그대로 «정상»', (
      WidgetTester tester,
    ) async {
      expect(
        await card(
          tester,
          flags: <String>[FlagIds.journalMissing, FlagIds.dstWeek],
        ),
        <String>['정상'],
      );
    });

    testWidgets('hold = 그 짝 문장', (WidgetTester tester) async {
      expect(
        await card(tester, holds: <String>{SafetyHoldCodes.liveAwaitingKeys}),
        <String>['실전 키를 확인하기 전이라 자동 작업을 멈췄습니다. «증권사 키»에서 확인하면 다시 작동합니다.'],
      );
    });

    testWidgets('🔴 킬스위치가 겹치면 킬스위치가 먼저', (WidgetTester tester) async {
      final List<String> said = await card(
        tester,
        kill: true,
        flags: <String>[FlagIds.reconMismatch],
        holds: <String>{SafetyHoldCodes.liveAwaitingKeys},
      );
      expect(said.first, contains('킬스위치 작동 중'));
      expect(said.join(), isNot(contains('막힌 것')));
    });

    testWidgets('🔴 낙폭 «정지»가 겹치면 «정지»가 그대로 큰 글자다', (WidgetTester tester) async {
      expect(
        await card(
          tester,
          breaker: 'STOPPED',
          flags: <String>[FlagIds.reconMismatch],
        ),
        <String>['정지'],
      );
    });

    testWidgets('🔴 그보다 가벼운 낙폭 단계는 막음 아래에 남는다', (WidgetTester tester) async {
      expect(
        await card(
          tester,
          breaker: 'REDUCED',
          flags: <String>[FlagIds.reconMismatch],
        ),
        <String>['막힌 것 1: 잔고 불일치', '축소 운용'],
      );
    });
  });
}
