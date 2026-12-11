// 🆕 R347(01 §8 미결 312 · R345 VA5 · R294 VS7) — 게이트 → 계약 한 줄 · 셸.

import 'dart:async';

import 'package:app_viewer_ios/viewer_app.dart';
import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_shell.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_shell/ui_shell.dart' show ShellBandOverlay, ShellRoot;

import 'support/viewer_commands.dart';
import 'support/viewer_sources.dart';

const ReadModelSourceFailure _network = ReadModelSourceFailure(
  ReadModelSourceFailureKind.network,
);

/// 게이트 값 · 오류를 손으로 흘린다(닫기 = 시험 끝).
final class _GateFeed {
  _GateFeed(this._c);

  final StreamController<ReadModelGate> _c;

  void add(ReadModelGate g) => _c.add(g);

  void addError(Object e) => _c.addError(e);
}

/// 게이트만 손으로 흘린다 — 셸 칸은 멈춘 원천(셸 = 불러오는 중).
Future<_GateFeed> _pump(WidgetTester tester) async {
  final StreamController<ReadModelGate> gate =
      StreamController<ReadModelGate>();
  addTearDown(gate.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...viewerAppOverrides(
          ViewerReadModels(
            source: StallSource(),
            mode: viewerScreenModeBeforeKnown,
          ),
          clock: const ViewerDeviceClock(),
          commands: stallCommands(),
        ),
        viewerGateProvider.overrideWith((Ref ref) => gate.stream),
      ],
      child: const AutoAlphaQuantViewerApp(),
    ),
  );
  return _GateFeed(gate);
}

String? _headline(WidgetTester tester) {
  final Finder f = find.byKey(const Key('v00-gate-headline'));
  return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
}

List<String> _banners(WidgetTester tester) => <String>[
  for (final ViewerGateBanner b in tester.widgetList<ViewerGateBanner>(
    find.byType(ViewerGateBanner),
  ))
    b.notice.headline,
];

