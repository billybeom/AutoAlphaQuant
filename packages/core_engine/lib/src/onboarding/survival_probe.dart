// o_11 Android 권한 실측 — 상시 알림(FGS) 5분 생존 · 정확 알람 1회의 판정(설계 13 §8 R306 · 01 §8 미결 270 ⓓ · 06 M1-11).
//
// 🔴 잰 값은 조립 앱이 준다(플랫폼 실측 · 알람) — 여기는 판정만(순수).
// 🔴 시작 = 정확 알람을 걸 수 있다 ∧ 상시 알림이 떠 있다 — 하나라도 아니면 재지 않고 실패(부정확 알람으로 «통과»를 짓지 않는다).
// 🔴 끝 = 같은 프로세스에서 · 예정 시각이 되어 · 건 알람이 울렸다 ∧ 그때도 정확 알람 가능 ∧ 상시 알림이 떠 있다.
//    프로세스가 바뀌었다(앱이 죽었다 살아났다) = 실패 — 알람이 다시 띄운 앱은 «5분 생존»이 아니다.
// 🔵 늦게 울린 정도의 허용치는 정본에 없다(잡별 지연 실측 = M1-11 · D11) — 여기서 짓지 않는다.

import 'package:domain_contracts/domain_contracts.dart' show StepState;

/// 실측 길이(앱 06 M1-11 «FGS 5분 생존»).
const Duration kSurvivalProbeLength = Duration(minutes: 5);

/// 실측 단계 id.
const String kSurvivalProbeStepId = 'o_11';

/// 실측 알람 꼬리표의 머리(잡 꼬리표 `잡@날` 과 겹치지 않는다 — 잡 이름에 `o_` 로 시작하는 것이 없다).
const String kSurvivalProbeTagPrefix = 'o_11@';

/// 실패 코드(단계 사전 `failureTexts` 의 키 · 엔진 안 글자).
abstract final class SurvivalProbeCodes {
  /// 정확 알람을 걸 수 없다.
  static const String exactAlarmDenied = 'EXACT_ALARM_DENIED';

  /// 상시 알림(FGS)이 떠 있지 않다.
  static const String fgsStopped = 'FGS_STOPPED';

  /// 재는 사이 앱 프로세스가 바뀌었다.
  static const String processRestarted = 'PROCESS_RESTARTED';

  /// 실측 값을 읽지 못했다.
  static const String unreadable = 'PROBE_UNREADABLE';

  /// 전부.
  static const Set<String> values = <String>{
    exactAlarmDenied,
    fgsStopped,
    processRestarted,
    unreadable,
  };
}

/// 실측 값(못 읽음 = null 로 넘긴다).
typedef SurvivalReading = ({bool exactAlarm, bool fgsRunning});

/// 🔴 시작 · 끝에 같은 잣대 — 문제 없으면 null.
String? survivalRejectOf(SurvivalReading? r) {
  if (r == null) return SurvivalProbeCodes.unreadable;
  if (!r.exactAlarm) return SurvivalProbeCodes.exactAlarmDenied;
  if (!r.fgsRunning) return SurvivalProbeCodes.fgsStopped;
  return null;
}

/// 🔴 잴 차례인가 — 처음 시작하기 · 방식 고름 ∧ 확정 전 ∧ 아직 통과 전.
bool survivalDue({
  required bool modePicked,
  required bool committed,
  required StepState? state,
}) => modePicked && !committed && state != StepState.verified;

/// 🔴 알람이 울렸다 → 판정(null = 아직 — 예정 시각 전에 온 깨어남).
({StepState state, String? code})? survivalResultOf({
  required DateTime dueAtUtc,
  required DateTime firedAtUtc,
  required SurvivalReading? reading,
}) {
  if (firedAtUtc.isBefore(dueAtUtc)) return null;
  final String? code = survivalRejectOf(reading);
  return code == null
      ? (state: StepState.verified, code: null)
      : (state: StepState.failed, code: code);
}
