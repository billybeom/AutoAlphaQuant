// test/app/operator_home_blocked_reasons_test.dart — 모든 주문이 막힌 까닭마다 홈이 그 말을 한다(설계 13 §8 R484 · 미결 693 ⓑ · 679).
//
// 🔴 지키는 것: 기동 거부 · 리스 거부 · 연결 풀림은 `SafetyState` 밖의 사실이라 앱이 넘기지 않으면 큰 카드가 «정상»이라고 한다 →
//    가짜 없이 실제 주입 목록 · 실 SQLite 로 본다 · 잠깐의 일(망 끊김 · 확인 전 · 확정 직후)에는 말하지 않는다(거짓 경보 0) ·
//    누르면 할 일이 있는 화면 · 카드가 말한 것을 차단 현황 · 설정 칩이 뒤집지 않는다 · 못 읽은 것을 «정상» · «긴급 없음»으로 말하지 않는다.
// 이미 있는 시험: `operator_live_screen_truth_test`(차단 표시 · hold — 693 ⓐ) · `operator_home_kill_card_test`(킬스위치).

import 'dart:io';

import 'package:app_operator_android/app/operator_block_board.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:data_sync/data_sync.dart'
    show CommandConsumeReport, CommandConsumeStop, CommandOpenFailure;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:ui_shell/ui_shell.dart' show ShellRouteBody;

import '../engine/support.dart';

const String _refusedText = '시작 전 점검을 통과하지 못해 주문을 내지 않습니다. 운용 관리에서 이유를 확인하세요.';
const String _retiredText =
    '운영을 새 폰으로 넘겨 이 폰은 주문을 내지 않습니다. 남은 단계는 기기 이전에서 확인하세요.';
const String _leaseText = '이 폰에 운영 권한이 없어 주문을 내지 않습니다. 기기·접근에서 상태를 확인하세요.';
const String _connectionText = '서버 연결이나 로그인이 풀려 주문을 내지 않습니다. 연결 관리에서 확인하세요.';
const String _deviceText = '이 폰의 기기 번호를 읽지 못해 주문을 내지 않습니다. 폰을 껐다가 다시 켜세요.';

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

/// 조립된 앱 한 벌.
class _App {
  _App(this.tester, this.rt, this.container);

  final WidgetTester tester;
  final OperatorRuntime rt;
  final ProviderContainer container;