void main() {
  group('까닭 → 계약 한 줄(312 · VA5)', () {
    test('행 없음 = 올리기 전', () {
      expect(
        viewerGateNoticeOf(const ReadModelRowMissing('t', <String, Object?>{})),
        same(ViewerGateText.notPushed),
      );
    });

    final Map<ReadModelSourceFailureKind, ViewerGateNotice> want =
        <ReadModelSourceFailureKind, ViewerGateNotice>{
          ReadModelSourceFailureKind.network: ViewerGateText.unreachable,
          ReadModelSourceFailureKind.server: ViewerGateText.unreachable,
          ReadModelSourceFailureKind.unsteady: ViewerGateText.unreachable,
          ReadModelSourceFailureKind.badResponse: ViewerGateText.unreachable,
          ReadModelSourceFailureKind.notPaired: ViewerGateText.signedOut,
          ReadModelSourceFailureKind.notSignedIn: ViewerGateText.signedOut,
          ReadModelSourceFailureKind.unauthorized: ViewerGateText.signedOut,
          ReadModelSourceFailureKind.revoked: ViewerGateText.revoked,
          ReadModelSourceFailureKind.schema: ViewerGateText.incompatible,
        };
    test('실패 갈래 전부(빠짐 0)', () {
      expect(want.keys.toSet(), ReadModelSourceFailureKind.values.toSet());
      for (final MapEntry<ReadModelSourceFailureKind, ViewerGateNotice> e
          in want.entries) {
        expect(
          viewerGateNoticeOf(ReadModelSourceFailure(e.key, statusCode: 500)),
          same(e.value),
          reason: e.key.name,
        );
      }
    });

    test('모르는 오류 형 = 읽지 못함(업데이트라고 말하지 않는다)', () {
      expect(
        viewerGateNoticeOf(StateError('x')),
        same(ViewerGateText.unreachable),
      );
      expect(
        viewerGateNoticeOf(const FormatException('x')),
        same(ViewerGateText.unreachable),
      );
    });

    test('«업데이트»를 말하는 글자 = 게이트 값 둘뿐 — 오류 갈래는 그 둘을 쓰지 않는다(schema 빼고)', () {
      final Set<ViewerGateNotice> fromErrors = <ViewerGateNotice>{
        ...ReadModelSourceFailureKind.values
            .where(
              (ReadModelSourceFailureKind k) =>
                  k != ReadModelSourceFailureKind.schema,
            )
            .map(
              (ReadModelSourceFailureKind k) =>
                  viewerGateNoticeOf(ReadModelSourceFailure(k)),
            ),
        viewerGateNoticeOf(const ReadModelRowMissing('t', <String, Object?>{})),
        viewerGateNoticeOf(Object()),
      };
      expect(fromErrors, isNot(contains(ViewerGateText.degraded)));
      expect(fromErrors, isNot(contains(ViewerGateText.incompatible)));
    });
  });

  group('루트', () {
    testWidgets('첫 값 전 = 불러오는 중 · 셸 0', (WidgetTester tester) async {
      await _pump(tester);
      expect(find.byKey(const Key('v00-gate-loading')), findsOneWidget);
      expect(find.byType(ShellRoot), findsNothing);
      expect(_headline(tester), isNull);
    });

    for (final (String name, Object error, ViewerGateNotice notice)
        in <(String, Object, ViewerGateNotice)>[
          (
            '행 없음',
            const ReadModelRowMissing('rm_config_view', <String, Object?>{}),
            ViewerGateText.notPushed,
          ),
          ('망', _network, ViewerGateText.unreachable),
          (
            '연결 없음',
            const ReadModelSourceFailure(ReadModelSourceFailureKind.notPaired),
            ViewerGateText.signedOut,
          ),
          (
            '폐기',
            const ReadModelSourceFailure(ReadModelSourceFailureKind.revoked),
            ViewerGateText.revoked,
          ),
        ]) {
      testWidgets('첫 값 전 오류($name) = 그 한 줄만 · 셸 0', (
        WidgetTester tester,
      ) async {
        final _GateFeed gate = await _pump(tester);
        gate.addError(error);
        await tester.pump();
        expect(_headline(tester), notice.headline);
        expect(find.byType(ShellRoot), findsNothing);
        expect(find.byType(ViewerGateBanner), findsNothing);
      });
    }

    testWidgets('ok = 셸(모드 띠 안) · 배너 0', (WidgetTester tester) async {
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      expect(find.byType(ShellRoot), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ShellBandOverlay),
          matching: find.byType(ShellRoot),
        ),
        findsOneWidget,
      );
      expect(_banners(tester), isEmpty);
      expect(_headline(tester), isNull);
    });

    testWidgets('degraded = 배너 + 셸', (WidgetTester tester) async {
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.degraded);
      await tester.pump();
      expect(find.byType(ShellRoot), findsOneWidget);
      expect(_banners(tester), <String>[ViewerGateText.degraded.headline]);
    });

    testWidgets('incompatible = 본문 멈춤 + 글자', (WidgetTester tester) async {
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      gate.add(ReadModelGate.incompatible);
      await tester.pump();
      expect(_headline(tester), ViewerGateText.incompatible.headline);
      expect(find.byType(ShellRoot), findsNothing);
    });

    testWidgets('앞 값 뒤 오류 = 셸 그대로 + 그 글자 배너 · 다음 값이면 걷힘', (
      WidgetTester tester,
    ) async {
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      gate.addError(
        const ReadModelSourceFailure(ReadModelSourceFailureKind.revoked),
      );
      await tester.pump();
      expect(find.byType(ShellRoot), findsOneWidget);
      expect(_banners(tester), <String>[ViewerGateText.revoked.headline]);
      expect(_headline(tester), isNull);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      expect(_banners(tester), isEmpty);
      expect(find.byType(ShellRoot), findsOneWidget);
    });

    testWidgets('배너가 오가도 셸 = 같은 요소(다시 만들지 않음 · 보던 화면 그대로)', (
      WidgetTester tester,
    ) async {
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      final Element before = tester.element(find.byType(ShellRoot));
      gate.addError(_network);
      await tester.pump();
      expect(_banners(tester), hasLength(1));
      expect(tester.element(find.byType(ShellRoot)), same(before));
      gate.add(ReadModelGate.degraded);
      await tester.pump();
      expect(tester.element(find.byType(ShellRoot)), same(before));
      gate.add(ReadModelGate.ok);
      await tester.pump();
      expect(_banners(tester), isEmpty);
      expect(tester.element(find.byType(ShellRoot)), same(before));
    });

    testWidgets('위 여백(상태 표시줄) = 배너가 지고 셸은 다시 지지 않는다', (
      WidgetTester tester,
    ) async {
      tester.view.padding = const FakeViewPadding(top: 120);
      addTearDown(tester.view.resetPadding);
      double topOfShell() =>
          MediaQuery.of(tester.element(find.byType(ShellRoot))).padding.top;
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      expect(topOfShell(), greaterThan(0));
      gate.add(ReadModelGate.degraded);
      await tester.pump();
      expect(topOfShell(), 0);
    });

    testWidgets('degraded 뒤 오류 = 두 배너(게이트 값 먼저)', (WidgetTester tester) async {
      final _GateFeed gate = await _pump(tester);
      gate.add(ReadModelGate.degraded);
      await tester.pump();
      gate.addError(_network);
      await tester.pump();
      expect(_banners(tester), <String>[
        ViewerGateText.degraded.headline,
        ViewerGateText.unreachable.headline,
      ]);
      expect(find.byType(ShellRoot), findsOneWidget);
    });

    testWidgets('오류 뒤 첫 값 = 글자가 걷히고 셸', (WidgetTester tester) async {
      final _GateFeed gate = await _pump(tester);
      gate.addError(_network);
      await tester.pump();
      expect(_headline(tester), ViewerGateText.unreachable.headline);
      gate.add(ReadModelGate.ok);
      await tester.pump();
      expect(_headline(tester), isNull);
      expect(find.byType(ShellRoot), findsOneWidget);
    });

    testWidgets('글자 등급 = 계약 등급의 아이콘(글자 0 · 여섯 다 그림)', (
      WidgetTester tester,
    ) async {
      for (final ViewerGateNotice n in ViewerGateText.all) {
        await tester.pumpWidget(MaterialApp(home: ViewerGateNoticeView(n)));
        expect(find.text(n.headline), findsOneWidget);
        final Icon icon = tester.widget<Icon>(find.byType(Icon));
        expect(icon.icon, switch (n.level) {
          UiLevel.ok => Icons.check_circle_outline,
          UiLevel.info => Icons.info_outline,
          UiLevel.watch => Icons.visibility_outlined,
          UiLevel.act => Icons.warning_amber_outlined,
          UiLevel.blocked => Icons.block,
        });
      }
    });
  });
}
