// 🆕 R499(설계 01 §8 미결 732 · 733) — 추가 입금 화면이 말한 계좌별 금액 · 연금 누계 = 실제 등록기가 장부에 적는 것(진짜 원장 · 진짜 등록기).
//
// 🔴 까닭: 발주자는 화면이 말한 대로 계좌마다 송금한다. 화면과 장부가 다르면 다음 날 잔고 대조가 어긋나 주문이 멈춘다.
// 🔵 잡는 것: ① 연금 몫이 한도에 일부만 들어갈 때 못 들어간 돈의 줄이 일반 계좌를 말하고, 장부도 그 계좌로 적는다
//    ② 1월 1일(마지막 마감 = 지난해)에 화면이 새해 한도로 나누고, 등록도 새해 몫으로 받는다.

import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show
        DepositRegisterCommand,
        EngineWhatIfApi,
        Market,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        WhatIfState,
        frozenExchangeCalendar,
        p0sKrPlanSymbols,
        pensionUsedInYear;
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

/// 실린 자산 `p0s_human.json` 과 같은 대응 · 표시 이름.
const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'isa',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'isa',
};
const Map<String, String> _labels = <String, String>{
  'isa': 'ISA',
  'pension': '연금저축',
  'general': '일반 위탁',
};

const CommandContext _ctx = CommandContext(
  runMode: RunMode.simInternal,
  operatingMode: OperatingMode.autoTrade,
  leaseEpoch: 0,
  deviceId: 'dev-1',
);

