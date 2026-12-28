// M5-9 규칙 변경 게이트(설계 13 §8 R188) — 읽기 모델 = 계약 픽스처(`m5/rule_change_gate_*`).
//
// 🔴 화면은 받은 글자 · 차례 그대로 · 요청 = 후보 id 그대로 + 사람 글 원문 · 승인 = `approveLabel` 행만 · 취소 = 행의 `cancel`
//    그대로(🆕 R459 · 미결 645 — 같은 카드 안에서 한 번 확인한 뒤) · 잠김 · 쓰기 주입 null = 동작 0 · 결과 = 엔진 글자 ·
//    제출 실패 = 정적 문장 · 확인 대화 0.
// 🔴 성공하면 행이 목록에서 빠진다(요청 = 후보 · 승인 · 취소 = 큐 행) → 시험 대역도 성공 뒤 행을 뺀다 · 결과 문장은 머리 아래에
//    남는다(설계 13 §8 R283 · 미결 251).
// 🔴 후보가 빠지면(잠김 아님) 요청 폼은 닫히고 다음에 열면 빈 칸이다 — 다시 선 후보 · 다른 후보에 옛 저널 글을 물려주지 않는다
//    (설계 13 §8 R303 · 미결 265 ⓓ).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

RuleChangeGateVm _vm(String name) => RuleChangeGateVm.fromJson(
  ((jsonDecode(
                File(
                  '../domain_contracts/fixtures/m5/rule_change_gate_$name.json',
                ).readAsStringSync(),
              ) as Map<String, dynamic>)['rows']
              as List<dynamic>)
          .first
      as Map<String, dynamic>,
);

class _Repo implements RuleChangeGateRepository {
  final StreamController<RuleChangeGateVm> c =
      StreamController<RuleChangeGateVm>();

  @override
  Stream<RuleChangeGateVm> watchGate() => c.stream;

  void close() => unawaited(c.close());
}

SafetyActionResult _result(SafetyActionId id, String? code) =>
    SafetyActionResult(
      actionRunId: 'run-1',
      id: id,
      level: code == null ? UiLevel.ok : UiLevel.blocked,
      headline: '엔진 결과 ${id.wire}',
      reasonCode: code,
      retryable: false,
    );

class _Actions extends UnimplementedSafetyActions {
  _Actions({this.fail = false});

  final bool fail;
  final List<RuleChangeRequestSubmission> requests =
      <RuleChangeRequestSubmission>[];
  final List<RuleChangeApprovalSubmission> approvals =
      <RuleChangeApprovalSubmission>[];
  final List<(SafetyActionId, Map<String, String>)> runs =
      <(SafetyActionId, Map<String, String>)>[];

  @override
  Future<SafetyActionResult> runRuleChangeRequest(
    RuleChangeRequestSubmission submission,
  ) async {
    requests.add(submission);
    if (fail) throw StateError('제출 실패');
    return _result(SafetyActionId.ruleChangeRequest, 'TRUSTED_TIME_UNKNOWN');
  }

  @override
  Future<SafetyActionResult> runRuleChangeApproval(
    RuleChangeApprovalSubmission submission,
  ) async {
    approvals.add(submission);
    return _result(SafetyActionId.ruleChangeApprove, null);
  }

  @override
  Future<SafetyActionResult> run(
    SafetyActionId id, {
    Map<String, String> args = const <String, String>{},
  }) async {
    runs.add((id, args));
    return _result(id, null);
  }
}

Future<_Repo> _pump(WidgetTester t, {SafetyActions? actions}) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final _Repo repo = _Repo();
  addTearDown(repo.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        safetyRuleChangeGateRepositoryProvider.overrideWithValue(repo),
        safetyActionsProvider.overrideWithValue(actions),
      ],
      child: const MaterialApp(home: Scaffold(body: RuleChangeGateScreen())),
    ),
  );
  return repo;
}

Future<void> _show(WidgetTester t, _Repo repo, RuleChangeGateVm vm) async {
  repo.c.add(vm);
  await t.pump();
  await t.pump();
}

List<String> _cards(WidgetTester t) => <String>[
  for (final Element e in find.byType(Card).evaluate())
    (e.widget.key! as ValueKey<String>).value,
];

/// 세 동작이 모두 받아들여진다(결과 글자 = 동작 id) — 시험이 엔진처럼 성공 뒤 행이 빠진 목록을 다음에 낸다.
class _Accepts extends UnimplementedSafetyActions {
  @override
  Future<SafetyActionResult> runRuleChangeRequest(
    RuleChangeRequestSubmission submission,
  ) async => _result(SafetyActionId.ruleChangeRequest, null);

  @override
  Future<SafetyActionResult> runRuleChangeApproval(
    RuleChangeApprovalSubmission submission,
  ) async => _result(SafetyActionId.ruleChangeApprove, null);

  @override
  Future<SafetyActionResult> run(
    SafetyActionId id, {
    Map<String, String> args = const <String, String>{},
  }) async => _result(id, null);
}

/// 요청 · 취소의 결과를 시험이 차례로 낸다(목록이 결과보다 먼저 오는 쪽).
class _Later extends UnimplementedSafetyActions {
  _Later(this._results);

  final List<Future<SafetyActionResult>> _results;

  @override
  Future<SafetyActionResult> runRuleChangeRequest(
    RuleChangeRequestSubmission submission,
  ) => _results.removeAt(0);

  @override
  Future<SafetyActionResult> run(
    SafetyActionId id, {
    Map<String, String> args = const <String, String>{},
  }) => _results.removeAt(0);
}

const String _kRequested = '엔진 결과 RULE_CHANGE_REQUEST';
const String _kApproved = '엔진 결과 RULE_CHANGE_APPROVE';
const String _kCancelled = '엔진 결과 RULE_CHANGE_CANCEL';
const String _kRejected = '$_kRequested (TRUSTED_TIME_UNKNOWN)';

/// 큐 [n]줄(요청 id `RC-0` ~ · 취소 있음).
RuleChangeGateVm _queue(int n, {String? asOf}) {
  final RuleChangeGateVm vm = _vm('cooling');
  return vm.copyWith(
    asOf: asOf == null ? vm.asOf : vm.asOf.copyWith(label: asOf),
    rows: <RuleChangeQueueRow>[
      for (int i = 0; i < n; i++) vm.rows.single.copyWith(requestId: 'RC-$i'),
    ],
  );
}

