// 🆕 R357(설계 13 §8 R357 · 01 §8 미결 413 ⓐ) — 뷰어 화면 모드 = 운영 폰 «지금 실행 모드» 따르기(`ViewerRunModeRoot`):
// 첫 읽기 전 = 칸 0 · 첫 앎 전 = 실전 · 안다 = 그 모드 칸 · 모드가 바뀌면 칸째 새로 · 앎 뒤 모름 = 그대로(판정만 닫힘) · 읽기 한 벌.
// 읽기는 손으로 흘린다(망 0 · 실 프로젝트 0).

import 'dart:async';

import 'package:app_viewer_ios/viewer_commands.dart';
import 'package:app_viewer_ios/viewer_run_mode.dart';
import 'package:domain_contracts/domain_contracts.dart' show RunMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_model_client/read_model_client.dart';

/// 칸이 정한 화면 모드(시험 칸 — 앱 칸 대신).
final Provider<RunMode> _modeProvider = Provider<RunMode>(
  (Ref ref) => throw UnimplementedError('_modeProvider must be overridden'),
);

/// 칸 아래 화면 — 그 칸의 화면 모드 · 명령 판정을 글자로 · 태어난 모드를 적는다(칸째 새로 짓는지).
class _Probe extends ConsumerStatefulWidget {
  const _Probe(this.births);

  final List<RunMode> births;

  @override
  ConsumerState<_Probe> createState() => _ProbeState();
}

class _ProbeState extends ConsumerState<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.births.add(ref.read(_modeProvider));
  }

  @override
  Widget build(BuildContext context) => Text(
    '${ref.watch(_modeProvider).wire} '
    '${viewerCommandGateNow(ref.watch(viewerCommandGateProvider))}',
    key: const Key('probe'),
    textDirection: TextDirection.ltr,
  );
}

/// 뿌리 한 벌 — 흘릴 읽기 · 지은 칸 · 태어난 화면 · 읽기를 연 수.
final class _Rig {
  final StreamController<ViewerRunModeRead> feed =
      StreamController<ViewerRunModeRead>.broadcast(sync: true);

  /// 칸을 지은 모드(차례).
  final List<RunMode> scopes = <RunMode>[];

  /// 칸 아래 화면이 태어난 모드(차례).
  final List<RunMode> births = <RunMode>[];

  /// 칸마다 받은 명령 판정(차례).
  final List<Stream<ViewerCommandGate> Function()> gates =
      <Stream<ViewerCommandGate> Function()>[];

  /// 읽기 원천을 연 수.
  int opened = 0;

  Widget root() => ViewerRunModeRoot(
    reads: () {
      opened++;
      return feed.stream;
    },
    scopeOf: (RunMode mode, Stream<ViewerCommandGate> Function() gate) {
      scopes.add(mode);
      gates.add(gate);
      return <Override>[
        _modeProvider.overrideWithValue(mode),
        viewerCommandGateProvider.overrideWith((Ref ref) => gate()),
      ];
    },
    child: _Probe(births),
  );

  /// 읽기 하나를 흘리고 그린다(뿌리 → 칸 → 판정까지).
  Future<void> send(WidgetTester tester, ViewerRunModeRead r) async {
    feed.add(r);
    await tester.pump();
    await tester.pump();
  }

  /// 뿌리를 내리고 흘림을 닫는다.
  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await feed.close();
  }
}

/// 지금 그린 글자.
String _probe(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('probe'))).data!;

/// 지금 칸의 컨테이너.
ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byKey(const Key('probe'))));

const List<ViewerCommandClosedReason> _unknownReasons =
    <ViewerCommandClosedReason>[
      ViewerCommandClosedReason.runModeNotPushed,
      ViewerCommandClosedReason.runModeStale,
      ViewerCommandClosedReason.runModeUnreachable,
      ViewerCommandClosedReason.serverNotReady,
    ];

