// 값을 받은 뒤 읽기에 실패하면 «아래는 마지막으로 읽은 값»이라고 말한다(설계 13 §8 R484 · 리뷰 6차 M1-N2 · 미결 679).
//
// 🔴 지키는 것: 안전 화면 열둘 모두 — 멀쩡할 때는 안내 0 · 실패하면 맨 위에 안내(값은 그대로 보인다) · 다시 읽히면 걷힌다.
//    같은 값이 다시 와도 걷힌다 · 안내가 서거나 걷혀도 쓰던 글이 지워지지 않는다 · 발동 단추는 실패해도 눌린다.
// 이미 있는 시험: `kill_switch_read_failed_test`(값을 한 번도 못 읽었을 때).

// ignore_for_file: close_sinks — 시험이 끝나면 addTearDown 으로 닫는다.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

import 'golden/golden_support.dart' show singleFixture;

const Key _notice = Key('safety-stale');

/// 읽기 창구 전부 — 흐름 하나를 시험이 몬다.
class _Repo
    implements
        BlockBoardRepository,
        HandoverRepository,
        KillSwitchGateRepository,
        MigrationRepository,
        PledgeRepository,
        PostmortemRepository,
        RepairWizardRepository,
        ResumeGateRepository,
        SelfAuditResolveRepository {
  final StreamController<Object> c = StreamController<Object>.broadcast();
  final StreamController<PledgeVm> pledge =
      StreamController<PledgeVm>.broadcast();

  Stream<T> _of<T>() => c.stream.cast<T>();

  @override
  Stream<BlockBoardVm> watchBoard() => _of();
  @override
  Stream<HandoverWizardVm> watchWizard() => _of();
  @override
  Stream<KillSwitchScreenVm> watchKillSwitch() => _of();
  @override
  Stream<KillResumeGateVm> watchResumeGate() => _of();
  @override
  Stream<X1PlanWizardVm> watchPlanWizard() => _of();
  @override
  Stream<X1RecoveryVm> watchPlanRecovery() => _of();
  @override
  Stream<X1RecoveryVm> watchEmergencyRecovery() => _of();
  @override
  Stream<PledgeVm> watchPledge() => pledge.stream;
  @override
  Stream<PostmortemListVm> watchPostmortems() => _of();
  @override
  Stream<RepairWizardVm> watchRepair({String? targetId}) => _of();
  @override
  Stream<ResumeGateVm> watchGate() => _of();
  @override
  Stream<ResumeReportVm> watchReport() => _of();
  @override
  Stream<SelfAuditResolveVm> watchResolve() => _of();
}

/// 규칙 변경 창구 — `watchGate` 이름이 재개 창구와 겹쳐 따로 둔다.
class _Rules implements RuleChangeGateRepository {
  _Rules(this.repo);

  final _Repo repo;

  @override
  Stream<RuleChangeGateVm> watchGate() => repo._of();
}

class _Links implements AppLinkOpener {
  @override
  void open(String link) {}
}

class _Api extends UnimplementedCommandApi {
  int activations = 0;

  @override
  Future<CommandReceipt> activateKillSwitch() async {
    activations++;
    throw StateError('시험');
  }
}

