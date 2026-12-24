// 낙폭(브레이커)과 입출금 — 지금 동작을 그대로 적은 시험(설계 01 §8 미결 499 · 13 §8 R401 · 04 §2).
//
// 🔴 고친 것이 아니라 재현이다 — `equity_snapshot.dart` 는 고점 = max(앞 고점, 오늘 평가) · 낙폭 = 평가 ÷ 고점 − 1 로 세고 입출금을 빼지
//    않는다(R47 F7). 발주자가 셈을 바꾸기로 하면 이 파일의 «지금» 쪽 기대값이 «실제» 쪽 값으로 바뀌어야 한다(그때 빨강이 나는 것이 맞다).
// 🔵 잡는 것: ⓐ 시장이 그대로인데 돈을 빼면 방어 단계가 올라가고 시장만으로는 풀리지 않는다 ⓑ 돈을 넣으면 손실이 가려져 단계가 늦거나 얕고
//    해제가 앞당겨진다 ⓒ 실전 첫 달에 나눠 넣기 = 거짓 경보 0 · 손실은 가려짐 ⓓ 계좌 사이로 옮기기 = 같은 날이면 0 · 마감 평가 때 돈이
//    어느 계좌에도 없으면 그 몫만큼 낙폭으로 센다.
// 🔵 «실제» = 입출금을 뺀 낙폭 — 성과 화면(S7-3) · 월간 리포트 · 계층 B 가 이미 쓰는 [twrIndex] 그대로(여기서 새로 짓지 않는다).
// 🔵 화면 문장 글자는 보지 않는다(수치 · 단계 · 코드만).

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:decimal/decimal.dart';
import 'package:test/test.dart';

/// 1만 원.
const int _man = 10000;

/// 시작금 2,000만 원(시험 가정).
const int _start = 2000 * _man;

/// 한 달 거래일(월 납입 간격).
const int _month = 21;

/// 하루 — 시장 수익률 뒤에 입출금(입금 + · 출금 −).
class _Day {
  const _Day({this.market = 0, this.flow = 0});
  final double market;
  final int flow;
}

/// 거래일 [i] 번째(평일만).
String _date(int i) {
  DateTime d = DateTime.utc(2027, 2, 1);
  for (int k = 0; k < i; k++) {
    d = d.add(Duration(days: d.weekday == DateTime.friday ? 3 : 1));
  }
  return d.toIso8601String().substring(0, 10);
}

/// 이어 돌린 결과 — «지금»(raw) = 앱의 하루 평가 · «실제»(real) = 입출금을 뺀 낙폭으로 같은 브레이커를 재생한 것.
class _Run {
  _Run(this.steps, this.points, this.realDd, this.realLevels);
  final List<EquitySnapshotStep> steps;
  final List<EquityPoint> points;
  final List<double> realDd;
  final List<BreakerLevel> realLevels;

  double rawDd(int i) => steps[i].row.drawdown;
  BreakerLevel rawLevel(int i) => steps[i].row.breakerLevel;
  int get last => steps.length - 1;

  /// 그 단계 이상이 처음 걸린 날(없으면 −1).
  int firstRaw(BreakerLevel l) => steps.indexWhere(
    (EquitySnapshotStep s) => s.row.breakerLevel.index >= l.index,
  );
  int firstReal(BreakerLevel l) =>
      realLevels.indexWhere((BreakerLevel r) => r.index >= l.index);
}

/// 입출금을 뺀 낙폭 — [twrIndex] 의 고점 대비.
List<double> _realDd(List<EquityPoint> pts) {
  final List<double> out = <double>[];
  double peak = 0;
  for (final double x in twrIndex(pts)) {
    if (x > peak) peak = x;
    out.add(x / peak - 1);
  }
  return out;
}

