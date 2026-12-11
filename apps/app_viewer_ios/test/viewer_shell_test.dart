// 🆕 R347 — 뷰어 셸 조립: 라우트 본문(등록 · 뺌) · 칸 · 명령 = 닫힌 쪽(252) · 킬스위치 칸 = 막힌 표지.

import 'package:app_viewer_ios/viewer_assembly.dart';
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

/// 까닭이 있는 뺌(docs/TARGETS.md · README §2 · 252).
const Map<String, String> _excluded = <String, String>{
  AppRoutes.settingsCredentials: 'T-2 키 입력',
  AppRoutes.journalDraft: 'T-3 사전 저널 폼(iOS 가드 = 읽기 뷰)',
  AppRoutes.planDeposit: 'T-4 입금 플래너',
  AppRoutes.m5ReleaseGate: 'T-1 해제',
  AppRoutes.m5KillSwitch: '252 명령',
  AppRoutes.adviceInbox: '252 명령(만료 확인)',
  AppRoutes.adviceFill: '252 명령',
  AppRoutes.adviceSkip: '252 명령',
  AppRoutes.journalBlindReview: '252 명령(J-4 채점)',
  AppRoutes.performanceExplore: '252 명령',
  AppRoutes.performanceContribution: '기본 구간 = 엔진 함수',
  AppRoutes.ledgerSelfReport: '운영 폰 실사',
  AppRoutes.ledgerRepairs: '운영 폰 정정',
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

ProviderContainer _container(ReadModelSource source) {
  final ProviderContainer c = ProviderContainer(
    overrides: viewerAppOverrides(
      ViewerReadModels(source: source, mode: viewerReadMode),
      clock: const ViewerDeviceClock(),
    ),
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> _pumpBody(
  WidgetTester tester,
  ReadModelSource source,
  WidgetBuilder body,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: viewerAppOverrides(
        ViewerReadModels(source: source, mode: viewerReadMode),
        clock: const ViewerDeviceClock(),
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

    for (final (String name, ReadModelSource Function() source)
        in <(String, ReadModelSource Function())>[
          ('불러오는 중', StallSource.new),
          ('읽기 실패', FailSource.new),
        ]) {
      testWidgets('본문 전부 + 홈 = 뷰어 칸만으로 선다($name · 주입 안 된 칸 0)', (
        WidgetTester tester,
      ) async {
        final Map<String, Object?> thrown = <String, Object?>{};
        Future<void> check(String id, WidgetBuilder body) async {
          await _pumpBody(tester, source(), body);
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
      expect(clock, isA<ViewerDeviceClock>());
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

    test('명령 = 닫힌 쪽(252): 알림 확인 · 미리보기 = null · 조치 = null · 명령 창구 = 주입 0', () {
      final ProviderContainer c = _container(StallSource());
      expect(c.read(shellAlertCommandApiProvider), isNull);
      expect(c.read(analyticsWhatIfApiProvider), isNull);
      expect(c.read(settingsActionsProvider), isNull);
      for (final ProviderListenable<Object?> p in <ProviderListenable<Object?>>[
        analyticsCommandApiProvider,
        journalAdviceCommandApiProvider,
        journalBlindReviewCommandApiProvider,
        safetyKillCommandApiProvider,
      ]) {
        expect(() => c.read(p), throwsA(anything), reason: '$p');
      }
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

  group('킬스위치 칸(252 · 모드 모름)', () {
    testWidgets('막힌 표지 = 계약 글자 «모드 모름» · 누를 것 0', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: viewerOpsSlot(OpsSlotIds.killSwitch))),
      );
      expect(find.byKey(const Key('v01-kill-blocked')), findsOneWidget);
      expect(find.text(ModeMarkerText.unknown), findsOneWidget);
      expect(
        tester.widget<Tooltip>(find.byType(Tooltip)).message,
        ModeMarkerText.unknown,
      );
      final RawChip chip = tester.widget<RawChip>(find.byType(RawChip));
      expect(chip.onPressed, isNull);
      expect(chip.onSelected, isNull);
      expect(chip.onDeleted, isNull);
      expect(find.byType(ButtonStyleButton), findsNothing);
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

    testWidgets('셸 링크 화면 앱바 = 막힌 표지', (WidgetTester tester) async {
      await _pumpBody(
        tester,
        StallSource(),
        (BuildContext _) =>
            const ShellLinkPage(link: AppRoutes.holdingsOverview),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('s01-link-kill-slot')),
          matching: find.byKey(const Key('v01-kill-blocked')),
        ),
        findsOneWidget,
      );
    });
  });
}
