// 🆕 R347(R345 VA4 · VA6 · VA8) — 조립 한 벌: 빈 보관소 → 세션 없음 → 게이트 «연결 없음» · 망 요청 0.
// 🆕 R351 — 창구 묶음에 신뢰 시각을 넣는다(392) · 앱 한 벌 = `viewerApp`(`main` 과 같은 길).
// 🆕 R354 — 한 벌(`viewerWiringOf`) = 읽기 · 명령 창구 · 명령 판정이 같은 http · 세션 · 화면 모드(01 §8 미결 400).
// 🆕 R357(01 §8 미결 413 ⓐ) — 화면 모드 = 운영 폰 실행 모드: 원천 한 벌(`viewerLinkOf`)은 그대로 · 모드마다 칸(`viewerScopeOf`) ·
//    앱 한 벌 = 실행 모드를 읽고 그 모드 칸을 세운다(모의 = 모의 표만 읽는다 · 실전 칸을 먼저 세우지 않는다) · 바뀌면 칸째 새로.

import 'dart:convert';

import 'package:app_viewer_ios/viewer_app.dart';
import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_commands.dart';
import 'package:app_viewer_ios/viewer_run_mode.dart' show ViewerScopeOf;
import 'package:app_viewer_ios/viewer_shell.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_journal/ui_journal.dart'
    show journalBlindReviewCommandApiProvider;
import 'package:ui_shell/ui_shell.dart'
    show ShellRoot, shellClockProvider, shellPlatformProvider;

import 'support/viewer_clocks.dart';
import 'support/viewer_commands.dart';

/// 부르면 센다 — 빈 보관소에서는 0 이어야 한다.
MockClient _counting(List<http.BaseRequest> seen) =>
    MockClient((http.Request r) async {
      seen.add(r);
      return http.Response('[]', 200);
    });

/// 🆕 R354 페어링을 마친 메모리 보관소(연습 값 · 가짜 주소 · 가짜 키).
final class _PairedVault implements ViewerSessionVault {
  String? _value = jsonEncode(<String, Object?>{
    'v': 1,
    'url': 'https://abcdefghijklmnopqrst.supabase.co',
    'key': 'sb_publishable_TESTKEY123',
    'device': 'viewer-device-1',
    'refresh': 'refresh-1',
  });

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async => _value = value;
}

/// 🆕 R354 인증 서버 · PostgREST 흉내 — 실행 모드 행([runMode] · 세대 4) · 리스(세대 [lease]) · 그 밖 표 = 0행.
/// 🆕 R357 [runMode] 는 바꿀 수 있다(운영 폰이 모드를 바꾼 흉내).
final class _Server {
  _Server({this.runMode = 'LIVE', this.lease = 4});

  String runMode;
  final int lease;

  /// 받은 요청(차례).
  final List<http.BaseRequest> seen = <http.BaseRequest>[];

  late final MockClient client = MockClient((http.Request r) async {
    seen.add(r);
    final String path = r.url.path;
    if (r.method == 'POST' && path == '/auth/v1/token') {
      return http.Response(
        jsonEncode(<String, Object?>{
          'access_token': 'access-1',
          'refresh_token': 'refresh-2',
          'expires_in': 3600,
        }),
        200,
      );
    }
    if (path.endsWith('/operator_run_mode')) {
      return http.Response('[{"run_mode":"$runMode","lease_epoch":4}]', 200);
    }
    if (path.endsWith('/operator_lease')) {
      return http.Response('[{"epoch":$lease}]', 200);
    }
    return http.Response('[]', 200);
  });

  /// GET 표 이름(차례).
  List<String> get tables => seen
      .where((http.BaseRequest r) => r.method == 'GET')
      .map((http.BaseRequest r) => r.url.pathSegments.last)
      .toList();

  /// [from] 째 요청부터 읽기 표(`rm_*`) 요청의 질의 글자.
  List<String> rmQueries({int from = 0}) => seen
      .skip(from)
      .where(
        (http.BaseRequest r) =>
            r.method == 'GET' && r.url.pathSegments.last.startsWith('rm_'),
      )
      .map((http.BaseRequest r) => Uri.decodeComponent(r.url.query))
      .toList();
}

/// 🆕 R351 신뢰 시각(기기 벽시계 감시).
ViewerServerClock _clock() =>
    ViewerServerClock(wall: const ViewerDeviceClock());

/// 🆕 R357 원천 한 벌.
ViewerLink _link(http.Client client, ViewerSessionVault vault) =>
    viewerLinkOf(client, vault, serverClock: _clock());

/// 판정 흘림 없음(칸만 볼 때).
Stream<ViewerCommandGate> _noGate() => const Stream<ViewerCommandGate>.empty();

/// 비동기 사슬(세션 → 실행 모드 → 칸 → 읽기)을 흘린다 — 도는 표시가 있어 settle 은 쓰지 않는다.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 10));
  await tester.pump(const Duration(milliseconds: 10));
  await tester.pump(const Duration(milliseconds: 10));
}

