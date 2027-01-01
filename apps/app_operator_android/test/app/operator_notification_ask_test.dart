// 🆕 R501(01 §8 미결 769) — 처음 설정의 알림 권한 단계(o_05) — 여는 것이 묻는 것이다. 실 SQLite(sim 파일) · 플랫폼 = 흉내.
//
// 🔴 잡는 것: 묻는 곳이 앱에 하나도 없어 알림이 꺼진 채 안내를 놓친다 · 열 때마다 되묻는다 · 거절해도 화면이 아무 말도 안 한다.

import 'dart:async';

import 'package:app_operator_android/app/operator_onboarding.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/android_ops.dart'
    show PermissionRequestOutcome;
import 'package:data_sync/data_sync.dart'
    show SqliteOnboardingProgressStore, SqliteOnboardingStore;
import 'package:domain_contracts/domain_contracts.dart'
    show
        OnboardingStep,
        OnboardingStepDetailVm,
        OnboardingStepsVm,
        OperatingMode,
        StepState;
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

const String _off = '알림 권한이 꺼져 있습니다. 휴대폰 설정에서 켠 뒤 다시 확인하세요.';

/// 앱이 앞으로 오는 신호 흉내.
class _Front {
  final Set<void Function()> _on = <void Function()>{};

  int get listening => _on.length;

  void Function() listen(void Function() onFront) {
    _on.add(onFront);
    return () => _on.remove(onFront);
  }

  void come() {
    for (final void Function() f in _on.toList()) {
      f();
    }
  }
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Front front;
  late bool? enabled;
  late PermissionRequestOutcome outcome;
  late int asked;
  late OperatorRuntime rt;

  setUp(() {
    clock = FakeClock(kst(2027, 1, 4, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    front = _Front();
    enabled = false;
    outcome = PermissionRequestOutcome.requested;
    asked = 0;
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      onboardingProbe: () async => enabled == null
          ? null
          : OnboardingProbe(
              notificationsEnabled: enabled!,
              batteryExempt: false,
            ),
      askNotifications: () async {
        asked++;
        return outcome;
      },
      foreground: front.listen,
    );
  });
  tearDown(() => files.close());

  void pick([OperatingMode mode = OperatingMode.advisory]) =>
      SqliteOnboardingStore(files.sim, clock: clock).selectOperatingMode(mode);

  SqliteOnboardingProgressStore progress() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);

