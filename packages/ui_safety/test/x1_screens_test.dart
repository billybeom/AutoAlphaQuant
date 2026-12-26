// 🆕 E16j-b — X1 기기 이전 화면(01 §42) — 읽기 모델 = 계약 픽스처(`x1/*`).
//
// 🔴 화면은 받은 글자 · 차례 그대로 · 코드 칸 = 그리지 않음 · 동작 = VM · 행이 준 것만(쓰기 주입 null = 버튼 0) · 결과 = 엔진 글자 ·
//    제출 실패 = 정적 문장 · 확인 대화 0 · D-03 건너뛰기 0 · 슬롯 = 빌더(없으면 자리 부재).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

Map<String, dynamic> _row(String name) =>
    ((jsonDecode(
                  File('../domain_contracts/fixtures/x1/$name.json')
                      .readAsStringSync(),
                ) as Map<String, dynamic>)['rows']
                as List<dynamic>)
            .first
        as Map<String, dynamic>;

class _Repo implements MigrationRepository {
  final StreamController<X1PlanWizardVm> plan =
      StreamController<X1PlanWizardVm>();
  final StreamController<X1RecoveryVm> receive =
      StreamController<X1RecoveryVm>();
  final StreamController<X1RecoveryVm> emergency =
      StreamController<X1RecoveryVm>();

  @override
  Stream<X1PlanWizardVm> watchPlanWizard() => plan.stream;

  @override
  Stream<X1RecoveryVm> watchPlanRecovery() => receive.stream;

  @override
  Stream<X1RecoveryVm> watchEmergencyRecovery() => emergency.stream;

  /// 🔴 기다리지 않는다 — 듣는 쪽이 없던 흐름의 close() 는 끝나지 않는다.
  void close() {
    unawaited(plan.close());
    unawaited(receive.close());
    unawaited(emergency.close());
  }
}

class _Links implements AppLinkOpener {
  final List<String> opened = <String>[];

  @override
  void open(String link) => opened.add(link);
}

class _Actions extends UnimplementedSafetyActions {
  _Actions({this.fail = false});

  final bool fail;
  final List<(SafetyActionId, Map<String, String>)> calls =
      <(SafetyActionId, Map<String, String>)>[];

  @override
  Future<SafetyActionResult> run(
    SafetyActionId id, {
    Map<String, String> args = const <String, String>{},
  }) async {
    calls.add((id, args));
    if (fail) throw StateError('제출 실패');
    return SafetyActionResult(
      actionRunId: 'run-1',
      id: id,
      level: UiLevel.blocked,
      headline: '엔진 결과 글자',
      reasonCode: 'OPEN_ORDERS_REMAIN',
      retryable: true,
    );
  }
}

/// 동작 결과를 시험이 차례로 낸다(목록이 결과보다 먼저 오는 쪽).
class _Later extends UnimplementedSafetyActions {
  _Later(this._results);

  final List<Future<SafetyActionResult>> _results;

  @override
  Future<SafetyActionResult> run(
    SafetyActionId id, {
    Map<String, String> args = const <String, String>{},
  }) => _results.removeAt(0);
}

/// 모두 받아들여진다(결과 글자 = 계약 표본 행) — 시험이 엔진처럼 다음 목록을 낸다.
class _Accepts extends UnimplementedSafetyActions {
  @override
  Future<SafetyActionResult> run(
    SafetyActionId id, {
    Map<String, String> args = const <String, String>{},
  }) async => _res(id, null);
}

/// 계약 표본 결과 행.
SafetyActionResult _res(SafetyActionId id, String? code) =>
    ((jsonDecode(
              File('../domain_contracts/fixtures/x1/x1_action_results.json')
                  .readAsStringSync(),
            ) as Map<String, dynamic>)['rows']
            as List<dynamic>)
        .map(
          (dynamic r) => SafetyActionResult.fromJson(r as Map<String, dynamic>),
        )
        .firstWhere(
          (SafetyActionResult r) => r.id == id && r.reasonCode == code,
        );

double _offset(WidgetTester t) =>
    t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

