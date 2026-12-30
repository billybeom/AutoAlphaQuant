// 눈금 검사가 추세와 상관없는 까닭으로 평가 · 계획을 멈추지 않는가(설계 13 §8 R453 · 01 §8 미결 623). 원천 = 가짜 포트(네트워크 0).
//
// 🔵 잡는 것: ⓑ ① 이력 다시 받기가 실패해도 오늘의 **원 종가**는 남아 저녁 평가가 선다 ② 겹친 날이 한 비율로 어긋나면 새 날을 옛 눈금으로
//    맞춰 적는다 → 추세 = 실패가 없던 것과 같다 · 다음 수집이 이력을 받으면 표가 똑같아진다 ③ 🔴 비율을 하나로 말할 수 없으면(늦은 소급)
//    추세 종목만 멈춘다 · 겹쳐 보는 2주가 지나도 저절로 풀리지 않는다 ④ 분배락(목) → 월말(금) → 계획(월).
//    ⓐ ⑤ 채권 · 파킹의 눈금이 끊겨도 계획이 선다 · 추세 종목은 그대로 멈춘다 · 원 종가 없음은 모든 종목이 멈춘다 ⑥ 🔴 채권 · 파킹이
//    나뉘었는데 원장 수량이 옛것 = 계획 0 → 정정하면 나뉘지 않은 것과 같은 계획 ⑦ 하루 판정의 알림이 같은 까닭만 말한다.
//    🆕 미결 632 — 보유 화면의 추세도 눈금을 모르는 행을 읽지 않는다(미리보기와 같은 값).
//    (평소 날이 고치기 전과 글자까지 같은지 = `price_rescale_test` 의 지문.)

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/local/position_replay_sql.dart'
    show krSignedFillsAfter;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/scale_broker.dart';

class _Clock implements Clock {
  _Clock(this.t);
  DateTime t;
  @override
  DateTime nowUtc() => t;
}

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);
final ExchangeCalendar _us = frozenExchangeCalendar(Market.us);

DateTime _kst(String day, int h) =>
    DateTime.parse('${day}T00:00:00Z').add(Duration(hours: h - 9));

List<String> _sessions(String from, String to) => <String>[
  for (String d = from; d.compareTo(to) <= 0; d = plusDays(d, 1))
    if (_kr.isSession(TradeDate(d))) d,
];

