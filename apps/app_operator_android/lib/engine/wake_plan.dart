// 깨어남 → 회차 판정 조립(E11p3a · 설계 e11p-map Q5 · 정본 = R43 B5 `wakeDecisions` · R73 K5 `ranOccurrences`).
//
// 🔴 판정은 엔진이 한다(`wakeDecisions`). 여기는 입력만 모은다:
//    · 볼 구간 = 지금 − 14일 ~ 지금(가장 긴 연휴 + 여유 · 판정만 하니 값싸다).
//    · 이미 돈 회차 = `job_run` 의 «돈» 세션(SUCCESS · LATE · HOLIDAY) — **기준점을 따로 저장하지 않는다**(job_run 이 정본).
// 🔴 runNow 만 돌린다(예정 차례). missed = 늦은 끝을 지났다 → 돌리지 않는다(재개 X2 몫).
//    실패한 회차는 «돈» 이 아니므로 늦은 끝 안이면 다음 깨어남에 다시 돈다(엔진 규칙 그대로).
// 🔴 앱에 든 거래일 달력이 끝나 다음 회차를 못 정한 잡이 있어도 나머지 회차는 돈다(미결 485 ⓑ · 설계 13 §8 R386) — 그 잡은 `unplanned`.

import 'package:domain_contracts/domain_contracts.dart' show TradeDate;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobCalendars,
        JobOccurrence,
        JobSpec,
        WakeAction,
        WakeDecision,
        kJobTable,
        kstDateOf,
        ranOccurrences,
        wakeDecisions;

/// 볼 구간(설계 Q5).
const Duration kWakeLookback = Duration(days: 14);

/// [job] 의 «돈» 세션일 — [from] 이상(`SqliteJobRunLog.doneSessions`).
typedef DoneSessions = List<TradeDate> Function(String job, TradeDate from);

/// 깨어남 한 번의 계획.
class WakePlan {
  /// 만든다.
  const WakePlan({
    required this.runNow,
    required this.missed,
    required this.done,
    this.unplanned = const <String>[],
  });

  /// 지금 돌릴 회차(예정 차례).
  final List<JobOccurrence> runNow;

  /// 늦은 끝을 지난 회차(돌리지 않는다).
  final List<JobOccurrence> missed;

  /// 이미 돈 회차 수.
  final int done;

  /// 🆕 미결 485 ⓑ(R386) — 앱에 든 달력이 끝나 **다음** 회차를 정하지 못한 잡(잡 표 차례) · 이미 온 회차는 위 셋에 그대로 있다.
  /// 말하는 곳은 재무장이다(같은 판정 = `alarmPlanFor` → 상시 알림 · 감시 보드 · R380) — 여기서 따로 알리지 않는다.
  final List<String> unplanned;
}

/// 🔴 깨어났을 때 할 일 — 엔진 판정(`wakeDecisions`)을 셋으로 나눈다.
WakePlan planWake({
  required DateTime nowUtc,
  required JobCalendars cals,
  required DoneSessions doneSessions,
  List<JobSpec> specs = kJobTable,
  Duration lookback = kWakeLookback,
  DateTime? notBeforeUtc,
}) {
  // 🆕 E11p3b-3(R93) — 모드가 생기기 전 회차는 보지 않는다(하한 = 이 파일 모드 시작 · 없으면 볼 구간 그대로).
  final DateTime window = nowUtc.subtract(lookback);
  final DateTime since = notBeforeUtc != null && notBeforeUtc.isAfter(window)
      ? notBeforeUtc
      : window;
  // 세션일은 발화 날보다 앞설 수 있다(US = 앞 날 · 월말 잡 = 월말) → 한 구간 더 앞에서부터 읽는다.
  final TradeDate from = kstDateOf(since.subtract(lookback));
  final Set<JobOccurrence> ran = ranOccurrences(
    cals: cals,
    doneSessionsByJob: <String, Iterable<TradeDate>>{
      for (final JobSpec s in specs) s.job: doneSessions(s.job, from),
    },
  );
  final List<JobOccurrence> runNow = <JobOccurrence>[];
  final List<JobOccurrence> missed = <JobOccurrence>[];
  int done = 0;
  final List<String> unplanned = <String>[];
  for (final WakeDecision d in wakeDecisions(
    specs: specs,
    cals: cals,
    sinceUtc: since,
    nowUtc: nowUtc,
    ran: ran,
    onUnplannable: unplanned.add,
  )) {
    switch (d.action) {
      case WakeAction.runNow:
        runNow.add(d.occurrence);
      case WakeAction.missed:
        missed.add(d.occurrence);
      case WakeAction.done:
        done++;
    }
  }
  return WakePlan(
    runNow: runNow,
    missed: missed,
    done: done,
    unplanned: unplanned,
  );
}