  Future<void> settle() async {
    for (int i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
  }

  /// 읽기 흐름의 주기 한 바퀴.
  Future<void> minute() async {
    await tester.pump(const Duration(minutes: 1));
    await settle();
  }

  /// 큰 카드 안의 글자(위 → 아래).
  List<String> said() => <String>[
    for (final Text t in tester.widgetList<Text>(
      find.descendant(
        of: find.byKey(const Key('h01-status')),
        matching: find.byType(Text),
      ),
    ))
      t.data ?? '',
  ];

  /// 카드를 눌러 열린 화면의 주소(진짜 내비게이터 · 본문이 있는 화면이어야 한다).
  Future<String> tapCard() async {
    await tester.tap(find.byKey(const Key('h01-status')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final Finder page = find.byType(ShellRouteBody).last;
    expect(
      find.descendant(
        of: page,
        matching: find.byKey(const Key('s01-placeholder')),
      ),
      findsNothing,
    );
    return tester.widget<ShellRouteBody>(page).link;
  }

  Future<void> close() async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late Database live;

  setUp(() {
    clock = FakeClock(kst(2027, 2, 1, 9, 30));
    final Directory dir = tempLedgerDir();
    files = openFiles(dir, clock);
    live = writeLiveMode(dir, clock);
  });
  tearDown(() => files.close());

  void lease({required String status, int epoch = 3, String? okAt}) =>
      live.execute(
        'INSERT OR REPLACE INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
        "VALUES ('SUPABASE', ?, ?, ?, ?)",
        <Object?>[okAt, status, epoch, clock.nowUtc().toIso8601String()],
      );

  void kill() => live.execute(
    'INSERT OR REPLACE INTO kill_switch_state (id, activated_at, activated_by) '
    "VALUES (1, ?, 'app')",
    <Object?>[clock.nowUtc().toIso8601String()],
  );

  void breaker(String level) => live.execute(
    'INSERT INTO equity_snapshot (trade_date, mode, total_equity, cash_krw, positions_value, '
    'high_water_mark, drawdown, breaker_level) '
    "VALUES ('2027-01-29', 'LIVE', 1000, 0, 1000, 1000, 0, ?)",
    <Object?>[level],
  );

  void block(String flag) => live.execute(
    'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
    <Object?>[flag, clock.nowUtc().toIso8601String(), '시험'],
  );

  Future<_App> open(
    WidgetTester tester,
    OperatorView view, {
    String? deviceId = 'dev-1',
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
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: deviceId,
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
    rt.view.value = view;
    final _App app = _App(tester, rt, container);
    await app.settle();
    return app;
  }

  group('🔴 기동 거부 = 잡이 하나도 돌지 않는다', () {
    for (final (List<String> codes, String text, String link)
        in <(List<String>, String, String)>[
          (<String>['SAF-405'], _refusedText, AppRoutes.settingsOperations),
          (
            <String>['MODE_COMBINATION_DENIED', 'CREDENTIAL_ENV_MISMATCH'],
            _refusedText,
            AppRoutes.settingsOperations,
          ),
          (
            <String>['X1_JOURNAL_BROKEN'],
            _refusedText,
            AppRoutes.settingsOperations,
          ),
          (<String>['X1_DEMOTED'], _retiredText, AppRoutes.x1Migration),
        ]) {
      testWidgets('${codes.join(' · ')} = 그 말 · 누르면 그 화면', (
        WidgetTester tester,
      ) async {
        final _App app = await open(tester, _view(live, rejected: codes));
        expect(app.said(), <String>[text]);
        expect(await app.tapCard(), link);
        await app.close();
      });
    }

    testWidgets('모의투자 중에도 말한다(모의 주문도 하나도 안 난다)', (WidgetTester tester) async {
      final _App app = await open(
        tester,
        _view(
          files.sim,
          run: RunMode.simInternal,
          rejected: const <String>['MODE_COMBINATION_DENIED'],
        ),
      );
      expect(app.said(), <String>[_refusedText]);
      await app.close();
    });

    testWidgets('다음 깨어남에 풀리면 «정상»으로 돌아온다', (WidgetTester tester) async {
      final _App app = await open(
        tester,
        _view(live, rejected: const <String>['SAF-405']),
      );
      expect(app.said(), <String>[_refusedText]);
      app.rt.view.value = _view(live);
      await app.settle();
      expect(app.said(), <String>['정상']);
      expect(await app.tapCard(), AppRoutes.m5BlockBoard);
      await app.close();
    });
  });

  group('🔴 리스', () {
    testWidgets('봉인된 원장(다른 폰이 운영을 가져감) = 운영 권한 없음 · 누르면 기기 화면', (
      WidgetTester tester,
    ) async {
      lease(status: 'SEALED');
      final _App app = await open(tester, _view(live));
      expect(app.said(), <String>[_leaseText]);
      expect(await app.tapCard(), AppRoutes.settingsDevices);
      await app.close();
    });

    testWidgets('화면을 켜 둔 채 봉인돼도 1분 안에 말한다', (WidgetTester tester) async {
      lease(status: 'OK', okAt: clock.nowUtc().toIso8601String());
      final _App app = await open(tester, _view(live));
      expect(app.said(), <String>['정상']);
      lease(status: 'SEALED');
      await app.minute();
      expect(app.said(), <String>[_leaseText]);
      await app.close();
    });

    testWidgets('거짓 경보 0 — 확정 직후(기록 없음) · 오래 못 물음(망 끊김) = «정상»', (
      WidgetTester tester,
    ) async {
      final _App app = await open(tester, _view(live));
      expect(app.said(), <String>['정상']);
      lease(
        status: 'OK',
        okAt: clock
            .nowUtc()
            .subtract(const Duration(hours: 9))
            .toIso8601String(),
      );
      await app.minute();
      expect(app.said(), <String>['정상']);
      await app.close();
    });
  });

  group('🔴 명령 확인(깨어남마다 · 사이 당김)이 남긴 까닭', () {
    const CommandConsumeReport ok = CommandConsumeReport();
    const CommandConsumeReport refused = CommandConsumeReport(
      stop: CommandConsumeStop.leaseNotHeld,
    );
    const CommandConsumeReport unknown = CommandConsumeReport(
      stop: CommandConsumeStop.leaseUnknown,
    );
    CommandConsumeReport pull(CommandOpenFailure f) => CommandConsumeReport(
      stop: CommandConsumeStop.pullFailed,
      pullFailure: f,
    );

    testWidgets('서버가 이 폰을 거부(원장에는 안 적힌다) = 운영 권한 없음 · 다음 확인에 쥐면 걷힌다', (
      WidgetTester tester,
    ) async {
      final _App app = await open(tester, _view(live));
      app.rt.onCommandReport(refused, needsHand: false);
      await app.settle();
      expect(app.said(), <String>[_leaseText]);
      // 그 뒤의 망 끊김은 앞의 말을 걷지 않는다 — 아직 풀렸다는 답이 아니다.
      app.rt.onCommandReport(unknown, needsHand: false);
      await app.settle();
      expect(app.said(), <String>[_leaseText]);
      app.rt.onCommandReport(ok, needsHand: false);
      await app.settle();
      expect(app.said(), <String>['정상']);
      app.rt.onCommandReport(refused, needsHand: false);
      await app.settle();
      expect(await app.tapCard(), AppRoutes.settingsDevices);
      await app.close();
    });

    testWidgets('로그인 · 연결 칸이 풀림 = 연결 관리로', (WidgetTester tester) async {
      final _App app = await open(tester, _view(live));
      app.rt.onCommandReport(unknown, needsHand: true);
      await app.settle();
      expect(app.said(), <String>[_connectionText]);
      expect(await app.tapCard(), AppRoutes.settingsConnections);
      await app.close();
    });

    testWidgets('거짓 경보 0 — 망 끊김 · 서버 오류 = «정상» 그대로', (
      WidgetTester tester,
    ) async {
      final _App app = await open(tester, _view(live));
      for (final CommandConsumeReport r in <CommandConsumeReport>[
        unknown,
        pull(CommandOpenFailure.network),
        pull(CommandOpenFailure.server),
      ]) {
        app.rt.onCommandReport(r, needsHand: false);
        await app.settle();
        expect(app.said(), <String>['정상'], reason: '$r');
      }
      await app.close();
    });

    testWidgets('모의투자 = 리스를 보지 않으니 말하지 않는다', (WidgetTester tester) async {
      final _App app = await open(
        tester,
        _view(files.sim, run: RunMode.simInternal),
      );
      app.rt.onCommandReport(refused, needsHand: false);
      await app.settle();
      expect(app.said(), <String>['정상']);
      await app.close();
    });

    testWidgets('기기 번호를 못 읽은 실전 = 물을 수도 없어 모든 회차가 막힌다 · 모의 = 말 0', (
      WidgetTester tester,
    ) async {
      final _App app = await open(tester, _view(live), deviceId: null);
      expect(app.said(), <String>[_deviceText]);
      app.rt.view.value = _view(files.sim, run: RunMode.simInternal);
      await app.settle();
      expect(app.said(), <String>['정상']);
      await app.close();
    });
  });

  group('🔴 차례 — 킬스위치 → 낙폭 정지 → 차단 표시 → hold → 새 까닭', () {
    const List<String> refused = <String>['SAF-405'];

    testWidgets('킬스위치가 먼저', (WidgetTester tester) async {
      kill();
      final _App app = await open(tester, _view(live, rejected: refused));
      expect(app.said().single, contains('킬스위치 작동 중'));
      expect(await app.tapCard(), AppRoutes.m5BlockBoard);
      await app.close();
    });

    testWidgets('낙폭 «정지»가 그대로 큰 글자', (WidgetTester tester) async {
      breaker('STOPPED');
      final _App app = await open(tester, _view(live, rejected: refused));
      expect(app.said(), <String>['정지']);
      expect(await app.tapCard(), AppRoutes.m5BlockBoard);
      await app.close();
    });

    testWidgets('전 주문 차단 표시가 먼저', (WidgetTester tester) async {
      block(FlagIds.reconMismatch);
      final _App app = await open(tester, _view(live, rejected: refused));
      expect(app.said(), <String>['막힌 것 1: 잔고 불일치']);
      expect(await app.tapCard(), AppRoutes.m5BlockBoard);
      await app.close();
    });

    testWidgets('hold 가 먼저', (WidgetTester tester) async {
      lease(status: 'SEALED');
      final _App app = await open(
        tester,
        _view(live, holds: const <String>{SafetyHoldCodes.liveAwaitingKeys}),
      );
      expect(app.said().single, startsWith('실전 키를 확인하기 전이라'));
      expect(await app.tapCard(), AppRoutes.m5BlockBoard);
      await app.close();
    });

    testWidgets('가벼운 낙폭 단계는 아래에 남는다', (WidgetTester tester) async {
      breaker('REDUCED');
      final _App app = await open(tester, _view(live, rejected: refused));
      expect(app.said(), <String>[_refusedText, '축소 운용']);
      await app.close();
    });
  });

  group('🔴 새 값을 못 읽음', () {
    testWidgets('장부를 못 읽으면 «정상»을 그대로 두지 않는다 · 같은 값으로 풀려도 제자리', (
      WidgetTester tester,
    ) async {
      final _App app = await open(tester, _view(live));
      expect(app.said(), <String>['정상']);
      live.execute('ALTER TABLE breaker_release RENAME TO breaker_release_x');
      await app.minute();
      expect(app.said(), <String>['안전 상태를 읽지 못했습니다', '마지막으로 읽은 값: 정상']);
      live.execute('ALTER TABLE breaker_release_x RENAME TO breaker_release');
      await app.minute();
      expect(app.said(), <String>['정상']);
      await app.close();
    });

    testWidgets('알림을 못 읽으면 «긴급 없음»과 다른 표식 · 표가 안 바뀌어도 1분 안에 되살아난다', (
      WidgetTester tester,
    ) async {
      live.execute('ALTER TABLE alert_ack RENAME TO alert_ack_x');
      final _App app = await open(tester, _view(live));
      expect(find.byKey(const Key('s01-alerts-unread')), findsOneWidget);
      live.execute('ALTER TABLE alert_ack_x RENAME TO alert_ack');
      await app.minute();
      expect(find.byKey(const Key('s01-alerts-unread')), findsNothing);
      await app.close();
    });
  });

  group('🔴 카드가 말한 것을 다른 화면이 뒤집지 않는다', () {
    OperatorRuntime runtime(OperatorView view) {
      final OperatorRuntime rt = OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: 'dev-1',
      );
      rt.view.value = view;
      return rt;
    }

    Future<BlockBoardVm> board(OperatorView view) =>
        OperatorBlockBoardRepository(
          runtime(view),
          hasBody: (String _) => true,
          reconClearable: false,
        ).watchBoard().first;

    test('막힌 것 없음 = 차단 현황도 «막힌 것 없이»(전제)', () async {
      final BlockBoardVm vm = await board(_view(live));
      expect(vm.headline, '막힌 것 없이 규칙대로 작동 중입니다');
      expect(vm.level, UiLevel.ok);
      expect(vm.emptyLabel, '지금 막힌 것이 없습니다');
    });

    test('차단 현황 — 기동 거부 · 봉인 · hold = 머리가 그 까닭 · «막힌 것 없다» 0', () async {
      Future<void> says(OperatorView view, String text) async {
        final BlockBoardVm vm = await board(view);
        expect(vm.headline, startsWith(text));
        expect(vm.level, UiLevel.blocked);
        expect(vm.emptyLabel, isNull);
        expect(vm.rows, isEmpty);
      }

      await says(
        _view(live, rejected: const <String>['SAF-405']),
        _refusedText,
      );
      await says(
        _view(live, holds: const <String>{SafetyHoldCodes.liveAwaitingKeys}),
        '실전 키를 확인하기 전이라',
      );
      lease(status: 'SEALED');
      await says(_view(live), _leaseText);
    });

    test('차단 현황 — 매수만 막는 줄이 같이 있어도 머리는 전부 막힌 까닭 · 줄은 그대로', () async {
      block(FlagIds.journalMissing);
      final BlockBoardVm vm = await board(
        _view(live, rejected: const <String>['SAF-405']),
      );
      expect(vm.headline, _refusedText);
      expect(vm.level, UiLevel.blocked);
      expect(vm.rows.single.rowId, FlagIds.journalMissing);
    });
  });
}
