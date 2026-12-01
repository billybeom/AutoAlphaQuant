// M5-1 킬스위치 화면(설계 13 §8 R178) — 읽기 모델 = 계약 픽스처(`m5/kill_switch_*`) · 접수증 = 픽스처 행.
//
// 🔴 골든 README 세 검사 중 둘을 위젯 시험으로 지킨다: 발동에 확인 대화가 없다 · 시각 글자는 VM 그대로(화면 계산 0).
// 🔴 기록이 적히면 엔진이 폼을 비운다 → 시험 대역도 성공 뒤 폼을 뺀다 · 접수증은 머리 아래에 남는다 · 다시 발동하면 폼이 다시 선다
//    (설계 13 §8 R284 · 미결 264).
// 🔴 발동은 차단이 먼저 원장에 서고 실계좌 취소(망)를 기다린다 → 읽기 모델이 접수증보다 먼저 와 버튼이 빠져도 접수증은 보인다 ·
//    누르는 순간 앞선 발동 결과를 걷는다(설계 13 §8 R319 · 미결 265 ⓒ).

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
                  File('../domain_contracts/fixtures/m5/$name')
                      .readAsStringSync(),
                ) as Map<String, dynamic>)['rows']
                as List<dynamic>)
            .first
        as Map<String, dynamic>;

KillSwitchScreenVm _vm(String name) => KillSwitchScreenVm.fromJson(_row(name));

CommandReceipt _receipt(String name, CommandState s) =>
    ((jsonDecode(
              File('../domain_contracts/fixtures/m5/$name').readAsStringSync(),
            ) as Map<String, dynamic>)['rows']
            as List<dynamic>)
        .map((dynamic r) => CommandReceipt.fromJson(r as Map<String, dynamic>))
        .firstWhere((CommandReceipt r) => r.state == s);

class _Repo implements KillSwitchGateRepository {
  final StreamController<KillSwitchScreenVm> c =
      StreamController<KillSwitchScreenVm>();

  @override
  Stream<KillSwitchScreenVm> watchKillSwitch() => c.stream;

  @override
  Stream<KillResumeGateVm> watchResumeGate() => const Stream.empty();

  Future<void> close() => c.close();
}

class _Api extends UnimplementedCommandApi {
  int activations = 0;
  final List<KillChecklistSubmission> sent = <KillChecklistSubmission>[];

  @override
  Future<CommandReceipt> activateKillSwitch() async {
    activations++;
    return _receipt(
      'kill_switch_activate_receipts.json',
      CommandState.executed,
    );
  }

  @override
  Future<CommandReceipt> confirmKillChecklist(
    KillChecklistSubmission submission,
  ) async {
    sent.add(submission);
    return _receipt('kill_checklist_receipts.json', CommandState.executed);
  }
}

/// 기록 제출의 접수증을 시험이 차례로 낸다(목록이 접수증보다 먼저 오는 쪽).
class _LaterApi extends _Api {
  _LaterApi(this._records);

  final List<Future<CommandReceipt>> _records;

  @override
  Future<CommandReceipt> confirmKillChecklist(
    KillChecklistSubmission submission,
  ) {
    sent.add(submission);
    return _records.removeAt(0);
  }
}

/// 발동의 접수증을 시험이 차례로 낸다(읽기 모델이 접수증보다 먼저 오는 쪽).
class _LaterActivate extends _Api {
  _LaterActivate(this._receipts);

  final List<Future<CommandReceipt>> _receipts;

  @override
  Future<CommandReceipt> activateKillSwitch() {
    activations++;
    return _receipts.removeAt(0);
  }
}

/// 발동 제출 자체가 실패한다.
class _FailApi extends _Api {
  @override
  Future<CommandReceipt> activateKillSwitch() async =>
      throw StateError('제출 실패');
}

/// 기록 접수증(표본 행) — [code] null = 실행됨.
CommandReceipt _record(String? code) =>
    ((jsonDecode(
              File(
                '../domain_contracts/fixtures/m5/kill_checklist_receipts.json',
              ).readAsStringSync(),
            ) as Map<String, dynamic>)['rows']
            as List<dynamic>)
        .map((dynamic r) => CommandReceipt.fromJson(r as Map<String, dynamic>))
        .firstWhere((CommandReceipt r) => r.rejectReasonCode == code);

final String _kRecorded = _record(null).stateLabel;
final String _kMissing = _record('KILL_CHECKLIST_ITEM_MISSING').stateLabel;

final CommandReceipt _activatedReceipt = _receipt(
  'kill_switch_activate_receipts.json',
  CommandState.executed,
);

