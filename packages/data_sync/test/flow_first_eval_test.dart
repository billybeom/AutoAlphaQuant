// 돈이 들어온(나간) 날 · 앱에 적은 날 · 평가한 날이 서로 다를 때(설계 01 §8 미결 234 · 519 ⓐ · 13 §8 R414) — 실물 원장 재현.
//
// 🔴 시장은 움직이지 않는다(값이 바뀌는 것은 넣고 뺀 돈뿐) → 맞는 답은 언제나 «손익 0»이다: 아침마다 하루 손실 한도(SAF-403)가 보는
//    손익률 0 · 성과 지수 1 그대로 · 계층 B 안 걸림. 하나라도 0 이 아니면 입출금 날짜가 그 돈을 처음 담은 평가와 어긋난 것이다.
// 🔵 잡는 것: ① 평가가 이미 담은 돈을 뒤에 등록해도(이튿날 · 주말) 그 평가 날로 적힌다 ② 아직 안 담은 돈은 다음 평가 날
//    ③ 평가가 빠진 날의 입출금도 한도가 뺀다 ④ L-4 출금도 같다 ⑤ 모르면 다음 평가 날(한도가 엄해지는 쪽) ⑥ 모의 · 그날 등록은 그대로.
// 🔴 남는 것(미결 541): 돈이 보이기 전에 등록하면 쓰는 순간에는 알 수 없다 — 그 시험은 «지금 이렇다»를 적은 것이다.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.t);
  DateTime t;
  @override
  DateTime nowUtc() => t;
}

class _Source implements WhatIfStateSource {
  _Source(this.s);
  final WhatIfState s;
  @override
  Future<WhatIfState> load() async => s;
}

const int _man = 10000;
const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: 'ISA',
  P0sStrategyIds.pot: '일반',
};

/// 2027년 KST 시각.
DateTime _k(int m, int d, int h, [int min = 0]) =>
    DateTime.utc(2027, m, d, h - 9, min);

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

/// 원장 하나 · 계좌 셋의 증권사 현금 · 시계 하나.
class _World {
  _World(this.dir, {this.mode = RunMode.live})
    : db = openLocalLedger(dir.path, mode, clock: () => _k(1, 25, 10));

  final Directory dir;
  final RunMode mode;
  final Database db;
  final _Clock clock = _Clock(_k(1, 25, 10));
  int _seq = 0;

  /// 증권사(또는 가상) 계좌 현금(원).
  final Map<String, int> cash = <String, int>{
    '일반': 760 * _man,
    'ISA': 400 * _man,
    '연금저축': 840 * _man,
  };

  /// 아침마다 본 손익률(날 → 값).
  final Map<String, double> mornings = <String, double>{};

