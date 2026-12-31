// test/golden/unread_state_golden_test.dart — 새 값을 못 읽은 홈 · 알림 점과 «모든 주문이 막힌 까닭» 긴 글자(설계 13 §8 R484) 골든(이름 4 × 밝음 · 어둠 = 8장).
//
// 🔴 최초 베이스라인만 이 파일 하나로 찍는다:
//      flutter test --update-goldens test/golden/unread_state_golden_test.dart
// 🔴 프레임이 지키는 것: 못 읽었으면 초록 «정상»이 아니다 · 이미 막힌 말은 그대로 두고 아래에 덧붙인다 · 알림 점이 «긴급 없음»과 다르다.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import '../shell_fakes.dart';
import 'golden_support.dart';

/// 조립 앱이 잇는 엔진 문장의 대역(core `OrderStop.startupRejected` · 이 패키지는 core 를 싣지 않는다) — 가장 긴 글자.
const String _refused = '시작 전 점검을 통과하지 못해 주문을 내지 않습니다. 운용 관리에서 이유를 확인하세요.';

/// 값 하나 뒤에 읽기 실패.
Stream<SafetyState> _thenFails(SafetyState s) {
  final StreamController<SafetyState> c = StreamController<SafetyState>();
  addTearDown(c.close);
  c
    ..add(s)
    ..addError(StateError('시험'));
  return c.stream;
}

void main() {
  final HoldHomeInputs inputs = holdHomeInputs();
  final SafetyState normal = safetyFixtureRow(0);

  for (final (String name, bool fails, String? stop)
      in <(String, bool, String?)>[
        ('h01_unread_normal', true, null),
        ('h01_stop_refused', false, _refused),
        ('h01_stop_refused_unread', true, _refused),
      ]) {
    for (final Brightness b in Brightness.values) {
      testWidgets('$name ${brightnessSuffix(b)}', (WidgetTester tester) async {
        await pumpForGolden(
          tester,
          const OpsHome(),
          brightness: b,
          wrapApp: (Widget app) => ProviderScope(
            overrides: <Override>[
              ...holdHomeOverrides(
                inputs: inputs,
                safety: (int call) => fails ? _thenFails(normal) : one(normal),
                opener: RecordingLinkOpener(),
              ),
              if (stop != null)
                shellStatusLeadBuilderProvider.overrideWithValue(
                  (SafetyState _) => Text(stop),
                ),
            ],
            child: app,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(find.byKey(const Key('h01-status'))).dy,
          lessThan(kGoldenPhoneSize.height),
        );
        await expectGolden(name, b);
      });
    }
  }

  for (final Brightness b in Brightness.values) {
    testWidgets('s01_alerts_unread ${brightnessSuffix(b)}', (
      WidgetTester tester,
    ) async {
      await pumpForGolden(
        tester,
        const ShellBandOverlay(child: ShellRoot()),
        brightness: b,
        logicalSize: kGoldenPhoneSize,
        wrapApp: (Widget app) => ProviderScope(
          overrides: shellOverrides(
            platform: ShellPlatform.androidOperator,
            config: flagsOf(kFlagsLiveAuto),
            alerts: FakeShellAlertRepository(
              inbox: (int call) =>
                  Stream<List<AlertItem>>.error(StateError('시험')),
            ),
            bodies: const ShellRouteBodies(<String, ShellBodyBuilder>{}),
          ),
          child: app,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('s01-alerts-unread')), findsOneWidget);
      await expectGolden('s01_alerts_unread', b);
    });
  }
}
