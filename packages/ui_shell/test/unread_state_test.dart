// test/unread_state_test.dart — 새 값을 못 읽었을 때 홈 큰 카드와 알림 점이 «괜찮다»고 말하지 않는다(설계 13 §8 R484 · 미결 693 ⓑ · 679).
//
// 🔴 지키는 것: 값이 있던 뒤 읽기에 실패하면 초록 «정상»을 그대로 두지 않는다(«마지막으로 읽은 값»이라고 말한다) · 이미 나쁜 말을
//    하고 있었으면 그 말이 먼저다 · 알림을 못 읽은 것이 «긴급 없음»과 같아 보이지 않는다 · 다시 읽히면 둘 다 걷힌다.
// 이미 있는 시험: `ops_home_kill_switch_test`(막힌 까닭) · `shell_scaffold_test` TS-02(빨간 점).

// ignore_for_file: close_sinks — 만든 곳이 addTearDown 으로 닫는다.

import 'dart:async';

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

const Key _kCard = Key('h01-status');
const Key _kDot = Key('s01-p0-dot');
const Key _kUnread = Key('s01-alerts-unread');

SafetyState _row(int row, {bool kill = false}) =>
    safetyFixtureRow(row).copyWith(
      killSwitch: KillSwitchView(
        active: kill,
        stateLabel: kill ? '킬스위치 작동 중: 신규 주문을 막고 있습니다' : '킬스위치 꺼짐',
      ),
    );