/// [first] 원으로 시작한 0일째 뒤에 [days] 를 잇는다 — [bull] · [score] = 날마다 같은 국면.
_Run _run(
  List<_Day> days, {
  int first = _start,
  bool bull = true,
  double score = 60,
}) {
  final List<EquitySnapshotRow> history = <EquitySnapshotRow>[];
  final List<EquitySnapshotStep> steps = <EquitySnapshotStep>[];
  final List<EquityPoint> points = <EquityPoint>[];
  int equity = first;
  void close(int i, int flow) {
    final EquitySnapshotStep s = nextEquitySnapshot(
      tradeDate: _date(i),
      positionsValue: Decimal.fromInt(equity),
      cashKrw: Decimal.zero,
      history: history,
      regimeOf: (String _) => (score, bull),
    );
    steps.add(s);
    history.add(s.row);
    points.add(
      EquityPoint(s.row.tradeDate, s.row.totalEquity, flow: flow.toDouble()),
    );
  }

  close(0, 0);
  for (int i = 0; i < days.length; i++) {
    equity = (equity * (1 + days[i].market)).round() + days[i].flow;
    close(i + 1, days[i].flow);
  }
  final List<double> real = _realDd(points);
  return _Run(steps, points, real, <BreakerLevel>[
    for (int n = 1; n <= real.length; n++)
      replayBreaker(<BreakerDay>[
        for (final double dd in real.sublist(0, n))
          BreakerDay(drawdown: dd, directionScore: score, bull: bull),
      ], p0sBreakerConfig()).state.level,
  ]);
}

List<_Day> _flat(int n) => List<_Day>.filled(n, const _Day());