/// 발동 접수증 글자(엔진 — 실행됨).
final String _kActivated = _activatedReceipt.stateLabel;

/// 거부된 발동 접수증(글자 = 시험).
const String _kRefused = '거부됨 — 원장이 닫혀 있습니다';
final CommandReceipt _refusedReceipt = _activatedReceipt.copyWith(
  state: CommandState.rejected,
  stateLabel: _kRefused,
);

Future<void> _tapActivate(WidgetTester t) async {
  await t.tap(find.byKey(const Key('m51-activate')));
  await t.pump();
  await t.pump();
}

Future<void> _submitRecord(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const Key('m51-record-submit')));
  await t.pump();
  await t.tap(find.byKey(const Key('m51-record-submit')));
  await t.pump();
  await t.pump();
}

Finder _inForm(String text) => find.descendant(
  of: find.byKey(const Key('m51-form')),
  matching: find.text(text),
);

double _offset(WidgetTester t) =>
    t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

Future<void> _toSubmit(WidgetTester t) => t.scrollUntilVisible(
  find.byKey(const Key('m51-record-submit')),
  200,
  scrollable: find.byType(Scrollable).first,
);

/// 접수증 = 한 줄 · 머리(상태 · 발동 줄) 바로 아래([below] 위).
void _expectUnderHead(WidgetTester t, String text, Finder below) {
  expect(find.text(text), findsOneWidget);
  final double y = t.getTopLeft(find.text(text)).dy;
  final Finder activated = find.byKey(const Key('m51-activated'));
  final Finder head = activated.evaluate().isEmpty
      ? find.byKey(const Key('m51-state'))
      : activated;
  expect(y, greaterThanOrEqualTo(t.getBottomLeft(head).dy));
  expect(y, lessThan(t.getTopLeft(below).dy));
}

class _Links implements AppLinkOpener {
  final List<String> opened = <String>[];

  @override
  void open(String link) => opened.add(link);
}

Future<(_Repo, _Links)> _pump(WidgetTester tester, CommandApi? api) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final _Repo repo = _Repo();
  final _Links links = _Links();
  addTearDown(repo.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        safetyKillSwitchGateRepositoryProvider.overrideWithValue(repo),
        safetyKillCommandApiProvider.overrideWithValue(api),
        safetyLinkOpenerProvider.overrideWithValue(links),
      ],
      child: const MaterialApp(home: Scaffold(body: KillSwitchScreen())),
    ),
  );
  return (repo, links);
}

