// 🆕 R499(설계 01 §8 미결 668) — 리밸런싱 미리보기는 실제 월말 작업과 같은 계층 B 자금 상한(보호관찰 0.5 · 은퇴 0)으로 계산하고,
// 함께 나갈 슬리브 A 축소 매도를 말한다.
//
// 🔴 까닭: 상한을 빼면 화면이 «연금저축으로 840만원 납입이 필요합니다»라고 하는데 실제 작업은 420만(은퇴면 0)만 하고 · A 축소 매도는 말없이 나간다.
// 🔵 잡는 것: ① 같은 원장으로 실제 작업이 부르는 함수(`computeMonthEndRun` · 상한 = `p0sRiskCapsOf`)를 돌린 행동 = 미리보기의 초안 · 납입 줄
//    ② A 축소 매도 = `sleeveACapTrimDue` 일 때만(한 번 나갔으면 말하지 않는다) ③ 상태 표를 못 읽으면 «모름»을 말한다(지어내지 않는다).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show
        EngineWhatIfApi,
        InMemoryPlanSnapshotStore,
        InstrumentKind,
        LedgerHolding,
        Market,
        MonthEndAction,
        MonthEndActionKind,
        MonthEndRun,
        OrderBroker,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sRiskCaps,
        P0sStrategyIds,
        WhatIfConfig,
        computeMonthEndRun,
        frozenExchangeCalendar,
        kP0sParkingSymbol,
        monthlyLastCloses,
        p0sKrPlanSymbols,
        wonText;
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => _t0;
}

/// 현금만 답하는 브로커.
class _Cash implements OrderBroker {
  _Cash(this.won);
  final int won;
  @override
  Future<Decimal> orderableCashKrw() async => Decimal.fromInt(won);
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final DateTime _t0 = DateTime.utc(2026, 8, 31, 9); // 18:00 KST

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'isa',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'isa',
};

const CommandContext _ctx = CommandContext(
  runMode: RunMode.simInternal,
  operatingMode: OperatingMode.autoTrade,
  leaseEpoch: 0,
  deviceId: 'dev-1',
);

/// 월말 마감(종목마다 값이 달라 수량이 서로 섞이지 않는다).
const Map<String, int> _px = <String, int>{
  '229200': 10000,
  '133690': 21000,
  '411060': 9000,
  '0085P0': 10250,
  '214980': 100000,
};

