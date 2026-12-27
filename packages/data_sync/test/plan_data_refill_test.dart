// 계획 앞에 빈 시세를 먼저 받는 부품(설계 13 §8 R381 · 01 §8 미결 481 · 482).
//
// 🔵 잡는 것: ① 다 최신이면 아무 데도 묻지 않는다(평소 길 = 호출 0) ② KR = KQ11 + 계획 종목만 · US 0 ③ US = 국면 대상 4 + 매크로 ·
//    KR 0 · 하나라도 비었을 때만 매크로 ④ 🔴 원천이 죽어도 · 원천을 못 만들어도 · 계열 시드가 없어도 던지지 않는다(비었는지는 계획이 본다).

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// 2026-10-30(금) 08:00 KST — 끝난 세션 = KR 10-29 · US 10-29.
class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 10, 29, 23);
}

const String _old = '2026-10-28';
const String _new = '2026-10-29';
const List<String> _plan = <String>['133690', '411060'];

class _Feed implements DailyQuoteFeed {
  final List<String> calls = <String>[];
  final Set<String> down = <String>{};
  Error? broken;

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
    calls.add('${market.code}:$symbol');
    if (broken case final Error e) throw e;
    if (down.contains(symbol)) {
      throw const QuoteFeedDown('HTTP 503', attempts: 4);
    }
    return QuoteFetch(
      bars: const <QuoteBar>[
        // 겹친 날 = 저장된 값 그대로(실제 원천도 준다 · R436 이 견준다).
        QuoteBar(
          date: _old,
          close: 100,
          open: 100,
          high: 101,
          low: 99,
          volume: 5,
        ),
        QuoteBar(
          date: _new,
          close: 101,
          open: 101,
          high: 102,
          low: 100,
          volume: 10,
        ),
      ],
      pageBodies: const <String>['{}'],
      attempts: 1,
    );
  }
}

void main() {
  late Directory dir;
  late Database db;
  late _Feed feed;
  late int web;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_refill_');
    db = openLocalLedger(dir.path, RunMode.simInternal);
    feed = _Feed();
    web = 0;
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  void bar(String market, String symbol, String day) =>
      SqliteMarketStore(db).insertBars(
        market,
        symbol,
        <PriceBar>[
          PriceBar(
            tradeDate: day,
            open: 100,
            high: 101,
            low: 99,
            close: 100,
            closeUnadj: 100,
            volume: 5,
          ),
        ],
        source: MarketDataSource.seedBundle,
        fetchedAt: 'x',
      );
  void series(String id, String day) => SqliteMarketStore(db).insertSeries(
    id,
    <SeriesObs>[SeriesObs(day, 1)],
    source: MarketDataSource.seedBundle,
    fetchedAt: 'x',
  );

  void seedKr(String day) {
    bar('KR', MarketSymbols.kosdaq, day);
    for (final String s in _plan) {
      bar('KR', s, day);
    }
  }

  void seedUs(String day) {
    bar('US', MarketSymbols.gspc, day);
    bar('US', MarketSymbols.spy, day);
    series(MarketSeriesIds.spyAdjClose, day);
    series(MarketSeriesIds.rspAdjClose, day);
  }

  void seedMacro() {
    for (final SeriesPlan p in <SeriesPlan>[
      ...MacroCollector.plans,
      ...MacroCollector.standIns,
    ]) {
      series(p.seriesId, _old);
    }
  }

  PlanDataRefill refill() {
    final http.Client net = MockClient((http.Request r) async {
      web++;
      return http.Response('down', 503);
    });
    return CollectorPlanDataRefill(
      db,
      feed: feed,
      fred: FredClient(net, sleep: (Duration _) async {}),
      ofr: OfrClient(net, sleep: (Duration _) async {}),
      clock: _Clock(),
      kr: frozenExchangeCalendar(Market.kr),
      us: frozenExchangeCalendar(Market.us),
      krSymbols: _plan,
    );
  }

  String? lastKr(String s) => SqliteMarketStore(db).lastBarDate('KR', s);

  test('다 최신 = 시세 · 매크로 어디에도 묻지 않는다(평소 길)', () async {
    seedKr(_new);
    seedUs(_new);
    seedMacro();
    await refill().kr();
    await refill().us();
    expect(feed.calls, isEmpty);
    expect(web, 0);
  });

  test('KR = 빈 KQ11 · 계획 종목만 받아 채운다 · US · 매크로 0', () async {
    seedKr(_old);
    bar('KR', '411060', _new);
    await refill().kr();
    expect(feed.calls.toSet(), <String>{'KR:KQ11', 'KR:133690'});
    expect((lastKr('KQ11'), lastKr('133690')), (_new, _new));
    expect(web, 0);
  });

  test('US = 국면 대상 4 를 채우고 매크로도 받는다 · KR 0', () async {
    seedUs(_old);
    seedMacro();
    await refill().us();
    expect(feed.calls, <String>['US:^GSPC', 'US:SPY', 'US:SPY', 'US:RSP']);
    expect(SqliteMarketStore(db).lastBarDate('US', '^GSPC'), _new);
    // 매크로 계열마다 기록 하나 · 기준일 = 끝난 미국 세션.
    final ResultSet macro = db.select(
      "SELECT as_of, outcome FROM fetch_log WHERE source IN ('FRED', 'OFR')",
    );
    expect(
      macro.length,
      MacroCollector.plans.length + MacroCollector.standIns.length,
    );
    expect(macro.map((Row r) => r['as_of']).toSet(), <String>{_new});
  });

  test('미국 대상 하나만 비어도 매크로를 받는다', () async {
    seedUs(_old);
    seedMacro();
    bar('US', MarketSymbols.gspc, _new);
    bar('US', MarketSymbols.spy, _new);
    series(MarketSeriesIds.spyAdjClose, _new);
    await refill().us();
    expect(feed.calls, <String>['US:RSP']);
    expect(web, greaterThan(0));
  });

  test('🔴 한 종목이 죽어도 나머지를 받고 던지지 않는다 · 결측을 남긴다', () async {
    seedKr(_old);
    feed.down.add('133690');
    await refill().kr();
    expect((lastKr('133690'), lastKr('411060')), (_old, _new));
    expect(
      db.select("SELECT 1 FROM data_gap WHERE gap_id LIKE '%133690%'"),
      isNotEmpty,
    );
  });

  test('🔴 원천을 못 만들거나(키 없음) 매크로 시드가 없어도 던지지 않는다', () async {
    seedKr(_old);
    seedUs(_old);
    feed.broken = StateError('KIS 키 없음(시험)');
    await refill().kr();
    await refill().us();
    expect(lastKr('133690'), _old);
  });
}
