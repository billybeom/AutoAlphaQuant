// E11p3a 깨어남 → 회차 판정 조립 시험(설계 e11p-map Q5).

import 'package:app_operator_android/engine/wake_plan.dart';
import 'package:domain_contracts/domain_contracts.dart' show TradeDate;
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show JobCalendars, JobOccurrence, JobSpec, kJobTable, kstDateOf;

import 'support.dart';

/// 2026-12-01(화) 08:30 KST — 월말 다음 첫 세션 · 월말 잡(세션 = 11-30) · us_data(세션 = 11-30) 늦은 끝 안.
final DateTime _now = kst(2026, 12, 1, 8, 30);

JobOccurrence? _find(List<JobOccurrence> xs, String job, String session) {
  for (final JobOccurrence o in xs) {
    if (o.spec.job == job && o.sessionDay.yyyyMmDd == session) return o;
  }
  return null;
}

void main() {
  final JobCalendars cals = calendars();

  test('돈 회차가 없으면 늦은 끝 안 = runNow · 지난 것 = missed', () {
    final WakePlan p = planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) => const <TradeDate>[],
    );
    expect(_find(p.runNow, 'monthly_rebalance', '2026-11-30'), isNotNull);
    expect(_find(p.runNow, 'us_data', '2026-11-30'), isNotNull);
    expect(_find(p.missed, 'equity_snapshot', '2026-11-30'), isNotNull);
    expect(_find(p.runNow, 'equity_snapshot', '2026-11-30'), isNull);
    expect(p.done, 0);
    // kr_order(09:10)는 아직 예정 전 — 계획에 없다.
    expect(_find(p.runNow, 'kr_order', '2026-12-01'), isNull);
  });

  test('🔴 «돈» 세션은 세션일 기준 — 월말 잡 · us_data(세션 ≠ 발화 날)도 done', () {
    final WakePlan p = planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) => switch (job) {
        'monthly_rebalance' ||
        'us_data' => <TradeDate>[const TradeDate('2026-11-30')],
        _ => const <TradeDate>[],
      },
    );
    expect(_find(p.runNow, 'monthly_rebalance', '2026-11-30'), isNull);
    expect(_find(p.runNow, 'us_data', '2026-11-30'), isNull);
    expect(p.done, 2);
  });

  test('🔴 읽기 시작 = 볼 구간보다 한 구간 앞(세션일이 발화 날보다 앞선다) · 잡 표 전부를 묻는다', () {
    final Map<String, TradeDate> asked = <String, TradeDate>{};
    planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) {
        asked[job] = from;
        return const <TradeDate>[];
      },
    );
    expect(asked.keys.toSet(), kJobTable.map((s) => s.job).toSet());
    for (final TradeDate f in asked.values) {
      expect(f, kstDateOf(_now.subtract(kWakeLookback * 2)));
    }
  });

  test('runNow = 예정 차례(같은 시각 = 잡 이름 차례)', () {
    final WakePlan p = planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) => const <TradeDate>[],
    );
    expect(p.runNow.length, greaterThan(2));
    for (int i = 1; i < p.runNow.length; i++) {
      final JobOccurrence a = p.runNow[i - 1];
      final JobOccurrence b = p.runNow[i];
      expect(
        a.scheduledUtc.isBefore(b.scheduledUtc) ||
            (a.scheduledUtc == b.scheduledUtc &&
                a.spec.job.compareTo(b.spec.job) <= 0),
        true,
        reason: '${a.spec.job}@${a.scheduledUtc} → ${b.spec.job}',
      );
    }
  });

  test('볼 구간 밖(15일 전) 회차는 계획에 없다', () {
    final WakePlan p = planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) => const <TradeDate>[],
    );
    final DateTime edge = _now.subtract(kWakeLookback);
    for (final JobOccurrence o in <JobOccurrence>[...p.runNow, ...p.missed]) {
      expect(o.scheduledUtc.isBefore(edge), false, reason: o.spec.job);
    }
  });

  test('🔴 하한(모드 시작) 앞 회차는 계획에 없다 · 하한이 볼 구간보다 앞이면 볼 구간 그대로', () {
    // 12-01 08:10 에 모드 시작 → 그 앞 회차(11-30 의 잡 · 12-01 07:00 대사 · 07:30 us_data · 08:00 계절 · 월말)는 없다.
    final DateTime start = kst(2026, 12, 1, 8, 10);
    final WakePlan p = planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) => const <TradeDate>[],
      notBeforeUtc: start,
    );
    for (final JobOccurrence o in <JobOccurrence>[...p.runNow, ...p.missed]) {
      expect(o.scheduledUtc.isBefore(start), false, reason: o.spec.job);
    }
    expect(_find(p.runNow, 'monthly_rebalance', '2026-11-30'), isNull);
    final WakePlan old = planWake(
      nowUtc: _now,
      cals: cals,
      doneSessions: (String job, TradeDate from) => const <TradeDate>[],
      notBeforeUtc: _now.subtract(const Duration(days: 60)),
    );
    expect(_find(old.runNow, 'monthly_rebalance', '2026-11-30'), isNotNull);
    final DateTime edge = _now.subtract(kWakeLookback);
    for (final JobOccurrence o in <JobOccurrence>[
      ...old.runNow,
      ...old.missed,
    ]) {
      expect(o.scheduledUtc.isBefore(edge), false, reason: o.spec.job);
    }
  });

  test(
    '🔴 달력이 끝나 월말 계획의 다음 회차를 못 정해도 깨어남 계획은 선다 — 못 정한 잡은 따로 돌려준다(미결 485)',
    () {
      // 2026-12-31 에서 끝나는 달력 · 12-02(수) 09:11 — 대사는 늦은 끝(09:05)을 지났고 주문은 지금이다.
      final JobCalendars short = calendarsUntil('2026-12-31');
      WakePlan at(DateTime now) => planWake(
        nowUtc: now,
        cals: short,
        doneSessions: (String job, TradeDate from) => const <TradeDate>[],
      );
      final WakePlan p = at(kst(2026, 12, 2, 9, 11));
      expect(p.unplanned, <String>['monthly_rebalance']);
      expect(_find(p.runNow, 'kr_order', '2026-12-02'), isNotNull);
      expect(_find(p.runNow, 'us_data', '2026-12-01'), isNotNull);
      expect(_find(p.missed, 'daily_reconcile', '2026-12-02'), isNotNull);
      expect(at(kst(2026, 11, 30, 21, 0)).unplanned, isEmpty);
    },
  );

  group('🔴 계획 앞에 돈 주문 회차(미결 620)', () {
    /// 12-01 = 월말(11-30) 계획 날 · [rows] = «돈» 기록의 차례(원장에 적힌 차례).
    String? redo(
      DateTime now,
      Map<String, int> rows, {
      Set<String> without = const <String>{},
    }) => orderRoundToRedo(
      nowUtc: now,
      cals: cals,
      specs: kJobTable.where((JobSpec s) => !without.contains(s.job)).toList(),
      lastDoneOrder: (String job, TradeDate session) =>
          rows['$job@${session.yyyyMmDd}'],
    )?.toString();
    const String plan = 'monthly_rebalance@2026-11-30';
    const String order = 'kr_order@2026-12-01';
    final DateTime at = kst(2026, 12, 1, 9, 30);

    test('주문 회차가 끝난 뒤에 계획이 섰으면 그 회차를 다시 돈다', () {
      expect(redo(at, <String, int>{order: 5, plan: 6}), order);
    });

    test('🔴 평소(계획 → 주문) · 계획이 아직 · 주문이 아직 = 0', () {
      expect(redo(at, <String, int>{plan: 5, order: 6}), isNull);
      expect(redo(at, <String, int>{order: 5}), isNull);
      expect(redo(at, <String, int>{plan: 5}), isNull);
      expect(redo(at, const <String, int>{}), isNull);
    });

    test('🔴 발주 상한 15:00 부터 = 0(하루 묵은 것은 다음 날 아침 몫)', () {
      final Map<String, int> rows = <String, int>{order: 5, plan: 6};
      expect(redo(kst(2026, 12, 1, 14, 59), rows), order);
      expect(redo(kst(2026, 12, 1, 15, 0), rows), isNull);
      expect(redo(kst(2026, 12, 2, 9, 30), rows), isNull);
    });

    test('계획 날이 아니다 · 주말 · 잡 표에 없다 · 달력이 끝났다 = 0(던지지 않는다)', () {
      int? all(String job, TradeDate session) => job == 'kr_order' ? 5 : 6;
      for (final (JobCalendars, DateTime) c in <(JobCalendars, DateTime)>[
        (cals, kst(2026, 12, 2, 9, 30)),
        (cals, kst(2026, 12, 5, 9, 30)),
        (calendarsUntil('2026-12-31'), kst(2026, 12, 30, 9, 30)),
      ]) {
        expect(
          orderRoundToRedo(nowUtc: c.$2, cals: c.$1, lastDoneOrder: all),
          isNull,
        );
      }
      final Map<String, int> rows = <String, int>{order: 5, plan: 6};
      for (final String job in <String>['monthly_rebalance', 'kr_order']) {
        expect(redo(at, rows, without: <String>{job}), isNull, reason: job);
      }
    });
  });
}
