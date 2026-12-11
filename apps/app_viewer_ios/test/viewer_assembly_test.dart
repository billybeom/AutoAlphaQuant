// 🆕 R347(R345 VA4 · VA6 · VA8) — 조립 한 벌: 빈 보관소 → 세션 없음 → 게이트 «연결 없음» · 망 요청 0.
// 🆕 R351 — 창구 묶음에 신뢰 시각을 넣는다(392) · 앱 한 벌 = `viewerAssembly`(`main` 과 같은 길).

import 'package:app_viewer_ios/viewer_app.dart';
import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_shell.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_shell/ui_shell.dart' show ShellRoot, shellPlatformProvider;

/// 부르면 센다 — 빈 보관소에서는 0 이어야 한다.
MockClient _counting(List<http.BaseRequest> seen) =>
    MockClient((http.Request r) async {
      seen.add(r);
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
      overrides: viewerAppOverrides(m, clock: const ViewerDeviceClock()),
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
