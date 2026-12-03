// 🆕 미결 275(설계 13 §8 R299) — 빈 화면 · 앱 루트가 «원장을 열지 못했다»를 말한다 — 실제 앱 루트 · 실 SQLite.
//
// 🔴 잡는 것: 글자 = 계약 것 그대로(🆕 R314 · 경로 · SQL · 까닭 0 · 버튼 0) · 열리면 걷는다 · 온보딩 · 선 셸은 치우지 않는다.

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_stub.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:core_engine/core_engine.dart'
    show LedgerOpenKind, kBoundaryX1Headline;
import 'package:data_sync/data_sync.dart' show LedgerOpenRefusal;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, LedgerOpenRefusalText, OperatingMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:ui_shell/ui_shell.dart' show OnboardingStart, ShellRoot;

import '../engine/support.dart';

const String _id = 'AutoAlphaQuant / operator';
const String _line = LedgerOpenRefusalText.title;

LedgerOpenRefused _refused([
  LedgerFile file = LedgerFile.sim,
  LedgerOpenKind kind = LedgerOpenKind.openFailed,
  Object? cause,
]) => LedgerOpenRefused(
  file,
  LedgerOpenRefusal(kind, 'C:/비밀/ledger.sqlite · SELECT 1', cause: cause),
);

List<String> _texts(WidgetTester tester) => <String>[
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) t.data ?? '',
];

