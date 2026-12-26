// 🆕 R421(설계 01 §8 미결 555) — 추가 입금의 계절 주식(슬리브 A) 몫은 ISA 로 간다: 운영 설정(전략 → 계좌) → 미리보기 → 실입금 등록 → 원장.
//
// 🔴 까닭: 주문은 계좌마다 그 계좌의 현금 안에서만 산다. A 몫을 일반 계좌로 안내하면 10월 말 A 를 살 때 ISA 현금이 모자란다(R153 D1 — A · POT = ISA).
// 🔵 잡는 것: ① 세 계좌 설정 = 안내 · 원장 둘 다 A 몫 → A 전략의 계좌 · 나머지 원화 대기 → C 의 계좌 ② 계좌별 합 = 입금액 · 연금 누계 = B 몫만
//    ③ 두 계좌 설정(A = C) = 옛 계좌 그대로(행 둘 · 꼬리 둘) ④ 옛 판(v1)으로 저장된 계획 = 옛 뜻(A 몫도 일반)대로 등록된다.
// 🔵 R432(미결 577)부터 금액은 계좌마다 이미 있는 가상 초기금(1,000만 = ISA 200 · 연금 420 · 일반 380)을 그 계좌의 슬리브로 세어 나온다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show
        DepositRegisterCommand,
        EngineWhatIfApi,
        Market,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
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

final DateTime _t0 = DateTime.utc(2026, 8, 31, 9); // 18:00 KST

/// 발주자 결정(R153 D1) — 실린 자산 `p0s_human.json` 과 같은 대응.
const Map<String, String> _three = <String, String>{
  P0sStrategyIds.sleeveA: 'isa',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'isa',
};

/// 두 계좌만 쓰는 대응 — A · POT 도 일반.
const Map<String, String> _two = <String, String>{
  P0sStrategyIds.sleeveA: 'general',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'general',
};

