// 상태를 읽지 못해도 비상 단추는 남는다(설계 13 §8 R465 · 리뷰 6차 M1-N1) — 셸 자리 · M5-1 화면.
//
// 🔴 지키는 것: 읽기 실패 = 정해진 글자의 발동 단추(확인 대화 0 · 결과 = 접수증 글자) · 상태는 지어내지 않는다 ·
//    읽는 중에는 그리지 않는다(깜빡임 0) · 명령 창구가 없으면 단추 없음 · 다시 읽히면 엔진 글자로 돌아간다.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

List<dynamic> _rows(String name) =>
    (jsonDecode(
          File('../domain_contracts/fixtures/m5/$name').readAsStringSync(),
        ) as Map<String, dynamic>)['rows']
        as List<dynamic>;

KillSwitchScreenVm _vm(String name) =>
    KillSwitchScreenVm.fromJson(_rows(name).first as Map<String, dynamic>);

CommandReceipt _receipt(CommandState s) =>
    _rows('kill_switch_activate_receipts.json')
        .map((dynamic r) => CommandReceipt.fromJson(r as Map<String, dynamic>))
        .firstWhere((CommandReceipt r) => r.state == s);

class _Repo implements KillSwitchGateRepository {
  final StreamController<KillSwitchScreenVm> c =
      StreamController<KillSwitchScreenVm>();

  Future<void> close() => c.close();

  @override
  Stream<KillSwitchScreenVm> watchKillSwitch() => c.stream;

  @override
  Stream<KillResumeGateVm> watchResumeGate() => const Stream.empty();
}

/// 발동의 답을 시험이 정한다.
class _Api extends UnimplementedCommandApi {
  _Api(this.answer);

  final Future<CommandReceipt> Function() answer;
  int activations = 0;

  @override
  Future<CommandReceipt> activateKillSwitch() {
    activations++;
    return answer();
  }
}

class _Links implements AppLinkOpener {
  @override
  void open(String link) {}
}

const Key _slot = Key('ks-slot-activate');
const Key _button = Key('m51-activate');

Future<_Repo> _pump(
  WidgetTester tester,
  CommandApi? api, {
  required bool slot,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final _Repo repo = _Repo();
  addTearDown(repo.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        safetyKillSwitchGateRepositoryProvider.overrideWithValue(repo),
        safetyKillCommandApiProvider.overrideWithValue(api),
        safetyLinkOpenerProvider.overrideWithValue(_Links()),
      ],
      child: MaterialApp(
        home: slot
            ? Scaffold(
                appBar: AppBar(
                  title: const Text('홈 · 운영 화면 제목'),
                  actions: const <Widget>[KillSwitchSlot()],
                ),
              )
            : const Scaffold(body: KillSwitchScreen()),
      ),
    ),
  );
  return repo;
}

Future<void> _fail(WidgetTester tester, _Repo repo) async {
  repo.c.addError(StateError('read failed'));
  await tester.pump();
  await tester.pump();
}

Future<void> _show(WidgetTester tester, _Repo repo, String name) async {
  repo.c.add(_vm(name));
  await tester.pump();
  await tester.pump();
}