Future<StreamController<SafetyState>> _home(
  WidgetTester tester, {
  Size size = const Size(390, 2400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final StreamController<SafetyState> c = StreamController<SafetyState>();
  addTearDown(c.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...holdHomeOverrides(
          inputs: holdHomeInputs(),
          safety: (int call) => c.stream,
          opener: RecordingLinkOpener(),
        ),
        shellStatusLeadBuilderProvider.overrideWithValue(fakeKillLead),
      ],
      child: MaterialApp(
        theme: AaqTheme.light(),
        home: const Scaffold(body: OpsHome()),
      ),
    ),
  );
  await tester.pump();
  return c;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

List<String?> _said(WidgetTester tester) =>
    shownTexts(tester, find.byKey(_kCard));

Color? _cardColor(WidgetTester tester) => tester
    .widget<Material>(
      find
          .ancestor(of: find.byKey(_kCard), matching: find.byType(Material))
          .first,
    )
    .color;

void main() {
  group('홈 큰 카드', () {
    testWidgets('🔴 «정상» 뒤에 읽기 실패 = 초록을 거두고 «마지막으로 읽은 값»이라고 말한다 · 다시 읽히면 제자리', (
      WidgetTester tester,
    ) async {
      final StreamController<SafetyState> c = await _home(tester);
      c.add(_row(0));
      await _settle(tester);
      expect(_said(tester), <String>['정상']);
      expect(_cardColor(tester), AaqHeroTones.light.normal.tone);

      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(_said(tester), <String>['안전 상태를 읽지 못했습니다', '마지막으로 읽은 값: 정상']);
      expect(_cardColor(tester), AaqHeroTones.light.watch.tone);
      expect(
        tester
            .widgetList<Icon>(
              find.descendant(
                of: find.byKey(_kCard),
                matching: find.byType(Icon),
              ),
            )
            .map((Icon i) => i.icon),
        isNot(contains(Icons.verified_rounded)),
      );

      c.add(_row(0));
      await _settle(tester);
      expect(_said(tester), <String>['정상']);
      expect(_cardColor(tester), AaqHeroTones.light.normal.tone);
    });

    testWidgets('🔴 이미 막혀 있었으면(킬스위치) 그 말이 먼저 · 색도 그대로 · 안내는 아래에', (
      WidgetTester tester,
    ) async {
      final StreamController<SafetyState> c = await _home(tester);
      final SafetyState s = _row(3, kill: true);
      c.add(s);
      await _settle(tester);
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(_said(tester), <String>[
        s.killSwitch.stateLabel,
        s.breakerLabel,
        '최신 값을 읽지 못했습니다. 위는 마지막으로 읽은 값입니다.',
      ]);
      expect(_cardColor(tester), AaqHeroTones.light.stop.tone);
    });

    testWidgets('🔴 막혀 있고 낙폭 단계는 정상 = 막힌 말만(못 읽었다고 «정상»을 덧붙이지 않는다)', (
      WidgetTester tester,
    ) async {
      final StreamController<SafetyState> c = await _home(tester);
      final SafetyState s = _row(0, kill: true);
      c.add(s);
      await _settle(tester);
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(_said(tester), <String>[
        s.killSwitch.stateLabel,
        '최신 값을 읽지 못했습니다. 위는 마지막으로 읽은 값입니다.',
      ]);
      expect(_cardColor(tester), AaqHeroTones.light.stop.tone);
    });

    for (final int row in <int>[1, 2, 3, 4]) {
      testWidgets('🔴 낙폭 단계 $row 뒤에 읽기 실패 = 단계 글자와 색은 그대로 · 안내는 아래에', (
        WidgetTester tester,
      ) async {
        final StreamController<SafetyState> c = await _home(tester);
        final SafetyState s = _row(row);
        c.add(s);
        await _settle(tester);
        final Color? before = _cardColor(tester);
        c.addError(StateError('read failed'));
        await _settle(tester);
        expect(_said(tester), <String>[
          s.breakerLabel,
          '최신 값을 읽지 못했습니다. 위는 마지막으로 읽은 값입니다.',
        ]);
        expect(_cardColor(tester), before);
      });
    }

    testWidgets('한 번도 못 읽음 = 지금처럼 다시 시도 칸', (WidgetTester tester) async {
      final StreamController<SafetyState> c = await _home(tester);
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(find.byKey(const Key('h01-status-fail')), findsOneWidget);
      expect(find.byKey(_kCard), findsNothing);
    });

    testWidgets('큰 글자 2 배 · 폭 320 = 넘침 0', (WidgetTester tester) async {
      final StreamController<SafetyState> c = await _home(
        tester,
        size: const Size(320, 4000),
        textScale: 2,
      );
      c.add(_row(0));
      await _settle(tester);
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(_said(tester), hasLength(2));
    });
  });

  group('홈 탭의 알림 점', () {
    final List<AlertItem> urgent = listFixture(
      FixturePaths.alerts12,
      AlertItem.fromJson,
    ).rows;
    final List<AlertItem> calm = listFixture(
      FixturePaths.m8AlertsDigest,
      AlertItem.fromJson,
    ).rows;

    Future<StreamController<List<AlertItem>>> shell(WidgetTester tester) async {
      final StreamController<List<AlertItem>> c =
          StreamController<List<AlertItem>>();
      addTearDown(c.close);
      await pumpShell(
        tester,
        overrides: shellOverrides(
          platform: ShellPlatform.androidOperator,
          config: flagsOf(kFlagsLiveAuto),
          alerts: FakeShellAlertRepository(inbox: (int call) => c.stream),
          bodies: dummyBodies(AppRoutes.all, <String>[]),
        ),
      );
      return c;
    }

    testWidgets('🔴 처음부터 못 읽음 = «긴급 없음»과 다른 표식 · 낭독도 말한다 · 읽히면 걷힌다', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final StreamController<List<AlertItem>> c = await shell(tester);
      expect(find.byKey(_kUnread), findsNothing, reason: '읽는 중 = 표식 0');
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(find.byKey(_kUnread), findsOneWidget);
      expect(find.byKey(_kDot), findsNothing);
      expect(find.bySemanticsLabel(RegExp('최신 알림을 읽지 못했습니다')), findsOneWidget);
      expect(
        tester.widget<Badge>(find.byKey(_kUnread)).backgroundColor,
        isNot(Theme.of(tester.element(find.byKey(_kUnread))).colorScheme.error),
        reason: '긴급(빨강)이라고 말하지도 않는다',
      );
      c.add(calm);
      await _settle(tester);
      expect(find.byKey(_kUnread), findsNothing);
      expect(find.byKey(_kDot), findsNothing);
      handle.dispose();
    });

    testWidgets('🔴 긴급 없음을 읽은 뒤 실패 = 못 읽음 표식', (WidgetTester tester) async {
      final StreamController<List<AlertItem>> c = await shell(tester);
      c.add(calm);
      await _settle(tester);
      expect(find.byType(Badge), findsNothing);
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(find.byKey(_kUnread), findsOneWidget);
    });

    testWidgets('🔴 긴급이 있던 뒤 실패 = 빨간 점 그대로', (WidgetTester tester) async {
      final StreamController<List<AlertItem>> c = await shell(tester);
      c.add(urgent);
      await _settle(tester);
      expect(find.byKey(_kDot), findsOneWidget);
      c.addError(StateError('read failed'));
      await _settle(tester);
      expect(find.byKey(_kDot), findsOneWidget);
      expect(find.byKey(_kUnread), findsNothing);
    });
  });
}
