// test/ops_home_kill_switch_test.dart — 킬스위치가 켜져 있는 동안의 홈 큰 상태 카드(설계 13 §8 R465 · 리뷰 6차 M1-03).
//
// 🔴 지키는 것: 켜져 있으면 카드가 «정상»이라고 말하지 않는다 · 글자 = 엔진 `killSwitch.stateLabel` 그대로 · 낙폭 단계가 함께
//    나쁘면 둘 다 보인다 · 꺼져 있으면 지금까지와 같다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'golden/golden_support.dart';
import 'kill_lead_fake.dart';
import 'shell_fakes.dart';

/// 엔진이 지금 내는 글자(core `safety/kill_switch.dart` `killSwitchViewOf`) — 가장 긴 줄바꿈을 본다.
const String _kOnLabel = '킬스위치 작동 중: 신규 주문을 막고 있습니다';

const Key _kCard = Key('h01-status');

/// [row] = 낙폭 단계(`safety_states` 행 0 정상 · 1 경보 · 2 축소 · 3 중지 · 4 정지).
SafetyState _on(int row) => safetyFixtureRow(row).copyWith(
  killSwitch: const KillSwitchView(active: true, stateLabel: _kOnLabel),
);

SafetyState _off(int row) => safetyFixtureRow(row).copyWith(
  killSwitch: const KillSwitchView(active: false, stateLabel: '킬스위치 꺼짐'),
);

Future<RecordingLinkOpener> _pump(
  WidgetTester tester,
  SafetyState safety, {
  Size size = const Size(390, 2400),
  double textScale = 1,
  ThemeData? theme,
  bool wired = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final RecordingLinkOpener opener = RecordingLinkOpener();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...holdHomeOverrides(
          inputs: holdHomeInputs(),
          safety: (int call) => one(safety),
          opener: opener,
        ),
        if (wired)
          shellStatusLeadBuilderProvider.overrideWithValue(fakeKillLead),
      ],
      child: MaterialApp(
        theme: theme ?? AaqTheme.light(),
        home: const Scaffold(body: OpsHome()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return opener;
}

List<IconData?> _icons(WidgetTester tester) => tester
    .widgetList<Icon>(
      find.descendant(of: find.byKey(_kCard), matching: find.byType(Icon)),
    )
    .map((Icon i) => i.icon)
    .toList();

Color? _cardColor(WidgetTester tester) => tester
    .widget<Material>(
      find
          .ancestor(of: find.byKey(_kCard), matching: find.byType(Material))
          .first,
    )
    .color;

void main() {
  testWidgets('🔴 낙폭은 정상 · 킬스위치만 켜짐 = «정상»이 아니라 엔진 글자 · 정지 색', (
    WidgetTester tester,
  ) async {
    final SafetyState s = _on(0);
    expect(s.breakerLevel, BreakerLevel.normal, reason: '전제');
    await _pump(tester, s);
    expect(shownTexts(tester, find.byKey(_kCard)), <String>[_kOnLabel]);
    expect(find.text(s.breakerLabel), findsNothing, reason: '홈 어디에도 «정상» 없음');
    expect(_cardColor(tester), AaqHeroTones.light.stop.tone);
    expect(_icons(tester), isNot(contains(Icons.verified_rounded)));
  });

  for (final int row in <int>[1, 2, 3, 4]) {
    testWidgets('🔴 킬스위치 + 낙폭 단계 $row = 둘 다 보인다(킬스위치가 위)', (
      WidgetTester tester,
    ) async {
      final SafetyState s = _on(row);
      expect(s.breakerLevel, isNot(BreakerLevel.normal), reason: '전제');
      await _pump(tester, s);
      expect(shownTexts(tester, find.byKey(_kCard)), <String>[
        _kOnLabel,
        s.breakerLabel,
      ]);
      expect(_cardColor(tester), AaqHeroTones.light.stop.tone);
    });
  }

  for (final int row in <int>[0, 1, 2, 3, 4]) {
    testWidgets('꺼짐 · 낙폭 단계 $row = 지금까지와 같다(단계 글자 하나 · 단계 색)', (
      WidgetTester tester,
    ) async {
      final SafetyState s = _off(row);
      await _pump(tester, s);
      expect(shownTexts(tester, find.byKey(_kCard)), <String>[s.breakerLabel]);
      expect(_cardColor(tester), switch (s.breakerLevel) {
        BreakerLevel.normal => AaqHeroTones.light.normal.tone,
        BreakerLevel.alert ||
        BreakerLevel.reduced => AaqHeroTones.light.watch.tone,
        BreakerLevel.halted ||
        BreakerLevel.stopped => AaqHeroTones.light.stop.tone,
      });
    });
  }

  testWidgets('글자를 이어 주지 않은 조립(뷰어) = 지금까지와 같다 — 셸이 스스로 읽지 않는다(C-7)', (
    WidgetTester tester,
  ) async {
    final SafetyState s = _on(0);
    await _pump(tester, s, wired: false);
    expect(shownTexts(tester, find.byKey(_kCard)), <String>[s.breakerLabel]);
  });

  testWidgets('누르면 지금처럼 차단 현황으로 간다', (WidgetTester tester) async {
    final RecordingLinkOpener opener = await _pump(tester, _on(0));
    await tester.tap(find.byKey(_kCard));
    expect(opener.opened, <String>[AppRoutes.m5BlockBoard]);
  });

  testWidgets('화면 낭독 = 한 덩어리 · 킬스위치와 낙폭 단계를 다 읽는다', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final SafetyState s = _on(3);
    await _pump(tester, s);
    final SemanticsNode node = tester.getSemantics(find.byKey(_kCard));
    expect(node.label, '$_kOnLabel\n${s.breakerLabel}');
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  for (final (double width, double scale) in const <(double, double)>[
    (390, 1.5),
    (320, 1.5),
    (320, 2.0),
  ]) {
    testWidgets('큰 글자 $scale 배 · 폭 $width = 넘침 0 · 글자가 카드 안에 다 있다', (
      WidgetTester tester,
    ) async {
      final SafetyState s = _on(2);
      await _pump(tester, s, size: Size(width, 4000), textScale: scale);
      expect(tester.takeException(), isNull);
      final Rect card = tester.getRect(find.byKey(_kCard));
      for (final String text in <String>[_kOnLabel, s.breakerLabel]) {
        final Finder f = find.descendant(
          of: find.byKey(_kCard),
          matching: find.text(text),
        );
        final Rect r = tester.getRect(f);
        expect(card.contains(r.topLeft), isTrue, reason: text);
        expect(card.contains(r.bottomRight), isTrue, reason: text);
        final Text w = tester.widget<Text>(f);
        expect((w.maxLines, w.overflow), (null, null), reason: '자르지 않는다');
      }
    });
  }
}
