// 시세·지표 저장 — `daily_prices`(OHLCV) · `market_series`(종가만) 쓰기·읽기(설계 13 §8 R23 D7·D8 · R26 H1·H3 · E8c).
//
// 🔴 **덧붙이기만 한다**(R26 H3) — 이미 있는 날짜의 행은 고치지 않는다(시드·첫 수집 값이 그 날의 기록이다 · FRED 의
//    과거 개정은 겹친 날 비교로 세기만 한다 → [WriteCount.overlapRevised]). 국면 이력이 조용히 바뀌지 않는다.
//    🆕 예외 하나 = KR 종목의 **수정** 시고저종([SqliteMarketStore.rescaleBars] · 13 §8 R436) — 분할 · 분배락으로 배율이 바뀌면 이력을
//    한 눈금으로 맞춘다. 원 종가 · 거래량 · 거래대금은 그날의 기록이라 그대로 두고, 국면은 이 행을 읽지 않으며, 이미 낸 월말 계획은 그때
//    쓴 월말 종가를 자기 행(`plan_snapshot.inputs`)에 들고 있어 바뀌지 않는다.
//    🆕 예외 둘 = 눈금을 모르는 KR 행([SqliteMarketStore.dropUnscaledKr] · 13 §8 R453) — 원 종가만 믿고 적어 둔 임시 행이라, 다음에 이력을
//    받으면 지우고 다시 쓴다(원 종가는 같은 값이다).
// 🔴 CHECK 를 넘지 못하는 행(종가 ≤ 0 · 거래량 < 0 · 값 NaN)은 쓰지 않고 [WriteCount.rejected] 로 돌려준다
//    (FR-112 — 결측 판정은 core_engine `judgeKrPlanDay` 몫 · 표가 조용히 0 을 담지 않는다).
// 🔴 트랜잭션은 호출자가 연다([inLedgerTransaction]) — 시드·수집이 «쓰기 + 수집 기록»을 한 번에 커밋한다.

import 'dart:math' show sqrt;

import 'package:core_engine/core_engine.dart'
    show
        DatedSeries,
        DistVolumeSource,
        KrBar,
        ReconAction,
        RegimeSources,
        kP0sDistVolume,
        plusDays;
import 'package:domain_contracts/domain_contracts.dart' show MarketDataSource;
import 'package:sqlite3/sqlite3.dart';

import '../local/fill_sign_sql.dart' show signedFillSql;
import 'market_ids.dart';
import 'price_scale.dart';

/// 일봉 한 행(`daily_prices`).
class PriceBar {
  const PriceBar({
    required this.tradeDate,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
    this.closeUnadj,
    this.tradeValue,
    this.marketCap,
  });

  /// `YYYY-MM-DD`(그 시장의 현지 거래일).
  final String tradeDate;
  final double open, high, low;

  /// 수정종가.
  final double close;
  final int volume;

  /// 미조정 종가 · 거래대금 · 시가총액(모르면 null).
  final double? closeUnadj, tradeValue, marketCap;

  /// 저장 CHECK 를 넘는가.
  bool get isStorable =>
      open > 0 && high > 0 && low > 0 && close > 0 && volume >= 0;
}

/// 관측 하나(`market_series`).
class SeriesObs {
  const SeriesObs(this.date, this.value);

  /// 관측일(원천 날짜 그대로).
  final String date;
  final double value;

  @override
  String toString() => '$date=$value';
}

/// 쓰기 결과.
class WriteCount {
  const WriteCount({
    required this.inserted,
    required this.overlapSame,
    required this.overlapRevised,
    required this.rejected,
  });

  /// 새로 쓴 행.
  final int inserted;

  /// 이미 있던 날 — 값이 같음 · 다름(다르면 고치지 않는다).
  final int overlapSame, overlapRevised;

  /// 쓰지 않은 행의 날짜(CHECK 위반 · NaN).
  final List<String> rejected;
}

