// 실패한 회차를 그날 다시 할 알람(설계 13 §8 R430 · 01 §8 미결 576).
//
// 🔵 까닭 — 실패한 회차는 늦은 끝 안의 다음 깨어남에 다시 돈다(`wakeDecisions`). 그런데 09:10 주문 회차 뒤로 발주 상한 15:00 까지 정해진
//    깨어남이 없었다: 몇 초 끊긴 망 하나로 그날 주문이 통째로 다음 거래일로 밀렸고, 앱을 열어도(서비스가 이미 돌고 있으면) 명령만 당겼다.
// 🆕 미결 620(R451) — 09:10 에 계획조차 서지 않았으면 주문 회차는 «낼 것 없음 = 성공»이라 위 규칙에 걸리지 않는다 → 계획 잡의 실패를 그 계획을
//    낼 주문 회차의 몫으로 센다. 깨어난 엔진이 계획을 다시 세우고, 서면 주문 회차를 다시 돈다(`wake_plan.dart` `orderRoundToRedo`).
// 🔴 실패한 날에만 건다 — 시각 = 잡 표 `JobSpec.retryKst` · 성공하면 다음 재무장이 걷는다(늘 걸면 깨어남이 헛돈다 · 2분마다 다시 하면 실패
//    핑이 쏟아진다 — `command_pull.dart` 머리).
// 🔴 여기는 깨우기만 한다 — 무엇을 돌릴지는 깨어난 엔진이 `job_run` 으로 다시 정하고, 같은 주문을 두 번 내지 않는 것은 주문 경로 몫이다
//    (멱등키 · 앞 주문 잇기).

import 'package:domain_contracts/domain_contracts.dart' show TradeDate;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobCalendars,
        JobOccurrence,
        JobSpec,
        JobStatus,
        kJobTable,
        jobSpecOf,
        kstDateOf,
        kstTimeOfDay,
        occurrenceOn,
        retriesAfter;

import '../engine/engine_boot.dart' show EngineOnboardingIncomplete;
import '../engine/operator_engine.dart' show EngineWakeReport;
import '../engine/wake_plan.dart' show kPlanJob, kPlanOrderJob;
import 'android_ops.dart' show AlarmItem;

/// 마지막 깨어남을 보고 그날 다시 깨어날 알람을 정한다(프로세스에 하나 · 새 프로세스는 곧 깨어남 하나를 돌므로 따로 저장하지 않는다).
class WakeRetry {
  /// 만든다.
  WakeRetry(this._cals, {this._specs = kJobTable});

  final JobCalendars _cals;
  final List<JobSpec> _specs;

  /// 끝나지 않은 회차 — null = 모름(깨어남이 던졌거나 회차 판정까지 가지 못했다).
  List<JobOccurrence>? _failed = const <JobOccurrence>[];

  /// 깨어남 하나가 끝났다 — [r] 없음 = 끝까지 가지 못했다(던짐).
  void onWake(EngineWakeReport? r) {
    if (r != null && r.boot is EngineOnboardingIncomplete) {
      // 아직 시작하지 않은 앱 — 돌릴 회차가 없다.
      _failed = const <JobOccurrence>[];
      return;
    }
    final List<JobOccurrence>? ran = r?.plan?.runNow;
    _failed = ran == null
        ? null
        // 집합 — 계획과 주문 회차가 함께 실패해도 같은 시각에 두 번 깨우지 않는다.
        : <JobOccurrence>{
            for (int i = 0; i < ran.length; i++)
              if (r!.runs[i].status == JobStatus.failed) _toRedo(ran[i]),
          }.toList();
  }

  /// 다시 해야 할 회차 — 계획이 서지 않았으면 그 계획을 낼 그날의 주문 회차.
  JobOccurrence _toRedo(JobOccurrence o) => o.spec.job == kPlanJob
      ? occurrenceOn(jobSpecOf(kPlanOrderJob), o.fireDay, _cals)
      : o;

  /// [nowUtc] 뒤 다시 깨어날 알람(시각 순 · 없으면 빈 목록).
  List<AlarmItem> alarms(DateTime nowUtc) => <AlarmItem>[
    for (final JobOccurrence o in _failed ?? _dueNow(nowUtc))
      for (final DateTime t in retriesAfter(o, nowUtc))
        AlarmItem(tag: '$o#${_hhmm(t)}', atUtc: t),
  ];

  /// 모를 때 — 오늘 예정 시각이 지난 회차 가운데 다시 할 시각이 있는 것(이미 끝난 것이었다면 그 깨어남은 할 일 없이 끝난다).
  List<JobOccurrence> _dueNow(DateTime nowUtc) {
    final TradeDate today = kstDateOf(nowUtc);
    final List<JobOccurrence> out = <JobOccurrence>[];
    for (final JobSpec s in _specs) {
      if (s.retryKst.isEmpty || kstTimeOfDay(nowUtc) < s.kstTime) continue;
      try {
        out.add(occurrenceOn(s, today, _cals));
      } on ArgumentError {
        // 오늘은 발화 날이 아니다.
      } on StateError {
        // 달력이 끝났다 — 말하는 곳은 재무장이다(`alarmPlanFor`).
      }
    }
    return out;
  }

  static String _hhmm(DateTime utc) {
    final int m = kstTimeOfDay(utc).inMinutes;
    return '${m ~/ 60}'.padLeft(2, '0') + '${m % 60}'.padLeft(2, '0');
  }
}