double _offset(WidgetTester t) =>
    t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

/// 작은 화면에서 그 행의 취소까지 내린다(내린 자리를 돌려준다).
Future<double> _scrollToCancel(WidgetTester t, String id) async {
  await t.scrollUntilVisible(
    find.byKey(Key('m59-cancel-$id')),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await t.ensureVisible(find.byKey(Key('m59-cancel-$id')));
  await t.pump();
  return _offset(t);
}

/// 취소 = 여는 버튼 → 확인 칸의 확정 버튼(두 번 · 미결 645).
Future<void> _cancel(WidgetTester t, String id) async {
  await t.tap(find.byKey(Key('m59-cancel-$id')));
  await t.pump();
  await t.ensureVisible(find.byKey(Key('m59-cancel-confirm-$id')));
  await t.pump();
  await t.tap(find.byKey(Key('m59-cancel-confirm-$id')));
  await t.pump();
  await t.pump();
}

/// 취소 확인 칸이 열린 요청 id.
List<String> _asking(List<String> ids) => <String>[
  for (final String id in ids)
    if (find.byKey(Key('m59-cancel-confirm-$id')).evaluate().isNotEmpty) id,
];

Future<void> _openRequest(WidgetTester t, String candidateId) async {
  await t.ensureVisible(find.byKey(Key('m59-req-open-$candidateId')));
  await t.pump();
  await t.tap(find.byKey(Key('m59-req-open-$candidateId')));
  await t.pump();
}

Future<void> _submitRequest(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const Key('m59-req-submit')));
  await t.pump();
  await t.tap(find.byKey(const Key('m59-req-submit')));
  await t.pump();
  await t.pump();
}

/// 요청 폼 다섯 칸(화면 차례).
const List<String> _kDraft = <String>[
  'm59-reason',
  'm59-rollback',
  'm59-rationale',
  'm59-expected',
  'm59-rule',
];

/// 빈 다섯 칸.
const List<String> _blank = <String>['', '', '', '', ''];

/// [_write] 가 적는 다섯 글.
List<String> _filled(String tag) => <String>[
  for (int i = 1; i <= 5; i++) '$tag $i',
];

/// 열린 요청 폼 다섯 칸에 «[tag] 1» ~ «[tag] 5» 를 적는다.
Future<void> _write(WidgetTester t, String tag) async {
  for (int i = 0; i < _kDraft.length; i++) {
    await t.enterText(find.byKey(Key(_kDraft[i])), _filled(tag)[i]);
  }
  await t.pump();
}

/// 열린 요청 폼 다섯 칸의 글.
List<String> _written(WidgetTester t) => <String>[
  for (final String k in _kDraft)
    t.widget<TextField>(find.byKey(Key(k))).controller!.text,
];

/// 요청 폼이 열려 있나.
bool _formOpen() =>
    find.byKey(const Key('m59-req-submit')).evaluate().isNotEmpty;

/// 엔진이 잠근 목록(후보 0 · 큐 행의 승인 · 취소 0 — 행 글자는 그대로).
RuleChangeGateVm _locked(RuleChangeGateVm vm) => vm.copyWith(
  lockedLabel: '잠김',
  candidates: const <RuleChangeCandidateRow>[],
  rows: <RuleChangeQueueRow>[
    for (final RuleChangeQueueRow r in vm.rows)
      r.copyWith(approveLabel: null, cancel: null),
  ],
);

/// 이 id 들의 후보(큐 0).
RuleChangeGateVm _candidates(List<String> ids) {
  final RuleChangeGateVm vm = _vm('first_candidate');
  return vm.copyWith(
    candidates: <RuleChangeCandidateRow>[
      for (final String id in ids)
        vm.candidates.single.copyWith(candidateId: id),
    ],
  );
}

/// 이 글자가 그 열쇠 카드 안에 있나.
Finder _in(String card, String text) =>
    find.descendant(of: find.byKey(Key(card)), matching: find.text(text));

/// 결과 줄 = 한 줄 · 머리 바로 아래([below] 위).
void _expectUnderHead(WidgetTester t, String text, Finder below) {
  expect(find.text(text), findsOneWidget);
  final double y = t.getTopLeft(find.text(text)).dy;
  expect(
    y,
    greaterThanOrEqualTo(
      t.getBottomLeft(find.byKey(const Key('m59-headline'))).dy,
    ),
  );
  expect(y, lessThan(t.getTopLeft(below).dy));
}

