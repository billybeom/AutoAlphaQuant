// 깨어남 → 회차 판정 조립(E11p3a · 설계 e11p-map Q5 · 정본 = R43 B5 `wakeDecisions` · R73 K5 `ranOccurrences`).
//
// 🔴 판정은 엔진이 한다(`wakeDecisions`). 여기는 입력만 모은다:
//    · 볼 구간 = 지금 − 14일 ~ 지금(가장 긴 연휴 + 여유 · 판정만 하니 값싸다).
//    · 이미 돈 회차 = `job_run` 의 «돈» 세션(SUCCESS · LATE · HOLIDAY) — **기준점을 따로 저장하지 않는다**(job_run 이 정본).
// 🔴 runNow 만 돌린다(예정 차례). missed = 늦은 끝을 지났다 → 돌리지 않는다(재개 X2 몫).
//    실패한 회차는 «돈» 이 아니므로 늦은 끝 안이면 다음 깨어남에 다시 돈다(엔진 규칙 그대로).
// 🆕 미결 620(설계 13 §8 R451) — 09:10 에 계획이 서지 않은 채 끝난 주문 회차는 «낼 것 없음 = 성공»으로 적힌다. 그 뒤에 계획이 서면 그 회차를
//    한 번 더 돈다([orderRoundToRedo] · 깨우는 것은 `platform/wake_retry.dart`).
// 🆕 R471(01 §8 미결 676) — 그 잡이 도는 날이 아닌 `job_run` 줄은 «돈 회차»에서 빼고 `stray` 로 돌려준다(그 한 줄이 최대 28일 동안 모든 깨어남을
//    멈추지 않게 · 알리는 곳 = `operator_engine.dart`) · 앞 잡이 오래 걸려 늦은 끝을 넘긴 회차는 돌리지 않고 `missed` 로 옮긴다([WakePlan.withLate]).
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
        occurrencesBetween,
        ranOccurrences,
        wakeDecisions;

/// 그날 낼 주문을 정하는 잡(월말 다음 첫 거래일 08:00).
const String kPlanJob = 'monthly_rebalance';

/// 그 계획을 내는 잡(09:10).
const String kPlanOrderJob = 'kr_order';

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
    this.stray = const <(String, TradeDate)>[],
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

  /// 🆕 R471(I2-N2) — 그 잡이 도는 날이 아닌데 «돌았다»고 적힌 (잡 · 세션일) 줄 — 판정에서 뺐다.
  final List<(String, TradeDate)> stray;

  /// 🆕 미결 620 — [o] 를 맨 뒤에 더 돌린 계획(돌린 회차 결과와 차례를 맞춘다).
  WakePlan withRun(JobOccurrence o) => WakePlan(
    runNow: <JobOccurrence>[...runNow, o],
    missed: missed,
    done: done,
    unplanned: unplanned,
    stray: stray,
  );

  /// 🆕 R471(I2-N3) — 앞 잡을 돌리는 사이 늦은 끝을 넘긴 [o] 를 «놓침»으로 옮긴 계획.
  WakePlan withLate(JobOccurrence o) => WakePlan(
    runNow: <JobOccurrence>[
      for (final JobOccurrence r in runNow)
        if (r != o) r,
    ],
    missed: <JobOccurrence>[...missed, o],
    done: done,
    unplanned: unplanned,
    stray: stray,
  );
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
  final List<(String, TradeDate)> stray = <(String, TradeDate)>[];
  final Set<JobOccurrence> ran = ranOccurrences(
    cals: cals,
    onStray: (String job, TradeDate session) => stray.add((job, session)),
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
    stray: stray,
  );
}

/// 🆕 미결 620(R451) — 오늘 계획이 서기 **전에** 끝난 주문 회차(없으면 null) — 이 깨어남의 회차를 다 돌린 뒤에 묻는다.
///
/// 🔴 근거는 `job_run` 하나다([lastDoneOrder] = 그 잡 · 세션이 마지막으로 돈 기록이 적힌 차례) — 계획은 섰는데 주문 앞에서 앱이 죽어도 다음
/// 깨어남이 이어 간다. 평소에는 계획(08:00)이 주문(09:10)보다 먼저 적히므로 언제나 null 이다.
/// 🔴 발주 상한(늦은 끝 15:00)부터는 null — 그날 못 낸 계획은 다음 거래일에 재개가 맡는다.
JobOccurrence? orderRoundToRedo({
  required DateTime nowUtc,
  required JobCalendars cals,
  required int? Function(String job, TradeDate session) lastDoneOrder,
  List<JobSpec> specs = kJobTable,
}) {
  JobOccurrence? todayOf(String job) {
    for (final JobSpec s in specs.where((JobSpec s) => s.job == job)) {
      for (final JobOccurrence o in occurrencesBetween(
        s,
        cals,
        nowUtc.subtract(const Duration(days: 1)),
        nowUtc,
        // 달력 끝을 말하는 곳은 재무장이다(`WakePlan.unplanned`).
        onUnplannable: () {},
      )) {
        if (o.fireDay == kstDateOf(nowUtc)) return o;
      }
    }
    return null;
  }

  final JobOccurrence? plan = todayOf(kPlanJob);
  final JobOccurrence? order = todayOf(kPlanOrderJob);
  if (plan == null || order == null || !nowUtc.isBefore(order.lateUntilUtc)) {
    return null;
  }
  final int? planned = lastDoneOrder(plan.spec.job, plan.sessionDay);
  final int? ordered = lastDoneOrder(order.spec.job, order.sessionDay);
  return planned != null && ordered != null && ordered < planned ? order : null;
}
