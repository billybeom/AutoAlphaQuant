// 다음 알람의 탈 — 상시 알림 · 감시 보드가 같은 말을 하게 하는 값과 보드 행(미결 449 ⓐⓑ · 설계 13 §8 R380 · 01 §65).
//
// 🔴 까닭 둘을 가른다 — 할 일이 다르다: ⓐ 거는 일이 실패(앱을 열면 다시 건다) · ⓑ 다음 시각을 정하지 못한 작업(앱에 든 거래일 달력이
//    끝났다 = 앱 새 판). 글자 = 계약 `EngineWakeText` 한 벌.
// 🔴 은퇴한 폰의 빈 알람 목록은 탈이 아니다 — 부르는 쪽(엔진 호스트)이 «없음»을 넘긴다.
// 🔴 보드 행의 꼴은 계약 `WatchdogCheck` 그대로다(칸 0) — 행이 더 실릴 뿐이고 바깥 대조 · 핑과는 상관없다.

import 'package:domain_contracts/domain_contracts.dart'
    show EngineWakeText, UiLevel, WatchdogCheck;

import 'job_schedule.dart' show JobSpec, kJobTable;
import 'watchdog_rows.dart' show kJobWatchdogLabels;

/// 다음 알람의 탈.
class AlarmTrouble {
  /// 만든다.
  const AlarmTrouble({this.notSet = false, this.unplanned = const <String>[]});

  /// 탈 없음.
  static const AlarmTrouble none = AlarmTrouble();

  /// 마지막으로 거는 일이 실패했다(OS 채널이 던졌다) — 알람이 하나도 없거나 일부만 있을 수 있다.
  final bool notSet;

  /// 다음 시각을 정하지 못한 작업(잡 이름).
  final List<String> unplanned;

  /// 말할 것이 있나.
  bool get any => notSet || unplanned.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is AlarmTrouble &&
      other.notSet == notSet &&
      other.unplanned.join('\n') == unplanned.join('\n');

  @override
  int get hashCode => Object.hash(notSet, unplanned.join('\n'));

  @override
  String toString() => 'AlarmTrouble(notSet: $notSet, unplanned: $unplanned)';
}

/// 보드 이름표.
const String _label = '다음 알람';

/// [t] → 감시 보드 행(없음 = 0 · 까닭마다 한 행).
///
/// 🔴 등급 = 조치(ACT) — 상시 알림과 같다. 🔴 작업 이름 = 잡 표 순 · 겹침 0 · 이름표에 없는 작업도 빼지 않는다(영문 그대로).
List<WatchdogCheck> alarmBoardRowsFor(AlarmTrouble t) {
  final Set<String> left = t.unplanned.toSet();
  final List<String> names = <String>[
    for (final JobSpec s in kJobTable)
      if (left.remove(s.job)) kJobWatchdogLabels[s.job] ?? s.job,
    // 위에서 못 찾은 것만 남았다(리스트는 차례대로 채워진다).
    ...left,
  ];
  return <WatchdogCheck>[
    if (t.notSet)
      const WatchdogCheck(
        checkId: 'wd_alarm_not_set',
        label: _label,
        stateCode: 'ALARM_NOT_SET',
        stateLabel: EngineWakeText.alarmNotSet,
        level: UiLevel.act,
        lastPingText: EngineWakeText.alarmNotSetMeaning,
        graceText: EngineWakeText.alarmNotSetTodo,
      ),
    if (names.isNotEmpty)
      WatchdogCheck(
        checkId: 'wd_alarm_unplanned',
        label: _label,
        stateCode: 'ALARM_UNPLANNED',
        stateLabel: EngineWakeText.alarmNotSet,
        level: UiLevel.act,
        lastPingText: '${EngineWakeText.alarmUnplanned}: ${names.join(' · ')}',
        graceText: EngineWakeText.alarmUnplannedTodo,
      ),
  ];
}