void main() {
  for (final String f in <String>[
    'first_candidate',
    'cooling',
    'approvable',
    'empty',
    'locked',
  ]) {
    testWidgets('$f — 글자 · 차례 · 버튼 = VM 그대로', (WidgetTester t) async {
      final _Repo repo = await _pump(t, actions: _Actions());
      final RuleChangeGateVm vm = _vm(f);
      await _show(t, repo, vm);
      expect(find.text(vm.headline), findsOneWidget);
      expect(find.text(vm.asOf.label), findsOneWidget);
      for (final (String? s, String k) in <(String?, String)>[
        (vm.windowText, 'm59-window'),
        (vm.lockedLabel, 'm59-locked'),
        (vm.emptyLabel, 'm59-empty'),
      ]) {
        expect(find.byKey(Key(k)), s == null ? findsNothing : findsOneWidget);
      }
      expect(_cards(t), <String>[
        for (final RuleChangeCandidateRow c in vm.candidates)
          'm59-cand-${c.candidateId}',
        for (final RuleChangeQueueRow r in vm.rows) 'm59-row-${r.requestId}',
      ]);
      final bool act = vm.lockedLabel == null;
      for (final RuleChangeCandidateRow c in vm.candidates) {
        final Finder card = find.byKey(Key('m59-cand-${c.candidateId}'));
        expect(
          find.descendant(of: card, matching: find.text(c.label)),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('m59-req-open-${c.candidateId}')),
          act ? findsOneWidget : findsNothing,
        );
      }
      for (final RuleChangeQueueRow r in vm.rows) {
        final Finder card = find.byKey(Key('m59-row-${r.requestId}'));
        for (final String s in <String>[
          r.stateLabel,
          r.requestedText,
          r.coolingText,
        ]) {
          expect(
            find.descendant(of: card, matching: find.text(s)),
            findsOneWidget,
            reason: s,
          );
        }
        expect(
          find.byKey(Key('m59-approve-open-${r.requestId}')),
          act && r.approveLabel != null ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(Key('m59-cancel-${r.requestId}')),
          act && r.cancel != null ? findsOneWidget : findsNothing,
        );
      }
      expect(find.byType(Dialog), findsNothing);
    });
  }

  testWidgets('🔴 요청 — 후보 id 그대로 + 사람 글 원문 5칸 · 결과 = 엔진 글자(신뢰 시각 모름 원문)', (
    WidgetTester t,
  ) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm vm = _vm('first_candidate');
    await _show(t, repo, vm);
    final String id = vm.candidates.single.candidateId;
    expect(find.byKey(const Key('m59-reason')), findsNothing);
    await t.tap(find.byKey(Key('m59-req-open-$id')));
    await t.pump();
    for (final (String k, String v) in <(String, String)>[
      ('m59-reason', ' 첫 승인 '),
      ('m59-rollback', '이전 설정'),
      ('m59-rationale', '근거'),
      ('m59-expected', '기대'),
      ('m59-rule', '03 §6-4'),
    ]) {
      await t.enterText(find.byKey(Key(k)), v);
    }
    await t.tap(find.byKey(const Key('m59-req-submit')));
    await t.pump();
    await t.pump();
    expect(actions.requests, <RuleChangeRequestSubmission>[
      RuleChangeRequestSubmission(
        candidateId: id,
        reason: ' 첫 승인 ',
        rollbackMethod: '이전 설정',
        rationaleBefore: '근거',
        expectedOutcome: '기대',
        ruleCited: '03 §6-4',
      ),
    ]);
    expect(
      find.text('엔진 결과 RULE_CHANGE_REQUEST (TRUSTED_TIME_UNKNOWN)'),
      findsOneWidget,
    );
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('🔴 승인 — approveLabel 행만 · 골든 영향 · 승인자 · 제3자 → 요청 id 그대로', (
    WidgetTester t,
  ) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm vm = _vm('approvable');
    await _show(t, repo, vm);
    final String rid = vm.rows.single.requestId;
    await t.tap(find.byKey(Key('m59-approve-open-$rid')));
    await t.pump();
    await t.tap(find.byKey(const Key('m59-golden-no')));
    await t.enterText(find.byKey(const Key('m59-approver')), '발주자');
    await t.tap(find.byKey(const Key('m59-third')));
    await t.pump();
    await t.tap(find.byKey(const Key('m59-approve-submit')));
    await t.pump();
    await t.pump();
    expect(actions.approvals, <RuleChangeApprovalSubmission>[
      RuleChangeApprovalSubmission(
        requestId: rid,
        goldenChanged: false,
        approver: '발주자',
        thirdPartyNotified: true,
      ),
    ]);
    expect(find.text('엔진 결과 RULE_CHANGE_APPROVE'), findsOneWidget);
  });

  testWidgets('🔴 취소 — 확인 뒤 행의 cancel 그대로 한 번(run id · args) · 확인 칸은 닫힌다', (
    WidgetTester t,
  ) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm vm = _vm('cooling');
    await _show(t, repo, vm);
    final RuleChangeQueueRow r = vm.rows.single;
    await _cancel(t, r.requestId);
    expect(actions.runs, <(SafetyActionId, Map<String, String>)>[
      (r.cancel!.id, r.cancel!.args),
    ]);
    expect(find.byKey(Key('m59-result-${r.requestId}')), findsOneWidget);
    expect(_asking(<String>[r.requestId]), isEmpty);
  });

  testWidgets('🔴 취소 한 번 누름 = 아무것도 보내지 않는다 — 잃는 것(30일 처음부터)을 말하고 묻는다(미결 645)', (
    WidgetTester t,
  ) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm vm = _vm('cooling');
    await _show(t, repo, vm);
    final String id = vm.rows.single.requestId;
    final Finder warn = find.byKey(Key('m59-cancel-warn-$id'));
    expect(warn, findsNothing);
    await t.tap(find.byKey(Key('m59-cancel-$id')));
    await t.pump();
    await t.pump();
    expect(actions.runs, isEmpty);
    expect(t.widget<Text>(warn).data, contains('30일을 처음부터'));
    // 기본 쪽 = «그대로 두기»(채운 버튼) · 확정 = 글자 버튼.
    expect(
      t.widget(find.byKey(Key('m59-cancel-keep-$id'))),
      isA<FilledButton>(),
    );
    expect(
      t.widget(find.byKey(Key('m59-cancel-confirm-$id'))),
      isA<TextButton>(),
    );
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('🔴 «그대로 두기» = 보내지 않고 닫는다 · 요청 행은 그대로', (WidgetTester t) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm vm = _vm('cooling');
    await _show(t, repo, vm);
    final String id = vm.rows.single.requestId;
    await t.tap(find.byKey(Key('m59-cancel-$id')));
    await t.pump();
    await t.tap(find.byKey(Key('m59-cancel-keep-$id')));
    await t.pump();
    await t.pump();
    expect(actions.runs, isEmpty);
    expect(_asking(<String>[id]), isEmpty);
    expect(_cards(t), <String>['m59-row-$id']);
    expect(find.byKey(Key('m59-result-$id')), findsNothing);
  });

  testWidgets('🔴 취소 확인 칸과 승인 폼은 함께 열리지 않는다 · 확인 칸은 한 행에만', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Actions());
    final RuleChangeGateVm vm = _vm('approvable');
    await _show(t, repo, vm);
    final String id = vm.rows.single.requestId;
    final Finder form = find.byKey(const Key('m59-approve-submit'));
    await t.tap(find.byKey(Key('m59-approve-open-$id')));
    await t.pump();
    expect(form, findsOneWidget);
    await t.tap(find.byKey(Key('m59-cancel-$id')));
    await t.pump();
    expect(form, findsNothing);
    expect(_asking(<String>[id]), <String>[id]);
    await t.tap(find.byKey(Key('m59-approve-open-$id')));
    await t.pump();
    expect(form, findsOneWidget);
    expect(_asking(<String>[id]), isEmpty);

    const List<String> ids = <String>['RC-0', 'RC-1'];
    await _show(t, repo, _queue(2));
    for (final String one in ids) {
      await t.tap(find.byKey(Key('m59-cancel-$one')));
      await t.pump();
      expect(_asking(ids), <String>[one]);
    }
  });

  testWidgets('제출 자체 실패 = 정적 문장(접수증 아님)', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Actions(fail: true));
    final RuleChangeGateVm vm = _vm('first_candidate');
    await _show(t, repo, vm);
    final String id = vm.candidates.single.candidateId;
    await t.tap(find.byKey(Key('m59-req-open-$id')));
    await t.pump();
    await t.tap(find.byKey(const Key('m59-req-submit')));
    await t.pump();
    await t.pump();
    expect(find.byKey(Key('m59-result-failed-$id')), findsOneWidget);
    expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
  });

  testWidgets('🔴 요청이 서면 후보가 빠진다 — 결과 문장은 머리 아래 한 줄로 남는다(새 행 id ≠ 후보 id)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    final String rid = cooling.rows.single.requestId;
    expect(rid, isNot(id));
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    expect(_in('m59-cand-$id', _kRequested), findsOneWidget);
    await _show(t, repo, cooling);
    expect(_cards(t), <String>['m59-row-$rid']);
    expect(_in('m59-row-$rid', _kRequested), findsNothing);
    _expectUnderHead(t, _kRequested, find.byKey(const Key('m59-window')));
  });

  testWidgets('🔴 승인하면 행이 빠진다 — 결과 문장은 머리 아래 한 줄로 남는다', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm vm = _vm('approvable');
    final String rid = vm.rows.single.requestId;
    await _show(t, repo, vm);
    await t.tap(find.byKey(Key('m59-approve-open-$rid')));
    await t.pump();
    await t.tap(find.byKey(const Key('m59-approve-submit')));
    await t.pump();
    await t.pump();
    expect(_in('m59-row-$rid', _kApproved), findsOneWidget);
    await _show(t, repo, _vm('empty'));
    expect(_cards(t), isEmpty);
    _expectUnderHead(t, _kApproved, find.byKey(const Key('m59-empty')));
  });

  testWidgets('🔴 거두면 행이 빠진다 — 결과 문장은 머리 아래 한 줄로 남는다', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm vm = _vm('cooling');
    final RuleChangeGateVm first = _vm('first_candidate');
    final String rid = vm.rows.single.requestId;
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, vm);
    await _cancel(t, rid);
    expect(_in('m59-row-$rid', _kCancelled), findsOneWidget);
    await _show(t, repo, first);
    expect(_cards(t), <String>['m59-cand-$id']);
    expect(_in('m59-cand-$id', _kCancelled), findsNothing);
    _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-window')));
  });

  testWidgets('🔴 행이 남으면 결과 문장 = 그 행 안에 한 줄(머리 아래에 겹쳐 그리지 않는다)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Actions());
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    await _show(
      t,
      repo,
      first.copyWith(asOf: first.asOf.copyWith(label: '기준 2')),
    );
    expect(find.text(_kRejected), findsOneWidget);
    expect(_in('m59-cand-$id', _kRejected), findsOneWidget);
    // 큐 행도 같다(다른 행이 빠져도 이 행이 남으면 행 안).
    await _show(t, repo, _queue(3));
    await _cancel(t, 'RC-0');
    await _show(t, repo, _queue(2));
    expect(find.text(_kCancelled), findsOneWidget);
    expect(_in('m59-row-RC-0', _kCancelled), findsOneWidget);
  });

  testWidgets('🔴 요청 → 거두기: 같은 후보 id 로 후보가 다시 서도 옛 «요청» 결과는 되살아나지 않는다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    final String rid = cooling.rows.single.requestId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    await _show(t, repo, cooling);
    await _cancel(t, rid);
    expect(find.text(_kRequested), findsNothing);
    expect(_in('m59-row-$rid', _kCancelled), findsOneWidget);
    await _show(t, repo, first);
    expect(_cards(t), <String>['m59-cand-$id']);
    expect(find.text(_kRequested), findsNothing);
    _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-window')));
  });

  testWidgets(
    '🔴 요청 → 이 화면의 제출 없이(위에 겹친 같은 화면에서 거둠) 후보가 다시 서도 옛 «요청» 결과는 되살아나지 않는다',
    (WidgetTester t) async {
      final _Repo repo = await _pump(t, actions: _Accepts());
      final RuleChangeGateVm first = _vm('first_candidate');
      final String id = first.candidates.single.candidateId;
      await _show(t, repo, first);
      await _openRequest(t, id);
      await _submitRequest(t);
      await _show(t, repo, _vm('cooling'));
      _expectUnderHead(t, _kRequested, find.byKey(const Key('m59-window')));
      await _show(t, repo, first);
      expect(_cards(t), <String>['m59-cand-$id']);
      expect(find.text(_kRequested), findsNothing);
    },
  );

  testWidgets('🔴 같은 화면을 두 번 쌓아 위에서 거두고 돌아와도 아래 화면에 옛 «요청» 결과가 되살아나지 않는다', (
    WidgetTester t,
  ) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final _Repo repo = _Repo();
    addTearDown(repo.close);
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    Widget page() => const Scaffold(body: RuleChangeGateScreen());
    await t.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          safetyRuleChangeGateRepositoryProvider.overrideWithValue(repo),
          safetyActionsProvider.overrideWithValue(_Accepts()),
        ],
        child: MaterialApp(navigatorKey: nav, home: page()),
      ),
    );
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    final String rid = cooling.rows.single.requestId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    await _show(t, repo, cooling);
    _expectUnderHead(t, _kRequested, find.byKey(const Key('m59-window')));
    unawaited(
      nav.currentState!.push<void>(
        MaterialPageRoute<void>(builder: (BuildContext _) => page()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text(_kRequested), findsNothing);
    await _cancel(t, rid);
    await _show(t, repo, first);
    _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-window')));
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(_cards(t), <String>['m59-cand-$id']);
    expect(find.text(_kRequested), findsNothing);
    expect(find.text(_kCancelled), findsNothing);
  });

  testWidgets('🔴 거부 뒤 빠졌다가(설정이 바뀌었다 돌아옴) 다시 선 후보에 옛 거부 문장을 물려주지 않는다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Actions());
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    expect(_in('m59-cand-$id', _kRejected), findsOneWidget);
    await _show(t, repo, _vm('empty'));
    _expectUnderHead(t, _kRejected, find.byKey(const Key('m59-empty')));
    await _show(t, repo, first);
    expect(find.text(_kRejected), findsNothing);
  });

  testWidgets('🔴 제출 자체 실패의 정적 문장도 다시 선 후보에 물려주지 않는다', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Actions(fail: true));
    final RuleChangeGateVm first = _vm('first_candidate');
    await _show(t, repo, first);
    await _openRequest(t, first.candidates.single.candidateId);
    await _submitRequest(t);
    expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
    await _show(t, repo, _vm('empty'));
    await _show(t, repo, first);
    expect(find.text(SafetyLabels.submitNotAccepted), findsNothing);
  });

  testWidgets('🔴 큐 행도 같다 — 거둔 행과 같은 id 가 다시 서면 옛 «거두기» 결과 0', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _queue(2));
    await _cancel(t, 'RC-1');
    await _show(t, repo, _queue(1));
    _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-row-RC-0')));
    await _show(t, repo, _queue(2));
    expect(_cards(t), <String>['m59-row-RC-0', 'm59-row-RC-1']);
    expect(find.text(_kCancelled), findsNothing);
  });

  testWidgets('🔴 여러 자리가 한꺼번에 다시 서면 그 열쇠 모두의 옛 결과를 걷는다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _queue(3));
    for (final String id in <String>['RC-0', 'RC-1', 'RC-2']) {
      await _cancel(t, id);
    }
    expect(find.text(_kCancelled), findsNWidgets(3));
    await _show(t, repo, _queue(0));
    _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-window')));
    await _show(t, repo, _queue(3));
    expect(find.text(_kCancelled), findsNothing);
  });

  testWidgets('🔴 다시 선 뒤 또 빠져도(다른 화면의 요청) 걷은 결과가 머리 아래에 서지 않고 보던 자리도 옮기지 않는다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    t.view.physicalSize = const Size(400, 500);
    await _show(t, repo, _queue(8));
    await _scrollToCancel(t, 'RC-7');
    await _cancel(t, 'RC-7');
    await _show(t, repo, _queue(7));
    await t.pump();
    expect(_offset(t), 0);
    expect(find.text(_kCancelled).hitTestable(), findsOneWidget);
    await _show(t, repo, _queue(8));
    await t.drag(find.byKey(const Key('m59-root')), const Offset(0, -300));
    await t.pump();
    final double at = _offset(t);
    expect(at, greaterThan(0));
    await _show(t, repo, _queue(7));
    await t.pump();
    expect(_offset(t), at);
    expect(find.text(_kCancelled, skipOffstage: false), findsNothing);
  });

  testWidgets('🔴 다른 자리가 새로 서도 남은 행의 결과 줄은 그대로다(걷는 것 = 다시 선 그 열쇠뿐)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _queue(2));
    await _cancel(t, 'RC-0');
    await _cancel(t, 'RC-1');
    await _show(t, repo, _queue(3));
    expect(_in('m59-row-RC-0', _kCancelled), findsOneWidget);
    expect(_in('m59-row-RC-1', _kCancelled), findsOneWidget);
  });

  testWidgets('🔴 빠진 건의 결과 줄(머리 아래)은 다른 행이 새로 서도 남는다', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    await _show(t, repo, first);
    await _openRequest(t, first.candidates.single.candidateId);
    await _submitRequest(t);
    await _show(t, repo, _queue(0));
    _expectUnderHead(t, _kRequested, find.byKey(const Key('m59-window')));
    await _show(t, repo, _queue(1));
    _expectUnderHead(t, _kRequested, find.byKey(const Key('m59-window')));
  });

  testWidgets(
    '🔴 내는 중에 자리가 다시 서도 이번 결과는 사라지지 않는다(옛 거부 문장만 걷는다) — 또 빠지면 머리 아래',
    (WidgetTester t) async {
      final Completer<SafetyActionResult> second =
          Completer<SafetyActionResult>();
      final _Repo repo = await _pump(
        t,
        actions: _Later(<Future<SafetyActionResult>>[
          Future<SafetyActionResult>.value(
            _result(SafetyActionId.ruleChangeRequest, 'TRUSTED_TIME_UNKNOWN'),
          ),
          second.future,
        ]),
      );
      final RuleChangeGateVm first = _vm('first_candidate');
      final String id = first.candidates.single.candidateId;
      await _show(t, repo, first);
      await _openRequest(t, id);
      await _submitRequest(t);
      expect(_in('m59-cand-$id', _kRejected), findsOneWidget);
      await _submitRequest(t);
      await _show(t, repo, _vm('empty'));
      await _show(t, repo, first);
      expect(find.text(_kRejected), findsNothing);
      second.complete(_result(SafetyActionId.ruleChangeRequest, null));
      await t.pump();
      await t.pump();
      expect(_in('m59-cand-$id', _kRequested), findsOneWidget);
      await _show(t, repo, _vm('cooling'));
      _expectUnderHead(t, _kRequested, find.byKey(const Key('m59-window')));
    },
  );

  testWidgets(
    '🔴 요청 → (목록 전) 다른 행 거두기 → 새 행 거두기: 걷는 것 = 빠진 건 모두(마지막 하나만이 아니다)',
    (WidgetTester t) async {
      final _Repo repo = await _pump(t, actions: _Accepts());
      final RuleChangeGateVm first = _vm('first_candidate');
      final RuleChangeGateVm cooling = _vm('cooling');
      final String id = first.candidates.single.candidateId;
      final String rid = cooling.rows.single.requestId;
      await _show(t, repo, first.copyWith(rows: _queue(1).rows));
      await _openRequest(t, id);
      await _submitRequest(t);
      await _cancel(t, 'RC-0');
      await _show(t, repo, cooling);
      _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-window')));
      await _cancel(t, rid);
      await _show(t, repo, first);
      expect(_cards(t), <String>['m59-cand-$id']);
      expect(find.text(_kRequested), findsNothing);
      _expectUnderHead(t, _kCancelled, find.byKey(const Key('m59-window')));
    },
  );

  testWidgets('🔴 목록에 남은 다른 행의 결과 줄은 다음 제출에도 그대로다(걷는 것 = 빠진 건의 줄뿐)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _queue(3));
    await _cancel(t, 'RC-1');
    await _cancel(t, 'RC-2');
    expect(_in('m59-row-RC-1', _kCancelled), findsOneWidget);
    expect(_in('m59-row-RC-2', _kCancelled), findsOneWidget);
    expect(find.text(_kCancelled), findsNWidgets(2));
  });

  testWidgets('🔴 아래쪽 행이 빠지면 맨 위로 — 결과 문장이 화면에 보인다', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    t.view.physicalSize = const Size(400, 500);
    await _show(t, repo, _queue(8));
    expect(await _scrollToCancel(t, 'RC-7'), greaterThan(0));
    await _cancel(t, 'RC-7');
    await _show(t, repo, _queue(7));
    await t.pump();
    expect(find.text(_kCancelled).hitTestable(), findsOneWidget);
  });

  testWidgets('🔴 요청이 서면 폼 아래까지 내려가 있어도 맨 위로 — 결과 문장이 화면에 보인다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    t.view.physicalSize = const Size(400, 500);
    final RuleChangeGateVm first = _vm('first_candidate');
    await _show(t, repo, first);
    await _openRequest(t, first.candidates.single.candidateId);
    await _submitRequest(t);
    expect(_offset(t), greaterThan(0));
    await _show(t, repo, _queue(8));
    await t.pump();
    expect(_offset(t), 0);
    expect(find.text(_kRequested).hitTestable(), findsOneWidget);
  });

  testWidgets('🔴 목록이 결과보다 먼저 와도(원장 쓰기가 먼저 알린다) 맨 위 · 결과 문장은 머리 아래에 보인다', (
    WidgetTester t,
  ) async {
    final Completer<SafetyActionResult> done = Completer<SafetyActionResult>();
    final _Repo repo = await _pump(
      t,
      actions: _Later(<Future<SafetyActionResult>>[done.future]),
    );
    t.view.physicalSize = const Size(400, 500);
    await _show(t, repo, _queue(8));
    expect(await _scrollToCancel(t, 'RC-7'), greaterThan(0));
    await _cancel(t, 'RC-7');
    await _show(t, repo, _queue(7));
    await t.pump();
    expect(_offset(t), 0);
    expect(find.text(_kCancelled), findsNothing);
    done.complete(_result(SafetyActionId.ruleChangeCancel, null));
    await t.pump();
    await t.pump();
    expect(find.text(_kCancelled).hitTestable(), findsOneWidget);
  });

  testWidgets('🔴 거부 뒤 다시 요청 — 목록이 결과보다 먼저 와도 옛 거부 문장을 머리 아래에 그리지 않는다', (
    WidgetTester t,
  ) async {
    final Completer<SafetyActionResult> second =
        Completer<SafetyActionResult>();
    final _Repo repo = await _pump(
      t,
      actions: _Later(<Future<SafetyActionResult>>[
        Future<SafetyActionResult>.value(
          _result(SafetyActionId.ruleChangeRequest, 'TRUSTED_TIME_UNKNOWN'),
        ),
        second.future,
      ]),
    );
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    expect(_in('m59-cand-$id', _kRejected), findsOneWidget);
    await _submitRequest(t);
    await _show(t, repo, _vm('cooling'));
    expect(find.text(_kRejected), findsNothing);
    second.complete(_result(SafetyActionId.ruleChangeRequest, null));
    await t.pump();
    await t.pump();
    expect(find.text(_kRejected), findsNothing);
    expect(find.text(_kRequested), findsOneWidget);
  });

  testWidgets('🔴 제출 자체 실패인데 행이 빠졌다 = 정적 문장이 머리 아래에 남는다(지어낸 결과 0)', (
    WidgetTester t,
  ) async {
    final Completer<SafetyActionResult> done = Completer<SafetyActionResult>();
    final _Repo repo = await _pump(
      t,
      actions: _Later(<Future<SafetyActionResult>>[done.future]),
    );
    await _show(t, repo, _queue(1));
    await _cancel(t, 'RC-0');
    await _show(t, repo, _queue(0));
    done.completeError(StateError('제출 실패'));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('m59-result-failed-RC-0')), findsOneWidget);
    expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
  });

  testWidgets('🔴 맨 위로 = 빠진 순간 한 번만 — 목록이 다시 와도(1분 주기) 보던 자리를 옮기지 않는다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    t.view.physicalSize = const Size(400, 500);
    await _show(t, repo, _queue(8, asOf: '기준 1'));
    final double before = await _scrollToCancel(t, 'RC-7');
    expect(before, greaterThan(0));
    // 제출 전 · 제출했지만 행이 그대로인 목록 = 옮기지 않는다.
    await _show(t, repo, _queue(8, asOf: '기준 1-1'));
    await t.pump();
    expect(_offset(t), before);
    await _cancel(t, 'RC-7');
    final double sent = _offset(t);
    expect(sent, greaterThan(0));
    await _show(t, repo, _queue(8, asOf: '기준 1-2'));
    await t.pump();
    expect(_offset(t), sent);
    await _show(t, repo, _queue(7, asOf: '기준 2'));
    await t.pump();
    expect(_offset(t), 0);
    await t.drag(find.byKey(const Key('m59-root')), const Offset(0, -300));
    await t.pump();
    final double at = _offset(t);
    expect(at, greaterThan(0));
    await _show(t, repo, _queue(7, asOf: '기준 3'));
    await t.pump();
    expect(_offset(t), at);
  });

  testWidgets('🔴 행이 빠진 바로 그때 화면을 떠나도 오류 0(맨 위로 = 화면이 남아 있을 때만)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    t.view.physicalSize = const Size(400, 500);
    await _show(t, repo, _queue(8));
    await _scrollToCancel(t, 'RC-7');
    await _cancel(t, 'RC-7');
    repo.c.add(_queue(7));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(RuleChangeGateScreen), findsNothing);
  });

  testWidgets('🔴 요청 → 거두기: 다시 선 후보의 요청 폼은 닫혀 있고 다섯 칸이 비어 있다(옛 저널 글 0)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, cooling);
    await _cancel(t, cooling.rows.single.requestId);
    await _show(t, repo, first);
    expect(_formOpen(), isFalse);
    await _openRequest(t, id);
    expect(_written(t), _blank);
  });

  testWidgets('🔴 위에 겹친 같은 화면에서 거두고 돌아와도 아래 화면의 요청 폼은 닫힌 빈 폼이다', (
    WidgetTester t,
  ) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final _Repo repo = _Repo();
    addTearDown(repo.close);
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    Widget page() => const Scaffold(body: RuleChangeGateScreen());
    await t.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          safetyRuleChangeGateRepositoryProvider.overrideWithValue(repo),
          safetyActionsProvider.overrideWithValue(_Accepts()),
        ],
        child: MaterialApp(navigatorKey: nav, home: page()),
      ),
    );
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, cooling);
    unawaited(
      nav.currentState!.push<void>(
        MaterialPageRoute<void>(builder: (BuildContext _) => page()),
      ),
    );
    await t.pumpAndSettle();
    await _cancel(t, cooling.rows.single.requestId);
    await _show(t, repo, first);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(_formOpen(), isFalse);
    await _openRequest(t, id);
    expect(_written(t), _blank);
  });

  testWidgets('🔴 다시 선 후보를 열어 바로 확인하면 빈 글이 간다(지난 저널 근거로 새 요청이 서지 않는다)', (
    WidgetTester t,
  ) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, _vm('cooling'));
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _submitRequest(t);
    expect(
      actions.requests.last,
      RuleChangeRequestSubmission(
        candidateId: id,
        reason: '',
        rollbackMethod: '',
        rationaleBefore: '',
        expectedOutcome: '',
        ruleCited: '',
      ),
    );
  });

  testWidgets('🔴 적기만 하고 내지 않은 글도 — 빠졌다 다시 선 후보는 빈 폼(닫아 둔 폼도 같다)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    for (final bool closed in <bool>[false, true]) {
      await _show(t, repo, first);
      await _openRequest(t, id);
      await _write(t, '옛');
      if (closed) await _openRequest(t, id);
      expect(_formOpen(), !closed);
      await _show(t, repo, _vm('empty'));
      await _show(t, repo, first);
      expect(_formOpen(), isFalse, reason: 'closed=$closed');
      await _openRequest(t, id);
      expect(_written(t), _blank, reason: 'closed=$closed');
      await _openRequest(t, id);
    }
  });

  testWidgets('거부돼 남은 후보 = 목록이 다시 와도 열린 폼 · 쓰던 글 그대로(고쳐 다시 낸다)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Actions());
    final RuleChangeGateVm first = _vm('first_candidate');
    await _show(t, repo, first);
    await _openRequest(t, first.candidates.single.candidateId);
    await _write(t, '쓰던');
    await _submitRequest(t);
    expect(find.text(_kRejected), findsOneWidget);
    await _show(
      t,
      repo,
      first.copyWith(asOf: first.asOf.copyWith(label: '기준 2')),
    );
    expect(_formOpen(), isTrue);
    expect(_written(t), _filled('쓰던'));
  });

  testWidgets('같은 후보의 폼을 닫았다 다시 열면 쓰던 글 그대로', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '쓰던');
    await _openRequest(t, id);
    expect(_formOpen(), isFalse);
    await _openRequest(t, id);
    expect(_written(t), _filled('쓰던'));
  });

  testWidgets('🔴 잠겼다 풀린 것 = 같은 후보다 — 열린 폼 · 쓰던 글 그대로', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    await _show(t, repo, first);
    await _openRequest(t, first.candidates.single.candidateId);
    await _write(t, '쓰던');
    await _show(t, repo, _locked(first));
    expect(_formOpen(), isFalse);
    await _show(t, repo, first);
    expect(_formOpen(), isTrue);
    expect(_written(t), _filled('쓰던'));
  });

  testWidgets('🔴 요청이 선 채 잠겼다 풀린 뒤 거둬도 다시 선 후보는 닫힌 빈 폼', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, _locked(cooling));
    await _show(t, repo, cooling);
    await _cancel(t, cooling.rows.single.requestId);
    await _show(t, repo, first);
    expect(_formOpen(), isFalse);
    await _openRequest(t, id);
    expect(_written(t), _blank);
  });

  testWidgets('🔴 요청이 잠긴 동안 거둬진 채 풀려도 낸 글은 남지 않는다(닫힌 빈 폼)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm cooling = _vm('cooling');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, cooling);
    await _show(t, repo, _locked(cooling));
    await _show(t, repo, _locked(first));
    await _show(t, repo, first);
    expect(_formOpen(), isFalse);
    await _openRequest(t, id);
    expect(_written(t), _blank);
  });

  testWidgets('🔴 다른 후보(설정 지문이 바뀜)를 열면 빈 폼 — 앞 후보에 적은 글을 물려주지 않는다', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    await _show(t, repo, first);
    await _openRequest(t, first.candidates.single.candidateId);
    await _write(t, '옛');
    await _show(t, repo, _candidates(<String>['cand-b']));
    expect(_formOpen(), isFalse);
    await _openRequest(t, 'cand-b');
    expect(_written(t), _blank);
    // 낸 뒤 큐에 남은 채 새 후보가 서도 같다.
    await _write(t, '둘째');
    await _submitRequest(t);
    await _show(
      t,
      repo,
      _candidates(<String>['cand-c']).copyWith(rows: _queue(1).rows),
    );
    await _openRequest(t, 'cand-c');
    expect(_written(t), _blank);
  });

  testWidgets('🔴 다른 후보로 바뀌었다(설정 지문) 돌아와도 처음 후보의 폼은 닫힌 빈 폼', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _candidates(<String>['cand-a']));
    await _openRequest(t, 'cand-a');
    await _write(t, '옛');
    await _show(t, repo, _candidates(<String>['cand-b']));
    await _show(t, repo, _candidates(<String>['cand-a']));
    expect(_formOpen(), isFalse);
    await _openRequest(t, 'cand-a');
    expect(_written(t), _blank);
  });

  testWidgets('🔴 후보가 둘이면 — 열 때마다 그 후보의 글만(다른 후보의 글이 서지 않는다)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _candidates(<String>['cand-a', 'cand-b']));
    await _openRequest(t, 'cand-a');
    await _write(t, '가');
    await _openRequest(t, 'cand-b');
    expect(_written(t), _blank);
    await _write(t, '나');
    await _openRequest(t, 'cand-a');
    expect(_written(t), _blank);
  });

  testWidgets('다른 후보가 새로 서도 · 다른 후보가 빠졌다 다시 서도 쓰던 후보의 열린 폼 · 글은 그대로', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    await _show(t, repo, _candidates(<String>['cand-a']));
    await _openRequest(t, 'cand-a');
    await _write(t, '쓰던');
    for (final List<String> ids in <List<String>>[
      <String>['cand-a', 'cand-b'],
      <String>['cand-a'],
      <String>['cand-b', 'cand-a'],
    ]) {
      await _show(t, repo, _candidates(ids));
      expect(_formOpen(), isTrue, reason: '$ids');
      expect(_written(t), _filled('쓰던'), reason: '$ids');
    }
  });

  testWidgets('승인 폼을 열어 보고 돌아와도 쓰던 요청 글은 그대로(승인 폼 = 다른 칸)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm approvable = _vm('approvable');
    final String id = first.candidates.single.candidateId;
    final String rid = approvable.rows.single.requestId;
    await _show(t, repo, first.copyWith(rows: approvable.rows));
    await _openRequest(t, id);
    await _write(t, '쓰던');
    await t.ensureVisible(find.byKey(Key('m59-approve-open-$rid')));
    await t.tap(find.byKey(Key('m59-approve-open-$rid')));
    await t.pump();
    expect(_formOpen(), isFalse);
    expect(find.byKey(const Key('m59-approve-submit')), findsOneWidget);
    await _openRequest(t, id);
    expect(_written(t), _filled('쓰던'));
  });

  testWidgets('🔴 승인 폼이 열려 있을 때 후보가 다시 서면 요청 칸만 비운다(열린 승인 폼 · 고름은 그대로)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Accepts());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm approvable = _vm('approvable');
    final String id = first.candidates.single.candidateId;
    final String rid = approvable.rows.single.requestId;
    final RuleChangeGateVm both = first.copyWith(rows: approvable.rows);
    await _show(t, repo, both);
    await _openRequest(t, id);
    await _write(t, '옛');
    await t.ensureVisible(find.byKey(Key('m59-approve-open-$rid')));
    await t.tap(find.byKey(Key('m59-approve-open-$rid')));
    await t.pump();
    await t.tap(find.byKey(const Key('m59-golden-no')));
    await t.enterText(find.byKey(const Key('m59-approver')), '발주자');
    await t.tap(find.byKey(const Key('m59-third')));
    await t.pump();
    await _show(t, repo, approvable);
    await _show(t, repo, both);
    expect(find.byKey(const Key('m59-approve-submit')), findsOneWidget);
    expect(find.text('발주자'), findsOneWidget);
    expect(
      t.widget<ChoiceChip>(find.byKey(const Key('m59-golden-no'))).selected,
      isTrue,
    );
    expect(
      t.widget<CheckboxListTile>(find.byKey(const Key('m59-third'))).value,
      isTrue,
    );
    await _openRequest(t, id);
    expect(_written(t), _blank);
    // 요청 폼을 빈 칸으로 열어도 승인 폼의 승인자는 그대로다.
    await t.tap(find.byKey(Key('m59-approve-open-$rid')));
    await t.pump();
    expect(find.text('발주자'), findsOneWidget);
  });

  testWidgets('🔴 내는 중에 후보가 다시 서도 낸 글은 그대로 갔고 · 폼은 닫힌 빈 폼 · 이번 결과는 남는다', (
    WidgetTester t,
  ) async {
    final Completer<SafetyActionResult> done = Completer<SafetyActionResult>();
    final _Repo repo = await _pump(
      t,
      actions: _Later(<Future<SafetyActionResult>>[done.future]),
    );
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, _vm('empty'));
    await _show(t, repo, first);
    expect(_formOpen(), isFalse);
    done.complete(
      _result(SafetyActionId.ruleChangeRequest, 'RULE_CHANGE_BASE_STALE'),
    );
    await t.pump();
    await t.pump();
    expect(
      _in('m59-cand-$id', '$_kRequested (RULE_CHANGE_BASE_STALE)'),
      findsOneWidget,
    );
    await _openRequest(t, id);
    expect(_written(t), _blank);
  });

  testWidgets('🔴 목록이 결과보다 먼저 와도 낸 글은 다시 선 후보에 되살아나지 않는다(닫힌 빈 폼)', (
    WidgetTester t,
  ) async {
    final Completer<SafetyActionResult> done = Completer<SafetyActionResult>();
    final _Repo repo = await _pump(
      t,
      actions: _Later(<Future<SafetyActionResult>>[done.future]),
    );
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _submitRequest(t);
    await _show(t, repo, _vm('cooling'));
    done.complete(_result(SafetyActionId.ruleChangeRequest, null));
    await t.pump();
    await t.pump();
    expect(find.text(_kRequested), findsOneWidget);
    await _show(t, repo, first);
    expect(_formOpen(), isFalse);
    await _openRequest(t, id);
    expect(_written(t), _blank);
  });

  testWidgets('🔴 다시 선 뒤 새로 적은 글은 그대로 간다(비우기는 빠졌을 때뿐)', (WidgetTester t) async {
    final _Actions actions = _Actions();
    final _Repo repo = await _pump(t, actions: actions);
    final RuleChangeGateVm first = _vm('first_candidate');
    final String id = first.candidates.single.candidateId;
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '옛');
    await _show(t, repo, _vm('empty'));
    await _show(t, repo, first);
    await _openRequest(t, id);
    await _write(t, '새');
    await _show(
      t,
      repo,
      first.copyWith(asOf: first.asOf.copyWith(label: '기준 2')),
    );
    expect(_written(t), _filled('새'));
    await _submitRequest(t);
    expect(actions.requests.single.reason, '새 1');
    expect(actions.requests.single.ruleCited, '새 5');
  });

  testWidgets('🔴 쓰기 주입 null(뷰어) = 요청 · 승인 · 취소 버튼 0', (WidgetTester t) async {
    final _Repo repo = await _pump(t);
    await _show(t, repo, _vm('first_candidate'));
    expect(find.byType(FilledButton), findsNothing);
    await _show(t, repo, _vm('approvable'));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('🔴 잠김 = 동작이 실려 와도 화면은 동작 0(엔진이 비우는 것에 더한 이중 방어)', (
    WidgetTester t,
  ) async {
    final _Repo repo = await _pump(t, actions: _Actions());
    final RuleChangeGateVm first = _vm('first_candidate');
    final RuleChangeGateVm approvable = _vm('approvable');
    await _show(
      t,
      repo,
      first.copyWith(lockedLabel: '잠김', rows: approvable.rows),
    );
    expect(find.byKey(const Key('m59-locked')), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('읽기 실패 = 실패 문장 · 읽는 중 = 진행 표시', (WidgetTester t) async {
    final _Repo repo = await _pump(t, actions: _Actions());
    expect(find.byKey(const Key('m59-loading')), findsOneWidget);
    repo.c.addError(StateError('읽기 실패'));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('m59-read-failed')), findsOneWidget);
  });
}
