// 아침 · 저녁 잡 본체 넷(설계 13 §8 R47 F2~F9 · 🆕 06 M1-28).
//
// 🔵 잡는 것: ① daily_data = KR 대상만(KQ11 + 계획 종목) · 수집 실패는 잡을 멈추지 않고 P1 코드 · KR 하루 판정 → data_gap
//    ② us_data = US 대상만 · 매크로 실패 = P1 코드 · 🆕 R463 받았다는데 이어서 비면 P1 코드 · 🆕 R497 응답은 정상인데 새 값이 멈춘 지표가
//    점수에서 빠지면 그날 한 번만 P1 코드 ③ daily_signal = 시드에서 국면 계산 · 덧붙이기(다시 = 0)
//    ④ equity_snapshot = 원가 종가 × 보유 + D+2 현금 · 모드 칸 · 같은 날 덮어쓰기 · HWM 은 앞 날로 · 🔴 실패 = 쓰지 않음.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.t);
  DateTime t;
  @override
  DateTime nowUtc() => t;
}

DateTime _kst(int m, int d, int h, [int min = 0]) =>
    DateTime.utc(2026, m, d, h, min).subtract(const Duration(hours: 9));

class _Feed implements DailyQuoteFeed {
  final Map<(String, PriceAdjust), List<QuoteBar>> history =
      <(String, PriceAdjust), List<QuoteBar>>{};
  final Set<String> down = <String>{};
  final List<String> calls = <String>[];

  @override
  MarketDataSource get source => MarketDataSource.kis;

  @override
  Future<QuoteFetch> daily({
    required Market market,
    required String symbol,
    required QuoteKind kind,
    PriceAdjust adjust = PriceAdjust.raw,
    required String from,
    required String to,
  }) async {
    calls.add('${market.code}:$symbol:${adjust.name}');
    if (down.contains(symbol)) {
      throw const QuoteFeedDown('HTTP 503', attempts: 4);
    }
    return QuoteFetch(
      bars: <QuoteBar>[
        for (final QuoteBar b
            in history[(symbol, adjust)] ?? const <QuoteBar>[])
          if (b.date.compareTo(from) >= 0 && b.date.compareTo(to) <= 0) b,
      ],
      pageBodies: <String>['{"page":"$symbol ${adjust.name}"}'],
      attempts: 1,
    );
  }
}

QuoteBar _bar(String d, double c) =>
    QuoteBar(date: d, close: c, open: c, high: c + 1, low: c - 1, volume: 1000);

const String _seedAt = '2026-10-27T00:00:00.000Z';
final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);
final ExchangeCalendar _us = frozenExchangeCalendar(Market.us);

void _seedKq(Database db) => SqliteMarketStore(db).insertBars(
  'KR',
  MarketSymbols.kosdaq,
  <PriceBar>[
    const PriceBar(
      tradeDate: '2026-10-27',
      open: 10,
      high: 11,
      low: 9,
      close: 10,
      volume: 5,
    ),
  ],
  source: MarketDataSource.seedBundle,
  fetchedAt: _seedAt,
);

void _krHistory(_Feed f, List<String> symbols) {
  f.history[(MarketSymbols.kosdaq, PriceAdjust.raw)] = <QuoteBar>[
    _bar('2026-10-27', 10),
    _bar('2026-10-28', 10.5),
    _bar('2026-10-29', 10.6),
  ];
  for (final String s in symbols) {
    for (final PriceAdjust a in <PriceAdjust>[
      PriceAdjust.adjusted,
      PriceAdjust.raw,
    ]) {
      f.history[(s, a)] = <QuoteBar>[
        _bar('2026-10-27', 100),
        _bar('2026-10-28', 101),
        _bar('2026-10-29', 102),
      ];
    }
  }
}

void _snapshot(
  Database db,
  String day,
  String level, {
  double hwm = 100,
  double dd = -0.4,
}) => db.execute(
  'INSERT OR REPLACE INTO equity_snapshot(trade_date, total_equity, cash_krw, cash_usd, fx_rate, positions_value, '
  "high_water_mark, drawdown, breaker_level, mode) VALUES (?, ?, ?, 0, NULL, 0, ?, ?, ?, 'LIVE')",
  <Object?>[day, hwm * (1 + dd), hwm * (1 + dd), hwm, dd, level],
);

void _price(Database db, String symbol, String day, double closeUnadj) =>
    db.execute(
      'INSERT OR REPLACE INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
      "VALUES (?, 'KR', ?, ?, ?, ?, ?, ?, 1)",
      <Object?>[
        day,
        symbol,
        closeUnadj,
        closeUnadj,
        closeUnadj,
        closeUnadj * 0.9,
        closeUnadj,
      ],
    );

void _regime(Database db, String day, String state, double score) => db.execute(
  'INSERT OR REPLACE INTO regime_score_daily(trade_date, status, direction_score, direction_state, config_hash) '
  "VALUES (?, 'OK', ?, ?, 'cfg')",
  <Object?>[day, score, state],
);

/// 🆕 R463 — 미국 넷의 시드(마지막 저장일 = [day]).
void _seedUs(Database db, String day) {
  final SqliteMarketStore s = SqliteMarketStore(db);
  for (final String sym in <String>[MarketSymbols.gspc, MarketSymbols.spy]) {
    s.insertBars(
      'US',
      sym,
      <PriceBar>[
        PriceBar(
          tradeDate: day,
          open: 10,
          high: 11,
          low: 9,
          close: 10,
          volume: 1000,
        ),
      ],
      source: MarketDataSource.seedBundle,
      fetchedAt: _seedAt,
    );
  }
  for (final String id in <String>[
    MarketSeriesIds.spyAdjClose,
    MarketSeriesIds.rspAdjClose,
  ]) {
    s.insertSeries(
      id,
      <SeriesObs>[SeriesObs(day, 10)],
      source: MarketDataSource.seedBundle,
      fetchedAt: _seedAt,
    );
  }
}

const List<(String, PriceAdjust)> _usFour = <(String, PriceAdjust)>[
  (MarketSymbols.gspc, PriceAdjust.raw),
  (MarketSymbols.spy, PriceAdjust.raw),
  (MarketSymbols.spy, PriceAdjust.adjusted),
  ('RSP', PriceAdjust.adjusted),
];

/// 미국 넷의 원천 이력 = [days].
void _usHistory(_Feed f, List<String> days) {
  for (final (String, PriceAdjust) k in _usFour) {
    f.history[k] = <QuoteBar>[for (final String d in days) _bar(d, 10)];
  }
}

/// 매크로는 잠잠하다 — 시세가 낸 알림만 본다.
class _QuietMacro implements MacroCollector {
  @override
  Future<List<SeriesCollectResult>> collect({
    required String asOf,
    bool withStandIns = false,
  }) async => const <SeriesCollectResult>[];

  @override
  List<String> recordDropped() => const <String>[];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// 🆕 R497 — 매크로 원천 흉내: 응답은 늘 정상이고, 발표된 관측만 준다(계열마다 관측하는 날 · 발표까지 며칠이 실제와 비슷하다).
class _MacroWorld {
  _MacroWorld(this.clock);
  final _Clock clock;

  /// 이 날 뒤의 관측은 나오지 않는다(원천이 갱신을 멈췄다).
  final Map<String, String> stopped = <String, String>{};

  /// (처음, 끝) 사이의 관측은 영영 나오지 않는다(원천이 그 동안을 건너뛰었다).
  final Map<String, (String, String)> skipped = <String, (String, String)>{};

  /// 평소보다 며칠 더 늦게 나온다.
  final Map<String, int> late = <String, int>{};

  /// 채권 시장만 쉬는 날(콜럼버스의 날 · 재향군인의 날) — 주식 시장은 연다.
  static const Set<String> bondHolidays = <String>{'2026-10-12', '2026-11-11'};

  static bool _session(String d) => _us.isSession(TradeDate(d));
  static bool _monthly(String d) => d.endsWith('-01');

