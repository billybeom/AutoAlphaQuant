// 일봉 시세 수집 — 원천 포트 → `daily_prices`·`market_series` + `fetch_log` (+ 실패·빠진 세션이면 `data_gap`)
// (설계 13 §8 R30 N1~N10 · R29 L8·L11 · R28 K5 · E8d2b · FR-111 · FR-112).
//
// 🔴 원천을 모른다 — core_engine 포트([DailyQuoteFeed])만 부른다. KIS 구현(broker_gateway `KisQuoteFeed`)을 이 수집기에
//    넣는 것은 잡(E11)이다(01 §1-1 · N1·N2).
// 🔴 **끝난 세션만** 저장한다(L11 · N3) — 받는 창의 끝 = [lastFinishedSession] · 그 뒤 날짜 행은 버리고 수만 센다
//    (미국 장중에 받은 마지막 행은 확정 종가가 아니었다).
// 🔴 받는 창 = 마지막 저장일(포함 — 하루 겹쳐 대조) ~ 끝난 세션(N4 · E8c 와 같음) · 이미 최신이면 부르지 않는다(기록 없음) ·
//    국면 대상은 시드가 없으면 [StateError](R23 D9) · KR 계획 종목은 첫 창 = 끝난 세션 − [kKrFirstBackfillDays].
// 🔴 끝내 실패 = `fetch_log` FAILED + `data_gap`(KR = `prices` · US·계열 = `macro` · MISSING_ROW · recoverable) — P1 알림은
//    잡(E11)이 [QuoteCollectResult.failed] 를 보고 낸다. 한 대상의 실패가 다른 대상을 막지 않는다(N7).
// 🔴 빠진 세션 = 받은 창에서 동결 달력은 세션인데 저장 뒤에도 행이 없는 날 → 하루짜리 MISSING_ROW(N8) — KR 은
//    `recordKrVerdict` 와 같은 `gap_id` 라 계획 판정이 같은 날을 다시 적어도 한 행이다. 첫 수집은 받은 가장 이른 날 앞을
//    보지 않는다(상장 전 · 원천 이력 밖).
// 🔴 🆕 R463(미결 661) — «받았다»는데 끝난 세션의 줄이 없는 것(`EMPTY`)도 말해야 할 때가 있다([QuoteCollectResult.quietGap]): 미국 넷 · `KQ11`
//    은 하루 판정이 보지 않아 월말 계획 아침에야 드러났다. 다만 원천이 하루 늦게 올리는 것과 못 가르므로 **하루만 비면 조용하다**(결측만 적고
//    다음 회차가 다시 묻는다) — 끝에서 [kQuietGapSessions] 세션이 이어 비거나, 월말 계획의 국면이 될 미국 날이 비었을 때만 참이다. 휴장일 ·
//    이미 가진 날은 애초에 세지 않는다.
// 🔴 🆕 R436(미결 580) — KR 종목은 겹친 날(2주치)의 **수정 종가**가 저장된 값과 다르면(분할 · 병합 · 분배락) 수정 이력을 저장된 첫 날부터 다시
//    받아 새 날과 함께 **한 트랜잭션**으로 새 눈금으로 바꾼다. 새 날이 하루 제한폭을 넘게 뛰어도 같다(원천이 늦게 소급). 받은 이력도 끊겨 있으면
//    그대로 쓰되 `PRICE_JUMP` 를 남기고 [SqliteMarketStore.krBars] 가 추세 종목이면 계획을 멈춘다. 원 종가는 바꾸지 않는다. 지수 · 미국 계열은
//    예전 그대로다.
// 🔴 🆕 R453(미결 623 ⓑ) — 그 이력을 못 받거나 저장된 날이 빠졌어도 **새 날의 원 종가는 남긴다**(저녁 평가 · 계획의 금액이 쓴다). 옛 행은 그대로다.
//    겹친 날이 모두 한 배율로 어긋나면 새 날에 그 배율을 곱해 **옛 눈금**으로 맞춰 쓴다 = 이력이 한 눈금이라 추세도 맞다(성공으로 적는다).
//    배율을 하나로 말할 수 없으면(원천이 늦게 소급 · 마지막 저장일이 응답에 없음) 실패로 적고, 그 행은 «눈금을 모르는 행»이라 추세에 쓰지 않는다
//    ([SqliteMarketStore.lastScaledKrDate] — 다음 회차는 그 앞부터 다시 묻고 지운 뒤 다시 쓴다). 어느 쪽이든 겹친 날이 어긋난 채라 다음 회차가
//    이력을 다시 묻는다.
// 🔵 VIX·VIX3M 은 여기서 받지 않는다 — KIS 지수 코드 미실측 → FRED 가 대신 받는다([MacroCollector.standIns] · N5).