Future<void> _show(
  WidgetTester tester,
  _Repo repo,
  KillSwitchScreenVm vm,
) async {
  repo.c.add(vm);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('꺼짐 — 버튼 한 번 = 발동 한 번 · 확인 대화 0 · 접수증 글자 그대로 · 경로 3 · 폼 0', (
    WidgetTester tester,
  ) async {
    final _Api api = _Api();
    final (_Repo repo, _) = await _pump(tester, api);
    final KillSwitchScreenVm vm = _vm('kill_switch_off.json');
    await _show(tester, repo, vm);
    expect(find.text(vm.stateLabel), findsOneWidget);
    for (final String l in vm.pathLines) {
      expect(find.text(l), findsOneWidget);
    }
    expect(find.byKey(const Key('m51-form')), findsNothing);
    await tester.tap(find.byKey(const Key('m51-activate')));
    await tester.pump();
    await tester.pump();
    expect(api.activations, 1);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.text(
        _receipt(
          'kill_switch_activate_receipts.json',
          CommandState.executed,
        ).stateLabel,
      ),
      findsOneWidget,
    );
  });

  testWidgets('명령 창구 없음(기기 id 없음) = 발동 버튼 · 제출 부재', (
    WidgetTester tester,
  ) async {
    final (_Repo repo, _) = await _pump(tester, null);
    await _show(tester, repo, _vm('kill_switch_off.json'));
    expect(find.byKey(const Key('m51-activate')), findsNothing);
    await _show(tester, repo, _vm('kill_switch_active_unrecorded.json'));
    expect(find.byKey(const Key('m51-form')), findsOneWidget);
    expect(find.byKey(const Key('m51-record-submit')), findsNothing);
  });

  testWidgets('켜짐 · 기록 전 — 취소 보고 · 폼 칸 → 제출 꼴 그대로(카드 정적 대응) · 접수증 · 버튼 부재', (
    WidgetTester tester,
  ) async {
    final _Api api = _Api();
    final (_Repo repo, _) = await _pump(tester, api);
    final KillSwitchScreenVm vm = _vm('kill_switch_active_unrecorded.json');
    await _show(tester, repo, vm);
    expect(find.byKey(const Key('m51-activate')), findsNothing);
    expect(find.text(vm.cancelHeadline!), findsOneWidget);
    expect(find.text(vm.checklistStateLabel!), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('m51-rule-action')),
      '신규 진입 멈춤',
    );
    await tester.tap(find.byKey(const Key('m51-choice-2-감정')));
    await tester.enterText(find.byKey(const Key('m51-emotion')), '불안');
    await tester.enterText(find.byKey(const Key('m51-intensity')), '7');
    await tester.enterText(find.byKey(const Key('m51-sleep')), '4');
    await tester.ensureVisible(find.byKey(const Key('m51-scenario-none')));
    await tester.tap(find.byKey(const Key('m51-scenario-none')));
    await tester.enterText(
      find.byKey(const Key('m51-resume-condition')),
      '뉴스 정리',
    );
    await tester.ensureVisible(find.byKey(const Key('m51-choice-5-전량 청산')));
    await tester.tap(find.byKey(const Key('m51-choice-5-전량 청산')));
    for (final String k in <String>[
      'm51-ack-queried',
      'm51-ack-cancelled',
      'm51-ack-zero',
    ]) {
      await tester.ensureVisible(find.byKey(Key(k)));
      await tester.tap(find.byKey(Key(k)));
    }
    await tester.enterText(find.byKey(const Key('m51-note')), '한 줄');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('m51-record-submit')));
    await tester.tap(find.byKey(const Key('m51-record-submit')));
    await tester.pump();
    await tester.pump();
    final KillChecklistSubmission s = api.sent.single;
    expect(s.ruleAction, '신규 진입 멈춤');
    expect(s.reasonKind, KillActivationReason.emotion);
    expect((s.emotion, s.intensity, s.sleepHours), ('불안', '7', '4'));
    expect(s.scenarioNone, isTrue);
    expect(s.resumeCondition, '뉴스 정리');
    expect(s.scope, KillActivationScope.liquidateAll);
    expect(
      (s.openOrdersQueried, s.openOrdersCancelled, s.remainingCountZero),
      (true, true, true),
    );
    expect(s.note, '한 줄');
    expect(
      find.text(
        _receipt(
          'kill_checklist_receipts.json',
          CommandState.executed,
        ).stateLabel,
      ),
      findsOneWidget,
    );
    final FilledButton submit = tester.widget<FilledButton>(
      find.byKey(const Key('m51-record-submit')),
    );
    expect(submit.onPressed, isNull, reason: '실행됨 = 다시 내지 않는다');
  });

  testWidgets('기록 뒤 — 해제 시각 줄 · 게이트 링크 = 셸 링크 · 폼 0 · 해제 버튼 0', (
    WidgetTester tester,
  ) async {
    final (_Repo repo, _Links links) = await _pump(tester, _Api());
    final KillSwitchScreenVm vm = _vm('kill_switch_recorded_waiting.json');
    await _show(tester, repo, vm);
    expect(find.text(vm.etaText!), findsOneWidget);
    expect(find.byKey(const Key('m51-form')), findsNothing);
    expect(find.byKey(const Key('m51-activate')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('m51-gate')));
    await tester.tap(find.byKey(const Key('m51-gate')));
    expect(links.opened, <String>[AppRoutes.m5ReleaseGate]);
  });

  testWidgets('잠김 = 잠김 줄 · 읽기 실패 = 전용 문장(꺼짐으로 그리지 않는다)', (
    WidgetTester tester,
  ) async {
    final (_Repo repo, _) = await _pump(tester, _Api());
    final KillSwitchScreenVm locked = _vm('kill_switch_locked.json');
    await _show(tester, repo, locked);
    expect(find.text(locked.lockedLabel!), findsOneWidget);
    expect(
      find.byKey(const Key('m51-activate')),
      findsOneWidget,
      reason: 'K150',
    );
    repo.c.addError(StateError('x'));
    await tester.pump();
    await tester.pump();
    expect(find.text(locked.lockedLabel!), findsOneWidget, reason: '마지막 값 유지');
  });

  testWidgets('첫 값 전 오류 = 읽기 실패 문장', (WidgetTester tester) async {
    final (_Repo repo, _) = await _pump(tester, _Api());
    repo.c.addError(StateError('x'));
    await tester.pump();
    await tester.pump();
    expect(find.text(SafetyLabels.killSwitchReadFailed), findsOneWidget);
  });

  group('🆕 R284 기록이 적히면 폼이 빠진다', () {
    final KillSwitchScreenVm off = _vm('kill_switch_off.json');
    final KillSwitchScreenVm open = _vm('kill_switch_active_unrecorded.json');
    final KillSwitchScreenVm waiting = _vm('kill_switch_recorded_waiting.json');
    final KillSwitchScreenVm locked = _vm('kill_switch_active_locked.json');
    const Size small = Size(400, 300);
    const Key cancel = Key('m51-cancel');

    testWidgets('🔴 접수증은 머리 아래 한 줄로 남는다', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      await _show(t, repo, open);
      await _submitRecord(t);
      expect(_inForm(_kRecorded), findsOneWidget);
      expect(find.text(_kRecorded), findsOneWidget);
      await _show(t, repo, waiting);
      expect(find.byKey(const Key('m51-form')), findsNothing);
      _expectUnderHead(t, _kRecorded, find.byKey(cancel));
      expect(find.byKey(const Key('m51-record-receipt')), findsOneWidget);
      // 읽기 모델이 다시 와도(1분 주기) 줄은 남는다.
      await _show(
        t,
        repo,
        waiting.copyWith(asOf: waiting.asOf.copyWith(label: '기준 2')),
      );
      _expectUnderHead(t, _kRecorded, find.byKey(cancel));
    });

    testWidgets('🔴 폼이 남으면(거부) 접수증 = 폼 안 한 줄(머리 아래에 겹쳐 그리지 않는다)', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(
        t,
        _LaterApi(<Future<CommandReceipt>>[
          Future<CommandReceipt>.value(_record('KILL_CHECKLIST_ITEM_MISSING')),
        ]),
      );
      await _show(t, repo, open);
      await _submitRecord(t);
      await _show(
        t,
        repo,
        open.copyWith(asOf: open.asOf.copyWith(label: '기준 2')),
      );
      expect(find.text(_kMissing), findsOneWidget);
      expect(_inForm(_kMissing), findsOneWidget);
    });

    testWidgets('🔴 낸 적 없으면 폼이 빠져도(다른 곳에서 기록) 줄 0 · 자리를 옮기지 않는다', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      t.view.physicalSize = small;
      await _show(t, repo, open);
      await t.drag(find.byKey(const Key('m51-root')), const Offset(0, -60));
      await t.pump();
      final double at = _offset(t);
      expect(at, greaterThan(0));
      await _show(t, repo, waiting);
      await t.pump();
      expect(_offset(t), at);
      expect(find.byKey(const Key('m51-record-receipt')), findsNothing);
      expect(find.byKey(const Key('m51-record-failed')), findsNothing);
    });

    testWidgets('🔴 폼 아래까지 내려가 있어도 맨 위로 — 접수증이 화면에 보인다', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      t.view.physicalSize = small;
      await _show(t, repo, open);
      await _toSubmit(t);
      await _submitRecord(t);
      expect(_offset(t), greaterThan(0));
      await _show(t, repo, waiting);
      await t.pump();
      expect(_offset(t), 0);
      expect(find.text(_kRecorded).hitTestable(), findsOneWidget);
    });

    testWidgets('🔴 목록이 접수증보다 먼저 와도 맨 위 · 접수증은 머리 아래에 보인다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterApi(<Future<CommandReceipt>>[done.future]),
      );
      t.view.physicalSize = small;
      await _show(t, repo, open);
      await _toSubmit(t);
      await _submitRecord(t);
      expect(_offset(t), greaterThan(0));
      await _show(t, repo, waiting);
      await t.pump();
      expect(_offset(t), 0);
      expect(find.byKey(const Key('m51-record-receipt')), findsNothing);
      done.complete(_record(null));
      await t.pump();
      await t.pump();
      expect(find.text(_kRecorded).hitTestable(), findsOneWidget);
    });

    testWidgets('🔴 거부 뒤 다시 제출 — 목록이 먼저 와도 옛 거부 문장을 머리 아래에 그리지 않는다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> second = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterApi(<Future<CommandReceipt>>[
          Future<CommandReceipt>.value(_record('KILL_CHECKLIST_ITEM_MISSING')),
          second.future,
        ]),
      );
      await _show(t, repo, open);
      await _submitRecord(t);
      expect(_inForm(_kMissing), findsOneWidget);
      await _submitRecord(t);
      await _show(t, repo, waiting);
      expect(find.text(_kMissing), findsNothing);
      second.complete(_record(null));
      await t.pump();
      await t.pump();
      expect(find.text(_kMissing), findsNothing);
      _expectUnderHead(t, _kRecorded, find.byKey(cancel));
    });

    testWidgets('🔴 제출 자체 실패인데 폼이 빠졌다 = 정적 문장이 머리 아래에 남는다(지어낸 접수증 0)', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterApi(<Future<CommandReceipt>>[done.future]),
      );
      await _show(t, repo, open);
      await _submitRecord(t);
      await _show(t, repo, waiting);
      done.completeError(StateError('끊김'));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-record-failed')), findsOneWidget);
      expect(find.byKey(const Key('m51-record-receipt')), findsNothing);
      _expectUnderHead(t, SafetyLabels.submitNotAccepted, find.byKey(cancel));
    });

    testWidgets('🔴 맨 위로 = 빠진 순간 한 번만 — 목록이 다시 와도(1분 주기) 보던 자리를 옮기지 않는다', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      t.view.physicalSize = small;
      KillSwitchScreenVm at(KillSwitchScreenVm v, String label) =>
          v.copyWith(asOf: v.asOf.copyWith(label: label));
      await _show(t, repo, at(open, '기준 1'));
      await _toSubmit(t);
      await _submitRecord(t);
      final double sent = _offset(t);
      expect(sent, greaterThan(0));
      await _show(t, repo, at(open, '기준 1-1'));
      await t.pump();
      expect(_offset(t), sent);
      await _show(t, repo, at(waiting, '기준 2'));
      await t.pump();
      expect(_offset(t), 0);
      await t.drag(find.byKey(const Key('m51-root')), const Offset(0, -120));
      await t.pump();
      final double moved = _offset(t);
      expect(moved, greaterThan(0));
      await _show(t, repo, at(waiting, '기준 3'));
      await t.pump();
      expect(_offset(t), moved);
    });

    testWidgets('🔴 빠진 바로 그때 화면을 떠나도 오류 0', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      await _show(t, repo, open);
      await _submitRecord(t);
      repo.c.add(waiting);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(KillSwitchScreen), findsNothing);
    });

    testWidgets(
      '🔴 다시 발동하면(폼이 다시 섬) 옛 접수증 0 · 칸 · 고름 · 확인 = 빈 채 · 제출을 낼 수 있다',
      (WidgetTester t) async {
        final _Api api = _Api();
        final (_Repo repo, _) = await _pump(t, api);
        await _show(t, repo, open);
        for (final String k in <String>[
          'm51-rule-action',
          'm51-emotion',
          'm51-intensity',
          'm51-sleep',
          'm51-scenario',
          'm51-resume-condition',
          'm51-note',
        ]) {
          await t.ensureVisible(find.byKey(Key(k)));
          await t.enterText(find.byKey(Key(k)), '옛 글');
        }
        for (final String k in <String>[
          'm51-choice-2-감정',
          'm51-choice-5-전량 청산',
          'm51-scenario-none',
          'm51-ack-queried',
          'm51-ack-cancelled',
          'm51-ack-zero',
        ]) {
          await t.ensureVisible(find.byKey(Key(k)));
          await t.pump();
          await t.tap(find.byKey(Key(k)));
          await t.pump();
        }
        await _submitRecord(t);
        await _show(t, repo, waiting);
        // 해제 뒤(꺼짐) 다시 발동 — M5-1 은 게이트 화면 아래 살아 있다(셸 링크 = 늘 push).
        await _show(t, repo, off);
        await _show(t, repo, open);
        expect(find.byKey(const Key('m51-form')), findsOneWidget);
        expect(find.text(_kRecorded), findsNothing);
        expect(find.byKey(const Key('m51-record-receipt')), findsNothing);
        await _submitRecord(t);
        expect(api.sent, hasLength(2), reason: '새 발동 = 제출을 낼 수 있다');
        expect(
          api.sent.first.openOrdersCancelled,
          isTrue,
          reason: '첫 발동에는 체크했다',
        );
        final KillChecklistSubmission s = api.sent.last;
        expect(
          (s.ruleAction, s.emotion, s.intensity, s.sleepHours),
          ('', '', '', ''),
        );
        expect((s.scenarioId, s.resumeCondition, s.note), ('', '', ''));
        expect((s.reasonKind, s.scope, s.scenarioNone), (null, null, false));
        expect(
          (s.openOrdersQueried, s.openOrdersCancelled, s.remainingCountZero),
          (false, false, false),
          reason: '🔴 지난 발동의 확인 3 을 물려주지 않는다',
        );
      },
    );

    testWidgets('🔴 꺼짐을 건너뛰고 폼이 다시 서도 옛 접수증 · 옛 «접수되지 않음» 0', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> lost = Completer<CommandReceipt>();
      final _LaterApi api = _LaterApi(<Future<CommandReceipt>>[
        Future<CommandReceipt>.value(_record(null)),
        lost.future,
        Future<CommandReceipt>.value(_record(null)),
      ]);
      final (_Repo repo, _) = await _pump(t, api);
      await _show(t, repo, open);
      await _submitRecord(t);
      await _show(t, repo, waiting);
      expect(find.text(_kRecorded), findsOneWidget);
      await _show(t, repo, open);
      expect(find.text(_kRecorded), findsNothing);
      await _submitRecord(t);
      await _show(t, repo, waiting);
      lost.completeError(StateError('끊김'));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-record-failed')), findsOneWidget);
      await _show(t, repo, open);
      expect(find.byKey(const Key('m51-record-failed')), findsNothing);
      // 새로 낸 적 없이 다시 빠지면 줄 0.
      await _show(t, repo, waiting);
      expect(find.byKey(const Key('m51-record-receipt')), findsNothing);
      expect(api.sent, hasLength(2));
    });

    testWidgets('🔴 다시 발동한 뒤 낸 적 없이 폼이 빠지면 보던 자리를 옮기지 않는다', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      t.view.physicalSize = small;
      await _show(t, repo, open);
      await _toSubmit(t);
      await _submitRecord(t);
      await _show(t, repo, waiting);
      await t.pump();
      expect(_offset(t), 0);
      await _show(t, repo, open);
      await t.drag(find.byKey(const Key('m51-root')), const Offset(0, -60));
      await t.pump();
      final double at = _offset(t);
      expect(at, greaterThan(0));
      await _show(t, repo, waiting);
      await t.pump();
      expect(_offset(t), at);
    });

    testWidgets('🔴 해제되면(꺼짐) 옛 접수증 두 줄(발동 · 기록)이 «꺼짐» 옆에 남지 않는다', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(t, _Api());
      final String activated = _receipt(
        'kill_switch_activate_receipts.json',
        CommandState.executed,
      ).stateLabel;
      await _show(t, repo, off);
      await t.tap(find.byKey(const Key('m51-activate')));
      await t.pump();
      await t.pump();
      expect(find.text(activated), findsOneWidget);
      await _show(t, repo, open);
      expect(find.text(activated), findsOneWidget, reason: '켜짐 = 남는다');
      await _submitRecord(t);
      await _show(t, repo, waiting);
      expect(find.text(activated), findsOneWidget);
      expect(find.text(_kRecorded), findsOneWidget);
      await _show(t, repo, off);
      expect(find.text(activated), findsNothing);
      expect(find.text(_kRecorded), findsNothing);
      expect(find.byKey(const Key('m51-activate')), findsOneWidget);
    });

    testWidgets('🔴 꺼짐 목록이 다시 와도 방금 낸 발동 접수증(거부 · 실패)은 그대로다', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(t, _FailApi());
      await _show(t, repo, off);
      await t.tap(find.byKey(const Key('m51-activate')));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-activate-failed')), findsOneWidget);
      await _show(
        t,
        repo,
        off.copyWith(asOf: off.asOf.copyWith(label: '기준 2')),
      );
      expect(find.byKey(const Key('m51-activate-failed')), findsOneWidget);
      // 다른 길(뷰어 · 파일)로 켜졌다 꺼지면 옛 «접수되지 않음»도 걷는다.
      await _show(t, repo, waiting);
      await _show(t, repo, off);
      expect(find.byKey(const Key('m51-activate-failed')), findsNothing);
    });

    testWidgets('🔴 낸 사이 꺼졌다(거부 «꺼져 있습니다») = 그 접수증은 머리 아래에 보인다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterApi(<Future<CommandReceipt>>[done.future]),
      );
      await _show(t, repo, open);
      await _submitRecord(t);
      await _show(t, repo, off);
      done.complete(_record('KILL_SWITCH_NOT_ACTIVE'));
      await t.pump();
      await t.pump();
      _expectUnderHead(
        t,
        _record('KILL_SWITCH_NOT_ACTIVE').stateLabel,
        find.byKey(const Key('m51-activate')),
      );
    });

    testWidgets('🔴 잠겼다 풀리면(같은 발동) 쓰던 칸 · 접수증이 그대로다', (WidgetTester t) async {
      final (_Repo repo, _) = await _pump(
        t,
        _LaterApi(<Future<CommandReceipt>>[
          Future<CommandReceipt>.value(_record('KILL_CHECKLIST_ITEM_MISSING')),
        ]),
      );
      await _show(t, repo, open);
      await t.enterText(find.byKey(const Key('m51-note')), '쓰던 줄');
      await _submitRecord(t);
      await _show(t, repo, locked);
      expect(find.byKey(const Key('m51-form')), findsNothing);
      await _show(t, repo, open);
      expect(_inForm(_kMissing), findsOneWidget);
      expect(find.text('쓰던 줄'), findsOneWidget);
    });
  });

  group('발동 접수증(버튼이 먼저 빠진다)', () {
    final KillSwitchScreenVm off = _vm('kill_switch_off.json');
    final KillSwitchScreenVm open = _vm('kill_switch_active_unrecorded.json');
    final KillSwitchScreenVm waiting = _vm('kill_switch_recorded_waiting.json');

    testWidgets('🔴 읽기 모델이 접수증보다 먼저 와 버튼이 빠져도 접수증은 한 줄로 보인다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[done.future]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      await _show(t, repo, open);
      expect(find.byKey(const Key('m51-activate')), findsNothing);
      expect(find.byKey(const Key('m51-activate-receipt')), findsNothing);
      done.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-activate-receipt')), findsOneWidget);
      _expectUnderHead(t, _kActivated, find.byKey(const Key('m51-cancel')));
      expect(find.byType(Dialog), findsNothing);
      // 읽기 모델이 다시 와도(1분 주기) · 기록이 적혀도 남는다.
      await _show(t, repo, waiting);
      expect(find.text(_kActivated), findsOneWidget);
    });

    testWidgets('🔴 버튼이 빠진 뒤 제출 자체 실패 = 정적 문장(지어낸 접수증 0)', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[done.future]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      await _show(t, repo, open);
      done.completeError(StateError('제출 실패'));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-activate-failed')), findsOneWidget);
      expect(find.byKey(const Key('m51-activate-receipt')), findsNothing);
      expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
    });

    testWidgets('🔴 실패 뒤 다시 눌러 켜지면 — 옛 «제출하지 못했습니다»가 «켜짐» 옆에 남지 않는다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> first = Completer<CommandReceipt>();
      final Completer<CommandReceipt> second = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[first.future, second.future]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      first.completeError(StateError('제출 실패'));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-activate-failed')), findsOneWidget);
      await _tapActivate(t);
      // 누르는 순간 걷는다(버튼이 아직 남아 있어도).
      expect(find.byKey(const Key('m51-activate')), findsOneWidget);
      expect(find.byKey(const Key('m51-activate-failed')), findsNothing);
      await _show(t, repo, open);
      expect(find.byKey(const Key('m51-activate-failed')), findsNothing);
      second.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('m51-activate-failed')), findsNothing);
      expect(find.text(_kActivated), findsOneWidget);
    });

    testWidgets('🔴 거부 뒤 다시 눌러 켜지면 — 옛 거부 접수증도 누르는 순간 걷는다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> second = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[
          Future<CommandReceipt>.value(_refusedReceipt),
          second.future,
        ]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      expect(find.text(_kRefused), findsOneWidget);
      await _tapActivate(t);
      expect(find.text(_kRefused), findsNothing);
      await _show(t, repo, open);
      expect(find.text(_kRefused), findsNothing);
      second.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(find.text(_kRefused), findsNothing);
      expect(find.text(_kActivated), findsOneWidget);
    });

    testWidgets('접수증이 먼저 오던 차례는 그대로 — 거부 = 버튼과 함께 남고 목록이 다시 와도 그대로', (
      WidgetTester t,
    ) async {
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[
          Future<CommandReceipt>.value(_refusedReceipt),
        ]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      await _show(
        t,
        repo,
        off.copyWith(asOf: off.asOf.copyWith(label: '기준 2')),
      );
      expect(find.text(_kRefused), findsOneWidget);
      expect(find.byKey(const Key('m51-activate')), findsOneWidget);
    });

    testWidgets('🔴 실패한 다음 성공 · 성공한 다음 실패 — 줄은 늘 마지막 결과 하나뿐', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> second = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[
          Future<CommandReceipt>.value(_refusedReceipt),
          second.future,
          Future<CommandReceipt>.value(_activatedReceipt),
        ]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      expect(find.text(_kRefused), findsOneWidget);
      await _tapActivate(t);
      second.completeError(StateError('제출 실패'));
      await t.pump();
      await t.pump();
      expect(find.text(_kRefused), findsNothing);
      expect(find.byKey(const Key('m51-activate-failed')), findsOneWidget);
      await _tapActivate(t);
      expect(find.byKey(const Key('m51-activate-failed')), findsNothing);
      expect(find.text(_kActivated), findsOneWidget);
    });

    testWidgets('🔴 두 번 눌러도(버튼이 빠지기 전) 두 접수증 모두 받는다 — 나중 것이 보인다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> first = Completer<CommandReceipt>();
      final Completer<CommandReceipt> second = Completer<CommandReceipt>();
      final _LaterActivate api = _LaterActivate(<Future<CommandReceipt>>[
        first.future,
        second.future,
      ]);
      final (_Repo repo, _) = await _pump(t, api);
      await _show(t, repo, off);
      await _tapActivate(t);
      await _tapActivate(t);
      expect(api.activations, 2);
      await _show(t, repo, open);
      second.complete(_refusedReceipt);
      await t.pump();
      await t.pump();
      expect(find.text(_kRefused), findsOneWidget);
      first.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(find.text(_kRefused), findsNothing);
      expect(find.text(_kActivated), findsOneWidget);
    });

    testWidgets('🔴 버튼이 빠진 뒤 온 접수증도 해제되면 걷힌다', (WidgetTester t) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[done.future]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      await _show(t, repo, open);
      done.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(find.text(_kActivated), findsOneWidget);
      await _show(t, repo, off);
      expect(find.text(_kActivated), findsNothing);
    });

    testWidgets('🔴 해제된 뒤 늦게 온 지난 발동의 접수증 · 실패는 «꺼짐» 옆에 그리지 않는다', (
      WidgetTester t,
    ) async {
      for (final bool fail in <bool>[false, true]) {
        final Completer<CommandReceipt> done = Completer<CommandReceipt>();
        final (_Repo repo, _) = await _pump(
          t,
          _LaterActivate(<Future<CommandReceipt>>[done.future]),
        );
        await _show(t, repo, off);
        await _tapActivate(t);
        await _show(t, repo, open);
        await _show(t, repo, off);
        fail
            ? done.completeError(StateError('제출 실패'))
            : done.complete(_activatedReceipt);
        await t.pump();
        await t.pump();
        expect(find.text(_kActivated), findsNothing, reason: 'fail=$fail');
        expect(
          find.byKey(const Key('m51-activate-failed')),
          findsNothing,
          reason: 'fail=$fail',
        );
        await t.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('🔴 해제된 뒤 다시 누름 — 지난 발동의 늦은 접수증은 그리지 않고 이번 접수증만 보인다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> old = Completer<CommandReceipt>();
      final Completer<CommandReceipt> now = Completer<CommandReceipt>();
      final (_Repo repo, _) = await _pump(
        t,
        _LaterActivate(<Future<CommandReceipt>>[old.future, now.future]),
      );
      await _show(t, repo, off);
      await _tapActivate(t);
      await _show(t, repo, open);
      await _show(t, repo, off);
      await _tapActivate(t);
      await _show(t, repo, open);
      old.complete(_refusedReceipt);
      await t.pump();
      await t.pump();
      expect(find.text(_kRefused), findsNothing);
      now.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(find.text(_kActivated), findsOneWidget);
    });

    testWidgets('🔴 접수증은 누를 때의 받는 쪽에 — 기다리는 사이 버튼을 다시 그려도 바뀌지 않는다', (
      WidgetTester t,
    ) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final _LaterActivate api = _LaterActivate(<Future<CommandReceipt>>[
        done.future,
      ]);
      final List<String> got = <String>[];
      Future<void> button(String who) => t.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            safetyKillCommandApiProvider.overrideWithValue(api),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: KillSwitchActivateButton(
                label: '발동',
                onStart: () => got.add('$who 시작'),
                onReceipt: (CommandReceipt? r) =>
                    got.add('$who ${r?.stateLabel}'),
              ),
            ),
          ),
        ),
      );
      await button('앞');
      await _tapActivate(t);
      await button('뒤');
      done.complete(_activatedReceipt);
      await t.pump();
      await t.pump();
      expect(got, <String>['앞 시작', '앞 $_kActivated']);
    });

    testWidgets('🔴 접수증을 기다리는 동안 화면을 떠나도 오류 0', (WidgetTester t) async {
      for (final bool fail in <bool>[false, true]) {
        final Completer<CommandReceipt> done = Completer<CommandReceipt>();
        final (_Repo repo, _) = await _pump(
          t,
          _LaterActivate(<Future<CommandReceipt>>[done.future]),
        );
        await _show(t, repo, off);
        await _tapActivate(t);
        await t.pumpWidget(const SizedBox.shrink());
        fail
            ? done.completeError(StateError('제출 실패'))
            : done.complete(_activatedReceipt);
        await t.pump();
        await t.pump();
        expect(t.takeException(), isNull, reason: 'fail=$fail');
        expect(find.byType(KillSwitchScreen), findsNothing);
      }
    });
  });
}
