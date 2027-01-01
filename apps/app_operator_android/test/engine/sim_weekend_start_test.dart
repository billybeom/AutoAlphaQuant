// 🆕 R507(01 §8 미결 782) — 월말 저녁 평가(20:30) 뒤 ~ 다음 달 첫 거래일 08:00 앞(월말 밤 · 주말)에 모의를 시작한 폰의 첫 달.
//
// 잣대 = 그 평가보다 먼저 시작한 폰(01-28 밤). 켜 두었든 첫 거래일 무렵에 꺼졌든 주문 · 할 일 · 알림이 그 폰과 같아야 한다.
// 🔵 2027년 1월 = 월말 01-29(금) · 첫 거래일 02-01(월) · 2월 = 월말 02-26(금) · 첫 거래일 03-02(화 · 03-01 은 쉬는 날).

import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:core_engine/core_engine.dart'
    show LedgerHolding, Market, OperationsConfig, frozenExchangeCalendar;
import 'package:data_sync/data_sync.dart'
    show
        P0sHumanDecision,
        SqliteMonthlyReportSource,
        SqliteOrderLedger,
        SqliteSafetyRepository,
        kEveningSnapshotKst,
        kMonthlyPlanKst;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:trading_runtime/trading_runtime.dart' show jobSpecOf;

import 'sim_advisory_phone.dart';
import 'support.dart';

final DateTime _early = kst(2027, 1, 28, 21, 0);
final DateTime _weekend = kst(2027, 1, 30, 14, 0);

/// 첫 거래일 전날 밤.
final DateTime _eve = kst(2027, 1, 31, 23, 50);