void main() {
  testWidgets('첫 읽기 전 = 도는 표시 하나 · 칸 0 · 읽기는 한 번 연다', (
    WidgetTester tester,
  ) async {
    final _Rig rig = _Rig();
    await tester.pumpWidget(rig.root());
    await tester.pump();
    expect(find.byKey(const Key('v00-mode-loading')), findsOneWidget);
    expect(find.byKey(const Key('probe')), findsNothing);
    expect(rig.scopes, isEmpty);
    expect(rig.opened, 1);
    await rig.end(tester);
  });

  testWidgets('첫 읽기 = 모름(까닭 넷 다) → 실전 칸(첫 앎 전 = 실전) · 그 칸 판정 = 그 까닭으로 닫힘', (
    WidgetTester tester,
  ) async {
    expect(viewerScreenModeBeforeKnown, RunMode.live);
    for (final ViewerCommandClosedReason reason in _unknownReasons) {
      final _Rig rig = _Rig();
      await tester.pumpWidget(rig.root());
      await rig.send(tester, ViewerRunModeUnknown(reason));
      expect(rig.scopes, <RunMode>[RunMode.live], reason: reason.name);
      expect(find.byKey(const Key('v00-mode-loading')), findsNothing);
      expect(
        _probe(tester),
        'LIVE ${ViewerCommandClosed(reason)}',
        reason: reason.name,
      );
      await rig.end(tester);
    }
  });

  testWidgets('첫 읽기 = 안다(모드 셋 다) → 그 모드 칸 하나 · 판정 = 열림(실전 칸을 먼저 짓지 않는다)', (
    WidgetTester tester,
  ) async {
    for (final RunMode m in RunMode.values) {
      final _Rig rig = _Rig();
      await tester.pumpWidget(rig.root());
      await rig.send(tester, ViewerRunModeKnown(m));
      expect(rig.scopes, <RunMode>[m], reason: m.wire);
      expect(rig.births, <RunMode>[m], reason: m.wire);
      expect(_probe(tester), '${m.wire} ViewerCommandOpen(${m.wire})');
      await rig.end(tester);
    }
  });

  testWidgets(
    '모드가 바뀌면 칸째 새로 짓는다 — 새 컨테이너 · 아래 화면이 다시 태어남 · 새 칸 판정 = 마지막 읽기부터 열림',
    (WidgetTester tester) async {
      final _Rig rig = _Rig();
      await tester.pumpWidget(rig.root());
      await rig.send(tester, const ViewerRunModeKnown(RunMode.simInternal));
      final ProviderContainer before = _container(tester);
      expect(_probe(tester), 'SIM_INTERNAL ViewerCommandOpen(SIM_INTERNAL)');
      await rig.send(tester, const ViewerRunModeKnown(RunMode.live));
      expect(rig.scopes, <RunMode>[RunMode.simInternal, RunMode.live]);
      expect(rig.births, <RunMode>[RunMode.simInternal, RunMode.live]);
      expect(identical(_container(tester), before), isFalse);
      expect(_probe(tester), 'LIVE ViewerCommandOpen(LIVE)');
      // 실전 → 모의(증권사)도 같은 길.
      await rig.send(tester, const ViewerRunModeKnown(RunMode.simBroker));
      expect(rig.scopes, <RunMode>[
        RunMode.simInternal,
        RunMode.live,
        RunMode.simBroker,
      ]);
      expect(_probe(tester), 'SIM_BROKER ViewerCommandOpen(SIM_BROKER)');
      expect(rig.opened, 1);
      await rig.end(tester);
    },
  );

  testWidgets(
    '🔴 앎 뒤 모름 = 그 모드 그대로(칸 다시 짓지 않음 · 실전으로 되돌리지 않음) · 판정만 그 까닭으로 닫힘 → 다시 안다 = 열림',
    (WidgetTester tester) async {
      final _Rig rig = _Rig();
      await tester.pumpWidget(rig.root());
      await rig.send(tester, const ViewerRunModeKnown(RunMode.simInternal));
      final ProviderContainer first = _container(tester);
      for (final ViewerCommandClosedReason reason in _unknownReasons) {
        await rig.send(tester, ViewerRunModeUnknown(reason));
        expect(
          _probe(tester),
          'SIM_INTERNAL ${ViewerCommandClosed(reason)}',
          reason: reason.name,
        );
        expect(
          identical(_container(tester), first),
          isTrue,
          reason: reason.name,
        );
      }
      await rig.send(tester, const ViewerRunModeKnown(RunMode.simInternal));
      expect(_probe(tester), 'SIM_INTERNAL ViewerCommandOpen(SIM_INTERNAL)');
      expect(rig.scopes, <RunMode>[RunMode.simInternal]);
      expect(rig.births, <RunMode>[RunMode.simInternal]);
      expect(identical(_container(tester), first), isTrue);
      await rig.end(tester);
    },
  );

  testWidgets('첫 앎 전 실전 칸 → 같은 모름 다시 = 칸 그대로 → 안다(모의) = 모의 칸으로 바꿈', (
    WidgetTester tester,
  ) async {
    final _Rig rig = _Rig();
    await tester.pumpWidget(rig.root());
    await rig.send(
      tester,
      const ViewerRunModeUnknown(ViewerCommandClosedReason.runModeUnreachable),
    );
    await rig.send(
      tester,
      const ViewerRunModeUnknown(ViewerCommandClosedReason.runModeUnreachable),
    );
    expect(rig.scopes, <RunMode>[RunMode.live]);
    expect(rig.births, <RunMode>[RunMode.live]);
    await rig.send(tester, const ViewerRunModeKnown(RunMode.simBroker));
    expect(rig.scopes, <RunMode>[RunMode.live, RunMode.simBroker]);
    expect(rig.births, <RunMode>[RunMode.live, RunMode.simBroker]);
    expect(_probe(tester), 'SIM_BROKER ViewerCommandOpen(SIM_BROKER)');
    await rig.end(tester);
  });

  testWidgets('칸 판정 흘림 — 첫 값만 받고 끊는 구독(.first)이 끝난다 · 취소가 끝난다(독립 검토 minor)', (
    WidgetTester tester,
  ) async {
    final _Rig rig = _Rig();
    await tester.pumpWidget(rig.root());
    await rig.send(tester, const ViewerRunModeKnown(RunMode.simInternal));
    final List<ViewerCommandGate> got = <ViewerCommandGate>[];
    // `.first` = 첫 값 뒤 취소가 끝나야 값을 낸다 — 취소가 안 끝나면 여기서 빈 채로 남는다.
    unawaited(rig.gates.single().first.then(got.add));
    await tester.pump();
    expect(got, <ViewerCommandGate>[
      const ViewerCommandOpen(RunMode.simInternal),
    ]);
    await rig.end(tester);
  });

  testWidgets('뿌리가 사라지면 읽기를 그친다(구독 취소 — 주기 읽기가 멈춘다)', (
    WidgetTester tester,
  ) async {
    final List<String> cancelled = <String>[];
    final StreamController<ViewerRunModeRead> source =
        StreamController<ViewerRunModeRead>(
          onCancel: () => cancelled.add('reads'),
        );
    await tester.pumpWidget(
      ViewerRunModeRoot(
        reads: () => source.stream,
        scopeOf: (RunMode mode, Stream<ViewerCommandGate> Function() gate) =>
            <Override>[_modeProvider.overrideWithValue(mode)],
        child: const SizedBox.shrink(),
      ),
    );
    source.add(const ViewerRunModeKnown(RunMode.live));
    await tester.pump();
    expect(cancelled, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(cancelled, <String>['reads']);
    // 취소된 단일 구독 흘림의 close 는 끝나지 않는다(done 을 받을 이가 없다) — 기다리지 않는다.
    unawaited(source.close());
  });
}