const String _ndx = '133690';
const String _gold = '411060';
const String _bond = '0085P0';
const String _park = '214980';
const String _never = '9999-12-31';
const String _seedAt = '2026-08-15T00:00:00.000Z';

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late ScaleBroker broker;
  late List<String> days;

  // 분배락(목) → 월말(금) → 계획(월) — 2027-01-28 → 01-29 → 02-01 과 같은 요일이다.
  const String before = '2026-07-29';
  const String exDay = '2026-07-30';
  const String monthEnd = '2026-07-31';
  const String planDay = '2026-08-03';
  const Map<String, double> starts = <String, double>{
    _ndx: 100000,
    _gold: 15000,
    _bond: 10000,
    _park: 100000,
  };

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_guard_');
    db = openLocalLedger(dir.path, RunMode.live);
    clock = _Clock(DateTime.utc(2026));
    broker = ScaleBroker();
    days = _sessions('2025-05-02', '2026-09-30');
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// 모든 종목의 이력 — [ratio] = [symbol] 이 [day] 부터 그 배율(0.5 = 1:2 분할) · [seen] = 과거를 고쳐 보여 주기 시작한 날.
  /// [step] = 하루 오름 폭(0 = 제자리).
  void quotes({
    String symbol = _ndx,
    double ratio = 1,
    String day = exDay,
    String? seen,
    double step = 20,
  }) {
    broker.events.clear();
    for (final MapEntry<String, double> e in starts.entries) {
      broker.raw[e.key] = <String, double>{
        for (final (int i, String d) in days.indexed)
          d:
              (e.value + step * i) *
              (e.key == symbol && d.compareTo(day) >= 0 ? ratio : 1),
      };
    }
    if (ratio != 1) {
      broker.events[symbol] = <(String, double, String)>[
        (day, ratio, seen ?? day),
      ];
    }
  }

  void at(String day, [int hour = 20]) {
    clock.t = _kst(day, hour);
    broker.today = day;
  }

  QuoteCollector collector() =>
      QuoteCollector(db, feed: broker, clock: clock, kr: _kr, us: _us);
  SqliteMarketStore store() => SqliteMarketStore(db);
  Future<QuoteCollectResult> collect([String s = _ndx]) =>
      collector().collectOne(QuoteTarget.krPlan(s));

  /// [on] 의 저녁마다 [symbols] 를 받는다.
  Future<void> evenings(List<String> on, List<String> symbols) async {
    for (final String day in on) {
      at(day);
      for (final String s in symbols) {
        await collect(s);
      }
    }
  }

  List<PriceBar> bars([String s = _ndx]) => store().readBars('KR', s);

  /// 저장된 값 전부(수집 시각만 뺀다).
  List<List<Object?>> table([String s = _ndx]) => <List<Object?>>[
    for (final Row r in db.select(
      'SELECT trade_date, open, high, low, close, close_unadj, volume, trade_value '
      "FROM daily_prices WHERE market = 'KR' AND symbol = ? ORDER BY trade_date",
      <Object?>[s],
    ))
      r.values,
  ];

  /// 저장된 마지막 행의 (날짜 · 원 종가) — 눈금을 모르는 행도 센다(저녁 평가 · 계획의 금액이 읽는 값).
  (Object?, Object?) lastRaw([String s = _ndx]) {
    final List<Object?> r = table(s).last;
    return (r[0], r[5]);
  }

  /// 실패가 한 번도 없었다면 남았을 표.
  Future<List<List<Object?>>> neverFailed(List<String> on) async {
    broker.noHistory.clear();
    broker.hidden.clear();
    db.execute('DELETE FROM daily_prices');
    await evenings(on, <String>[_ndx]);
    return table();
  }

  double trendAt(String day, [String s = _ndx]) => sleeveBTargetWeight(
    monthlyLastCloses(<(String, double)>[
      for (final PriceBar b in bars(s))
        if (b.tradeDate.compareTo(day) <= 0) (b.tradeDate, b.close),
    ], day.substring(0, 7)),
    lookbackMonths: p0sMonthEndConfig().lookbackMonths,
  );

  /// 월말 잡이 쓰는 판정(종목 하나) — 계획을 세워도 되나.
  bool open(String day, [String s = _ndx]) => judgeKrPlanDay(
    TradeDate(day),
    <String>[s],
    store().krBars(
      <String>[s],
      from: _kr.nthSessionBefore(TradeDate(day), 1).yyyyMmDd,
      to: day,
    ),
    _kr,
  ).proceed;

  List<String> gaps() => <String>[
    for (final StoredGap g in SqliteGapStore(db).all()) g.gapId,
  ];

  int seq = 0;

  /// 포지션 = 체결 합(운영에서는 체결 동기 · 정정이 같은 트랜잭션에서 쓴다).
  void position() {
    db.execute('DELETE FROM positions');
    for (final LedgerHolding h in krSignedFillsAfter(db, '2000-01-01')) {
      if (h.quantity == 0) continue;
      db.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', ?, ?, ?, 10000, '2026-02-02', 't')",
        <Object?>[h.symbol, h.strategyId, h.quantity],
      );
    }
  }

  List<LedgerHolding> held() => <LedgerHolding>[
    for (final Row r in db.select(
      'SELECT strategy_id, symbol, quantity FROM positions ORDER BY strategy_id, symbol',
    ))
      LedgerHolding(
        r['strategy_id'] as String,
        r['symbol'] as String,
        r['quantity'] as int,
      ),
  ];

  /// 브로커 체결 한 건(주문 → 체결) — 체결 id.
  String fill(
    String strategy,
    String symbol,
    int qty, {
    required String day,
    String side = 'BUY',
    RunMode mode = RunMode.live,
    DateTime? written,
  }) {
    final String id = 'i${++seq}', no = '$day:$seq';
    db.execute(
      'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
      'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
      "updated_at, mode) VALUES (?1, ?1, 't', ?2, 'KR', 'main', ?3, ?1, ?4, ?5, 'LIMIT', ?6, 1, 'FILLED', "
      "'cfg', 't', ?7)",
      <Object?>[id, day, strategy, symbol, side, qty, mode.wire],
    );
    db.execute(
      'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status) '
      "VALUES (?, ?, 't', 'FILLED')",
      <Object?>[no, id],
    );
    db.execute(
      'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, authored_at) '
      'VALUES (?1, ?2, ?3, ?4, 10000, ?5)',
      <Object?>[
        '$no#$qty',
        no,
        '${day}T01:00:00.000Z',
        qty,
        written?.toUtc().toIso8601String() ?? '${day}T01:00:00.000Z',
      ],
    );
    position();
    return '$no#$qty';
  }

  /// 잔고 점검이 쓰는 꼴의 수량 정정(`correctFill` — 되돌림 + 다시 적기 · 거래일은 옛날 그대로 · 적은 때 = [when]).
  void correct(String fillId, int qty, {required DateTime when}) {
    final String iso = when.toUtc().toIso8601String();
    db.execute(
      'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, authored_at, '
      "fill_kind, reverses_fill_id) SELECT ?1 || '~v', broker_order_no, executed_at, quantity, price, ?2, "
      "'REVERSAL', ?1 FROM executions WHERE execution_id = ?1",
      <Object?>[fillId, iso],
    );
    db.execute(
      'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, authored_at, '
      "fill_kind, restates_fill_id) SELECT ?1 || '~r', broker_order_no, executed_at, ?3, price, ?2, "
      "'RESTATEMENT', ?1 FROM executions WHERE execution_id = ?1",
      <Object?>[fillId, iso, qty],
    );
    position();
  }

  /// 정정(무효) — 되돌림만.
  void voidFill(String fillId, {required DateTime when}) {
    db.execute(
      'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, authored_at, '
      "fill_kind, reverses_fill_id) SELECT ?1 || '~v', broker_order_no, executed_at, quantity, price, ?2, "
      "'REVERSAL', ?1 FROM executions WHERE execution_id = ?1",
      <Object?>[fillId, when.toUtc().toIso8601String()],
    );
    position();
  }

  /// 잔고 대사 한 판의 결론(07:00 · 주문 뒤).
  void recon(String day, ReconAction action, {int hour = 7}) {
    final String iso = _kst(day, hour).toUtc().toIso8601String();
    db.execute(
      'INSERT INTO reconciliation_log (recon_id, run_at, matched, action_taken) VALUES (?, ?, ?, ?)',
      <Object?>[
        'rc-$iso',
        iso,
        action == ReconAction.matched ? 1 : 0,
        action.code,
      ],
    );
  }

  const List<String> threeDays = <String>[before, exDay, monthEnd];

  group('🔴 ⓑ 이력 다시 받기가 실패해도 오늘의 원 종가는 남는다', () {
    for (final (String name, double ratio) in <(String, double)>[
      ('분배락 0.3%', 0.997),
      ('5:4 분할', 0.8),
      ('1:2 분할', 0.5),
      ('1:5 분할', 0.2),
      ('5:1 병합', 5),
    ]) {
      test('$name — 옛 행은 그대로 · 새 날은 옛 눈금 · 다음 수집이 고치면 실패가 없던 표와 같다', () async {
        quotes(ratio: ratio);
        await evenings(<String>[before], <String>[_ndx]);
        final List<List<Object?>> old = table();
        broker.noHistory.add(_ndx);
        for (final String day in <String>[exDay, monthEnd]) {
          at(day);
          final QuoteCollectResult r = await collect();
          expect((r.write?.inserted, r.write?.overlapRevised), (1, 0));
          expect(r.detail, contains('HTTP 503(이력)'));
          final PriceBar b = bars().last;
          expect((b.tradeDate, b.closeUnadj), (day, broker.raw[_ndx]![day]));
          expect(
            b.close,
            closeTo(broker.raw[_ndx]![day]! / ratio, b.close * 1e-4),
          );
          // 시가 · 고가 · 저가도 같은 눈금이다(흉내 = 종가 · 종가 + 1 · 종가 − 1).
          expect(b.open, b.close);
          expect(b.high - b.close, closeTo(1 / ratio, 1e-3 / ratio));
          expect(b.close - b.low, closeTo(1 / ratio, 1e-3 / ratio));
          expect(trendAt(day), 1);
        }
        expect(table().take(old.length), old);
        expect(store().krScaleBreak(_ndx, to: monthEnd), isNull);
        expect(open(monthEnd), isTrue);
        expect(gaps(), isEmpty);

        broker.noHistory.clear();
        at(planDay);
        expect((await collect()).rescaled, greaterThan(200));
        final List<List<Object?>> healed = table();
        expect(healed, await neverFailed(<String>[...threeDays, planDay]));
      });
    }

    test('🔴 눈금이 섞이면 뒤집히는 추세도 맞다(값은 제자리 · 분배금만큼 실제로는 올랐다)', () async {
      quotes(ratio: 0.997, step: 0);
      // 분배락으로 0.3% 빠질 자리에서 0.2% 만 빠졌다 = 분배금까지 치면 0.1% 올랐다.
      for (final String d in days.where(
        (String d) => d.compareTo(exDay) >= 0,
      )) {
        broker.raw[_ndx]![d] = 99800;
      }
      await evenings(<String>[before], <String>[_ndx]);
      broker.noHistory.add(_ndx);
      await evenings(<String>[exDay, monthEnd], <String>[_ndx]);
      expect((bars().last.tradeDate, trendAt(monthEnd)), (monthEnd, 1));
      broker.noHistory.clear();
      await evenings(<String>[planDay], <String>[_ndx]);
      expect(trendAt(monthEnd), 1);
    });

    test('🔴 분할 첫날(원 종가가 뜀)은 이력을 못 받은 날에도 계획을 세우지 않는다', () async {
      quotes(ratio: 0.5);
      await evenings(<String>[before], <String>[_ndx]);
      broker.noHistory.add(_ndx);
      await evenings(<String>[exDay], <String>[_ndx]);
      expect(lastRaw(), (exDay, broker.raw[_ndx]![exDay]));
      expect(open(exDay), isFalse);
    });

    test('다시 받은 이력에 저장된 날이 빠졌거나 두 응답이 다르다 = 옛 이력을 그대로 쓰고 오늘은 남긴다', () async {
      for (final void Function() spoil in <void Function()>[
        () => broker.hidden.add((_ndx, days[days.indexOf(before) - 60])),
        () => broker.staleAt[_ndx] = 3,
        // 이력의 앞쪽만 새 눈금이다 — 그대로 쓰면 두 눈금이 섞인다.
        () => broker.staleInHistory.addAll(<(String, String)>[
          for (final String d in _sessions('2026-07-20', before)) (_ndx, d),
        ]),
      ]) {
        db.execute('DELETE FROM daily_prices');
        broker.hidden.clear();
        broker.staleAt.clear();
        broker.staleInHistory.clear();
        quotes(ratio: 0.997);
        await evenings(<String>[before], <String>[_ndx]);
        final List<List<Object?>> old = table();
        broker.calls.clear();
        spoil();
        at(exDay);
        final QuoteCollectResult r = await collect();
        expect((r.rescaled, r.write?.inserted), (0, 1));
        expect(table().take(old.length), old);
        expect(lastRaw(), (exDay, broker.raw[_ndx]![exDay]));
        expect((trendAt(exDay), open(exDay)), (1, true));
      }
    });

    test('증권사가 과거를 고쳐 주지 않는데 이력도 못 받음 = 원 종가는 남기고 추세 종목은 멈춘다', () async {
      quotes(ratio: 0.5, seen: _never);
      await evenings(<String>[before], <String>[_ndx]);
      broker.noHistory.add(_ndx);
      at(exDay);
      expect((await collect()).scaleBreak, exDay);
      await evenings(<String>[monthEnd], <String>[_ndx]);
      expect(lastRaw(), (monthEnd, broker.raw[_ndx]![monthEnd]));
      expect(open(monthEnd), isFalse);
      expect(gaps(), <String>['prices:$_ndx:$exDay:PRICE_JUMP']);
    });
  });

  group('🔴 ⓑ 비율을 하나로 말할 수 없는 날(늦은 소급) — 원 종가만 남기고 추세 종목은 멈춘다', () {
    /// 분배락 날은 옛 이력을 그대로 주고 다음 날에야 고쳐 주는데, 그날 이력을 못 받았다.
    Future<QuoteCollectResult> late(String symbol, {double ratio = 0.8}) async {
      quotes(symbol: symbol, ratio: ratio, seen: monthEnd);
      await evenings(<String>[before], <String>[symbol]);
      at(exDay);
      expect((await collect(symbol)).rescaled, 0);
      broker.noHistory.add(symbol);
      at(monthEnd);
      return collect(symbol);
    }

    for (final double ratio in <double>[0.8, 0.997]) {
      test('추세 종목 = 원 종가 있음 · 계획 멈춤 → 이력을 받으면 실패가 없던 표($ratio)', () async {
        final QuoteCollectResult r = await late(_ndx, ratio: ratio);
        expect(r.failed, isTrue);
        expect(lastRaw(), (monthEnd, broker.raw[_ndx]![monthEnd]));
        expect(open(monthEnd), isFalse);
        expect(gaps(), isEmpty, reason: '그날 행은 있다');

        // 같은 날 한 시간 뒤 다시 물어 받으면 그 자리에서 낫는다.
        broker.noHistory.clear();
        at(monthEnd, 21);
        expect((await collect()).rescaled, greaterThan(200));
        expect(open(monthEnd), isTrue);
        final List<List<Object?>> healed = table();
        expect(healed, await neverFailed(threeDays));
      });
    }

    test('🔴 겹쳐 보는 2주가 지나도 멈춘 채다 — 받은 날에야 풀린다', () async {
      await late(_ndx);
      final List<String> later = _sessions(planDay, '2026-08-28');
      expect(later.length, greaterThan(15));
      for (final String day in later) {
        at(day);
        expect((await collect()).failed, isTrue, reason: day);
        expect(lastRaw(), (day, broker.raw[_ndx]![day]));
        expect(open(day), isFalse, reason: day);
      }
      broker.noHistory.clear();
      at(later.last, 21);
      expect((await collect()).failed, isFalse);
      expect((open(later.last), trendAt(later.last)), (true, 1));
      final List<List<Object?>> healed = table();
      expect(healed, await neverFailed(<String>[...threeDays, ...later]));
    });

    test('그 뒤 통째로 실패한 날의 결측은 실제로 빈 날만 적는다(원 종가가 있는 날은 빼고)', () async {
      await late(_ndx);
      at(planDay);
      broker.calls.clear();
      broker.dieAt[_ndx] = 1;
      expect((await collect()).failed, isTrue);
      expect(gaps(), <String>[
        'prices:$_ndx:${plusDays(monthEnd, 1)}:MISSING_ROW',
      ]);
    });

    test('추세를 안 보는 종목은 멈추지 않는다', () async {
      final QuoteCollectResult r = await late(_bond);
      expect(r.failed, isTrue);
      expect(lastRaw(_bond), (monthEnd, broker.raw[_bond]![monthEnd]));
      expect(open(monthEnd, _bond), isTrue);
    });

    test('모르는 행은 눈금이 끊긴 자리로 치지 않는다(끊긴 것이 아니라 모르는 것이다)', () async {
      quotes(ratio: 0.5);
      await evenings(<String>[before], <String>[_ndx]);
      broker.hidden.add((_ndx, before));
      at(exDay);
      expect((await collect()).failed, isTrue);
      expect(lastRaw(), (exDay, broker.raw[_ndx]![exDay]));
      expect(store().krScaleBreak(_ndx, to: exDay), isNull);
      expect(store().krScaleCloses(_ndx, to: exDay).last.$1, before);
      expect(open(exDay), isFalse);
    });

    test('마지막 저장일이 응답에 없다 = 견줄 수 없다 → 원 종가만 남긴다', () async {
      quotes(ratio: 0.997);
      await evenings(<String>[before], <String>[_ndx]);
      final List<List<Object?>> old = table();
      broker.hidden.add((_ndx, before));
      at(exDay);
      expect((await collect()).failed, isTrue);
      expect(table().take(old.length), old);
      expect(lastRaw(), (exDay, broker.raw[_ndx]![exDay]));
      expect(open(exDay), isFalse);
      broker.hidden.clear();
      at(exDay, 21);
      expect((await collect()).rescaled, old.length);
      expect(open(exDay), isTrue);
    });
  });

  test('ⓑ 저녁 평가 — 가진 종목의 이력을 못 받은 날에도 평가 행이 선다(제때 소급 · 늦은 소급)', () async {
    for (final String seen in <String>[exDay, monthEnd]) {
      db.execute('DELETE FROM daily_prices');
      broker.noHistory.clear();
      quotes(ratio: 0.997, seen: seen);
      await evenings(<String>[before], <String>[_ndx]);
      if (seen == exDay) broker.noHistory.add(_ndx);
      await evenings(<String>[exDay], <String>[_ndx]);
      broker.noHistory.add(_ndx);
      await evenings(<String>[monthEnd], <String>[_ndx]);
      for (final String day in <String>[exDay, monthEnd]) {
        final EquitySnapshotReport r = await EquitySnapshotJob(
          db,
          cash: <String, AccountBroker>{
            'main': FakeOrderBroker(cashKrw: Decimal.parse('1000')),
          },
          accountByStrategy: const <String, String>{'P0S_B': 'main'},
          mode: RunMode.live,
          holdings: () async => const <LedgerHolding>[
            LedgerHolding('P0S_B', _ndx, 3),
          ],
          clock: clock,
        ).run(TradeDate(day));
        expect(
          r.row.positionsValue,
          closeTo(broker.raw[_ndx]![day]! * 3, 1e-6),
        );
      }
    }
  });

  test(
    'ⓑ 2027-01-28 분배락 → 01-29 월말 → 02-01 계획 앞 — 내리 못 받아도 문이 열리고 추세가 맞다',
    () async {
      const String ex = '2027-01-28', end = '2027-01-29', plan = '2027-02-01';
      days = _sessions('2025-11-03', '2027-02-26');
      quotes(ratio: 0.997, day: ex);
      await evenings(<String>['2027-01-27'], <String>[_ndx]);
      broker.noHistory.add(_ndx);
      for (final String day in <String>[ex, end]) {
        at(day);
        expect((await collect()).failed, isFalse);
      }
      at(plan, 8);
      await collect(); // 계획 앞 메우기 — 끝난 세션은 그대로 01-29.
      expect((open(end), trendAt(end)), (true, 1));
      expect(bars().last.tradeDate, end);
      broker.noHistory.clear();
      at(plan);
      expect((await collect()).rescaled, greaterThan(200));
      expect(bars().last.close, bars().last.closeUnadj!.roundToDouble());
      expect(trendAt(end), 1);
    },
  );

  group('ⓐ 눈금 검사 = 추세를 읽는 종목만', () {
    test('추세 종목 = 월말 계획기가 월 종가를 읽는 종목과 같다', () {
      expect(kKrTrendSymbols, <String>{_ndx, _gold});
      expect(kKrTrendSymbols, <String>{
        for (final (String s, _) in p0sMonthEndConfig().bAssets) s,
      });
    });

    for (final double ratio in <double>[0.5, 0.2, 5]) {
      test('끊긴 채 남은 눈금($ratio) — 추세 종목만 멈춘다 · 첫날은 모두 멈춘다', () async {
        for (final String s in p0sKrPlanSymbols()) {
          quotes(symbol: s, ratio: ratio, seen: _never);
          await evenings(<String>[before, exDay], <String>[s]);
          expect(open(exDay, s), isFalse, reason: s);
          await evenings(<String>[monthEnd], <String>[s]);
          expect(open(monthEnd, s), !kKrTrendSymbols.contains(s), reason: s);
        }
      });
    }

    test('원 종가가 없으면 어느 종목이든 멈춘다', () async {
      for (final String s in p0sKrPlanSymbols()) {
        quotes(symbol: s, ratio: 0.5, seen: _never);
        await evenings(<String>[before], <String>[s]);
        broker.hidden.add((s, monthEnd));
        await evenings(<String>[monthEnd], <String>[s]);
        expect(open(monthEnd, s), isFalse, reason: s);
      }
    });
  });

  group('🔴 ⓐ 나뉘었는데 원장 수량이 옛것이면 멈춘다', () {
    // (배율, 정정 뒤 수량) — 옛 수량 = 103주.
    for (final (double ratio, int after) in <(double, int)>[
      (0.5, 206),
      (0.2, 515),
      (5, 20), // 끝수 3주는 돈으로 받는다.
    ]) {
      for (final String seen in <String>[exDay, _never]) {
        test(
          '$ratio · ${seen == _never ? '소급 안 함' : '소급'} — 정정 전에는 닫힘 · 정정하면 열림',
          () async {
            for (final String s in <String>[_bond, _park]) {
              quotes(symbol: s, ratio: ratio, seen: seen);
              final String id = fill('P0S_C', s, 103, day: '2026-02-02');
              await evenings(threeDays, <String>[s]);
              expect(open(monthEnd, s), isFalse, reason: s);
              for (final String day in _sessions(planDay, '2026-08-20')) {
                await evenings(<String>[day], <String>[s]);
                expect(open(day, s), isFalse, reason: '$s $day');
              }
              correct(id, after, when: _kst('2026-08-20', 21));
              expect(open('2026-08-20', s), isTrue, reason: s);
            }
          },
        );
      }
    }

    test('다른 까닭의 정정(수량이 배율만큼 바뀌지 않음)으로는 열리지 않는다', () async {
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      final String id = fill('P0S_C', _bond, 100, day: '2026-02-02');
      await evenings(threeDays, <String>[_bond]);
      correct(id, 101, when: _kst(monthEnd, 21));
      expect(open(monthEnd, _bond), isFalse);
    });

    test('나뉘기 전에 한 정정은 쳐 주지 않는다', () async {
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      final String id = fill('P0S_C', _bond, 50, day: '2026-02-02');
      correct(id, 100, when: _kst('2026-02-03', 9));
      await evenings(threeDays, <String>[_bond]);
      expect(open(monthEnd, _bond), isFalse);
    });

    test('나뉘기 전 체결을 나뉜 뒤에 늦게 적은 것은 정정이 아니다', () async {
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      fill('P0S_C', _bond, 10, day: '2026-02-02');
      fill('P0S_C', _bond, 10, day: before, written: _kst(exDay, 9));
      await evenings(threeDays, <String>[_bond]);
      expect(open(monthEnd, _bond), isFalse);
    });

    test('한 전략만 정정했으면 아직 닫힘(파킹은 B · C 가 함께 든다)', () async {
      quotes(symbol: _park, ratio: 0.5, seen: _never);
      final String b = fill('P0S_B', _park, 10, day: '2026-02-02');
      final String c = fill('P0S_C', _park, 30, day: '2026-02-02');
      await evenings(threeDays, <String>[_park]);
      correct(b, 20, when: _kst(monthEnd, 21));
      expect(open(monthEnd, _park), isFalse);
      correct(c, 60, when: _kst(monthEnd, 21));
      expect(open(monthEnd, _park), isTrue);
    });

    test('나뉜 뒤에 처음 샀거나 그 앞에 다 팔았으면 막지 않는다', () async {
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      fill('P0S_C', _bond, 40, day: '2026-02-02');
      fill('P0S_C', _bond, 40, day: '2026-03-02', side: 'SELL');
      await evenings(threeDays, <String>[_bond]);
      fill('P0S_C', _bond, 7, day: monthEnd);
      expect(open(monthEnd, _bond), isTrue);
    });

    test('🔴 나뉜 뒤의 체결을 고친 것은 매매다 — 수량을 맞춘 것으로도, 되돌린 것으로도 세지 않는다', () async {
      // 맞춘 뒤 10주를 샀다가 무효로 했다 = 원장 20주가 맞다 → 열린 채다.
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      final String id = fill('P0S_C', _bond, 10, day: '2026-02-02');
      await evenings(threeDays, <String>[_bond]);
      correct(id, 20, when: _kst(monthEnd, 21));
      expect(open(monthEnd, _bond), isTrue);
      final String ghost = fill('P0S_C', _bond, 10, day: monthEnd);
      expect(open(monthEnd, _bond), isTrue);
      voidFill(ghost, when: _kst(monthEnd, 22));
      expect(held().single.quantity, 20);
      expect(open(monthEnd, _bond), isTrue);
      // 맞추지 않고 5주를 팔았다가 무효로 했다 = 원장 10주는 아직 옛 수량이다 → 닫힌 채다.
      quotes(symbol: _park, ratio: 0.5, seen: _never);
      fill('P0S_C', _park, 10, day: '2026-02-02');
      await evenings(threeDays, <String>[_park]);
      final String sold = fill('P0S_C', _park, 5, day: monthEnd, side: 'SELL');
      expect(open(monthEnd, _park), isFalse);
      voidFill(sold, when: _kst(monthEnd, 22));
      expect(open(monthEnd, _park), isFalse);
    });

    test('🔴 어느 체결로 맞췄든 다음 날부터의 마지막 대사가 맞으면 풀린다(막힌 채 남지 않는다)', () async {
      quotes(symbol: _park, ratio: 0.5, seen: _never);
      final String b = fill('P0S_B', _park, 10, day: '2026-02-02');
      fill('P0S_C', _park, 10, day: '2026-02-02');
      await evenings(threeDays, <String>[_park]);
      // 합은 40주로 맞다 — 한 전략의 체결 하나로 다 맞췄다.
      correct(b, 30, when: _kst(monthEnd, 21));
      expect(open(monthEnd, _park), isFalse);
      recon(planDay, ReconAction.unavailable); // 못 견준 판은 모른다.
      expect(open(monthEnd, _park), isFalse);
      recon(planDay, ReconAction.matched, hour: 8);
      expect(open(monthEnd, _park), isTrue);
      recon('2026-08-04', ReconAction.unavailable);
      expect(open(monthEnd, _park), isTrue);
    });

    test('🔴 나뉜 날까지의 일치는 쳐 주지 않는다 · 뒤에 어긋났으면 다시 닫힌다', () async {
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      fill('P0S_C', _bond, 100, day: '2026-02-02');
      recon(before, ReconAction.matched);
      recon(exDay, ReconAction.matched); // 증권사 잔고가 아직 나뉘기 전일 수 있다.
      recon(exDay, ReconAction.matched, hour: 23);
      await evenings(threeDays, <String>[_bond]);
      expect(open(monthEnd, _bond), isFalse);
      recon(monthEnd, ReconAction.matched, hour: 0);
      expect(open(monthEnd, _bond), isTrue);
      recon(planDay, ReconAction.blocked);
      expect(open(monthEnd, _bond), isFalse);
      // 폰 시계가 앞서 있던 때의 일치가 그 뒤의 어긋남을 덮지 못한다(적힌 차례로 본다).
      db.execute('DELETE FROM reconciliation_log');
      recon('2026-09-30', ReconAction.matched);
      expect(open(monthEnd, _bond), isTrue);
      recon(planDay, ReconAction.blocked);
      expect(open(monthEnd, _bond), isFalse);
    });

    test('🔴 추세 종목도 같다 — 눈금은 고쳤는데 수량이 옛것이면 닫힘', () async {
      quotes(ratio: 0.5);
      final String id = fill('P0S_B', _ndx, 10, day: '2026-02-02');
      await evenings(threeDays, <String>[_ndx]);
      expect(open(monthEnd), isFalse);
      correct(id, 20, when: _kst(monthEnd, 21));
      expect(open(monthEnd), isTrue);
    });
  });

  test('모의(엔진 안의 가상 증권사)는 수량이 나뉘지 않는다 = 다음 날 아침 대사가 맞으면 풀린다', () async {
    db.close();
    db = openLocalLedger(dir.path, RunMode.simInternal);
    quotes(symbol: _bond, ratio: 0.5);
    fill('P0S_C', _bond, 100, day: '2026-02-02', mode: RunMode.simInternal);
    await evenings(<String>[before, exDay], <String>[_bond]);
    expect(open(exDay, _bond), isFalse);
    recon(monthEnd, ReconAction.matched);
    await evenings(<String>[monthEnd], <String>[_bond]);
    expect(open(monthEnd, _bond), isTrue);
  });

  test('ⓑ 눈금을 모르는 행은 추세를 읽는 곳(미리보기)에 내주지 않는다 — 원 종가는 남아 있다', () async {
    quotes(ratio: 0.997, seen: monthEnd);
    await evenings(<String>[before, exDay], <String>[_ndx]);
    broker.noHistory.add(_ndx);
    await evenings(<String>[monthEnd], <String>[_ndx]);
    expect(open(monthEnd), isFalse);
    expect(bars().last.tradeDate, exDay);
    expect(lastRaw(), (monthEnd, broker.raw[_ndx]![monthEnd]));
    broker.noHistory.clear();
    await evenings(<String>[planDay], <String>[_ndx]);
    expect(bars().last.tradeDate, planDay);
  });

  group('🔴 ⓑ 보유 화면의 추세(H6-1)도 눈금을 모르는 행을 읽지 않는다 — 미결 632', () {
    int? shown() => SqliteHoldingsOverviewSource(
      db,
      clock: clock,
      kr: _kr,
      runMode: RunMode.live,
      accountLabels: const <String, String>{},
      hasBody: (String _) => false,
    ).facts().bTranches[_ndx];

    for (final (String name, double ratio, double step, String day, int want)
        in <(String, double, double, String, int)>[
          ('1:2 분할 · 오르던 종목', 0.5, 20, exDay, 3),
          ('2:1 병합 · 내리던 종목', 2, -20, exDay, 0),
          ('1:2 분할 · 달의 첫 거래일', 0.5, 20, planDay, 3),
        ]) {
      test('$name = 나뉘기 전 추세 그대로($want칸) → 이력을 받아도 그대로', () async {
        final String last = _kr.nthSessionBefore(TradeDate(day), 1).yyyyMmDd;
        quotes(ratio: ratio, day: day, step: step);
        await evenings(<String>[last], <String>[_ndx]);
        expect(shown(), want);

        // 마지막 저장일이 응답에 없어 배율을 견줄 수 없고, 이력도 못 받았다.
        broker.hidden.add((_ndx, last));
        at(day);
        expect((await collect()).failed, isTrue);
        expect(lastRaw(), (day, broker.raw[_ndx]![day]));
        expect(shown(), want);
        expect(shown(), (trendAt(day) * 3).round(), reason: '미리보기와 같은 값');

        broker.hidden.clear();
        at(day, 21);
        expect((await collect()).rescaled, greaterThan(200));
        expect((store().lastScaledKrDate(_ndx), shown()), (day, want));
      });
    }
  });

  test('그냥 실패한 기록은 행의 눈금과 상관없다 — 같은 시각에 다시 받아 써도 믿는 행이다', () async {
    quotes();
    await evenings(<String>[before], <String>[_ndx]);
    at(exDay);
    broker.calls.clear();
    broker.dieAt[_ndx] = 2; // 원 종가 요청에서 죽는다 = 쓴 행 0.
    expect((await collect()).failed, isTrue);
    expect(open(exDay), isFalse);
    broker.dieAt.clear();
    expect((await collect()).failed, isFalse);
    expect((open(exDay), store().lastScaledKrDate(_ndx)), (true, exDay));
  });

  test('겹친 날을 잇는 배율 — 하나로 이어질 때만 · 1 로도 되면 1 · 못 견주면 없음', () {
    expect(scaleRatioOf(const <(double, double)>[]), isNull);
    expect(scaleRatioOf(<(double, double)>[(100, 1)]), isNull);
    expect(scaleRatioOf(<(double, double)>[(10000, 10000), (10010, 10011)]), 1);
    expect(
      scaleRatioOf(<(double, double)>[(100000, 20000), (100105, 20021)]),
      closeTo(5, 5e-4),
    );
    // 앞 날만 새 배율(늦은 소급) = 하나가 아니다.
    expect(
      scaleRatioOf(<(double, double)>[(10000, 9970), (9970, 9970)]),
      isNull,
    );
  });

  group('ⓐ 하루 판정(daily_data)의 알림 = 계획을 멈추는 까닭만', () {
    setUp(() {
      broker.raw[MarketSymbols.kosdaq] = <String, double>{
        for (final String d in days) d: 900,
      };
      store().insertBars(
        'KR',
        MarketSymbols.kosdaq,
        const <PriceBar>[
          PriceBar(
            tradeDate: '2026-07-28',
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
    });

    Future<List<String>> said(String day) async {
      at(day);
      final DailyDataReport r = await DailyDataJob(
        db,
        collector: collector(),
        kr: _kr,
        clock: clock,
        krSymbols: p0sKrPlanSymbols(),
      ).run(TradeDate(day));
      expect(r.alerts.isEmpty, r.verdict.proceed && r.failedKeys.isEmpty);
      return <String>[for (final DataIssue i in r.verdict.issues) '$i'];
    }

    test('안 가진 채권이 나뉨 = 첫날 하루만 말한다(400일 내내 울리지 않는다)', () async {
      quotes(symbol: _bond, ratio: 0.5, seen: _never);
      expect(await said(before), isEmpty);
      expect(await said(exDay), <String>['$_bond $exDay PRICE_JUMP']);
      expect(await said(monthEnd), isEmpty);
    });

    test('가진 채권이 나뉨 = 수량을 정정할 때까지 말한다', () async {
      quotes(symbol: _bond, ratio: 0.5);
      final String id = fill('P0S_C', _bond, 100, day: '2026-02-02');
      expect(await said(before), isEmpty);
      for (final String day in <String>[exDay, monthEnd, planDay]) {
        expect(await said(day), <String>['$_bond $exDay PRICE_JUMP']);
      }
      correct(id, 200, when: _kst(planDay, 21));
      expect(await said('2026-08-04'), isEmpty);
    });
  });

  group('월말 계획 전체 길(진짜 메우기 부품)', () {
    late Directory template;
    setUpAll(() async {
      template = Directory.systemTemp.createTempSync('aaq_guard_tpl_');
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

    void fresh() {
      db.close();
      for (final FileSystemEntity f in template.listSync()) {
        if (f is File) {
          f.copySync('${dir.path}/${f.uri.pathSegments.last}');
        }
      }
      db = openLocalLedger(dir.path, RunMode.live);
    }

    setUp(fresh);

    Future<MonthlyRebalanceReport> plan() {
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
        holdings: () async => held(),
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
      ).run(const TradeDate(monthEnd));
    }

    /// 분배락 전날 · 당일 · 월말 저녁까지 받고 다음 달 첫 세션 아침(08:00)에 선다.
    Future<void> month() async {
      await evenings(threeDays, p0sKrPlanSymbols());
      at(planDay, 8);
    }

    List<Object?> targets() {
      final Map<String, Object?> o = jsonDecode(
        db.select('SELECT outputs FROM plan_snapshot').single['outputs']
            as String,
      ) as Map<String, Object?>;
      return o['targets']! as List<Object?>;
    }

    test('ⓑ 분배락 날 · 월말 · 계획 아침 내리 이력을 못 받아도 실패가 없던 계획과 같다', () async {
      quotes(ratio: 0.997);
      await month();
      expect((await plan()).created, isTrue);
      final List<Object?> want = targets();
      expect(want, isNotEmpty);

      fresh();
      await evenings(<String>[before], p0sKrPlanSymbols());
      broker.noHistory.add(_ndx);
      await evenings(<String>[exDay, monthEnd], p0sKrPlanSymbols());
      at(planDay, 8);
      expect((await plan()).created, isTrue);
      expect(targets(), want);
    });

    for (final String s in <String>[_bond, _park]) {
      for (final double ratio in <double>[0.5, 0.2, 5]) {
        test('ⓐ 안 가진 $s 의 눈금이 끊긴 채($ratio)여도 계획이 선다', () async {
          quotes(symbol: s, ratio: ratio, seen: _never);
          await month();
          final MonthlyRebalanceReport r = await plan();
          expect(r.created, isTrue);
          expect(r.targets, isNotEmpty);
        });
      }

      for (final String seen in <String>[exDay, _never]) {
        test('🔴 ⓐ 가진 $s 가 1:2 로 나뉨(${seen == _never ? '소급 안 함' : '소급'}) — '
            '옛 수량이면 계획 0 → 정정하면 안 나뉜 것과 같은 계획', () async {
          final int qty = s == _bond ? 300 : 30;
          quotes();
          fill('P0S_C', s, qty, day: '2026-02-02');
          await month();
          await plan();
          final List<Object?> want = targets();

          fresh();
          quotes(symbol: s, ratio: 0.5, seen: seen);
          final String id = fill('P0S_C', s, qty, day: '2026-02-02');
          await month();
          await expectLater(plan(), throwsA(isA<MonthEndDataGapError>()));
          expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
          correct(id, qty * 2, when: _kst(planDay, 8));
          expect((await plan()).created, isTrue);
          expect(targets(), want);
        });
      }
    }

    // 🆕 R472(미결 640 ⓒ — 아니다): 눈금이 어긋난 채권 · 파킹도 계획에 들지만, 금액은 모두 실제 종가로 센다.
    for (final (String s, int qty) in <(String, int)>[
      (_bond, 300),
      (_park, 30),
    ]) {
      test(
        '미결 640 ⓒ — $s 의 수정 종가가 실제 종가의 두 배로 남아 있어도 저녁 평가와 계획은 실제 종가 × 수량이다(손셈)',
        () async {
          final double last = days.indexOf(monthEnd).toDouble();
          // 손셈: 1:2 로 나뉜 뒤의 실제 종가 × 두 배가 된 수량 + 금 40주 + 현금 1천만.
          final double raw = (starts[s]! + 20 * last) / 2;
          final double gold = starts[_gold]! + 20 * last;
          final double c = raw * qty * 2 + gold * 40;
          const double cash = 10000000;

          quotes(symbol: s, ratio: 0.5);
          final String id = fill('P0S_C', s, qty, day: '2026-02-02');
          fill('P0S_C', _gold, 40, day: '2026-02-02');
          await evenings(<String>[before], p0sKrPlanSymbols());
          broker.noHistory.add(s); // 이력을 다시 못 받는다 = 새 날도 옛 눈금(실제의 두 배)으로 적힌다.
          await evenings(<String>[exDay, monthEnd], p0sKrPlanSymbols());
          correct(id, qty * 2, when: _kst(monthEnd, 21));
          final PriceBar b = bars(s).last;
          expect((b.tradeDate, b.closeUnadj), (monthEnd, raw));
          expect(b.close, closeTo(raw * 2, 2), reason: '두 값이 정말로 다르다');

          final EquitySnapshotReport e = await EquitySnapshotJob(
            db,
            cash: <String, AccountBroker>{
              'main': FakeOrderBroker(cashKrw: Decimal.parse('10000000')),
            },
            accountByStrategy: const <String, String>{'P0S_C': 'main'},
            mode: RunMode.live,
            holdings: () async => held(),
            clock: clock,
          ).run(const TradeDate(monthEnd));
          expect((e.row.positionsValue, e.row.cashKrw), (c, cash));

          at(planDay, 8);
          expect((await plan()).created, isTrue);
          final Map<String, Object?> after =
              (jsonDecode(
                    db
                            .select('SELECT outputs FROM plan_snapshot')
                            .single['outputs']
                        as String,
                  ) as Map<String, Object?>)['after']!
                  as Map<String, Object?>;
          expect(after['total_equity'], '${(c + cash).toInt()}');
          expect(after['c_gold'], '${(gold * 40).toInt()}');
          // 첫 달 = B 7%(42% ÷ 6) · C = 남은 93% · C 로 다시 센 파킹을 뺀 것의 65% 가 채권 목표 · 가진 채권만큼 덜 산다.
          final double own = raw * qty * 2;
          final double bond = s == _bond
              ? (c + cash) * 0.93 * 0.65 - own
              : ((c + cash) * 0.93 - own) * 0.65;
          final Map<String, Object?> buy = targets()
              .cast<Map<String, Object?>>()
              .singleWhere((Map<String, Object?> t) => t['symbol'] == _bond);
          expect(buy['side'], 'BUY');
          expect(
            double.parse(
              (buy['sizing']! as Map<String, Object?>)['krw']! as String,
            ),
            closeTo(bond, 1),
          );
        },
      );
    }

    test('ⓐ 추세 종목의 눈금이 끊긴 채면 계획 0 그대로', () async {
      for (final String s in <String>[_ndx, _gold]) {
        fresh();
        quotes(symbol: s, ratio: 0.5, seen: _never);
        await month();
        await expectLater(plan(), throwsA(isA<MonthEndDataGapError>()));
        expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
      }
    });
  });
}
