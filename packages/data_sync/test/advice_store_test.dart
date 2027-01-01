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

  test('🔴 새 안내가 같은 자리의 열린 안내를 대신한다 · 앞 것에는 못 적고, 어제 산 것은 새 안내에 적는다', () async {
    final String old = await issue();
    clock.at = _kst(1, 5, 9, 11);
    final String next = await issue(day: '2027-01-05', quantity: 8);
    expect((status(old), status(next)), ('SUPERSEDED', 'OPEN'));
    expect(record(old).rejectReasonCode, AdviceRejectCodes.adviceNotOpen);
    expect(store.byId(next)!.recordableFrom, const TradeDate('2027-01-04'));
    expect(record(next, quantity: '8').state, CommandState.executed);
    expect(held(), 8);
    // 다른 전략 · 다른 종목은 서로 대신하지 않는다.
    clock.at = _kst(1, 6, 9, 11);
    final String other = await issue(
      day: '2027-01-06',
      logical: 'B-SMA-2026-12-30',
      strategy: P0sStrategyIds.sleeveB,
      account: 'pension',
    );
    expect((status(next), status(other)), ('FILLED', 'OPEN'));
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