import 'dart:convert';

import 'package:core_engine/core_engine.dart'
    show
        DailyQuoteFeed,
        DataGapCause,
        ExchangeCalendar,
        Market,
        PriceAdjust,
        QuoteBar,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        frozenExchangeCalendar,
        isMonthEndRegimeDay,
        lastFinishedSession,
        plusDays;
import 'package:crypto/crypto.dart';
import 'package:domain_contracts/domain_contracts.dart' show Clock, TradeDate;
import 'package:sqlite3/sqlite3.dart';

import 'fetch_log.dart';
import 'gap_store.dart';
import 'macro_collector.dart' show kSeriesRequestKind;
import 'market_ids.dart';
import 'market_store.dart';
import 'price_scale.dart';

/// 수집 기록의 요청 종류 — KR 일봉·지수.
const String kKrDailyRequestKind = 'KR_DAILY';

/// 수집 기록의 요청 종류 — US 일봉·지수.
const String kUsDailyRequestKind = 'US_DAILY';

/// KR 계획 종목의 첫 창(달력일 · N4) — 시드가 없다.
const int kKrFirstBackfillDays = kKrScaleWindowDays;

/// 🆕 R463 — «받았다는데 이어서 비었다»고 말하는 끝난 세션 수 — 하루(원천이 늦은 것)는 말하지 않는다.
const int kQuietGapSessions = 2;

/// 어디에 쌓나.
enum QuoteSink {
  /// `daily_prices` 원 일봉(지수 · 미국 종목 `MODP=0`).
  bars,

  /// `daily_prices` KR 종목 — `close` = 수정 · `close_unadj` = 원(두 번 받아 날짜로 맞춘다 · L8).
  krBars,

  /// `market_series` 수정종가(`MODP=1`).
  adjSeries,
}

/// 수집 대상 하나.
class QuoteTarget {
  const QuoteTarget({
    required this.key,
    required this.market,
    required this.symbol,
    required this.kind,
    required this.sink,
    required this.needsSeed,
  });

  /// KR 계획 종목(시드 없음 · 첫 창 = [kKrFirstBackfillDays]).
  const QuoteTarget.krPlan(String code)
    : this(
        key: code,
        market: Market.kr,
        symbol: code,
        kind: QuoteKind.stock,
        sink: QuoteSink.krBars,
        needsSeed: false,
      );

  /// 기록 이름 — `daily_prices` 는 심볼 · `market_series` 는 계열 이름.
  final String key;
  final Market market;

  /// 원천에 묻는 저장 이름.
  final String symbol;
  final QuoteKind kind;
  final QuoteSink sink;

  /// 시드가 있어야 도는가(국면 대상 · R23 D9).
  final bool needsSeed;

  /// 수집 기록의 요청 종류(N6).
  String get requestKind => sink == QuoteSink.adjSeries
      ? kSeriesRequestKind
      : market == Market.kr
      ? kKrDailyRequestKind
      : kUsDailyRequestKind;

  /// 결측 기록의 묶음(N7).
  GapDataset get gapDataset =>
      market == Market.kr ? GapDataset.prices : GapDataset.macro;
}