Decimal _d(String s) => Decimal.parse(s);

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_screen_ledger_');
    clock = _Clock(DateTime.utc(2026, 11, 30, 9)); // 18:00 KST
    db = openLocalLedger(dir.path, RunMode.simInternal, clock: () => clock.at);
    // 1,000만 원(ISA 200 · 연금 420 · 일반 380)으로 모의를 연 장부.
    final P0sOpsConfig cfg = P0sOpsConfig.of(
      P0sHumanInputs(aSymbol: '229200', accountByStrategy: _accounts),
    );
    final String hash = SqliteConfigVersionStore(
      db,
      clock: clock,
    ).register(cfg.content());
    final SqliteOnboardingStore s = SqliteOnboardingStore(db, clock: clock);
    expect(s.selectOperatingMode(OperatingMode.autoTrade).ok, true);
    expect(
      s
          .declareSimOpening(
            SelfReportBalance(
              asOfTradeDate: const TradeDate('2026-11-02'),
              purpose: SelfReportPurpose.simOpening,
              sessionStartedAt: clock.at,
              lines: const <SelfReportLine>[],
              cashKrw: _d('10000000'),
              accountAlias: 'general',
              declaredComplete: true,
              context: _ctx,
            ),
            accountByStrategy: _accounts,
            configHash: hash,
          )
          .ok,
      true,
    );
  });

  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// [day] 마감이 들어왔다(전 종목 1만 원).
  void closeOf(String day) {
    for (final String s in <String>{...p0sKrPlanSymbols(), '229200'}) {
      db.execute(
        'INSERT INTO daily_prices (trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES (?, 'KR', ?, 10000, 10000, 10000, 10000, 10000, 0)",
        <Object?>[day, s],
      );
    }
  }

  SqliteWhatIfStateSource source() => SqliteWhatIfStateSource(
    SqliteRebalanceSource(
      db,
      clock: clock,
      kr: frozenExchangeCalendar(Market.kr),
      us: frozenExchangeCalendar(Market.us),
      holdings: SqliteHoldingsOverviewSource(
        db,
        clock: clock,
        kr: frozenExchangeCalendar(Market.kr),
        runMode: RunMode.simInternal,
        accountLabels: _labels,
        hasBody: (String _) => false,
      ),
      activeFlags: () => const <BlockFlag>[],
      hasBody: (String _) => false,
    ),
  );

  Future<DepositPlan> preview(String amount) async => (await EngineWhatIfApi(
    source: source(),
    store: SqlitePlanSnapshotStore(db),
    clock: clock,
  ).simulateDeposit(amountInput: amount)).plan!;

  Future<void> register(DepositPlan p) async {
    final CommandReceipt r =
        await SqliteDepositRegistrar(
          db,
          mode: RunMode.simInternal,
          state: source(),
          clock: clock,
        ).register(
          DepositRegisterCommand(
            commandId: 'cmd-${p.planId}',
            planId: p.planId,
            requestedAt: clock.at,
            expiresAt: clock.at.add(const Duration(minutes: 30)),
            nonce: 'n-${p.planId}',
            issuedByDeviceId: 'dev-1',
          ),
        );
    expect(r.state, CommandState.executed, reason: r.stateLabel);
  }

  /// 화면이 말하는 «계좌 이름 → 금액» — 슬리브 줄 + 남은 돈의 줄(계좌를 말하지 않으면 '?').
  Map<String, int> screen(DepositPlan p) {
    final Map<String, int> out = <String, int>{};
    void add(String k, Decimal v) =>
        out[k] = (out[k] ?? 0) + v.toBigInt().toInt();
    for (final SleeveAllocation a in p.allocations) {
      add(a.accountLabel!, a.amount);
    }
    final String? line = p.residualKrwCashText;
    if (line != null) {
      add(
        _labels.values.firstWhere(
          (String n) => line.contains('$n 계좌에'),
          orElse: () => '?',
        ),
        p.residualKrwCash,
      );
    }
    return out;
  }

  /// 장부가 적은 «계좌 이름 → 금액»(이 계획의 줄만).
  Map<String, int> booked(DepositPlan p) => <String, int>{
    for (final Row r in db.select(
      'SELECT account_alias, SUM(amount) AS s FROM cash_flow WHERE note = ? GROUP BY account_alias',
      <Object?>[p.planId],
    ))
      _labels[r['account_alias'] as String]!: (r['s'] as num).toInt(),
  };

  Decimal ledgerUsed(int year) => pensionUsedInYear(
    SqliteDepositLedger(db).cashRows('pension'),
    pensionAlias: 'pension',
    year: year,
    declaredOutside: Decimal.zero,
  );

  test('🔴 연금 몫이 한도에 일부만 들어가는 둘째 입금 — 화면의 계좌별 금액 = 장부의 계좌별 금액', () async {
    closeOf('2026-11-27');
    // 첫 입금 3,000만 → 연금 1,260만(남은 한도 540만).
    final DepositPlan first = await preview('30000000');
    expect(first.residualKrwCashText, isNull);
    await register(first);
    expect(screen(first), booked(first));

    // 둘째 3,000만 — 총 7,000만: A 600 · B 1,260 가운데 540 · C 1,140 → 못 들어간 720만은 일반 계좌.
    final DepositPlan second = await preview('30000000');
    expect(second.residualKrwCash, _d('7200000'));
    expect(second.residualKrwCashText, contains('연금 납입한도'));
    await register(second);
    expect(screen(second), booked(second));
    expect(booked(second), <String, int>{
      'ISA': 6000000,
      '연금저축': 5400000,
      '일반 위탁': 18600000,
    });
    expect(ledgerUsed(2026), _d('18000000'));
  });

  test('🔴 1월 1일 — 마지막 마감이 지난해여도 화면은 새해 한도로 나누고 등록도 새해 몫으로 받는다', () async {
    closeOf('2026-11-27');
    await register(await preview('30000000'));
    expect(ledgerUsed(2026), _d('12600000'));

    closeOf('2026-12-30');
    clock.at = DateTime.utc(2027, 1, 1, 1); // 10:00 KST · 휴장
    final WhatIfState s = await source().load();
    expect(s.asOfTradeDate, const TradeDate('2026-12-30'));
    expect(s.pensionUsedThisYear, Decimal.zero);

    final DepositPlan p = await preview('30000000');
    expect(p.pensionLimitConsumed, _d('12600000'), reason: '새해 몫만');
    expect(p.pensionLimit!.deadlineText, contains('까지 364일 남았습니다'));
    expect(p.residualKrwCashText, isNull);
    await register(p);
    expect(screen(p), booked(p));
    expect(ledgerUsed(2027), p.pensionLimitConsumed);
    expect(ledgerUsed(2026), _d('12600000'), reason: '지난해 누계는 그대로');
  });
}
