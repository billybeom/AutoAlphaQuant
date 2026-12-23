// 🆕 R347 — 뷰어 셸 조립: 라우트 본문(등록 · 뺌) · 칸 · 명령 = 닫힌 쪽(252) · 킬스위치 칸 = 막힌 표지.
// 🆕 R354(01 §8 미결 400 ⓑ · 394 ⓐ) — J-4 blind 채점 등록(판정 뒤) · 명령 칸 = J-4 창구만 · 킬스위치 칸 = 판정 표지.

import 'package:app_viewer_ios/viewer_app.dart' show viewerNoticeLookOf;
import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_commands.dart';
import 'package:app_viewer_ios/viewer_shell.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_analytics/ui_analytics.dart';
import 'package:ui_journal/ui_journal.dart';
import 'package:ui_safety/ui_safety.dart' show safetyKillCommandApiProvider;
import 'package:ui_settings/ui_settings.dart';
import 'package:ui_shell/ui_shell.dart';

import 'support/viewer_clocks.dart';
import 'support/viewer_commands.dart';
import 'support/viewer_sources.dart';

/// 뷰어가 그리는 라우트 — 이 표가 바뀌면 설계 13 §8 R347 VB 표도 바뀐다.
const Set<String> _registered = <String>{
  AppRoutes.alertsInbox,
  AppRoutes.alertDetail,
  AppRoutes.opsWatchdog,
  AppRoutes.opsRhythm,
  AppRoutes.opsDeviceRisk,
  AppRoutes.settingsHome,
  AppRoutes.settingsConnections,
  AppRoutes.settingsDevices,
  AppRoutes.settingsAllocation,
  AppRoutes.settingsOperations,
  AppRoutes.settingsDiagnostics,
  AppRoutes.holdingsOverview,
  AppRoutes.holdingsDetail,
  AppRoutes.holdingsAllocation,
  AppRoutes.journalTimeline,
  AppRoutes.journalDecision,
  AppRoutes.journalRead,
  AppRoutes.journalRebalance,
  AppRoutes.journalUnknownBoard,
  AppRoutes.journalBlindReview,
  AppRoutes.ledgerDiffs,
  AppRoutes.rebalancePreview,
  AppRoutes.rebalanceHistory,
  AppRoutes.rebalanceEvent,
  AppRoutes.reportAnnual,
  AppRoutes.reportMonthly,
  AppRoutes.reportArchive,
  AppRoutes.reportGoalPath,
  AppRoutes.performanceDrawdown,
  AppRoutes.ledgerExecutionGap,
  AppRoutes.ledgerExecutionGapMonth,
};

/// 까닭이 있는 뺌(docs/TARGETS.md · README §2 · 🆕 R354 = 01 §8 미결 394 · 411 · 412).
const Map<String, String> _excluded = <String, String>{
  AppRoutes.settingsCredentials: 'T-2 키 입력',
  AppRoutes.journalDraft: 'T-3 사전 저널 폼(iOS 가드 = 읽기 뷰)',
  AppRoutes.planDeposit: 'T-4 입금 플래너',
  AppRoutes.m5ReleaseGate: 'T-1 해제',
  AppRoutes.m5KillSwitch: '412 발동(T-1 화면 · 킬스위치 판정 창구 0)',
  AppRoutes.adviceInbox: '394 읽기 원천 0 · 만료 확인 = 운영 폰 전용 명령',
  AppRoutes.adviceFill: '운영 폰 전용 명령',
  AppRoutes.adviceSkip: '운영 폰 전용 명령',
  AppRoutes.performanceExplore: '411 명령 본문 시각 원천',
  AppRoutes.performanceContribution: '기본 구간 = 엔진 함수',
  AppRoutes.ledgerSelfReport: '운영 폰 실사',
  AppRoutes.ledgerRepairs: '운영 폰 정정',
  AppRoutes.ledgerEvent: '운영 폰 전용 명령(입출금 · 분배금 기록)',
};

/// 패턴의 인자 조각을 표본 값으로.
String _linkOf(String pattern) => pattern
    .split('/')
    .map((String s) => s.startsWith(':') ? 'p1' : s)
    .join('/');

Map<String, String> _paramsOf(String pattern) =>
    Map<String, String>.fromEntries(
      pattern
          .split('/')
          .where((String s) => s.startsWith(':'))
          .map((String s) => MapEntry<String, String>(s.substring(1), 'p1')),
    );

