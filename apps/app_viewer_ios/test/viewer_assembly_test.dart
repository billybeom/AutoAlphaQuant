// 🆕 R347(R345 VA4 · VA6 · VA8) — 조립 한 벌: 빈 보관소 → 세션 없음 → 게이트 «연결 없음» · 망 요청 0.
// 🆕 R351 — 창구 묶음에 신뢰 시각을 넣는다(392) · 앱 한 벌 = `viewerAssembly`(`main` 과 같은 길).
// 🆕 R354 — 한 벌(`viewerWiringOf`) = 읽기 · 명령 창구 · 명령 판정이 같은 http · 세션 · 화면 모드(01 §8 미결 400).

import 'dart:convert';

import 'package:app_viewer_ios/viewer_app.dart';
import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_commands.dart';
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
import 'package:ui_shell/ui_shell.dart' show ShellRoot, shellPlatformProvider;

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

/// 🆕 R354 인증 서버 · PostgREST 흉내 — 실행 모드 행(실전 · 세대 [epoch]) · 리스(세대 [lease]).
MockClient _backend(
  List<http.BaseRequest> seen, {
  int epoch = 4,
  int lease = 4,
}) => MockClient((http.Request r) async {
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
    return http.Response('[{"run_mode":"LIVE","lease_epoch":$epoch}]', 200);
  }
  if (path.endsWith('/operator_lease')) {
    return http.Response('[{"epoch":$lease}]', 200);
  }
  return http.Response('[]', 200);
});

/// 🆕 R351 신뢰 시각(기기 벽시계 감시).
ViewerServerClock _clock() =>
    ViewerServerClock(wall: const ViewerDeviceClock());

void main() {
  test('읽기 화면 모드 = 실전(252 닫힌 쪽 · VA4)', () {
    expect(viewerReadMode, RunMode.live);
    final ViewerReadModels m = viewerReadModelsOf(
      _counting(<http.BaseRequest>[]),
      const ViewerEmptyVault(),
      serverClock: _clock(),
    );
    expect(m.mode, RunMode.live);
  });

  test('🆕 R354 한 벌 = 화면 모드 실전 · 명령 창구 = 뷰어 창구(같은 모드) · 읽기 쪽 = viewerReadModelsOf 와 같은 꼴', () {
    final ViewerWiring w = viewerWiringOf(
      _counting(<http.BaseRequest>[]),
      const ViewerEmptyVault(),
      serverClock: _clock(),
    );
    expect(w.models.mode, viewerReadMode);
    expect(
      w.commands.api,
      isA<ViewerCommandApi>().having(
        (ViewerCommandApi a) => a.mode,
        'mode',
        viewerReadMode,
      ),
    );
  });

  test('🆕 R354 빈 보관소 → 명령 판정 = 못 읽음 닫힘 · 망 요청 0', () async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    final ViewerWiring w = viewerWiringOf(
      _counting(seen),
      const ViewerEmptyVault(),
      serverClock: _clock(),
    );
    expect(
      await w.commands.gate().first,
      const ViewerCommandClosed(ViewerCommandClosedReason.runModeUnreachable),
    );
    expect(seen, isEmpty);
  });

  test(
    '🆕 R354 페어링 보관소 → 같은 http 로 실행 모드 행 → 리스 · 세대 같음 = 열림 · 다름 = 세대 다름',
    () async {
      final List<http.BaseRequest> seen = <http.BaseRequest>[];
      final ViewerWiring w = viewerWiringOf(
        _backend(seen),
        _PairedVault(),
        serverClock: _clock(),
      );
      expect(
        await w.commands.gate().first,
        const ViewerCommandOpen(RunMode.live),
      );
      expect(
        seen
            .where((http.BaseRequest r) => r.method == 'GET')
            .map((http.BaseRequest r) => r.url.pathSegments.last)
            .toList(),
        <String>['operator_run_mode', 'operator_lease'],
      );
      final ViewerWiring stale = viewerWiringOf(
        _backend(<http.BaseRequest>[], lease: 5),
        _PairedVault(),
        serverClock: _clock(),
      );
      expect(
        await stale.commands.gate().first,
        const ViewerCommandClosed(ViewerCommandClosedReason.runModeStale),
      );
    },
  );

  test(
    '🆕 R354 앱 한 벌(main 과 같은 길) → 판정 칸 = 그 한 벌의 판정 · J-4 창구 = 뷰어 창구',
    () async {
      final ProviderContainer c = ProviderContainer(
        overrides: viewerAssembly(
          _backend(<http.BaseRequest>[]),
          _PairedVault(),
          wall: const ViewerDeviceClock(),
        ),
      );
      addTearDown(c.dispose);
      expect(
        await c.read(viewerCommandGateProvider.future),
        const ViewerCommandOpen(RunMode.live),
      );
      expect(
        c.read(journalBlindReviewCommandApiProvider),
        isA<ViewerCommandApi>(),
      );
    },
  );

  test('빈 보관소 = 읽기 null · 쓰기 = 하지 못함(던짐)', () async {
    const ViewerEmptyVault v = ViewerEmptyVault();
    expect(await v.read(), isNull);
    await expectLater(v.write('x'), throwsStateError);
  });

  test('빈 보관소 → 게이트 첫 사건 = 연결 없음(notPaired) · 망 요청 0', () async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    final ViewerReadModels m = viewerReadModelsOf(
      _counting(seen),
      const ViewerEmptyVault(),
      serverClock: _clock(),
    );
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
    final ViewerReadModels m = viewerReadModelsOf(
      _counting(<http.BaseRequest>[]),
      const ViewerEmptyVault(),
      serverClock: _clock(),
    );
    final ProviderContainer c = ProviderContainer(
      overrides: viewerAppOverrides(
        m,
        clock: const ViewerDeviceClock(),
        commands: stallCommands(),
      ),
    );
    addTearDown(c.dispose);
    expect(c.read(viewerReadModelsProvider), same(m));
    expect(c.read(shellPlatformProvider), isNotNull);
  });

  testWidgets('앱 한 벌(빈 보관소 · main 과 같은 길) = «연결 정보 없음» 한 줄 · 셸 0 · 망 요청 0', (
    WidgetTester tester,
  ) async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: viewerAssembly(
          _counting(seen),
          const ViewerEmptyVault(),
          wall: const ViewerDeviceClock(),
        ),
        child: const AutoAlphaQuantViewerApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(
      tester.widget<Text>(find.byKey(const Key('v00-gate-headline'))).data,
      ViewerGateText.signedOut.headline,
    );
    expect(find.byType(ShellRoot), findsNothing);
    expect(seen, isEmpty);
    // 주기 읽기 타이머를 걷는다(듣는 것이 사라지면 원천이 멈춘다).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
