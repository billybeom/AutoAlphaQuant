// 분할 · 병합 · 분배락 뒤에도 수정 종가 이력이 한 눈금인가(설계 13 §8 R436 · 01 §8 미결 580). 원천 = 가짜 포트(네트워크 0).
//
// 🔵 잡는 것: ① 1:5 분할 · 5:1 병합 · 분배락 = 저장된 이력이 통째로 새 눈금(추세 판정 = 분할이 없던 것과 같다) · 원 종가 · 거래량 ·
//    거래대금은 그날 그대로 ② 🔴 다시 받지 못함 · 저장된 날이 빠진 응답 · 쓰다가 끊김 = 한 줄도 안 바뀌고 그날 행도 없다(계획 멈춤) →
//    다음 회차가 고친다 ③ 🔴 원천이 소급하지 않음 = 이력은 끊긴 채 남고 계획 · 하루 판정이 멈춘다 · 늦게 소급하면 저절로 낫는다
//    ④ 두 종목 가운데 하나만 분할 = 다른 종목은 호출도 값도 그대로 ⑤ 평소 · 거래량만 다름 = 호출이 늘지 않는다 ⑥ 지수 · 미국 계열은
//    지금 규칙(덧붙이기만) 그대로 ⑦ 월말 계획 전체 길 = 분할이 있어도 같은 추세 · 못 고치면 계획 0 · 이미 낸 계획은 안 바뀐다.

import 'dart:convert';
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

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);
final ExchangeCalendar _us = frozenExchangeCalendar(Market.us);

/// [day] 의 KST [h]시.
DateTime _kst(String day, int h) =>
    DateTime.parse('${day}T00:00:00Z').add(Duration(hours: h - 9));

/// [from]~[to] 의 KR 세션.
List<String> _sessions(String from, String to) => <String>[
  for (String d = from; d.compareTo(to) <= 0; d = plusDays(d, 1))
    if (_kr.isSession(TradeDate(d))) d,
];

const String _split = '133690';
const String _other = '411060';

/// 증권사 흉내 — 원 종가 이력 + 배율이 바뀐 날들. 수정 종가 = 그날 뒤(그날 제외)의 배율을 모두 곱한 값(원 단위 반올림).
class _Broker implements DailyQuoteFeed {
  final Map<String, Map<String, double>> raw = <String, Map<String, double>>{};

  /// 종목 → (그 배율이 처음 붙는 날, 그 앞 가격에 곱하는 수, 이 날부터 소급해 보여 준다).
  final Map<String, List<(String, double, String)>> events =
      <String, List<(String, double, String)>>{};

  /// 응답에서 빼는 (종목 · 날).
  final Set<(String, String)> hidden = <(String, String)>{};

  /// 이 종목의 [n]번째 요청부터 죽는다.
  final Map<String, int> dieAt = <String, int>{};

  /// 이 종목의 [n]번째 요청은 배율이 바뀌기 전 값을 준다.
  final Map<String, int> staleAt = <String, int>{};
  final List<String> calls = <String>[];
  double volume = 1000;
  String today = '';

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
    calls.add('$symbol ${adjust.name} $from~$to');
    final int nth = calls.where((String c) => c.startsWith('$symbol ')).length;
    if (nth >= (dieAt[symbol] ?? 1 << 30)) {
      throw const QuoteFeedDown('HTTP 503', attempts: 4);
    }
    double shown(String day, double close) {
      if (adjust == PriceAdjust.raw || nth == staleAt[symbol]) return close;
      double f = 1;
      for (final (String first, double k, String seen)
          in events[symbol] ?? const <(String, double, String)>[]) {
        if (day.compareTo(first) < 0 && today.compareTo(seen) >= 0) f *= k;
      }
      return (close * f).roundToDouble();
    }

