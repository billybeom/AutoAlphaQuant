// 미결 634(설계 13 §8 R457 · 리뷰 6차 F1-01) — 20:30 저녁 평가가 실패한 날에도 그날 안에 다시 한다.
//
// 🔵 잡는 것: ① 평가 잡에 «그날 다시 하는 시각»이 있다(21:30 · 22:30 — 예정 시각 뒤 · 늦은 끝 23:59 앞)
//    ② 실패한 회차에는 남은 시각만 준다 ③ 그 시각에 깨어나면 실패한 회차는 다시 돌고(runNow), 이미 성공한 회차는 다시 돌지 않는다
//    (done — 평가를 두 번 적지 않는다).
//    알람이 실제로 얹히는 것 = 앱 `test/platform/wake_retry_equity_test.dart`.

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

final JobCalendars _cals = JobCalendars(
  kr: frozenExchangeCalendar(Market.kr),
  us: frozenExchangeCalendar(Market.us),
);

const TradeDate _day = TradeDate('2027-02-01');

/// [_day] 의 KST 시각(UTC 값).
DateTime _kst(int h, int m) =>
    DateTime.parse('${_day.yyyyMmDd}T00:00:00Z')
        .add(Duration(hours: h - 9, minutes: m));

void main() {
  final JobSpec spec = jobSpecOf('equity_snapshot');
  final JobOccurrence eval = occurrenceOn(spec, _day, _cals);

  test('🔴 평가 잡은 21:30 · 22:30 에 그날 다시 한다 — 예정 시각 뒤 · 늦은 끝 앞', () {
    expect(spec.retryKst, const <Duration>[
      Duration(hours: 21, minutes: 30),
      Duration(hours: 22, minutes: 30),
    ]);
    for (final Duration t in spec.retryKst) {
      expect(t, greaterThan(spec.kstTime));
      expect(t, lessThan(spec.lateUntilKst!));
    }
  });

  test('🔴 20:30 에 실패한 회차 = 남은 두 시각 · 한 번 지나면 하나 · 다 지나면 0', () {
    expect(retriesAfter(eval, _kst(20, 31)), <DateTime>[
      _kst(21, 30),
      _kst(22, 30),
    ]);
    expect(retriesAfter(eval, _kst(21, 30)), <DateTime>[_kst(22, 30)]);
    expect(retriesAfter(eval, _kst(22, 30)), isEmpty);
  });

  test('🔴 다시 깨어났을 때 — 실패한 회차는 다시 돌고 · 성공한 회차는 다시 돌지 않는다', () {
    WakeAction at(DateTime now, {required bool ran}) => wakeDecisions(
      specs: <JobSpec>[spec],
      cals: _cals,
      sinceUtc: _kst(0, 0),
      nowUtc: now,
      ran: <JobOccurrence>{if (ran) eval},
    ).single.action;
    final List<DateTime> again = <DateTime>[_kst(21, 30), _kst(22, 30)];
    expect(retriesAfter(eval, _kst(20, 31)), again);
    for (final DateTime t in again) {
      expect(at(t, ran: false), WakeAction.runNow);
      expect(at(t, ran: true), WakeAction.done);
    }
  });
}