  void open() {
    for (final MapEntry<String, int> e in cash.entries) {
      db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
        "VALUES (?, '2027-01-25', ?, 'KRW', 'DEPOSIT', ?, '2027-01-25T01:00:00.000Z', ?)",
        <Object?>[
          'open-${e.key}',
          e.value,
          mode == RunMode.live
              ? DecisionReasonCodes.openingBalance
              : DecisionReasonCodes.simOpeningBalance,
          e.key,
        ],
      );
    }
  }

  Map<String, OrderBroker> _brokers() => <String, OrderBroker>{
    for (final MapEntry<String, int> e in cash.entries)
      e.key: FakeOrderBroker(cashKrw: Decimal.fromInt(e.value)),
  };

  /// 앱 안 모의 — 가상 현금 = 원장 합(적는 순간 바뀐다).
  void syncSim() {
    for (final String a in cash.keys.toList()) {
      cash[a] = double.parse(
        SqliteSimLedgerView(
          db,
          account: a,
          strategies: const <String>{},
          clock: clock,
        ).orderableCashTextNow(),
      ).round();
    }
  }

  /// KR 브로커 체결 한 건(매수 · 비용 [fee]) — 증권사 현금도 함께 준다.
  void buy(String day, String alias, int qty, int price, int fee) {
    final int n = ++_seq;
    db.execute(
      'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
      'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
      "updated_at, mode) VALUES ('i$n', 'k$n', '2027-01-01T00:00:00Z', ?, 'KR', ?, 'P0S_C', 'd$n@$day', "
      "'411060', 'BUY', 'LIMIT', ?, ?, 'FILLED', 'cfg', '2027-01-01T00:00:00Z', ?)",
      <Object?>[day, alias, qty, price, mode.wire],
    );
    db.execute(
      'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status) '
      "VALUES ('b$n', 'i$n', '2027-01-01T00:00:00Z', 'FILLED')",
    );
    db.execute(
      'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, commission) '
      "VALUES ('b$n#x', 'b$n', '2027-01-01T01:00:00Z', ?, ?, ?)",
      <Object?>[qty, price, fee],
    );
    cash[alias] = cash[alias]! - qty * price - fee;
  }

  /// 그날 20:30 마감 평가.
  Future<void> close(int m, int d) async {
    clock.t = _k(m, d, 20, 30);
    await EquitySnapshotJob(
      db,
      cash: _brokers().cast<String, AccountBroker>(),
      accountByStrategy: _accounts,
      mode: mode,
      holdings: () async => const <LedgerHolding>[],
      clock: clock,
    ).run(_day(m, d));
  }

  /// 그날 09:10 주문 직전 — 하루 손실 한도가 보는 손익률.
  Future<double> morning(int m, int d) async {
    clock.t = _k(m, d, 9, 10);
    final TradeDate day = _day(m, d);
    final double v = (await LimitInputsCollector(
      holdings: () async => const <LedgerHolding>[],
      cash: _brokers(),
      price: (String _) async => null,
      riskSymbols: const <String>{},
      ledger: SqliteLimitLedgerFacts(db),
    ).stateFor(draftOf(executionDate: day))).dailyPnlPct!;
    return mornings[day.yyyyMmDd] = v;
  }

  WhatIfState _state() => WhatIfState(
    asOfTradeDate: const TradeDate('2027-01-25'),
    configHash: 'cfg_test',
    activeFlags: const <BlockFlag>[],
    recovery: false,
    accounts: const WhatIfAccounts(pensionAlias: '연금저축', generalAlias: '일반'),
    pensionUsedThisYear: Decimal.zero,
    observedAt: clock.t,
    source: AsOfSource.localSqlite,
    sleeveValues: <SleeveId, Decimal>{
      SleeveId.a: Decimal.fromInt(400 * _man),
      SleeveId.b: Decimal.fromInt(840 * _man),
      SleeveId.c: Decimal.fromInt(760 * _man),
    },
    prices: <String, Decimal>{'214980': Decimal.fromInt(104235)},
    krCalendar: _kr,
  );

  /// 입금 계획 하나(지금 시각 · 24시간 유효).
  Future<String> _plan(int man) async => (await EngineWhatIfApi(
    source: _Source(_state()),
    store: SqlitePlanSnapshotStore(db),
    clock: clock,
  ).simulateDeposit(amountInput: '${man * _man}')).plan!.planId;

  /// [man]만 원 입금의 계좌별 몫(원).
  Future<Map<String, int>> split([int man = 500]) async => <String, int>{
    for (final DepositAccountAmount a in depositAccountSplit(
      SqlitePlanSnapshotStore(db).readSnapshot(await _plan(man))!,
    ))
      a.accountAlias!: a.amount.toBigInt().toInt(),
  };

  /// 돈이 계좌에 들어온다.
  void arrive(Map<String, int> split) {
    for (final MapEntry<String, int> e in split.entries) {
      cash[e.key] = cash[e.key]! + e.value;
    }
  }

  /// [at] 에 앱에서 계획을 세워 실입금 등록 — 적힌 현금 날짜들.
  Future<Set<String>> register(DateTime at, {int man = 500}) async {
    clock.t = at;
    final String planId = await _plan(man);
    final CommandReceipt r =
        await SqliteDepositRegistrar(
          db,
          mode: mode,
          state: _Source(_state()),
          clock: clock,
        ).register(
          DepositRegisterCommand(
            commandId: 'cmd-${++_seq}',
            planId: planId,
            requestedAt: at,
            expiresAt: at.add(const Duration(minutes: 30)),
            nonce: 'n',
            issuedByDeviceId: 'dev-1',
          ),
        );
    expect(r.state, CommandState.executed);
    return flowDates("note = '$planId'");
  }

  /// [at] 에 `L-4` 로 출금을 적는다([on] = 사람이 고른 날) — 적힌 현금 날짜.
  String withdraw(TradeDate on, int man, DateTime at, {String alias = '일반'}) {
    clock.t = at;
    final CommandReceipt r =
        SqliteLedgerEventStore(db, mode: mode, clock: clock, kr: _kr).submit(
          LedgerEventCommand(
            commandId: 'cmd-${++_seq}',
            nonce: 'n',
            issuedByDeviceId: 'dev-1',
            requestedAt: at,
            record: LedgerEventRecord(
              kind: LedgerEventKind.withdrawal,
              effectiveDate: on,
              accountAlias: alias,
              amountKrw: Decimal.fromInt(man * _man),
              duplicateAck: false,
              context: CommandContext(
                runMode: mode,
                operatingMode: OperatingMode.autoTrade,
                leaseEpoch: 7,
                deviceId: 'dev-1',
              ),
            ),
          ),
          configHash: 'cfg_test',
          accountByStrategy: _accounts,
        );
    expect(r.state, CommandState.executed);
    return db
            .select(
              "SELECT trade_date FROM cash_flow WHERE kind = 'WITHDRAWAL' ORDER BY rowid DESC LIMIT 1",
            )
            .single['trade_date']
        as String;
  }

  /// 마지막 `L-4` 사건을 무효로 한다.
  void voidLast(DateTime at) {
    clock.t = at;
    final Row e = db
        .select(
          'SELECT event_id, effective_date, account_alias FROM ledger_event ORDER BY rowid DESC LIMIT 1',
        )
        .single;
    final CommandReceipt r =
        SqliteLedgerEventStore(db, mode: mode, clock: clock, kr: _kr).submit(
          LedgerEventCommand(
            commandId: 'cmd-${++_seq}',
            nonce: 'n',
            issuedByDeviceId: 'dev-1',
            requestedAt: at,
            record: LedgerEventRecord(
              kind: LedgerEventKind.withdrawal,
              effectiveDate: TradeDate(e['effective_date'] as String),
              accountAlias: e['account_alias'] as String,
              voidsEventId: e['event_id'] as String,
              duplicateAck: false,
              context: CommandContext(
                runMode: mode,
                operatingMode: OperatingMode.autoTrade,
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

  Set<String> flowDates(String where) => <String>{
    for (final Row r in db.select(
      'SELECT trade_date FROM cash_flow WHERE $where',
    ))
      r['trade_date'] as String,
  };

  /// 성과 지수(첫날 1) — `S7` · 월간 리포트 · 계층 B 와 같은 점.
  List<double> index() => twrIndex(tierBSeries(db, '2027-12-31'));

  /// 계층 B 판정 — 등록된 실제 카드.
  (double, TierBVerdict) tierB() {
    final List<EquityPoint> s = tierBSeries(db, '2027-12-31');
    final TierBMetrics m = tierBMetrics(s, s.last.date);
    return (m.dd, judgeTierB(m, p0sTierBCard()!));
  }

  /// 한 줄 요약(재현 표).
  String line(String name, Object? on) {
    String pct(double v) => '${(v * 100).toStringAsFixed(1)}%';
    final (double dd, TierBVerdict v) = tierB();
    final List<double> x = index();
    return '| $name | $on | '
        '${mornings.entries.where((MapEntry<String, double> e) => e.value.abs() > 1e-9).map((MapEntry<String, double> e) => '${e.key.substring(5)} ${pct(e.value)}${e.value <= -0.03 ? ' 매수 거부' : ''}').join(' · ')} | '
        '${pct(x.last / x.first - 1)} | ${pct(dd)} ${v.any ? v.firstCode : '-'} |';
  }
}

TradeDate _day(int m, int d) => TradeDate(
  '2027-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
);

void main() {
  late Directory dir;
  final Set<String> dirs = <String>{};
  final List<_World> worlds = <_World>[];
  final List<String> table = <String>[];

  setUp(() => dir = Directory.systemTemp.createTempSync('aaq_flow_'));
  tearDown(() {
    for (final _World w in worlds) {
      w.db.close();
    }
    for (final _World w in worlds) {
      dirs.add(w.dir.path);
    }
    worlds.clear();
    for (final String d in dirs..add(dir.path)) {
      final Directory x = Directory(d);
      if (x.existsSync()) x.deleteSync(recursive: true);
    }
    dirs.clear();
  });
  tearDownAll(() {
    if (Platform.environment['AAQ_FLOW_TABLE'] == '1') {
      // 재현 표(설계 13 §8 R414) — 켜서 볼 때만 찍는다.
      // ignore: avoid_print
      print(table.join('\n'));
    }
  });

  _World world(RunMode mode) {
    final _World w = _World(dir, mode: mode)..open();
    worlds.add(w);
    return w;
  }

  /// 01-25(월) 개시 → 01-26(화) 까지 평가한 원장.
  Future<_World> opened({RunMode mode = RunMode.live}) async {
    final _World w = world(mode);
    await w.close(1, 25);
    await w.morning(1, 26);
    await w.close(1, 26);
    return w;
  }

  void flat(_World w, String name, Object? on) {
    table.add(w.line(name, on));
    expect(w.mornings.values, everyElement(closeTo(0, 1e-9)), reason: name);
    expect(w.index(), everyElement(closeTo(1, 1e-9)), reason: name);
    expect(w.tierB().$2.any, isFalse, reason: name);
  }

  /// 남은 날 — [from] 아침부터 02-02(화) 아침까지.
  Future<void> rest(_World w, List<(int, int)> days) async {
    for (final (int m, int d) in days) {
      await w.morning(m, d);
      await w.close(m, d);
    }
  }

  const List<(int, int)> week = <(int, int)>[
    (1, 27),
    (1, 28),
    (1, 29),
    (2, 1),
    (2, 2),
  ];

  group('입금(실전)', () {
    test('같은 날 — 수 아침에 들어와 그날 등록', () async {
      final _World w = await opened();
      final Map<String, int> split = await w.split();
      w.arrive(split);
      final Set<String> on = await w.register(_k(1, 27, 8, 30));
      expect(on, <String>{'2027-01-27'});
      await rest(w, week);
      flat(w, '수 08:30 들어옴 · 수 08:30 등록', on);
    });

    test('같은 날 — 주문 뒤에 들어와 그날 평가 전에 등록', () async {
      final _World w = await opened();
      await w.morning(1, 27);
      final Map<String, int> split = await w.split();
      w.arrive(split);
      final Set<String> on = await w.register(_k(1, 27, 15));
      expect(on, <String>{'2027-01-27'});
      await w.close(1, 27);
      await rest(w, week.sublist(1));
      flat(w, '수 15시 들어옴 · 수 15시 등록', on);
    });

    test('🔴 먼저 들어옴 — 수 평가가 담은 돈을 목 아침에 등록', () async {
      final _World w = await opened();
      await w.morning(1, 27);
      final Map<String, int> split = await w.split();
      w.arrive(split);
      await w.close(1, 27);
      final Set<String> on = await w.register(_k(1, 28, 8, 30));
      await rest(w, week.sublist(1));
      flat(w, '수 15시 들어옴 · 목 08:30 등록', on);
      expect(on, <String>{'2027-01-27'});
    });

    test('🔴 주말 등록 — 금(01-29) 평가가 담은 돈을 토요일에 등록 → 02-01 첫 실주문날', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 2));
      await w.morning(1, 29);
      final Map<String, int> split = await w.split();
      w.arrive(split);
      await w.close(1, 29);
      final Set<String> on = await w.register(_k(1, 30, 11));
      await rest(w, week.sublist(3));
      flat(w, '금 15시 들어옴 · 토 11시 등록', on);
      expect(on, <String>{'2027-01-29'});
    });

    test('주말에 들어와 주말에 등록 — 다음 거래일', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 3));
      final Map<String, int> split = await w.split();
      w.arrive(split);
      final Set<String> on = await w.register(_k(1, 30, 11));
      expect(on, <String>{'2027-02-01'});
      await rest(w, week.sublist(3));
      flat(w, '토 11시 들어옴 · 토 11시 등록', on);
    });

    test('금 평가가 담은 돈을 그날 밤에 등록', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 2));
      await w.morning(1, 29);
      final Map<String, int> split = await w.split();
      w.arrive(split);
      await w.close(1, 29);
      final Set<String> on = await w.register(_k(1, 29, 21, 30));
      expect(on, <String>{'2027-01-29'});
      await rest(w, week.sublist(3));
      flat(w, '금 15시 들어옴 · 금 21:30 등록', on);
    });

    test('🔴 평가 뒤(밤)에 들어와 그 밤에 등록 — 다음 평가 날', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 3));
      final Map<String, int> split = await w.split();
      w.arrive(split);
      final Set<String> on = await w.register(_k(1, 29, 21, 30));
      await rest(w, week.sublist(3));
      flat(w, '금 21시 들어옴 · 금 21:30 등록', on);
      expect(on, <String>{'2027-02-01'});
    });

    test('🔴 평가가 빠진 날에 들어와 그날 등록 — 다음 아침 한도가 뺀다(519 ⓐ)', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 1));
      await w.morning(1, 28);
      final Map<String, int> split = await w.split();
      w.arrive(split);
      final Set<String> on = await w.register(_k(1, 28, 15));
      expect(on, <String>{'2027-01-28'});
      // 01-28 저녁 평가가 서지 않았다.
      await rest(w, week.sublist(2));
      flat(w, '목 15시 들어옴 · 목 등록 · 목 평가 빠짐', on);
    });

    test('🔴 계좌마다 들어온 날이 다르면 계좌마다 그 평가 날', () async {
      final _World w = await opened();
      await w.morning(1, 27);
      final Map<String, int> split = await w.split();
      w.arrive(<String, int>{'연금저축': split['연금저축']!});
      await w.close(1, 27);
      await w.morning(1, 28);
      w.arrive(<String, int>{'일반': split['일반']!});
      await w.close(1, 28);
      w.mornings.clear(); // 등록 전 아침(목)은 아직 앱이 모르는 돈이다(미결 542).
      final Set<String> on = await w.register(_k(1, 28, 21, 30));
      await rest(w, week.sublist(2));
      flat(w, '연금 수 · 일반 목에 들어옴 · 목 21:30 등록', on);
      expect(on, <String>{'2027-01-27', '2027-01-28'});
    });

    test('🔴(미결 541 · 지금 이렇다) 먼저 등록함 — 돈이 보이기 전에는 알 수 없다', () async {
      final _World w = await opened();
      final Map<String, int> split = await w.split();
      final Set<String> on = await w.register(_k(1, 27, 8, 30));
      await w.morning(1, 27);
      await w.close(1, 27);
      w.arrive(split);
      await rest(w, week.sublist(1));
      table.add(w.line('목 08:30 들어옴 · 수 08:30 등록', on));
      expect(on, <String>{'2027-01-27'});
      expect(w.mornings['2027-01-27'], closeTo(-0.20, 1e-9));
      expect(w.mornings['2027-01-28'], closeTo(0.25, 1e-9));
    });
  });

  group('출금(L-4 · 실전)', () {
    test('같은 날 — 수에 나가 그날 적음', () async {
      final _World w = await opened();
      await w.morning(1, 27);
      w.arrive(<String, int>{'일반': -500 * _man});
      final String on = w.withdraw(_day(1, 27), 500, _k(1, 27, 15));
      expect(on, '2027-01-27');
      await w.close(1, 27);
      await rest(w, week.sublist(1));
      flat(w, '출금: 수 15시 나감 · 수 15시 적음', on);
    });

    test('금에 나가 토요일에 금 날짜로 적음', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 2));
      await w.morning(1, 29);
      w.arrive(<String, int>{'일반': -500 * _man});
      await w.close(1, 29);
      final String on = w.withdraw(_day(1, 29), 500, _k(1, 30, 11));
      expect(on, '2027-01-29');
      await rest(w, week.sublist(3));
      flat(w, '출금: 금 15시 나감 · 토에 금 날짜로 적음', on);
    });

    test('🔴 평가 뒤(밤)에 나가 그날 날짜로 적음', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 3));
      w.arrive(<String, int>{'일반': -500 * _man});
      final String on = w.withdraw(_day(1, 29), 500, _k(1, 29, 21, 30));
      await rest(w, week.sublist(3));
      flat(w, '출금: 금 21시 나감 · 금 날짜로 적음', on);
      expect(on, '2027-02-01');
    });

    test('🔴 밤에 나간 돈을 다음 평가가 담은 뒤에 나간 날로 적음', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 1));
      w.arrive(<String, int>{'일반': -500 * _man});
      await w.morning(1, 28);
      w.mornings.clear(); // 적기 전 아침 — 앱이 모르는 출금(막는 쪽).
      await w.close(1, 28);
      final String on = w.withdraw(_day(1, 27), 500, _k(1, 28, 21, 30));
      await rest(w, week.sublist(2));
      flat(w, '출금: 수 21시 나감 · 목 밤에 수 날짜로 적음', on);
      expect(on, '2027-01-28');
    });

    test('🔴 평가가 빠진 날에 나감 — 다음 아침 한도가 뺀다(519 ⓐ)', () async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 1));
      await w.morning(1, 28);
      w.arrive(<String, int>{'일반': -500 * _man});
      final String on = w.withdraw(_day(1, 28), 500, _k(1, 28, 15));
      expect(on, '2027-01-28');
      await rest(w, week.sublist(2));
      flat(w, '출금: 목 15시 나감 · 목 적음 · 목 평가 빠짐', on);
    });
  });

  group('증거가 흐릴 때(실전)', () {
    /// 금 평가까지 마친 원장 — [during] = 금 낮에 일어난 일.
    Future<_World> friday(void Function(_World w) during) async {
      final _World w = await opened();
      await rest(w, week.sublist(0, 2));
      during(w);
      await w.close(1, 29);
      return w;
    }

    test('그날 산 것이 있어도 — 체결 대금 · 비용은 설명된 현금이다', () async {
      final Map<String, int> split = await (await opened()).split();
      dir = Directory.systemTemp.createTempSync('aaq_flow_');
      final _World w = await friday((_World w) {
        w.arrive(split);
        w.buy('2027-01-29', '일반', 600, 10700, 963);
        w.buy('2027-01-29', '연금저축', 300, 10700, 481);
      });
      expect(await w.register(_k(1, 30, 11)), <String>{'2027-01-29'});
    });

    test('산 돈을 들어온 돈으로 잘못 보지 않는다 · 안 적은 분배금도', () async {
      final _World w = await friday((_World w) {
        w.buy('2027-01-29', '일반', 400, 10700, 642);
        w.cash['연금저축'] = w.cash['연금저축']! + 30000;
      });
      expect(await w.register(_k(1, 30, 11)), <String>{'2027-02-01'});
    });

    test('🔴 다음 달 같은 금액 — 이미 등록한 돈을 다시 잡지 않는다(제때 등록 · 먼저 등록)', () async {
      for (final bool early in <bool>[false, true]) {
        dir = Directory.systemTemp.createTempSync('aaq_flow_');
        final _World w = await opened();
        final Map<String, int> split = await w.split();
        if (early) {
          expect(await w.register(_k(1, 27, 8, 30)), <String>{'2027-01-27'});
          await w.close(1, 27);
          w.arrive(split);
          await w.close(1, 28);
        } else {
          w.arrive(split);
          await w.close(1, 27);
          await w.close(1, 28);
          expect(await w.register(_k(1, 28, 21)), <String>{'2027-01-27'});
        }
        await w.close(1, 29);
        w.mornings.clear();
        // 두 번째 500만 원은 토요일에 왔다.
        w.arrive(split);
        expect(await w.register(_k(1, 30, 11)), <String>{
          '2027-02-01',
        }, reason: '먼저 등록 = $early');
        expect(await w.morning(2, 1), closeTo(0, 1e-9));
      }
    });

    test('🔴 모르면 다음 평가 날 · 출금은 적은 날 — 살아 있는 수기 체결 · 원화 아닌 줄 · 개시 없음', () async {
      void manual(_World w, {bool voided = false}) {
        String row(String id, String kind, String? of) =>
            'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, fill_origin, '
            'fill_kind, reverses_fill_id, trade_date, advice_id, symbol, side, account_alias, strategy_id, market, decision_id) VALUES '
            "('$id', NULL, '2027-01-29T01:00:00Z', 1, 100, 'MANUAL', '$kind', ${of == null ? 'NULL' : "'$of'"}, "
            "'2027-01-29', NULL, '411060', 'BUY', '일반', 'P0S_C', 'KR', 'dm')";
        w.db.execute(row('m1', 'ORIGINAL', null));
        if (voided) w.db.execute(row('m2', 'REVERSAL', 'm1'));
      }

      final Map<String, int> split = await (await opened()).split();
      Future<void> check(
        void Function(_World w) blur,
        String deposit,
        String withdrawal,
      ) async {
        for (final bool out in <bool>[false, true]) {
          dir = Directory.systemTemp.createTempSync('aaq_flow_');
          final _World w = await friday((_World w) {
            if (!out) w.arrive(split);
            blur(w);
          });
          if (out) {
            expect(w.withdraw(_day(1, 29), 500, _k(1, 30, 11)), withdrawal);
          } else {
            expect(await w.register(_k(1, 30, 11)), <String>{deposit});
          }
        }
      }

      await check((_World w) {}, '2027-01-29', '2027-02-01');
      await check(manual, '2027-02-01', '2027-01-29');
      await check(
        (_World w) => manual(w, voided: true),
        '2027-01-29',
        '2027-02-01',
      );
      await check(
        (_World w) => w.db.execute(
          'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, recorded_at) '
          "VALUES ('usd', '2027-01-29', 1, 'USD', 'DISTRIBUTION', '2027-01-29T01:00:00.000Z')",
        ),
        '2027-02-01',
        '2027-01-29',
      );
    });

    test('개시 행이 없는 원장의 첫 평가는 모름 — 그 앞 현금을 입금으로 보지 않는다', () async {
      final _World w = _World(dir);
      worlds.add(w);
      await w.close(1, 28);
      expect(await w.register(_k(1, 28, 21)), <String>{'2027-01-29'});
      // 둘째 평가부터는 안다.
      dir = Directory.systemTemp.createTempSync('aaq_flow_');
      final _World v = _World(dir);
      worlds.add(v);
      await v.close(1, 28);
      v.arrive(await v.split());
      await v.close(1, 29);
      expect(await v.register(_k(1, 30, 11)), <String>{'2027-01-29'});
    });

    test('결정의 기준일은 등록한 날 그대로 · 무효의 상쇄 줄은 원 줄과 같은 날', () async {
      final Map<String, int> split = await (await opened()).split();
      dir = Directory.systemTemp.createTempSync('aaq_flow_');
      final _World w = await friday((_World w) => w.arrive(split));
      await w.register(_k(1, 30, 11));
      expect(
        w.db
            .select(
              "SELECT trade_date FROM decision_log WHERE kind = 'DEPOSIT'",
            )
            .single['trade_date'],
        '2027-02-01',
      );
      expect(w.withdraw(_day(1, 29), 300, _k(1, 30, 12)), '2027-02-01');
      w.voidLast(_k(1, 30, 13));
      expect(w.flowDates("kind = 'WITHDRAWAL'"), <String>{'2027-02-01'});
      await rest(w, week.sublist(3));
      w.mornings.removeWhere(
        (String d, double _) => d.compareTo('2027-02') < 0,
      );
      expect(w.mornings.values, everyElement(closeTo(0, 1e-9)));
      expect(w.index(), everyElement(closeTo(1, 1e-9)));
    });

    test('브로커 모의도 실전과 같은 규칙', () async {
      final _World w = await opened(mode: RunMode.simBroker);
      await rest(w, week.sublist(0, 2));
      await w.morning(1, 29);
      w.arrive(await w.split());
      await w.close(1, 29);
      expect(await w.register(_k(1, 30, 11)), <String>{'2027-01-29'});
    });
  });

  group('앱 안 모의 — R260 그대로', () {
    Future<_World> sim() async {
      final _World w = await opened(mode: RunMode.simInternal);
      await rest(w, week.sublist(0, 2));
      await w.morning(1, 29);
      return w;
    }

    test('평가 전 = 그날 · 평가 뒤 = 다음 거래일 · 주말 = 다음 거래일 — 손익 0', () async {
      for (final (bool closed, DateTime at, String on)
          in <(bool, DateTime, String)>[
            (false, _k(1, 29, 15), '2027-01-29'),
            (true, _k(1, 29, 21), '2027-02-01'),
            (true, _k(1, 30, 11), '2027-02-01'),
          ]) {
        dir = Directory.systemTemp.createTempSync('aaq_flow_');
        final _World w = await sim();
        if (closed) await w.close(1, 29);
        expect(await w.register(at), <String>{on});
        expect(
          w.db
              .select(
                "SELECT trade_date FROM decision_log WHERE kind = 'DEPOSIT'",
              )
              .single['trade_date'],
          on,
        );
        w.syncSim();
        if (!closed) await w.close(1, 29);
        await rest(w, week.sublist(3));
        flat(w, '모의: $at 등록', on);
      }
    });

    test('가상 출금 — 이미 쓴 평가 뒤 = 다음 거래일(며칠 전 날짜로 적어도) · 손익 0', () async {
      for (final int on in <int>[29, 27]) {
        dir = Directory.systemTemp.createTempSync('aaq_flow_');
        final _World w = await sim();
        await w.close(1, 29);
        expect(w.withdraw(_day(1, on), 500, _k(1, 30, 11)), '2027-02-01');
        w.syncSim();
        await rest(w, week.sublist(3));
        flat(w, '모의: 출금 토 11시($on일 날짜)', '2027-02-01');
      }
    });

    test('🔴 설명 안 되는 현금이 있어도 모의는 증거를 쓰지 않는다', () async {
      final _World w = await sim();
      w.arrive(<String, int>{'일반': 500 * _man});
      await w.close(1, 29);
      expect(await w.register(_k(1, 30, 11)), <String>{'2027-02-01'});
    });
  });
}
