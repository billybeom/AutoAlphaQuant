// 🆕 R370(01 §8 미결 403 · 426 · 설계 13 §8 R370) — 운영 폰 엔진이 멈추면 «오래된 데이터» 표지가 제때 뜬다 · 시각을 믿을 수 없는 까닭이
// 한 줄로 보인다(뷰어 앱 한 벌 · 실제 읽기 주기 · 가짜 서버).
//
// 🔴 엔진 멈춤 = 읽기는 되는데 행이 그대로다(망은 멀쩡하다) — 읽기 원천은 바뀔 때만 내므로 화면을 다시 그릴 사건이 없었다(403).

import 'package:app_viewer_ios/viewer_app.dart' show ViewerGateBanner;
import 'package:app_viewer_ios/viewer_clock.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_analytics/ui_analytics.dart' show ReportArchiveScreen;
import 'package:ui_journal/ui_journal.dart' show HoldingsAllocation;
import 'package:ui_settings/ui_settings.dart' show StrategyAllocation;
import 'package:ui_shell/ui_shell.dart' show OpsHome, ShellRoot;

import 'support/viewer_world.dart';

/// 화면 패키지 넷이 함께 쓰는 표지 글자.
final Finder _stale = find.text('오래된 데이터');

/// 본문 위 줄 전부(차례 그대로 — 게이트 배너 · 시각 까닭).
List<ViewerGateNotice> _lines(WidgetTester tester) => <ViewerGateNotice>[
  for (final ViewerGateBanner b in tester.widgetList<ViewerGateBanner>(
    find.byType(ViewerGateBanner),
  ))
    b.notice,
];

/// 화면 넷의 행 전부.
final List<WorldRow> _all = <WorldRow>[
  ViewerWorld.home,
  ViewerWorld.sleeves,
  ViewerWorld.strategy,
  ViewerWorld.archive,
];

