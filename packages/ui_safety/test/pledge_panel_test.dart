// M5-8 서약 칸(설계 13 §8 R157) — 읽기 모델 · 결과 = 계약 픽스처(`m5/pledge_*` · `m5/safety_action_results`)의 행.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

List<Map<String, dynamic>> _rows(String name) {
  final Map<String, dynamic> j = jsonDecode(
    File('../domain_contracts/fixtures/m5/$name').readAsStringSync(),
  ) as Map<String, dynamic>;
  return <Map<String, dynamic>>[
    for (final Object? r in j['rows'] as List<Object?>)
      r! as Map<String, dynamic>,
  ];
}

PledgeVm _vm(String name) => PledgeVm.fromJson(_rows(name).single);

SafetyActionResult _result(SafetyActionId id, String? code) =>
    _rows('safety_action_results.json')
        .map(SafetyActionResult.fromJson)
        .firstWhere(
          (SafetyActionResult r) => r.id == id && r.reasonCode == code,
        );

class _Repo implements PledgeRepository {
  final StreamController<PledgeVm> c = StreamController<PledgeVm>();

  @override
  Stream<PledgeVm> watchPledge() => c.stream;

  Future<void> close() => c.close();
}

class _Actions extends UnimplementedSafetyActions {
  _Actions(this.reply);

  final Future<SafetyActionResult> Function() reply;
  final List<PledgeSubmission> sent = <PledgeSubmission>[];

  @override
  Future<SafetyActionResult> runPledge(PledgeSubmission submission) {
    sent.add(submission);
    return reply();
  }
}

/// 저장 결과를 시험이 차례로 낸다(읽기 모델이 결과보다 먼저 오는 쪽).
class _Later extends UnimplementedSafetyActions {
  _Later(this._results);

  final List<Future<SafetyActionResult>> _results;

  @override
  Future<SafetyActionResult> runPledge(PledgeSubmission submission) =>
      _results.removeAt(0);
}

Future<_Repo> _pump(WidgetTester tester, SafetyActions? actions) async {
  final _Repo repo = _Repo();
  addTearDown(repo.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        safetyPledgeRepositoryProvider.overrideWithValue(repo),
        safetyActionsProvider.overrideWithValue(actions),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PledgePanel())),
      ),
    ),
  );
  return repo;
}

Future<void> _emit(WidgetTester tester, _Repo repo, PledgeVm vm) async {
  repo.c.add(vm);
  await tester.pump();
  await tester.pump();
}

TextField _field(WidgetTester tester, int i) =>
    tester.widget<TextField>(find.byKey(ValueKey<String>('m5-8-input-$i')));

FilledButton _save(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('m5-8-save')));

