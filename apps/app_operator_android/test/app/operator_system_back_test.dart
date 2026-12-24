// 🆕 R395 — 안드로이드 뒤로(버튼 · 밀기)가 왼쪽 위 화살표와 같은 차례로 걷는다 — 실제 앱 루트 · 실 SQLite.
//
// 🔴 잡는 것: 온보딩 · 셸 어디서든 열린 화면이 있으면 앱을 내리지 않는다 · 걷을 화면이 없을 때만(온보딩 첫 화면 · 홈 탭) 앱을 내린다.
//    (비상 화면 = `operator_stub_test.dart` R367)
// 🔴 창만 닫혔다 다시 열린 때(엔진은 FGS 가 살려 둔다) — 새 창은 «뒤로를 앱이 받는다»를 모른다 → 앞으로 올 때마다 다시 알린다.
// 🔴 창 없이 먼저 깨어난 때(설치 · 재부팅 · 알람 뒤 첫 열기) — 시계 · 배터리 글자색도 창이 생긴 뒤 다시 보낸다.

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AppRoutes, OperatingMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart'
    show
        OnboardingStart,
        ShellLinkPage,
        ShellRoot,
        shellLinkOpenerProvider,
        shellTabIndexProvider;

import '../engine/support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late OperatorRuntime rt;
  late ProviderContainer container;
  late int left;
  late List<bool> told;
  late List<Object?> bar;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 23, 14, 0));
    files = openFiles(tempLedgerDir(), clock);
    rt = OperatorRuntime(files: files, clock: clock);
    container = ProviderContainer(overrides: operatorShellOverrides(rt));
    left = 0;
    told = <bool>[];
    bar = <Object?>[];
  });
  tearDown(() => files.close());

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final TestDefaultBinaryMessenger m = tester.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      switch (c.method) {
        case 'SystemNavigator.pop':
          left++;
        case 'SystemNavigator.setFrameworkHandlesBack':
          told.add(c.arguments as bool);
        case 'SystemChrome.setSystemUIOverlayStyle':
          bar.add(
            (c.arguments as Map<Object?, Object?>)['statusBarIconBrightness'],
          );
      }
      return null;
    });
    addTearDown(
      () => m.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AutoAlphaQuantOperatorApp(shell: true),
      ),
    );
    await settle(tester);
  }

  Future<void> open(WidgetTester tester, String link) async {
    container.read(shellLinkOpenerProvider).open(link);
    await settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  // 읽기 모델의 주기 신호가 남지 않게 — 화면을 걷고 주입을 닫는다.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }

  Finder pages() => find.byType(ShellLinkPage, skipOffstage: false);

  testWidgets('🔴 온보딩 — 뒤로 = 앞 단계 화면 · 첫 화면에서만 앱을 내린다', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(find.byType(OnboardingStart), findsOneWidget);
    await open(tester, AppRoutes.onboardingModePick);
    await open(tester, AppRoutes.opsRunbooks);
    expect(pages(), findsNWidgets(3));

    await back(tester);
    expect(pages(), findsNWidgets(2));
    await back(tester);
    expect(pages(), findsOneWidget);
    expect(find.byType(OnboardingStart), findsOneWidget);
    expect(left, 0);

    await back(tester);
    expect(left, 1);
    await done(tester);
  });

  testWidgets('🔴 셸 — 뒤로 = 앞 화면 → 있던 탭 → 홈 탭 · 홈 탭에서만 앱을 내린다', (
    WidgetTester tester,
  ) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    final EngineBoot b = (await tester.runAsync(
      () => bootEngine(files, clock: clock),
    ))!;
    rt.view.value = operatorViewOf(b, files);
    await pump(tester);
    expect(find.byType(ShellRoot), findsOneWidget);
    container.read(shellTabIndexProvider.notifier).state = 4;
    await settle(tester);
    await open(tester, AppRoutes.settingsConnections);
    await open(tester, AppRoutes.opsRunbooks);
    expect(pages(), findsNWidgets(2));

    await back(tester);
    expect(pages(), findsOneWidget);
    await back(tester);
    expect(pages(), findsNothing);
    expect(container.read(shellTabIndexProvider), 4);
    await back(tester);
    expect(container.read(shellTabIndexProvider), 0);
    expect(left, 0);

    await back(tester);
    expect(left, 1);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('🔴 창이 닫혔다 다시 열리면 «뒤로를 앱이 받는다»를 새 창에 다시 알린다 — 지금 값 그대로', (
    WidgetTester tester,
  ) async {
    void life(List<AppLifecycleState> to) =>
        to.forEach(tester.binding.handleAppLifecycleStateChanged);
    const List<AppLifecycleState> closed = <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ];
    addTearDown(() => life(<AppLifecycleState>[AppLifecycleState.resumed]));
    life(<AppLifecycleState>[AppLifecycleState.resumed]);
    await pump(tester);

    // 열린 화면이 있을 때 닫힘 → 다시 엶.
    await open(tester, AppRoutes.onboardingModePick);
    expect(told.last, isTrue);
    life(closed);
    told.clear();
    life(<AppLifecycleState>[AppLifecycleState.resumed]);
    await settle(tester);
    expect(told, <bool>[true]);

    // 창이 없는 동안 걷힌 화면은 다시 열린 뒤에 그려진다 — 마지막 답 = 걷힌 뒤의 값(앱이 받지 않음).
    life(closed);
    await back(tester);
    told.clear();
    life(<AppLifecycleState>[AppLifecycleState.resumed]);
    await settle(tester);
    expect(pages(), findsOneWidget);
    expect(told.last, isFalse);
    await done(tester);
  });

  testWidgets('🔴 창 없이 먼저 그려진 앱 — 창이 처음 열릴 때 시계 · 배터리 글자색을 다시 보낸다', (
    WidgetTester tester,
  ) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    final EngineBoot b = (await tester.runAsync(
      () => bootEngine(files, clock: clock),
    ))!;
    rt.view.value = operatorViewOf(b, files);
    await pump(tester);
    expect(find.byKey(const Key('s01-band')), findsOneWidget);
    expect(bar, isNotEmpty); // 받을 창이 없을 때 나간 첫 색.

    bar.clear();
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(bar, <Object?>['Brightness.dark']);
    await done(tester);
  });
}