void main() {
  group('ⓐ 출금 — 시장은 그대로', () {
    test('🔴 뺀 비율이 그대로 낙폭이 되어 방어 단계가 그날 올라간다(실제 낙폭 0 · 정상)', () {
      // 🔵 딱 20% 는 뜬소수(1600/2000 − 1 = −0.19999…)라 선에 닿지 않는다 — 단계를 보는 줄은 1만 원을 더 뺀다.
      for (final (int out, BreakerLevel level) in <(int, BreakerLevel)>[
        (200, BreakerLevel.normal),
        (299, BreakerLevel.normal),
        (300, BreakerLevel.alert),
        (400, BreakerLevel.alert),
        (401, BreakerLevel.reduced),
        (500, BreakerLevel.halted),
        (699, BreakerLevel.halted),
        (700, BreakerLevel.stopped),
      ]) {
        final _Run r = _run(<_Day>[_Day(flow: -out * _man)]);
        expect(r.rawDd(1), closeTo(-out / 2000, 1e-12), reason: '$out만 원 출금');
        expect(r.rawLevel(1), level, reason: '$out만 원 출금');
        expect(r.realDd[1], closeTo(0, 1e-12));
        expect(r.realLevels[1], BreakerLevel.normal);
      }
    });

    test(
      '🔴 10% 를 넘게 빼면 단계는 정상이어도 −10% 선 둘이 움직인다(서약 다시 읽기 · 첫 승인 뒤 규칙 변경 잠금)',
      () {
        final _Run r = _run(<_Day>[const _Day(flow: -201 * _man)]);
        expect(r.rawLevel(1), BreakerLevel.normal);
        List<double>? due(List<double> dds) => pledgeReplayDueOf(
          hasPledge: true,
          episode: currentEpisodeOf(<DrawdownPoint>[
            for (final (int i, double dd) in dds.indexed)
              DrawdownPoint(_date(i), dd),
          ]),
          shownThresholds: const <double>{},
        )?.thresholds;
        expect(due(<double>[r.rawDd(0), r.rawDd(1)]), <double>[-0.10]);
        expect(due(r.realDd), isNull);

        String? approve(double dd, {String approved = 'cfg_old'}) =>
            ruleChangeApproveRejectCode(
              nowUtc: DateTime.utc(2027, 12, 15),
              request: RuleChangeRequestFacts(
                requestedAtUtc: DateTime.utc(2027, 11, 1),
                hashBefore: approved,
                decided: false,
              ),
              currentApproved: approved,
              drawdown: dd,
              goldenChanged: false,
              approver: '발주자',
              thirdPartyNotified: true,
            );
        expect(approve(r.rawDd(1)), RuleChangeCodes.ddLocked);
        expect(approve(r.realDd[1]), isNull);
        // 첫 승인(지금 냉각 중인 것)은 낙폭을 보지 않는다.
        expect(approve(r.rawDd(1), approved: kNoApprovedConfig), isNull);
      },
    );

    test('🔴 올라간 단계는 시장이 그대로면 1년이 지나도 풀리지 않는다 · 월 9만 원으로는 열여덟 달', () {
      final _Run stay = _run(<_Day>[
        const _Day(flow: -401 * _man),
        ..._flat(252),
      ]);
      expect(stay.rawLevel(stay.last), BreakerLevel.reduced);
      expect(stay.realLevels, everyElement(BreakerLevel.normal));

      // 1,599만 → 해제선 −12% = 1,760만 까지 161만 = 9만 × 18.
      final _Run fill = _run(<_Day>[
        const _Day(flow: -401 * _man),
        for (int i = 1; i <= _month * 20; i++)
          _Day(flow: i % _month == 0 ? 9 * _man : 0),
      ]);
      int firstAtMost(BreakerLevel l) => <int>[
        for (int i = 2; i <= fill.last; i++)
          if (fill.rawLevel(i).index <= l.index) i,
      ].first;
      expect(firstAtMost(BreakerLevel.alert), 1 + _month * 18);
      expect(firstAtMost(BreakerLevel.normal), 1 + _month * 18 + 20);
    });

    test('🔴 작은 하락과 작은 출금이 겹쳐도 선을 넘는다(−10% 하락 + 10% 출금 = −19%)', () {
      final _Run r = _run(<_Day>[
        const _Day(market: -0.10),
        const _Day(flow: -180 * _man),
      ]);
      expect(r.rawDd(2), closeTo(-0.19, 1e-12));
      expect(r.rawLevel(2), BreakerLevel.alert);
      expect(r.realDd[2], closeTo(-0.10, 1e-12));
      expect(r.realLevels[2], BreakerLevel.normal);
    });

    test('🔴 35% 를 빼면 STOPPED — 재개 자격(−25% 이상)도 돈이 돌아와야 난다', () {
      final _Run r = _run(<_Day>[
        const _Day(flow: -700 * _man),
        ..._flat(120),
        const _Day(flow: 199 * _man),
        const _Day(flow: 1 * _man),
        ..._flat(40),
      ]);
      expect(r.steps[1].replay!.stoppedEnteredToday, isTrue);
      expect(r.steps[121].replay!.stoppedReleaseEligible, isFalse);
      expect(r.steps[122].releaseEligibleToday, isFalse); // 1,499만 = −25.05%
      expect(r.steps[123].releaseEligibleToday, isTrue); // 1,500만 = −25%
      expect(r.rawLevel(r.last), BreakerLevel.stopped, reason: '스스로 안 풀린다');
      expect(r.realLevels, everyElement(BreakerLevel.normal));
    });
  });

  group('ⓑ 입금 — 손실을 가린다', () {
    test('🔴 하락 중에 크게 넣으면 고점을 새로 써 낙폭이 0 이 되고, 그 뒤 하락은 처음부터 센다', () {
      final _Run r = _run(<_Day>[
        const _Day(market: -0.24),
        const _Day(flow: 500 * _man),
        const _Day(market: -0.21),
      ], bull: false);
      expect(r.rawLevel(1), BreakerLevel.reduced);
      expect(r.rawDd(2), 0);
      expect(r.realDd[2], closeTo(-0.24, 1e-9));
      expect(r.rawDd(3), closeTo(-0.21, 1e-9));
      expect(r.realDd[3], closeTo(0.76 * 0.79 - 1, 1e-9)); // −39.96%
      expect(r.rawLevel(3), BreakerLevel.reduced);
      expect(r.realLevels[3], BreakerLevel.stopped);
    });

    test('🔴 월 9만 원만 넣어도 한 해 동안 26% 내리는 시장에서 단계가 늦고 한 단계 얕다', () {
      final double daily = _dailyFor(-0.26, _month * 12);
      final _Run r = _run(<_Day>[
        for (int i = 1; i <= _month * 12; i++)
          _Day(market: daily, flow: i % _month == 0 ? 9 * _man : 0),
      ], bull: false);
      expect(r.realDd.last, closeTo(-0.26, 1e-4));
      expect(r.rawDd(r.last), closeTo(-0.2131, 1e-3));
      expect(r.realLevels.last, BreakerLevel.halted);
      expect(r.rawLevel(r.last), BreakerLevel.reduced);
      // 경보(−15%)는 28거래일 늦고 · 축소(−20%)는 43거래일 늦고 · 중지(−25%)는 그해 안에 걸리지 않는다.
      expect(
        (
          r.firstReal(BreakerLevel.alert),
          r.firstRaw(BreakerLevel.alert),
          r.firstReal(BreakerLevel.reduced),
          r.firstRaw(BreakerLevel.reduced),
          r.firstReal(BreakerLevel.halted),
          r.firstRaw(BreakerLevel.halted),
        ),
        (137, 165, 187, 230, 241, -1),
      );
    });

    test('🔴 입금이 해제 조건을 대신 채운다 — 실제로는 −21% 그대로인데 정상으로 돌아온다', () {
      final _Run r = _run(<_Day>[
        const _Day(market: -0.21),
        const _Day(flow: 200 * _man),
        ..._flat(45),
      ]);
      expect(r.rawLevel(1), BreakerLevel.reduced);
      expect(r.rawDd(2), closeTo(-0.11, 1e-9));
      expect(r.rawLevel(20), BreakerLevel.reduced);
      expect(r.rawLevel(21), BreakerLevel.alert);
      expect(r.rawLevel(41), BreakerLevel.normal);
      expect(r.realDd.last, closeTo(-0.21, 1e-9));
      expect(r.realLevels.last, BreakerLevel.reduced);
    });
  });

  group('ⓒ 실전 첫 달 — 여러 날에 나눠 넣기(500만 원 × 4)', () {
    List<_Day> spread(double market) => <_Day>[
      for (int i = 1; i <= 20; i++)
        _Day(
          market: market,
          flow: const <int>{3, 6, 10}.contains(i) ? 500 * _man : 0,
        ),
    ];

    test('🟢 시장이 그대로면 거짓 경보가 없다(내내 낙폭 0 · 정상)', () {
      final _Run r = _run(spread(0), first: 500 * _man);
      expect(r.steps.last.row.totalEquity, 2000.0 * _man);
      expect(
        <double>{for (int i = 0; i <= r.last; i++) r.rawDd(i)},
        <double>{0.0},
      );
      expect(r.rawLevel(r.last), BreakerLevel.normal);
    });

    test('🔴 내리는 동안 넣으면 넣을 때마다 0 부터 다시 센다(하루 −1% × 20일 = 실제 −18.2% 경보 · 지금 −9.6% 정상)', () {
      final _Run r = _run(spread(-0.01), first: 500 * _man, bull: false);
      expect(<double>[r.rawDd(3), r.rawDd(6), r.rawDd(10)], <double>[0, 0, 0]);
      expect(r.realDd.last, closeTo(-0.1821, 1e-4));
      expect(r.realLevels.last, BreakerLevel.alert);
      expect(r.rawDd(r.last), closeTo(-0.0956, 1e-4));
      expect(r.rawLevel(r.last), BreakerLevel.normal);
    });
  });

  group('ⓓ 계좌 사이로 옮기기 — 총액은 그대로', () {
    /// 날마다의 계좌 현금(만 원 · 일반 · ISA · 연금저축) → 하루 평가를 잇는다.
    Future<List<EquitySnapshotStep>> closes(List<(int, int, int)> days) async {
      final List<EquitySnapshotRow> history = <EquitySnapshotRow>[];
      final List<EquitySnapshotStep> out = <EquitySnapshotStep>[];
      for (final (int i, (int general, int isa, int pension)) in days.indexed) {
        final EquitySnapshotStep s = await computeEquitySnapshot(
          tradeDate: _date(i),
          holdings: const <LedgerHolding>[],
          closeTexts: const <String, String>{},
          cashAccounts: <String, OrderBroker>{
            for (final (String a, int c) in <(String, int)>[
              ('일반', general),
              ('ISA', isa),
              ('연금저축', pension),
            ])
              a: FakeOrderBroker(cashKrw: Decimal.fromInt(c * _man)),
          },
          history: history,
          regimeOf: (String _) => (60, true),
        );
        out.add(s);
        history.add(s.row);
      }
      return out;
    }

    test('🟢 같은 날 나가고 들어오면 낙폭 0 · 정상(ISA 400만 → 연금저축)', () async {
      final List<EquitySnapshotStep> r = await closes(<(int, int, int)>[
        (760, 400, 840),
        (760, 0, 1240),
      ]);
      expect(
        (r[1].row.drawdown, r[1].row.breakerLevel),
        (0.0, BreakerLevel.normal),
      );
    });

    test(
      '🔴 마감 평가 때 돈이 어느 계좌에도 없으면 그 몫이 낙폭이 된다 — 다음 날 도착해도 경보는 20거래일 남는다',
      () async {
        final List<EquitySnapshotStep> r = await closes(<(int, int, int)>[
          (760, 400, 840),
          (760, 0, 840),
          for (int i = 0; i < 20; i++) (760, 0, 1240),
        ]);
        expect(r[1].row.drawdown, closeTo(-0.20, 1e-12));
        expect(r[1].row.breakerLevel, BreakerLevel.alert);
        expect(
          (r[2].row.drawdown, r[2].row.breakerLevel),
          (0.0, BreakerLevel.alert),
        );
        expect(r[20].row.breakerLevel, BreakerLevel.alert);
        expect(r[21].row.breakerLevel, BreakerLevel.normal);
      },
    );

    test('🔴 연금 몫(42%)이 하루 떠 있으면 전면 정지 — 다음 날 돈이 다 돌아와도 풀리지 않는다', () async {
      final List<EquitySnapshotStep> r = await closes(<(int, int, int)>[
        (1600, 400, 0),
        (760, 400, 0),
        for (int i = 0; i < 60; i++) (760, 400, 840),
      ]);
      expect(r[1].row.drawdown, closeTo(-0.42, 1e-12));
      expect(r[1].replay!.stoppedEnteredToday, isTrue);
      expect(
        (r.last.row.drawdown, r.last.row.breakerLevel),
        (0.0, BreakerLevel.stopped),
      );
    });
  });

  test(
    '🔵 고점을 입출금과 같은 비율로 옮기는 셈(백테스트 참조 엔진의 납입 처리)은 «실제» 낙폭과 같다 — 입금 · 출금 모두',
    () {
      final List<_Day> days = <_Day>[
        const _Day(market: -0.12),
        const _Day(market: 0.03, flow: 500 * _man),
        const _Day(market: -0.09, flow: -300 * _man),
        const _Day(market: 0.31),
        const _Day(market: -0.05, flow: 9 * _man),
        const _Day(market: -0.11, flow: -900 * _man),
      ];
      final _Run r = _run(days);
      double hwm = r.points.first.equity;
      for (int i = 1; i <= r.last; i++) {
        final EquityPoint p = r.points[i];
        final double before = p.equity - p.flow;
        if (before > hwm) hwm = before;
        hwm *= p.equity / before;
        expect(p.equity / hwm - 1, closeTo(r.realDd[i], 1e-12), reason: '$i일째');
      }
      // 이 길이 실제로 «지금»과 갈리는 자료인지 — 같으면 위 대조가 아무것도 말하지 않는다.
      expect((r.rawDd(r.last) - r.realDd.last).abs(), greaterThan(0.2));
    },
  );
}

/// [n] 날 뒤 [total] 이 되는 하루 수익률(이분법 — 거듭제곱근을 셈하지 않는다).
double _dailyFor(double total, int n) {
  double lo = -0.05, hi = 0;
  for (int k = 0; k < 60; k++) {
    final double mid = (lo + hi) / 2;
    double x = 1;
    for (int i = 0; i < n; i++) {
      x *= 1 + mid;
    }
    if (x - 1 < total) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return hi;
}