Future<void> _tapAt(WidgetTester t, Key key) async {
  await t.scrollUntilVisible(
    find.byKey(key),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await t.ensureVisible(find.byKey(key));
  await t.pump();
  await t.tap(find.byKey(key));
  await _settle(t);
}

/// 이 글자가 그 열쇠 카드 안에 있나.
Finder _in(String card, String text) =>
    find.descendant(of: find.byKey(Key(card)), matching: find.text(text));

/// 결과 줄 = 한 줄 · 머리([head]) 바로 아래([below] 위).
void _underHead(WidgetTester t, String text, Key head, Finder below) {
  expect(find.text(text), findsOneWidget);
  final double y = t.getTopLeft(find.text(text)).dy;
  expect(y, greaterThanOrEqualTo(t.getBottomLeft(find.byKey(head)).dy));
  expect(y, lessThan(t.getTopLeft(below).dy));
}

Future<(_Repo, _Links)> _pump(
  WidgetTester t,
  Widget screen, {
  SafetyActions? actions,
  SafetyX1SlotBuilder? slot,
}) async {
  t.view.physicalSize = const Size(800, 3200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final _Repo repo = _Repo();
  addTearDown(repo.close);
  final _Links links = _Links();
  await t.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        safetyMigrationRepositoryProvider.overrideWithValue(repo),
        safetyLinkOpenerProvider.overrideWithValue(links),
        safetyActionsProvider.overrideWithValue(actions),
        safetyX1SlotBuilderProvider.overrideWithValue(slot),
      ],
      child: MaterialApp(home: Scaffold(body: screen)),
    ),
  );
  return (repo, links);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump();
}

Widget _slot(String id) => SizedBox(key: Key('slot:$id'), height: 10);