ProviderContainer _container(
  ReadModelSource source, [
  ViewerCommands? commands,
]) {
  final ProviderContainer c = ProviderContainer(
    overrides: viewerAppOverrides(
      ViewerReadModels(source: source, mode: viewerScreenModeBeforeKnown),
      serverClock: anchoredClock(),
      commands: commands ?? stallCommands(),
    ),
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> _pumpBody(
  WidgetTester tester,
  ReadModelSource source,
  WidgetBuilder body, {
  ViewerCommands? commands,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: viewerAppOverrides(
        ViewerReadModels(source: source, mode: viewerScreenModeBeforeKnown),
        serverClock: anchoredClock(),
        commands: commands ?? stallCommands(),
      ),
      child: MaterialApp(
        home: Scaffold(body: Builder(builder: body)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  group('라우트 본문', () {
    test('등록 = 읽기 화면 표 그대로 · 홈 = 운영 홈', () {
      expect(viewerRouteBodies.byPattern.keys.toSet(), _registered);
      expect(viewerRouteBodies.home, isNotNull);
    });

    test('뺀 것 = 등록 0(까닭 표)', () {
      for (final MapEntry<String, String> e in _excluded.entries) {
        expect(
          viewerRouteBodies.byPattern.containsKey(e.key),
          isFalse,
          reason: e.value,
        );
      }
      expect(_registered.intersection(_excluded.keys.toSet()), isEmpty);
    });

    test('등록 패턴 = 계약 라우트 · iOS 가드 = 열림', () {
      for (final String p in _registered) {
        expect(AppRoutes.all, contains(p));
        expect(
          shellGuardFor(p, ShellPlatform.iosViewer, OperatingMode.autoTrade),
          ShellGuard.open,
          reason: p,
        );
        expect(matchShellRoute(_linkOf(p))?.pattern, p);
      }
    });

    test('인자 있는 라우트 = 그 인자를 화면에 그대로', () {
      Object? argOf(Widget w) => switch (w) {
        AlertDetail(:final String alertId) => alertId,
        HoldingDetail(:final String holdingId) => holdingId,
        JournalDecisionDetail(:final String decisionId) => decisionId,
        JournalReadView(:final String decisionId) => decisionId,
        JournalTimeline(:final String? rebalanceEventId) => rebalanceEventId,
        RebalanceEventScreen(:final String rebalanceEventId) =>
          rebalanceEventId,
        MonthlyReportScreen(:final String yyyyMm) => yyyyMm,
        GoalPathScreen(:final String yyyyMm) => yyyyMm,
        ExecutionGapScreen(:final String? yyyyMm) => yyyyMm,
        _ => w.runtimeType,
      };
      final List<String> withArgs = _registered
          .where((String p) => p.contains('/:'))
          .toList();
      expect(withArgs, hasLength(9));
      for (final String p in withArgs) {
        final Widget w = viewerRouteBodies.byPattern[p]!(_paramsOf(p));
        expect(argOf(w), 'p1', reason: p);
        expect(
          viewerRouteBodies.byPattern[p]!(<String, String>{}),
          isA<Widget>(),
        );
      }
    });

    for (final (
          String name,
          ReadModelSource Function() source,
          ViewerCommands Function() commands,
        )
        in <(String, ReadModelSource Function(), ViewerCommands Function())>[
          ('불러오는 중', StallSource.new, stallCommands),
          ('읽기 실패', FailSource.new, stallCommands),
          ('불러오는 중 · 명령 열림', StallSource.new, _openCommands),
          ('읽기 실패 · 명령 열림', FailSource.new, _openCommands),
          ('불러오는 중 · 명령 닫힘', StallSource.new, _closedCommands),
        ]) {
      testWidgets('본문 전부 + 홈 = 뷰어 칸만으로 선다($name · 주입 안 된 칸 0)', (
        WidgetTester tester,
      ) async {
        final Map<String, Object?> thrown = <String, Object?>{};
        Future<void> check(String id, WidgetBuilder body) async {
          await _pumpBody(tester, source(), body, commands: commands());
          thrown[id] = tester.takeException();
        }

        for (final String p in _registered) {
          final ShellBodyBuilder b = viewerRouteBodies.byPattern[p]!;
          await check(p, (BuildContext _) => b(_paramsOf(p)));
        }
        await check('home', viewerRouteBodies.home!);
        expect(thrown.keys, hasLength(_registered.length + 1));
        expect(
          thrown.entries.where(
            (MapEntry<String, Object?> e) => e.value != null,
          ),
          isEmpty,
        );
      });
    }

    testWidgets('셸 링크 화면 = 등록 본문 · 미등록 = 자리 부재 · 해제 = 자리 부재', (
      WidgetTester tester,
    ) async {
      await _pumpBody(
        tester,
        StallSource(),
        (BuildContext _) =>
            const ShellRouteBody(link: AppRoutes.holdingsOverview),
      );
      expect(find.byType(HoldingsOverview), findsOneWidget);
      for (final String p in <String>[
        AppRoutes.m5ReleaseGate,
        AppRoutes.settingsCredentials,
        AppRoutes.m5KillSwitch,
      ]) {
        await _pumpBody(
          tester,
          StallSource(),
          (BuildContext _) => ShellRouteBody(link: p),
        );
        expect(
          find.byKey(const Key('s01-placeholder')),
          findsOneWidget,
          reason: p,
        );
      }
    });
  });

  group('칸', () {
    test('플랫폼 = iOS 뷰어 · 본문 표 · 시계 넷 = 같은 것', () {
      final ProviderContainer c = _container(StallSource());
      expect(c.read(shellPlatformProvider), ShellPlatform.iosViewer);
      expect(c.read(shellRouteBodiesProvider), same(viewerRouteBodies));
      final Clock clock = c.read(shellClockProvider);
      expect(clock, isA<ViewerFreshnessClock>());
      expect(c.read(journalClockProvider), same(clock));
      expect(c.read(analyticsClockProvider), same(clock));
      expect(c.read(settingsClockProvider), same(clock));
    });

    test('링크 열기 셋 = 셸 링크 열기 하나', () {
      final ProviderContainer c = _container(StallSource());
      final AppLinkOpener shell = c.read(shellLinkOpenerProvider);
      expect(c.read(journalLinkOpenerProvider), same(shell));
      expect(c.read(analyticsLinkOpenerProvider), same(shell));
      expect(c.read(settingsLinkOpenerProvider), same(shell));
    });

    test(
      '명령 칸 = J-4 창구 하나(R354) · 알림 확인 · 미리보기 · 조치 = null · 그 밖 창구 = 주입 0',
      () {
        final RecordingCommandApi api = RecordingCommandApi();
        final ProviderContainer c = _container(
          StallSource(),
          fixedCommands(const ViewerCommandOpen(RunMode.live), api),
        );
        expect(c.read(journalBlindReviewCommandApiProvider), same(api));
        expect(c.read(shellAlertCommandApiProvider), isNull);
        expect(c.read(analyticsWhatIfApiProvider), isNull);
        expect(c.read(settingsActionsProvider), isNull);
        for (final ProviderListenable<Object?> p
            in <ProviderListenable<Object?>>[
              analyticsCommandApiProvider,
              journalAdviceCommandApiProvider,
              safetyKillCommandApiProvider,
            ]) {
          expect(() => c.read(p), throwsA(anything), reason: '$p');
        }
        expect(api.calls, isEmpty);
      },
    );

    test('명령 판정 칸 = 조립이 넣은 스트림(R354)', () async {
      final ProviderContainer c = _container(
        StallSource(),
        fixedCommands(const ViewerCommandOpen(RunMode.live)),
      );
      expect(
        await c.read(viewerCommandGateProvider.future),
        const ViewerCommandOpen(RunMode.live),
      );
    });

    test('기기 시계 = UTC', () {
      final DateTime now = const ViewerDeviceClock().nowUtc();
      expect(now.isUtc, isTrue);
      expect(
        now.difference(DateTime.now().toUtc()).inSeconds.abs(),
        lessThan(5),
      );
    });
  });

  group('킬스위치 칸 = 명령 판정 표지(R354 · 발동 = 412)', () {
    Future<GateFeed> pumpSlot(WidgetTester tester) async {
      final GateFeed feed = GateFeed();
      addTearDown(feed.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: viewerCommandOverrides(feed.commands),
          child: MaterialApp(
            home: Scaffold(body: viewerOpsSlot(OpsSlotIds.killSwitch)),
          ),
        ),
      );
      await tester.pump();
      return feed;
    }

    void expectNoPress(WidgetTester tester) {
      final RawChip chip = tester.widget<RawChip>(find.byType(RawChip));
      expect(chip.onPressed, isNull);
      expect(chip.onSelected, isNull);
      expect(chip.onDeleted, isNull);
      expect(find.byType(ButtonStyleButton), findsNothing);
    }

    testWidgets('첫 값 전 = 막힌 표지 · 계약 글자 «모드 모름» · 누를 것 0', (
      WidgetTester tester,
    ) async {
      await pumpSlot(tester);
      expect(find.byKey(const Key('v01-kill-blocked')), findsOneWidget);
      expect(find.text(ModeMarkerText.unknown), findsOneWidget);
      expect(
        tester.widget<Tooltip>(find.byType(Tooltip)).message,
        ModeMarkerText.unknown,
      );
      expectNoPress(tester);
    });

    testWidgets('열림 = 계약 «운영 폰 실행 모드 · 실전» · 누를 것 0', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await pumpSlot(tester);
      feed.add(const ViewerCommandOpen(RunMode.live));
      await tester.pump();
      final String want =
          '${RunModeText.operatorFieldLabel} · ${RunModeText.live}';
      expect(viewerRunModeMarkerOf(RunMode.live), want);
      expect(find.byKey(const Key('v02-marker-open')), findsOneWidget);
      expect(find.text(want), findsOneWidget);
      expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, want);
      expect(find.byKey(const Key('v01-kill-blocked')), findsNothing);
      expectNoPress(tester);
    });

    testWidgets('닫힘 = 계약 한 줄(다섯 다 · 등급 아이콘) · 말줄임 · 폭 상한 · 누를 것 0', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await pumpSlot(tester);
      for (final ViewerCommandClosedReason r
          in ViewerCommandClosedReason.values) {
        feed.add(ViewerCommandClosed(r));
        await tester.pump();
        final Finder chip = find.byKey(const Key('v02-marker-closed'));
        expect(chip, findsOneWidget, reason: r.name);
        final Text label = tester.widget<Text>(
          find.descendant(of: chip, matching: find.byType(Text)),
        );
        expect(label.data, r.notice.headline);
        expect(label.maxLines, 1);
        expect(label.overflow, TextOverflow.ellipsis);
        expect(
          tester.widget<Tooltip>(find.byType(Tooltip)).message,
          r.notice.headline,
        );
        final ColorScheme cs = Theme.of(tester.element(find.byType(Scaffold)))
            .colorScheme;
        expect(
          find.descendant(
            of: chip,
            matching: find.byIcon(viewerNoticeLookOf(r.notice.level, cs).icon),
          ),
          findsOneWidget,
          reason: r.name,
        );
        expect(tester.getSize(chip).width, lessThanOrEqualTo(200));
        expect(find.byKey(const Key('v02-marker-open')), findsNothing);
        expectNoPress(tester);
      }
    });

    testWidgets('열림 → 닫힘 → 열림 · 오류 = 못 읽음 닫힘(앞 열림을 쓰지 않는다)', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await pumpSlot(tester);
      feed.add(const ViewerCommandOpen(RunMode.live));
      await tester.pump();
      expect(find.byKey(const Key('v02-marker-open')), findsOneWidget);
      feed.add(
        const ViewerCommandClosed(ViewerCommandClosedReason.runModeStale),
      );
      await tester.pump();
      expect(
        find.text(ViewerCommandGateText.runModeStale.headline),
        findsOneWidget,
      );
      feed.add(const ViewerCommandOpen(RunMode.live));
      await tester.pump();
      expect(find.byKey(const Key('v02-marker-open')), findsOneWidget);
      feed.addError(StateError('x'));
      await tester.pump();
      expect(find.byKey(const Key('v02-marker-open')), findsNothing);
      expect(
        find.text(ViewerCommandGateText.runModeUnreachable.headline),
        findsOneWidget,
      );
    });

    testWidgets('그 밖 칸 = 빈 자리', (WidgetTester tester) async {
      for (final String id in OpsSlotIds.values.where(
        (String s) => s != OpsSlotIds.killSwitch,
      )) {
        await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: viewerOpsSlot(id))),
        );
        expect(find.byKey(const Key('v01-slot-none')), findsOneWidget);
      }
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: viewerOpsSlot('NOT_A_SLOT'))),
      );
      expect(find.byKey(const Key('v01-slot-none')), findsOneWidget);
    });

    testWidgets('셸 링크 화면 앱바 = 판정 표지(첫 값 전 = 막힌 표지 · 열림 = 모드 표지)', (
      WidgetTester tester,
    ) async {
      for (final (ViewerCommands Function() commands, String key)
          in <(ViewerCommands Function(), String)>[
            (stallCommands, 'v01-kill-blocked'),
            (_openCommands, 'v02-marker-open'),
            (_closedCommands, 'v02-marker-closed'),
          ]) {
        // 칸 덮어쓰기는 같은 ProviderScope 를 다시 그려도 바뀌지 않는다 — 한 번 비우고 새로 세운다.
        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpBody(
          tester,
          StallSource(),
          (BuildContext _) =>
              const ShellLinkPage(link: AppRoutes.holdingsOverview),
          commands: commands(),
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('s01-link-kill-slot')),
            matching: find.byKey(Key(key)),
          ),
          findsOneWidget,
          reason: key,
        );
      }
    });
  });
}

ViewerCommands _openCommands() =>
    fixedCommands(const ViewerCommandOpen(RunMode.live));

ViewerCommands _closedCommands() => fixedCommands(
  const ViewerCommandClosed(ViewerCommandClosedReason.otherRunMode),
);
