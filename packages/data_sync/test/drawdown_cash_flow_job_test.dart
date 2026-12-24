// 낙폭과 입출금 — 실제 평가 잡 · 원장으로 이은 재현(설계 01 §8 미결 499 · 13 §8 R401). 순수 셈의 경우 넷은 core 쪽 `drawdown_cash_flow_test.dart`.
//
// 🔴 고친 것이 아니라 지금 동작이다 — 앱이 셈을 바꾸면 «마감 평가» 쪽 기대값이 «성과» 쪽 값으로 바뀌어야 한다.
// 🔵 잡는 것: ① 출금을 `L-4` 로 적어도 마감 평가의 낙폭은 그대로 내려간다 — 같은 원장에서 성과 시리즈 · 하루 손실 한도는 이미 뺀다(낙폭이 두 벌)
//    ② 35% 출금 = STOPPED · SEV1 1건 · P0 알림(시장 손실 0) ③ 내린 날 넣은 돈 = 낙폭 0 · 실제로는 35% 를 넘는 하락인데 사건 0
//    ④ 계좌 사이 이동이 마감을 걸치면 그 몫만큼 낙폭 ⑤ 입출금을 뺀 셈의 약점 — 적은 날짜가 돈이 움직인 날과 다르면 그쪽도 거짓 낙폭을 낸다
//    (날짜를 바로 적으면 사라진다) ⑥ 앱 안 모의도 같다 — 가상 출금을 `L-4` 로 적으면 모의가 정지하고, 무효로 돈을 되돌려도 안 풀린다.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2027, 2, 5, 13); // 2027-02-05(금) 22:00 KST
}

const int _man = 10000;
const String _d1 = '2027-02-01';
const String _d2 = '2027-02-02';
const String _d3 = '2027-02-03';
const String _d4 = '2027-02-04';
const String _etf = '133690';

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: 'ISA',
  P0sStrategyIds.pot: '일반',
};

