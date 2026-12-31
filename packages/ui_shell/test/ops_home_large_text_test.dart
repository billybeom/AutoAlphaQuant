// test/ops_home_large_text_test.dart — 글자를 키운 좁은 폰(360)의 홈 «기록 대조» 카드(설계 13 §8 R490).
//
// 🔴 지키는 것: 평범한 날의 긴 상태(«아직 연결 전: 점검 안 함» · 엔진 `ledger_views.dart`)에서도 넘침 0 · 이름이 한 글자씩 서지 않는다 ·
//    상태가 이름 위에 겹치지 않는다 · 보통 글자에서는 전처럼 한 줄(상태 = 오른쪽 끝).

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'golden/golden_support.dart';
import 'shell_fakes.dart';

const String _kNotYet = '아직 연결 전: 점검 안 함';

Future<DiagnosticsVm> _pump(
  WidgetTester tester, {
  required double textScale,
  required String state,
}) async {
  tester.view.physicalSize = const Size(360, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final HoldHomeInputs base = holdHomeInputs();
  final DiagnosticsVm diag = base.diag.copyWith(
    cells: <DiagnosticCell>[
      for (final DiagnosticCell c in base.diag.cells)
        c.copyWith(stateLabel: state),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: holdHomeOverrides(
        inputs: (
          today: base.today,
          advice: base.advice,
          alloc: base.alloc,
          diag: diag,
          trust: base.trust,
        ),
        safety: (int call) => one(safetyFixtureRow(0)),
        opener: RecordingLinkOpener(),
      ),
      child: MaterialApp(
        theme: AaqTheme.light(),
        home: const Scaffold(body: OpsHome()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return diag;
}

(Rect, Rect) _row(WidgetTester tester, int i, DiagnosticCell c) {
  Rect at(String text) => tester.getRect(
    find.descendant(
      of: find.byKey(ValueKey<String>('h01-cell-$i')),
      matching: find.text(text),
    ),
  );
  return (at(c.label), at(c.stateLabel));
}

void main() {
  for (final double scale in <double>[1.3, 2]) {
    testWidgets('🔴 글자 $scale배 — 긴 상태가 다음 줄로 내려간다 · 넘침 0 · 겹침 0', (
      WidgetTester tester,
    ) async {
      final DiagnosticsVm diag = await _pump(
        tester,
        textScale: scale,
        state: _kNotYet,
      );
      expect(tester.takeException(), isNull);
      final Rect card = tester.getRect(find.byKey(const Key('h01-recon')));
      expect(diag.cells, isNotEmpty);
      for (final (int i, DiagnosticCell c) in diag.cells.indexed) {
        final (Rect name, Rect state) = _row(tester, i, c);
        expect(name.overlaps(state), isFalse, reason: c.label);
        expect(state.top, greaterThanOrEqualTo(name.bottom), reason: c.label);
        expect(state.right, lessThanOrEqualTo(card.right), reason: c.label);
        // 한 글자씩 세로로 서면 폭이 글자 하나다.
        expect(name.width, greaterThan(16 * scale * 3), reason: c.label);
      }
    });
  }

  testWidgets('보통 글자 · 짧은 상태 — 한 줄 그대로(상태 = 오른쪽 끝)', (
    WidgetTester tester,
  ) async {
    final DiagnosticsVm diag = await _pump(tester, textScale: 1, state: '일치');
    expect(tester.takeException(), isNull);
    final Rect card = tester.getRect(find.byKey(const Key('h01-recon')));
    for (final (int i, DiagnosticCell c) in diag.cells.indexed) {
      final (Rect name, Rect state) = _row(tester, i, c);
      expect((name.center.dy - state.center.dy).abs(), lessThan(1));
      expect(state.right, moreOrLessEquals(card.right - 20, epsilon: 0.5));
    }
  });
}