/// 국면 대상 5(N5) — `^GSPC` · `SPY` 일봉 · `SPY_ADJ` · `RSP_ADJ` · `KQ11`.
const List<QuoteTarget> kRegimeQuoteTargets = <QuoteTarget>[
  QuoteTarget(
    key: MarketSymbols.gspc,
    market: Market.us,
    symbol: MarketSymbols.gspc,
    kind: QuoteKind.stockIndex,
    sink: QuoteSink.bars,
    needsSeed: true,
  ),
  QuoteTarget(
    key: MarketSymbols.spy,
    market: Market.us,
    symbol: MarketSymbols.spy,
    kind: QuoteKind.stock,
    sink: QuoteSink.bars,
    needsSeed: true,
  ),
  QuoteTarget(
    key: MarketSeriesIds.spyAdjClose,
    market: Market.us,
    symbol: MarketSymbols.spy,
    kind: QuoteKind.stock,
    sink: QuoteSink.adjSeries,
    needsSeed: true,
  ),
  QuoteTarget(
    key: MarketSeriesIds.rspAdjClose,
    market: Market.us,
    symbol: 'RSP',
    kind: QuoteKind.stock,
    sink: QuoteSink.adjSeries,
    needsSeed: true,
  ),
  QuoteTarget(
    key: MarketSymbols.kosdaq,
    market: Market.kr,
    symbol: MarketSymbols.kosdaq,
    kind: QuoteKind.stockIndex,
    sink: QuoteSink.bars,
    needsSeed: true,
  ),
];

/// 대상 하나의 수집 결과.
class QuoteCollectResult {
  const QuoteCollectResult({
    required this.key,
    required this.from,
    required this.to,
    this.outcome,
    this.fetchId,
    this.write,
    this.droppedUnfinished = 0,
    this.gapIds = const <String>[],
    this.behind = const <String>[],
    this.quietGap = false,
    this.rescaled = 0,
    this.scaleBreak,
    this.detail,
  });

  final String key;

  /// 받는 창(둘 다 포함).
  final String from, to;

  /// 기록 결과 — null = 이미 최신(부르지 않았다 · 기록 없음).
  final FetchOutcome? outcome;
  final String? fetchId;

  /// 쓰기 결과(실패·최신이면 null) — 거부에는 값이 모자란 행도 든다.
  final WriteCount? write;

  /// 끝난 세션 뒤라 버린 행 수(L11).
  final int droppedUnfinished;

  /// 기록한 결측 id(실패 1 · 빠진 세션마다 1).
  final List<String> gapIds;

  /// 🆕 R463 — 받았다는데 아직 줄이 없는 **끝의** 끝난 세션(오름차순 · 뒷날 줄이 온 가운데 빈 날은 들지 않는다 · 실패 · 최신이면 빈 목록).
  final List<String> behind;

  /// 🆕 R463 — 원천이 하루 늦은 것으로 볼 수 없다(잡이 P1 을 낸다) — [behind] 가 [kQuietGapSessions] 이상이거나 월말 계획의 국면이 될
  /// 미국 날이 비었다.
  final bool quietGap;

  /// 🆕 R436 — 새 눈금으로 바꾼 옛 행 수(0 = 배율이 그대로).
  final int rescaled;

  /// 🆕 R436 — 고친 뒤에도 눈금이 끊긴 날(없으면 null · 계획이 멈춘다).
  final String? scaleBreak;

  /// 수집 기록에 남긴 문장.
  final String? detail;

  /// 이미 최신이라 부르지 않았다.
  bool get upToDate => outcome == null;

  /// 끝내 받지 못했다(잡이 P1 을 낸다).
  bool get failed => outcome == FetchOutcome.failed;
}

/// 일봉 원천에서 받아 원장에 쌓는다.
class QuoteCollector {
  QuoteCollector(
    this._db, {
    required this._feed,
    required this._clock,
    ExchangeCalendar? kr,
    ExchangeCalendar? us,
    this.krFirstBackfillDays = kKrFirstBackfillDays,
  }) : _kr = kr ?? frozenExchangeCalendar(Market.kr),
       _us = us ?? frozenExchangeCalendar(Market.us);

