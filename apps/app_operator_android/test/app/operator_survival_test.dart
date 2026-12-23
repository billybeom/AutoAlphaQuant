// R306 — o_11 5분 실측 조립(설계 13 §8 R306 · 01 §8 미결 270 ⓓ) · R305 — o_03 절세계좌 판정 조립(미결 270 ⓒ).
//
// 🔵 잡는 것: ① 상세를 열면 시작(진행 중 · 알람 5분 뒤 · 다시 걸기 1번) ② 🔴 차례 — 방식 고름 · 확정 전 · 통과 전 ③ 시작 잣대 실패 = 재지 않고 실패
//    ④ 부정확하게 걸림 = 실패 ⑤ 알람 = 통과/실패 · 남의 꼬리표 · 예정 전 = 그대로 ⑥ 🔴 마이크로초 시계에서도 제때 울린 알람이 통과
//    ⑦ 프로세스가 바뀜 = 실패 ⑧ 겹쳐 열기 = 한 번 · 재는 중 = 그대로 · 예정이 지나면 새로 ⑨ 도는 사이 확정 = 적지 않는다
//    ⑩ 창구를 나중에 달아도 시작 ⑪ 목록 · 다른 단계 · 주기 = 시작 0 ⑫ o_03 판정 네 갈래 · 저장 0.

import 'dart:async';

import 'package:app_operator_android/app/operator_onboarding.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_survival.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

P0sHumanDecision _human({
  String pot = 'isa',
  Map<String, TaxAccountType> types = const <String, TaxAccountType>{
    'isa': TaxAccountType.isa,
    'pension': TaxAccountType.pensionSavings,
    'general': TaxAccountType.taxable,
  },
}) => P0sHumanDecision(
  inputs: P0sHumanInputs(
    aSymbol: '229200',
    accountByStrategy: <String, String>{
      P0sStrategyIds.sleeveA: 'isa',
      P0sStrategyIds.sleeveB: 'pension',
      P0sStrategyIds.sleeveC: 'general',
      P0sStrategyIds.pot: pot,
    },
  ),
  accountLabels: const <String, String>{},
  decisionRef: 'test',
  accountTypes: types,
);