void main() {
  late Directory dir;
  late Database db;
  int seq = 0;

  setUp(() {
    seq = 0;
    dir = Directory.systemTemp.createTempSync('aaq_ddflow_');
    db = openLocalLedger(dir.path, RunMode.live, clock: _Clock().nowUtc);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  void cash(String day, int man, String alias, {bool opening = false}) =>
      db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
        "VALUES (?, ?, ?, 'KRW', 'DEPOSIT', ?, '2027-02-01T01:00:00.000Z', ?)",
        <Object?>[
          'f${++seq}',
          day,
          man * _man,
          opening ? DecisionReasonCodes.openingBalance : null,
          alias,
        ],
      );

  /// 개시 — 일반 760만 · ISA 400만 · 연금저축 840만 = 2,000만.
  void open() {
    cash(_d1, 760, '일반', opening: true);
    cash(_d1, 400, 'ISA', opening: true);
    cash(_d1, 840, '연금저축', opening: true);
  }

  /// 출금을 `L-4` 로 적는다(실제 저장소) — [voids] = 무효로 되돌릴 사건 id.
  void withdraw(
    String day,
    int man,
    String alias, {
    RunMode mode = RunMode.live,
    String? voids,
  }) {
    final CommandReceipt r =
        SqliteLedgerEventStore(
          db,
          mode: mode,
          clock: _Clock(),
          kr: frozenExchangeCalendar(Market.kr),
        ).submit(
          LedgerEventCommand(
            commandId: 'cmd-${++seq}',
            nonce: 'n',
            issuedByDeviceId: 'dev-1',
            requestedAt: _Clock().nowUtc(),
            record: LedgerEventRecord(
              kind: LedgerEventKind.withdrawal,
              effectiveDate: TradeDate(day),
              accountAlias: alias,
              amountKrw: voids == null ? Decimal.fromInt(man * _man) : null,
              voidsEventId: voids,
              duplicateAck: false,
              context: CommandContext(
                runMode: mode,
                operatingMode: mode == RunMode.live
                    ? OperatingMode.advisory
                    : OperatingMode.autoTrade,
                leaseEpoch: 7,
                deviceId: 'dev-1',
              ),
            ),
          ),
          configHash: 'cfg_test',
          accountByStrategy: _accounts,
        );
    expect(r.state, CommandState.executed);
  }

  /// 그날 마감 평가 — 계좌 현금(만 원) + ETF [units] 좌(종가 [price] 원).
  Future<EquitySnapshotReport> close(
    String day, {
    int general = 760,
    int isa = 400,
    int pension = 840,
    int units = 0,
    int price = 0,
  }) {
    if (units > 0) {
      db.execute(
        'INSERT OR REPLACE INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES (?, 'KR', ?, ?, ?, ?, ?, ?, 1)",
        <Object?>[day, _etf, price, price, price, price, price],
      );
    }
    return EquitySnapshotJob(
      db,
      cash: <String, AccountBroker>{
        for (final (String a, int m) in <(String, int)>[
          ('일반', general),
          ('ISA', isa),
          ('연금저축', pension),
        ])
          a: FakeOrderBroker(cashKrw: Decimal.fromInt(m * _man)),
      },
      accountByStrategy: _accounts,
      mode: RunMode.live,
      holdings: () async => <LedgerHolding>[
        if (units > 0) LedgerHolding(P0sStrategyIds.sleeveB, _etf, units),
      ],
      clock: _Clock(),
    ).run(TradeDate(day));
  }

  /// 같은 원장의 성과 시리즈(S7-3 · 월간 리포트 · 계층 B 가 읽는 점)로 본 [day] 의 낙폭.
  double perfDd(String day) {
    double peak = 0, dd = 0;
    for (final double x in twrIndex(tierBSeries(db, day))) {
      if (x > peak) peak = x;
      dd = x / peak - 1;
    }
    return dd;
  }

  /// 하루 손실 한도(SAF-403)가 보는 그날 손익률 — 실제 원장 사실 + 실제 셈([limitStateOf]) · 계좌 현금 [cashMan]만 원.
  double? dayPnl(String day, int cashMan) {
    final LimitLedgerFacts f = SqliteLimitLedgerFacts(db)
        .factsFor(TradeDate(day));
    return limitStateOf(
      LimitInputs(
        holdings: const <LedgerHolding>[],
        prices: const <String, Decimal>{},
        cashKrw: Decimal.fromInt(cashMan * _man),
        previousEquity: Decimal.fromInt(f.previousSnapshotEquity!.round()),
        flowsToday: Decimal.fromInt(f.flowsToday.round()),
        riskSymbols: const <String>{},
      ),
      draftOf(executionDate: TradeDate(day)),
    ).dailyPnlPct;
  }

  int sev1() =>
      db
              .select(
                "SELECT COUNT(*) AS n FROM incidents WHERE severity = 'SEV1'",
              )
              .first['n']
          as int;

  test('① 🔴 출금을 앱에 적어도 마감 평가는 빼지 않는다 — 같은 원장의 성과 · 하루 손실 한도는 0', () async {
    open();
    await close(_d1);
    expect(dayPnl(_d2, 1500), closeTo(-0.25, 1e-12), reason: '적기 전 = 거짓 손실');
    withdraw(_d2, 500, '일반');
    expect(dayPnl(_d2, 1500), 0, reason: '적은 뒤');
    final EquitySnapshotReport r = await close(_d2, general: 260);
    expect(r.row.totalEquity, 1500.0 * _man);
    expect((r.row.highWaterMark, r.row.drawdown), (2000.0 * _man, -0.25));
    expect(r.row.breakerLevel, BreakerLevel.halted);
    expect(perfDd(_d2), closeTo(0, 1e-12));
    // HALTED 진입은 알림이 없다 — 화면을 열어야 안다.
    expect(r.alerts, isEmpty);
    // 하루 손실 한도는 이튿날 줄어든 평가에서 다시 센다(하루짜리) · 낙폭은 그대로 남는다(시장 · 돈 변화 0).
    expect(dayPnl(_d3, 1500), 0);
    final EquitySnapshotReport next = await close(_d3, general: 260);
    expect(
      (next.row.drawdown, next.row.breakerLevel),
      (-0.25, BreakerLevel.halted),
    );
  });

  test('② 🔴 35% 출금 = STOPPED · SEV1 1건 · 알림 — 시장 손실은 0', () async {
    open();
    await close(_d1);
    withdraw(_d2, 700, '일반');
    final EquitySnapshotReport r = await close(_d2, general: 60);
    expect(r.row.breakerLevel, BreakerLevel.stopped);
    expect((r.stoppedEnteredToday, sev1()), (true, 1));
    expect(r.alerts, contains(AlertCodes.breakerStopped));
    expect(perfDd(_d2), closeTo(0, 1e-12));
  });

  test('③ 🔴 내린 날 500만 원을 넣으면 낙폭 0 — 실제로 39.6% 내려도 사건 0(35% 선)', () async {
    // 전액 ETF(2,000좌 × 1만 원) — 24% 내린 뒤 500만 원 입금 → 다음 날 다시 하락.
    cash(_d1, 2000, '일반', opening: true);
    Future<EquitySnapshotReport> day(String d, int price, {int put = 0}) =>
        close(d, general: 0, isa: 0, pension: put, units: 2000, price: price);
    await day(_d1, 10000);
    expect((await day(_d2, 7600)).row.breakerLevel, BreakerLevel.reduced);
    cash(_d3, 500, '연금저축');
    expect((await day(_d3, 7600, put: 500)).row.drawdown, 0);
    expect(perfDd(_d3), closeTo(-0.24, 1e-12));
    final EquitySnapshotReport r = await day(_d4, 5525, put: 500);
    expect(r.row.drawdown, closeTo(1605 / 2020 - 1, 1e-12));
    expect(r.row.breakerLevel, BreakerLevel.reduced);
    expect(perfDd(_d4), closeTo(0.76 * 1605 / 2020 - 1, 1e-12));
    expect(perfDd(_d4), lessThan(-0.35));
    expect((r.stoppedEnteredToday, sev1()), (false, 0));
  });

  test('④ 🔴 ISA 400만 원이 마감을 걸쳐 연금저축으로 가면 하루 −20% · 도착해도 경보는 남는다 — 성과는 둘 다 적혀 있으면 0', () async {
    open();
    await close(_d1);
    withdraw(_d2, 400, 'ISA');
    final EquitySnapshotReport out = await close(_d2, isa: 0);
    expect(out.row.drawdown, closeTo(-0.20, 1e-12));
    expect(out.row.breakerLevel, BreakerLevel.alert);
    expect(perfDd(_d2), closeTo(0, 1e-12));
    cash(_d3, 400, '연금저축');
    final EquitySnapshotReport back = await close(_d3, isa: 0, pension: 1240);
    expect(
      (back.row.drawdown, back.row.breakerLevel),
      (0.0, BreakerLevel.alert),
    );
    expect(perfDd(_d3), closeTo(0, 1e-12));
  });

  group('⑤ 입출금을 뺀 셈의 약점 — 적은 날과 돈이 움직인 날이 다르면', () {
    /// 500만 원이 3일에 들어왔다.
    Future<void> money() async {
      open();
      await close(_d1);
      await close(_d2);
      await close(_d3, pension: 1340);
      await close(_d4, pension: 1340);
    }

    test('🔴 입금을 하루 이르게 적으면 그날 −25% · 하루 늦게 적으면 −20% 가 남는다', () async {
      cash(_d2, 500, '연금저축');
      await money();
      expect(perfDd(_d2), closeTo(-0.25, 1e-12));
      expect(perfDd(_d4), closeTo(0.75 * 1.25 - 1, 1e-12));
      db.execute(
        "UPDATE cash_flow SET trade_date = ? WHERE note IS NULL AND kind = 'DEPOSIT'",
        <Object?>[_d4],
      );
      expect(perfDd(_d3), closeTo(0, 1e-12));
      expect(perfDd(_d4), closeTo(-0.20, 1e-12));
    });

    test('🔴 실전 입금의 날짜 = 앱에서 등록한 날 — 3일에 들어온 돈을 4일에 등록하면 4일로 적힌다(계층 B 도 같은 거짓 하락을 본다)', () async {
      final TradeDate on = depositTradeDate(
        DateTime.utc(2027, 2, 4, 1), // 2027-02-04(목) 10:00 KST
        frozenExchangeCalendar(Market.kr),
      );
      expect(on.yyyyMmDd, _d4);
      await money();
      cash(on.yyyyMmDd, 500, '연금저축');
      expect(tierBMetrics(tierBSeries(db, _d4), _d4).dd, closeTo(-0.20, 1e-12));
    });

    test('🔵 날짜를 바로 적으면 지난 날까지 되돌아 맞는다(시리즈를 날마다 처음부터 센다)', () async {
      await money();
      expect(perfDd(_d4), closeTo(0, 1e-12), reason: '안 적은 입금 = 수익으로 보인다');
      cash(_d3, 500, '연금저축'); // 4일이 지난 뒤에 3일 날짜로.
      final List<double> x = twrIndex(tierBSeries(db, _d4));
      expect(x, everyElement(closeTo(x.first, 1e-9)));
    });
  });

  test('⑥ 🔴 앱 안 모의 — 가상 출금 700만 원을 적으면 모의도 STOPPED · 무효로 되돌려 낙폭이 0 이 돼도 풀리지 않는다', () async {
    db.close();
    db = openLocalLedger(dir.path, RunMode.simInternal, clock: _Clock().nowUtc);
    for (final (String a, int m) in const <(String, int)>[
      ('일반', 760),
      ('ISA', 400),
      ('연금저축', 840),
    ]) {
      db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
        "VALUES (?, ?, ?, 'KRW', 'DEPOSIT', ?, '2027-02-01T01:00:00.000Z', ?)",
        <Object?>[
          'open-$a',
          _d1,
          m * _man,
          DecisionReasonCodes.simOpeningBalance,
          a,
        ],
      );
    }

    /// 모의 마감 평가 — 현금 = 실제 가상 현금 창구(원장에서 읽는다).
    Future<EquitySnapshotReport> simClose(String day) => EquitySnapshotJob(
      db,
      cash: <String, AccountBroker>{
        for (final String a in const <String>['일반', 'ISA', '연금저축'])
          a: FakeOrderBroker(
            cashKrw: Decimal.parse(
              SqliteSimLedgerView(
                db,
                account: a,
                strategies: const <String>{},
                clock: _Clock(),
              ).orderableCashTextNow(),
            ),
          ),
      },
      accountByStrategy: _accounts,
      mode: RunMode.simInternal,
      holdings: () async => const <LedgerHolding>[],
      clock: _Clock(),
    ).run(TradeDate(day));

    expect((await simClose(_d1)).row.totalEquity, 2000.0 * _man);
    withdraw(_d2, 700, '일반', mode: RunMode.simInternal);
    final EquitySnapshotReport r = await simClose(_d2);
    expect(r.row.drawdown, closeTo(-0.35, 1e-12));
    expect(
      (r.row.breakerLevel, r.stoppedEnteredToday, sev1()),
      (BreakerLevel.stopped, true, 1),
    );
    withdraw(
      _d2,
      700,
      '일반',
      mode: RunMode.simInternal,
      voids:
          db.select('SELECT event_id FROM ledger_event').single['event_id']
              as String,
    );
    final EquitySnapshotReport back = await simClose(_d3);
    expect(
      (back.row.drawdown, back.row.breakerLevel),
      (0.0, BreakerLevel.stopped),
    );
  });
}
