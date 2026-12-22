// 앱에 든 거래일 달력이 끝날 때의 깨어남 판정(미결 485 ⓑ · 설계 13 §8 R386) — 다음 회차를 못 정한 잡만 빼고 나머지는 그대로 판정한다.
//
// 🔴 달력은 동결 표를 2026-12-31 에서 자른 것이다 — 해마다 표를 다시 만들어도 이 시험의 «끝»은 움직이지 않는다.

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

const String _end = '2026-12-31';

String _ymd(DateTime d) => d.toIso8601String().substring(0, 10);

/// 동결 표의 2026년만 — 끝 = [_end].
ExchangeCalendar _cut(Market m) {
  final ExchangeCalendar full = frozenExchangeCalendar(m);
  final DateTime from = DateTime.utc(2026);
  return ExchangeCalendar(
    market: m,
    coverageStart: const TradeDate('2026-01-01'),
    coverageEnd: const TradeDate(_end),
    sessions: Iterable<DateTime>.generate(
      365,
      (int i) => from.add(Duration(days: i)),
    ).map((DateTime d) => TradeDate(_ymd(d))).where(full.isSession),
  );
}

final JobCalendars _cals = JobCalendars(
  kr: _cut(Market.kr),
  us: _cut(Market.us),
);

/// 끝이 먼 달력(판정이 같아야 하는 기준).
final JobCalendars _long = JobCalendars(
  kr: frozenExchangeCalendar(Market.kr),
  us: frozenExchangeCalendar(Market.us),
);

DateTime _kst(int y, int m, int d, int h, int min) =>
    DateTime.utc(y, m, d, h - 9, min);

List<WakeDecision> _wake(
  DateTime now, {
  JobCalendars? cals,
  void Function(String job)? onUnplannable,
}) => wakeDecisions(
  specs: kJobTable,
  cals: cals ?? _cals,
  sinceUtc: now.subtract(const Duration(days: 14)),
  nowUtc: now,
  ran: const <JobOccurrence>{},
  onUnplannable: onUnplannable,
);

List<(String, WakeAction)> _plain(Iterable<WakeDecision> w) =>
    <(String, WakeAction)>[
      for (final WakeDecision d in w) ('${d.occurrence}', d.action),
    ];

bool _plannable(JobSpec s, DateTime at) {
  try {
    nextOccurrence(s, _cals, at);
    return true;
  } on StateError {
    return false;
  }
}

void main() {
  // 그해 마지막 월말 계획 회차 = 12-01 08:00. 그다음 회차는 다음 해 첫 거래일이라 이 달력으로는 정할 수 없다.
  final DateTime before = _kst(2026, 12, 1, 7, 59);
  final DateTime first = _kst(2026, 12, 1, 8, 0);

  test('받는 곳이 없으면 지금처럼 던진다(조용히 줄이지 않는다)', () {
    expect(() => _wake(before), returnsNormally);
    expect(() => _wake(first), throwsStateError);
  });

  test('🔴 월말 계획의 다음 회차를 못 정해도 그날 회차는 전부 판정한다(월말 계획의 이번 회차까지)', () {
    final List<String> missing = <String>[];
    final List<WakeDecision> w = _wake(first, onUnplannable: missing.add);
    expect(missing, <String>['monthly_rebalance']);
    expect(_plain(w), _plain(_wake(first, cals: _long)));
    expect(
      _plain(w),
      containsAll(<(String, WakeAction)>[
        ('daily_reconcile@2026-12-01', WakeAction.runNow),
        ('us_data@2026-12-01', WakeAction.runNow),
        ('monthly_rebalance@2026-12-01', WakeAction.runNow),
        ('seasonal_a@2026-12-01', WakeAction.runNow),
      ]),
    );
  });

  test(
    '🔴 달력 끝 앞뒤 어느 시각에도 던지지 않는다 · 넘긴 잡 = 다음 회차를 못 정하는 잡 · 남은 판정 = 긴 달력과 같다',
    () {
      final Set<String> seen = <String>{};
      for (
        DateTime t = _kst(2026, 11, 28, 0, 30);
        t.isBefore(_kst(2027, 1, 20, 0, 0));
        t = t.add(const Duration(hours: 3))
      ) {
        final List<String> missing = <String>[];
        final List<WakeDecision> w = _wake(t, onUnplannable: missing.add);
        expect(missing, <String>[
          for (final JobSpec s in kJobTable)
            if (!_plannable(s, t)) s.job,
        ], reason: '$t');
        // 달력 밖 회차만 빠진다(세션일이 끝을 넘은 것).
        expect(
          _plain(w),
          _plain(
            _wake(t, cals: _long).where(
              (WakeDecision d) =>
                  d.occurrence.sessionDay.yyyyMmDd.compareTo(_end) <= 0 &&
                  d.occurrence.fireDay.yyyyMmDd.compareTo(
                        d.occurrence.spec.job == 'monthly_rebalance'
                            ? _end
                            : '9999-12-31',
                      ) <=
                      0,
            ),
          ),
          reason: '$t',
        );
        seen.addAll(missing);
      }
      expect(
        seen,
        kJobTable.map((JobSpec s) => s.job).toSet(),
        reason: '공허 방지',
      );
    },
  );

  test('달력 안이면 부르지 않는다', () {
    final List<String> missing = <String>[];
    _wake(before, onUnplannable: missing.add);
    expect(missing, isEmpty);
  });
}