const CommandContext _ctx = CommandContext(
  runMode: RunMode.simInternal,
  operatingMode: OperatingMode.autoTrade,
  leaseEpoch: 0,
  deviceId: 'dev-1',
);

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_isa_');
    db = openLocalLedger(dir.path, RunMode.simInternal, clock: () => _t0);
    clock = _Clock(_t0);
  });

  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// 1,000만 원으로 모의를 연 장부(보유 0 — 전부 원화) · 종가 1만 원.
  void open(Map<String, String> accounts) {
    final P0sOpsConfig cfg = P0sOpsConfig.of(
      P0sHumanInputs(aSymbol: '229200', accountByStrategy: accounts),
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
              asOfTradeDate: const TradeDate('2026-08-03'),
              purpose: SelfReportPurpose.simOpening,
              sessionStartedAt: _t0,
              lines: const <SelfReportLine>[],
              cashKrw: Decimal.parse('10000000'),
              accountAlias: 'general',
              declaredComplete: true,
              context: _ctx,
            ),
            accountByStrategy: accounts,
            configHash: hash,
          )
          .ok,
      true,
    );
    for (final String s in <String>{...p0sKrPlanSymbols(), '229200'}) {
      db.execute(
        'INSERT INTO daily_prices (trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES ('2026-08-28', 'KR', ?, 10000, 10000, 10000, 10000, 10000, 0)",
        <Object?>[s],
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
        accountLabels: const <String, String>{},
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

  Future<CommandReceipt> register(DepositPlan p) =>
      SqliteDepositRegistrar(
        db,
        mode: RunMode.simInternal,
        state: source(),
        clock: clock,
      ).register(
        DepositRegisterCommand(
          commandId: 'cmd-1',
          planId: p.planId,
          requestedAt: _t0,
          expiresAt: _t0.add(const Duration(minutes: 30)),
          nonce: 'n-1',
          issuedByDeviceId: 'dev-1',
        ),
      );

  /// 화면이 말하는 «슬리브|계좌|금액».
  List<String> shown(DepositPlan p) => <String>[
    for (final SleeveAllocation a in p.allocations)
      '${a.sleeve.wire}|${a.accountAlias}|${a.amount}',
  ];

  /// 원장이 적은 «꼬리|계좌|금액»(이 계획의 줄만 — 개시 현금 줄 제외).
  List<String> booked(DepositPlan p) => <String>[
    for (final Row r in db.select(
      'SELECT flow_id, account_alias, amount FROM cash_flow WHERE note = ? ORDER BY flow_id',
      <Object?>[p.planId],
    ))
      '${(r['flow_id'] as String).substring('DEP-${p.planId}'.length)}'
          '|${r['account_alias']}|${(r['amount'] as num).toInt()}',
  ];

  // 총 1,000만(전부 원화) + 입금 1,000만 → 목표 A 400만 · B 840만 · C 760만(이미 1,000만이라 0).
  // 배분 = B 840만 먼저 · A 는 남은 160만.
  test('🔴 세 계좌 설정 — A 몫 = ISA 로 안내하고 원장에도 ISA 입금으로 적는다', () async {
    open(_three);
    final DepositPlan p = await preview('10000000');
    // 총 2,000만 → A 400 − 200 · B 840 − 420 · C 760 − 380(만 원).
    expect(shown(p), <String>[
      'A|isa|2000000',
      'B|pension|4200000',
      'C|general|3800000',
    ]);
    expect(p.residualKrwCash, Decimal.zero);

    final CommandReceipt r = await register(p);
    expect(r.state, CommandState.executed, reason: r.stateLabel);
    expect(booked(p), <String>[
      '-GENERAL|general|3800000',
      '-ISA|isa|2000000',
      '-PENSION|pension|4200000',
    ]);
  });

  test('🔴 C 몫은 일반 계좌 그대로 · 계좌별 합 = 입금액 · 연금 누계 = B 몫만', () async {
    open(_three);
    // 총 1,000만 + 3,000만 = 4,000만 → A 800 − 200 · B 1,680 − 420 · C 1,520 − 380(만 원) · 잔여 0.
    final DepositPlan p = await preview('30000000');
    expect(shown(p), <String>[
      'A|isa|6000000',
      'B|pension|12600000',
      'C|general|11400000',
    ]);
    expect((await register(p)).state, CommandState.executed);
    expect(booked(p), <String>[
      '-GENERAL|general|11400000',
      '-ISA|isa|6000000',
      '-PENSION|pension|12600000',
    ]);
    final Row sum = db.select(
      'SELECT SUM(amount) AS s, COUNT(DISTINCT trade_date) AS d FROM cash_flow WHERE note = ?',
      <Object?>[p.planId],
    ).single;
    expect((sum['s'], sum['d']), (30000000.0, 1));
    expect(
      pensionUsedInYear(
        SqliteDepositLedger(db).cashRows('pension'),
        pensionAlias: 'pension',
        year: 2026,
        declaredOutside: Decimal.zero,
      ),
      p.pensionLimitConsumed,
    );
  });

  test('두 계좌 설정(A = C 의 계좌) — 옛 계좌 그대로: 줄 둘 · 꼬리 둘', () async {
    open(_two);
    // 일반 계좌의 580만은 A 와 C 의 돈이 섞여 있어 가르지 않는다(전부 C) → A 800 − 0 · B 1,680 − 420 · C 1,520 − 580(만 원).
    final DepositPlan p = await preview('30000000');
    expect(shown(p), <String>[
      'A|general|8000000',
      'B|pension|12600000',
      'C|general|9400000',
    ]);
    expect((await register(p)).state, CommandState.executed);
    expect(booked(p), <String>[
      '-GENERAL|general|17400000',
      '-PENSION|pension|12600000',
    ]);
  });

  test(
    '🔴 옛 판으로 저장된 계획(ISA 칸 없음) — 그대로 읽고, 화면이 말했던 옛 뜻(A 몫도 일반)대로 등록한다',
    () async {
      open(_three);
      final DepositPlan p = await preview('10000000');
      // 옛 앱이 남긴 줄의 모양: inputs v1(계좌 둘) · 화면 계획의 A 몫 = 일반.
      final Row row = db.select(
        'SELECT inputs, outputs FROM plan_snapshot WHERE plan_id = ?',
        <Object?>[p.planId],
      ).single;
      final Map<String, Object?> inputs =
          (jsonDecode(row['inputs'] as String) as Map).cast<String, Object?>();
      inputs['v'] = 1;
      inputs['accounts'] = <String, Object?>{
        'pension': 'pension',
        'general': 'general',
      };
      db.execute(
        'UPDATE plan_snapshot SET inputs = ?, outputs = ? WHERE plan_id = ?',
        <Object?>[
          jsonEncode(inputs),
          (row['outputs'] as String).replaceAll('"isa"', '"general"'),
          p.planId,
        ],
      );
      final DepositPlan old = (await SqlitePlanSnapshotStore(db)
          .find(p.planId))!;
      expect(shown(old), <String>[
        'A|general|2000000',
        'B|pension|4200000',
        'C|general|3800000',
      ]);

      expect((await register(old)).state, CommandState.executed);
      expect(booked(old), <String>[
        '-GENERAL|general|5800000',
        '-PENSION|pension|4200000',
      ]);
    },
  );
}