final Map<String, ({Widget screen, Object vm, String root})>
_screens = <String, ({Widget screen, Object vm, String root})>{
  '차단 현황': (
    screen: const BlockBoardScreen(),
    vm: singleFixture('m5/block_board_clear.json', BlockBoardVm.fromJson),
    root: 'm55-root',
  ),
  '실전 전환': (
    screen: const HandoverWizardScreen(),
    vm: singleFixture(
      'm5/handover_wizard_commit_ready.json',
      HandoverWizardVm.fromJson,
    ),
    root: 'm511-root',
  ),
  '킬스위치': (
    screen: const KillSwitchScreen(),
    vm: singleFixture('m5/kill_switch_off.json', KillSwitchScreenVm.fromJson),
    root: 'm51-root',
  ),
  '킬스위치 재개': (
    screen: const KillResumeGateScreen(),
    vm: singleFixture(
      'm5/kill_resume_gate_ready.json',
      KillResumeGateVm.fromJson,
    ),
    root: 'm52-root',
  ),
  '사후 점검': (
    screen: const PostmortemScreen(),
    vm: singleFixture('m5/postmortem_list_due.json', PostmortemListVm.fromJson),
    root: 'm54-root',
  ),
  '규칙 변경': (
    screen: const RuleChangeGateScreen(),
    vm: singleFixture(
      'm5/rule_change_gate_approvable.json',
      RuleChangeGateVm.fromJson,
    ),
    root: 'm59-root',
  ),
  '잔고 점검 해결': (
    screen: const SelfAuditResolveScreen(),
    vm: singleFixture(
      'm5/self_audit_resolve_open.json',
      SelfAuditResolveVm.fromJson,
    ),
    root: 'm513-root',
  ),
  '재개 리포트': (
    screen: const ResumeReportScreen(),
    vm: singleFixture(
      'x2/resume_report_screen_normal.json',
      ResumeReportVm.fromJson,
    ),
    root: 'x2r-root',
  ),
  '재개 점검': (
    screen: const ResumeGateScreen(),
    vm: singleFixture('x2/resume_gate_clear.json', ResumeGateVm.fromJson),
    root: 'x2g-root',
  ),
  '장부 정정': (
    screen: const RepairWizardScreen(),
    vm: singleFixture('x5/repair_hub_targets.json', RepairWizardVm.fromJson),
    root: 'x5-root',
  ),
  '기기 이전(옛 폰)': (
    screen: const X1PlanWizardScreen(),
    vm: singleFixture('x1/plan_wizard_d03.json', X1PlanWizardVm.fromJson),
    root: 'x1p-root',
  ),
  '기기 이전(새 폰)': (
    screen: const X1RecoveryScreen(route: X1RecoveryRoute.plan),
    vm: singleFixture('x1/recovery_full.json', X1RecoveryVm.fromJson),
    root: 'x1r-root',
  ),
};

Future<_Repo> _pump(
  WidgetTester tester,
  Widget screen, {
  CommandApi? api,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final _Repo repo = _Repo();
  addTearDown(repo.c.close);
  addTearDown(repo.pledge.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        safetyBlockBoardRepositoryProvider.overrideWithValue(repo),
        safetyHandoverRepositoryProvider.overrideWithValue(repo),
        safetyKillSwitchGateRepositoryProvider.overrideWithValue(repo),
        safetyMigrationRepositoryProvider.overrideWithValue(repo),
        safetyPledgeRepositoryProvider.overrideWithValue(repo),
        safetyPostmortemRepositoryProvider.overrideWithValue(repo),
        safetyRepairWizardRepositoryProvider.overrideWithValue(repo),
        safetyResumeGateRepositoryProvider.overrideWithValue(repo),
        safetyRuleChangeGateRepositoryProvider.overrideWithValue(_Rules(repo)),
        safetySelfAuditResolveRepositoryProvider.overrideWithValue(repo),
        safetyKillCommandApiProvider.overrideWithValue(api),
        safetyLinkOpenerProvider.overrideWithValue(_Links()),
        safetyActionsProvider.overrideWithValue(UnimplementedSafetyActions()),
      ],
      child: MaterialApp(home: Scaffold(body: screen)),
    ),
  );
  await tester.pump();
  return repo;
}

Future<void> _show(WidgetTester tester, _Repo repo, Object vm) async {
  repo.c.add(vm);
  await tester.pump();
  await tester.pump();
}

Future<void> _fail(WidgetTester tester, _Repo repo) async {
  repo.c.addError(StateError('read failed'));
  await tester.pump();
  await tester.pump();
}