/// [body] 를 `BEGIN IMMEDIATE … COMMIT` 안에서 돌린다(던지면 ROLLBACK).
T inLedgerTransaction<T>(Database db, T Function() body) {
  db.execute('BEGIN IMMEDIATE');
  try {
    final T out = body();
    db.execute('COMMIT');
    return out;
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}

/// 로컬 원장 파일의 시세·지표.
final class SqliteMarketStore {
  SqliteMarketStore(this._db);

  final Database _db;

  /// [market]·[symbol] 의 일봉을 덧붙인다.
  WriteCount insertBars(
    String market,
    String symbol,
    List<PriceBar> bars, {
    required MarketDataSource source,
    required String fetchedAt,
  }) {
    final PreparedStatement ins = _db.prepare(
      'INSERT INTO daily_prices (trade_date, market, symbol, open, high, low, close, '
      'close_unadj, volume, trade_value, market_cap, source, fetched_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (trade_date, market, symbol) DO NOTHING',
    );
    final PreparedStatement old = _db.prepare(
      'SELECT open, high, low, close, volume FROM daily_prices '
      'WHERE trade_date = ? AND market = ? AND symbol = ?',
    );
    int inserted = 0, same = 0, revised = 0;
    final List<String> rejected = <String>[];
    try {
      for (final PriceBar b in bars) {
        if (!b.isStorable) {
          rejected.add(b.tradeDate);
          continue;
        }
        ins.execute(<Object?>[
          b.tradeDate,
          market,
          symbol,
          b.open,
          b.high,
          b.low,
          b.close,
          b.closeUnadj,
          b.volume,
          b.tradeValue,
          b.marketCap,
          source.wire,
          fetchedAt,
        ]);
        if (_db.updatedRows == 1) {
          inserted++;
          continue;
        }
        final Row r = old.select(<Object>[b.tradeDate, market, symbol]).first;
        final bool eq =
            r['open'] == b.open &&
            r['high'] == b.high &&
            r['low'] == b.low &&
            r['close'] == b.close &&
            r['volume'] == b.volume;
        eq ? same++ : revised++;
      }
    } finally {
      ins.close();
      old.close();
    }
    return WriteCount(
      inserted: inserted,
      overlapSame: same,
      overlapRevised: revised,
      rejected: rejected,
    );
  }

  /// 🆕 R436 — KR [symbol] 의 이미 있는 행의 수정 시고저종을 [bars] 의 새 눈금으로 바꾼다(없는 날은 넣지 않는다) → 바꾼 행 수.
  ///
  /// 🔴 원 종가 · 거래량 · 거래대금 · 원천 · 수집 시각은 건드리지 않는다(그날의 기록 · 바꾼 일은 `fetch_log` 가 남긴다).
  int rescaleBars(String symbol, List<PriceBar> bars) {
    final PreparedStatement up = _db.prepare(
      'UPDATE daily_prices SET open = ?1, high = ?2, low = ?3, close = ?4 '
      "WHERE market = 'KR' AND symbol = ?5 AND trade_date = ?6 "
      'AND (open <> ?1 OR high <> ?2 OR low <> ?3 OR close <> ?4)',
    );
    int changed = 0;
    try {
      for (final PriceBar b in bars) {
        up.execute(<Object?>[
          b.open,
          b.high,
          b.low,
          b.close,
          symbol,
          b.tradeDate,
        ]);
        changed += _db.updatedRows;
      }
    } finally {
      up.close();
    }
    return changed;
  }

  /// 계열 [seriesId] 에 관측을 덧붙인다.
  WriteCount insertSeries(
    String seriesId,
    List<SeriesObs> obs, {
    required MarketDataSource source,
    required String fetchedAt,
  }) {
    final PreparedStatement ins = _db.prepare(
      'INSERT INTO market_series (series_id, obs_date, value, source, fetched_at) '
      'VALUES (?, ?, ?, ?, ?) ON CONFLICT (series_id, obs_date) DO NOTHING',
    );
    final PreparedStatement old = _db.prepare(
      'SELECT value FROM market_series WHERE series_id = ? AND obs_date = ?',
    );
    int inserted = 0, same = 0, revised = 0;
    final List<String> rejected = <String>[];
    try {
      for (final SeriesObs o in obs) {
        if (!o.value.isFinite) {
          rejected.add(o.date);
          continue;
        }
        ins.execute(<Object?>[
          seriesId,
          o.date,
          o.value,
          source.wire,
          fetchedAt,
        ]);
        if (_db.updatedRows == 1) {
          inserted++;
          continue;
        }
        final Object? v = old.select(<Object>[seriesId, o.date]).first['value'];
        v == o.value ? same++ : revised++;
      }
    } finally {
      ins.close();
      old.close();
    }
    return WriteCount(
      inserted: inserted,
      overlapSame: same,
      overlapRevised: revised,
      rejected: rejected,
    );
  }

  /// [market]·[symbol] 의 마지막 거래일(없으면 null).
  String? lastBarDate(String market, String symbol) =>
      _db.select(
            'SELECT MAX(trade_date) AS d FROM daily_prices WHERE market = ? AND symbol = ?',
            <Object>[market, symbol],
          ).first['d']
          as String?;

  /// 🆕 R436 — KR [symbol] 의 첫 거래일(없으면 null).
  String? firstKrBarDate(String symbol) =>
      _db.select(
            "SELECT MIN(trade_date) AS d FROM daily_prices WHERE market = 'KR' AND symbol = ?",
            <Object>[symbol],
          ).first['d']
          as String?;

  /// 🆕 R453(미결 623 ⓑ) — `p` = 눈금을 모르는 행인가 — 원 종가만 믿고 수정 종가는 추세에 쓰면 안 된다.
  ///
  /// = **실패로 적혔는데 행을 쓴** 수집의 행이다(그 기록의 id 는 행의 원천 · 종목 · 수집 시각으로 짓는다 — `QuoteCollector._fetchId`). 그냥
  /// 실패한 기록은 쓴 행이 0 이라 섞이지 않는다. 다음에 이력을 받으면 지우고 다시 쓰므로 늘 이력의 꼬리에만 있다.
  static const String _unscaled =
      "EXISTS (SELECT 1 FROM fetch_log f WHERE f.outcome = 'FAILED' AND f.row_count > 0 "
      "AND f.fetch_id = p.source || ':KR_DAILY:' || p.symbol || ':' || p.fetched_at)";

  /// 🆕 R453 — KR [symbol] 의 눈금을 아는 마지막 거래일(없으면 null) — 수집은 여기서부터 다시 묻는다.
  String? lastScaledKrDate(String symbol) =>
      _db.select(
            "SELECT MAX(trade_date) AS d FROM daily_prices p WHERE market = 'KR' AND symbol = ? "
            'AND NOT $_unscaled',
            <Object>[symbol],
          ).first['d']
          as String?;

  /// 🆕 R453 — KR [symbol] 의 눈금을 모르는 행을 지운다(같은 트랜잭션에서 다시 쓴다).
  void dropUnscaledKr(String symbol) => _db.execute(
    'DELETE FROM daily_prices WHERE rowid IN (SELECT p.rowid FROM daily_prices p '
    "WHERE p.market = 'KR' AND p.symbol = ? AND $_unscaled)",
    <Object>[symbol],
  );

  bool _hasUnscaledKr(String symbol, {required String to}) => _db.select(
    "SELECT 1 FROM daily_prices p WHERE market = 'KR' AND symbol = ? AND trade_date <= ? "
    'AND $_unscaled LIMIT 1',
    <Object>[symbol, to],
  ).isNotEmpty;

  /// 🆕 R436 — KR [symbol] 의 [to] 까지 [kKrScaleWindowDays] 일의 (날짜 · 수정 종가) — 날짜 오름차순(🆕 R453 — 눈금을 모르는 행은 뺀다).
  List<(String, double)> krScaleCloses(
    String symbol, {
    required String to,
  }) => <(String, double)>[
    for (final Row r in _db.select(
      "SELECT trade_date, close FROM daily_prices p WHERE market = 'KR' AND symbol = ? "
      'AND trade_date BETWEEN ? AND ? AND NOT $_unscaled ORDER BY trade_date',
      <Object>[symbol, plusDays(to, -kKrScaleWindowDays), to],
    ))
      (r['trade_date'] as String, (r['close'] as num).toDouble()),
  ];

  /// 🆕 R436 — KR [symbol] 의 수정 종가가 [to] 까지의 창에서 끊긴 자리(없으면 null).
  ScaleBreak? krScaleBreak(String symbol, {required String to}) =>
      latestScaleBreak(krScaleCloses(symbol, to: to));

  /// 🆕 R436 — KR [symbol] 의 **원** 종가가 [to] 에 제한폭을 넘게 뛰었나([from] 부터의 행과 견줌) = 분할 · 병합의 첫날.
  bool krRawJumpOn(String symbol, {required String from, required String to}) =>
      latestScaleBreak(_rawCloses(symbol, from: from, to: to))?.date == to;

  List<(String, double)> _rawCloses(
    String symbol, {
    required String from,
    required String to,
  }) => <(String, double)>[
    for (final Row r in _db.select(
      "SELECT trade_date, close_unadj FROM daily_prices WHERE market = 'KR' AND symbol = ? "
      'AND trade_date BETWEEN ? AND ? AND close_unadj IS NOT NULL ORDER BY trade_date',
      <Object>[symbol, from, to],
    ))
      (r['trade_date'] as String, (r['close_unadj'] as num).toDouble()),
  ];

  /// 🆕 R453(미결 623 ⓐ) — KR [symbol] 이 [to] 까지의 창에서 나뉘었는데(원 종가가 제한폭을 넘게 뜀) 원장 수량이 **아직 옛것**이면
  /// 그날(가장 최근) — 아니면 null.
  ///
  /// 🔴 새 값 × 옛 수량 = 보유액을 반(1:2) · 다섯 배(5:1)로 잘못 센다 → 계획이 두 배로 사거나 판다. 아침 대사가 주문은 막지만 08:00 계획은
  /// 그대로 서고, 수량을 고치고 막힘을 풀면 그 계획이 나간다 → 계획부터 세우지 않는다. 잔고 점검에서 수량을 정정하면 풀린다.
  /// 🔵 «맞췄다»는 둘 중 하나다:
  /// ① 그날 **뒤** 마지막 대사가 일치했다([_reconciledSince]) — 증권사 수량이 곧 답이다. 사람이 어느 체결로 맞췄든 풀린다.
  /// ② 그날 뒤에 적은 정정이 그날 앞 체결의 수량을 배율 쪽으로 절반 넘게(기하 평균) 옮겼다 — 정정하고 다음 대사까지의 사이. 원 종가의 뜀에는
  ///    그날의 등락(±30%)이 섞여 딱 맞는 배율을 모르고, 병합은 끝수를 돈으로 받는다.
  String? krStaleQuantityOn(String symbol, {required String to}) {
    final ResultSet held = _db.select(
      "SELECT strategy_id, quantity FROM positions WHERE market = 'KR' AND symbol = ? AND quantity <> 0",
      <Object>[symbol],
    );
    if (held.isEmpty) return null;
    final ScaleBreak? b = latestScaleBreak(
      _rawCloses(symbol, from: plusDays(to, -kKrScaleWindowDays), to: to),
    );
    if (b == null || _reconciledSince(plusDays(b.date, 1))) return null;
    final double root = sqrt(1 + b.change);
    for (final Row h in held) {
      final (int traded, int fixed) = _movedSince(
        symbol,
        h['strategy_id'] as String,
        b.date,
      );
      // 그날 앞부터 든 수량(지금 · 정정 앞) — 그날 뒤에 처음 샀으면 둘 다 0 이라 막지 않는다.
      final int now = (h['quantity'] as int) - traded, before = now - fixed;
      if (root < 1 ? now * root < before : now * root > before) return b.date;
    }
    return null;
  }

  /// [day](KST 0시)부터의 마지막 대사가 증권사와 모두 일치했나 — 못 견준 판(`UNAVAILABLE`) · 저절로 사라진 판(`TRANSIENT`)은 보지
  /// 않는다. 마지막 = 폰 시계가 아니라 원장에 적힌 차례(R446 SS13).
  bool _reconciledSince(String day) {
    final ResultSet r = _db.select(
      'SELECT action_taken FROM reconciliation_log WHERE action_taken IN (?, ?) AND run_at >= ? '
      'ORDER BY rowid DESC LIMIT 1',
      <Object>[
        ReconAction.matched.code,
        ReconAction.blocked.code,
        _kstMidnight(day),
      ],
    );
    return r.isNotEmpty && r.single['action_taken'] == ReconAction.matched.code;
  }

  static String _kstMidnight(String day) =>
      DateTime.parse('${day}T00:00:00Z')
          .subtract(const Duration(hours: 9))
          .toIso8601String();

  /// ([day] 부터의 매매 — 그 체결의 정정까지 · 그 앞 체결을 [day] 뒤에 정정한 수량).
  (int, int) _movedSince(String symbol, String strategy, String day) {
    final Row r = _db.select(
      'SELECT COALESCE(SUM(CASE WHEN day >= ?3 THEN q END), 0) AS traded, '
      "COALESCE(SUM(CASE WHEN day < ?3 AND kind <> 'ORIGINAL' AND authored_at >= ?4 THEN q END), 0) AS fixed "
      'FROM (SELECT e.fill_kind AS kind, e.authored_at, i.trade_date AS day, '
      "CASE i.side WHEN 'SELL' THEN -1 ELSE 1 END * (${signedFillSql('e', 'quantity')}) AS q "
      'FROM executions e '
      'JOIN broker_orders b ON b.broker_order_no = e.broker_order_no '
      'JOIN order_intents i ON i.intent_id = b.intent_id '
      "WHERE i.market = 'KR' AND i.symbol = ?1 AND i.strategy_id = ?2)",
      <Object>[symbol, strategy, day, _kstMidnight(day)],
    ).single;
    return (r['traded'] as int, r['fixed'] as int);
  }

  /// 계열 [seriesId] 의 마지막 관측일(없으면 null).
  String? lastSeriesDate(String seriesId) =>
      _db.select(
            'SELECT MAX(obs_date) AS d FROM market_series WHERE series_id = ?',
            <Object>[seriesId],
          ).first['d']
          as String?;

  /// 🆕 [market]·[symbol] 의 저장된 거래일([from]~[to] 포함) — 빠진 세션 찾기(설계 13 §8 R30 N8).
  Set<String> barDates(
    String market,
    String symbol, {
    required String from,
    required String to,
  }) => <String>{
    for (final Row r in _db.select(
      'SELECT trade_date FROM daily_prices '
      'WHERE market = ? AND symbol = ? AND trade_date BETWEEN ? AND ?',
      <Object>[market, symbol, from, to],
    ))
      r['trade_date'] as String,
  };

  /// 🆕 계열 [seriesId] 의 저장된 관측일([from]~[to] 포함).
  Set<String> seriesDates(
    String seriesId, {
    required String from,
    required String to,
  }) => <String>{
    for (final Row r in _db.select(
      'SELECT obs_date FROM market_series '
      'WHERE series_id = ? AND obs_date BETWEEN ? AND ?',
      <Object>[seriesId, from, to],
    ))
      r['obs_date'] as String,
  };

  /// 계열 [seriesId] 전부(날짜 오름차순 · 결측 = 행 없음).
  DatedSeries readSeries(String seriesId) {
    final List<String> d = <String>[];
    final List<double> v = <double>[];
    for (final Row r in _db.select(
      'SELECT obs_date, value FROM market_series WHERE series_id = ? ORDER BY obs_date',
      <Object>[seriesId],
    )) {
      d.add(r['obs_date'] as String);
      v.add((r['value'] as num).toDouble());
    }
    return DatedSeries(d, v);
  }

  /// [market]·[symbol] 의 일봉 전부(날짜 오름차순 · 🆕 R453 — 눈금을 모르는 KR 행은 뺀다 = 추세를 읽는 곳이 쓴다).
  List<PriceBar> readBars(String market, String symbol) => <PriceBar>[
    for (final Row r in _db.select(
      'SELECT trade_date, open, high, low, close, close_unadj, volume, trade_value, market_cap '
      "FROM daily_prices p WHERE market = ? AND symbol = ? AND (market <> 'KR' OR NOT $_unscaled) "
      'ORDER BY trade_date',
      <Object>[market, symbol],
    ))
      PriceBar(
        tradeDate: r['trade_date'] as String,
        open: (r['open'] as num).toDouble(),
        high: (r['high'] as num).toDouble(),
        low: (r['low'] as num).toDouble(),
        close: (r['close'] as num).toDouble(),
        closeUnadj: (r['close_unadj'] as num?)?.toDouble(),
        volume: r['volume'] as int,
        tradeValue: (r['trade_value'] as num?)?.toDouble(),
        marketCap: (r['market_cap'] as num?)?.toDouble(),
      ),
  ];

  /// 국면 원천 한 벌(달력 = 저장된 ^GSPC 세션) — 재현 하네스의 `regimeSourcesFromBundle` 과 같은 꼴.
  /// 🆕 [distVolume] = `dist_days` 거래량(기본 = 실전 P0S [kP0sDistVolume] — SPY · 설계 13 §8 R27 I1 · R28 K2).
  /// 골든 재현을 볼 때만 [DistVolumeSource.gspcIndex] 를 준다.
  RegimeSources regimeSources({DistVolumeSource distVolume = kP0sDistVolume}) {
    final List<PriceBar> us = readBars('US', MarketSymbols.gspc);
    final List<PriceBar> spy = readBars('US', MarketSymbols.spy);
    return RegimeSources(
      usDates: <String>[for (final PriceBar b in us) b.tradeDate],
      usClose: <double?>[for (final PriceBar b in us) b.close],
      usHigh: <double?>[for (final PriceBar b in us) b.high],
      usLow: <double?>[for (final PriceBar b in us) b.low],
      usVolume: <double?>[for (final PriceBar b in us) b.volume.toDouble()],
      spyAdjClose: readSeries(MarketSeriesIds.spyAdjClose),
      spyVolume: DatedSeries(
        <String>[for (final PriceBar b in spy) b.tradeDate],
        <double>[for (final PriceBar b in spy) b.volume.toDouble()],
      ),
      rspAdjClose: readSeries(MarketSeriesIds.rspAdjClose),
      vix: readSeries(MarketSeriesIds.vix),
      vix3m: readSeries(MarketSeriesIds.vix3m),
      ofrFsi: readSeries(MarketSeriesIds.ofrFsi),
      nfci: readSeries(MarketSeriesIds.nfci),
      cfnaiMa3: readSeries(MarketSeriesIds.cfnaiMa3),
      t10y3m: readSeries(MarketSeriesIds.t10y3m),
      sahm: readSeries(MarketSeriesIds.sahm),
      distVolume: distVolume,
    );
  }

  /// KR 종목들의 일봉([from]~[to] 포함) — `judgeKrPlanDay` 의 입력(종목 → 날짜 → 일봉).
  ///
  /// 🔴 R436 · R453 — [to] 의 행을 내주지 않으면(판정 = 행 없음) 계획이 멈춘다. 그런 까닭은 둘뿐이다:
  /// ① **추세를 읽는 종목**([kKrTrendSymbols])의 눈금이 끊겼거나 모른다 — 추세를 믿을 수 없다. 채권 · 파킹은 그날의 원 종가만 쓰므로 멈추지
  /// 않는다. ② 어느 종목이든 [to] 가 분할 · 병합의 첫날이거나, 나뉜 뒤인데 원장 수량이 아직 옛것이다([krStaleQuantityOn]).
  /// 다만 끊긴 자리가 [from]~[to] 안이고 판정이 스스로 잡는 크기면 그대로 준다(사유가 `PRICE_JUMP` 로 남는다). [withBroken] = 그대로 다 준다.
  Map<String, Map<String, KrBar>> krBars(
    List<String> symbols, {
    required String from,
    required String to,
    bool withBroken = false,
  }) {
    final PreparedStatement q = _db.prepare(
      'SELECT trade_date, close, volume FROM daily_prices '
      "WHERE market = 'KR' AND symbol = ? AND trade_date BETWEEN ? AND ? ORDER BY trade_date",
    );
    try {
      return <String, Map<String, KrBar>>{
        for (final String s in symbols)
          s: <String, KrBar>{
            for (final Row r in q.select(<Object>[s, from, to]))
              if (withBroken ||
                  r['trade_date'] != to ||
                  _planReady(s, from: from, to: to))
                r['trade_date'] as String: KrBar(
                  close: (r['close'] as num).toDouble(),
                  volume: (r['volume'] as num).toDouble(),
                ),
          },
      };
    } finally {
      q.close();
    }
  }

  /// [symbol] 의 [to] 행을 계획 판정에 내줘도 되는가.
  bool _planReady(String symbol, {required String from, required String to}) {
    final ScaleBreak? b = krScaleBreak(symbol, to: to);
    if (b != null &&
        b.date == to &&
        b.previousDate.compareTo(from) >= 0 &&
        b.change.abs() >= _judgeMaxJump) {
      return true;
    }
    if (kKrTrendSymbols.contains(symbol) &&
        (b != null || _hasUnscaledKr(symbol, to: to))) {
      return false;
    }
    return !krRawJumpOn(symbol, from: from, to: to) &&
        krStaleQuantityOn(symbol, to: to) == null;
  }

  /// `judgeKrPlanDay` 의 기본 상한과 같다(FR-112 · 시험이 맞댄다).
  static const double _judgeMaxJump = 0.6;
}