/// 지금 앱 칸의 컨테이너.
ProviderContainer _appContainer(WidgetTester tester) =>
    ProviderScope.containerOf(
      tester.element(find.byType(AutoAlphaQuantViewerApp)),
    );

void main() {
  test(
    '🆕 R357 한 모드 한 벌(모드 셋 다) = 읽기 22표 · 명령 창구가 그 모드 하나 · 판정 = 넣은 것 그대로',
    () {
      final ViewerLink link = _link(
        _counting(<http.BaseRequest>[]),
        const ViewerEmptyVault(),
      );
      for (final RunMode m in RunMode.values) {
        final ViewerWiring w = viewerWiringOf(link, m, gate: _noGate);
        expect(w.models.mode, m);
        expect(
          w.commands.api,
          isA<ViewerCommandApi>().having(
            (ViewerCommandApi a) => a.mode,
            'mode',
            m,
          ),
        );
        expect(identical(w.commands.gate, _noGate), isTrue);
      }
    },
  );

  test('🆕 R357 빈 보관소 → 실행 모드 첫 읽기 = 모름(못 읽음) · 망 요청 0', () async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    final ViewerLink link = _link(_counting(seen), const ViewerEmptyVault());
    expect(
      await link.source.watchRunMode().first,
      const ViewerRunModeUnknown(ViewerCommandClosedReason.runModeUnreachable),
    );
    expect(seen, isEmpty);
  });

  test('🆕 R357 페어링 보관소 → 같은 http 로 실행 모드 행 → 리스 · 세대 같음 = 그 모드를 안다 · 다름 = 모름(세대 다름)', () async {
    final _Server live = _Server();
    expect(
      await _link(live.client, _PairedVault()).source.watchRunMode().first,
      const ViewerRunModeKnown(RunMode.live),
    );
    expect(live.tables, <String>['operator_run_mode', 'operator_lease']);
    final _Server sim = _Server(runMode: 'SIM_INTERNAL');
    expect(
      await _link(sim.client, _PairedVault()).source.watchRunMode().first,
      const ViewerRunModeKnown(RunMode.simInternal),
    );
    final _Server stale = _Server(lease: 5);
    expect(
      await _link(stale.client, _PairedVault()).source.watchRunMode().first,
      const ViewerRunModeUnknown(ViewerCommandClosedReason.runModeStale),
    );
  });

  test(
    '🆕 R357 화면 모드 칸 = 그 모드 창구 묶음 · 그 모드 J-4 창구 · 넣은 판정 · 신뢰 시각은 모드가 바뀌어도 하나',
    () async {
      final ViewerLink link = _link(
        _counting(<http.BaseRequest>[]),
        const ViewerEmptyVault(),
      );
      final ViewerScopeOf scopeOf = viewerScopeOf(link);
      final ProviderContainer sim = ProviderContainer(
        overrides: scopeOf(
          RunMode.simInternal,
          () => Stream<ViewerCommandGate>.value(
            const ViewerCommandOpen(RunMode.simInternal),
          ),
        ),
      );
      addTearDown(sim.dispose);
      expect(sim.read(viewerReadModelsProvider).mode, RunMode.simInternal);
      expect(
        sim.read(journalBlindReviewCommandApiProvider),
        isA<ViewerCommandApi>().having(
          (ViewerCommandApi a) => a.mode,
          'mode',
          RunMode.simInternal,
        ),
      );
      expect(
        await sim.read(viewerCommandGateProvider.future),
        const ViewerCommandOpen(RunMode.simInternal),
      );
      final ProviderContainer live = ProviderContainer(
        overrides: scopeOf(RunMode.live, _noGate),
      );
      addTearDown(live.dispose);
      expect(live.read(viewerReadModelsProvider).mode, RunMode.live);
      // 🆕 R370 화면 시계 객체는 칸마다 · 박자마다 새것 — 시각은 같은 신뢰 시각 하나.
      for (final ProviderContainer c in <ProviderContainer>[sim, live]) {
        expect(
          c.read(shellClockProvider),
          isA<ViewerFreshnessClock>().having(
            (ViewerFreshnessClock k) => k.source,
            'source',
            same(link.serverClock),
          ),
        );
      }
    },
  );

  test('빈 보관소 = 읽기 null · 쓰기 = 하지 못함(던짐)', () async {
    const ViewerEmptyVault v = ViewerEmptyVault();
    expect(await v.read(), isNull);
    await expectLater(v.write('x'), throwsStateError);
  });

  test('빈 보관소 → 게이트 첫 사건 = 연결 없음(notPaired) · 망 요청 0', () async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    final ViewerReadModels m = viewerWiringOf(
      _link(_counting(seen), const ViewerEmptyVault()),
      viewerScreenModeBeforeKnown,
      gate: _noGate,
    ).models;
    final Object? first = await m.watchGate().first.then<Object?>(
      (ReadModelGate g) => g,
      onError: (Object e) => e,
    );
    expect(
      first,
      isA<ReadModelSourceFailure>().having(
        (ReadModelSourceFailure f) => f.kind,
        'kind',
        ReadModelSourceFailureKind.notPaired,
      ),
    );
    expect(viewerGateNoticeOf(first!), same(ViewerGateText.signedOut));
    expect(seen, isEmpty);
  });

  test('칸 전부 = 창구 묶음 · 저장소 · 셸', () {
    final ViewerReadModels m = viewerWiringOf(
      _link(_counting(<http.BaseRequest>[]), const ViewerEmptyVault()),
      RunMode.live,
      gate: _noGate,
    ).models;
    final ProviderContainer c = ProviderContainer(
      overrides: viewerAppOverrides(
        m,
        serverClock: anchoredClock(),
        commands: stallCommands(),
      ),
    );
    addTearDown(c.dispose);
    expect(c.read(viewerReadModelsProvider), same(m));
    expect(c.read(shellPlatformProvider), isNotNull);
  });

  testWidgets(
    '앱 한 벌(빈 보관소 · main 과 같은 길) = 실전 칸 «연결 정보 없음» 한 줄 · 셸 0 · 망 요청 0',
    (WidgetTester tester) async {
      final List<http.BaseRequest> seen = <http.BaseRequest>[];
      await tester.pumpWidget(
        viewerApp(
          _counting(seen),
          const ViewerEmptyVault(),
          wall: const ViewerDeviceClock(),
        ),
      );
      await _settle(tester);
      expect(
        tester.widget<Text>(find.byKey(const Key('v00-gate-headline'))).data,
        ViewerGateText.signedOut.headline,
      );
      expect(
        _appContainer(tester).read(viewerReadModelsProvider).mode,
        RunMode.live,
      );
      expect(find.byType(ShellRoot), findsNothing);
      expect(seen, isEmpty);
      // 주기 읽기 타이머를 걷는다(듣는 것이 사라지면 원천이 멈춘다).
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    '🆕 R357 🔴 앱 한 벌(페어링 · 운영 폰 = 모의) → 모의 칸 · 읽기 표 요청 = 모의만(실전 칸을 먼저 세우지 않는다) → 운영 폰이 실전으로 바꾸면 칸째 새로 · 그 뒤 = 실전만',
    (WidgetTester tester) async {
      final _Server server = _Server(runMode: 'SIM_INTERNAL');
      await tester.pumpWidget(
        viewerApp(
          server.client,
          _PairedVault(),
          wall: const ViewerDeviceClock(),
        ),
      );
      await _settle(tester);
      final ProviderContainer sim = _appContainer(tester);
      expect(sim.read(viewerReadModelsProvider).mode, RunMode.simInternal);
      expect(
        sim.read(journalBlindReviewCommandApiProvider),
        isA<ViewerCommandApi>().having(
          (ViewerCommandApi a) => a.mode,
          'mode',
          RunMode.simInternal,
        ),
      );
      // 명령 판정 = 실제 길(실행 모드 읽기 → 뿌리 → 그 칸 판정) · 모의 칸 = 모의로 열림.
      sim.read(viewerCommandGateProvider);
      await tester.pump();
      expect(
        viewerCommandGateNow(sim.read(viewerCommandGateProvider)),
        const ViewerCommandOpen(RunMode.simInternal),
      );
      final List<String> before = server.rmQueries();
      expect(before, isNotEmpty);
      expect(before, everyElement(contains('SIM_INTERNAL')));
      expect(before, everyElement(isNot(contains('LIVE'))));
      // 실행 모드 읽기 = 뿌리 하나(같은 주기 · 모드마다 따로 돌리지 않는다).
      final List<String> runModeReads = server.tables
          .where((String t) => t == 'operator_run_mode')
          .toList();
      expect(runModeReads, hasLength(1));

      server.runMode = 'LIVE';
      final int mark = server.seen.length;
      await tester.pump(const Duration(seconds: 15));
      await _settle(tester);
      final ProviderContainer live = _appContainer(tester);
      expect(identical(live, sim), isFalse);
      expect(live.read(viewerReadModelsProvider).mode, RunMode.live);
      live.read(viewerCommandGateProvider);
      await tester.pump();
      expect(
        viewerCommandGateNow(live.read(viewerCommandGateProvider)),
        const ViewerCommandOpen(RunMode.live),
      );
      expect(server.rmQueries(from: mark), isNotEmpty);
      // 다음 주기까지 흘려 옛 칸의 읽기가 멈췄는지 본다.
      final int after = server.seen.length;
      await tester.pump(const Duration(seconds: 15));
      await _settle(tester);
      final List<String> later = server.rmQueries(from: after);
      expect(later, isNotEmpty);
      expect(later, everyElement(contains('LIVE')));
      expect(later, everyElement(isNot(contains('SIM_INTERNAL'))));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