void main() {
  group('403 엔진 멈춤 → 표지', () {
    for (final (String name, String? link, Type screen, String asOfKey)
        in <(String, String?, Type, String)>[
          ('ui_shell 운영 홈', null, OpsHome, 'h01-asof'),
          (
            'ui_journal 슬리브 비중',
            AppRoutes.holdingsAllocation,
            HoldingsAllocation,
            'h63-asof',
          ),
          (
            'ui_settings 전략 배분',
            AppRoutes.settingsAllocation,
            StrategyAllocation,
            'm9s04-current',
          ),
          (
            'ui_analytics 리포트 보관함(한 번 읽는 화면)',
            AppRoutes.reportArchive,
            ReportArchiveScreen,
            's71b-asof',
          ),
        ]) {
      testWidgets('🔴 $name — 읽기는 됨 · 행 그대로 → 기한 + 읽기 주기 안에 «오래된 데이터»', (
        WidgetTester tester,
      ) async {
        final ViewerWorld w = ViewerWorld(tester)..push(_all);
        await w.open();
        if (link != null) await w.go(link);
        expect(find.byType(screen), findsOneWidget);
        expect(find.byKey(Key(asOfKey)), findsOneWidget);
        expect(_stale, findsNothing);
        final int before = w.reads;
        await w.flow(ViewerWorld.staleAfter - const Duration(seconds: 5));
        expect(_stale, findsNothing, reason: '기한 전');
        await w.flow(const Duration(seconds: 5 + 1) + kViewerReadPollInterval);
        expect(w.reads, greaterThan(before), reason: '읽기는 계속 된다');
        expect(_stale, findsOneWidget, reason: '기한 뒤');
        expect(_lines(tester), isEmpty, reason: '시각은 안다 — 까닭 줄 0');
        await w.close();
      });
    }

    testWidgets('🔴 다시 값이 옴 → 표지가 사라짐 · 셸은 그대로(보던 화면 유지)', (
      WidgetTester tester,
    ) async {
      final ViewerWorld w = ViewerWorld(tester)..push(_all);
      await w.open();
      await w.go(AppRoutes.holdingsAllocation);
      final Element shell = tester.element(find.byType(ShellRoot));
      await w.flow(ViewerWorld.staleAfter + kViewerReadPollInterval * 2);
      expect(_stale, findsOneWidget);
      w.push(_all);
      await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
      expect(_stale, findsNothing);
      expect(find.byType(HoldingsAllocation), findsOneWidget);
      expect(tester.element(find.byType(ShellRoot)), same(shell));
      await w.close();
    });

    testWidgets('엔진이 살아 있음(주기마다 새 행) → 표지 0', (WidgetTester tester) async {
      final ViewerWorld w = ViewerWorld(tester)..push(_all);
      await w.open();
      for (int i = 0; i < 6; i++) {
        await w.flow(const Duration(seconds: 30));
        expect(_stale, findsNothing, reason: '$i');
        w.push(_all);
      }
      await w.close();
    });

    testWidgets('박자는 행을 다시 읽지 않는다 — 한 번 읽는 화면의 요청 = 한 번 그대로', (
      WidgetTester tester,
    ) async {
      final ViewerWorld w = ViewerWorld(tester)..push(_all);
      await w.open();
      await w.go(AppRoutes.reportArchive);
      final String table = ViewerWorld.archive.table.name;
      final int before = w.readsOf[table]!;
      await w.flow(kViewerReadPollInterval * 5);
      expect(w.readsOf[table], before);
      await w.close();
    });
  });

  group('박자', () {
    /// 박자만 세운다(앱 0) — 컨테이너 · 신뢰 시각.
    Future<(ProviderContainer, ViewerServerClock)> pumpBeat(
      WidgetTester tester,
    ) async {
      final Clock wall = _BindingWall(tester);
      final DateTime born = wall.nowUtc();
      final ViewerServerClock clock = ViewerServerClock(
        wall: wall,
        monotonic: () => wall.nowUtc().difference(born),
      );
      final ProviderContainer c = ProviderContainer(
        overrides: <Override>[
          viewerServerClockProvider.overrideWithValue(clock),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const ViewerClockBeat(child: SizedBox.shrink()),
        ),
      );
      return (c, clock);
    }

    testWidgets('읽기 주기마다 하나 · 🔴 화면이 닫히면 멈춘다', (WidgetTester tester) async {
      final (ProviderContainer c, _) = await pumpBeat(tester);
      expect(c.read(viewerClockBeatProvider), 0);
      await tester.pump(
        kViewerReadPollInterval - const Duration(milliseconds: 1),
      );
      expect(c.read(viewerClockBeatProvider), 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(c.read(viewerClockBeatProvider), 1);
      await tester.pump(kViewerReadPollInterval);
      expect(c.read(viewerClockBeatProvider), 2);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(kViewerReadPollInterval * 10);
      expect(c.read(viewerClockBeatProvider), 2);
    });

    testWidgets('앞으로 돌아오면 곧바로 하나 · 닫힌 뒤에는 0', (WidgetTester tester) async {
      final (ProviderContainer c, _) = await pumpBeat(tester);
      _toBack(tester);
      expect(c.read(viewerClockBeatProvider), 0, reason: '뒤로 감 = 0');
      _toFront(tester);
      expect(c.read(viewerClockBeatProvider), 1);
      await tester.pumpWidget(const SizedBox.shrink());
      _toBack(tester);
      _toFront(tester);
      expect(c.read(viewerClockBeatProvider), 1);
    });

    testWidgets('기준점이 까닭 줄을 바꾸면 곧바로 하나 · 그대로면 0 · 닫힌 뒤에는 0', (
      WidgetTester tester,
    ) async {
      final (ProviderContainer c, ViewerServerClock clock) = await pumpBeat(
        tester,
      );
      bool observe(DateTime server) {
        final Duration at = clock.monotonicNow();
        return clock.observe(
          statusCode: 200,
          dateHeader: httpDate(server),
          sentAt: at,
          receivedAt: at,
        );
      }

      final DateTime now = _BindingWall(tester).nowUtc();
      expect(clock.notice, same(ViewerClockText.serverTimeUnknown));
      expect(observe(now), isTrue);
      await tester.pump();
      expect(c.read(viewerClockBeatProvider), 1, reason: '모름이 풀림');
      expect(observe(now), isTrue);
      await tester.pump();
      expect(c.read(viewerClockBeatProvider), 1, reason: '같은 까닭(없음)');
      await tester.pumpWidget(const SizedBox.shrink());
      expect(observe(now.add(const Duration(hours: 2))), isTrue);
      expect(clock.notice, same(ViewerClockText.deviceClockOff));
      await tester.pump();
      expect(c.read(viewerClockBeatProvider), 1, reason: '닫힌 뒤');
    });

    testWidgets('🔴 게이트가 멈춤(incompatible) → 박자 0 · 풀리면 다시', (
      WidgetTester tester,
    ) async {
      final ViewerWorld w = ViewerWorld(tester)..push();
      await w.open();
      expect(find.byType(ViewerClockBeat), findsOneWidget);
      w
        ..schema = schemaVersion + 1
        ..push();
      await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
      expect(find.byKey(const Key('v00-gate-notice')), findsOneWidget);
      expect(find.byType(ViewerClockBeat), findsNothing);
      w
        ..schema = schemaVersion
        ..push();
      await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
      expect(find.byType(ViewerClockBeat), findsOneWidget);
      await w.flow(ViewerWorld.staleAfter + kViewerReadPollInterval);
      expect(_stale, findsOneWidget, reason: '다시 선 본문도 다시 판정한다');
      await w.close();
    });
  });

  group('426 시각 까닭 줄', () {
    testWidgets('🔴 잠들었다 깨어남(망 끊김) → 곧바로 «서버 시각 모름» 줄 + 표지 → 읽기가 풀면 둘 다 사라짐', (
      WidgetTester tester,
    ) async {
      final ViewerWorld w = ViewerWorld(tester)..push(_all);
      await w.open();
      expect(_lines(tester), isEmpty);
      final Element shell = tester.element(find.byType(ShellRoot));
      _toBack(tester);
      // 5초만 잤다 — 행의 기한(60초) 안이라도 «지금»을 모르면 오래됨 쪽이다(닫힌 쪽).
      w
        ..sleep(const Duration(seconds: 5))
        ..offline = true;
      _toFront(tester);
      await w.settle();
      expect(_lines(tester), contains(ViewerClockText.serverTimeUnknown));
      expect(find.byKey(const Key('v00-clock-notice')), findsOneWidget);
      expect(
        find.text(ViewerClockText.serverTimeUnknown.headline),
        findsOneWidget,
      );
      expect(_stale, findsOneWidget);
      w.offline = false;
      await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
      expect(_lines(tester), isEmpty);
      expect(_stale, findsNothing, reason: '엔진은 살아 있다(행의 기한 안)');
      expect(tester.element(find.byType(ShellRoot)), same(shell));
      await w.close();
    });

    testWidgets('🔴 망 끊김이 닻 기한(10분)을 넘김 → 게이트 배너 아래 까닭 줄 · 위 여백 = 첫 줄만', (
      WidgetTester tester,
    ) async {
      tester.view.padding = FakeViewPadding(
        top: 40 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.reset);
      final ViewerWorld w = ViewerWorld(tester)..push(_all);
      await w.open();
      w.offline = true;
      await w.flow(const Duration(minutes: 1));
      expect(_lines(tester), <ViewerGateNotice>[ViewerGateText.unreachable]);
      await w.flow(kViewerTimeMaxAge);
      expect(_lines(tester), <ViewerGateNotice>[
        ViewerGateText.unreachable,
        ViewerClockText.serverTimeUnknown,
      ]);
      double top(Finder f) => MediaQuery.paddingOf(tester.element(f)).top;
      expect(top(find.byType(ViewerGateBanner).first), 40);
      expect(top(find.byType(ViewerGateBanner).last), 0);
      expect(top(find.byType(ShellRoot)), 0);
      w
        ..offline = false
        ..push(_all);
      await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
      expect(_lines(tester), isEmpty);
      expect(top(find.byType(ShellRoot)), 40);
      await w.close();
    });

    testWidgets('응답에 Date 머리가 없음 → 처음부터 까닭 줄 → 머리가 오면 사라짐', (
      WidgetTester tester,
    ) async {
      final ViewerWorld w = ViewerWorld(tester)
        ..dateless = true
        ..push(_all);
      await w.open();
      expect(_lines(tester), <ViewerGateNotice>[
        ViewerClockText.serverTimeUnknown,
      ]);
      expect(_stale, findsOneWidget);
      w.dateless = false;
      await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
      expect(_lines(tester), isEmpty);
      expect(_stale, findsNothing);
      await w.close();
    });

    for (final (String name, Duration off) in <(String, Duration)>[
      ('2시간 빠름', Duration(hours: 2)),
      ('2시간 늦음', Duration(hours: -2)),
    ]) {
      testWidgets('🔴 기기 시계가 $name → «기기 시계 차이» 줄 · 표지 0(신선도 = 서버 시각)', (
        WidgetTester tester,
      ) async {
        final ViewerWorld w = ViewerWorld(tester)
          ..wallOffset = off
          ..push(_all);
        await w.open();
        expect(_lines(tester), <ViewerGateNotice>[
          ViewerClockText.deviceClockOff,
        ]);
        expect(_stale, findsNothing);
        // 기기 설정에서 시계를 맞춤 → 벽시계가 뛴 동안 모름 → 다음 읽기가 새 기준점 → 줄 0.
        w.wallOffset = Duration.zero;
        await w.flow(kViewerReadPollInterval + const Duration(seconds: 1));
        expect(_lines(tester), isEmpty);
        expect(_stale, findsNothing);
        await w.close();
      });
    }

    testWidgets('기기 시계 5분 차이 = 줄 0(문턱 = 닻 기한 10분)', (
      WidgetTester tester,
    ) async {
      final ViewerWorld w = ViewerWorld(tester)
        ..wallOffset = const Duration(minutes: 5)
        ..push(_all);
      await w.open();
      await w.flow(kViewerReadPollInterval * 2);
      expect(_lines(tester), isEmpty);
      expect(_stale, findsNothing);
      await w.close();
    });
  });
}

/// 시험 틀의 가짜 시계.
final class _BindingWall implements Clock {
  const _BindingWall(this._tester);

  final WidgetTester _tester;

  @override
  DateTime nowUtc() => _tester.binding.clock.now().toUtc();
}

/// 앱이 뒤로 간다.
void _toBack(WidgetTester tester) => <AppLifecycleState>[
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
].forEach(tester.binding.handleAppLifecycleStateChanged);

/// 앱이 앞으로 돌아온다.
void _toFront(WidgetTester tester) => <AppLifecycleState>[
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
].forEach(tester.binding.handleAppLifecycleStateChanged);