  /// 계열 → (관측하는 날인가 · 발표까지 며칠).
  static final Map<String, (bool Function(String), int)> _rule =
      <String, (bool Function(String), int)>{
        MarketSeriesIds.vix: (_session, 1),
        MarketSeriesIds.vix3m: (_session, 1),
        MarketSeriesIds.t10y3m: (
          (String d) => _session(d) && !bondHolidays.contains(d),
          1,
        ),
        MarketSeriesIds.ofrFsi: (_session, 3),
        MarketSeriesIds.nfci: (
          (String d) => DateTime.parse(d).weekday == DateTime.friday,
          5,
        ),
        MarketSeriesIds.cfnaiMa3: (_monthly, 56),
        MarketSeriesIds.sahm: (_monthly, 38),
      };

  /// 지금까지 나온 관측(2026-07-01 부터).
  List<String> published(String id) {
    final (bool Function(String) observed, int lag) = _rule[id]!;
    final String today = clock.t
        .add(const Duration(hours: 9))
        .toIso8601String()
        .substring(0, 10);
    return <String>[
      for (String d = '2026-07-01'; d.compareTo(today) <= 0; d = plusDays(d, 1))
        if (observed(d) &&
            plusDays(d, lag + (late[id] ?? 0)).compareTo(today) <= 0 &&
            d.compareTo(stopped[id] ?? '9999') <= 0 &&
            (d.compareTo(skipped[id]?.$1 ?? '9999') < 0 ||
                d.compareTo(skipped[id]!.$2) > 0))
          d,
    ];
  }

  late final http.Client net = MockClient((http.Request r) async {
    final bool ofr = r.url.host == 'www.financialresearch.gov';
    final String id = ofr
        ? MarketSeriesIds.ofrFsi
        : kRegimeSeriesPlans
              .firstWhere(
                (SeriesPlan p) => p.feeds.any(
                  (SeriesFeed f) => f.code == r.url.queryParameters['id'],
                ),
              )
              .seriesId;
    return http.Response(
      <String>[
        ofr ? 'date,OFR FSI,Credit' : 'observation_date,$id',
        for (final String d in published(id)) ofr ? '$d,1,1' : '$d,1',
        '',
      ].join('\n'),
      200,
    );
  });

  /// 지금까지 나온 것을 시드로 넣는다.
  void seed(Database db) {
    for (final String id in _rule.keys) {
      SqliteMarketStore(db).insertSeries(
        id,
        <SeriesObs>[for (final String d in published(id)) SeriesObs(d, 1)],
        source: MarketDataSource.seedBundle,
        fetchedAt: _seedAt,
      );
    }
  }

  MacroCollector collector(Database db) => MacroCollector(
    db,
    fred: FredClient(net, sleep: (Duration _) async {}),
    ofr: OfrClient(net, sleep: (Duration _) async {}),
    clock: clock,
  );
}

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late _Feed feed;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_jobs_');
    db = openLocalLedger(dir.path, RunMode.live);
    clock = _Clock(_kst(10, 29, 18, 30));
    feed = _Feed();
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  QuoteCollector collector() =>
      QuoteCollector(db, feed: feed, clock: clock, kr: _kr, us: _us);