  final Database _db;
  final DailyQuoteFeed _feed;
  final Clock _clock;
  final ExchangeCalendar _kr, _us;

  /// KR 계획 종목의 첫 창(달력일).
  final int krFirstBackfillDays;

  /// 국면 대상 5 + KR 계획 종목 [krSymbols](순서대로 · 하나의 실패가 다음을 막지 않는다).
  Future<List<QuoteCollectResult>> collect({
    List<String> krSymbols = const <String>[],
  }) async => <QuoteCollectResult>[
    for (final QuoteTarget t in <QuoteTarget>[
      ...kRegimeQuoteTargets,
      for (final String s in krSymbols) QuoteTarget.krPlan(s),
    ])
      await collectOne(t),
  ];

  /// 대상 하나.
  Future<QuoteCollectResult> collectOne(QuoteTarget t) async {
    final ExchangeCalendar cal = t.market == Market.kr ? _kr : _us;
    final String to = lastFinishedSession(cal, _clock.nowUtc());
    final SqliteMarketStore store = SqliteMarketStore(_db);
    final String? last = t.sink == QuoteSink.adjSeries
        ? store.lastSeriesDate(t.key)
        : t.sink == QuoteSink.krBars
        ? store.lastScaledKrDate(t.symbol)
        : store.lastBarDate(t.market.code, t.symbol);
    if (last == null && t.needsSeed) {
      throw StateError('${t.key} — 시드가 없다(시드 먼저 · R23 D9)');
    }
    final String from = last ?? plusDays(to, -krFirstBackfillDays);
    final bool krStock = t.sink == QuoteSink.krBars;
    final int ahead = last == null ? -1 : last.compareTo(to);
    // 이미 최신이면 부르지 않는다 — 다만 눈금이 끊긴 채면 이력을 다시 묻는다(원천이 늦게 고쳤을 수 있다).
    if (ahead > 0 ||
        (ahead == 0 &&
            !(krStock && store.krScaleBreak(t.symbol, to: to) != null))) {
      return QuoteCollectResult(key: t.key, from: from, to: to);
    }
    final List<QuoteFetch> got = <QuoteFetch>[];
    Future<QuoteFetch> ask(PriceAdjust a, String start) async {
      final QuoteFetch f = await _feed.daily(
        market: t.market,
        symbol: t.symbol,
        kind: t.kind,
        adjust: a,
        from: start,
        to: to,
      );
      got.add(f);
      return f;
    }

    QuoteFetch? main;
    List<QuoteBar>? history;
    QuoteFeedDown? historyDown;
    Map<String, double> raw = const <String, double>{};
    try {
      if (ahead < 0) {
        main = await ask(
          t.sink == QuoteSink.bars ? PriceAdjust.raw : PriceAdjust.adjusted,
          krStock && last != null ? plusDays(last, -kKrScaleOverlapDays) : from,
        );
        if (krStock) {
          raw = <String, double>{
            for (final QuoteBar b in (await ask(PriceAdjust.raw, from)).bars)
              b.date: b.close,
          };
        }
      }
      if (krStock &&
          last != null &&
          _scaleMoved(store, t.symbol, main?.bars, last: last, to: to)) {
        final String first = store.firstKrBarDate(t.symbol)!;
        final String window = plusDays(to, -kKrScaleWindowDays);
        try {
          final List<QuoteBar> whole = (await ask(
            PriceAdjust.adjusted,
            first.compareTo(window) < 0 ? first : window,
          )).bars;
          _checkHistory(store, t.symbol, whole, main?.bars, to: to);
          history = whole;
        } on QuoteFeedDown catch (e) {
          // 남길 새 날이 없으면 통째로 실패다.
          if (!_priceBars(main?.bars ?? const <QuoteBar>[], raw).$1.any(
            (PriceBar b) =>
                b.isStorable &&
                b.tradeDate.compareTo(last) > 0 &&
                b.tradeDate.compareTo(to) <= 0,
          )) {
            rethrow;
          }
          historyDown = e;
        }
      }
    } on QuoteFeedDown catch (e) {
      final int before = got.fold(0, (int n, QuoteFetch f) => n + f.attempts);
      return _failed(
        t,
        last: krStock ? store.lastBarDate(t.market.code, t.symbol) : last,
        from: from,
        to: to,
        error: e,
        before: before,
      );
    }
    return _store(
      t,
      store,
      cal,
      last: last,
      from: from,
      to: to,
      got: got,
      bars: history ?? main!.bars,
      history: history,
      historyDown: historyDown,
      raw: raw,
    );
  }

