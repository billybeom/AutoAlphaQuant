// 🆕 R371(설계 13 §8 · 01 §8 미결 452) — 엔진이 멈추면 운영 폰 화면에 «오래된 데이터»가 제때 뜬다 · 멀쩡한 화면에는 서지 않는다.
//
// 🔴 전부 연습 자료 — 실 SQLite(임시 폴더) · 가짜 시계 · 실키 · 실 서비스 0.
// 🔴 훑기 = 조립 등록부의 모든 본문 + 핸드북 쪽을 하나씩 열어 두고 기한(26시간)을 1분 걸음으로 넘긴다 — 서야 하는 화면
//    ([_frozen])만 서고 나머지는 0(새 본문이 관측을 새로 하지 않으면 여기서 걸린다).
// 🔵 기한을 넘기는 1분 걸음에서는 값이 하나도 바뀌지 않는다(날짜는 앞에서 이미 넘겼다) — 다시 그릴 사건 = 박자뿐이다.

import 'dart:async';

import 'package:app_operator_android/app/operator_clock.dart';
import 'package:app_operator_android/app/operator_reread.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:core_engine/core_engine.dart'
    show DeviceRiskFacts, alertInboxOf, kReconStaleAfter;
import 'package:data_sync/data_sync.dart'
    show SqliteAlertRepository, SqliteAlertSink, storedAlerts;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart' show shellLinkOpenerProvider;

import '../engine/support.dart';

/// 관측이 «마지막 활동 · 마지막 대사»이거나 한 번만 읽는 본문 — 엔진이 멈춘 채 기한이 지나면 표지가 서야 한다.
const Set<String> _frozen = <String>{
  AppRoutes.opsRhythm,
  AppRoutes.ledgerDiffs,
  AppRoutes.ledgerRepairs,
  // 한 번 읽는 리포트(다시 읽지 않는다 — 열어 둔 값은 정말로 그때 값이다).
  AppRoutes.reportAnnual,
  AppRoutes.reportArchive,
  AppRoutes.ledgerExecutionGap,
  AppRoutes.ledgerExecutionGapMonth,
};

final Finder _stale = find.textContaining('오래된 데이터');