void main() {
  late FakeClock clock;
  late LedgerFiles files;
  late SurvivalReading reading;
  late bool exact;
  late int rearms;
  late List<SurvivalAlarm> armed;
  P0sHumanDecision? human;

  // 🔵 원장은 하나를 열어 두고 시험마다 온보딩 두 표만 비운다(여는 데 시간이 걸린다 · 이 시험은 그 두 표만 쓴다).
  setUpAll(() {
    clock = FakeClock(kst(2026, 12, 8, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
  });
  tearDownAll(() {
    files.close();
    deleteTempDirs();
  });

  setUp(() {
    clock.now = kst(2026, 12, 8, 9, 0);
    files.sim
      ..execute('DELETE FROM onboarding_progress')
      ..execute('DELETE FROM onboarding_choice');
    reading = (exactAlarm: true, fgsRunning: true);
    exact = true;
    rearms = 0;
    armed = <SurvivalAlarm>[];
    human = null;
  });

  OperatorRuntime rt() =>
      OperatorRuntime(files: files, clock: clock, humanDecision: human);

  OperatorSurvivalProbe probeOf(
    OperatorRuntime r, {
    Future<SurvivalReading> Function()? read,
    Future<bool> Function()? rearm,
  }) {
    late final OperatorSurvivalProbe p;
    p = OperatorSurvivalProbe(
      r,
      read: read ?? () async => reading,
      rearm:
          rearm ??
          () async {
            rearms++;
            armed = p.alarms;
            return exact;
          },
    );
    return p;
  }

  SqliteOnboardingProgressStore progress() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);
  OnboardingProgressRecord? last() => progress().lastRecord('o_11');
  void pick([OperatingMode m = OperatingMode.autoTrade]) =>
      SqliteOnboardingStore(files.sim, clock: clock).selectOperatingMode(m);
  void commit() => files.sim.execute(
    'UPDATE onboarding_choice SET committed_at = ? WHERE id = 1',
    <Object?>[clock.nowUtc().toIso8601String()],
  );

  Future<void> until(bool Function() ok) async {
    final Stopwatch w = Stopwatch()..start();
    while (!ok() && w.elapsed < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ok(), isTrue);
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 200));

  List<OnboardingStepDetailVm> open(OperatorOnboardingRepository r, String id) {
    final List<OnboardingStepDetailVm> got = <OnboardingStepDetailVm>[];
    final StreamSubscription<OnboardingStepDetailVm> sub = r
        .watchStep(id)
        .listen(got.add);
    addTearDown(sub.cancel);
    return got;
  }

  group('R306 시작', () {
    test('🔴 o_11 상세를 열면 = 진행 중 · 알람 5분 뒤 하나 · 다시 걸기 1번 · 화면 글자', () async {
      pick();
      final OperatorRuntime r = rt();
      final OperatorSurvivalProbe p = probeOf(r);
      r.attachSurvival(p.start);
      final List<OnboardingStepDetailVm> got = open(
        OperatorOnboardingRepository(r),
        'o_11',
      );
      await until(() => last()?.state == StepState.inProgress);
      await until(
        () => got.isNotEmpty && got.last.step?.state == StepState.inProgress,
      );
      expect(got.last.step!.verificationLabel, contains('5분 확인 중'));
      expect(got.last.step!.gate, isNull);
      expect(got.last.verify, isNull);
      expect(got.last.howText, contains('이 화면을 열면'));
      expect(rearms, 1);
      expect(armed, hasLength(1));
      expect(armed.single.tag, startsWith(kSurvivalProbeTagPrefix));
      expect(
        armed.single.atUtc,
        clock.nowUtc().add(const Duration(minutes: 5)),
      );
    });

    test('🔴 차례가 아니면 0번(휴대폰 상태도 읽지 않는다) — 방식 고르기 전 · 확정 뒤 · 이미 통과', () async {
      int reads = 0;
      final OperatorSurvivalProbe p = probeOf(
        rt(),
        read: () async {
          reads++;
          return reading;
        },
      );
      await p.start();
      expect(last(), isNull);
      pick();
      progress().record('o_11', StepState.verified);
      await p.start();
      expect(last()!.state, StepState.verified);
      progress().record('o_11', StepState.failed, failureReasonCode: 'X');
      commit();
      await p.start();
      expect(last()!.failureReasonCode, 'X');
      expect(reads, 0);
      expect(rearms, 0);
      expect(p.alarms, isEmpty);
    });

    test('투자 안내(권장)에서도 잰다', () async {
      pick(OperatingMode.advisory);
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      expect(last()!.state, StepState.inProgress);
    });

    test('🔴 시작 잣대 실패 = 재지 않고 실패(알람 0 · 다시 걸기 0)', () async {
      pick();
      for (final (SurvivalReading r, String code)
          in <(SurvivalReading, String)>[
            (
              (exactAlarm: false, fgsRunning: true),
              SurvivalProbeCodes.exactAlarmDenied,
            ),
            (
              (exactAlarm: true, fgsRunning: false),
              SurvivalProbeCodes.fgsStopped,
            ),
          ]) {
        reading = r;
        final OperatorSurvivalProbe p = probeOf(rt());
        await p.start();
        expect(last()!.state, StepState.failed);
        expect(last()!.failureReasonCode, code);
        expect(p.alarms, isEmpty);
      }
      expect(rearms, 0);
    });

    test('못 읽음(던짐) = 실패 · 화면 문장', () async {
      pick();
      final OperatorRuntime r = rt();
      final OperatorSurvivalProbe p = probeOf(
        r,
        read: () async => throw StateError('x'),
      );
      r.attachSurvival(p.start);
      final List<OnboardingStepDetailVm> got = open(
        OperatorOnboardingRepository(r),
        'o_11',
      );
      await until(
        () => got.isNotEmpty && got.last.step?.state == StepState.failed,
      );
      expect(last()!.failureReasonCode, SurvivalProbeCodes.unreadable);
      expect(got.last.step!.failureText, contains('휴대폰 상태를 읽지 못했습니다'));
    });

    test('🔴 부정확하게 걸렸다 · 걸기가 던졌다 = 실패 · 재는 중 아님', () async {
      pick();
      exact = false;
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      expect(rearms, 1);
      expect(last()!.state, StepState.failed);
      expect(last()!.failureReasonCode, SurvivalProbeCodes.exactAlarmDenied);
      expect(p.alarms, isEmpty);

      final OperatorSurvivalProbe q = probeOf(
        rt(),
        rearm: () async => throw StateError('x'),
      );
      await q.start();
      expect(last()!.failureReasonCode, SurvivalProbeCodes.exactAlarmDenied);
      expect(q.alarms, isEmpty);
    });

    test('🔴 재는 사이(값 읽는 중) 확정 = 적지 않는다 · 알람 0', () async {
      pick();
      final Completer<SurvivalReading> gate = Completer<SurvivalReading>();
      final OperatorSurvivalProbe p = probeOf(rt(), read: () => gate.future);
      final Future<void> f = p.start();
      commit();
      gate.complete(reading);
      await f;
      expect(last(), isNull);
      expect(rearms, 0);
      expect(p.alarms, isEmpty);
    });

    test('🔴 부정확하게 걸리는 사이 확정 = 실패로도 적지 않는다', () async {
      pick();
      final OperatorSurvivalProbe p = probeOf(
        rt(),
        rearm: () async {
          commit();
          return false;
        },
      );
      await p.start();
      expect(last()!.state, StepState.inProgress);
      expect(p.alarms, isEmpty);
    });

    test('겹쳐 열기 = 한 번 · 재는 중 다시 열기 = 그대로(알람 안 바뀜)', () async {
      pick();
      final OperatorSurvivalProbe p = probeOf(rt());
      await Future.wait(<Future<void>>[p.start(), p.start()]);
      expect(rearms, 1);
      final SurvivalAlarm first = p.alarms.single;
      clock.now = clock.now.add(const Duration(minutes: 4, seconds: 59));
      await p.start();
      expect(p.alarms.single, first);
      expect(rearms, 1);
    });

    test('🔴 예정이 지났는데 알람이 안 왔다 → 다시 연 화면이 새로 잰다 · 늦게 온 앞 알람은 버린다', () async {
      pick();
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      final SurvivalAlarm old = p.alarms.single;
      clock.now = clock.now.add(const Duration(minutes: 5));
      await p.start();
      expect(rearms, 2);
      final SurvivalAlarm next = p.alarms.single;
      expect(next.tag, isNot(old.tag));
      expect(next.atUtc, old.atUtc.add(const Duration(minutes: 5)));
      await p.onAlarm(
        tag: old.tag,
        firedAtUtc: next.atUtc.add(const Duration(minutes: 1)),
      );
      expect(last()!.state, StepState.inProgress);
      expect(p.alarms.single, next);
    });

    test('🔴 예정이 지나 다시 연 화면이 잣대에 걸리면 = 실패 · 늦게 온 앞 알람이 통과로 되돌리지 않는다', () async {
      pick();
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      final SurvivalAlarm old = p.alarms.single;
      clock.now = old.atUtc;
      reading = (exactAlarm: true, fgsRunning: false);
      await p.start();
      expect(last()!.failureReasonCode, SurvivalProbeCodes.fgsStopped);
      expect(p.alarms, isEmpty);
      reading = (exactAlarm: true, fgsRunning: true);
      await p.onAlarm(tag: old.tag, firedAtUtc: old.atUtc);
      expect(last()!.state, StepState.failed);
    });

    test('실패 뒤 다시 열기 = 새로 잰다', () async {
      pick();
      reading = (exactAlarm: false, fgsRunning: true);
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      expect(last()!.state, StepState.failed);
      reading = (exactAlarm: true, fgsRunning: true);
      await p.start();
      expect(last()!.state, StepState.inProgress);
      expect(last()!.failureReasonCode, isNull);
    });

    test('창구를 나중에 달아도 시작한다(화면이 먼저 열림) · 물은 적 없으면 달기만', () async {
      pick();
      final OperatorRuntime r = rt();
      final OperatorSurvivalProbe p = probeOf(r);
      open(OperatorOnboardingRepository(r), 'o_11');
      await settle();
      expect(last(), isNull);
      r.attachSurvival(p.start);
      await until(() => last()?.state == StepState.inProgress);
      expect(rearms, 1);

      final OperatorRuntime r2 = rt();
      int asked = 0;
      r2.attachSurvival(() async => asked++);
      await settle();
      expect(asked, 0);
    });

    test('창구가 던져도 화면은 산다', () async {
      pick();
      final OperatorRuntime r = rt()
        ..attachSurvival(() async => throw StateError('x'));
      final List<OnboardingStepDetailVm> got = open(
        OperatorOnboardingRepository(r),
        'o_11',
      );
      await until(() => got.isNotEmpty);
      expect(got.last.step!.stepId, 'o_11');
    });

    test('🔴 목록 · 다른 단계 · 주기 = 시작 0(실패를 말한 화면이 스스로 다시 재지 않는다)', () async {
      pick();
      int asked = 0;
      final OperatorRuntime r = rt()..attachSurvival(() async => asked++);
      final OperatorOnboardingRepository repo = OperatorOnboardingRepository(
        r,
        tick: const Duration(milliseconds: 20),
      );
      final StreamSubscription<OnboardingStepsVm> list = repo
          .watchStepList()
          .listen((_) {});
      addTearDown(list.cancel);
      for (final String id in <String>['o_01', 'o_05', 'o_10']) {
        open(repo, id);
      }
      await settle();
      expect(asked, 0);
      open(repo, 'o_11');
      await settle();
      expect(asked, 1, reason: '여러 주기가 지나도 한 번');
      progress().record('o_11', StepState.failed, failureReasonCode: 'X');
      await settle();
      expect(asked, 1, reason: '표가 바뀌어도 한 번');
    });
  });

  group('R306 알람', () {
    Future<(OperatorSurvivalProbe, SurvivalAlarm)> started() async {
      pick();
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      return (p, p.alarms.single);
    }

    test('🔴 제때 · 상시 알림 떠 있음 = 통과 · 알람 걷힘 · 화면 글자', () async {
      final (OperatorSurvivalProbe p, SurvivalAlarm a) = await started();
      await p.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
      expect(last()!.state, StepState.verified);
      expect(last()!.failureReasonCode, isNull);
      expect(p.alarms, isEmpty);
      final OnboardingStepsVm vm = await OperatorOnboardingRepository(rt())
          .watchStepList()
          .first;
      final OnboardingStep o11 = vm.rows.singleWhere(
        (OnboardingStep s) => s.stepId == 'o_11',
      );
      expect(o11.state, StepState.verified);
      expect(o11.verificationLabel, '상시 알림 5분 유지 · 정확한 알람 1회');
      expect(o11.gate, isNull);
      expect(o11.verifiedUntil, isNull);
    });

    test('🔴 마이크로초가 남은 시계에서도 — 예정 밀리초에 울린 알람이 통과한다', () async {
      clock.now = kst(2026, 12, 8, 9, 0).add(const Duration(microseconds: 777));
      final (OperatorSurvivalProbe p, SurvivalAlarm a) = await started();
      await p.onAlarm(
        tag: a.tag,
        // Kotlin 은 밀리초로 걸고 밀리초로 돌려준다.
        firedAtUtc: DateTime.fromMillisecondsSinceEpoch(
          a.atUtc.millisecondsSinceEpoch,
          isUtc: true,
        ),
      );
      expect(last()!.state, StepState.verified);
    });

    for (final (SurvivalReading r, String code) in <(SurvivalReading, String)>[
      ((exactAlarm: true, fgsRunning: false), SurvivalProbeCodes.fgsStopped),
      (
        (exactAlarm: false, fgsRunning: true),
        SurvivalProbeCodes.exactAlarmDenied,
      ),
    ]) {
      test('🔴 울렸는데 $code = 실패 · 재는 중 끝', () async {
        final (OperatorSurvivalProbe p, SurvivalAlarm a) = await started();
        reading = r;
        await p.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
        expect(last()!.state, StepState.failed);
        expect(last()!.failureReasonCode, code);
        expect(p.alarms, isEmpty);
      });
    }

    test('남의 꼬리표 · 꼬리표 없음 · 예정 전 = 그대로(재는 중)', () async {
      final (OperatorSurvivalProbe p, SurvivalAlarm a) = await started();
      await p.onAlarm(tag: 'kr_order@20261208', firedAtUtc: a.atUtc);
      await p.onAlarm(tag: null, firedAtUtc: a.atUtc);
      await p.onAlarm(
        tag: a.tag,
        firedAtUtc: a.atUtc.subtract(const Duration(milliseconds: 1)),
      );
      expect(last()!.state, StepState.inProgress);
      expect(p.alarms.single, a);
    });

    test('재는 중이 아니면 알람이 와도 아무것도 안 한다', () async {
      pick();
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.onAlarm(tag: 'o_11@1', firedAtUtc: clock.nowUtc());
      expect(last(), isNull);
      final (OperatorSurvivalProbe q, SurvivalAlarm a) = await started();
      await q.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
      progress().record('o_11', StepState.failed, failureReasonCode: 'X');
      await q.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
      expect(last()!.failureReasonCode, 'X', reason: '같은 알람이 다시 와도 한 번');
    });

    test('🔴 재는 사이 확정 = 통과로도 적지 않는다 · 알람 걷힘', () async {
      final (OperatorSurvivalProbe p, SurvivalAlarm a) = await started();
      commit();
      await p.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
      expect(last()!.state, StepState.inProgress);
      expect(p.alarms, isEmpty);
    });

    test('🔴 판정하는 사이 새로 시작했으면 앞 판정은 버린다', () async {
      pick();
      Completer<SurvivalReading>? gate;
      final OperatorSurvivalProbe p = probeOf(
        rt(),
        read: () => gate?.future ?? Future<SurvivalReading>.value(reading),
      );
      await p.start();
      final SurvivalAlarm a = p.alarms.single;
      gate = Completer<SurvivalReading>();
      final Future<void> judged = p.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
      final Completer<SurvivalReading> first = gate;
      gate = null;
      clock.now = a.atUtc;
      await p.start();
      final SurvivalAlarm next = p.alarms.single;
      expect(next.tag, isNot(a.tag));
      first.complete(reading);
      await judged;
      expect(last()!.state, StepState.inProgress);
      expect(p.alarms.single, next);
    });
  });

  group('R306 프로세스', () {
    test('🔴 «재는 중» 행이 남은 채 새 프로세스 = 실패(앱이 죽었다) · 알람 0', () async {
      pick();
      await probeOf(rt()).start();
      expect(last()!.state, StepState.inProgress);
      final OperatorSurvivalProbe next = probeOf(rt());
      next.onProcessStart();
      expect(last()!.state, StepState.failed);
      expect(last()!.failureReasonCode, SurvivalProbeCodes.processRestarted);
      expect(next.alarms, isEmpty);
    });

    test('🔴 새 프로세스를 띄운 그 알람은 통과가 아니다', () async {
      pick();
      final OperatorSurvivalProbe before = probeOf(rt());
      await before.start();
      final SurvivalAlarm a = before.alarms.single;
      final OperatorSurvivalProbe next = probeOf(rt())..onProcessStart();
      await next.onAlarm(tag: a.tag, firedAtUtc: a.atUtc);
      expect(last()!.state, StepState.failed);
    });

    test('같은 프로세스에서 다시 불러도 재는 중은 그대로', () async {
      pick();
      final OperatorSurvivalProbe p = probeOf(rt());
      await p.start();
      p.onProcessStart();
      expect(last()!.state, StepState.inProgress);
      expect(p.alarms, hasLength(1));
    });

    test('재는 중이 아닌 행(없음 · 실패 · 통과) · 확정 뒤 = 건드리지 않는다', () async {
      pick();
      probeOf(rt()).onProcessStart();
      expect(last(), isNull);
      progress().record('o_11', StepState.failed, failureReasonCode: 'X');
      probeOf(rt()).onProcessStart();
      expect(last()!.failureReasonCode, 'X');
      progress().record('o_11', StepState.verified);
      probeOf(rt()).onProcessStart();
      expect(last()!.state, StepState.verified);
      progress().record('o_11', StepState.inProgress);
      commit();
      probeOf(rt()).onProcessStart();
      expect(last()!.state, StepState.inProgress);
    });
  });

  test('🔴 원장을 못 읽어도 기동을 막지 않는다(던지지 않는다)', () {
    final LedgerFiles shut = openFiles(tempLedgerDir(), clock)..close();
    final OperatorSurvivalProbe p = OperatorSurvivalProbe(
      OperatorRuntime(files: shut, clock: clock),
      read: () async => reading,
      rearm: () async => true,
    );
    expect(p.onProcessStart, returnsNormally);
  });

  group('R306 플랫폼 조립', () {
    test('자가진단의 두 칸을 그대로 읽는다 · 알람 = 호스트 칸', () async {
      pick();
      SurvivalFacts facts({required bool exact, required bool fgs}) =>
          SurvivalFacts(
            notificationsEnabled: false,
            exactAlarm: exact,
            batteryExempt: false,
            p0BypassDnd: false,
            fgsRunning: fgs,
            fgsStartDenied: 3,
          );
      SurvivalFacts now = facts(exact: false, fgs: true);
      final OperatorSurvivalProbe p = operatorSurvivalProbe(
        rt(),
        diagnose: () async => now,
        rearm: () async => true,
      );
      await p.start();
      expect(last()!.failureReasonCode, SurvivalProbeCodes.exactAlarmDenied);
      now = facts(exact: true, fgs: false);
      await p.start();
      expect(last()!.failureReasonCode, SurvivalProbeCodes.fgsStopped);
      expect(survivalAlarmItems(p), isEmpty);
      // 🔵 알림 권한(권장 o_05) · 배터리 예외(권장 o_06)는 이 단계의 잣대가 아니다.
      now = facts(exact: true, fgs: true);
      await p.start();
      expect(last()!.state, StepState.inProgress);
      final AlarmItem item = survivalAlarmItems(p).single;
      expect(item.tag, p.alarms.single.tag);
      expect(item.atUtc, p.alarms.single.atUtc);
    });
  });

  group('R305 o_03', () {
    Future<OnboardingStep> o3() async {
      final OnboardingStepsVm vm = await OperatorOnboardingRepository(rt())
          .watchStepList()
          .first;
      return vm.rows.singleWhere((OnboardingStep s) => s.stepId == 'o_03');
    }

    void keyOk() => progress().record('o_02', StepState.verified);

    test('🔴 앞 단계(모의 키) 전 = 막힘(사람 값이 있어도 판정 0)', () async {
      pick();
      human = _human();
      final OnboardingStep s = await o3();
      expect(s.state, StepState.notStarted);
      expect(s.gate!.state, GateState.block);
      expect(s.verificationLabel, isNull);
    });

    test('🔴 모의 키 통과 ∧ POT = 절세계좌 → 통과(ISA · 연금저축) · 저장 0', () async {
      pick();
      keyOk();
      for (final String alias in <String>['isa', 'pension']) {
        human = _human(pot: alias);
        final OnboardingStep s = await o3();
        expect(s.state, StepState.verified, reason: alias);
        expect(s.verificationLabel, '절세계좌 판정 1회 통과');
        expect(s.gate!.state, GateState.pass);
        expect(s.verifiedUntil, isNull);
        expect(s.failureText, isNull);
      }
      expect(progress().lastRecord('o_03'), isNull);
    });

    test('🔴 POT = 일반 계좌 → 실패(모의라고 통과시키지 않는다)', () async {
      pick();
      keyOk();
      human = _human(pot: 'general');
      final OnboardingStep s = await o3();
      expect(s.state, StepState.failed);
      expect(s.failureReasonCode, Saf309Codes.denyTaxableAccount);
      expect(s.failureText, contains('일반 계좌로 정해져 있어'));
    });

    test('🔴 계좌 유형을 모른다 → 실패(절세로 지어내지 않는다)', () async {
      pick();
      keyOk();
      human = _human(types: const <String, TaxAccountType>{});
      final OnboardingStep s = await o3();
      expect(s.state, StepState.failed);
      expect(s.failureReasonCode, Saf309Codes.denyUnverifiedFailClosed);
      expect(s.failureText, contains('유형을 확인하지 못해'));
    });

    test('🔴 사람 값을 못 읽었다 → 원천 없음 그대로(게이트 확인 불가)', () async {
      pick();
      keyOk();
      final OnboardingStep s = await o3();
      expect(s.state, StepState.notStarted);
      expect(s.gate!.state, GateState.unknown);
    });

    test('모의 키가 다시 실패하면 판정도 걷힌다(막힘)', () async {
      pick();
      keyOk();
      human = _human();
      expect((await o3()).state, StepState.verified);
      progress().record(
        'o_02',
        StepState.failed,
        failureReasonCode: 'CREDENTIAL_REJECTED',
      );
      final OnboardingStep s = await o3();
      expect(s.state, StepState.notStarted);
      expect(s.gate!.state, GateState.block);
    });

    test('투자 안내에서도 같은 판정(필수)', () async {
      pick(OperatingMode.advisory);
      keyOk();
      human = _human();
      expect((await o3()).state, StepState.verified);
    });
  });

  test(
    '🔴 R305 · R306 뒤 남은 필수 = o_08 · o_09 · o_10(다 하면 여기까지 온다 — 마무리 링크는 아직 없음)',
    () async {
      pick();
      human = _human();
      for (final String id in <String>['o_01', 'o_02', 'o_07', 'o_11']) {
        progress().record(id, StepState.verified);
      }
      final OnboardingStepsVm vm = await OperatorOnboardingRepository(rt())
          .watchStepList()
          .first;
      expect(
        vm.rows
            .where(
              (OnboardingStep s) =>
                  s.requirement == StepRequirement.required_ &&
                  s.state != StepState.verified,
            )
            .map((OnboardingStep s) => s.stepId)
            .toList(),
        <String>['o_08', 'o_09', 'o_10'],
      );
      expect(vm.finishDeepLink, isNull);
    },
  );

  test('🔴 R308 뒤 — o_08 · o_09 · o_10 이 VERIFIED 면 남은 필수 0 · 마무리 링크가 선다(미결 270 · 두 방식)', () async {
    for (final OperatingMode m in OperatingMode.values) {
      files.sim
        ..execute('DELETE FROM onboarding_progress')
        ..execute('DELETE FROM onboarding_choice');
      pick(m);
      human = _human();
      for (final String id in <String>[
        'o_01',
        'o_02',
        'o_07',
        'o_09',
        'o_10',
        'o_11',
      ]) {
        progress().record(id, StepState.verified);
      }
      // o_08 = 토큰 만료일이 기한(R308 · K455).
      progress().record(
        'o_08',
        StepState.verified,
        verifiedUntil: clock.nowUtc().add(const Duration(days: 90)),
      );
      final OnboardingStepsVm vm = await OperatorOnboardingRepository(rt())
          .watchStepList()
          .first;
      expect(
        vm.rows
            .where(
              (OnboardingStep s) =>
                  s.requirement == StepRequirement.required_ &&
                  s.state != StepState.verified,
            )
            .map((OnboardingStep s) => s.stepId),
        isEmpty,
        reason: '$m',
      );
      expect(vm.finishDeepLink, AppRoutes.onboardingFinish, reason: '$m');
    }
  });
}