void main() {
  testWidgets('🔴 읽는 중 = 진행 막대 · 읽기 실패 = 정적 글자(빈 서약과 다르다)', (
    WidgetTester tester,
  ) async {
    final _Repo repo = await _pump(
      tester,
      _Actions(() async => throw StateError('x')),
    );
    expect(find.byKey(const Key('m5-8-loading')), findsOneWidget);
    repo.c.addError(StateError('읽기 실패'));
    await tester.pump();
    await tester.pump();
    expect(find.text(SafetyLabels.pledgeReadFailed), findsOneWidget);
    expect(find.byKey(const Key('m5-8-form')), findsNothing);
  });

  testWidgets('🔴 첫 판 없음 = 빈 세 칸(예시 · 힌트 · 프리필 0) · 정적 칸 이름 · 저장 버튼', (
    WidgetTester tester,
  ) async {
    final _Repo repo = await _pump(
      tester,
      _Actions(() async => throw StateError('x')),
    );
    await _emit(tester, repo, _vm('pledge_not_written.json'));
    for (int i = 0; i < 3; i++) {
      final TextField f = _field(tester, i);
      expect(f.controller!.text, '', reason: '$i');
      expect(f.decoration!.hintText, isNull, reason: '$i');
      expect(f.enabled, isTrue);
    }
    expect(find.text(SafetyLabels.pledgeSentence1), findsOneWidget);
    expect(find.text(SafetyLabels.pledgeSentence2), findsOneWidget);
    expect(find.text(SafetyLabels.pledgeSentence3), findsOneWidget);
    expect(_save(tester).onPressed, isNotNull);
    expect(find.byKey(const Key('m5-8-written')), findsNothing);
  });

  testWidgets(
    '🔴 저장 = 첫 판 동작 · 친 원문 그대로 · 저널 id 없음 · 결과 = 엔진 글자 · 저장되면 세 줄로 바뀐다',
    (WidgetTester tester) async {
      final SafetyActionResult ok = _result(SafetyActionId.pledgeWrite, null);
      final _Actions actions = _Actions(() async => ok);
      final _Repo repo = await _pump(tester, actions);
      await _emit(tester, repo, _vm('pledge_not_written.json'));
      await tester.enterText(
        find.byKey(const ValueKey<String>('m5-8-input-0')),
        ' 하나 ',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('m5-8-input-1')),
        '둘',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('m5-8-input-2')),
        '셋',
      );
      await tester.tap(find.byKey(const Key('m5-8-save')));
      await tester.pump();
      await tester.pump();
      expect(actions.sent, hasLength(1));
      expect(
        actions.sent.single,
        const PledgeSubmission(
          id: SafetyActionId.pledgeWrite,
          sentences: <String>[' 하나 ', '둘', '셋'],
        ),
      );
      expect(find.text(ok.headline), findsOneWidget);
      final PledgeVm written = _vm('pledge_written.json');
      await _emit(tester, repo, written);
      expect(find.byKey(const Key('m5-8-form')), findsNothing);
      for (final (int i, String s) in written.lines.indexed) {
        expect(
          tester
              .widget<Text>(find.byKey(ValueKey<String>('m5-8-line-$i')))
              .data,
          s,
        );
      }
    },
  );

  testWidgets('🔴 화면 검증 0 — 빈칸도 그대로 낸다 · 거부 = 엔진 글자 · 다시 낼 수 있다', (
    WidgetTester tester,
  ) async {
    final SafetyActionResult no = _result(
      SafetyActionId.pledgeWrite,
      PledgeResultCodes.sentencesMissing,
    );
    final _Actions actions = _Actions(() async => no);
    final _Repo repo = await _pump(tester, actions);
    await _emit(tester, repo, _vm('pledge_not_written.json'));
    await tester.tap(find.byKey(const Key('m5-8-save')));
    await tester.pump();
    await tester.pump();
    expect(actions.sent.single.sentences, <String>['', '', '']);
    expect(actions.sent.single.decisionId, isNull);
    expect(
      tester.widget<Text>(find.byKey(const Key('m5-8-result'))).data,
      no.headline,
    );
    expect(_field(tester, 0).enabled, isTrue);
    expect(_save(tester).onPressed, isNotNull);
  });

  testWidgets('🔴 저장 중 = 칸 · 버튼 잠금 · 제출 자체 실패 = 정적 글자 · 다시 가능', (
    WidgetTester tester,
  ) async {
    final Completer<SafetyActionResult> wait = Completer<SafetyActionResult>();
    final _Repo repo = await _pump(tester, _Actions(() => wait.future));
    await _emit(tester, repo, _vm('pledge_not_written.json'));
    await tester.tap(find.byKey(const Key('m5-8-save')));
    await tester.pump();
    expect(_field(tester, 1).enabled, isFalse);
    expect(_save(tester).onPressed, isNull);
    wait.completeError(StateError('끊김'));
    await tester.pump();
    await tester.pump();
    expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
    expect(find.byKey(const Key('m5-8-result')), findsNothing);
    expect(_save(tester).onPressed, isNotNull);
    expect(_field(tester, 1).enabled, isTrue);
  });

  testWidgets('🔴 판 있음 = 원문 세 줄만 · 엔진 글자 칸은 있을 때만 · 편집 컨트롤 0(편집 가능 판정이어도)', (
    WidgetTester tester,
  ) async {
    final _Repo repo = await _pump(
      tester,
      _Actions(() async => throw StateError('x')),
    );
    final PledgeVm edit = _vm('pledge_edit_window.json');
    await _emit(tester, repo, edit);
    expect(find.byKey(const Key('m5-8-line-2')), findsOneWidget);
    expect(find.byKey(const Key('m5-8-status')), findsNothing);
    expect(find.byKey(const Key('m5-8-replay')), findsNothing);
    expect(find.byKey(const Key('m5-8-locked')), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    await _emit(
      tester,
      repo,
      edit.copyWith(
        editable: false,
        statusLine: '판 1',
        replayNotice: '재생',
        lockedLabel: '잠김',
      ),
    );
    expect(find.text('판 1'), findsOneWidget);
    expect(find.text('재생'), findsOneWidget);
    expect(find.text('잠김'), findsOneWidget);
  });

  testWidgets('🔴 쓰기 주입 null(뷰어) = 첫 판 없음이면 자리 부재 · 판 있으면 세 줄만', (
    WidgetTester tester,
  ) async {
    final _Repo repo = await _pump(tester, null);
    await _emit(tester, repo, _vm('pledge_not_written.json'));
    expect(find.byKey(const Key('m5-8-absent')), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await _emit(tester, repo, _vm('pledge_written.json'));
    expect(find.byKey(const Key('m5-8-line-0')), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  // 🔴 저장되면 엔진이 판을 내고 칸이 세 줄로 바뀐다 → 결과 문장은 세 줄 위에 남는다 · 칸이 다시 서면(다른 원장) 옛 결과 0 · 빈 칸
  //    (설계 13 §8 R284 · 미결 264).
  group('🆕 R284 저장되면 칸이 세 줄로 바뀐다', () {
    final SafetyActionResult ok = _result(SafetyActionId.pledgeWrite, null);
    final SafetyActionResult no = _result(
      SafetyActionId.pledgeWrite,
      PledgeResultCodes.sentencesMissing,
    );
    final PledgeVm empty = _vm('pledge_not_written.json');
    final PledgeVm written = _vm('pledge_written.json');
    const Key result = Key('m5-8-result');

    Future<void> save(WidgetTester t) async {
      await t.ensureVisible(find.byKey(const Key('m5-8-save')));
      await t.pump();
      await t.tap(find.byKey(const Key('m5-8-save')));
      await t.pump();
      await t.pump();
    }

    /// 결과 줄 = 세 줄 칸 안 · 첫 줄 위 · 한 줄.
    void expectOnTop(WidgetTester t, String text, Key key) {
      expect(find.text(text), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('m5-8-written')),
          matching: find.byKey(key),
        ),
        findsOneWidget,
      );
      expect(
        t.getTopLeft(find.text(text)).dy,
        lessThan(
          t.getTopLeft(find.byKey(const ValueKey<String>('m5-8-line-0'))).dy,
        ),
      );
    }

    /// 아래로 긴 화면 안의 서약 칸(스크롤 = 품은 화면).
    Future<_Repo> inScreen(WidgetTester t, SafetyActions actions) async {
      t.view.physicalSize = const Size(400, 300);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final _Repo repo = _Repo();
      addTearDown(repo.close);
      await t.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            safetyPledgeRepositoryProvider.overrideWithValue(repo),
            safetyActionsProvider.overrideWithValue(actions),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: <Widget>[
                    SizedBox(height: 120, width: 10),
                    PledgePanel(),
                    SizedBox(height: 1200, width: 10),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return repo;
    }

    double offset(WidgetTester t) => t
        .state<ScrollableState>(
          find
              .ancestor(
                of: find.byType(PledgePanel),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;

    testWidgets('🔴 결과 문장은 세 줄 위에 남는다', (WidgetTester t) async {
      final _Repo repo = await _pump(t, _Actions(() async => ok));
      await _emit(t, repo, empty);
      await save(t);
      expect(find.text(ok.headline), findsOneWidget);
      await _emit(t, repo, written);
      expect(find.byKey(const Key('m5-8-form')), findsNothing);
      expectOnTop(t, ok.headline, result);
      // 읽기 모델이 다시 와도 줄은 남는다.
      await _emit(
        t,
        repo,
        written.copyWith(asOf: written.asOf.copyWith(label: '기준 2')),
      );
      expectOnTop(t, ok.headline, result);
    });

    testWidgets('🔴 낸 적 없으면(이미 있는 판) 결과 줄 0', (WidgetTester t) async {
      final _Repo repo = await _pump(t, _Actions(() async => ok));
      await _emit(t, repo, written);
      expect(find.byKey(result), findsNothing);
      expect(find.byKey(const Key('m5-8-not-accepted')), findsNothing);
    });

    testWidgets('🔴 읽기 모델이 결과보다 먼저 와도 — 옛 거부 문장을 세 줄 위에 그리지 않는다', (
      WidgetTester t,
    ) async {
      final Completer<SafetyActionResult> second =
          Completer<SafetyActionResult>();
      final _Repo repo = await _pump(
        t,
        _Later(<Future<SafetyActionResult>>[
          Future<SafetyActionResult>.value(no),
          second.future,
        ]),
      );
      await _emit(t, repo, empty);
      await save(t);
      expect(find.text(no.headline), findsOneWidget);
      await save(t);
      await _emit(t, repo, written);
      expect(find.text(no.headline), findsNothing);
      second.complete(ok);
      await t.pump();
      await t.pump();
      expect(find.text(no.headline), findsNothing);
      expectOnTop(t, ok.headline, result);
    });

    testWidgets('🔴 제출 자체 실패인데 판이 섰다 = 정적 문장만 남는다(옛 거부 · 지어낸 결과 0)', (
      WidgetTester t,
    ) async {
      final Completer<SafetyActionResult> second =
          Completer<SafetyActionResult>();
      final _Repo repo = await _pump(
        t,
        _Later(<Future<SafetyActionResult>>[
          Future<SafetyActionResult>.value(no),
          second.future,
        ]),
      );
      await _emit(t, repo, empty);
      await save(t);
      await save(t);
      await _emit(t, repo, written);
      second.completeError(StateError('끊김'));
      await t.pump();
      await t.pump();
      expect(find.byKey(result), findsNothing);
      expectOnTop(
        t,
        SafetyLabels.submitNotAccepted,
        const Key('m5-8-not-accepted'),
      );
    });

    testWidgets('🔴 칸이 다시 서면(다른 원장) 옛 «저장» 결과 0 · 칸 = 빈 채', (
      WidgetTester t,
    ) async {
      final _Repo repo = await _pump(t, _Actions(() async => ok));
      await _emit(t, repo, empty);
      for (int i = 0; i < 3; i++) {
        await t.enterText(find.byKey(ValueKey<String>('m5-8-input-$i')), '옛 글');
      }
      await save(t);
      await _emit(t, repo, written);
      expect(find.text(ok.headline), findsOneWidget);
      await _emit(t, repo, empty);
      expect(find.byKey(const Key('m5-8-form')), findsOneWidget);
      expect(find.text(ok.headline), findsNothing);
      expect(find.byKey(result), findsNothing);
      for (int i = 0; i < 3; i++) {
        expect(_field(t, i).controller!.text, '', reason: '$i');
      }
      // 새로 낸 적 없이 판이 서면 결과 줄 0.
      await _emit(t, repo, written);
      expect(find.byKey(result), findsNothing);
    });

    testWidgets('🔴 칸이 다시 서면 옛 «접수되지 않음» 문장도 0', (WidgetTester t) async {
      final Completer<SafetyActionResult> done =
          Completer<SafetyActionResult>();
      final _Repo repo = await _pump(
        t,
        _Later(<Future<SafetyActionResult>>[done.future]),
      );
      await _emit(t, repo, empty);
      await save(t);
      await _emit(t, repo, written);
      done.completeError(StateError('끊김'));
      await t.pump();
      await t.pump();
      expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
      await _emit(t, repo, empty);
      expect(find.text(SafetyLabels.submitNotAccepted), findsNothing);
    });

    testWidgets('🔴 쓰던 중에 읽기 모델이 다시 와도 친 글 · 거부 문장이 그대로다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await _pump(t, _Actions(() async => no));
      await _emit(t, repo, empty);
      await t.enterText(
        find.byKey(const ValueKey<String>('m5-8-input-0')),
        '쓰던 글',
      );
      await save(t);
      await _emit(
        t,
        repo,
        empty.copyWith(asOf: empty.asOf.copyWith(label: '기준 2')),
      );
      expect(find.text(no.headline), findsOneWidget);
      expect(_field(t, 0).controller!.text, '쓰던 글');
    });

    testWidgets('🔴 칸 아래까지 내려가 있어도 결과 문장이 보이는 자리로 — 바뀐 순간 한 번만', (
      WidgetTester t,
    ) async {
      final _Repo repo = await inScreen(t, _Actions(() async => ok));
      await _emit(t, repo, empty);
      await t.enterText(
        find.byKey(const ValueKey<String>('m5-8-input-2')),
        List<String>.filled(30, '줄').join('\n'),
      );
      await t.pump();
      await save(t);
      final double sent = offset(t);
      expect(sent, greaterThan(300));
      await _emit(
        t,
        repo,
        empty.copyWith(asOf: empty.asOf.copyWith(label: '기준 2')),
      );
      await t.pump();
      expect(offset(t), sent);
      await _emit(t, repo, written);
      await t.pump();
      expect(find.text(ok.headline).hitTestable(), findsOneWidget);
      // 칸의 맨 위(위 여백 120)가 화면 맨 위다.
      expect(offset(t), 120);
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -200));
      await t.pump();
      final double at = offset(t);
      expect(at, greaterThan(0));
      await _emit(
        t,
        repo,
        written.copyWith(asOf: written.asOf.copyWith(label: '기준 3')),
      );
      await t.pump();
      expect(offset(t), at);
    });

    testWidgets('🔴 낸 적 없으면 판이 서도 자리를 옮기지 않는다', (WidgetTester t) async {
      final _Repo repo = await inScreen(t, _Actions(() async => ok));
      await _emit(t, repo, empty);
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -260));
      await t.pump();
      final double at = offset(t);
      expect(at, greaterThan(150));
      await _emit(t, repo, written);
      await t.pump();
      expect(offset(t), at);
    });

    testWidgets('🔴 칸이 다시 선 뒤 낸 적 없이 판이 서면 자리를 옮기지 않는다', (
      WidgetTester t,
    ) async {
      final _Repo repo = await inScreen(t, _Actions(() async => ok));
      await _emit(t, repo, empty);
      await save(t);
      await _emit(t, repo, written);
      await t.pump();
      await _emit(t, repo, empty);
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -260));
      await t.pump();
      final double at = offset(t);
      expect(at, greaterThan(150));
      await _emit(t, repo, written);
      await t.pump();
      expect(offset(t), at);
    });

    testWidgets('🔴 바뀐 바로 그때 화면을 떠나도 오류 0', (WidgetTester t) async {
      final _Repo repo = await inScreen(t, _Actions(() async => ok));
      await _emit(t, repo, empty);
      await save(t);
      repo.c.add(written);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(PledgePanel), findsNothing);
    });
  });
}