void main() {
  group('옛 폰', () {
    testWidgets(
      '🔴 시작 전 = D-03 한 장 + 시작 버튼(건너뛰기 0) · 누르면 `{}` 그대로 · 결과 = 엔진 글자',
      (WidgetTester t) async {
        final _Actions a = _Actions();
        final (_Repo repo, _) = await _pump(
          t,
          const X1PlanWizardScreen(),
          actions: a,
          slot: _slot,
        );
        expect(find.byKey(const Key('x1p-loading')), findsOneWidget);
        final X1PlanWizardVm vm = X1PlanWizardVm.fromJson(
          _row('plan_wizard_d03'),
        );
        repo.plan.add(vm);
        await _settle(t);
        expect(find.text(vm.headline), findsOneWidget);
        expect(find.text(vm.d03Card!.title), findsOneWidget);
        for (final RunbookStep s in vm.d03Card!.steps) {
          expect(find.text(s.text), findsOneWidget);
        }
        expect(find.text(vm.d03Card!.contactLine), findsOneWidget);
        expect(
          find.byKey(const Key('slot:EMERGENCY_CARD_PRINT')),
          findsOneWidget,
        );
        expect(find.byType(FilledButton), findsOneWidget);
        expect(find.byType(OutlinedButton), findsNothing);
        await t.tap(find.byKey(const Key('x1p-start')));
        await _settle(t);
        expect(a.calls.single.$1, SafetyActionId.x1PlanStart);
        expect(a.calls.single.$2, isEmpty);
        expect(find.text('엔진 결과 글자 (OPEN_ORDERS_REMAIN)'), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
      },
    );

    testWidgets('🔴 막힘 = 행 9 차례 · 줄 · 그만두기만 · 코드 글자 0 · 행 동작 args 그대로', (
      WidgetTester t,
    ) async {
      final _Actions a = _Actions();
      final (_Repo repo, _) = await _pump(
        t,
        const X1PlanWizardScreen(),
        actions: a,
      );
      final X1PlanWizardVm vm = X1PlanWizardVm.fromJson(
        _row('plan_wizard_blocked'),
      );
      repo.plan.add(vm);
      await _settle(t);
      final List<String> keys = <String>[
        for (final Element e in find.byType(Card).evaluate())
          (e.widget.key! as ValueKey<String>).value,
      ];
      expect(keys, <String>[
        for (final X1StepRow r in vm.rows) 'x1p-row-${r.code}',
      ]);
      expect(find.text(vm.windowText!), findsOneWidget);
      expect(find.text(vm.rows[1].lines.single), findsOneWidget);
      expect(find.text('OPEN_ORDERS_REMAIN'), findsNothing);
      expect(find.byType(OutlinedButton), findsOneWidget);
      await t.tap(
        find.byKey(const Key('x1p-row-ORDERS_CLEARED-act-X1_PLAN_ABORT')),
      );
      await _settle(t);
      expect(a.calls.single.$1, SafetyActionId.x1PlanAbort);
      expect(a.calls.single.$2, vm.rows[1].actions.single.args);
      expect(
        find.byKey(const Key('x1p-row-ORDERS_CLEARED-result')),
        findsOneWidget,
      );
    });

    testWidgets('이 단계 진행 = 진한 단추 · 그만두기 = 옅은 단추', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(
        t,
        const X1PlanWizardScreen(),
        actions: _Actions(),
      );
      repo.plan.add(X1PlanWizardVm.fromJson(_row('plan_wizard_demoted')));
      await _settle(t);
      Finder act(String wire) => find.byWidgetPredicate(
        (Widget w) =>
            w is ButtonStyleButton &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.endsWith('-act-$wire'),
      );
      expect(t.widget(act('X1_PLAN_STEP')), isA<FilledButton>());

      repo.plan.add(X1PlanWizardVm.fromJson(_row('plan_wizard_blocked')));
      await _settle(t);
      expect(t.widget(act('X1_PLAN_ABORT')), isA<OutlinedButton>());
    });

    testWidgets('잠김 = 잠김 글자 · 버튼 0 · 쓰기 주입 없음 = 버튼 0', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(
        t,
        const X1PlanWizardScreen(),
        actions: _Actions(),
      );
      final X1PlanWizardVm vm = X1PlanWizardVm.fromJson(
        _row('plan_wizard_locked'),
      );
      repo.plan.add(vm);
      await _settle(t);
      expect(find.text(vm.lockedLabel!), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);

      final (_Repo r2, _) = await _pump(t, const X1PlanWizardScreen());
      r2.plan.add(X1PlanWizardVm.fromJson(_row('plan_wizard_d03')));
      await _settle(t);
      expect(find.byType(FilledButton), findsNothing);
      // 행에 동작이 있어도 쓰기 주입이 없으면 버튼 0(뷰어 · 시험 조립).
      final (_Repo r3, _) = await _pump(t, const X1PlanWizardScreen());
      r3.plan.add(X1PlanWizardVm.fromJson(_row('plan_wizard_blocked')));
      await _settle(t);
      expect(find.byKey(const Key('x1p-row-ORDERS_CLEARED')), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
    });

    testWidgets('제출 자체 실패 = 정적 문장(접수증 아님)', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(
        t,
        const X1PlanWizardScreen(),
        actions: _Actions(fail: true),
      );
      repo.plan.add(X1PlanWizardVm.fromJson(_row('plan_wizard_d03')));
      await _settle(t);
      await t.tap(find.byKey(const Key('x1p-start')));
      await _settle(t);
      expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
    });

    testWidgets('티켓 = QR 슬롯 · 만료 절대 시각 · 줄 / 슬롯 빌더 없음 = 자리 부재', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(
        t,
        const X1PlanWizardScreen(),
        slot: _slot,
      );
      final X1PlanWizardVm vm = X1PlanWizardVm.fromJson(
        _row('plan_wizard_ticket'),
      );
      repo.plan.add(vm);
      await _settle(t);
      expect(
        find.byKey(const Key('slot:X1_TICKET_QR_DISPLAY')),
        findsOneWidget,
      );
      expect(find.text(vm.ticket!.expiresText!), findsOneWidget);
      final (_Repo r2, _) = await _pump(t, const X1PlanWizardScreen());
      r2.plan.add(vm);
      await _settle(t);
      expect(find.byKey(const Key('slot:X1_TICKET_QR_DISPLAY')), findsNothing);
    });

    testWidgets('읽기 오류 = 읽기 실패 문장', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(t, const X1PlanWizardScreen());
      repo.plan.addError(StateError('x'));
      await _settle(t);
      expect(find.text(SafetyLabels.x1ReadFailed), findsOneWidget);
    });
  });

  group('새 폰', () {
    testWidgets('🔴 비상 펜싱 = 끝 시각 글자 · 재발급 6행 차례 · 값 슬롯 · 기록 버튼 = 행 동작', (
      WidgetTester t,
    ) async {
      final _Actions a = _Actions();
      final (_Repo repo, _) = await _pump(
        t,
        const X1RecoveryScreen(route: X1RecoveryRoute.emergency),
        actions: a,
        slot: _slot,
      );
      final X1RecoveryVm vm = X1RecoveryVm.fromJson(
        _row('recovery_emergency_fencing'),
      );
      repo.emergency.add(vm);
      await _settle(t);
      expect(find.text(vm.fencing!.endsAtText!), findsOneWidget);
      final List<String> keys = <String>[
        for (final Element e in find.byType(Card).evaluate())
          (e.widget.key! as ValueKey<String>).value,
      ].where((String k) => k.startsWith('x1r-reissue-')).toList();
      expect(keys, <String>[
        for (final X1ReissueRow r in vm.reissue) 'x1r-reissue-${r.code}',
      ]);
      expect(
        find.byKey(const Key('slot:SECRET_X1_REISSUE')),
        findsNWidgets(
          vm.reissue.where((X1ReissueRow r) => r.reissueSlotId != null).length,
        ),
      );
      await t.tap(find.byKey(const Key('x1r-reissue-GITHUB_PAT-act')));
      await _settle(t);
      expect(a.calls.single.$1, SafetyActionId.x1ReissueRecord);
      expect(a.calls.single.$2['item'], 'GITHUB_PAT');
    });

    testWidgets('받기 = 스캔 슬롯 · 비상 시작 = 복구 코드 슬롯 + 시작 버튼', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(
        t,
        const X1RecoveryScreen(route: X1RecoveryRoute.plan),
        actions: _Actions(),
        slot: _slot,
      );
      repo.receive.add(X1RecoveryVm.fromJson(_row('recovery_plan_scan')));
      await _settle(t);
      expect(find.byKey(const Key('slot:X1_TICKET_QR_SCAN')), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      final (_Repo r2, _) = await _pump(
        t,
        const X1RecoveryScreen(route: X1RecoveryRoute.emergency),
        actions: _Actions(),
        slot: _slot,
      );
      final X1RecoveryVm e = X1RecoveryVm.fromJson(
        _row('recovery_emergency_start'),
      );
      r2.emergency.add(e);
      await _settle(t);
      expect(
        find.byKey(const Key('slot:SECRET_X1_RECOVERY_CODE')),
        findsOneWidget,
      );
      expect(find.text(e.startAction!.label), findsOneWidget);
      expect(find.text(e.noticeText!), findsOneWidget);
    });

    testWidgets('🔴 게이트 생체 = 단계 5행 차례 · 게이트 글자 · 생체 단계 동작', (
      WidgetTester t,
    ) async {
      final _Actions a = _Actions();
      final (_Repo repo, _) = await _pump(
        t,
        const X1RecoveryScreen(route: X1RecoveryRoute.plan),
        actions: a,
      );
      final X1RecoveryVm vm = X1RecoveryVm.fromJson(
        _row('recovery_gate_biometric'),
      );
      repo.receive.add(vm);
      await _settle(t);
      final List<String> rows = <String>[
        for (final Element e in find.byType(Card).evaluate())
          (e.widget.key! as ValueKey<String>).value,
      ].where((String k) => k.startsWith('x1r-row-')).toList();
      expect(rows, <String>[
        for (final X1StepRow r in vm.steps) 'x1r-row-${r.code}',
      ]);
      expect(find.text(vm.gate!.observeText!), findsOneWidget);
      expect(find.text(vm.gate!.actionLine!), findsOneWidget);
      for (final String l in vm.gate!.checklistLines) {
        expect(find.text(l), findsOneWidget);
      }
      expect(find.text('X1_BIOMETRIC_PENDING'), findsNothing);
      await t.tap(
        find.byKey(
          const Key('x1r-row-BIOMETRIC_CONFIRMED-act-X1_RECOVERY_STEP'),
        ),
      );
      await _settle(t);
      expect(a.calls.single.$2['step'], 'BIOMETRIC_CONFIRMED');
    });

    testWidgets('🔴 RECOVERY_FULL = 링크 하나(엔진 완성) · 버튼 0', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _Links links) = await _pump(
        t,
        const X1RecoveryScreen(route: X1RecoveryRoute.emergency),
        actions: _Actions(),
      );
      final X1RecoveryVm vm = X1RecoveryVm.fromJson(_row('recovery_full'));
      repo.emergency.add(vm);
      await _settle(t);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      await t.tap(find.byKey(const Key('x1r-restart')));
      await _settle(t);
      expect(links.opened, <String>[vm.restartLink!.deepLink]);
    });
  });

  // 🆕 v1.61(01 §69 · 미결 531) — 복원한 새 폰은 생체 전까지 온보딩 밖으로 나가지 못한다: 증권사 키 화면으로 가는 길 = 이 링크 하나.
  group('🆕 v1.61 증권사 키 링크 — 새 폰', () {
    for (final (String name, X1RecoveryRoute route)
        in <(String, X1RecoveryRoute)>[
          ('recovery_keys_missing', X1RecoveryRoute.plan),
          ('recovery_gate_biometric', X1RecoveryRoute.emergency),
        ]) {
      testWidgets('🔴 $name = 링크 하나(엔진 완성 · 단계 목록 앞) · 누르면 그 화면', (
        WidgetTester t,
      ) async {
        final (_Repo repo, _Links links) = await _pump(
          t,
          X1RecoveryScreen(route: route),
          actions: _Actions(),
        );
        final X1RecoveryVm vm = X1RecoveryVm.fromJson(_row(name));
        (route == X1RecoveryRoute.plan ? repo.receive : repo.emergency).add(vm);
        await _settle(t);
        final Finder link = find.byKey(const Key('x1r-keys'));
        expect(
          find.descendant(of: link, matching: find.text(vm.keysLink!.label)),
          findsOneWidget,
        );
        expect(
          t.getTopLeft(link).dy,
          lessThan(
            t
                .getTopLeft(
                  find.text(vm.steps.first.title, skipOffstage: false),
                )
                .dy,
          ),
        );
        expect(find.byKey(const Key('x1r-restart')), findsNothing);
        await t.tap(link);
        await _settle(t);
        expect(links.opened, <String>[vm.keysLink!.deepLink]);
      });
    }

    testWidgets('엔진이 주지 않으면(RECOVERY_FULL · 받기 전) 링크 0', (
      WidgetTester t,
    ) async {
      for (final String name in <String>[
        'recovery_full',
        'recovery_plan_scan',
      ]) {
        final (_Repo repo, _) = await _pump(
          t,
          const X1RecoveryScreen(route: X1RecoveryRoute.plan),
          actions: _Actions(),
        );
        repo.receive.add(X1RecoveryVm.fromJson(_row(name)));
        await _settle(t);
        expect(find.byKey(const Key('x1r-headline')), findsOneWidget);
        expect(find.byKey(const Key('x1r-keys')), findsNothing);
      }
    });
  });

  // 🔴 시작되면 엔진이 시작 버튼을 비운다 · 그만두면 행이 빠진다 · 계획이 실패로 닫히면 같은 열쇠로 시작 버튼이 다시 선다 → 시험 대역도
  //    버튼 · 행을 빼고 다시 넣어 본다(설계 13 §8 R284 · 미결 264).
  group('🆕 R284 결과 문장 — 옛 폰', () {
    final X1PlanWizardVm d03 = X1PlanWizardVm.fromJson(_row('plan_wizard_d03'));
    final X1PlanWizardVm rows = X1PlanWizardVm.fromJson(
      _row('plan_wizard_blocked'),
    );
    final String started = _res(SafetyActionId.x1PlanStart, null).headline;
    final String aborted = _res(SafetyActionId.x1PlanAbort, null).headline;
    const String stuck = '엔진 결과 글자 (OPEN_ORDERS_REMAIN)';
    const String row = 'x1p-row-ORDERS_CLEARED';
    const Key abort = Key('$row-act-X1_PLAN_ABORT');
    const Key start = Key('x1p-start');
    const Key head = Key('x1p-headline');
    const Size small = Size(400, 300);
    final Finder window = find.byKey(const Key('x1p-window'));

    Future<void> show(WidgetTester t, _Repo repo, X1PlanWizardVm vm) async {
      repo.plan.add(vm);
      await _settle(t);
    }

    Future<_Repo> pump(WidgetTester t, SafetyActions a, {Size? size}) async {
      final (_Repo repo, _) = await _pump(
        t,
        const X1PlanWizardScreen(),
        actions: a,
      );
      if (size != null) t.view.physicalSize = size;
      return repo;
    }

    testWidgets('🔴 시작하면 버튼이 빠진다 — 결과 문장은 머리 아래 한 줄로 남는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Accepts());
      await show(t, repo, d03);
      await _tapAt(t, start);
      expect(find.text(started), findsOneWidget);
      await show(t, repo, rows);
      expect(find.byKey(start), findsNothing);
      _underHead(t, started, head, window);
      expect(find.byKey(const Key('x1p-start-result')), findsOneWidget);
      // 목록이 다시 와도(1분 주기) 줄은 남는다.
      await show(t, repo, rows.copyWith(windowText: '창 글자 2'));
      _underHead(t, started, head, window);
    });

    testWidgets('🔴 그만두면 행이 빠진다 — 결과 문장은 머리 아래 한 줄로 남는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Accepts());
      await show(t, repo, rows);
      await _tapAt(t, abort);
      expect(_in(row, aborted), findsOneWidget);
      await show(t, repo, d03);
      _underHead(t, aborted, head, find.byKey(const Key('x1p-d03')));
    });

    testWidgets('🔴 시작 버튼이 남으면(거부) 결과 = 버튼 아래 한 줄(머리 아래에 겹쳐 그리지 않는다)', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Actions());
      await show(t, repo, d03);
      await _tapAt(t, start);
      await show(t, repo, d03.copyWith(windowText: '창 글자'));
      expect(find.text(stuck), findsOneWidget);
      expect(
        t.getTopLeft(find.text(stuck)).dy,
        greaterThanOrEqualTo(t.getBottomLeft(find.byKey(start)).dy),
      );
    });

    testWidgets('🔴 행이 남으면 결과 = 그 행 안 한 줄(머리 아래에 겹쳐 그리지 않는다)', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Actions());
      await show(t, repo, rows);
      await _tapAt(t, abort);
      await show(t, repo, rows.copyWith(windowText: '창 글자 2'));
      expect(find.text(stuck), findsOneWidget);
      expect(_in(row, stuck), findsOneWidget);
    });

    testWidgets('🔴 계획이 다른 곳에서 실패로 닫혀 시작 버튼이 다시 서도 옛 «시작» 결과는 되살아나지 않는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Accepts());
      await show(t, repo, d03);
      await _tapAt(t, start);
      await show(t, repo, rows);
      expect(find.text(started), findsOneWidget);
      await show(t, repo, d03);
      expect(find.byKey(start), findsOneWidget);
      expect(find.text(started), findsNothing);
      // 다시 시작하면 새 결과가 선다.
      await _tapAt(t, start);
      expect(find.text(started), findsOneWidget);
      await show(t, repo, rows);
      _underHead(t, started, head, window);
    });

    testWidgets('🔴 다시 선 자리가 낸 적 없이 다시 빠지면(다른 곳에서 시작) 줄 0 · 자리를 옮기지 않는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Accepts(), size: small);
      await show(t, repo, d03);
      await _tapAt(t, start);
      await show(t, repo, rows);
      await show(t, repo, d03);
      await t.drag(find.byKey(const Key('x1p-root')), const Offset(0, -150));
      await t.pump();
      final double at = _offset(t);
      expect(at, greaterThan(0));
      await show(t, repo, rows);
      await t.pump();
      expect(_offset(t), at);
      t.view.physicalSize = const Size(800, 3200);
      await t.pump();
      expect(find.text(started), findsNothing);
      expect(find.text(SafetyLabels.submitNotAccepted), findsNothing);
      expect(find.byKey(const Key('x1p-start-result')), findsNothing);
    });

    testWidgets('🔴 시작 → 그만두기 → 다시 시작: 옛 «시작» · 옛 «그만둠» 결과가 되살아나지 않는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Accepts());
      await show(t, repo, d03);
      await _tapAt(t, start);
      await show(t, repo, rows);
      await _tapAt(t, abort);
      expect(find.text(started), findsNothing, reason: '머리 = 마지막 제출 하나');
      expect(find.text(aborted), findsOneWidget);
      await show(t, repo, d03);
      expect(find.text(started), findsNothing);
      _underHead(t, aborted, head, find.byKey(const Key('x1p-d03')));
      await _tapAt(t, start);
      await show(t, repo, rows);
      expect(find.byKey(const Key(row)), findsOneWidget);
      expect(find.text(aborted), findsNothing);
      _underHead(t, started, head, window);
    });

    testWidgets('🔴 남은 행의 결과 줄은 다른 행이 새로 서도 그대로다(걷는 것 = 다시 선 자리뿐)', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Actions());
      await show(t, repo, rows.copyWith(rows: rows.rows.take(2).toList()));
      await _tapAt(t, abort);
      await show(t, repo, rows);
      expect(_in(row, stuck), findsOneWidget);
    });

    testWidgets('🔴 목록이 결과보다 먼저 와도 맨 위 · 결과 문장은 머리 아래에 보인다', (
      WidgetTester t,
    ) async {
      final Completer<SafetyActionResult> done =
          Completer<SafetyActionResult>();
      final _Repo repo = await pump(
        t,
        _Later(<Future<SafetyActionResult>>[done.future]),
        size: small,
      );
      await show(t, repo, d03);
      await _tapAt(t, start);
      expect(_offset(t), greaterThan(0));
      await show(t, repo, rows);
      await t.pump();
      expect(_offset(t), 0);
      expect(find.byKey(const Key('x1p-start-result')), findsNothing);
      done.complete(_res(SafetyActionId.x1PlanStart, null));
      await _settle(t);
      expect(find.text(started).hitTestable(), findsOneWidget);
    });

    testWidgets('🔴 거부 뒤 다시 시작 — 목록이 먼저 와도 옛 거부 문장을 머리 아래에 그리지 않는다', (
      WidgetTester t,
    ) async {
      final Completer<SafetyActionResult> second =
          Completer<SafetyActionResult>();
      final SafetyActionResult no = _res(
        SafetyActionId.x1PlanStart,
        'X1_LIVE_ONLY',
      );
      final String text = '${no.headline} (${no.reasonCode})';
      final _Repo repo = await pump(
        t,
        _Later(<Future<SafetyActionResult>>[
          Future<SafetyActionResult>.value(no),
          second.future,
        ]),
      );
      await show(t, repo, d03);
      await _tapAt(t, start);
      expect(find.text(text), findsOneWidget);
      await _tapAt(t, start);
      await show(t, repo, rows);
      expect(find.text(text), findsNothing);
      second.complete(_res(SafetyActionId.x1PlanStart, null));
      await _settle(t);
      expect(find.text(text), findsNothing);
      _underHead(t, started, head, window);
    });

    testWidgets('🔴 제출 자체 실패인데 시작됐다 = 정적 문장이 머리 아래에 남는다(지어낸 결과 0)', (
      WidgetTester t,
    ) async {
      final Completer<SafetyActionResult> done =
          Completer<SafetyActionResult>();
      final _Repo repo = await pump(
        t,
        _Later(<Future<SafetyActionResult>>[done.future]),
      );
      await show(t, repo, d03);
      await _tapAt(t, start);
      await show(t, repo, rows);
      done.completeError(StateError('끊김'));
      await _settle(t);
      expect(find.byKey(const Key('x1p-start-result-failed')), findsOneWidget);
      _underHead(t, SafetyLabels.submitNotAccepted, head, window);
    });

    testWidgets('🔴 낸 적 없으면 버튼이 빠져도 줄 0 · 자리를 옮기지 않는다', (WidgetTester t) async {
      final _Repo repo = await pump(t, _Accepts(), size: small);
      await show(t, repo, d03);
      await t.drag(find.byKey(const Key('x1p-root')), const Offset(0, -150));
      await t.pump();
      final double at = _offset(t);
      expect(at, greaterThan(0));
      await show(t, repo, rows);
      await t.pump();
      expect(_offset(t), at);
      expect(find.text(started), findsNothing);
    });

    testWidgets('🔴 맨 위로 = 빠진 순간 한 번만 — 목록이 다시 와도(1분 주기) 보던 자리를 옮기지 않는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, _Accepts(), size: small);
      await show(t, repo, d03);
      await _tapAt(t, start);
      final double sent = _offset(t);
      expect(sent, greaterThan(0));
      await show(t, repo, d03.copyWith(windowText: '창 글자'));
      await t.pump();
      expect(_offset(t), sent);
      await show(t, repo, rows);
      await t.pump();
      expect(_offset(t), 0);
      await t.drag(find.byKey(const Key('x1p-root')), const Offset(0, -150));
      await t.pump();
      final double at = _offset(t);
      expect(at, greaterThan(0));
      await show(t, repo, rows.copyWith(windowText: '창 글자 2'));
      await t.pump();
      expect(_offset(t), at);
    });

    testWidgets('🔴 빠진 바로 그때 화면을 떠나도 오류 0', (WidgetTester t) async {
      final _Repo repo = await pump(t, _Accepts());
      await show(t, repo, d03);
      await _tapAt(t, start);
      repo.plan.add(rows);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(X1PlanWizardScreen), findsNothing);
    });
  });

  group('🆕 R284 결과 문장 — 새 폰', () {
    final X1RecoveryVm emergency = X1RecoveryVm.fromJson(
      _row('recovery_emergency_start'),
    );
    final X1RecoveryVm fencing = X1RecoveryVm.fromJson(
      _row('recovery_emergency_fencing'),
    );
    final X1RecoveryVm gate = X1RecoveryVm.fromJson(
      _row('recovery_gate_biometric'),
    );
    final String started = _res(SafetyActionId.x1EmergencyStart, null).headline;
    final String recorded = _res(SafetyActionId.x1ReissueRecord, null).headline;
    final String stepped = _res(SafetyActionId.x1RecoveryStep, null).headline;
    const Key start = Key('x1r-start');
    const String pat = 'x1r-reissue-GITHUB_PAT';
    const String bio = 'x1r-row-BIOMETRIC_CONFIRMED';

    void underHead(WidgetTester t, String text) => _underHead(
      t,
      text,
      const Key('x1r-headline'),
      find.byKey(const Key('x1r-kind')),
    );

    Future<_Repo> pump(
      WidgetTester t, {
      X1RecoveryRoute route = X1RecoveryRoute.emergency,
      Size? size,
    }) async {
      final (_Repo repo, _) = await _pump(
        t,
        X1RecoveryScreen(route: route),
        actions: _Accepts(),
      );
      if (size != null) t.view.physicalSize = size;
      return repo;
    }

    Future<void> show(WidgetTester t, _Repo repo, X1RecoveryVm vm) async {
      repo.emergency.add(vm);
      await _settle(t);
    }

    testWidgets('🔴 비상 시작하면 버튼이 빠진다 — 결과 문장은 머리 아래 · 맨 위로', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t, size: const Size(400, 180));
      await show(t, repo, emergency);
      await _tapAt(t, start);
      expect(_offset(t), greaterThan(0));
      await show(t, repo, fencing);
      await t.pump();
      expect(_offset(t), 0);
      expect(find.byKey(start), findsNothing);
      underHead(t, started);
      expect(find.text(started).hitTestable(), findsOneWidget);
    });

    testWidgets('🔴 시작 버튼이 다시 서도 옛 «시작» 결과는 되살아나지 않는다', (WidgetTester t) async {
      final _Repo repo = await pump(t);
      await show(t, repo, emergency);
      await _tapAt(t, start);
      await show(t, repo, fencing);
      expect(find.text(started), findsOneWidget);
      await show(t, repo, emergency);
      expect(find.byKey(start), findsOneWidget);
      expect(find.text(started), findsNothing);
    });

    testWidgets('🔴 재발급 행 = 남으면 그 행 안 한 줄 · 빠지면 머리 아래 · 다시 서면 0', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t);
      await show(t, repo, fencing);
      await _tapAt(t, const Key('$pat-act'));
      expect(_in(pat, recorded), findsOneWidget);
      await show(t, repo, fencing.copyWith(windowText: '창 글자'));
      expect(find.text(recorded), findsOneWidget);
      expect(_in(pat, recorded), findsOneWidget);
      await show(t, repo, gate);
      expect(find.byKey(const Key(pat)), findsNothing);
      underHead(t, recorded);
      await show(t, repo, fencing);
      expect(find.byKey(const Key(pat)), findsOneWidget);
      expect(find.text(recorded), findsNothing);
    });

    testWidgets('🔴 단계 행 = 남으면 그 행 안 한 줄 · 빠지면 머리 아래 · 다시 서면 0', (
      WidgetTester t,
    ) async {
      final _Repo repo = await pump(t);
      await show(t, repo, gate);
      await _tapAt(t, const Key('$bio-act-X1_RECOVERY_STEP'));
      expect(_in(bio, stepped), findsOneWidget);
      await show(t, repo, gate.copyWith(windowText: '창 글자'));
      expect(find.text(stepped), findsOneWidget);
      expect(_in(bio, stepped), findsOneWidget);
      await show(t, repo, fencing);
      expect(find.byKey(const Key(bio)), findsNothing);
      underHead(t, stepped);
      await show(t, repo, gate);
      expect(find.byKey(const Key(bio)), findsOneWidget);
      expect(find.text(stepped), findsNothing);
    });

    testWidgets('🔴 받기 갈래도 같다(같은 화면 · 다른 흐름)', (WidgetTester t) async {
      final _Repo repo = await pump(t, route: X1RecoveryRoute.plan);
      repo.receive.add(gate);
      await _settle(t);
      await _tapAt(t, const Key('$bio-act-X1_RECOVERY_STEP'));
      repo.receive.add(X1RecoveryVm.fromJson(_row('recovery_full')));
      await _settle(t);
      underHead(t, stepped);
      repo.receive.add(gate);
      await _settle(t);
      expect(find.text(stepped), findsNothing);
    });
  });
}