  group('daily_data(F3)', () {
    const List<String> plan = <String>['133690', '411060'];

    test('KR 대상만(KQ11 + 계획 종목 · US 0) · 성공 = 알림 0 · 판정 진행', () async {
      _seedKq(db);
      _krHistory(feed, plan);
      final DailyDataJob job = DailyDataJob(
        db,
        collector: collector(),
        kr: _kr,
        clock: clock,
        krSymbols: plan,
      );
      expect(job.targets.map((QuoteTarget t) => t.key), <String>[
        MarketSymbols.kosdaq,
        '133690',
        '411060',
      ]);
      final DailyDataReport r = await job.run(const TradeDate('2026-10-29'));
      expect(feed.calls.every((String c) => c.startsWith('KR:')), isTrue);
      expect(r.failedKeys, isEmpty);
      expect(r.verdict.proceed, isTrue);
      expect(r.alerts, isEmpty);
      expect(SqliteMarketStore(db).lastBarDate('KR', '133690'), '2026-10-29');
    });

    test(
      '한 종목 실패 = 나머지는 모은다 · P1 DATA_SOURCE_DOWN · 판정 멈춤 → data_gap',
      () async {
        _seedKq(db);
        _krHistory(feed, plan);
        feed.down.add('411060');
        final DailyDataReport r = await DailyDataJob(
          db,
          collector: collector(),
          kr: _kr,
          clock: clock,
          krSymbols: plan,
        ).run(const TradeDate('2026-10-29'));
        expect(r.failedKeys, <String>['411060']);
        expect(r.verdict.proceed, isFalse);
        expect(r.alerts, <String>{AlertCodes.dataSourceDown});
        expect(SqliteMarketStore(db).lastBarDate('KR', '133690'), '2026-10-29');
        expect(
          db.select('SELECT COUNT(*) AS n FROM data_gap').first['n'] as int,
          greaterThan(0),
        );
      },
    );

    test('🔴 앞 세션 대비 60% 넘게 뛰면 판정 멈춤 · PRICE_JUMP 가 data_gap 에 남는다', () async {
      _seedKq(db);
      _krHistory(feed, plan);
      for (final PriceAdjust a in <PriceAdjust>[
        PriceAdjust.adjusted,
        PriceAdjust.raw,
      ]) {
        feed.history[('411060', a)] = <QuoteBar>[
          _bar('2026-10-27', 100),
          _bar('2026-10-28', 101),
          _bar('2026-10-29', 200),
        ];
      }
      final DailyDataReport r = await DailyDataJob(
        db,
        collector: collector(),
        kr: _kr,
        clock: clock,
        krSymbols: plan,
      ).run(const TradeDate('2026-10-29'));
      expect(r.failedKeys, isEmpty);
      expect(r.verdict.proceed, isFalse);
      expect(r.verdict.issues.map((DataIssue i) => i.cause), <DataGapCause>[
        DataGapCause.priceJump,
      ]);
      expect(
        db
            .select(
              "SELECT COUNT(*) AS n FROM data_gap WHERE reason_code = 'PRICE_JUMP'",
            )
            .first['n'],
        1,
      );
    });

    test('수집은 됐는데 그날 행이 없다 = 판정 멈춤만으로도 P1 코드 · 판정 사유', () async {
      _seedKq(db);
      _krHistory(feed, plan);
      for (final PriceAdjust a in <PriceAdjust>[
        PriceAdjust.adjusted,
        PriceAdjust.raw,
      ]) {
        feed.history[('411060', a)] = <QuoteBar>[
          _bar('2026-10-27', 100),
          _bar('2026-10-28', 101),
        ];
      }
      final DailyDataReport r = await DailyDataJob(
        db,
        collector: collector(),
        kr: _kr,
        clock: clock,
        krSymbols: plan,
      ).run(const TradeDate('2026-10-29'));
      expect(r.failedKeys, isEmpty);
      expect(r.verdict.proceed, isFalse);
      expect(r.verdict.issues.map((DataIssue i) => i.key), <String>['411060']);
      expect(r.alerts, <String>{AlertCodes.dataSourceDown});
    });

    test(
      'KQ11 시드 없음(StateError) = 던지지 않고 실패로 센다 · 계획 종목 없음 = ArgumentError',
      () async {
        _krHistory(feed, plan);
        final DailyDataReport r = await DailyDataJob(
          db,
          collector: collector(),
          kr: _kr,
          clock: clock,
          krSymbols: plan,
        ).run(const TradeDate('2026-10-29'));
        expect(r.failedKeys, <String>[MarketSymbols.kosdaq]);
        expect(r.results.first.detail, 'StateError');
        expect(r.alerts, <String>{AlertCodes.dataSourceDown});
        expect(
          () => DailyDataJob(
            db,
            collector: collector(),
            kr: _kr,
            clock: clock,
            krSymbols: const <String>[],
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('us_data(F4)', () {
    test('US 국면 대상 4만 · 매크로 실패 = P1 코드(시세는 모은다)', () async {
      final UsDataJob job = UsDataJob(
        collector: collector(),
        macro: MacroCollector(
          db,
          fred: FredClient(
            MockClient((http.Request r) async => http.Response('down', 503)),
          ),
          ofr: OfrClient(
            MockClient((http.Request r) async => http.Response('down', 503)),
          ),
          clock: clock,
        ),
      );
      expect(job.targets.map((QuoteTarget t) => t.market).toSet(), <Market>{
        Market.us,
      });
      expect(job.targets, hasLength(4));
      final UsDataReport r = await job.run(const TradeDate('2026-10-28'));
      expect(r.quotes, hasLength(4));
      expect(r.alerts, <String>{AlertCodes.dataSourceDown});
      expect(feed.calls.where((String c) => c.startsWith('KR:')), isEmpty);
    });

    test('시세는 다 받았고 매크로만 실패 = 매크로 실패 하나로도 P1 코드', () async {
      final SqliteMarketStore s = SqliteMarketStore(db);
      for (final String sym in <String>[
        MarketSymbols.gspc,
        MarketSymbols.spy,
      ]) {
        s.insertBars(
          'US',
          sym,
          <PriceBar>[
            const PriceBar(
              tradeDate: '2026-10-26',
              open: 10,
              high: 11,
              low: 9,
              close: 10,
              volume: 5,
            ),
          ],
          source: MarketDataSource.seedBundle,
          fetchedAt: _seedAt,
        );
        feed.history[(sym, PriceAdjust.raw)] = <QuoteBar>[
          _bar('2026-10-26', 10),
          _bar('2026-10-27', 11),
          _bar('2026-10-28', 12),
        ];
      }
      for (final String id in <String>[
        MarketSeriesIds.spyAdjClose,
        MarketSeriesIds.rspAdjClose,
      ]) {
        s.insertSeries(
          id,
          const <SeriesObs>[SeriesObs('2026-10-26', 10)],
          source: MarketDataSource.seedBundle,
          fetchedAt: _seedAt,
        );
      }
      for (final String sym in <String>[MarketSymbols.spy, 'RSP']) {
        feed.history[(sym, PriceAdjust.adjusted)] = <QuoteBar>[
          _bar('2026-10-26', 10),
          _bar('2026-10-27', 10.5),
          _bar('2026-10-28', 11),
        ];
      }
      clock.t = _kst(10, 29, 7, 30);
      final UsDataReport r = await UsDataJob(
        collector: collector(),
        macro: MacroCollector(
          db,
          fred: FredClient(
            MockClient((http.Request r) async => http.Response('down', 503)),
          ),
          ofr: OfrClient(
            MockClient((http.Request r) async => http.Response('down', 503)),
          ),
          clock: clock,
        ),
      ).run(const TradeDate('2026-10-28'));
      expect(r.quotes.where((QuoteCollectResult q) => q.failed), isEmpty);
      expect(r.seriesFailed, isTrue);
      expect(r.alerts, <String>{AlertCodes.dataSourceDown});
    });
  });

  group('🆕 R497(미결 730) 응답은 정상인데 새 값이 멈춘 지표 — 점수에서 빠지기 시작한 날 한 번만 말한다', () {
    late _MacroWorld macro;

    /// 끝난 미국 세션 [day] 의 이튿날 07:30(KST).
    void morningAfter(String day) =>
        clock.t = DateTime.parse('${plusDays(day, 1)}T07:30:00Z')
            .subtract(const Duration(hours: 9));

    Future<UsDataReport> after(String day) {
      morningAfter(day);
      return UsDataJob(
        collector: collector(),
        macro: macro.collector(db),
      ).run(TradeDate(day));
    }

    List<String> sessions(String from, String to) => <String>[
      for (String d = from; d.compareTo(to) <= 0; d = plusDays(d, 1))
        if (_us.isSession(TradeDate(d))) d,
    ];

    /// [from]~[to] 의 미국 세션마다 아침에 돈다 → 말한 날과 빠진 지표.
    Future<Map<String, List<String>>> walk(String from, String to) async {
      final Map<String, List<String>> said = <String, List<String>>{};
      for (final String d in sessions(from, to)) {
        final UsDataReport r = await after(d);
        expect(r.seriesFailed, isFalse, reason: d);
        expect(
          r.series.where((SeriesCollectResult x) => x.failed),
          isEmpty,
          reason: '$d — 응답은 늘 정상이다',
        );
        expect(
          r.alerts,
          r.dropped.isEmpty ? isEmpty : <String>{AlertCodes.dataSourceDown},
          reason: d,
        );
        if (r.dropped.isNotEmpty) said[d] = r.dropped;
      }
      return said;
    }

    /// 저장된 것으로 계산한 [name] 의 마지막 날 원지표(상한을 건 뒤 = 국면이 쓰는 값).
    double? used(String name) {
      final RegimeSources s = SqliteMarketStore(db).regimeSources();
      return applyFreshnessCaps(s, regimeRawIndicators(s))[name]!.last;
    }

    setUp(() {
      macro = _MacroWorld(clock);
      morningAfter('2026-09-30');
      _seedUs(db, '2026-09-30');
      macro.seed(db);
      _usHistory(feed, sessions('2026-09-30', '2027-01-29'));
    });

    test(
      '🔴 평소 넉 달(추수감사절 · 성탄 · 새해 · 채권 시장만 쉬는 날 · 한 달에 한 번 나오는 지표)은 조용하다',
      () async {
        expect(await walk('2026-10-01', '2027-01-28'), isEmpty);
        expect(SqliteGapStore(db).all(), isEmpty);
      },
    );

    for (final (
          String id,
          String lastObs,
          String day,
          List<String> names,
          String until,
        )
        in <(String, String, String, List<String>, String)>[
          // 날마다 나오는 것 = 다섯 세션까지는 앞 값을 쓰고 여섯 세션째(11-09) 빠진다.
          (
            MarketSeriesIds.vix,
            '2026-10-30',
            '2026-11-09',
            <String>['vix_level', 'vix_term'],
            '2026-12-04',
          ),
          (
            MarketSeriesIds.vix3m,
            '2026-10-30',
            '2026-11-09',
            <String>['vix_term'],
            '2026-12-04',
          ),
          (
            MarketSeriesIds.t10y3m,
            '2026-10-30',
            '2026-11-09',
            <String>['yield_curve'],
            '2026-12-04',
          ),
          (
            MarketSeriesIds.ofrFsi,
            '2026-10-30',
            '2026-11-09',
            <String>['ofr_fsi'],
            '2026-12-04',
          ),
          // 주마다 = 발표 지연 7일 + 21일(11-27) 뒤 첫 세션.
          (
            MarketSeriesIds.nfci,
            '2026-10-30',
            '2026-11-30',
            <String>['nfci'],
            '2026-12-31',
          ),
          // 달마다 = 발표 지연(55일 · 40일) + 45일 뒤 첫 세션.
          (
            MarketSeriesIds.cfnaiMa3,
            '2026-08-01',
            '2026-11-10',
            <String>['cfnai_ma3'],
            '2026-12-31',
          ),
          (
            MarketSeriesIds.sahm,
            '2026-10-01',
            '2026-12-28',
            <String>['sahm'],
            '2027-01-28',
          ),
        ]) {
      test('🔴 $id 가 멈췄다 — $day 한 번만 P1 · 그 앞뒤는 조용하다', () async {
        macro.stopped[id] = lastObs;
        final List<String> before = sessions('2026-10-01', minusOneDay(day));
        expect(await walk(before.first, before.last), isEmpty);
        for (final String n in names) {
          expect(used(n), isNotNull, reason: '$n — 앞날까지는 점수에 든다');
        }
        expect(await walk(day, day), <String, List<String>>{day: names});
        for (final String n in names) {
          expect(used(n), isNull, reason: '$n — 말한 날 = 점수에서 빠진 첫날');
        }
        expect(await walk(plusDays(day, 1), until), isEmpty);
        expect(
          <String>[
            for (final StoredGap g in SqliteGapStore(db).all())
              '${g.gapId} ~${g.toDate}',
          ],
          <String>[
            for (final String n in names)
              'regime:$n:$day:MISSING_ROW ~${sessions(day, until).last}',
          ],
          reason: '빠진 동안이 한 줄로 남는다',
        );
      });
    }

    test('값이 다시 오면 조용하고, 다시 멈추면 다시 한 번 말한다', () async {
      macro.stopped[MarketSeriesIds.vix] = '2026-10-30';
      final Map<String, List<String>> said = await walk(
        '2026-10-01',
        '2026-11-13',
      );
      macro.stopped.clear();
      said.addAll(await walk('2026-11-16', '2026-11-20'));
      macro.stopped[MarketSeriesIds.vix] = '2026-11-20';
      said.addAll(await walk('2026-11-23', '2026-12-18'));
      // 11-26 은 쉬는 날이라 세지 않는다(23 · 24 · 25 · 27 · 30 = 다섯).
      expect(said.keys, <String>['2026-11-09', '2026-12-01']);
    });

    test(
      '🔴 멈춘 동안의 값이 영영 안 채워져도 새 값이 오면 끝난 일이다 — 조용하고, 다시 멈추면 다시 말한다',
      () async {
        macro.skipped[MarketSeriesIds.vix] = ('2026-10-31', '2026-11-12');
        expect(await walk('2026-11-05', '2026-11-25'), <String, List<String>>{
          '2026-11-09': <String>['vix_level', 'vix_term'],
        });
        final RegimeSources s = SqliteMarketStore(db).regimeSources();
        expect(regimeStaleDays(s)['vix_level'], <String>[
          '2026-11-09',
          '2026-11-10',
          '2026-11-11',
          '2026-11-12',
        ], reason: '지난 빈자리는 그대로 남아 있다');
        expect(
          SqliteGapStore(db).all().map((StoredGap g) => g.toDate).toSet(),
          <String>{'2026-11-12'},
          reason: '끝난 일의 끝날은 늘지 않는다',
        );
        // 11-26 은 쉬는 날 — 27 · 30 · 1 · 2 · 3 = 다섯.
        macro.stopped[MarketSeriesIds.vix] = '2026-11-25';
        expect(await walk('2026-11-27', '2026-12-08'), <String, List<String>>{
          '2026-12-04': <String>['vix_level', 'vix_term'],
        });
      },
    );

    test('🔴 날마다 엿새 넘게 늦는 원천 — 날마다 울리지 않는다(처음 한 번)', () async {
      macro.late[MarketSeriesIds.vix] = 9;
      final Map<String, List<String>> said = await walk(
        '2026-10-01',
        '2026-11-20',
      );
      expect(said, hasLength(1));
      expect(used('vix_level'), isNull, reason: '그동안 늘 빠져 있다');
    });

    test('🔴 빠진 날 아침에 폰이 꺼져 있었다 — 켜진 첫 아침에 말하고 그 뒤는 조용하다', () async {
      macro.stopped[MarketSeriesIds.t10y3m] = '2026-10-30';
      expect(await walk('2026-10-01', '2026-11-06'), isEmpty);
      expect(await walk('2026-11-12', '2026-11-30'), <String, List<String>>{
        '2026-11-12': <String>['yield_curve'],
      });
      expect(
        SqliteGapStore(db).all().single.gapId,
        'regime:yield_curve:2026-11-09:MISSING_ROW',
        reason: '적힌 첫날은 켜진 날이 아니라 빠진 날이다',
      );
    });

    test('🔴 빠져 있는 동안 폰이 며칠 꺼졌다 켜져도 다시 말하지 않는다', () async {
      macro.stopped[MarketSeriesIds.t10y3m] = '2026-10-30';
      expect((await walk('2026-11-05', '2026-11-09')).keys, <String>[
        '2026-11-09',
      ]);
      expect(await walk('2026-11-16', '2026-11-18'), isEmpty);
      expect(SqliteGapStore(db).all().single.toDate, '2026-11-18');
    });

    test('다른 지표가 나중에 따로 빠지면 그것도 한 번 말한다', () async {
      macro.stopped[MarketSeriesIds.vix3m] = '2026-10-30';
      macro.stopped[MarketSeriesIds.t10y3m] = '2026-11-03';
      expect(await walk('2026-11-05', '2026-11-20'), <String, List<String>>{
        '2026-11-09': <String>['vix_term'],
        '2026-11-12': <String>['yield_curve'],
      });
    });

    test(
      '🔴 그날 아침을 다시 돌면 같은 답이다(적고 나서 알리기 전에 앱이 죽어도 잃지 않는다 · 알림은 한국 날마다 하나로 묶인다)',
      () async {
        macro.stopped[MarketSeriesIds.vix3m] = '2026-10-30';
        await walk('2026-10-01', '2026-11-06');
        expect((await after('2026-11-09')).dropped, <String>['vix_term']);
        expect((await after('2026-11-09')).dropped, <String>['vix_term']);
        clock.t = clock.t.add(const Duration(days: 1));
        final UsDataReport next = await UsDataJob(
          collector: collector(),
          macro: macro.collector(db),
        ).run(const TradeDate('2026-11-09'));
        expect(next.dropped, isEmpty, reason: '이튿날은 이미 말한 일이다');
      },
    );

    test('🔴 계획 앞 다시 받기가 그날 시세를 먼저 채웠어도 다음 us_data 가 말한다', () async {
      macro.stopped[MarketSeriesIds.vix3m] = '2026-10-30';
      await walk('2026-10-01', '2026-11-06');
      morningAfter('2026-11-09');
      for (final QuoteTarget t in kRegimeQuoteTargets) {
        if (t.market == Market.us) await collector().collectOne(t);
      }
      final UsDataReport r = await after('2026-11-09');
      expect(
        r.quotes.every((QuoteCollectResult q) => q.upToDate),
        isTrue,
        reason: '시세는 이미 있다',
      );
      expect(r.dropped, <String>['vix_term']);
      expect(r.alerts, <String>{AlertCodes.dataSourceDown});
    });
  });

  group('🆕 R463(미결 661) 받았다는데 그날 줄이 없다 — 이틀 이어지거나 월말 계획에 쓰일 날이면 말한다', () {
    UsDataJob us() => UsDataJob(collector: collector(), macro: _QuietMacro());

    /// KST [at] 아침에 돈다(세션일 = 앞 날).
    Future<UsDataReport> runAt(DateTime kst) {
      clock.t = kst.subtract(const Duration(hours: 9));
      return us().run(
        TradeDate(minusOneDay(kst.toIso8601String().substring(0, 10))),
      );
    }

    test(
      '하루만 비면 조용하다(원천이 하루 늦는 것과 못 가른다) → 이틀째도 비면 P1 → 채워지면 다시 조용하다',
      () async {
        _seedUs(db, '2026-10-26');
        _usHistory(feed, <String>['2026-10-26']);
        final UsDataReport first = await runAt(
          DateTime.utc(2026, 10, 28, 7, 30),
        );
        expect(
          first.quotes.map((QuoteCollectResult q) => q.outcome).toSet(),
          <FetchOutcome>{FetchOutcome.empty},
        );
        expect(first.quotes.first.behind, <String>['2026-10-27']);
        expect(first.alerts, isEmpty);
        expect(SqliteGapStore(db).all(), hasLength(4), reason: '빠진 날은 적는다');

        final UsDataReport second = await runAt(
          DateTime.utc(2026, 10, 29, 7, 30),
        );
        expect(
          second.quotes.where((QuoteCollectResult q) => q.failed),
          isEmpty,
        );
        expect(second.quotes.first.behind, <String>[
          '2026-10-27',
          '2026-10-28',
        ]);
        expect(second.alerts, <String>{AlertCodes.dataSourceDown});

        _usHistory(feed, <String>[
          '2026-10-26',
          '2026-10-27',
          '2026-10-28',
          '2026-10-29',
        ]);
        final UsDataReport healed = await runAt(
          DateTime.utc(2026, 10, 30, 7, 30),
        );
        expect(healed.quotes.first.behind, isEmpty);
        expect(healed.alerts, isEmpty);
      },
    );

    for (final (int i, (String, PriceAdjust) k) in _usFour.indexed) {
      final String key = kRegimeQuoteTargets[i].key;
      test('🔴 넷 가운데 $key 하나만 이틀 비어도 P1', () async {
        _seedUs(db, '2026-10-26');
        _usHistory(feed, <String>['2026-10-26', '2026-10-27', '2026-10-28']);
        feed.history[k] = <QuoteBar>[_bar('2026-10-26', 10)];
        final UsDataReport r = await runAt(DateTime.utc(2026, 10, 29, 7, 30));
        expect(
          <String>[
            for (final QuoteCollectResult q in r.quotes)
              if (q.behind.isNotEmpty) q.key,
          ],
          <String>[key],
        );
        expect(r.alerts, <String>{AlertCodes.dataSourceDown});
      });
    }

    test('원천이 날마다 하루씩 늦으면(어제 줄은 오고 오늘 줄은 없다) 울리지 않는다', () async {
      _seedUs(db, '2026-10-19');
      for (final (int day, String had) in <(int, String)>[
        (21, '2026-10-19'),
        (22, '2026-10-20'),
        (23, '2026-10-21'),
        (24, '2026-10-22'),
        (27, '2026-10-23'),
        (28, '2026-10-26'),
        (29, '2026-10-27'),
      ]) {
        _usHistory(feed, <String>[
          for (
            String d = '2026-10-19';
            d.compareTo(had) <= 0;
            d = plusDays(d, 1)
          )
            if (_us.isSession(TradeDate(d))) d,
        ]);
        final UsDataReport r = await runAt(DateTime.utc(2026, 10, day, 7, 30));
        expect(r.quotes.first.behind, hasLength(1), reason: '$day');
        expect(r.alerts, isEmpty, reason: '$day');
      }
    });

    test(
      '🔴 01-29(금) = 1월 월말 계획의 국면 — 하루만 비어도 토요일 아침에 말한다(계획은 02-01 08:00)',
      () async {
        for (final (int i, (String, PriceAdjust) k) in _usFour.indexed) {
          final Database one = openLocalLedger(
            (Directory('${dir.path}/$i')..createSync()).path,
            RunMode.live,
          );
          addTearDown(one.close);
          _seedUs(one, '2027-01-28');
          _usHistory(feed, <String>['2027-01-28', '2027-01-29']);
          feed.history[k] = <QuoteBar>[_bar('2027-01-28', 10)];
          clock.t = DateTime.utc(2027, 1, 29, 22, 30); // 01-30(토) 07:30 KST
          final UsDataReport r = await UsDataJob(
            collector: QuoteCollector(
              one,
              feed: feed,
              clock: clock,
              kr: _kr,
              us: _us,
            ),
            macro: _QuietMacro(),
          ).run(const TradeDate('2027-01-29'));
          expect(r.alerts, <String>{AlertCodes.dataSourceDown}, reason: '$k');
        }
      },
    );

    test(
      '월말에 쓰일 날만 특별하다 — 그 앞날(01-28) · 한국 월말 뒤의 미국 날(12-31)은 하루로는 조용하다',
      () async {
        _seedUs(db, '2026-12-29');
        _usHistory(feed, <String>['2026-12-29']);
        // 한국 12월 마지막 세션 = 12-30 → 미국 12-30 이 쓰인다.
        expect(
          (await runAt(DateTime.utc(2026, 12, 31, 7, 30))).alerts,
          <String>{AlertCodes.dataSourceDown},
        );
        _usHistory(feed, <String>['2026-12-29', '2026-12-30']);
        final UsDataReport after = await runAt(DateTime.utc(2027, 1, 1, 7, 30));
        expect(after.quotes.first.behind, <String>['2026-12-31']);
        expect(after.alerts, isEmpty);

        _usHistory(feed, <String>[
          for (String d = '2026-12-29'; d != '2027-01-28'; d = plusDays(d, 1))
            if (_us.isSession(TradeDate(d))) d,
        ]);
        final UsDataReport eve = await runAt(DateTime.utc(2027, 1, 29, 7, 30));
        expect(eve.quotes.first.behind, <String>['2027-01-28']);
        expect(eve.alerts, isEmpty);
      },
    );

    test(
      '🔴 월말에 쓰일 날(12-30)이 비고 뒷날(12-31) 줄만 와도 말한다 — 한 번만(다시 묻는 창이 지나갔다)',
      () async {
        _seedUs(db, '2026-12-29');
        _usHistory(feed, <String>['2026-12-29', '2026-12-31']);
        final UsDataReport r = await runAt(DateTime.utc(2027, 1, 1, 7, 30));
        expect(r.quotes.first.behind, isEmpty);
        expect(r.alerts, <String>{AlertCodes.dataSourceDown});
        _usHistory(feed, <String>['2026-12-31', '2027-01-04']);
        expect((await runAt(DateTime.utc(2027, 1, 5, 7, 30))).alerts, isEmpty);
      },
    );

    test('🔴 월말이 미국 휴장(05-31)이면 그 앞 세션(05-28)이 쓰일 날이다', () async {
      _seedUs(db, '2027-05-27');
      _usHistory(feed, <String>['2027-05-27']);
      expect((await runAt(DateTime.utc(2027, 5, 29, 7, 30))).alerts, <String>{
        AlertCodes.dataSourceDown,
      });
    });

    test(
      '쉬는 날은 세지 않는다(11-26 추수감사절 + 11-27 하루 = 하루) · 이미 가진 날은 묻지도 않는다',
      () async {
        _seedUs(db, '2026-11-25');
        _usHistory(feed, <String>['2026-11-25']);
        expect(
          (await runAt(DateTime.utc(2026, 11, 27, 7, 30))).alerts,
          isEmpty,
          reason: '미국이 쉰 아침',
        );
        expect(feed.calls, isEmpty);
        final UsDataReport r = await runAt(DateTime.utc(2026, 11, 28, 7, 30));
        expect(r.quotes.first.behind, <String>['2026-11-27']);
        expect(r.alerts, isEmpty);
      },
    );

    test('가운데 하루가 빠졌어도 뒷날 줄이 왔으면 «이어 빈 것»이 아니다(적기만 한다)', () async {
      _seedUs(db, '2026-10-26');
      _usHistory(feed, <String>['2026-10-26', '2026-10-28']);
      final UsDataReport r = await runAt(DateTime.utc(2026, 10, 29, 7, 30));
      expect(r.quotes.first.gapIds, hasLength(1));
      expect(r.quotes.first.behind, isEmpty);
      expect(r.alerts, isEmpty);
    });

    test('줄은 왔는데 값이 모자라 버린 날도 빈 날이다', () async {
      _seedUs(db, '2026-10-26');
      _usHistory(feed, <String>['2026-10-26', '2026-10-27', '2026-10-28']);
      feed.history[_usFour.first] = <QuoteBar>[
        for (final String d in <String>['2026-10-27', '2026-10-28'])
          QuoteBar(date: d, close: 10),
      ];
      final UsDataReport r = await runAt(DateTime.utc(2026, 10, 29, 7, 30));
      expect(r.quotes.first.write!.rejected, hasLength(2));
      expect(r.alerts, <String>{AlertCodes.dataSourceDown});
    });

    test('KQ11(계획 종목이 아니라 하루 판정이 못 본다) — 하루 = 조용 · 이틀 = P1', () async {
      const List<String> plan = <String>['133690', '411060'];
      _seedKq(db);
      _krHistory(feed, plan);
      feed.history[(MarketSymbols.kosdaq, PriceAdjust.raw)] = <QuoteBar>[
        _bar('2026-10-27', 10),
      ];
      Future<DailyDataReport> on(int day) {
        clock.t = _kst(10, day, 18, 30);
        return DailyDataJob(
          db,
          collector: collector(),
          kr: _kr,
          clock: clock,
          krSymbols: plan,
        ).run(TradeDate('2026-10-$day'));
      }

      final DailyDataReport first = await on(28);
      expect(first.results.first.behind, <String>['2026-10-28']);
      expect(first.verdict.proceed, isTrue);
      expect(first.alerts, isEmpty);
      final DailyDataReport second = await on(29);
      expect(second.failedKeys, isEmpty);
      expect(second.verdict.proceed, isTrue);
      expect(second.alerts, <String>{AlertCodes.dataSourceDown});
    });

    test('KQ11 은 월말(10-30)이라도 하루로는 조용하다 — 월말 계획의 국면이 아니다', () async {
      const List<String> plan = <String>['133690', '411060'];
      _seedKq(db);
      for (final String s in plan) {
        for (final PriceAdjust a in PriceAdjust.values) {
          feed.history[(s, a)] = <QuoteBar>[
            _bar('2026-10-29', 100),
            _bar('2026-10-30', 100),
          ];
        }
      }
      feed.history[(MarketSymbols.kosdaq, PriceAdjust.raw)] = <QuoteBar>[
        for (final String d in <String>[
          '2026-10-27',
          '2026-10-28',
          '2026-10-29',
        ])
          _bar(d, 10),
      ];
      clock.t = _kst(10, 30, 18, 30);
      final DailyDataReport r = await DailyDataJob(
        db,
        collector: collector(),
        kr: _kr,
        clock: clock,
        krSymbols: plan,
      ).run(const TradeDate('2026-10-30'));
      expect(r.results.first.behind, <String>['2026-10-30']);
      expect(r.verdict.proceed, isTrue);
      expect(r.alerts, isEmpty);
    });
  });

  group('daily_signal(F5)', () {
    test('시드 → 국면 계산 · LIVE 로 덧붙이기 · 다시 돌리면 0', () async {
      final Map<String, List<int>> gz = <String, List<int>>{
        for (final SeedFile f in kSeedFiles)
          f.fileName: File('assets/seed/${f.fileName}').readAsBytesSync(),
      };
      importSeedBundle(db, gz, importedAt: _seedAt);
      final DailySignalJob job = DailySignalJob(db, configHash: 'cfg_p0s');
      final DailySignalReport a = await job.run(const TradeDate('2026-08-14'));
      expect(a.written, greaterThan(10000));
      expect(a.lastDate, kSeedAsOf);
      expect(a.last, isNotNull);
      expect(a.alerts, isEmpty);
      final Map<String, Object?> row = SqliteRegimeStore(db).row(kSeedAsOf)!;
      expect((row['source'], row['config_hash']), ('LIVE', 'cfg_p0s'));
      expect(row['direction_state'], a.last!.directionState.code);
      final DailySignalReport b = await job.run(const TradeDate('2026-08-14'));
      expect(b.written, 0);
    });

    // 🆕 E14c1(X2-4 · R70 D5 · R73 K7) — 앞 행까지 미리 써 두고(untilDate) 잡을 돌린다.
    Future<(SqliteRegimeStore, List<String>)> seeded(int missing) async {
      final Map<String, List<int>> gz = <String, List<int>>{
        for (final SeedFile f in kSeedFiles)
          f.fileName: File('assets/seed/${f.fileName}').readAsBytesSync(),
      };
      importSeedBundle(db, gz, importedAt: _seedAt);
      final RegimeSources s = SqliteMarketStore(db).regimeSources();
      final RegimeComputation c = computeRegime(
        s,
        raw: applyFreshnessCaps(s, regimeRawIndicators(s)),
      );
      final SqliteRegimeStore store = SqliteRegimeStore(db);
      final int n = c.calendar.length;
      final int pre = store.writeComputation(
        c,
        fromDate: c.calendar.first,
        untilDate: c.calendar[n - missing],
        source: RegimeRowSource.live,
        configHash: 'cfg_p0s',
      );
      expect(pre, n - missing);
      expect(store.lastDate(), c.calendar[n - missing - 1]);
      return (store, c.calendar.sublist(n - missing));
    }

    test(
      '🆕 E14c1 갭 뒤 = 이 회차가 새로 쓰는 행 가운데 가장 늦은 날만 LIVE · 그 앞은 BACKFILL',
      () async {
        final (SqliteRegimeStore store, List<String> days) = await seeded(3);
        final DailySignalReport r = await DailySignalJob(
          db,
          configHash: 'cfg_p0s',
        ).run(const TradeDate('2026-08-14'));
        expect(r.written, 3);
        expect(r.lastDate, days.last);
        expect(
          <Object?>[for (final String d in days) store.row(d)!['source']],
          <String>['BACKFILL', 'BACKFILL', 'LIVE'],
        );
        expect(store.row(days.first)!['config_hash'], 'cfg_p0s');
      },
    );

    test('🆕 E14c1 평시 = 새 행 1 = LIVE', () async {
      final (SqliteRegimeStore store, List<String> days) = await seeded(1);
      final DailySignalReport r = await DailySignalJob(
        db,
        configHash: 'cfg_p0s',
      ).run(const TradeDate('2026-08-14'));
      expect(r.written, 1);
      expect(store.row(days.single)!['source'], 'LIVE');
    });
  });

  group('equity_snapshot(F6~F9)', () {
    EquitySnapshotJob job({
      Map<String, AccountBroker>? cash,
      List<LedgerHolding> held = const <LedgerHolding>[
        LedgerHolding('P0S_B', '133690', 1),
      ],
    }) => EquitySnapshotJob(
      db,
      cash:
          cash ??
          <String, AccountBroker>{
            'main': FakeOrderBroker(cashKrw: Decimal.parse('49832955')),
          },
      accountByStrategy: const <String, String>{
        'P0S_B': 'main',
        'P0S_C': 'main',
      },
      mode: RunMode.live,
      holdings: () async => held,
      clock: clock,
    );

    test('원가 종가 × 보유 + D+2 현금 · 모드 칸 LIVE · 행 = 되읽은 값', () async {
      _price(db, '133690', '2026-11-04', 167000);
      _regime(db, '2026-11-03', 'BULL', 60);
      final EquitySnapshotReport r = await job().run(
        const TradeDate('2026-11-04'),
      );
      expect(r.row.totalEquity, 49999955.0);
      expect((r.row.positionsValue, r.row.cashKrw), (167000.0, 49832955.0));
      expect((r.row.highWaterMark, r.row.drawdown), (49999955.0, 0.0));
      expect(r.row.breakerLevel, BreakerLevel.normal);
      expect(r.alerts, isEmpty);
      final SqliteEquitySnapshotStore s = SqliteEquitySnapshotStore(
        db,
        mode: RunMode.live,
      );
      expect(s.at('2026-11-04'), r.row);
      expect(
        db
            .select(
              "SELECT mode FROM equity_snapshot WHERE trade_date = '2026-11-04'",
            )
            .first['mode'],
        'LIVE',
      );
    });

    test('🆕 E13d1 STOPPED 진입 = SEV1 1건(기한 3일 · 한 트랜잭션) · 제안 알림 · 다시 돌려도 1건 · 다음 날 = 새 건 0 · 재개 행 = HALTED(R60 B3 · B5)', () async {
      _snapshot(db, '2026-11-03', 'NORMAL', hwm: 100000000, dd: 0);
      for (final String day in <String>[
        '2026-11-04',
        '2026-11-05',
        '2026-11-06',
      ]) {
        _price(db, '133690', day, 167000);
      }
      EquitySnapshotReport r = await job().run(const TradeDate('2026-11-04'));
      expect(
        (r.row.breakerLevel, r.stoppedEnteredToday, r.incidentId),
        (BreakerLevel.stopped, true, 'SEV1-BREAKER_STOPPED-2026-11-04'),
      );
      expect(r.alerts, <String>{'BREAKER_STOPPED'});
      final Row i = db.select('SELECT * FROM incidents').single;
      expect(
        (
          i['severity'],
          i['category'],
          i['occurred_at'],
          i['due_at'],
          i['resolved_at'],
          i['postmortem'],
        ),
        (
          'SEV1',
          'BREAKER_STOPPED',
          clock.t.toIso8601String(),
          clock.t.add(const Duration(days: 3)).toIso8601String(),
          null,
          null,
        ),
      );
      expect(
        i['description'] as String,
        startsWith('2026-11-04 낙폭 -50.00%: 서킷브레이커 정지 진입'),
      );
      r = await job().run(const TradeDate('2026-11-04'));
      expect(db.select('SELECT * FROM incidents'), hasLength(1));
      r = await job().run(const TradeDate('2026-11-05'));
      expect(
        (r.row.breakerLevel, r.stoppedEnteredToday, r.incidentId),
        (BreakerLevel.stopped, false, null),
      );
      expect(r.alerts, isEmpty);
      db.execute(
        "INSERT INTO breaker_release (release_id, trade_date, decision_id, created_at) VALUES ('BR-1', '2026-11-06', 'J-B', 't')",
      );
      r = await job().run(const TradeDate('2026-11-06'));
      expect(r.row.breakerLevel, BreakerLevel.halted);
      expect(db.select('SELECT * FROM incidents'), hasLength(1));
    });

    test('같은 날 다시 = 덮어쓴다(행 1) · HWM 은 앞 날 행으로 · 다음 날 내려가면 dd', () async {
      _price(db, '133690', '2026-11-04', 167000);
      _price(db, '133690', '2026-11-05', 100000);
      await job().run(const TradeDate('2026-11-04'));
      await job(
        cash: <String, AccountBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.parse('1000')),
        },
      ).run(const TradeDate('2026-11-04'));
      expect(
        db.select('SELECT COUNT(*) AS n FROM equity_snapshot').first['n'],
        1,
      );
      final SqliteEquitySnapshotStore s = SqliteEquitySnapshotStore(
        db,
        mode: RunMode.live,
      );
      expect(s.at('2026-11-04')!.highWaterMark, 168000.0);
      final EquitySnapshotReport d = await job(
        cash: <String, AccountBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.parse('1000')),
        },
      ).run(const TradeDate('2026-11-05'));
      expect(d.row.highWaterMark, 168000.0);
      expect(d.row.drawdown, closeTo(101000 / 168000 - 1, 1e-12));
      expect(
        s.before('2026-11-06').map((EquitySnapshotRow r) => r.tradeDate),
        <String>['2026-11-04', '2026-11-05'],
      );
    });

    test('🔴 종가 없음 · 현금 실패 = EquitySnapshotError · 행을 쓰지 않는다', () async {
      await expectLater(
        job().run(const TradeDate('2026-11-06')),
        throwsA(isA<EquitySnapshotError>()),
      );
      _price(db, '133690', '2026-11-06', 100);
      await expectLater(
        job(
          cash: <String, AccountBroker>{
            'main': FakeOrderBroker(cashError: StateError('끊김')),
          },
        ).run(const TradeDate('2026-11-06')),
        throwsA(isA<EquitySnapshotError>()),
      );
      expect(
        db.select('SELECT COUNT(*) AS n FROM equity_snapshot').first['n'],
        0,
      );
    });

    test('보유 0 = 현금만 · 국면 조회 = 같은 날짜 포함 as-of(앞 미국 세션)', () async {
      _regime(db, '2026-11-02', 'BEAR', 20);
      _regime(db, '2026-11-03', 'BULL', 70);
      _regime(db, '2026-11-05', 'BEAR', 10);
      final EquitySnapshotReport r = await job(held: const <LedgerHolding>[])
          .run(const TradeDate('2026-11-04'));
      expect((r.row.positionsValue, r.row.totalEquity), (0.0, 49832955.0));
    });

    test('국면 조회 = 같은 날짜 포함 as-of · 앞에 없으면 (null, false) · 순서 무관', () {
      final (double?, bool) Function(String) f = regimeAsOfLookup(
        const <(String, double?, String?)>[
          ('2026-11-05', 10, 'BEAR'),
          ('2026-11-02', 20, 'BEAR'),
          ('2026-11-03', 70, 'BULL'),
        ],
      );
      expect(f('2026-11-04'), (70.0, true));
      expect(f('2026-11-03'), (70.0, true));
      expect(f('2026-11-02'), (20.0, false));
      expect(f('2026-11-01'), (null, false));
      expect(f('2026-11-09'), (10.0, false));
    });

    test('🆕 E13d1 보고 알림 — 진입 = BREAKER_STOPPED · 자격 = STOPPED_RELEASE_ELIGIBLE · 없으면 0', () {
      const EquitySnapshotRow row = EquitySnapshotRow(
        tradeDate: '2026-11-04',
        totalEquity: 1,
        cashKrw: 1,
        positionsValue: 0,
        highWaterMark: 1,
        drawdown: 0,
        breakerLevel: BreakerLevel.stopped,
      );
      expect(
        const EquitySnapshotReport(row, releaseEligibleToday: true).alerts,
        <String>{'STOPPED_RELEASE_ELIGIBLE'},
      );
      expect(
        const EquitySnapshotReport(
          row,
          releaseEligibleToday: true,
          stoppedEnteredToday: true,
        ).alerts,
        <String>{'BREAKER_STOPPED', 'STOPPED_RELEASE_ELIGIBLE'},
      );
      expect(
        const EquitySnapshotReport(row, releaseEligibleToday: false).alerts,
        isEmpty,
      );
    });

    group('🆕 R404(01 §8 미결 504) 결과를 모르는 주문', () {
      int seq = 0;

      /// [day] 에 낸 주문 하나(상태 [status]).
      void intent(
        String status, {
        String day = '2026-11-04',
        String market = 'KR',
        String symbol = '133690',
        String account = 'main',
      }) => db.execute(
        'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
        'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
        "updated_at, mode) VALUES (?, ?, 't', ?, ?, ?, 'P0S_B', 'd', ?, 'BUY', 'LIMIT', 1, 1, ?, 'cfg', 't', 'LIVE')",
        <Object?>['u${++seq}', 'u$seq', day, market, account, symbol, status],
      );

      late FakeOrderBroker broker;
      setUp(() {
        broker = FakeOrderBroker(cashKrw: Decimal.parse('1000'));
        _price(db, '133690', '2026-11-04', 1000);
      });

      /// 11-04 평가 — 쓴 총평가 · 못 썼으면 까닭.
      Future<Object> result({
        List<LedgerHolding> held = const <LedgerHolding>[
          LedgerHolding('P0S_B', '133690', 1),
        ],
      }) async {
        try {
          final EquitySnapshotReport r = await job(
            cash: <String, AccountBroker>{'main': broker},
            held: held,
          ).run(const TradeDate('2026-11-04'));
          return r.row.totalEquity;
        } on EquitySnapshotError catch (e) {
          expect(db.select('SELECT 1 FROM equity_snapshot'), isEmpty);
          return e.reason;
        }
      }

      for (final String status in <String>['SUBMITTED', 'PARTIAL']) {
        test(
          '🔴 열린 주문($status) = 쓰지 않는다 · 지난 날 것도 · 현금 조회 0 · 까닭에 종목 · 계좌 0',
          () async {
            broker.holdings['133690'] = 1;
            intent(status, day: '2026-11-03');
            intent(status);
            expect(await result(), '체결을 아직 확인하지 못한 주문이 2건 있습니다.');
            expect((broker.cashReads, broker.balanceReads), (0, 0));
          },
        );
      }

      test('결과를 아는 주문 · 뒷날 주문 · 다른 시장 = 막지 않는다 · 보유 조회 0(지금과 같은 길)', () async {
        for (final String status in <String>[
          'RESERVED',
          'FILLED',
          'CANCELLED',
          'REJECTED',
          'SKIPPED',
          'EXPIRED',
        ]) {
          intent(status);
        }
        intent('SUBMITTED', day: '2026-11-05');
        intent('UNKNOWN', day: '2026-11-05');
        intent('SUBMITTED', market: 'US');
        expect(await result(), 2000.0);
        expect(broker.balanceReads, 0);
      });

      for (final String status in <String>['UNKNOWN', 'SUBMITTING']) {
        test(
          '🔴 $status = 증권사 보유가 장부와 같으면 쓴다(계좌 안 전략 합 · 조회는 계좌마다 한 번)',
          () async {
            _price(db, '411060', '2026-11-04', 100);
            broker.holdings['133690'] = 3;
            intent(status);
            intent(status, day: '2026-10-01');
            intent(status, symbol: '411060');
            expect(
              await result(
                held: const <LedgerHolding>[
                  LedgerHolding('P0S_B', '133690', 1),
                  LedgerHolding('P0S_C', '133690', 2),
                ],
              ),
              4000.0,
            );
            expect(broker.balanceReads, 1);
          },
        );

        test('🔴 $status = 증권사에 더 있거나 덜 있거나 못 읽으면 쓰지 않는다', () async {
          intent(status);
          // 처음 = 증권사 잔고에 그 종목 줄이 아예 없다.
          for (final int? atBroker in <int?>[null, 0, 2]) {
            if (atBroker != null) broker.holdings['133690'] = atBroker;
            expect(await result(), '결과를 모르는 주문이 있고 장부와 증권사의 보유 수량이 다릅니다.');
          }
          broker
            ..holdings['133690'] = 1
            ..balanceError = StateError('끊김 133690');
          expect(await result(), '결과를 모르는 주문이 있는데 증권사의 보유 수량을 읽지 못했습니다.');
        });
      }

      test('🔴 모르는 주문의 계좌가 설정에 없으면 쓰지 않는다 · 다른 계좌의 보유를 빌리지 않는다', () async {
        intent('UNKNOWN', account: 'gone');
        expect(await result(), '결과를 모르는 주문이 있는데 증권사의 보유 수량을 읽지 못했습니다.');
        db.execute('DELETE FROM order_intents');
        intent('UNKNOWN');
        broker.holdings['133690'] = 1;
        // 장부의 1주는 다른 계좌 전략의 것이다.
        expect(
          await result(
            held: const <LedgerHolding>[LedgerHolding('P0S_A', '133690', 1)],
          ),
          '결과를 모르는 주문이 있고 장부와 증권사의 보유 수량이 다릅니다.',
        );
      });
    });

    test('현금 계좌 없음 = ArgumentError', () {
      expect(
        () => EquitySnapshotJob(
          db,
          cash: const <String, AccountBroker>{},
          accountByStrategy: const <String, String>{},
          mode: RunMode.live,
          holdings: () async => const <LedgerHolding>[],
          clock: clock,
        ),
        throwsArgumentError,
      );
    });
  });

  group('🆕 E3d-2 P0S 일간 경고 단계(04 §1 Level 3 v2.46)', () {
    int seq = 0;

    /// 집행일 [day] 의 KR 브로커 체결 1건(의도 → 브로커 주문 → 체결).
    void fill(
      String day,
      String strategy,
      String symbol,
      int qty, {
      String side = 'BUY',
    }) {
      seq++;
      final String id = 'i$seq';
      final String no = '$day:$seq';
      db.execute(
        'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
        'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
        "updated_at, mode) VALUES (?, ?, '2026-11-01T00:00:00Z', ?, 'KR', 'main', ?, ?, ?, ?, 'LIMIT', ?, 1, "
        "'FILLED', 'cfg', '2026-11-01T00:00:00Z', 'LIVE')",
        <Object?>[id, 'k$seq', day, strategy, 'd$seq@$day', symbol, side, qty],
      );
      db.execute(
        'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status) '
        "VALUES (?, ?, '2026-11-01T00:00:00Z', 'FILLED')",
        <Object?>[no, id],
      );
      db.execute(
        'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price) '
        "VALUES (?, ?, '2026-11-01T01:00:00Z', ?, 10000)",
        <Object?>['$no#$qty', no, qty],
      );
    }

    EquitySnapshotJob job(
      List<LedgerHolding> held,
      String cash, {
      bool warn = true,
    }) => EquitySnapshotJob(
      db,
      cash: <String, AccountBroker>{
        'main': FakeOrderBroker(cashKrw: Decimal.parse(cash)),
      },
      accountByStrategy: const <String, String>{},
      mode: RunMode.live,
      holdings: () async => held,
      clock: clock,
      warn: warn ? P0sWarnSetup() : null,
    );

    test('끈 잡 = 단계 없음 · 알림 그대로', () async {
      _price(db, '133690', '2026-11-04', 10000);
      final EquitySnapshotReport r = await job(
        const <LedgerHolding>[LedgerHolding('P0S_B', '133690', 10)],
        '900000',
        warn: false,
      ).run(const TradeDate('2026-11-04'));
      expect(r.warn, isNull);
      expect(r.alerts, isEmpty);
    });

    test('첫날(앞 행 없음) 방어 0% = 넘은 첫날 1건 · 이튿날 그대로면 0건', () async {
      _price(db, '133690', '2026-11-04', 10000);
      _price(db, '133690', '2026-11-05', 10000);
      const List<LedgerHolding> held = <LedgerHolding>[
        LedgerHolding('P0S_B', '133690', 10),
      ];
      final EquitySnapshotReport d1 = await job(
        held,
        '900000',
      ).run(const TradeDate('2026-11-04'));
      expect(d1.warn!.today!.triggered, <String>['SAF-302']);
      expect(d1.alerts, <String>{kDefensiveFloorAlertCode});
      final EquitySnapshotReport d2 = await job(
        held,
        '900000',
      ).run(const TradeDate('2026-11-05'));
      expect(d2.warn!.previous!.defensiveLow, isTrue);
      expect(d2.alerts, isEmpty);
    });

    test(
      '🔴 오늘 체결로 금 비중이 넘으면 1건 — 어제 = 지금 보유 − 오늘 체결(어제 종가 · 어제 현금)',
      () async {
        _price(db, '0085P0', '2026-11-04', 10000);
        _price(db, '0085P0', '2026-11-05', 10000);
        _price(db, '411060', '2026-11-04', 10000);
        _price(db, '411060', '2026-11-05', 12000);
        // 어제 산 금 10(어제 집행일 — 어제 보유에 이미 들어 있다 · 빼면 안 된다).
        fill('2026-11-04', 'P0S_C', '411060', 10);
        // 어제: C 채권 70 · 금 10 · 현금 20만 → 금 10%.
        await job(const <LedgerHolding>[
          LedgerHolding('P0S_C', '0085P0', 70),
          LedgerHolding('P0S_C', '411060', 10),
        ], '200000').run(const TradeDate('2026-11-04'));
        // 오늘: 금 15 더 삼(현금 5만) · 금 값 1.2만 → 금 30만 ÷ 105만.
        fill('2026-11-05', 'P0S_C', '411060', 15);
        final EquitySnapshotReport r = await job(const <LedgerHolding>[
          LedgerHolding('P0S_C', '0085P0', 70),
          LedgerHolding('P0S_C', '411060', 25),
        ], '50000').run(const TradeDate('2026-11-05'));
        // 어제 값 = 어제 종가(1만) · 어제 현금(20만) · 25 − 15 = 10 → 정확히 10%.
        expect(r.warn!.previous!.exposure.goldSharePct, 0.10);
        expect(r.warn!.today!.exposure.goldSharePct, 300000 / 1050000);
        expect(r.alerts, <String>{kGoldShareAlertCode});
      },
    );

    test('매도 · REVERSAL 부호 — 어제 보유를 되살린다', () async {
      for (final String d in <String>['2026-11-04', '2026-11-05']) {
        _price(db, '411060', d, 10000);
        _price(db, '0085P0', d, 10000);
      }
      // 어제: 금 30 · 채권 50 · 현금 20만 → 금 30%(넘음).
      await job(const <LedgerHolding>[
        LedgerHolding('P0S_C', '0085P0', 50),
        LedgerHolding('P0S_C', '411060', 30),
      ], '200000').run(const TradeDate('2026-11-04'));
      // 오늘: 금 5 · 15 를 두 번 팔고 앞의 5 를 되돌림(REVERSAL) → 남은 매도 15 · 금 15.
      fill('2026-11-05', 'P0S_C', '411060', 5, side: 'SELL');
      final String first = '2026-11-05:$seq';
      fill('2026-11-05', 'P0S_C', '411060', 15, side: 'SELL');
      db.execute(
        'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, fill_kind, '
        "reverses_fill_id) VALUES ('rev1', ?, '2026-11-01T02:00:00Z', 5, 10000, 'REVERSAL', ?)",
        <Object?>[first, '$first#5'],
      );
      final EquitySnapshotReport r = await job(const <LedgerHolding>[
        LedgerHolding('P0S_C', '0085P0', 50),
        LedgerHolding('P0S_C', '411060', 15),
      ], '350000').run(const TradeDate('2026-11-05'));
      // 지금 15 − (−5 − 15 + 5) = 30 → 어제 금 30% · 오늘 15% → 알림 0(내려옴).
      expect(r.warn!.previous!.exposure.goldSharePct, 0.30);
      expect(r.warn!.today!.goldHigh, isFalse);
      expect(r.alerts, isEmpty);
    });

    test('어제 재생이 음수 = «안 넘음»으로 본다(놓치지 않게)', () async {
      _price(db, '411060', '2026-11-04', 10000);
      _price(db, '411060', '2026-11-05', 10000);
      await job(const <LedgerHolding>[
        LedgerHolding('P0S_C', '411060', 30),
      ], '700000').run(const TradeDate('2026-11-04'));
      fill('2026-11-05', 'P0S_C', '411060', 99);
      final EquitySnapshotReport r = await job(const <LedgerHolding>[
        LedgerHolding('P0S_C', '411060', 30),
      ], '700000').run(const TradeDate('2026-11-05'));
      expect(r.warn!.previous, isNull);
      expect(r.alerts, contains(kGoldShareAlertCode));
    });
  });
}