void main() {
  late Directory dir;
  late Database db;

  void hold(String strategy, String symbol, int qty) => db.execute(
    'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at, '
    "entry_decision_id) VALUES ('KR', ?, ?, ?, 9800, '2026-08-03', ?, NULL)",
    <Object?>[symbol, strategy, qty, _t0.toIso8601String()],
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_r499_tierb_');
    db = openLocalLedger(dir.path, RunMode.simInternal, clock: () => _t0);
    final P0sOpsConfig cfg = P0sOpsConfig.of(
      P0sHumanInputs(aSymbol: '229200', accountByStrategy: _accounts),
    );
    final String hash = SqliteConfigVersionStore(
      db,
      clock: _Clock(),
    ).register(cfg.content());
    final SqliteOnboardingStore s = SqliteOnboardingStore(db, clock: _Clock());
    expect(s.selectOperatingMode(OperatingMode.autoTrade).ok, true);
    expect(
      s
          .declareSimOpening(
            SelfReportBalance(
              asOfTradeDate: const TradeDate('2026-08-03'),
              purpose: SelfReportPurpose.simOpening,
              sessionStartedAt: _t0,
              lines: const <SelfReportLine>[],
              cashKrw: Decimal.parse('18990000'),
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
    hold(P0sStrategyIds.sleeveA, '229200', 101);
    expect(_px.keys, containsAll(p0sKrPlanSymbols()));
    // 13달 오름(추세 = 다 담는다) · 마지막 마감 = 8월 말.
    for (final MapEntry<String, int> e in _px.entries) {
      for (final (int i, String day) in const <String>[
        '2025-08-29',
        '2025-09-30',
        '2025-10-31',
        '2025-11-28',
        '2025-12-30',
        '2026-01-30',
        '2026-02-27',
        '2026-03-31',
        '2026-04-30',
        '2026-05-29',
        '2026-06-30',
        '2026-07-31',
        '2026-08-31',
      ].indexed) {
        final double c = e.value * (0.88 + i * 0.01);
        db.execute(
          'INSERT INTO daily_prices (trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
          "VALUES (?, 'KR', ?, ?, ?, ?, ?, ?, 0)",
          <Object?>[day, e.key, c, c, c, c, c],
        );
      }
    }
    // 앞 회차 = 12(램프 끝).
    db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, '
      "config_hash) VALUES ('REBAL-2026-07-31', 'REBALANCE', ?, '2026-07-31', '2026-09-01', '{}', ?, 'cfg_t')",
      <Object?>[
        _t0.toIso8601String(),
        jsonEncode(<String, Object?>{'month_index': 12}),
      ],
    );
  });

  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// 계층 B 판정이 네 전략을 함께 낮췄다(월말 작업이 쓰는 모양 그대로).
  void lowered(String state, double cap) {
    for (final String id in <String>[
      P0sStrategyIds.sleeveA,
      P0sStrategyIds.sleeveB,
      P0sStrategyIds.pot,
    ]) {
      db.execute(
        'INSERT INTO strategy_state_current(strategy_id, state, since, capital_cap) VALUES (?, ?, ?, ?)',
        <Object?>[id, state, '2026-08-31', cap],
      );
      db.execute(
        'INSERT INTO strategy_state_log(log_id, strategy_id, changed_at, from_state, to_state, reason) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          'L-$id',
          id,
          '2026-08-31T08:00:00Z',
          'ACTIVE',
          state,
          tierBReasonOf('B1'),
        ],
      );
    }
  }

  Future<RebalancePreview> preview() async => (await EngineWhatIfApi(
    source: SqliteWhatIfStateSource(
      SqliteRebalanceSource(
        db,
        clock: _Clock(),
        kr: frozenExchangeCalendar(Market.kr),
        us: frozenExchangeCalendar(Market.us),
        holdings: SqliteHoldingsOverviewSource(
          db,
          clock: _Clock(),
          kr: frozenExchangeCalendar(Market.kr),
          runMode: RunMode.simInternal,
          accountLabels: const <String, String>{},
          hasBody: (String _) => false,
        ),
        activeFlags: () => const <BlockFlag>[],
        hasBody: (String _) => false,
      ),
    ),
    store: InMemoryPlanSnapshotStore(),
    clock: _Clock(),
  ).previewRebalance()).preview!;

  /// 실제 월말 작업이 부르는 함수로 같은 원장을 계산한다(입력 = `MonthlyRebalanceJob` 과 같은 읽기).
  Future<MonthEndRun> job(P0sRiskCaps caps) => computeMonthEndRun(
    monthEnd: const TradeDate('2026-08-31'),
    holdings: <LedgerHolding>[
      for (final Row r in db.select(
        'SELECT strategy_id, symbol, quantity FROM positions',
      ))
        LedgerHolding(
          r['strategy_id'] as String,
          r['symbol'] as String,
          r['quantity'] as int,
        ),
    ],
    closeTexts: <String, String>{
      for (final MapEntry<String, int> e in _px.entries) e.key: '${e.value}',
    },
    cashAccounts: <String, OrderBroker>{'all': _Cash(18990000)},
    pensionRows: SqliteDepositLedger(db).cashRows('pension'),
    pensionAlias: 'pension',
    monthIndex: 13,
    regimeState: monthEndRegimeAt(db, '2026-08-31').$1,
    monthlyCloses: <String, List<double>>{
      for (final (String s, _) in WhatIfConfig.defaults.monthEnd.bAssets)
        s: monthlyLastCloses(<(String, double)>[
          for (final PriceBar b in SqliteMarketStore(db).readBars('KR', s))
            (b.tradeDate, b.close),
        ], '2026-08'),
    },
    hasNextKrSession: true,
    hasNextUsSession: true,
    config: WhatIfConfig.defaults.monthEnd,
    parkingSymbol: kP0sParkingSymbol,
    instruments: <String, InstrumentKind>{
      for (final String s in _px.keys) s: InstrumentKind.etf,
    },
    caps: caps,
  );

  /// 실제 계획의 매매 «종목|방향|주»(0주 뺌).
  List<String> trades(MonthEndRun r) => <String>[
    for (final MonthEndAction a in r.plan.actions)
      if (a.symbol != null && a.isBuy != null)
        if ((a.amount / Decimal.fromInt(_px[a.symbol]!)).floor() > BigInt.zero)
          '${a.symbol}|${a.isBuy! ? 'BUY' : 'SELL'}|'
              '${(a.amount / Decimal.fromInt(_px[a.symbol]!)).floor()}',
  ];

  List<String> drafts(RebalancePreview p) => <String>[
    for (final OrderDraft d in p.orderDrafts)
      '${d.symbol}|${d.side.wire}|${d.quantity}',
  ];

  /// 실제 계획의 연금 납입액(원).
  Decimal contribution(MonthEndRun r) => <Decimal>[
    for (final MonthEndAction a in r.plan.actions)
      if (a.kind == MonthEndActionKind.rampContribution ||
          a.kind == MonthEndActionKind.coreBandContribution)
        a.amount,
  ].fold(Decimal.zero, (Decimal x, Decimal y) => x + y);

  Future<RebalancePreview> sameAsJob(P0sRiskCaps caps) async {
    expect(p0sRiskCapsOf(db), caps);
    final MonthEndRun run = await job(caps);
    final RebalancePreview p = await preview();
    expect(drafts(p), trades(run));
    final Decimal won = contribution(run);
    expect(
      p.warningLines.where((String l) => l.contains('납입이 함께 필요합니다')),
      won < Decimal.one
          ? isEmpty
          : <Matcher>[contains('연금저축으로 ${wonText(won.floor())} ')],
    );
    return p;
  }

  test('평시(상한 없음) — 미리보기 = 실제 월말 계획 · 연금 납입 840만', () async {
    final RebalancePreview p = await sameAsJob(P0sRiskCaps.full);
    expect(p.warningLines, <Matcher>[contains('연금저축으로 840만원')]);
  });

  test('🔴 보호관찰(상한 0.5) — 납입은 절반인 420만 · A 축소 매도 51주를 말한다', () async {
    lowered('PROBATION', 0.5);
    final RebalancePreview p = await sameAsJob(
      const P0sRiskCaps(a: 0.5, b: 0.5, pot: 0.5),
    );
    expect(p.warningLines, contains(contains('연금저축으로 420만원')));
    // 101주 → ⌊50.5⌋ = 50주를 남긴다.
    expect(p.warningLines, contains(contains('229200 51주')));
  });

  test('🔴 은퇴(상한 0) — 납입 없음 · A 전부 판다', () async {
    lowered('RETIRED', 0);
    final RebalancePreview p = await sameAsJob(
      const P0sRiskCaps(a: 0, b: 0, pot: 0),
    );
    expect(p.warningLines, contains(contains('229200 101주')));
  });

  test('🔴 A 축소가 이미 나갔으면 다시 말하지 않는다', () async {
    lowered('PROBATION', 0.5);
    db.execute(
      'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
      'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
      "updated_at, mode) VALUES ('ia', 'ka', ?, '2026-08-31', 'KR', 'isa', ?, 'D-A', '229200', 'SELL', "
      "'LIMIT', 51, 10000, 'FILLED', 'cfg_t', ?, ?)",
      <Object?>[
        _t0.toIso8601String(),
        P0sStrategyIds.sleeveA,
        _t0.toIso8601String(),
        RunMode.simInternal.wire,
      ],
    );
    final RebalancePreview p = await sameAsJob(
      const P0sRiskCaps(a: 0.5, b: 0.5, pot: 0.5),
    );
    expect(p.warningLines.where((String l) => l.contains('229200')), isEmpty);
  });

  test('🔴 상태 표를 읽지 못하면 «모름»을 말하고 상한 없이 계산한다', () async {
    lowered('PROBATION', 0.5);
    db.execute('DROP TABLE strategy_state_current');
    final RebalancePreview p = await preview();
    expect(drafts(p), trades(await job(P0sRiskCaps.full)));
    expect(p.warningLines, contains(contains('알 수 없어')));
    expect(p.warningLines.where((String l) => l.contains('229200')), isEmpty);
  });
}