  /// 다시 받은 이력을 믿어도 되는가 — 저장된 날이 빠졌거나 [main](겹친 창)과 수정 종가가 다르면 [QuoteFeedDown].
  static void _checkHistory(
    SqliteMarketStore store,
    String symbol,
    List<QuoteBar> history,
    List<QuoteBar>? main, {
    required String to,
  }) {
    final Set<String> have = <String>{
      for (final PriceBar b in _priceBars(history, const <String, double>{}).$1)
        if (b.isStorable) b.tradeDate,
    };
    for (final (String d, double _) in store.krScaleCloses(symbol, to: to)) {
      if (!have.contains(d)) {
        throw QuoteFeedDown('다시 받은 이력에 저장된 날이 없다($d)', attempts: 0);
      }
    }
    // 두 응답 가운데 하나가 옛 눈금이면(서버마다 고친 때가 다르다) 어느 쪽도 믿지 않는다.
    final Map<String, double> again = <String, double>{
      for (final QuoteBar b in history) b.date: b.close,
    };
    for (final QuoteBar b in main ?? const <QuoteBar>[]) {
      if (again[b.date] case final double c when c != b.close) {
        throw QuoteFeedDown('두 응답의 수정 종가가 다르다(${b.date})', attempts: 0);
      }
    }
  }

  /// 🆕 R453 — [fresh] 를 저장된 눈금으로 옮기는 배율 — 하나로 말할 수 없으면 null(겹친 날의 배율이 갈린다 · 마지막 저장일이 없다).
  static double? _bridge(
    SqliteMarketStore store,
    String symbol,
    List<QuoteBar> fresh, {
    required String last,
  }) {
    final Map<String, double> now = <String, double>{
      for (final QuoteBar b in fresh) b.date: b.close,
    };
    if (!now.containsKey(last)) return null;
    return scaleRatioOf(<(double, double)>[
      for (final (String d, double old) in store.krScaleCloses(
        symbol,
        to: last,
      ))
        if (now[d] case final double c) (old, c),
    ]);
  }

  static QuoteBar _scaled(QuoteBar b, double k) {
    double? by(double? v) => v == null ? null : v * k;
    return QuoteBar(
      date: b.date,
      close: b.close * k,
      open: by(b.open),
      high: by(b.high),
      low: by(b.low),
      volume: b.volume,
      tradeValue: b.tradeValue,
    );
  }

  /// 🆕 R436 — 저장된 이력의 눈금이 지금 원천과 어긋났나 — 겹친 날([last] 까지 [kKrScaleOverlapDays] 일)의 수정 종가가 하나라도
  /// 다르거나, 이어 붙이면 끊긴다.
  ///
  /// 🔴 종가만 본다(거래량 · 고저가만 달라진 것은 배율 변화가 아니다).
  static bool _scaleMoved(
    SqliteMarketStore store,
    String symbol,
    List<QuoteBar>? fresh, {
    required String last,
    required String to,
  }) {
    final List<(String, double)> closes = store.krScaleCloses(symbol, to: to);
    final List<QuoteBar> bars = fresh ?? const <QuoteBar>[];
    final Map<String, double> have = <String, double>{
      for (final (String d, double c) in closes) d: c,
    };
    if (bars.any((QuoteBar b) => (have[b.date] ?? b.close) != b.close)) {
      return true;
    }
    // 마지막 저장일이 응답에 없으면 견줄 수 없다 = 어긋났을 수 있다(이력을 물어 확인한다).
    if (have.containsKey(last) &&
        bars.isNotEmpty &&
        !bars.any((QuoteBar b) => b.date == last)) {
      return true;
    }
    final List<(String, double)> joined = <(String, double)>[
      ...closes,
      for (final QuoteBar b in bars)
        if (b.date.compareTo(last) > 0 &&
            b.date.compareTo(to) <= 0 &&
            b.close > 0)
          (b.date, b.close),
    ]..sort(((String, double) a, (String, double) b) => a.$1.compareTo(b.$1));
    return latestScaleBreak(joined) != null;
  }

