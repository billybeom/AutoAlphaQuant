// 🆕 미결 294 ⓒ(설계 13 §8 R375) — 실행 묶음을 화면에 붙이는 자리 — 실제 앱 루트 · 실 SQLite.
//
// 🔴 잡는 것: 붙기 전 = 빈 화면(까닭) · 뒤에 붙으면 그 자리에서 셸 · 온보딩 · 빈 화면 동안 온 링크를 잃지 않는다 · 붙이는 것 넷은 한 번씩 ·
//    뒤에서 붙으면 신뢰 시각 주기를 켜지 않는다.

import 'dart:io';

import 'package:app_operator_android/app/operator_mount.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show operatorRuntimeProvider;
import 'package:app_operator_android/app/operator_stub.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AppRoutes, LedgerFile, LedgerOpenRefusalText, OperatingMode;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart'
    show OnboardingStart, ShellLinkPage, ShellRoot;

import '../engine/support.dart';

/// 붙이는 자리에 무엇이 달렸나.
class _Recorded extends OperatorRuntime {
  _Recorded({required super.files, required super.clock, super.refreshTrusted});

  final Map<String, List<Future<void> Function()>> hooks =
      <String, List<Future<void> Function()>>{};

  void _add(String name, Future<void> Function() run) =>
      (hooks[name] ??= <Future<void> Function()>[]).add(run);

  @override
  void attachReadModelPush(Future<void> Function() push) {
    _add('read_model', push);
    super.attachReadModelPush(push);
  }

  @override
  void attachOpsPush(Future<void> Function() push) {
    _add('ops', push);
    super.attachOpsPush(push);
  }

  @override
  void attachArchive(Future<void> Function() run) {
    _add('archive', run);
    super.attachArchive(run);
  }
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late LedgerFiles files;
  late OperatorMount mount;
  late ValueNotifier<LedgerOpenRefused?> refusal;
  bool closed = false;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 22, 9, 30));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    mount = OperatorMount();
    refusal = ValueNotifier<LedgerOpenRefused?>(null);
    closed = false;
  });
  tearDown(() {
    if (!closed) mount.now.value?.container.dispose();
    files.close();
  });

  _Recorded runtime({Future<bool> Function()? refreshTrusted}) =>
      _Recorded(files: files, clock: clock, refreshTrusted: refreshTrusted);

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(OperatorMountView(mount: mount, refusal: refusal));
    await tester.pump();
  }

  /// 엔진 깨어남이 끝난 것처럼 — 기동 판정으로 화면 상태를 세운다.
  Future<void> wake(WidgetTester tester, OperatorRuntime rt) async {
    final EngineBoot b = (await tester.runAsync(
      () => bootEngine(files, clock: clock),
    ))!;
    rt.view.value = operatorViewOf(b, files);
    await tester.idle(); // 기기에서도 다음 프레임은 스트림이 값을 낸 뒤에 온다.
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  // 읽기 모델의 주기 신호(1분)가 남지 않게 — 화면을 걷고 주입을 닫는다.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    mount.now.value?.container.dispose();
    closed = true;
  }

  final LedgerOpenRefused refused = LedgerOpenRefused(
    LedgerFile.sim,
    StateError('x'),
  );

  testWidgets('🔴 붙기 전 = 빈 화면(까닭) → 뒤에 붙으면 그 자리에서 셸', (
    WidgetTester tester,
  ) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    refusal.value = refused;
    await pump(tester);
    expect(find.byType(OperatorStub), findsOneWidget);
    expect(find.text(LedgerOpenRefusalText.title), findsOneWidget);

    final OperatorRuntime rt = runtime();
    mount.attach(rt);
    expect(
      mount.now.value!.container.read(operatorRuntimeProvider),
      same(rt),
      reason: '화면의 주입 = 붙은 묶음',
    );
    await tester.pump();
    expect(
      find.text(LedgerOpenRefusalText.title),
      findsOneWidget,
      reason: '엔진이 원장을 다 볼 때까지 까닭을 걷지 않는다',
    );
    refusal.value = null;
    await wake(tester, rt);
    expect(find.byType(OperatorStub), findsNothing);
    expect(find.byType(ShellRoot), findsOneWidget);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('붙기 전 · 까닭 없음 = 타깃 식별 한 줄 → 온보딩 전 원장이면 온보딩', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(find.byType(OperatorStub), findsOneWidget);
    expect(find.text(LedgerOpenRefusalText.title), findsNothing);
    mount.attach(runtime());
    for (int i = 0; i < 3; i++) {
      await tester.pump();
    }
    expect(find.byType(OnboardingStart), findsOneWidget);
    await done(tester);
  });

  testWidgets('🔴 빈 화면 동안 온 링크 = 쥐었다가 셸이 서면 한 번 연다', (
    WidgetTester tester,
  ) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    await pump(tester);
    mount.onLink(AppRoutes.alertsInbox);
    await tester.pump();
    expect(find.byType(ShellLinkPage), findsNothing);
    final OperatorRuntime rt = runtime();
    mount.attach(rt);
    await wake(tester, rt);
    expect(
      tester.widget<ShellLinkPage>(find.byType(ShellLinkPage)).link,
      AppRoutes.alertsInbox,
    );
    await done(tester);
  });

  testWidgets('🔴 온보딩 전에 온 링크도 붙은 뒤 연다(화면 상태는 서지 않는다)', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    mount.onLink(AppRoutes.alertsInbox);
    mount.attach(runtime());
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(
      tester
          .widgetList<ShellLinkPage>(
            find.byType(ShellLinkPage, skipOffstage: false),
          )
          .map((ShellLinkPage p) => p.link),
      contains(AppRoutes.alertsInbox),
    );
    await done(tester);
  });

  testWidgets('🔴 깨어남 뒤 셋(읽기 모델 · 공유 표 · 아카이브) = 붙을 때 한 번씩 · 돌려도 던지지 않는다', (
    WidgetTester tester,
  ) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    final _Recorded rt = runtime();
    mount.attach(rt);
    expect(
      rt.hooks.map(
        (String k, List<Future<void> Function()> v) =>
            MapEntry<String, int>(k, v.length),
      ),
      <String, int>{'read_model': 1, 'ops': 1, 'archive': 1},
    );
    await tester.runAsync(rt.pushReadModelsOnce);
    await done(tester);
  });

  testWidgets('🔴 신뢰 시각 — 앞에서 붙으면 바로 · 뒤에서 붙으면 앞으로 올 때 켠다 · 뒤로 가면 끈다', (
    WidgetTester tester,
  ) async {
    int measured = 0;
    Future<bool> refresh() async {
      measured++;
      return true;
    }

    void go(AppLifecycleState s) =>
        tester.binding.handleAppLifecycleStateChanged(s);
    go(AppLifecycleState.resumed);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.paused);
    mount.attach(runtime(refreshTrusted: refresh));
    await tester.pump(const Duration(minutes: 5));
    expect(measured, 0);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.resumed);
    expect(measured, 1);
    await tester.pump(const Duration(minutes: 2));
    expect(measured, 2);

    final OperatorMount front = OperatorMount();
    front.attach(runtime(refreshTrusted: refresh));
    expect(measured, 3);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 5));
    expect(measured, 3);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.resumed);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.paused);
    front.now.value!.container.dispose();
    await done(tester);
  });
}