/// 첫 거래일 아침 [h]:[mi] — 그때까지 켜져 있다가 꺼진다.
DateTime _morning(int h, int mi) => kst(2027, 2, 1, h, mi);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  // [start] 에 모의를 시작하고 첫 거래일 전날 밤까지 켜 둔 폰.
  Future<AdvisoryPhone> opened(DateTime start, OperatingMode mode) async {
    final AdvisoryPhone p = AdvisoryPhone(ops, human, start);
    await p.open('10,000,000', mode);
    if (start.isBefore(_eve)) await p.alarmsUntil(_eve);
    return p;
  }

  // 갈래를 뜨는 폰 넷(먼저 · 주말 × 자동 · 안내) — 한 번만 만든다.
  final Map<(DateTime, OperatingMode), AdvisoryPhone> bases =
      <(DateTime, OperatingMode), AdvisoryPhone>{};
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
    for (final DateTime start in <DateTime>[_early, _weekend]) {
      for (final OperatingMode mode in <OperatingMode>[
        OperatingMode.autoTrade,
        OperatingMode.advisory,
      ]) {
        bases[(start, mode)] = await opened(start, mode);
      }
    }
  });
  tearDownAll(deleteTempDirs);

  Future<AdvisoryPhone> from(DateTime start, OperatingMode mode) async =>
      bases[(start, mode)]?.fork() ?? await opened(start, mode);

  // 실패한 자동 작업과 «제때 실행되지 않았다» 알림.
  List<String> trouble(AdvisoryPhone p) => <String>[
    ...p.failures(),
    for (final Row r in p.q(
      "SELECT code FROM alert_event WHERE code = 'WATCHDOG_LATE'",
    ))
      r['code'] as String,
  ];

  // 주문 · 할 일 · 실패 · 알림(코드와 횟수). 먼저 시작한 폰만 받는 1월 몫 둘은 뺀다 — 아직 아무것도 안 산 첫 저녁의 «방어 자산 비중» ·
  // 1월 리포트(주말에 시작한 폰의 첫 달은 2월이다).
  List<String> story(AdvisoryPhone p) => <String>[
    ...p.orders(),
    ...p.work(),
    ...p.failures(),
    for (final Row r in p.q(
      'SELECT code, COUNT(*) AS n FROM alert_event '
      "WHERE code NOT IN ('DEFENSIVE_FLOOR_BREACHED', 'MONTHLY_REPORT_PUBLISHED') "
      'GROUP BY code ORDER BY code',
    ))
      r.values.join(' '),
  ];

  // [cut] 까지 켜져 있다가 꺼지고 2월 [back] 일 아침 07:30 에 켜져 그날 밤까지 간 폰(null = 쭉 켜 둠).
  Future<AdvisoryPhone> ran(
    DateTime start,
    OperatingMode mode,
    DateTime? cut,
    int back,
  ) async {
    final AdvisoryPhone p = await from(start, mode);
    if (cut != null) {
      if (cut.isAfter(_eve)) await p.alarmsUntil(cut);
      await p.offUntil(kst(2027, 2, back, 7, 30));
    }
    await p.alarmsUntil(kst(2027, 2, back, 21, 0));
    return p;
  }

  // 먼저 시작한 폰의 같은 갈래(한 번만 돌린다).
  final Map<(OperatingMode, DateTime?, int), List<String>> early =
      <(OperatingMode, DateTime?, int), List<String>>{};
  Future<List<String>> earlyStory(
    OperatingMode mode,
    DateTime? cut,
    int back,
  ) async =>
      early[(mode, cut, back)] ??= story(await ran(_early, mode, cut, back));

  List<String> judged(AdvisoryPhone p) => <String>[
    for (final Row r in p.q(
      'SELECT judged_month, COUNT(*) AS n, SUM(b1_breached + b2_breached + b3_breached + transitioned) AS hit '
      'FROM tier_b_judgement GROUP BY judged_month ORDER BY judged_month',
    ))
      r.values.join(' '),
  ];

  // 낸 주문의 날들.
  Set<String> days(AdvisoryPhone p) => <String>{
    for (final String o in p.orders()) o.substring(0, 10),
  };

  test('data_sync 가 따로 적은 두 시각 = 잡 표의 시각', () {
    expect(kEveningSnapshotKst, jobSpecOf('equity_snapshot').kstTime);
    expect(kMonthlyPlanKst, jobSpecOf('monthly_rebalance').kstTime);
  });

  for (final (String name, DateTime start) in <(String, DateTime)>[
    ('01-29 금 20:31', kst(2027, 1, 29, 20, 31)),
    ('01-31 일 23:00', kst(2027, 1, 31, 23, 0)),
    ('02-01 월 07:59', kst(2027, 2, 1, 7, 59)),
  ]) {
    test('🔴 $name 시작 = 먼저 시작한 폰과 같다 — 켜 둠 · 첫날 꺼짐', () async {
      const OperatingMode auto = OperatingMode.autoTrade;
      for (final (DateTime? cut, int back, String day)
          in <(DateTime?, int, String)>[
            (null, 1, '2027-02-01'),
            (_eve, 2, '2027-02-02'),
          ]) {
        final AdvisoryPhone p = await ran(start, auto, cut, back);
        expect(story(p), await earlyStory(auto, cut, back));
        expect(days(p), <String>{day});
        expect(trouble(p), isEmpty);
      }
    }, timeout: kSimLong);
  }

  // 꺼진 때 · 켠 날 → 주문이 나간 날(빈 글자 = 안 산다).
  final Map<String, (DateTime?, int, String)> cuts =
      <String, (DateTime?, int, String)>{
        '쭉 켜 둠': (null, 1, '2027-02-01'),
        '첫날 하루 꺼짐': (_eve, 2, '2027-02-02'),
        '이틀 꺼짐': (_eve, 3, '2027-02-03'),
        '사흘 꺼짐': (_eve, 4, ''),
        '첫날 07:10 에 꺼짐(대사만 돎)': (_morning(7, 10), 2, '2027-02-02'),
        '첫날 08:05 에 꺼짐(계획만 섬)': (_morning(8, 5), 2, '2027-02-02'),
        '첫날 08:05 에 꺼져 사흘': (_morning(8, 5), 4, ''),
        '첫날 08:05 에 꺼져 두 주': (_morning(8, 5), 15, ''),
        '첫날 09:15 에 꺼짐(주문까지 나감)': (_morning(9, 15), 2, '2027-02-01'),
      };
  // «안내만 받기»로도 도는 것(같은 길이라 갈래마다 하나씩).
  const Set<String> both = <String>{
    '쭉 켜 둠',
    '첫날 하루 꺼짐',
    '사흘 꺼짐',
    '첫날 08:05 에 꺼져 사흘',
    '첫날 09:15 에 꺼짐(주문까지 나감)',
  };
  for (final OperatingMode mode in <OperatingMode>[
    OperatingMode.autoTrade,
    OperatingMode.advisory,
  ]) {
    group('🔴 01-30 토 14:00 시작 = 먼저 시작한 폰과 같다 · ${mode.name}', () {
      for (final MapEntry<String, (DateTime?, int, String)> e
          in cuts.entries.where(
            (MapEntry<String, (DateTime?, int, String)> e) =>
                mode == OperatingMode.autoTrade || both.contains(e.key),
          )) {
        test(e.key, () async {
          final (DateTime? cut, int back, String day) = e.value;
          final AdvisoryPhone p = await ran(_weekend, mode, cut, back);
          expect(story(p), await earlyStory(mode, cut, back));
          // 안 산 달은 그날 한 번 말한다 — 계획이 없었으면 «제때», 있었으면 «나가지 못한 주문», 두 주면 «매매 멈춤».
          final int said = p.count(
            "alert_event WHERE code IN ('WATCHDOG_LATE', 'PLANNED_ORDERS_MISSED', 'RESUME_TRADING_HALTED')",
          );
          if (day.isEmpty) {
            expect((p.orders().length, said), (0, 1));
          } else {
            expect(days(p), contains(day));
            expect(said, 0);
          }
        }, timeout: kSimLong);
      }
    });
  }

  test('🔴 이튿날 세운 계획을 내기 전에 다시 꺼져 두 주 = 그 계획을 그대로 내지 않는다', () async {
    final List<List<String>> seen = <List<String>>[];
    for (final DateTime start in <DateTime>[_early, _weekend]) {
      final AdvisoryPhone p = await from(start, OperatingMode.autoTrade);
      await p.offUntil(kst(2027, 2, 2, 7, 30));
      await p.alarmsUntil(kst(2027, 2, 2, 8, 30));
      expect(p.count('plan_snapshot'), 1);
      await p.offUntil(kst(2027, 2, 15, 7, 30));
      await p.alarmsUntil(kst(2027, 2, 15, 21, 0));
      expect(p.orders(), isEmpty);
      seen.add(story(p));
    }
    expect(seen.last, seen.first);
  }, timeout: kSimLong);

  group('첫 거래일 08:00 을 넘겨 시작한 폰 = 다음 달 첫 거래일까지 조용히 기다린다', () {
    for (final (String name, DateTime start) in <(String, DateTime)>[
      ('02-01 월 08:00 정각', kst(2027, 2, 1, 8, 0)),
      ('02-01 월 11:00', kst(2027, 2, 1, 11, 0)),
    ]) {
      test('$name 시작', () async {
        final AdvisoryPhone p = await from(start, OperatingMode.autoTrade);
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(story(p), isEmpty);
        expect(p.count('plan_snapshot'), 0);
      }, timeout: kSimLong);
    }
  });

  group('🔴 월말 저녁 평가가 돌았어야 하는데 빠진 폰(01-29 20:00 시작 · 바로 꺼짐)', () {
    for (final int back in <int>[1, 2]) {
      test('02-0$back 에 켬 = 판정 실패를 한 번 알린다 · 주문은 그날 나간다', () async {
        final AdvisoryPhone p = AdvisoryPhone(
          ops,
          human,
          kst(2027, 1, 29, 20, 0),
        );
        await p.open('10,000,000', OperatingMode.autoTrade);
        await p.offUntil(kst(2027, 2, back, 7, 30));
        await p.alarmsUntil(kst(2027, 2, back, 21, 0));
        expect(days(p), <String>{'2027-02-0$back'});
        expect(p.count("alert_event WHERE code = 'WATCHDOG_LATE'"), 1);
        expect(judged(p), isEmpty);
      }, timeout: kSimLong);
    }
  });

  test('첫 달 뒤 — 3월 계획 · 계층 B · 2월 리포트가 먼저 시작한 폰과 같다', () async {
    // 2월 월간 리포트의 줄 — «코드 값»(기록이 며칠분인지는 뺀다 — 먼저 시작한 폰에 하루가 더 있다).
    Future<List<String>> report(AdvisoryPhone p) async {
      final MonthlyReport m = await SqliteMonthlyReportSource(
        p.files.sim,
        mode: RunMode.simInternal,
        kr: frozenExchangeCalendar(Market.kr),
        holdings: () async => const <LedgerHolding>[],
        safety: SqliteSafetyRepository(
          p.files.sim,
          mode: RunMode.simInternal,
          clock: p.clock,
          trusted: p.rt.trusted,
          deviceId: p.rt.deviceId,
        ).state,
        discretionUseDates: () => const <String>[],
      ).reportOnRead('2027-02', nowUtc: p.clock.nowUtc(), configHash: '');
      return <String>[
        for (final ReportItem i in m.items.where(
          (ReportItem i) => i.code != 'G1_SAMPLE_NOTICE',
        ))
          '${i.code} ${i.valueText}',
      ];
    }

    final List<List<String>> orders = <List<String>>[];
    final List<List<String>> reports = <List<String>>[];
    for (final (DateTime start, OperatingMode mode)
        in <(DateTime, OperatingMode)>[
          (_early, OperatingMode.autoTrade),
          (_weekend, OperatingMode.autoTrade),
          (_weekend, OperatingMode.advisory),
        ]) {
      final AdvisoryPhone p = await from(start, mode);
      if (mode == OperatingMode.advisory) p.person = followsAll;
      await p.alarmsUntil(kst(2027, 2, 4, 9, 0));
      // SAF-410 — 넷째 거래일에도 서지 않는다(서면 3월 첫 사흘까지 매수가 막힌다).
      expect(
        await SqliteOrderLedger(
          p.files.sim,
          mode: RunMode.simInternal,
          clock: p.clock,
          kr: frozenExchangeCalendar(Market.kr),
        ).tierBUnjudged(const TradeDate('2027-02-04')),
        isFalse,
      );
      await p.alarmsUntil(kst(2027, 3, 2, 21, 0));
      expect(judged(p), <String>['2027-01 4 0', '2027-02 4 0']);
      expect(trouble(p), isEmpty);
      expect(p.count('trading_block'), 0);
      expect(
        mode == OperatingMode.advisory
            ? auditAdvisory(p, openedOn: isoDay(kstOf(start)))
            : const <String>[],
        isEmpty,
      );
      orders.add(<String>[
        for (final String o in p.orders()) o.substring(0, o.lastIndexOf(' ')),
      ]);
      reports.add(await report(p));
    }
    expect(
      orders.first.where((String o) => o.startsWith('2027-03-02 ')),
      isNotEmpty,
    );
    expect(orders[1], orders.first);
    expect(orders[2], orders.first);
    expect(reports[1], reports.first);
    expect(reports[2], reports.first);
  }, timeout: kSimLong);
}