  QuoteCollectResult _store(
    QuoteTarget t,
    SqliteMarketStore store,
    ExchangeCalendar cal, {
    required String? last,
    required String from,
    required String to,
    required List<QuoteFetch> got,
    required List<QuoteBar> bars,
    required List<QuoteBar>? history,
    required QuoteFeedDown? historyDown,
    required Map<String, double> raw,
  }) {
    final String at = _clock.nowUtc().toIso8601String();
    final String id = _fetchId(t, at);
    final int dropped = bars
        .where((QuoteBar b) => b.date.compareTo(to) > 0)
        .length;
    // 이력을 다시 물은 회차는 새 날만 덧붙인다 — 받았으면 겹친 날도 새 눈금으로 바꾼 뒤고, 못 받았으면 옛 행을 그대로 둔다.
    final String start = history == null && historyDown == null
        ? from
        : plusDays(from, 1);
    // 🆕 R453 — 이력을 못 받은 회차의 새 날은 옛 눈금으로 옮긴다(null = 옮길 배율을 모른다 → 실패로 적어 «눈금을 모르는 행»이 된다).
    final double? bridge = historyDown == null
        ? 1
        : _bridge(store, t.symbol, bars, last: last!);
    final List<QuoteBar> kept = <QuoteBar>[
      for (final QuoteBar b in bars)
        if (b.date.compareTo(start) >= 0 && b.date.compareTo(to) <= 0)
          bridge == null || bridge == 1 ? b : _scaled(b, bridge),
    ];
    final int attempts = got.fold(
      historyDown?.attempts ?? 0,
      (int n, QuoteFetch f) => n + f.attempts,
    );
    final List<String> pages = <String>[
      for (final QuoteFetch f in got) ...f.pageBodies,
    ];
    return inLedgerTransaction(_db, () {
      // 🔴 옛 행 바꾸기 + 새 날 = 한 트랜잭션(도중에 끊기면 통째로 옛 눈금).
      if (t.sink == QuoteSink.krBars) store.dropUnscaledKr(t.symbol);
      final int rescaled = history == null
          ? 0
          : store.rescaleBars(t.symbol, <PriceBar>[
              for (final PriceBar b in _priceBars(history, raw).$1)
                if (b.isStorable && b.tradeDate.compareTo(to) <= 0) b,
            ]);
      final WriteCount w = _write(t, store, kept, raw, fetchedAt: at);
      final (
        :List<String> missing,
        :List<String> behind,
        gapIds: List<String> gaps,
      ) = _missingSessions(
        t,
        store,
        cal,
        start: last == null
            ? (kept.isEmpty ? null : kept.first.date)
            : plusDays(last, 1),
        to: to,
        detectedAt: at,
      );
      final (:String? date, :List<String> gapIds) = _recordBreak(
        t,
        store,
        to: to,
        detectedAt: at,
      );
      final String detail = <String>[
        '${t.key} $from~$to',
        '새 ${w.inserted} · 겹침 같음 ${w.overlapSame} · 개정 ${w.overlapRevised}(고치지 않음)',
        if (history != null) '새 눈금 $rescaled행(이력 다시 받음)',
        if (historyDown != null)
          '이력 다시 받기 실패(${historyDown.reason}) — 새 날은 '
              '${bridge == null ? '원 종가만 믿는다(눈금 모름)' : '옛 눈금으로 적음'}',
        if (date != null)
          '눈금 끊김 $date(${kKrTrendSymbols.contains(t.symbol) ? '계획 멈춤' : '추세를 안 보는 종목 — 계획은 선다'})',
        if (w.rejected.isNotEmpty) '거부 ${w.rejected.length}',
        if (dropped > 0) '장중 제외 $dropped',
        if (gaps.isNotEmpty) '빠진 세션 ${gaps.length}',
        '시도 $attempts',
      ].join(' · ');
      final FetchOutcome outcome = bridge == null
          ? FetchOutcome.failed
          : w.inserted > 0 || rescaled > 0
          ? FetchOutcome.ok
          : FetchOutcome.empty;
      SqliteFetchLog(_db).record(
        FetchRecord(
          fetchId: id,
          source: _feed.source,
          requestKind: t.requestKind,
          asOf: to,
          rowCount: w.inserted,
          bodySha256: pages.isEmpty || bridge == null
              ? null
              : sha256.convert(utf8.encode(pages.join())).toString(),
          fetchedAt: at,
          outcome: outcome,
          detail: detail,
        ),
      );
      return QuoteCollectResult(
        key: t.key,
        from: from,
        to: to,
        outcome: outcome,
        fetchId: id,
        write: w,
        droppedUnfinished: dropped,
        gapIds: <String>[...gaps, ...gapIds],
        behind: behind,
        quietGap:
            behind.length >= kQuietGapSessions ||
            t.market == Market.us &&
                missing.any(
                  (String d) => isMonthEndRegimeDay(d, kr: _kr, us: _us),
                ),
        rescaled: rescaled,
        scaleBreak: date,
        detail: detail,
      );
    });
  }

