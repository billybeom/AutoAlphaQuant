// R306 — o_11 상시 알림 5분 생존 · 정확 알람 1회의 판정(설계 13 §8 R306 · 01 §8 미결 270 ⓓ).

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' show StepState;
import 'package:test/test.dart';

const SurvivalReading _ok = (exactAlarm: true, fgsRunning: true);
const SurvivalReading _noExact = (exactAlarm: false, fgsRunning: true);
const SurvivalReading _noFgs = (exactAlarm: true, fgsRunning: false);

void main() {
  final DateTime due = DateTime.utc(2026, 12, 8, 0, 5);

  test('실측 길이 = 5분 · 단계 = o_11 · 알람 꼬리표 머리가 단계를 말한다', () {
    expect(kSurvivalProbeLength, const Duration(minutes: 5));
    expect(kSurvivalProbeStepId, 'o_11');
    expect(kSurvivalProbeTagPrefix, 'o_11@');
    expect(onboardingStepIds, contains(kSurvivalProbeStepId));
  });

  test('🔴 시작 잣대 — 둘 다 좋아야 null · 못 읽음 · 정확 알람 · 상시 알림 차례', () {
    expect(survivalRejectOf(_ok), isNull);
    expect(survivalRejectOf(null), SurvivalProbeCodes.unreadable);
    expect(survivalRejectOf(_noExact), SurvivalProbeCodes.exactAlarmDenied);
    expect(survivalRejectOf(_noFgs), SurvivalProbeCodes.fgsStopped);
    expect(
      survivalRejectOf((exactAlarm: false, fgsRunning: false)),
      SurvivalProbeCodes.exactAlarmDenied,
    );
  });

  test('🔴 차례 — 방식 고름 ∧ 확정 전 ∧ 통과 전', () {
    bool due({bool picked = true, bool committed = false, StepState? state}) =>
        survivalDue(modePicked: picked, committed: committed, state: state);
    expect(due(), isTrue);
    expect(due(state: StepState.notStarted), isTrue);
    expect(due(state: StepState.inProgress), isTrue);
    expect(due(state: StepState.failed), isTrue);
    expect(due(state: StepState.verified), isFalse);
    expect(due(picked: false), isFalse);
    expect(due(committed: true), isFalse);
  });

  group('🔴 알람이 울렸다', () {
    ({StepState state, String? code})? at(
      DateTime fired,
      SurvivalReading? reading,
    ) => survivalResultOf(dueAtUtc: due, firedAtUtc: fired, reading: reading);

    test('예정 시각 전 = 아직(null) · 값이 나빠도', () {
      final DateTime early = due.subtract(const Duration(milliseconds: 1));
      expect(at(early, _ok), isNull);
      expect(at(early, _noFgs), isNull);
    });

    test('예정 시각 정각 · 뒤 = 통과(코드 0)', () {
      for (final DateTime t in <DateTime>[
        due,
        due.add(const Duration(seconds: 40)),
      ]) {
        expect(at(t, _ok), (state: StepState.verified, code: null));
      }
    });

    test('그때 상시 알림이 없다 · 정확 알람이 꺼졌다 · 못 읽음 = 실패(코드)', () {
      expect(at(due, _noFgs), (
        state: StepState.failed,
        code: SurvivalProbeCodes.fgsStopped,
      ));
      expect(at(due, _noExact), (
        state: StepState.failed,
        code: SurvivalProbeCodes.exactAlarmDenied,
      ));
      expect(at(due, null), (
        state: StepState.failed,
        code: SurvivalProbeCodes.unreadable,
      ));
    });
  });
}