/// 조립 앱 하나(연습 원장) — 화면을 열고 시각을 흘린다.
class _World {
  _World(this.tester) {
    files = openFiles(tempLedgerDir(), clock);
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceProbe: () async => DeviceRiskFacts(
        measuredAtUtc: clock.nowUtc(),
        storageFreeBytes: 3100000000,
      ),
    );
    container = ProviderContainer(overrides: operatorShellOverrides(rt));
  }

  final WidgetTester tester;
  final FakeClock clock = FakeClock(kst(2026, 12, 22, 9, 30));
  late final LedgerFiles files;
  late final OperatorRuntime rt;
  late final ProviderContainer container;

  String get _now => clock.nowUtc().toIso8601String();

  /// 엔진이 돌았다(잡 끝 · 대사 끝).
  void engineRan(String id, {bool recon = true}) {
    files.sim.execute(
      'INSERT INTO job_run (rid, check_name, session_day, started_at, finished_at, status) '
      "VALUES (?, 'sim-auto-kr_order', '2026-12-22', ?, ?, 'SUCCESS')",
      <Object?>[id, _now, _now],
    );
    files.sim.execute(
      'INSERT INTO reconciliation_log (recon_id, run_at, matched, discrepancies, action_taken) '
      "SELECT ?, ?, 1, '{}', 'MATCHED' WHERE ? = 1",
      <Object?>['rc-$id', _now, recon ? 1 : 0],
    );
  }

  /// 앱을 띄운다(홈) → 알림 하나의 id.
  Future<String> launch({bool recon = true}) async {
    files.sim.execute(
      'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
      <Object?>[OperatingMode.autoTrade.wire, _now, _now],
    );
    engineRan('r0', recon: recon);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AutoAlphaQuantOperatorApp(shell: true),
      ),
    );
    writeSimMode(files.sim, clock);
    await tester.runAsync(() async {
      await SqliteAlertSink(
        files.sim,
        clock: clock,
      ).emit('sim-auto-daily_reconcile', <String>{AlertCodes.reconMismatch});
      rt.view.value = operatorViewOf(
        await bootEngine(files, clock: clock),
        files,
      );
    });
    final String alertId = alertInboxOf(
      rows: storedAlerts(files.sim),
      nowUtc: clock.nowUtc(),
    ).first.alertId;
    await settle();
    expect(tester.takeException(), isNull);
    return alertId;
  }

  /// 앱을 띄우고 [link] 를 연다.
  Future<void> open(String link, {bool recon = true}) async {
    final String alertId = await launch(recon: recon);
    container
        .read(shellLinkOpenerProvider)
        .open(link.replaceFirst(':alertId', alertId));
    await settle();
    // 화면 전환이 끝난 다음 프레임에야 뒤 화면(홈)이 가려진다 — 홈의 표지를 이 화면 것으로 세지 않게.
    await settle();
    expect(tester.takeException(), isNull);
  }

  /// 파일 · 원장 읽기(실제 이벤트 루프)가 끝나 화면에 닿게.
  Future<void> settle() async {
    for (int i = 0; i < 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// 1분씩 [n] 번 — 시계 · 타이머가 함께 흐른다.
  Future<void> minutes(int n) async {
    for (int i = 0; i < n; i++) {
      clock.now = clock.now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      await settle();
    }
  }

  /// 기한 5분 앞까지 — 반나절씩 두 번 건너뛰고(날짜 바뀜 · 다시 읽기는 여기서 끝난다) 그때마다 주기를 돌린다.
  Future<void> nearDeadline() async {
    final DateTime opened = clock.now;
    for (final Duration at in <Duration>[
      kReconStaleAfter ~/ 2,
      kReconStaleAfter - const Duration(minutes: 10),
    ]) {
      clock.now = opened.add(at);
      await minutes(2);
    }
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    files.close();
  }
}

/// 등록 라우트 → 열 링크(이름 칸 채우기).
String _link(String pattern) => pattern
    .replaceFirst(':yyyyMm', '2026-11')
    .replaceFirst(':runbookId', 'host-lost');

void main() {
  tearDownAll(deleteTempDirs);

  group('훑기 — 엔진이 멈춘 채 기한을 넘긴다', () {
    for (final String at in <String>[
      ...kOperatorRouteBodies.byPattern.keys,
      'handbook://sleeves/sleeve-b',
    ]) {
      final bool frozen = _frozen.contains(at);
      testWidgets('$at → 표지 ${frozen ? '선다' : '0'}', (
        WidgetTester tester,
      ) async {
        final _World w = _World(tester);
        await w.open(_link(at));
        expect(_stale, findsNothing, reason: '막 열었다');
        await w.nearDeadline();
        expect(_stale, findsNothing, reason: '기한 앞');
        await w.minutes(9);
        expect(_stale, frozen ? findsOneWidget : findsNothing);
        await w.close();
      });
    }
  });

  testWidgets('🔴 운영 홈 — 표지는 «기한 + 1분» 안에 서고, 엔진이 다시 돌면 걷힌다', (
    WidgetTester tester,
  ) async {
    final _World w = _World(tester);
    await w.launch();
    final DateTime last = w.clock.now;
    await w.nearDeadline();
    int n = 0;
    while (_stale.evaluate().isEmpty && n < 30) {
      await w.minutes(1);
      n++;
    }
    final Duration over = w.clock.now.difference(last) - kReconStaleAfter;
    expect(over, greaterThan(Duration.zero));
    expect(over, lessThanOrEqualTo(kOperatorClockBeat));
    await tester.runAsync(() async => w.engineRan('r1'));
    await w.minutes(1);
    expect(_stale, findsNothing);
    await w.close();
  });

  for (final String at in <String>[
    AppRoutes.ledgerDiffs,
    AppRoutes.ledgerRepairs,
  ]) {
    testWidgets('🔴 대사 기록이 아직 없다(관측 = 읽은 순간) → $at 표지 0', (
      WidgetTester tester,
    ) async {
      final _World w = _World(tester);
      await w.open(at, recon: false);
      await w.nearDeadline();
      await w.minutes(9);
      expect(_stale, findsNothing);
      await w.close();
    });
  }

  group('박자', () {
    int beats(_World w) => w.container.read(operatorClockBeatProvider);

    void go(WidgetTester tester, List<AppLifecycleState> path) =>
        path.forEach(tester.binding.handleAppLifecycleStateChanged);

    testWidgets('🔴 앞 화면일 때만 1분마다 · 뒤로 가면 0 · 덮임(inactive)은 있던 대로 · 사라지면 0', (
      WidgetTester tester,
    ) async {
      final _World w = _World(tester);
      await w.launch();
      final int at = beats(w);
      await tester.pump(kOperatorClockBeat);
      expect(beats(w), at + 1);
      go(tester, <AppLifecycleState>[AppLifecycleState.inactive]);
      await tester.pump(kOperatorClockBeat);
      expect(beats(w), at + 2);
      go(tester, <AppLifecycleState>[
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await tester.pump(kOperatorClockBeat * 5);
      expect(beats(w), at + 2);
      go(tester, <AppLifecycleState>[
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump();
      expect(beats(w), at + 2, reason: '돌아온 순간에는 울리지 않는다');
      await tester.pump(kOperatorClockBeat);
      expect(beats(w), at + 3);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(kOperatorClockBeat * 3);
      expect(beats(w), at + 3);
      await w.close();
    });

    for (final (String at, bool stale) in <(String, bool)>[
      (AppRoutes.holdingsOverview, false),
      (AppRoutes.opsRhythm, true),
    ]) {
      testWidgets(
        '🔴 기기가 30시간 잔 뒤 돌아옴 → $at 돌아온 순간 0 · 1분 뒤 ${stale ? '표지' : '0'}',
        (WidgetTester tester) async {
          final _World w = _World(tester);
          await w.open(at);
          go(tester, <AppLifecycleState>[
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
          ]);
          // 자는 동안 타이머는 흐르지 않고 벽시계만 간다.
          w.clock.now = w.clock.now.add(const Duration(hours: 30));
          go(tester, <AppLifecycleState>[
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]);
          await tester.pump();
          expect(_stale, findsNothing);
          await w.minutes(1);
          expect(_stale, stale ? findsOneWidget : findsNothing);
          await w.close();
        },
      );
    }
  });

  group('기한 전에 다시 읽기', () {
    testWidgets(
      '🔴 기한의 절반까지는 그대로 · 지나면 한 번 · 표가 바뀌어 읽으면 나이가 새로 선다 · 그만 들으면 0',
      (WidgetTester tester) async {
        final FakeClock clock = FakeClock(kst(2026, 12, 22, 9, 30));
        final List<StreamController<int>> opened = <StreamController<int>>[];
        final List<int> got = <int>[];
        final List<Object> errors = <Object>[];
        final StreamSubscription<int> sub = rereadBeforeStale<int>(
          () {
            opened.add(StreamController<int>()..add(opened.length));
            return opened.last.stream;
          },
          clock: clock,
          staleAfter: const Duration(hours: 10),
        ).listen(got.add, onError: errors.add);
        Future<void> pass(Duration d) async {
          clock.now = clock.now.add(d);
          await tester.pump(const Duration(minutes: 1));
        }

        await tester.pump();
        expect(got, <int>[0]);
        await pass(const Duration(hours: 4, minutes: 59));
        expect(opened, hasLength(1));
        // 표가 바뀌어 새 값 — 나이는 여기서 다시 센다.
        opened.single.add(7);
        await tester.pump();
        await pass(const Duration(hours: 4, minutes: 59));
        expect(opened, hasLength(1));
        await pass(const Duration(minutes: 1));
        expect(opened, hasLength(2));
        expect(opened.first.hasListener, isFalse);
        expect(got, <int>[0, 7, 1]);
        opened.last.addError('읽기 실패');
        await tester.pump();
        expect(errors, <Object>['읽기 실패']);
        // 취소의 끝은 가짜 시간 안에서 기다리지 않는다(기다리면 멈춘다).
        unawaited(sub.cancel());
        await tester.pump();
        expect(opened.last.hasListener, isFalse);
        await pass(const Duration(hours: 9));
        expect(opened, hasLength(2));
      },
    );

    testWidgets('🔴 R484 — 읽기에 실패하면 기한을 기다리지 않고 1분마다 다시 연다 · 읽히면 그만둔다', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = FakeClock(kst(2027, 2, 1, 9, 30));
      final List<StreamController<int>> opened = <StreamController<int>>[];
      bool broken = true;
      final List<Object> got = <Object>[];
      final StreamSubscription<int> sub = rereadBeforeStale<int>(
        () {
          final StreamController<int> c = StreamController<int>();
          broken ? c.addError('실패') : c.add(opened.length);
          opened.add(c);
          return c.stream;
        },
        clock: clock,
        staleAfter: const Duration(hours: 10),
      ).listen(got.add, onError: got.add);
      await tester.pump();
      expect(got, <Object>['실패']);
      await tester.pump(const Duration(minutes: 1));
      expect(got, <Object>['실패', '실패']);
      expect(opened.first.hasListener, isFalse);
      broken = false;
      await tester.pump(const Duration(minutes: 1));
      expect(got, <Object>['실패', '실패', 2]);
      await tester.pump(const Duration(minutes: 5));
      expect(opened, hasLength(3), reason: '읽혔으면 표가 바뀔 때까지 그대로');
      unawaited(sub.cancel());
      await tester.pump();
    });

    test('🔴 R484 — 탭의 알림 점이 읽는 목록도 이 길을 지난다(값 = data_sync 읽기 그대로)', () async {
      final FakeClock clock = FakeClock(kst(2026, 12, 22, 9, 30));
      final LedgerFiles files = openFiles(tempLedgerDir(), clock);
      addTearDown(files.close);
      await SqliteAlertSink(files.sim, clock: clock).emit(
        'sim-auto-daily_reconcile',
        <String>{AlertCodes.reconMismatch, AlertCodes.resumeCompleted},
      );
      final SqliteAlertRepository of = SqliteAlertRepository(
        files.sim,
        clock: clock,
      );
      final OperatorAlertRepository op = OperatorAlertRepository(
        files.sim,
        clock: clock,
      );
      for (final AlertLevel? min in <AlertLevel?>[null, AlertLevel.p0]) {
        expect(
          await op.watchInbox(min: min).first,
          await of.watchInbox(min: min).first,
        );
      }
    });

    test('🔴 알림 센터의 «P0 만»은 그대로 넘어간다(값 = data_sync 읽기 그대로)', () async {
      final FakeClock clock = FakeClock(kst(2026, 12, 22, 9, 30));
      final LedgerFiles files = openFiles(tempLedgerDir(), clock);
      addTearDown(files.close);
      await SqliteAlertSink(files.sim, clock: clock).emit(
        'sim-auto-daily_reconcile',
        <String>{AlertCodes.reconMismatch, AlertCodes.resumeCompleted},
      );
      final SqliteAlertRepository of = SqliteAlertRepository(
        files.sim,
        clock: clock,
      );
      final OperatorAlertRepository op = OperatorAlertRepository(
        files.sim,
        clock: clock,
      );
      final AlertCenterVm p0 = await op.watchCenter(p0Only: true).first;
      final AlertCenterVm all = await op.watchCenter(p0Only: false).first;
      expect(p0, await of.watchCenter(p0Only: true).first);
      expect(all, await of.watchCenter(p0Only: false).first);
      expect(p0, isNot(all));
    });
  });
}