void main() {
  for (final MapEntry<String, ({Widget screen, Object vm, String root})> e
      in _screens.entries) {
    testWidgets('🔴 ${e.key} — 값 뒤의 읽기 실패 = 맨 위 안내 + 값 그대로 · 다시 읽히면 걷힌다', (
      WidgetTester tester,
    ) async {
      final _Repo repo = await _pump(tester, e.value.screen);
      await _show(tester, repo, e.value.vm);
      final Finder root = find.byKey(Key(e.value.root));
      expect(root, findsOneWidget, reason: '전제 — 값이 섰다');
      expect(find.byKey(_notice), findsNothing);
      final double top = tester.getTopLeft(root).dy;

      await _fail(tester, repo);
      expect(root, findsOneWidget, reason: '값은 그대로 보인다');
      expect(find.byKey(_notice), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(_notice),
          matching: find.text('최신 값을 읽지 못했습니다. 아래는 마지막으로 읽은 값입니다.'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byKey(_notice)).dy,
        lessThanOrEqualTo(top + 16),
        reason: '맨 위',
      );
      expect(tester.takeException(), isNull);

      // 같은 값이 다시 읽혀도 걷힌다.
      await _show(tester, repo, e.value.vm);
      expect(find.byKey(_notice), findsNothing);
    });
  }

  testWidgets('🔴 킬스위치 — 옛 값 안내가 서 있어도 발동 단추는 눌린다', (
    WidgetTester tester,
  ) async {
    final _Api api = _Api();
    final _Repo repo = await _pump(tester, const KillSwitchScreen(), api: api);
    await _show(tester, repo, _screens['킬스위치']!.vm);
    await _fail(tester, repo);
    expect(find.byKey(_notice), findsOneWidget);
    await tester.tap(find.byKey(const Key('m51-activate')));
    await tester.pump();
    expect(api.activations, 1);
  });

  // 글을 쓰는 화면 — 읽기가 실패했다 풀리는 동안에도 쓰던 글과 커서가 남는다(칸이 새로 만들어지지 않는다).
  final Map<String, ({Widget screen, Object vm, Key? open})> writing =
      <String, ({Widget screen, Object vm, Key? open})>{
        '킬스위치': (
          screen: const KillSwitchScreen(),
          vm: singleFixture(
            'm5/kill_switch_active_unrecorded.json',
            KillSwitchScreenVm.fromJson,
          ),
          open: null,
        ),
        '사후 점검': (
          screen: const PostmortemScreen(),
          vm: singleFixture(
            'm5/postmortem_list_due.json',
            PostmortemListVm.fromJson,
          ),
          open: null,
        ),
        '차단 현황': (
          screen: const BlockBoardScreen(),
          vm: singleFixture(
            'm5/block_board_recon_mismatch.json',
            BlockBoardVm.fromJson,
          ),
          open: const Key('m55-recon-open'),
        ),
      };
  for (final MapEntry<String, ({Widget screen, Object vm, Key? open})> e
      in writing.entries) {
    testWidgets('🔴 ${e.key} — 안내가 서고 걷혀도 쓰던 글과 커서가 그대로다', (
      WidgetTester tester,
    ) async {
      final _Repo repo = await _pump(
        tester,
        e.value.screen,
        api: _Api(),
        size: const Size(390, 2400),
      );
      await _show(tester, repo, e.value.vm);
      for (final Key open in <Key>[?e.value.open]) {
        await tester.tap(find.byKey(open));
        await tester.pump();
      }
      bool typing() => tester
          .widget<EditableText>(find.byType(EditableText).first)
          .focusNode
          .hasFocus;
      await tester.enterText(find.byType(TextField).first, '쓰던 글');
      expect(typing(), isTrue);
      await _fail(tester, repo);
      expect(find.byKey(_notice), findsOneWidget);
      expect(find.text('쓰던 글'), findsOneWidget);
      expect(typing(), isTrue);
      await _show(tester, repo, e.value.vm);
      expect(find.byKey(_notice), findsNothing);
      expect(find.text('쓰던 글'), findsOneWidget);
      expect(typing(), isTrue);
    });
  }

  testWidgets('킬스위치 재개 — 곁에 보이는 서약만 옛 값이어도 말한다 · 서약을 읽은 적 없으면 0', (
    WidgetTester tester,
  ) async {
    final _Repo repo = await _pump(tester, const KillResumeGateScreen());
    await _show(tester, repo, _screens['킬스위치 재개']!.vm);
    repo.pledge.addError(StateError('read failed'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_notice), findsNothing);
    repo.pledge.add(singleFixture('m5/pledge_written.json', PledgeVm.fromJson));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_notice), findsNothing);
    repo.pledge.addError(StateError('read failed'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_notice), findsOneWidget);
  });

  testWidgets('큰 글자 2 배 · 좁은 폭 = 넘침 0', (WidgetTester tester) async {
    final _Repo repo = await _pump(
      tester,
      const KillSwitchScreen(),
      size: const Size(320, 844),
      textScale: 2,
    );
    await _show(tester, repo, _screens['킬스위치']!.vm);
    await _fail(tester, repo);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byKey(_notice)).right,
      lessThanOrEqualTo(320 - 16),
    );
  });
}