void main() {
  Future<CommandReceipt> ok() async => _receipt(CommandState.executed);

  group('셸 자리(앱바)', () {
    testWidgets('🔴 읽기 실패 = 정해진 글자의 발동 단추 · 한 번 = 발동 · 결과 = 스낵바', (
      WidgetTester tester,
    ) async {
      final _Api api = _Api(ok);
      final _Repo repo = await _pump(tester, api, slot: true);
      await _fail(tester, repo);
      expect(find.byKey(_slot), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(_slot),
          matching: find.text(SafetyLabels.killSwitchActivateUnread),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ks-slot-active')), findsNothing);
      expect(tester.getSize(find.byKey(_slot)).width, lessThanOrEqualTo(176));
      expect(
        tester.getTopRight(find.byKey(_slot)).dx,
        lessThanOrEqualTo(390 - 8),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(_slot));
      await tester.pump();
      await tester.pump();
      expect(api.activations, 1);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byKey(const Key('ks-slot-receipt')), findsOneWidget);
      expect(
        find.text(_receipt(CommandState.executed).stateLabel),
        findsOneWidget,
      );
    });

    testWidgets('🔴 화면 상태가 없어 제출도 못 하면 = «제출하지 못했습니다» · 단추는 남는다', (
      WidgetTester tester,
    ) async {
      final _Api api = _Api(() async => throw StateError('화면 상태 없음'));
      final _Repo repo = await _pump(tester, api, slot: true);
      await _fail(tester, repo);
      await tester.tap(find.byKey(_slot));
      await tester.pump();
      await tester.pump();
      expect(find.text(SafetyLabels.submitNotAccepted), findsOneWidget);
      expect(find.byKey(_slot), findsOneWidget);
    });

    testWidgets('읽는 중 = 그리지 않는다(깜빡임 0) · 명령 창구 없음 = 단추 없음', (
      WidgetTester tester,
    ) async {
      await _pump(tester, _Api(ok), slot: true);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(const Key('ks-slot-none')), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      final _Repo repo = await _pump(tester, null, slot: true);
      await _fail(tester, repo);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('다시 읽히면 엔진 글자 단추 · 켜짐이면 칩 — 값이 있던 뒤의 실패는 마지막 값 그대로', (
      WidgetTester tester,
    ) async {
      final _Repo repo = await _pump(tester, _Api(ok), slot: true);
      await _fail(tester, repo);
      await _show(tester, repo, 'kill_switch_off.json');
      expect(find.byKey(_slot), findsOneWidget);
      expect(
        find.text(_vm('kill_switch_off.json').activateLabel!),
        findsOneWidget,
      );
      await _show(tester, repo, 'kill_switch_active_unrecorded.json');
      expect(find.byKey(const Key('ks-slot-active')), findsOneWidget);
      await _fail(tester, repo);
      expect(find.byKey(const Key('ks-slot-active')), findsOneWidget);
      expect(
        find.byKey(_slot),
        findsNothing,
        reason: '켜진 것을 알 때는 또 켜라고 하지 않는다',
      );
    });

    testWidgets('🔴 누른 사이 읽혀 칩으로 바뀌어도 접수증 = 스낵바', (WidgetTester tester) async {
      final Completer<CommandReceipt> done = Completer<CommandReceipt>();
      final _Repo repo = await _pump(
        tester,
        _Api(() => done.future),
        slot: true,
      );
      await _fail(tester, repo);
      await tester.tap(find.byKey(_slot));
      await tester.pump();
      await _show(tester, repo, 'kill_switch_active_unrecorded.json');
      done.complete(_receipt(CommandState.executed));
      await tester.pump();
      await tester.pump();
      expect(
        find.text(_receipt(CommandState.executed).stateLabel),
        findsOneWidget,
      );
    });
  });

  group('M5-1 화면', () {
    testWidgets('🔴 읽기 실패 = 실패 문장 + 발동 단추 · 한 번 = 발동 · 결과 = 접수증 글', (
      WidgetTester tester,
    ) async {
      final _Api api = _Api(ok);
      final _Repo repo = await _pump(tester, api, slot: false);
      await _fail(tester, repo);
      expect(find.byKey(const Key('m51-read-failed')), findsOneWidget);
      expect(find.byKey(const Key('m51-state')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(_button),
          matching: find.text(SafetyLabels.killSwitchActivateUnread),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(_button));
      await tester.pump();
      await tester.pump();
      expect(api.activations, 1);
      expect(find.byType(Dialog), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('m51-activate-receipt'))).data,
        _receipt(CommandState.executed).stateLabel,
      );
      expect(find.byKey(const Key('m51-read-failed')), findsOneWidget);
      // 다시 읽혀 켜짐이 보여도 이 발동의 접수증은 남는다.
      await _show(tester, repo, 'kill_switch_active_unrecorded.json');
      expect(find.byKey(const Key('m51-read-failed')), findsNothing);
      expect(find.byKey(_button), findsNothing);
      expect(find.byKey(const Key('m51-activate-receipt')), findsOneWidget);
    });

    testWidgets('🔴 제출 자체 실패 = 정해진 문장 · 단추는 남고 다시 누르면 앞 결과를 걷는다', (
      WidgetTester tester,
    ) async {
      final Completer<CommandReceipt> second = Completer<CommandReceipt>();
      int n = 0;
      final _Api api = _Api(
        () async => n++ == 0 ? throw StateError('화면 상태 없음') : second.future,
      );
      final _Repo repo = await _pump(tester, api, slot: false);
      await _fail(tester, repo);
      await tester.tap(find.byKey(_button));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('m51-activate-failed')), findsOneWidget);
      await tester.tap(find.byKey(_button));
      await tester.pump();
      expect(find.byKey(const Key('m51-activate-failed')), findsNothing);
      second.complete(_receipt(CommandState.executed));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('m51-activate-receipt')), findsOneWidget);
    });

    testWidgets('읽는 중 = 도는 표시만 · 명령 창구 없음 = 실패 문장만', (
      WidgetTester tester,
    ) async {
      await _pump(tester, _Api(ok), slot: false);
      expect(find.byKey(const Key('m51-loading')), findsOneWidget);
      expect(find.byKey(_button), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      final _Repo repo = await _pump(tester, null, slot: false);
      await _fail(tester, repo);
      expect(find.byKey(const Key('m51-read-failed')), findsOneWidget);
      expect(find.byKey(_button), findsNothing);
    });

    testWidgets('큰 글자 2 배 = 넘침 0 · 단추가 화면 안에 있다', (WidgetTester tester) async {
      final _Repo repo = await _pump(
        tester,
        _Api(ok),
        slot: false,
        textScale: 2,
      );
      await _fail(tester, repo);
      expect(tester.takeException(), isNull);
      final Rect r = tester.getRect(find.byKey(_button));
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(390));
      expect(r.bottom, lessThanOrEqualTo(844));
    });
  });
}
