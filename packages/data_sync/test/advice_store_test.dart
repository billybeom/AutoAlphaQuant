// 🆕 R493 — 투자 안내 원장(실 SQLite · 모의 파일): 내기 · 갈음 · 만료 · 기록 · 건너뜀 · 미룸 · 접수함 · 보유 · 가상 현금.

import 'dart:io';
import 'dart:math' show Random;

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final _Clock clock;
  @override
  DateTime? trustedNowUtc() => clock.at;
}

/// 한국 시각.
DateTime _kst(int month, int day, int h, [int m = 0]) =>
    DateTime.utc(2027, month, day, h, m).subtract(const Duration(hours: 9));

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
};

const CommandContext _ctx = CommandContext(
  runMode: RunMode.simInternal,
  operatingMode: OperatingMode.advisory,
  leaseEpoch: 0,
  deviceId: 'dev-1',
);

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late SqliteAdviceStore store;
  final Random random = Random(3);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_advice_');
    clock = _Clock(_kst(1, 4, 9, 11));
    db = openLocalLedger(dir.path, RunMode.simInternal, clock: () => clock.at);
    store = SqliteAdviceStore(
      db,
      mode: RunMode.simInternal,
      clock: clock,
      kr: frozenExchangeCalendar(Market.kr),
    );
    for (final String a in <String>['general', 'pension']) {
      db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
        "VALUES (?, '2026-12-29', 1000000, 'KRW', 'DEPOSIT', ?, '2026-12-29T00:00:00Z', ?)",
        <Object?>['OPEN-$a', DecisionReasonCodes.simOpeningBalance, a],
      );
    }
    db.execute(
      'INSERT INTO daily_prices (trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
      "VALUES ('2026-12-30', 'KR', '0085P0', 10000, 10100, 9900, 10000, 10000, 1)",
    );
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  int count(String from) =>
      db.select('SELECT COUNT(*) AS n FROM $from').single['n'] as int;

  /// 순서기가 하는 일(의도 커밋) + 안내 내기 → 안내 id.
  Future<String> issue({
    String logical = 'C-REBAL-2026-12-30',
    String day = '2027-01-04',
    OrderSide side = OrderSide.buy,
    int quantity = 10,
    String symbol = '0085P0',
    String strategy = P0sStrategyIds.sleeveC,
    String account = 'general',
    OperatingMode mode = OperatingMode.advisory,
  }) async {
    final TradeDate exec = TradeDate(day);
    final IntentRow row = IntentRow.fromDraft(
      OrderIntentDraft(
        executionDate: exec,
        account: account,
        strategyId: strategy,
        symbol: symbol,
        side: side,
        quantity: quantity,
        orderType: OrderTypes.limit,
        limitPrice: Decimal.parse(side == OrderSide.buy ? '10050' : '9950'),
        sizingPrice: Decimal.parse('10000'),
        logicalDecisionId: logical,
        decisionId: DecisionIds.forExecution(logical, exec),
        instrument: InstrumentKind.etf,
      ),
      status: IntentStatus.reserved,
      configHash: 'cfg',
      execPolicy: ExecPolicy.execute,
      operatingMode: mode,
    );
    db.execute(
      'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
      'decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, updated_at, mode) '
      "VALUES (?, ?, ?, ?, 'KR', ?, ?, ?, ?, ?, 'LIMIT', ?, ?, 'RESERVED', 'cfg', ?, 'SIM_INTERNAL')",
      <Object?>[
        row.intentId,
        row.idempotencyKey,
        clock.at.toIso8601String(),
        day,
        account,
        strategy,
        row.decisionId,
        symbol,
        side.wire,
        quantity,
        row.limitPrice!.toDouble(),
        clock.at.toIso8601String(),
      ],
    );
    await store.publish(row);
    await store.publish(row); // 같은 의도를 두 번 받아도 한 건.
    return adviceIdOf(row.intentId);
  }

  AdviceCommand command(CommandKind kind, String id) => AdviceCommand.issue(
    kind: kind,
    payload: <String, Object?>{'advice_id': id},
    deviceId: 'dev-1',
    nowUtc: clock.at,
    random: random,
  );

  CommandReceipt record(
    String id, {
    String quantity = '10',
    String price = '10000',
    String day = '2027-01-04',
    List<String> retry = const <String>[],
    CommandContext context = _ctx,
    bool sealed = false,
    AdviceCommand? as,
  }) => store.record(
    as ?? command(CommandKind.manualFillRecord, id),
    ManualFillSubmission(
      adviceId: id,
      retryCodes: retry,
      input: ManualFillInput(
        tradeDate: TradeDate(day),
        quantityText: quantity,
        priceText: price,
      ),
    ),
    context: context,
    rates: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
    accountByStrategy: _accounts,
    leaseSealed: sealed,
  );

  String status(String id) =>
      db.select('SELECT status FROM advice WHERE advice_id = ?', <Object?>[
            id,
          ]).single['status']
          as String;

  List<String> causes(String id) => <String>[
    for (final Row r in db.select(
      'SELECT from_status, to_status, cause_code FROM advice_transition WHERE advice_id = ? ORDER BY transition_id',
      <Object?>[id],
    ))
      r.values.join(' '),
  ];

  int held([String strategy = P0sStrategyIds.sleeveC]) {
    final ResultSet rs = db.select(
      'SELECT quantity FROM positions WHERE strategy_id = ?',
      <Object?>[strategy],
    );
    return rs.isEmpty ? 0 : rs.single['quantity'] as int;
  }

  test('🔴 앱 안 모의가 아니면 열지 않는다 · 안내 모드가 아닌 의도는 받지 않는다', () async {
    for (final RunMode m in <RunMode>[RunMode.live, RunMode.simBroker]) {
      expect(
        () => SqliteAdviceStore(db, mode: m, clock: clock, kr: store.kr),
        throwsArgumentError,
      );
    }
    await expectLater(issue(mode: OperatingMode.autoTrade), throwsStateError);
    expect(count('advice'), 0);
  });

  test('낸다 — 묶음 하루 하나 · 전 거래일 종가가 기준 · 같은 의도 두 번 = 한 건', () async {
    await issue();
    await issue(
      logical: 'B-SMA-2026-12-30',
      symbol: '133690',
      strategy: P0sStrategyIds.sleeveB,
      account: 'pension',
    );
    expect((count('advice'), count('advice_batch')), (2, 1));
    final StoredAdvice a = store.all().first;
    expect((a.priceLow, a.priceHigh, a.priceRef), (10000, 10050, 10000));
    expect(a.validUntil, const TradeDate('2027-01-06'));
    expect(a.sizingLabel, '10주(약 100,000원)');
    // 종가를 모르는 종목 = 지정가가 기준.
    expect(store.all().last.priceRef, 10050);
  });

  test('🔴 기록 = 체결 · 보유 · 가상 현금 · 안내 상태 · 전이 · 접수함이 함께 선다', () async {
    final String id = await issue();
    expect(record(id, quantity: '4').state, CommandState.executed);
    expect((status(id), held()), ('PARTIAL', 4));
    clock.at = _kst(1, 5, 10);
    expect(
      record(id, quantity: '6', price: '10100', day: '2027-01-05').state,
      CommandState.executed,
    );
    expect((status(id), held()), ('FILLED', 10));
    expect(
      db.select('SELECT avg_price FROM positions').single['avg_price'],
      closeTo(10060, 1e-9),
    );
    expect(causes(id), <String>[
      'OPEN PARTIAL RECORD',
      'PARTIAL FILLED RECORD',
    ]);
    expect(count("command_inbox WHERE kind = 'RECORD_MANUAL_FILL'"), 2);
    // 의도는 그대로 둔다 — 진행은 안내가 말한다.
    expect(count("order_intents WHERE status = 'RESERVED'"), 1);
    expect(
      SqliteSimLedgerView(
        db,
        account: 'general',
        strategies: const <String>{P0sStrategyIds.sleeveC},
        clock: clock,
      ).orderableCashTextNow(),
      '${1000000 - 4 * 10000 - 6 * 10100}',
    );
  });

  test(
    '🔴 거부 = 체결 · 보유 0행, 접수함 1행 · 장부 점검 중 = 쓰기 0 · 같은 명령 두 번 = 한 번만',
    () async {
      final String id = await issue();
      final CommandReceipt bad = record(id, quantity: '101');
      expect(bad.rejectReasonCode, AdviceRejectCodes.inputInvalid);
      expect((count('executions'), count('positions')), (0, 0));
      expect(count("command_inbox WHERE state = 'REJECTED'"), 1);
      expect(
        record(id, sealed: true).rejectReasonCode,
        AdviceRejectCodes.leaseExpired,
      );
      expect(
        record(
          id,
          context: const CommandContext(
            runMode: RunMode.simInternal,
            operatingMode: OperatingMode.autoTrade,
            leaseEpoch: 0,
            deviceId: 'dev-1',
          ),
        ).rejectReasonCode,
        AdviceRejectCodes.operatingModeMismatch,
      );

      db.execute(
        "INSERT INTO trading_block (flag_id, set_at, reason) VALUES ('LEDGER_INTEGRITY', '2027-01-04T00:00:00Z', 'x')",
      );
      final int inbox = count('command_inbox');
      expect(record(id).state, CommandState.heldForIntegrity);
      expect((count('executions'), count('command_inbox')), (0, inbox));
      db.execute(
        "UPDATE trading_block SET cleared_at = '2027-01-04T00:01:00Z'",
      );

      final AdviceCommand once = command(CommandKind.manualFillRecord, id);
      expect(record(id, quantity: '4', as: once).state, CommandState.executed);
      expect(record(id, quantity: '4', as: once).state, CommandState.executed);
      expect((count('executions'), held()), (1, 4));
    },
  );

  test(
    '🔴 R501(미결 771) 안내보다 많이 적으면 되묻는다 — 그때까지 체결 · 보유 0행 · «맞다»고 다시 내면 적은 대로 선다',
    () async {
      final String id = await issue();
      final CommandReceipt r = record(id, quantity: '20');
      expect(
        (r.state, r.rejectReasonCode, r.retryCode),
        (
          CommandState.rejected,
          AdviceRejectCodes.inputInvalid,
          AdviceRetryCodes.duplicateAck,
        ),
      );
      expect((count('executions'), count('positions')), (0, 0));
      expect(status(id), 'OPEN');
      expect(
        record(
          id,
          quantity: '20',
          retry: <String>[AdviceRetryCodes.duplicateAck],
        ).state,
        CommandState.executed,
      );
      expect((status(id), held()), ('FILLED', 20));
    },
  );

  test(
    '🔴 새 안내가 같은 자리의 열린 안내를 대신한다 · 🆕 R506 어제 산 것은 어제 안내에 적고, 새 안내는 그만큼 준다',
    () async {
      final String old = await issue();
      clock.at = _kst(1, 5, 9, 11);
      final String next = await issue(day: '2027-01-05', quantity: 12);
      expect((status(old), status(next)), ('SUPERSEDED', 'OPEN'));
      expect(store.byId(next)!.recordableFrom, const TradeDate('2027-01-05'));
      // 새 안내에 어제 날짜로 적으려 하면 어디에 적을지 말한다.
      final CommandReceipt no = record(next);
      expect(
        no.rejectReasonCode,
        AdviceRejectCodes.fillDateOutsideAdviceWindow,
      );
      expect(no.stateLabel, contains('1월 4일(월)에 나온 안내'));
      clock.at = _kst(1, 5, 9, 30);
      expect(record(old).state, CommandState.executed);
      expect((status(old), status(next)), ('SUPERSEDED', 'OPEN'));
      expect(causes(old).last, 'SUPERSEDED SUPERSEDED LATE_FILL');
      final StoredAdvice left = store.byId(next)!;
      expect((left.credited, left.remaining), (10, 2));
      expect(
        record(next, quantity: '2', day: '2027-01-05').state,
        CommandState.executed,
      );
      expect((status(next), held()), ('FILLED', 12));
      // 다른 전략 · 다른 종목은 서로 대신하지 않는다.
      clock.at = _kst(1, 6, 9, 11);
      final String other = await issue(
        day: '2027-01-06',
        logical: 'B-SMA-2026-12-30',
        strategy: P0sStrategyIds.sleeveB,
        account: 'pension',
      );
      expect((status(next), status(other)), ('FILLED', 'OPEN'));
      expect(store.byId(other)!.credited, 0);
    },
  );

  test(
    '🔴 R506 늦게 적은 안내도 홈의 «기록» 수에 들고 «기록하지 않은 안내»에서 빠진다 · 덜 적었으면 그대로 센다',
    () async {
      String home() => SqliteOpsHomeSource(
        db,
        clock: clock,
        trusted: _Trusted(clock),
        kr: store.kr,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.advisory,
      ).today().signalMatchText;
      int lapsed() =>
          SqliteSelfAuditResolveSource(db)
              .lapsedAdvices(TradeDate(kstDateText(clock.at)))
              .length;
      final String id = await issue();
      clock.at = _kst(1, 21, 10);
      expect(store.lapse(), 1);
      expect((home(), lapsed()), ('안내 1건 중 0건 기록', 1));
      expect(record(id, quantity: '4').state, CommandState.executed);
      expect((home(), lapsed()), ('안내 1건 중 0건 기록', 1));
      expect(record(id, quantity: '6').state, CommandState.executed);
      expect(status(id), 'EXPIRED');
      expect((home(), lapsed()), ('안내 1건 중 1건 기록', 0));
    },
  );

  test('🔴 R506 새 안내로 바뀐 안내는 적었을 때만 홈의 수에 든다', () async {
    String home() => SqliteOpsHomeSource(
      db,
      clock: clock,
      trusted: _Trusted(clock),
      kr: store.kr,
      runMode: RunMode.simInternal,
      operatingMode: OperatingMode.advisory,
    ).today().signalMatchText;
    final String old = await issue();
    clock.at = _kst(1, 5, 9, 11);
    await issue(day: '2027-01-05', quantity: 12);
    expect(home(), '안내 1건 중 0건 기록');
    clock.at = _kst(1, 5, 9, 30);
    expect(record(old).state, CommandState.executed);
    expect(home(), '안내 2건 중 1건 기록');
  });

  test('🔴 R506 기한이 지난 안내를 앞 안내의 늦은 기록이 다 채우면 홈은 둘 다 기록한 것으로 센다', () async {
    final String old = await issue();
    clock.at = _kst(1, 5, 9, 11);
    final String last = await issue(day: '2027-01-05');
    clock.at = _kst(1, 21, 10);
    store.lapse();
    expect(record(old).state, CommandState.executed);
    expect((status(last), store.byId(last)!.remaining), ('EXPIRED', 0));
    expect(
      SqliteOpsHomeSource(
        db,
        clock: clock,
        trusted: _Trusted(clock),
        kr: store.kr,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.advisory,
      ).today().signalMatchText,
      '안내 2건 중 2건 기록',
    );
  });

  test('🔴 R506 판 돈으로 산 것을 늦게 적을 때 산 것부터 열면 «파는 안내를 먼저»라고 말한다', () async {
    expect(
      record(await issue(symbol: '411060', quantity: 30), quantity: '30').state,
      CommandState.executed,
    );
    clock.at = _kst(1, 5, 9, 11);
    final String sell = await issue(
      day: '2027-01-05',
      symbol: '411060',
      side: OrderSide.sell,
      quantity: 30,
    );
    final String buy = await issue(day: '2027-01-05', quantity: 90);
    clock.at = _kst(1, 21, 10);
    CommandReceipt bought() =>
        record(buy, quantity: '90', day: '2027-01-05'); // 90만 원 · 가진 돈 70만 원.
    final CommandReceipt r = bought();
    expect(r.state, CommandState.rejected);
    expect(r.stateLabel, contains(AdviceViewTexts.hold));
    expect(
      record(sell, quantity: '30', day: '2027-01-05').state,
      CommandState.executed,
    );
    expect(bought().state, CommandState.executed);
  });

  // 월말 계획 한 벌 — 수량을 정한 때([at]) · 담은 결정 · 살 금액([krw]원).
  void plan(DateTime at, String logical, {int krw = 151000}) => db.execute(
    'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
    "VALUES (?, 'REBALANCE', ?, '2027-01-29', '2027-03-02', '{}', ?, 'cfg')",
    <Object?>[
      'REBAL-$logical',
      at.toIso8601String(),
      '{"targets":[{"logical_decision_id":"$logical","strategy_id":"P0S_C","symbol":"0085P0","side":"BUY",'
          '"sizing":{"kind":"AMOUNT","krw":"$krw"},"instrument":"ETF","market_order":false}]}',
    ],
  );

  const String feb = 'C-REBAL-2027-01-29';

  test(
    '🔴 R506 계획이 수량을 정한 뒤 · 안내가 나기 전에 적은 것도 뺀다 · 수량을 정하기 전에 적은 것은 빼지 않는다',
    () async {
      final String jan = await issue(quantity: 20);
      clock.at = _kst(1, 21, 10);
      // 계획보다 먼저 = 계획이 이미 본 보유다.
      expect(record(jan, quantity: '5').state, CommandState.executed);
      plan(_kst(2, 1, 8), feb);
      clock.at = _kst(2, 1, 8, 30);
      expect(record(jan, quantity: '8').state, CommandState.executed);
      clock.at = _kst(2, 1, 9, 11);
      final String next = await issue(
        day: '2027-02-01',
        logical: feb,
        quantity: 15,
      );
      expect((store.byId(next)!.credited, status(next)), (8, 'OPEN'));
      clock.at = _kst(2, 1, 10);
      expect(record(jan, quantity: '7').state, CommandState.executed);
      // 다 찼다 = 같은 트랜잭션에서 닫는다.
      expect((store.byId(next)!.remaining, status(next)), (0, 'FILLED'));
      expect(causes(next), <String>['OPEN FILLED RECORD']);
      expect(store.openSells(), isEmpty);
      expect(store.dueOn(const TradeDate('2027-02-03')), 0);
    },
  );

  test('🔴 R506 안내가 가진 돈에 맞춰 이미 줄어 나왔으면 두 번 빼지 않는다', () async {
    final String jan = await issue(quantity: 20);
    plan(_kst(2, 1, 8), feb); // 15주를 사려던 계획.
    clock.at = _kst(2, 1, 8, 30);
    expect(record(jan, quantity: '8').state, CommandState.executed);
    clock.at = _kst(2, 1, 9, 11);
    // 8주를 적어 돈이 줄었다 → 4주만 나왔다. 아직 7주가 모자라므로 4주는 그대로 사야 한다.
    final String next = await issue(
      day: '2027-02-01',
      logical: feb,
      quantity: 4,
    );
    expect((store.byId(next)!.remaining, status(next)), (4, 'OPEN'));
    // 안내가 난 뒤에 적은 것은 그만큼 준다.
    clock.at = _kst(2, 1, 10);
    expect(record(jan, quantity: '3').state, CommandState.executed);
    expect((store.byId(next)!.remaining, status(next)), (1, 'OPEN'));
  });

  test('🔴 R506 계획 뒤에 적은 것이 새 안내를 다 채우면 그 안내는 나자마자 닫힌다', () async {
    final String jan = await issue();
    plan(_kst(2, 1, 8), feb, krw: 101000);
    clock.at = _kst(2, 1, 8, 30);
    expect(record(jan).state, CommandState.executed);
    clock.at = _kst(2, 1, 9, 11);
    final String next = await issue(day: '2027-02-01', logical: feb);
    expect((store.byId(next)!.credited, status(next)), (10, 'FILLED'));
    expect(
      store.openCashEffect('general', const <OrderIntentDraft>[], costRate: 0),
      0,
    );
  });

  test('🔴 R506(773 ⓑ) 새 안내가 반대 방향이어도 앞 안내에 적는다 · 새 안내의 수량은 그대로', () async {
    final String buy = await issue();
    clock.at = _kst(1, 5, 9, 11);
    final String sell = await issue(
      day: '2027-01-05',
      logical: 'BAND-2027-01-04',
      side: OrderSide.sell,
      quantity: 6,
    );
    expect(status(buy), 'SUPERSEDED');
    clock.at = _kst(1, 5, 9, 30);
    expect(record(buy).state, CommandState.executed);
    expect((held(), store.byId(sell)!.remaining), (10, 6));
    expect(
      record(sell, quantity: '6', day: '2027-01-05').state,
      CommandState.executed,
    );
    expect(held(), 4);
  });

  test('🔴 R506(772 ⓐ) 사흘에 나눠 사기 — 앞날 것을 늦게 적어도 가운데 날 안내는 그대로', () async {
    const String seas = 'SEAS-A-IN-2026-10-28';
    final String first = await issue(logical: seas);
    clock.at = _kst(1, 5, 9, 11);
    final String second = await issue(day: '2027-01-05', logical: seas);
    clock.at = _kst(1, 5, 9, 30);
    expect(record(first).state, CommandState.executed);
    expect(
      (store.byId(second)!.credited, store.byId(second)!.remaining),
      (0, 10),
    );
    expect(record(second, day: '2027-01-05').state, CommandState.executed);
    expect((status(second), held()), ('FILLED', 20));
  });

  test('🔴 R506 앞 안내의 기한과 새 안내 사이에 낀 날 매매는 새 안내가 받는다(적을 곳이 없어지지 않게)', () async {
    record(await issue());
    clock.at = _kst(1, 5, 9, 11);
    const String out = 'SEAS-A-OUT-2027-01-05';
    final String exit = await issue(
      day: '2027-01-05',
      logical: out,
      side: OrderSide.sell,
    );
    expect(store.byId(exit)!.validUntil, const TradeDate('2027-01-05'));
    clock.at = _kst(1, 7, 9, 11);
    final String late = await issue(
      day: '2027-01-07',
      logical: out,
      side: OrderSide.sell,
    );
    expect(store.byId(late)!.recordableFrom, const TradeDate('2027-01-06'));
    expect(record(late, day: '2027-01-06').state, CommandState.executed);
    expect(held(), 0);
  });

  test('🔴 R506 낀 날을 받는 것은 같은 방향 · 닷새 안 · 끝까지 적지 않은 앞 안내 뒤뿐이다', () async {
    Future<TradeDate> fromOf(String day, {String? symbol}) async {
      final List<String> md = day.split('-');
      clock.at = _kst(int.parse(md[1]), int.parse(md[2]), 9, 11);
      return store
          .byId(await issue(day: day, symbol: symbol ?? '0085P0'))!
          .recordableFrom;
    }

    // 기한 01-06 → 01-08 에 난 안내가 01-07 을 받는다.
    await issue();
    expect(await fromOf('2027-01-08'), const TradeDate('2027-01-07'));
    // 닷새가 넘었다(기한 01-12 → 01-20).
    expect(await fromOf('2027-01-20'), const TradeDate('2027-01-20'));
    // 방향이 다르다.
    clock.at = _kst(1, 4, 9, 11);
    await issue(symbol: '411060', side: OrderSide.sell);
    expect(
      await fromOf('2027-01-08', symbol: '411060'),
      const TradeDate('2027-01-08'),
    );
    // 끝까지 적었다.
    clock.at = _kst(1, 4, 9, 11);
    record(await issue(symbol: '133690'));
    expect(
      await fromOf('2027-01-08', symbol: '133690'),
      const TradeDate('2027-01-08'),
    );
  });

  test('🔴 R506 다른 종목 · 다른 전략의 안내에 적은 같은 줄은 겹침으로 묻지 않는다', () async {
    final String c = await issue();
    final String b = await issue(
      strategy: P0sStrategyIds.sleeveB,
      logical: DecisionIds.sleeveBSma(const TradeDate('2026-12-30')),
      account: 'pension',
    );
    final String other = await issue(symbol: '133690');
    for (final String id in <String>[c, b, other]) {
      expect(record(id, quantity: '5').state, CommandState.executed);
    }
  });

  test('🔴 R506 같은 매매를 두 안내에 적으면 되묻는다 · 뒤 안내에 이미 적었어도 되묻는다', () async {
    final String old = await issue();
    clock.at = _kst(1, 5, 9, 11);
    final String next = await issue(day: '2027-01-05');
    expect(record(next, day: '2027-01-05').state, CommandState.executed);
    clock.at = _kst(1, 7, 10);
    final CommandReceipt r = record(old);
    expect(
      (r.state, r.retryCode),
      (CommandState.rejected, AdviceRetryCodes.duplicateAck),
    );
    expect(r.stateLabel, contains('1월 5일(화)'));
    // 겹치는 창(1월 5일)의 똑같은 줄.
    clock.at = _kst(1, 5, 11);
    expect(
      record(old, day: '2027-01-05').rejectReasonCode,
      AdviceRejectCodes.duplicateSuspected,
    );
    expect(held(), 10);
  });

  test('🔴 R506 지난 날 매매를 적으면 접수증이 지난 평가는 그대로라고 말한다', () async {
    final String id = await issue();
    expect(record(id, quantity: '4').stateLabel, AdviceRecordTexts.recorded);
    clock.at = _kst(1, 7, 10);
    expect(
      record(id, quantity: '6').stateLabel,
      AdviceRecordTexts.recordedLate,
    );
  });

  test('만료 — 정리는 뒤따를 뿐 · 늦은 기록은 받되 상태는 만료 · 건너뜀 · 미룸 한 번', () async {
    final String id = await issue();
    final String b = await issue(
      logical: 'B-SMA-2026-12-30',
      strategy: P0sStrategyIds.sleeveB,
      account: 'pension',
    );
    clock.at = _kst(1, 7, 10);
    expect(status(id), 'OPEN');
    expect(
      store.byId(id)!.effectiveStatus(const TradeDate('2027-01-07')),
      AdviceStatus.expired,
    );
    expect(store.lapse(), 2);
    expect(store.lapse(), 0);
    expect(record(id, quantity: '3').state, CommandState.executed);
    expect((status(id), held()), ('EXPIRED', 3));
    expect(causes(id), <String>[
      'OPEN EXPIRED LAPSE',
      'EXPIRED EXPIRED LATE_FILL',
    ]);

    CommandReceipt defer() => store.defer(
      command(CommandKind.adviceDeferConfirm, b),
      b,
      context: _ctx,
      leaseSealed: false,
    );
    expect(defer().state, CommandState.executed);
    expect(store.byId(b)!.deferredOn, '2027-01-07');
    expect(defer().rejectReasonCode, AdviceRejectCodes.deferAlreadyUsed);
    final CommandReceipt skipped = store.skip(
      command(CommandKind.adviceSkip, b),
      b,
      const AdviceSkipInput(reason: AdviceSkipReason.cashShort),
      context: _ctx,
      leaseSealed: false,
    );
    expect(skipped.state, CommandState.executed);
    final StoredAdvice done = store.byId(b)!;
    expect(
      (done.status, done.closeReasonCode),
      (AdviceStatus.skipped, AdviceSkipReason.cashShort.wire),
    );
  });

  test('🔴 파는 안내가 열려 있으면 사는 안내가 그것을 먼저 하라고 말한다 · 다 적으면 풀린다', () async {
    final String buy0 = await issue();
    record(buy0);
    clock.at = _kst(1, 5, 9, 11);
    final String sell = await issue(
      day: '2027-01-05',
      logical: 'BAND-2027-01-04',
      side: OrderSide.sell,
      quantity: 6,
    );
    final String buy = await issue(
      day: '2027-01-05',
      logical: 'B-SMA-2027-01-04',
      strategy: P0sStrategyIds.sleeveB,
      symbol: '133690',
    );
    expect(store.byId(buy)!.dependsOn, sell);
    expect(store.byId(buy)!.dependencyOpen, isTrue);
    expect(
      record(sell, quantity: '11', day: '2027-01-05').rejectReasonCode,
      AdviceRejectCodes.inputInvalid,
    );
    expect(
      record(sell, quantity: '6', day: '2027-01-05').state,
      CommandState.executed,
    );
    expect(held(), 4);
    expect(store.byId(buy)!.dependencyOpen, isFalse);
  });

  test('아직 안 따른 안내의 돈 = 팔 것 + · 살 것 − · 이번에 다시 낼 자리는 세지 않는다', () async {
    record(await issue());
    clock.at = _kst(1, 5, 9, 11);
    await issue(
      day: '2027-01-05',
      logical: 'BAND-2027-01-04',
      side: OrderSide.sell,
      quantity: 6,
    );
    await issue(
      day: '2027-01-05',
      logical: 'B-SMA-2027-01-04',
      strategy: P0sStrategyIds.sleeveB,
      symbol: '133690',
      quantity: 2,
    );
    double effect(List<OrderIntentDraft> issuing) =>
        store.openCashEffect('general', issuing, costRate: 0);
    expect(effect(const <OrderIntentDraft>[]), 6 * 9950 - 2 * 10050);
    expect(
      store.openCashEffect('pension', const <OrderIntentDraft>[], costRate: 0),
      0,
    );
    final TradeDate day = const TradeDate('2027-01-05');
    expect(
      effect(<OrderIntentDraft>[
        OrderIntentDraft(
          executionDate: day,
          account: 'general',
          strategyId: P0sStrategyIds.sleeveB,
          symbol: '133690',
          side: OrderSide.buy,
          quantity: 2,
          orderType: OrderTypes.limit,
          limitPrice: Decimal.parse('10050'),
          sizingPrice: Decimal.parse('10050'),
          logicalDecisionId: 'B-SMA-2027-01-04',
          decisionId: DecisionIds.forExecution('B-SMA-2027-01-04', day),
          instrument: InstrumentKind.etf,
        ),
      ]),
      6 * 9950,
    );
    expect(store.openSells().values, <int>[6]);
    expect(store.dueOn(const TradeDate('2027-01-07')), 2);
  });
}