void main() {
  tearDownAll(deleteTempDirs);

  group('실행 묶음이 없을 때', () {
    Future<void> pump(
      WidgetTester tester,
      ValueNotifier<LedgerOpenRefused?>? refusal,
    ) => tester.pumpWidget(
      ProviderScope(child: AutoAlphaQuantOperatorApp(refusal: refusal)),
    );

    testWidgets('까닭이 없으면 타깃 식별 ASCII 한 줄뿐', (WidgetTester tester) async {
      await pump(tester, null);
      expect(_texts(tester), <String>[_id]);
      await pump(tester, ValueNotifier<LedgerOpenRefused?>(null));
      expect(_texts(tester), <String>[_id]);
    });

    testWidgets('🔴 까닭마다 계약 글자 — 제목 · «지우지 마세요»(할 일보다 앞) · 할 일 · 코드', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<LedgerOpenRefused?> refusal =
          ValueNotifier<LedgerOpenRefused?>(null);
      await pump(tester, refusal);
      final SqliteException damage = SqliteException(
        extendedResultCode: 26,
        message: 'x',
      );
      for (final (LedgerOpenRefused r, String todo, String code)
          in <(LedgerOpenRefused, String, String)>[
            (
              _refused(LedgerFile.live, LedgerOpenKind.newerThanApp),
              LedgerOpenRefusalText.appTooOld.todo,
              'LEDGER_NEWER_THAN_APP',
            ),
            (
              _refused(LedgerFile.live, LedgerOpenKind.migrationMissing),
              LedgerOpenRefusalText.askSupport.todo,
              'LEDGER_MIGRATION_MISSING',
            ),
            (
              _refused(LedgerFile.live, LedgerOpenKind.migrationFailed, damage),
              LedgerOpenRefusalText.checkStorage.todo,
              'LEDGER_MIGRATION_FAILED',
            ),
            (
              _refused(LedgerFile.sim, LedgerOpenKind.bodyMismatch),
              LedgerOpenRefusalText.askSupport.todo,
              'LEDGER_BODY_MISMATCH',
            ),
            (
              _refused(LedgerFile.sim, LedgerOpenKind.notOurs),
              LedgerOpenRefusalText.askSupport.todo,
              'LEDGER_NOT_OURS',
            ),
            (
              _refused(),
              LedgerOpenRefusalText.checkStorage.todo,
              'DB_OPEN_FAILED',
            ),
            (
              _refused(LedgerFile.sim, LedgerOpenKind.openFailed, damage),
              LedgerOpenRefusalText.checkStorage.todo,
              'DB_OPEN_FAILED',
            ),
            (
              _refused(LedgerFile.live, LedgerOpenKind.openFailed, damage),
              LedgerOpenRefusalText.damagedLedger.todo,
              'DB_OPEN_FAILED',
            ),
            // 🔴 종류가 없는 던짐(폴더를 못 만듦 등) = «열리지 않았다».
            (
              LedgerOpenRefused(LedgerFile.live, StateError('x')),
              LedgerOpenRefusalText.checkStorage.todo,
              'DB_OPEN_FAILED',
            ),
          ]) {
        refusal.value = r;
        await tester.pump();
        expect(_texts(tester), <String>[
          _id,
          LedgerOpenRefusalText.title,
          LedgerOpenRefusalText.keepData,
          todo,
          code,
        ]);
      }
    });

    testWidgets('🔴 경로 · SQL · 까닭의 글 · X1 안내 문장 · 버튼 0', (
      WidgetTester tester,
    ) async {
      await pump(tester, ValueNotifier<LedgerOpenRefused?>(_refused()));
      final String all = _texts(tester).join('\n');
      for (final String no in <String>[
        '비밀',
        'SELECT',
        'sqlite',
        kBoundaryX1Headline,
      ]) {
        expect(all, isNot(contains(no)), reason: no);
      }
      expect(find.byType(ButtonStyleButton), findsNothing);
      expect(find.byType(InkWell), findsNothing);
      expect(find.byType(GestureDetector), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('🔴 다음 깨어남이 열면 걷는다 · 다시 못 열면 다시 말한다', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<LedgerOpenRefused?> refusal =
          ValueNotifier<LedgerOpenRefused?>(_refused());
      await pump(tester, refusal);
      expect(find.text(_line), findsOneWidget);
      refusal.value = null;
      await tester.pump();
      expect(_texts(tester), <String>[_id]);
      refusal.value = _refused(LedgerFile.live);
      await tester.pump();
      expect(find.text(_line), findsOneWidget);
    });

    testWidgets('좁은 화면 · 큰 글자에서도 넘치지 않는다', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, ValueNotifier<LedgerOpenRefused?>(_refused()));
      expect(find.text(_line), findsOneWidget);
      expect(tester.takeException(), isNull);
      // 🔵 넘치는 만큼은 밀어서 읽는다 — 코드까지 닿는다.
      await tester.scrollUntilVisible(find.text('DB_OPEN_FAILED'), 80);
      expect(find.text('DB_OPEN_FAILED').hitTestable(), findsOneWidget);
    });
  });

  group('셸(실행 묶음이 선 뒤)', () {
    late FakeClock clock;
    late Directory dir;
    late LedgerFiles files;
    late OperatorRuntime rt;
    late ProviderContainer container;
    late ValueNotifier<LedgerOpenRefused?> refusal;
    bool disposed = false;

    setUp(() {
      disposed = false;
      clock = FakeClock(kst(2026, 12, 22, 9, 30));
      dir = tempLedgerDir();
      files = openFiles(dir, clock);
      rt = OperatorRuntime(files: files, clock: clock);
      container = ProviderContainer(overrides: operatorShellOverrides(rt));
      refusal = ValueNotifier<LedgerOpenRefused?>(null);
    });
    tearDown(() {
      if (!disposed) container.dispose();
      files.close();
    });

    Future<void> pump(WidgetTester tester, {bool onboarded = true}) async {
      if (onboarded) {
        writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
      }
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AutoAlphaQuantOperatorApp(shell: true, refusal: refusal),
        ),
      );
      await tester.pump();
    }

    Future<void> ready(WidgetTester tester) async {
      final EngineBoot b = (await tester.runAsync(
        () => bootEngine(files, clock: clock),
      ))!;
      rt.view.value = operatorViewOf(b, files);
      await tester.pump();
      await tester.pump();
    }

    // 읽기 모델의 주기 신호(1분)가 남지 않게 — 화면을 걷고 주입을 닫는다.
    Future<void> done(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      disposed = true;
    }

    testWidgets('🔴 live 거부(화면 상태 없음) = 끝없는 뼈대 대신 까닭 → 열리면 셸', (
      WidgetTester tester,
    ) async {
      await pump(tester);
      expect(find.byType(ShellRoot), findsOneWidget);
      refusal.value = _refused(LedgerFile.live);
      await tester.pump();
      expect(find.byType(OperatorStub), findsOneWidget);
      expect(find.text(_line), findsOneWidget);
      expect(
        find.text(LedgerOpenRefusalText.checkStorage.todo),
        findsOneWidget,
        reason: '까닭을 그대로 건넨다',
      );
      expect(find.byType(ShellRoot), findsNothing);
      refusal.value = null;
      await ready(tester);
      expect(find.byType(OperatorStub), findsNothing);
      expect(find.byType(ShellRoot), findsOneWidget);
      await done(tester);
    });

    testWidgets('🔴 화면 상태가 선 셸은 치우지 않는다 · 상태가 없어지면 까닭을 말한다', (
      WidgetTester tester,
    ) async {
      await pump(tester);
      await ready(tester);
      refusal.value = _refused(LedgerFile.live);
      await tester.pump();
      expect(find.byType(ShellRoot), findsOneWidget);
      expect(find.byType(OperatorStub), findsNothing);
      rt.view.value = null;
      await tester.pump();
      expect(find.byType(OperatorStub), findsOneWidget);
      await done(tester);
    });

    testWidgets('🔴 온보딩 중이면 온보딩 화면 그대로(복구 · 입력을 치우지 않는다)', (
      WidgetTester tester,
    ) async {
      refusal.value = _refused(LedgerFile.live);
      await pump(tester, onboarded: false);
      await tester.pump();
      expect(find.byType(OnboardingStart), findsOneWidget);
      expect(find.byType(OperatorStub), findsNothing);
      await done(tester);
    });

    testWidgets('까닭이 없으면 셸 그대로(뼈대) · 알림 자리가 없어도 선다', (
      WidgetTester tester,
    ) async {
      await pump(tester);
      expect(find.byType(ShellRoot), findsOneWidget);
      expect(find.byType(OperatorStub), findsNothing);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      await tester.pump();
      expect(find.byType(ShellRoot), findsOneWidget);
      await done(tester);
    });
  });
}