  /// 🆕 R436 — 저장된 KR 종목의 눈금이 끊겨 있으면 그 자리에 `PRICE_JUMP` 하나(다시 적어도 한 행) → 끊긴 날 · 기록 id.
  ({String? date, List<String> gapIds}) _recordBreak(
    QuoteTarget t,
    SqliteMarketStore store, {
    required String to,
    required String detectedAt,
  }) {
    final String? date = t.sink == QuoteSink.krBars
        ? store.krScaleBreak(t.symbol, to: to)?.date
        : null;
    return (
      date: date,
      gapIds: <String>[
        if (date != null)
          SqliteGapStore(_db).record(
            dataset: t.gapDataset,
            key: t.key,
            fromDate: date,
            toDate: date,
            cause: DataGapCause.priceJump,
            detectedAt: detectedAt,
          ),
      ],
    );
  }

  WriteCount _write(
    QuoteTarget t,
    SqliteMarketStore store,
    List<QuoteBar> bars,
    Map<String, double> raw, {
    required String fetchedAt,
  }) {
    if (t.sink == QuoteSink.adjSeries) {
      return store.insertSeries(
        t.key,
        <SeriesObs>[for (final QuoteBar b in bars) SeriesObs(b.date, b.close)],
        source: _feed.source,
        fetchedAt: fetchedAt,
      );
    }
    final (List<PriceBar> rows, List<String> short) = _priceBars(bars, raw);
    final WriteCount w = store.insertBars(
      t.market.code,
      t.symbol,
      rows,
      source: _feed.source,
      fetchedAt: fetchedAt,
    );
    return WriteCount(
      inserted: w.inserted,
      overlapSame: w.overlapSame,
      overlapRevised: w.overlapRevised,
      rejected: <String>[...short, ...w.rejected]..sort(),
    );
  }