    return QuoteFetch(
      bars: <QuoteBar>[
        for (final MapEntry<String, double> e
            in (raw[symbol] ?? const <String, double>{}).entries)
          if (e.key.compareTo(from) >= 0 &&
              e.key.compareTo(to) <= 0 &&
              e.key.compareTo(today) <= 0 &&
              !hidden.contains((symbol, e.key)))
            QuoteBar(
              date: e.key,
              close: shown(e.key, e.value),
              open: shown(e.key, e.value),
              high: shown(e.key, e.value) + 1,
              low: shown(e.key, e.value) - 1,
              volume: volume,
              tradeValue: volume * 7,
            ),
      ],
      pageBodies: <String>['{"p":"$symbol ${adjust.name} $from $to"}'],
      attempts: 1,
    );
  }
}

const String _seedAt = '2026-08-15T00:00:00.000Z';

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late _Broker broker;

  // 이력 = 2025-05 ~ 2026-07-31(월말) · 분할 첫날 = 07-29(수).
  const String first = '2025-05-02';
  const String before = '2026-07-28';
  const String exDay = '2026-07-29';
  const String monthEnd = '2026-07-31';
  final String overlap = plusDays(before, -kKrScaleOverlapDays);
  final List<String> days = _sessions(first, monthEnd);

  /// 완만히 오르는 값(하루 +20) — 추세 = 전부 보유.
  double base(String day, double start) => start + 20.0 * days.indexOf(day);

  /// [ratio] = 분할 뒤 가격 배율(1:5 분할 = 0.2 · 5:1 병합 = 5).
  void quotes({double ratio = 1, String seen = exDay}) {
    for (final (String s, double start) in <(String, double)>[
      (_split, 100000),
      (_other, 15000),
      ('0085P0', 10000),
      ('214980', 100000),
    ]) {
      broker.raw[s] = <String, double>{
        for (final String d in days)
          d: s == _split && d.compareTo(exDay) >= 0
              ? (base(d, start) * ratio).roundToDouble()
              : base(d, start),
      };
    }
    if (ratio != 1) {
      broker.events[_split] = <(String, double, String)>[(exDay, ratio, seen)];
    }
  }

  void at(String day, [int hour = 20]) {
    clock.t = _kst(day, hour);
    broker.today = day;
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_scale_');
    db = openLocalLedger(dir.path, RunMode.live);
    clock = _Clock(DateTime.utc(2026));
    broker = _Broker();
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  QuoteCollector collector() =>
      QuoteCollector(db, feed: broker, clock: clock, kr: _kr, us: _us);
  SqliteMarketStore store() => SqliteMarketStore(db);
  Future<QuoteCollectResult> collect([String s = _split]) =>
      collector().collectOne(QuoteTarget.krPlan(s));

  /// 저장된 행 — 날짜 · 수정 · 원 · 거래량.
  List<(String, double, double?, int)> rows([String s = _split]) =>
      <(String, double, double?, int)>[
        for (final PriceBar b in store().readBars('KR', s))
          (b.tradeDate, b.close, b.closeUnadj, b.volume),
      ];
  double closeOn(String day, [String s = _split]) =>
      rows(s).singleWhere((r) => r.$1 == day).$2;

  /// B 추세 판정(월말 잡과 같은 셈).
  double trend([String s = _split]) => sleeveBTargetWeight(
    monthlyLastCloses(<(String, double)>[
      for (final PriceBar b in store().readBars('KR', s))
        (b.tradeDate, b.close),
    ], '2026-07'),
    lookbackMonths: p0sMonthEndConfig().lookbackMonths,
  );

  /// 월말 잡이 쓰는 판정(종목 하나).
  KrDayVerdict gate(String day, [String s = _split]) => judgeKrPlanDay(
    TradeDate(day),
    <String>[s],
    store().krBars(
      <String>[s],
      from: _kr.nthSessionBefore(TradeDate(day), 1).yyyyMmDd,
      to: day,
    ),
    _kr,
  );
  List<String> gaps() => <String>[
    for (final StoredGap g in SqliteGapStore(db).all()) g.gapId,
  ];

  /// KQ11 시드 한 날(하루 판정이 함께 받는다).
  void seedKosdaq() {
    broker.raw[MarketSymbols.kosdaq] = <String, double>{
      for (final String d in days) d: 900,
    };
    store().insertBars(
      'KR',
      MarketSymbols.kosdaq,
      const <PriceBar>[
        PriceBar(
          tradeDate: before,
          open: 900,
          high: 901,
          low: 899,
          close: 900,
          volume: 1000,
        ),
      ],
      source: MarketDataSource.seedBundle,
      fetchedAt: _seedAt,
    );
  }

  Future<DailyDataReport> daily(String day) {
    at(day);
    return DailyDataJob(
      db,
      collector: collector(),
      kr: _kr,
      clock: clock,
      krSymbols: const <String>[_split, _other],
    ).run(TradeDate(day));
  }

  group('🔴 배율이 바뀌면 이력을 통째로 새 눈금으로', () {
    for (final (String name, double ratio) in <(String, double)>[
      ('1:5 분할', 0.2),
      ('1:2 분할(60% 판정 밑)', 0.5),
      ('5:1 병합', 5),
      ('분배락 0.3%', 0.997),
    ]) {
      test('$name — 추세 = 그대로 · 원 종가 · 거래량 · 거래대금은 그날 그대로', () async {
        quotes(ratio: ratio);
        at(before);
        await collect();
        final List<(String, double, double?, int)> old = rows();
        expect(trend(), 1);

        at(monthEnd);
        broker.volume = 5000; // 수정 조회는 거래량도 고쳐 준다(실험 5 표본).
        broker.calls.clear();
        final QuoteCollectResult r = await collect();

        expect(r.outcome, FetchOutcome.ok);
        expect(r.write!.inserted, 3);
        expect(r.rescaled, old.length);
        expect(r.detail, contains('새 눈금 ${old.length}행'));
        expect(trend(), 1);
        final List<(String, double, double?, int)> now = rows();
        expect(now.length, old.length + 3);
        for (int i = 0; i < old.length; i++) {
          expect(now[i], (
            old[i].$1,
            (old[i].$2 * ratio).roundToDouble(),
            old[i].$3,
            old[i].$4,
          ));
        }
        expect(closeOn(exDay), broker.raw[_split]![exDay]);
        expect(
          db
              .select(
                "SELECT COUNT(*) AS n FROM daily_prices WHERE symbol = '$_split' AND trade_value = volume * 7",
              )
              .single['n'],
          now.length,
        );
        expect(gate(monthEnd).proceed, isTrue);
        expect(gaps(), isEmpty);
        // 겹친 창 둘(수정 = 2주 앞부터 · 원) + 이력 한 번(수정만).
        expect(broker.calls, <String>[
          '$_split adjusted $overlap~$monthEnd',
          '$_split raw $before~$monthEnd',
          '$_split adjusted ${old.first.$1}~$monthEnd',
        ]);

        // 다음 회차 = 평소로 돌아온다.
        broker.calls.clear();
        expect((await collect()).upToDate, isTrue);
        expect(broker.calls, isEmpty);
      });
    }

    test('400일보다 오래된 행도 함께 바꾼다(옛 눈금이 남지 않는다)', () async {
      quotes(ratio: 0.2);
      final List<PriceBar> older = <PriceBar>[
        for (final String d in days.take(20))
          PriceBar(
            tradeDate: d,
            open: base(d, 100000),
            high: base(d, 100000) + 1,
            low: base(d, 100000) - 1,
            close: base(d, 100000),
            closeUnadj: base(d, 100000),
            volume: 9,
          ),
      ];
      store().insertBars(
        'KR',
        _split,
        older,
        source: MarketDataSource.kis,
        fetchedAt: _seedAt,
      );
      at(before);
      await collect(); // 마지막 저장일부터 이어 받는다.
      expect(rows().first.$1, days.first);
      expect(
        days.first.compareTo(plusDays(monthEnd, -kKrFirstBackfillDays)) < 0,
        isTrue,
      );
      at(monthEnd);
      await collect();
      expect(closeOn(days.first), (base(days.first, 100000) * 0.2).round());
      expect(closeOn(before), (base(before, 100000) * 0.2).round());
    });

    test('추세에 필요한 월말 수가 줄지 않는다(다시 받기 앞뒤 같은 달)', () async {
      quotes(ratio: 0.2);
      at(before);
      await collect();
      at(monthEnd);
      await collect();
      final Set<String> months = <String>{
        for (final (String d, double _, double? _, int _) in rows())
          d.substring(0, 7),
      };
      expect(months.length, greaterThanOrEqualTo(12));
    });

    test('두 종목 가운데 하나만 분할 — 다른 종목은 호출도 값도 평소 그대로', () async {
      quotes(ratio: 0.2);
      at(before);
      await collect();
      await collect(_other);
      final List<(String, double, double?, int)> old = rows(_other);
      at(monthEnd);
      broker.calls.clear();
      await collect();
      final QuoteCollectResult o = await collect(_other);
      expect((o.rescaled, o.write!.inserted), (0, 3));
      expect(rows(_other).take(old.length), old);
      expect(broker.calls.where((String c) => c.startsWith(_other)), <String>[
        '$_other adjusted $overlap~$monthEnd',
        '$_other raw $before~$monthEnd',
      ]);
      expect((trend(), trend(_other)), (1, 1));
    });
  });

  group('눈금이 끊겼나(이웃한 두 행)', () {
    ScaleBreak? of(List<double> closes) => latestScaleBreak(<(String, double)>[
      for (int i = 0; i < closes.length; i++) ('d$i', closes[i]),
    ]);

    test('가격제한폭 ±30% 와 반올림 1원까지는 끊김이 아니다', () {
      expect(of(const <double>[]), isNull);
      expect(of(const <double>[10000]), isNull);
      expect(of(const <double>[10000, 13001, 9100]), isNull);
      expect(of(const <double>[10000, 13002])!.date, 'd1');
      expect(of(const <double>[10000, 6999]), isNull);
      expect(of(const <double>[10000, 6998])!.date, 'd1');
    });

    test('여럿이면 가장 최근 자리', () {
      final ScaleBreak b = of(const <double>[10000, 2000, 2000, 10000, 10000])!;
      expect((b.previousDate, b.date, b.change), ('d2', 'd3', 4));
    });

    test('krBars 가 판정에 맡기는 크기 = judgeKrPlanDay 의 기본 상한(60%)', () {
      // 상한 바로 위 = 판정이 스스로 PRICE_JUMP · 바로 밑 = krBars 가 행을 빼서 멈춘다(어느 쪽이든 멈춘다).
      for (final (double close, DataGapCause cause) in <(double, DataGapCause)>[
        (40000, DataGapCause.priceJump),
        (40001, DataGapCause.missingRow),
      ]) {
        db.execute('DELETE FROM daily_prices');
        store().insertBars(
          'KR',
          _split,
          <PriceBar>[
            for (final (String d, double c) in <(String, double)>[
              (before, 100000),
              (exDay, close),
            ])
              PriceBar(
                tradeDate: d,
                open: c,
                high: c,
                low: c,
                close: c,
                volume: 1,
              ),
          ],
          source: MarketDataSource.kis,
          fetchedAt: _seedAt,
        );
        expect(
          gate(exDay).issues.map((DataIssue i) => i.cause),
          contains(cause),
        );
        expect(gate(exDay).proceed, isFalse);
      }
    });
  });

  group('평소 = 바깥 호출이 늘지 않는다', () {
    test('배율이 그대로 = 겹친 창 둘뿐 · 거래량만 달라도 분할로 보지 않는다', () async {
      quotes();
      at(before);
      await collect();
      final List<(String, double, double?, int)> old = rows();
      at(monthEnd);
      broker.volume = 2000;
      broker.calls.clear();
      final QuoteCollectResult r = await collect();
      expect((r.rescaled, r.write!.inserted), (0, 3));
      expect(broker.calls, hasLength(2));
      expect(rows().take(old.length), old);
    });

    test('지수는 지금 규칙 그대로 — 겹친 날이 달라도 옛 값을 고치지 않고 다시 받지 않는다', () async {
      const String kq = MarketSymbols.kosdaq;
      broker.raw[kq] = <String, double>{for (final String d in days) d: 900};
      store().insertBars(
        'KR',
        kq,
        const <PriceBar>[
          PriceBar(
            tradeDate: before,
            open: 800,
            high: 801,
            low: 799,
            close: 800,
            volume: 1,
          ),
        ],
        source: MarketDataSource.seedBundle,
        fetchedAt: _seedAt,
      );
      at(monthEnd);
      final QuoteCollectResult r = await collector().collectOne(
        kRegimeQuoteTargets.last,
      );
      expect((r.rescaled, r.write!.overlapRevised), (0, 1));
      expect(broker.calls, hasLength(1));
      expect(closeOn(before, kq), 800);
    });
  });

  group('🔴 고치지 못하면 한 줄도 바꾸지 않고 멈춘다', () {
    test('이력 다시 받기 실패 = 그날 행 없음 · 판정 멈춤 → 다음 회차가 고친다', () async {
      quotes(ratio: 0.2);
      at(before);
      await collect();
      final List<(String, double, double?, int)> old = rows();
      at(monthEnd);
      broker.calls.clear();
      broker.dieAt[_split] = 3; // 겹친 창 둘은 받고 이력에서 죽는다.
      final QuoteCollectResult r = await collect();
      expect(r.failed, isTrue);
      expect(r.detail, endsWith('시도 6'));
      expect(rows(), old);
      expect(trend(), 1, reason: '옛 눈금끼리는 아직 맞다');
      expect(gate(monthEnd).proceed, isFalse);
      expect(gaps(), <String>['prices:$_split:$exDay:MISSING_ROW']);

      broker.dieAt.clear();
      expect((await collect()).rescaled, old.length);
      expect((trend(), gate(monthEnd).proceed), (1, true));
    });

    test('저장된 날이 빠진 응답 = 실패(두 눈금이 섞이지 않는다)', () async {
      quotes(ratio: 0.2);
      at(before);
      await collect();
      final List<(String, double, double?, int)> old = rows();
      at(monthEnd);
      broker.hidden.add((_split, days[days.length - 60]));
      final QuoteCollectResult r = await collect();
      expect(r.failed, isTrue);
      expect(r.detail, contains(days[days.length - 60]));
      expect(rows(), old);
      expect(gate(monthEnd).proceed, isFalse);
    });

    test('겹친 날이 응답에 하나도 없으면 견줄 수 없다 → 이력을 물어 확인하고, 없으면 실패', () async {
      quotes(ratio: 0.997); // 제한폭 안이라 겹친 날로만 알 수 있다.
      at(before);
      await collect();
      final List<(String, double, double?, int)> old = rows();
      at(monthEnd);
      for (final String d in days.where(
        (String d) => d.compareTo(overlap) >= 0 && d.compareTo(before) <= 0,
      )) {
        broker.hidden.add((_split, d));
      }
      final QuoteCollectResult r = await collect();
      expect(r.failed, isTrue);
      expect(rows(), old);
      expect(gate(monthEnd).proceed, isFalse);
      broker.hidden.clear();
      expect((await collect()).rescaled, old.length);
    });

    test('두 응답의 눈금이 서로 다르면 실패(한쪽이 옛 값을 준 것)', () async {
      quotes(ratio: 0.997);
      at(before);
      await collect();
      final List<(String, double, double?, int)> old = rows();
      at(monthEnd);
      broker.calls.clear();
      broker.staleAt[_split] = 3; // 겹친 창은 새 눈금 · 이력은 옛 눈금.
      expect((await collect()).failed, isTrue);
      expect(rows(), old);
      broker.staleAt.clear();
      expect((await collect()).rescaled, old.length);
    });

    test('쓰다가 끊김 = 통째로 되돌린다(옛 눈금 · 새 눈금이 섞이지 않는다)', () async {
      quotes(ratio: 0.2);
      at(before);
      await collect();
      final List<(String, double, double?, int)> old = rows();
      final int logs = SqliteFetchLog(db).all().length;
      db.execute(
        'CREATE TEMP TRIGGER cut BEFORE UPDATE ON main.daily_prices '
        "WHEN NEW.trade_date = '${days[days.length - 60]}' "
        "BEGIN SELECT RAISE(ABORT, 'cut'); END",
      );
      at(monthEnd);
      await expectLater(collect(), throwsA(isA<SqliteException>()));
      expect(rows(), old);
      expect(SqliteFetchLog(db).all(), hasLength(logs));
      expect(gate(monthEnd).proceed, isFalse);

      db.execute('DROP TRIGGER cut');
      expect((await collect()).rescaled, old.length);
      expect(trend(), 1);
    });
  });

  group('🔴 원천이 과거를 소급하지 않으면(가정이 틀렸을 때)', () {
    for (final (String name, double ratio) in <(String, double)>[
      ('1:5 분할', 0.2),
      ('1:2 분할', 0.5),
      ('5:1 병합', 5),
    ]) {
      test('$name — 원 종가는 남기고 계획은 멈춘다 · 뒷날에도 멈춘 채', () async {
        quotes(ratio: ratio, seen: '9999-12-31');
        at(before);
        await collect();
        at(exDay);
        final QuoteCollectResult r = await collect();
        expect(r.failed, isFalse);
        expect(r.scaleBreak, exDay);
        expect(r.detail, contains('눈금 끊김 $exDay'));
        expect(rows().last.$3, broker.raw[_split]![exDay]);
        expect(gate(exDay).proceed, isFalse);
        expect(gaps(), <String>['prices:$_split:$exDay:PRICE_JUMP']);

        at(monthEnd);
        await collect();
        expect(gate(monthEnd).proceed, isFalse);
        expect(gaps(), <String>['prices:$_split:$exDay:PRICE_JUMP']);
      });
    }

    test('하루 늦게 소급하면 저절로 낫는다 — 이미 최신이어도 끊겨 있으면 다시 받는다', () async {
      quotes(ratio: 0.2, seen: '2026-07-30');
      at(before);
      await collect();
      at(exDay);
      expect((await collect()).scaleBreak, exDay);
      // 다음 날 아침 08:00 — 끝난 세션은 그대로 07-29(받을 새 날이 없다).
      at('2026-07-30', 8);
      broker.calls.clear();
      final QuoteCollectResult r = await collect();
      expect(r.upToDate, isFalse);
      expect((r.scaleBreak, r.write!.inserted), (null, 0));
      expect(r.rescaled, greaterThan(200));
      expect(broker.calls, <String>[
        '$_split adjusted ${rows().first.$1}~$exDay',
      ]);
      expect(store().krScaleBreak(_split, to: exDay), isNull);
      expect((await collect()).upToDate, isTrue);
    });

    test('제한폭 안의 변화(5:4 분할 · 분배락)를 하루 늦게 소급해도 안다 — 겹친 날을 2주치 견준다', () async {
      for (final double ratio in <double>[0.8, 0.997]) {
        db.execute('DELETE FROM daily_prices');
        quotes(ratio: ratio, seen: '2026-07-30');
        at(before);
        await collect();
        at(exDay);
        expect((await collect()).rescaled, 0);
        at('2026-07-30');
        broker.calls.clear();
        final QuoteCollectResult r = await collect();
        // 07-29 는 새 눈금 그대로 · 그 앞만 바뀐다.
        expect(r.rescaled, rows().length - 2, reason: '$ratio');
        expect(closeOn(before), (base(before, 100000) * ratio).round());
        expect(broker.calls, hasLength(3));
      }
    });

    test('끊긴 채 다시 받기도 실패 = 실패로 적되 오지 않은 날의 결측은 만들지 않는다', () async {
      quotes(ratio: 0.2, seen: '9999-12-31');
      at(before);
      await collect();
      at(exDay);
      await collect();
      at('2026-07-30', 8);
      broker.dieAt[_split] = 1;
      final QuoteCollectResult r = await collect();
      expect(r.failed, isTrue);
      expect(gaps(), <String>['prices:$_split:$exDay:PRICE_JUMP']);
      expect(gate(exDay).proceed, isFalse);
    });

    test('🔴 분할 첫날(원 종가가 제한폭을 넘게 뜀) = 눈금을 고쳤어도 그날은 계획을 세우지 않는다', () async {
      for (final (double ratio, bool stops) in <(double, bool)>[
        (0.2, true),
        (0.5, true),
        (5, true),
        (0.997, false), // 분배락은 멈추지 않는다.
      ]) {
        db.execute('DELETE FROM daily_prices');
        quotes(ratio: ratio);
        at(before);
        await collect();
        at(exDay);
        expect((await collect()).scaleBreak, isNull);
        expect(gate(exDay).proceed, !stops, reason: '$ratio');
        at('2026-07-30');
        await collect();
        expect(gate('2026-07-30').proceed, isTrue, reason: '$ratio 다음 날');
      }
      expect(gaps(), isEmpty);
    });

    test('하루 판정(daily_data) = 분할 첫날 하루만 말한다(1:2 · 눈금은 고쳤다)', () async {
      quotes(ratio: 0.5);
      seedKosdaq();
      expect((await daily(before)).alerts, isEmpty);
      final DailyDataReport r = await daily(exDay);
      expect(
        <String>[for (final DataIssue i in r.verdict.issues) '$i'],
        <String>['$_split $exDay PRICE_JUMP'],
      );
      expect(r.alerts, <String>{AlertCodes.dataSourceDown});
      expect((await daily('2026-07-30')).alerts, isEmpty);
      expect(gaps(), <String>['prices:$_split:$exDay:PRICE_JUMP']);
      expect(trend(), 1);
    });

    // 0.5 = 하루 판정(60%)이 못 잡는 크기 · 0.2 = 판정도 같은 말을 한다(두 번 적지 않는다).
    for (final double ratio in <double>[0.5, 0.2]) {
      test(
        '하루 판정(daily_data) = 끊긴 종목만 PRICE_JUMP · P1 코드 · 결측 한 행($ratio)',
        () async {
          quotes(ratio: ratio, seen: '9999-12-31');
          seedKosdaq();
          expect((await daily(before)).alerts, isEmpty);
          for (final String d in <String>[exDay, monthEnd]) {
            final DailyDataReport r = await daily(d);
            expect(r.failedKeys, isEmpty);
            expect(r.verdict.calendarSuspect, isFalse);
            expect(
              <String>[for (final DataIssue i in r.verdict.issues) '$i'],
              <String>['$_split $exDay PRICE_JUMP'],
            );
            expect(r.alerts, <String>{AlertCodes.dataSourceDown});
          }
          expect(gaps(), <String>['prices:$_split:$exDay:PRICE_JUMP']);
        },
      );
    }
  });

  group('월말 계획 전체 길(진짜 메우기 부품)', () {
    late Directory template;
    setUpAll(() async {
      template = Directory.systemTemp.createTempSync('aaq_scale_tpl_');
      final Database t = openLocalLedger(template.path, RunMode.live);
      importSeedBundle(t, <String, List<int>>{
        for (final SeedFile f in kSeedFiles)
          f.fileName: File('assets/seed/${f.fileName}').readAsBytesSync(),
      }, importedAt: _seedAt);
      await DailySignalJob(
        t,
        configHash: 'cfg_regime',
      ).run(const TradeDate(monthEnd));
      t.close();
    });
    tearDownAll(() => template.deleteSync(recursive: true));

    setUp(() {
      db.close();
      for (final FileSystemEntity f in template.listSync()) {
        if (f is File) {
          f.copySync('${dir.path}/${f.uri.pathSegments.last}');
        }
      }
      db = openLocalLedger(dir.path, RunMode.live);
    });

    MonthlyRebalanceJob job() {
      final http.Client net = MockClient(
        (http.Request r) async => http.Response('down', 503),
      );
      return MonthlyRebalanceJob(
        db,
        mode: RunMode.live,
        kr: _kr,
        us: _us,
        clock: clock,
        cash: <String, OrderBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.parse('10000000')),
        },
        holdings: () async => const <LedgerHolding>[],
        pensionAlias: 'pension',
        regimeConfigHash: 'cfg_regime',
        configHash: 'cfg_plan',
        refill: CollectorPlanDataRefill(
          db,
          feed: broker,
          fred: FredClient(net, sleep: (Duration _) async {}),
          ofr: OfrClient(net, sleep: (Duration _) async {}),
          clock: clock,
          kr: _kr,
          us: _us,
          krSymbols: p0sKrPlanSymbols(),
        ),
      );
    }

    /// 분할 전날까지 받아 두고 다음 달 첫 세션 아침(08-03 08:00)에 계획한다.
    Future<void> until(String day) async {
      at(day);
      for (final String s in p0sKrPlanSymbols()) {
        await collect(s);
      }
      at('2026-08-03', 8);
    }

    Map<String, List<double>> monthly() {
      final Map<String, Object?> inputs = jsonDecode(
        db.select('SELECT inputs FROM plan_snapshot').single['inputs']
            as String,
      ) as Map<String, Object?>;
      return <String, List<double>>{
        for (final MapEntry<String, Object?> e
            in (inputs['monthly_closes']! as Map<String, Object?>).entries)
          e.key: <double>[
            for (final Object? v in e.value! as List<Object?>)
              (v! as num).toDouble(),
          ],
      };
    }

    double held(List<double> closes) => sleeveBTargetWeight(
      closes,
      lookbackMonths: p0sMonthEndConfig().lookbackMonths,
    );

    test('1:5 분할이 있어도 추세 = 전부 보유(고치기 전 = 1/3 밑으로 떨어져 판다)', () async {
      quotes(ratio: 0.2);
      await until(before);
      final MonthlyRebalanceReport r = await job().run(
        const TradeDate(monthEnd),
      );
      expect(r.created, isTrue);
      expect(held(monthly()[_split]!), 1);
      expect(held(monthly()[_other]!), 1);
      expect(monthly()[_split]!.last, broker.raw[_split]![monthEnd]);
    });

    test('🔴 이력을 못 받으면 계획 0 → 살아난 뒤 다시 돌리면 계획이 선다', () async {
      quotes(ratio: 0.2);
      await until(before);
      broker.calls.clear();
      broker.dieAt[_split] = 3;
      await expectLater(
        job().run(const TradeDate(monthEnd)),
        throwsA(isA<MonthEndDataGapError>()),
      );
      expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
      broker.dieAt.clear();
      expect((await job().run(const TradeDate(monthEnd))).created, isTrue);
      expect(held(monthly()[_split]!), 1);
    });

    test('🔴 원천이 소급하지 않으면 계획 0(1:2 = 60% 판정이 못 잡는 크기)', () async {
      quotes(ratio: 0.5, seen: '9999-12-31');
      await until(before);
      await expectLater(
        job().run(const TradeDate(monthEnd)),
        throwsA(isA<MonthEndDataGapError>()),
      );
      expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
    });

    test('🔴 월말이 분할 첫날 = 계획 0(원장 수량이 아직 옛것) → 다음 세션에 늦게 선다', () async {
      quotes();
      broker.raw[_split]![monthEnd] = (base(monthEnd, 100000) * 0.2)
          .roundToDouble();
      broker.events[_split] = <(String, double, String)>[
        (monthEnd, 0.2, monthEnd),
      ];
      await until(before);
      await expectLater(
        job().run(const TradeDate(monthEnd)),
        throwsA(isA<MonthEndDataGapError>()),
      );
      expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
      expect(trend(), 1, reason: '눈금은 이미 고쳤다');

      for (final String s in p0sKrPlanSymbols()) {
        broker.raw[s]!['2026-08-03'] = broker.raw[s]![monthEnd]!;
      }
      at('2026-08-04', 8);
      final MonthlyRebalanceReport r = await job().run(
        const TradeDate(monthEnd),
        executionDay: const TradeDate('2026-08-04'),
      );
      expect(r.created, isTrue);
      expect(held(monthly()[_split]!), 1);
    });

    test('이미 낸 계획은 바뀌지 않는다 — 그 뒤 분할로 이력이 새 눈금이 되어도 같은 행', () async {
      quotes();
      await until(monthEnd);
      await job().run(const TradeDate(monthEnd));
      final Row plan = db.select('SELECT * FROM plan_snapshot').single;
      const String aug = '2026-08-04';
      broker.raw[_split]!['2026-08-03'] = 24000;
      broker.raw[_split]![aug] = 24010;
      broker.events[_split] = <(String, double, String)>[
        ('2026-08-03', 0.2, '2026-08-03'),
      ];
      at(aug);
      expect((await collect()).rescaled, greaterThan(200));
      expect((await job().run(const TradeDate(monthEnd))).created, isFalse);
      expect(
        db.select('SELECT * FROM plan_snapshot').single.values,
        plan.values,
      );
    });
  });
}