  Future<void> until(bool Function() ok) async {
    final Stopwatch w = Stopwatch()..start();
    while (!ok() && w.elapsed < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// 아무 일도 없어야 하는 자리 — 늦게 오는 것까지 기다린다.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 80));

  /// 단계 화면을 연다(새 저장소 = 앱을 다시 켠 것과 같다) → 받은 화면 · 닫기.
  (List<OnboardingStepDetailVm>, Future<void> Function()) open([
    String stepId = 'o_05',
  ]) {
    final List<OnboardingStepDetailVm> got = <OnboardingStepDetailVm>[];
    final StreamSubscription<OnboardingStepDetailVm> sub =
        OperatorOnboardingRepository(rt).watchStep(stepId).listen(got.add);
    addTearDown(sub.cancel);
    return (got, sub.cancel);
  }

  for (final OperatingMode mode in OperatingMode.values) {
    test('🔴 열면 한 번 묻는다 · 꺼져 있으면 그 화면과 목록이 말한다(${mode.name})', () async {
      pick(mode);
      final (List<OnboardingStepDetailVm> got, _) = open();
      await until(() => got.isNotEmpty && got.last.howText != null);
      expect(asked, 1);
      expect(got.last.step!.state, StepState.failed);
      expect(got.last.howText, _off);
      final OnboardingStepsVm list = await OperatorOnboardingRepository(rt)
          .watchStepList()
          .firstWhere(
            (OnboardingStepsVm v) => v.rows.any(
              (OnboardingStep s) => s.stepId == 'o_05' && s.failureText != null,
            ),
          );
      expect(
        list.rows
            .singleWhere((OnboardingStep s) => s.stepId == 'o_05')
            .failureText,
        _off,
      );
    });
  }

  test('🔴 두 번 묻지 않는다 — 다시 열어도(앱을 다시 켜도) 글만 남는다', () async {
    pick();
    final (List<OnboardingStepDetailVm> first, Future<void> Function() close) =
        open();
    await until(() => first.isNotEmpty && first.last.howText != null);
    await close();
    final (List<OnboardingStepDetailVm> again, _) = open();
    await until(() => again.isNotEmpty && again.last.howText != null);
    await settle();
    expect(asked, 1);
    expect(again.last.howText, _off);
  });

  test('🔴 허용하고 돌아오면 바로 «끝» 이 된다(1분 주기를 기다리지 않는다) · 나중에 끄면 다시 말한다', () async {
    pick();
    final (List<OnboardingStepDetailVm> got, Future<void> Function() close) =
        open();
    await until(() => got.isNotEmpty && got.last.howText != null);
    enabled = true;
    front.come();
    await until(() => got.last.step!.state == StepState.verified);
    expect(got.last.step!.state, StepState.verified);
    expect(got.last.howText, isNull);
    enabled = false;
    front.come();
    await until(() => got.last.howText != null);
    expect(got.last.howText, _off);
    expect(asked, 1);
    await close();
    expect(front.listening, 0);
  });

  test('이미 켜져 있으면 묻지 않는다 · 기록도 없다', () async {
    pick();
    enabled = true;
    final (List<OnboardingStepDetailVm> got, _) = open();
    await until(
      () => got.isNotEmpty && got.last.step!.state == StepState.verified,
    );
    await settle();
    expect(got.last.step!.state, StepState.verified);
    expect(asked, 0);
    expect(progress().lastRecord('o_05'), isNull);
  });

  test('🔴 켜졌는지 모르면(실측 못 읽음) 묻지 않는다', () async {
    pick();
    enabled = null;
    open();
    await settle();
    expect(asked, 0);
    expect(progress().lastRecord('o_05'), isNull);
  });

  test('다른 단계 · 단계 목록을 여는 것으로는 묻지 않는다', () async {
    pick();
    open('o_06');
    final StreamSubscription<OnboardingStepsVm> list =
        OperatorOnboardingRepository(rt).watchStepList().listen((_) {});
    addTearDown(list.cancel);
    await settle();
    expect(asked, 0);
  });

  test('방식을 고르기 전 · 처음 설정이 끝난 뒤에는 묻지 않는다', () async {
    open();
    await settle();
    expect(asked, 0);
    pick();
    files.sim.execute(
      'UPDATE onboarding_choice SET committed_at = ? WHERE id = 1',
      <Object?>[clock.nowUtc().toIso8601String()],
    );
    open();
    await settle();
    expect(asked, 0);
  });

  test('🔴 물어볼 화면이 없었으면(NO_ACTIVITY) 물은 것으로 치지 않는다', () async {
    pick();
    outcome = PermissionRequestOutcome.noActivity;
    final (_, Future<void> Function() close) = open();
    await until(() => asked == 1);
    await settle();
    expect(progress().lastRecord('o_05'), isNull);
    await close();
    outcome = PermissionRequestOutcome.requested;
    final (List<OnboardingStepDetailVm> got, _) = open();
    await until(() => got.isNotEmpty && got.last.howText != null);
    expect(asked, 2);
    expect(got.last.howText, _off);
  });

  test('🔴 물을 수 없는 폰(UNSUPPORTED)도 꺼져 있다고 말한다', () async {
    pick();
    outcome = PermissionRequestOutcome.unsupported;
    final (List<OnboardingStepDetailVm> got, _) = open();
    await until(() => got.isNotEmpty && got.last.howText != null);
    expect(got.last.howText, _off);
  });

  test('묻는 창구가 던져도 화면은 선다', () async {
    pick();
    final OperatorRuntime broken = OperatorRuntime(
      files: files,
      clock: clock,
      onboardingProbe: () async => const OnboardingProbe(
        notificationsEnabled: false,
        batteryExempt: false,
      ),
      askNotifications: () async => throw StateError('채널'),
    );
    final List<OnboardingStepDetailVm> got = <OnboardingStepDetailVm>[];
    final StreamSubscription<OnboardingStepDetailVm> sub =
        OperatorOnboardingRepository(broken).watchStep('o_05').listen(got.add);
    addTearDown(sub.cancel);
    await until(() => got.isNotEmpty);
    await settle();
    expect(got.last.step!.state, StepState.notStarted);
    expect(progress().lastRecord('o_05'), isNull);
  });
}
