// 바깥 감시 체크 스펙 — 잡 표(kJobTable) → healthchecks 생성 꼴(설계 13 §8 R105 AJ5 · 04 §5-2 2축 접두).
//
// 🔴 잡 표의 주기 · 시각 · 유예만 쓴다(새 숫자 0) · cron 은 KST(tz `Asia/Seoul`) · 평일 공휴일도 발화한다(«휴장» 성공 핑).
// 🔴 `monthly_rebalance`(월말 다음 세션)는 공휴일에 따라 움직여 cron 으로 쓸 수 없다 — 스펙에서 뺀다
//    (근본안 = 평일 08:00 «할 일 없음» 핑 = SPEC v2.45 후보) · `engine_alive` 도 뺀다(⬜ 주기 숫자 · 핑 코드 없음).

import 'package:core_engine/core_engine.dart'
    show
        WatchdogCheckSpec,
        watchdogCheckName,
        watchdogCheckPrefix,
        watchdogCheckTitle;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, RunMode;

import 'job_labels.dart' show kJobWatchdogLabels;
import 'job_schedule.dart' show JobCadence, JobSpec, kJobTable;

/// 감시 스펙에서 뺀 잡 → 까닭(R105 AJ5).
const Map<String, String> kWatchdogSpecExcluded = <String, String>{
  'monthly_rebalance': '월말 다음 KR 세션은 공휴일에 따라 움직여 cron 으로 쓸 수 없다 — 평일 08:00 «할 일 없음» 핑 안 = SPEC v2.45 후보',
};

/// 🆕 R457(01 §8 미결 663 ㉮ · 설계 13 §8 R106 AK8 «커밋 직후 새 접두 첫 핑») — 실전 확정 직후 첫 성공 핑으로 켜는 체크의 잡.
///
/// 🔴 한 번 받은 체크는 다음 예정 시각 + 유예를 넘기면 바깥이 down 으로 알린다 → **확정 뒤 첫 예정 시각부터 예정마다 빠짐없이 핑이 가는
///    잡만** 넣는다. 여기 여덟은 KST 평일(`us_data` = 화~토)마다 깨어나 잡 규약(`runJob`)이 시작 · 끝 핑을 보낸다 — 휴장 = «휴장» 성공 핑 ·
///    관찰(dryRun) 중과 실제 주문을 켜기 전에도 돈다 · 모드 가드 · 본체 실패도 실패 핑이다(조용히 빠지는 길 0). 회차 하한 = 실전 커밋
///    시각이고 첫 핑은 그 뒤에 가므로, 바깥이 처음 기다리는 예정 시각은 언제나 엔진도 돌리는 회차다.
/// 🔴 감시 스펙에 잡이 늘어도 여기에 저절로 들어오지 않는다(안 넣은 체크 = 지금까지처럼 제 잡이 처음 돌 때 켜진다) — 위 조건을 확인한
///    뒤에만 넣는다(스펙과 어긋나면 시험이 멈춰 세운다). 월 1회 잡은 스펙에 없다([kWatchdogSpecExcluded]).
const Set<String> kFirstPingJobs = <String>{
  'daily_reconcile',
  'kr_order',
  'kr_order_close',
  'daily_data',
  'daily_signal',
  'equity_snapshot',
  'seasonal_a',
  'us_data',
};

/// 🆕 R457(미결 663 ㉮) — [run] × [op] 축에서 첫 핑을 보낼 «잡 → 체크 이름»(잡 표 순 · [kFirstPingJobs] 만 · 감시 스펙에 있는 잡만).
Map<String, String> firstPingChecksFor(RunMode run, OperatingMode op) =>
    <String, String>{
      for (final JobSpec s in kJobTable)
        if (s.cadence != JobCadence.krAfterMonthEnd &&
            kFirstPingJobs.contains(s.job))
          s.job: watchdogCheckName(run, op, s.job),
    };

/// 잡 줄의 cron(KST · 분 시 * * 요일) — 월말 다음 세션 = [ArgumentError].
String watchdogCronOf(JobSpec s) {
  final int h = s.kstTime.inHours;
  final int m = s.kstTime.inMinutes % 60;
  final String days = switch (s.cadence) {
    JobCadence.krWeekday => '1-5',
    JobCadence.usNextKstDay => '2-6',
    JobCadence.krAfterMonthEnd => throw ArgumentError.value(
      s.job,
      'job',
      kWatchdogSpecExcluded[s.job] ?? 'cron 으로 쓸 수 없는 주기',
    ),
  };
  return '$m $h * * $days';
}

/// [run] × [op] 축의 감시 체크 스펙(잡 표 순 · 뺀 잡 제외) — [graceOverride] = 잡 → 유예(02 §4 `operations.watchdog_grace_minutes`).
List<WatchdogCheckSpec> watchdogCheckSpecsFor(
  RunMode run,
  OperatingMode op, {
  Map<String, Duration> graceOverride = const <String, Duration>{},
}) => <WatchdogCheckSpec>[
  for (final JobSpec s in kJobTable)
    if (s.cadence != JobCadence.krAfterMonthEnd)
      WatchdogCheckSpec(
        slug: watchdogCheckName(run, op, s.job),
        grace: graceOverride[s.job] ?? s.grace,
        cron: watchdogCronOf(s),
        tags: watchdogCheckPrefix(run, op).split('-'),
        // 🆕 R454 — 알림에 나오는 이름 = 감시 보드와 같은 이름표.
        name: watchdogCheckTitle(run, op, kJobWatchdogLabels[s.job] ?? s.job),
      ),
];