  /// 받은 봉 → 저장 행 · 값이 모자라 뺀 날 — [raw] = 날짜 → 원 종가.
  static (List<PriceBar>, List<String>) _priceBars(
    List<QuoteBar> bars,
    Map<String, double> raw,
  ) {
    // 🔴 값이 모자란 행(시고저·거래량 없음 · 거래량이 정수 아님)은 쓰지 않는다 — 0 으로 채우지 않는다(N9).
    final List<String> short = <String>[];
    final List<PriceBar> rows = <PriceBar>[];
    for (final QuoteBar b in bars) {
      final double? o = b.open, h = b.high, l = b.low, v = b.volume;
      if (o == null ||
          h == null ||
          l == null ||
          v == null ||
          v != v.roundToDouble()) {
        short.add(b.date);
        continue;
      }
      rows.add(
        PriceBar(
          tradeDate: b.date,
          open: o,
          high: h,
          low: l,
          close: b.close,
          volume: v.toInt(),
          closeUnadj: raw[b.date],
          tradeValue: b.tradeValue,
        ),
      );
    }
    return (rows, short);
  }

  /// [start]~[to] 의 세션 중 저장 뒤에도 행이 없는 날마다 하루짜리 결측(N8) — `behind` = 그 가운데 마지막 줄보다 뒤의 날(R463).
  /// [start] = null 이면 보지 않는다.
  ({List<String> missing, List<String> behind, List<String> gapIds})
  _missingSessions(
    QuoteTarget t,
    SqliteMarketStore store,
    ExchangeCalendar cal, {
    required String? start,
    required String to,
    required String detectedAt,
  }) {
    if (start == null || start.compareTo(to) > 0) {
      return (
        missing: const <String>[],
        behind: const <String>[],
        gapIds: const <String>[],
      );
    }
    final Set<String> have = t.sink == QuoteSink.adjSeries
        ? store.seriesDates(t.key, from: start, to: to)
        : store.barDates(t.market.code, t.symbol, from: start, to: to);
    final List<String> missing = <String>[
      for (String d = start; d.compareTo(to) <= 0; d = plusDays(d, 1))
        if (cal.isSession(TradeDate(d)) && !have.contains(d)) d,
    ];
    final SqliteGapStore gaps = SqliteGapStore(_db);
    return (
      missing: missing,
      behind: <String>[
        for (final String d in missing)
          if (have.every((String h) => h.compareTo(d) < 0)) d,
      ],
      gapIds: <String>[
        for (final String d in missing)
          gaps.record(
            dataset: t.gapDataset,
            key: t.key,
            fromDate: d,
            toDate: d,
            cause: DataGapCause.missingRow,
            detectedAt: detectedAt,
          ),
      ],
    );
  }

  QuoteCollectResult _failed(
    QuoteTarget t, {
    required String? last,
    required String from,
    required String to,
    required QuoteFeedDown error,
    required int before,
  }) {
    final String at = _clock.nowUtc().toIso8601String();
    final String id = _fetchId(t, at);
    final String gapFrom = last == null ? from : plusDays(last, 1);
    final String detail =
        '${t.key} $from~$to — 받지 못함: ${error.reason} · 시도 ${before + error.attempts}';
    return inLedgerTransaction(_db, () {
      final (:String? date, :List<String> gapIds) = _recordBreak(
        t,
        SqliteMarketStore(_db),
        to: to,
        detectedAt: at,
      );
      SqliteFetchLog(_db).record(
        FetchRecord(
          fetchId: id,
          source: _feed.source,
          requestKind: t.requestKind,
          asOf: to,
          rowCount: 0,
          fetchedAt: at,
          outcome: FetchOutcome.failed,
          detail: detail,
        ),
      );
      return QuoteCollectResult(
        key: t.key,
        from: from,
        to: to,
        outcome: FetchOutcome.failed,
        fetchId: id,
        gapIds: <String>[
          // 받을 새 날이 없던 회차(끊긴 눈금만 다시 물었다)는 빠진 날이 아니다.
          if (gapFrom.compareTo(to) <= 0)
            SqliteGapStore(_db).record(
              dataset: t.gapDataset,
              key: t.key,
              fromDate: gapFrom,
              toDate: to,
              cause: DataGapCause.missingRow,
              detectedAt: at,
            ),
          ...gapIds,
        ],
        scaleBreak: date,
        detail: detail,
      );
    });
  }

  String _fetchId(QuoteTarget t, String at) =>
      '${_feed.source.wire}:${t.requestKind}:${t.key}:$at';
}
