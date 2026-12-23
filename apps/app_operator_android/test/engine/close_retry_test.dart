// 15:45 마감 체결 조회가 실패한 날(01 §8 미결 494 · 설계 13 §8 R397) — 앱이 조립하는 잡 · 재개 가드(R389) · 깨어남 판정을 실물 원장에 잇는다.
//
// 재료: 실물 SQLite 원장(임시 폴더) · 앱의 진짜 잡 실행기 · 깨어남 판정(`planWake`). 가짜 = 시계 · 시세 · 계좌 브로커(바깥 망 0).
// 🔴 못 보는 것 — 실제 KIS 응답(실전 마감 뒤 조회의 꼴) · 실기기의 알람.

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/wake_plan.dart';
import 'package:broker_gateway/broker_gateway.dart' show KisPrice;
import 'package:core_engine/core_engine.dart'
    show
        AccountBroker,
        AmountSizing,
        DailyFillRow,
        DailyQuoteFeed,
        InstrumentKind,
        Market,
        OperationsConfig,
        OrderTarget,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        PriceAdjust,
        QuoteBar,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        TaxAccountType,
        TierBCard,
        orderTargetToJson,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart' show FakeOrderBroker;
import 'package:data_sync/data_sync.dart'
    show
        FredClient,
        OfrClient,
        SeedFile,
        SqliteAlertSink,
        SqliteConfigVersionStore,
        SqliteCredentialRegistry,
        SqliteJobRunLog,
        SqliteOnboardingStore,
        importSeedBundle,
        kSeedFiles;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        AlertCodes,
        CommandContext,
        ExecPolicy,
        MarketDataSource,
        OperatingMode,
        OrderSide,
        RunMode,
        SelfReportBalance,
        SelfReportLine,
        SelfReportPurpose,
        TradeDate;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobCalendars,
        JobOccurrence,
        JobRun,
        JobStatus,
        jobSpecOf,
        occurrenceOn;

import 'support.dart';

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'general',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'general',
};

const String _symbol = '133690';

/// 산 값 그대로 닫힌 하루를 주는 시세(수집이 묻는 긴 구간 = 받지 못함).
class _DayFeed implements DailyQuoteFeed {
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
    if (from != to) throw const QuoteFeedDown('시험', attempts: 1);
    return QuoteFetch(
      bars: <QuoteBar>[
        QuoteBar(
          date: from,
          open: 10000,
          high: 10000,
          low: 10000,
          close: 10000,
          volume: 1,
        ),
      ],
      pageBodies: const <String>[],
      attempts: 1,
    );
  }
}

void main() {
  tearDownAll(deleteTempDirs);
  final JobCalendars cals = calendars();
  final OperationsConfig ops = OperationsConfig.fromJson(<String, Object?>{
    'resume': <String, Object?>{
      'gap_ladder_trading_days': <int>[2, 5, 10],
      'backup_gap_days': 7,
    },
  });
  final P0sOpsConfig cfg = P0sOpsConfig.of(
    P0sHumanInputs(aSymbol: '999990', accountByStrategy: _accounts),
  );

  late FakeClock clock;
  late LedgerFiles files;
  late Database db;
  late RunMode mode;
  late RecordingHeartbeat heart;

  /// 참이면 가상 체결이 볼 시세 창구를 만들지 못한다(키 저장소 장애 꼴 — 브로커 조회가 던진다).
  late bool feedBroken;
  late Map<String, FakeOrderBroker> brokers;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 21, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    heart = RecordingHeartbeat();
    feedBroken = false;
    brokers = <String, FakeOrderBroker>{
      'general': FakeOrderBroker(),
      'pension': FakeOrderBroker(),
    };
  });
  tearDown(() => files.close());

  final http.Client down = MockClient(
    (http.Request r) async => http.Response('', 503),
  );
  JobParts parts() => JobParts(
    quoteFeed: (RunMode m) async =>
        feedBroken ? throw StateError('시세 창구를 만들지 못함(시험)') : _DayFeed(),
    priceFetch: (RunMode m) async =>
        (String code) async => KisPrice(
          price: 10000,
          basePrice: Decimal.parse('10000'),
          tickSize: Decimal.parse('5'),
          upperLimit: Decimal.parse('13000'),
          lowerLimit: Decimal.parse('7000'),
          halted: false,
        ),
    fred: FredClient(down, sleep: (Duration _) async {}),
    ofr: OfrClient(down, sleep: (Duration _) async {}),
    regimeConfigHash: p0sRegimeConfigHash(),
    liveAccountBroker: (String alias) async => brokers[alias]! as AccountBroker,
  );

  /// [job] 의 [day] 회차를 지금 시각으로 돌린다.
  Future<JobRun<Object?>> run(String job, String day) => composeJobRunners(
    JobContext(
      db: db,
      runMode: mode,
      operatingMode: OperatingMode.autoTrade,
      execPolicy: mode == RunMode.live ? ExecPolicy.dryRun : ExecPolicy.execute,
      calendars: cals,
      heartbeat: heart,
      alerts: SqliteAlertSink(db, clock: clock),
      runLog: SqliteJobRunLog(db),
      clock: clock,
      operations: ops,
      accountTypes: () async => const <String, TaxAccountType>{
        'general': TaxAccountType.isa,
        'pension': TaxAccountType.pensionSavings,
      },
    ),
    parts: parts(),
  )[job]!(occurrenceOn(jobSpecOf(job), TradeDate(day), cals));

  /// 지금 깨어나면 돌 잡(예정 차례 · [day] 의 회차만).
  List<String> wakesNow(String day) =>
      planWake(
            nowUtc: clock.now,
            cals: cals,
            doneSessions: (String job, TradeDate from) =>
                SqliteJobRunLog(db).doneSessions(job, from: from),
            notBeforeUtc: kst(2027, 1, 4, 0, 0),
          ).runNow
          .where((JobOccurrence o) => o.sessionDay == TradeDate(day))
          .map((JobOccurrence o) => o.spec.job)
          .toList();

  int count(String table) =>
      db.select('SELECT COUNT(*) AS n FROM $table').single['n']! as int;
  List<String> statuses() => <String>[
    for (final Row r in db.select(
      'SELECT status FROM order_intents ORDER BY created_at, intent_id',
    ))
      r['status']! as String,
  ];
  int held() =>
      db
              .select('SELECT COALESCE(SUM(quantity), 0) AS q FROM positions')
              .single['q']!
          as int;
  List<String> alerts() => <String>[
    for (final Row r in db.select(
      'SELECT source, code FROM alert_event ORDER BY raised_at, code',
    ))
      r.values.join(' '),
  ];

  group('실전 원장 · 계좌 브로커(증권사 조회가 던진다)', () {
    setUp(() {
      mode = RunMode.live;
      db = writeLiveMode(Directory(files.directory), clock);
      writeLiveOpening(db, clock, cfg);
      for (final (String kind, String ref) in <(String, String)>[
        ('KIS_LIVE', 'kis.live'),
        ('KIS_ISA', 'kis.isa'),
        ('KIS_PENSION', 'kis.pension'),
      ]) {
        SqliteCredentialRegistry(db, clock: clock).recordVerification(
          alias: ref.replaceAll('.', '_'),
          kind: kind,
          keystoreRef: ref,
          passed: true,
        );
      }
      // 01-04 아침에 접수된 매수 하나(실전 발주는 운영 리스가 있어야 나가므로 원장에 바로 놓는다) — 실제로는 전부 체결됐다.
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, updated_at, mode) VALUES '
        "('i1', 'k1', '2027-01-04T00:10:00.000Z', '2027-01-04', 'KR', 'pension', ?, 'B-SMA-2026-12-30@2027-01-04', ?, "
        "'BUY', 'LIMIT', 3, 10000, 'SUBMITTED', 'c', 'x', ?)",
        <Object?>[P0sStrategyIds.sleeveB, _symbol, RunMode.live.wire],
      );
      db.execute(
        'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
        "VALUES ('2027-01-04:0000000001', 'i1', 'x', 'SUBMITTED', 0, 3)",
      );
      brokers['pension']!
        ..holdings[_symbol] = 3
        ..fills['2027-01-04'] = <DailyFillRow>[
          DailyFillRow(
            orderDate: const TradeDate('2027-01-04'),
            odno: '0000000001',
            isCancelRow: false,
            symbol: _symbol,
            side: OrderSide.buy,
            orderQty: 3,
            orderPrice: Decimal.fromInt(10000),
            cumFilledQty: 3,
            cumFilledAmount: Decimal.fromInt(30000),
            remainingQty: 0,
          ),
        ]
        ..fillsError = StateError('증권사 응답 없음(시험)');
    });
    tearDown(() => db.close());

    test('🔴 15:45 실패 → 18:30 깨어남이 다시 물어 그날 체결을 적는다(저녁 평가보다 먼저)', () async {
      clock.now = kst(2027, 1, 4, 15, 45);
      final JobRun<Object?> first = await run('kr_order_close', '2027-01-04');
      expect(first.status, JobStatus.failed);
      expect(statuses(), <String>['SUBMITTED']);
      expect(alerts(), <String>[
        'live-auto-kr_order_close ${AlertCodes.orderOutcomeUnknown}',
      ]);

      clock.now = kst(2027, 1, 4, 18, 30);
      expect(
        wakesNow('2027-01-04'),
        containsAllInOrder(<String>['kr_order_close', 'daily_data']),
      );
      clock.now = kst(2027, 1, 4, 20, 30);
      expect(
        wakesNow('2027-01-04'),
        containsAllInOrder(<String>['kr_order_close', 'equity_snapshot']),
      );

      clock.now = kst(2027, 1, 4, 18, 30);
      brokers['pension']!.fillsError = null;
      final JobRun<Object?> again = await run('kr_order_close', '2027-01-04');
      expect(again.status, JobStatus.success, reason: '${again.error}');
      expect(statuses(), <String>['FILLED']);
      expect((held(), count('executions')), (3, 1));
      expect(wakesNow('2027-01-04'), isNot(contains('kr_order_close')));
    });

    test('🔴 그날 끝내 실패 → 다음 거래일 07:05 가 그 날짜로 체결을 한 번만 적고 대사가 맞는다', () async {
      for (final (int h, int m) in <(int, int)>[
        (15, 45),
        (18, 30),
        (20, 0),
        (20, 30),
      ]) {
        clock.now = kst(2027, 1, 4, h, m);
        expect(
          (await run('kr_order_close', '2027-01-04')).status,
          JobStatus.failed,
        );
      }
      // 같은 날 같은 알림 = 한 건.
      expect(alerts(), hasLength(1));
      expect(statuses(), <String>['SUBMITTED']);

      brokers['pension']!.fillsError = null;
      clock.now = kst(2027, 1, 5, 7, 5);
      final JobRun<Object?> recon = await run('daily_reconcile', '2027-01-05');
      expect(recon.status, JobStatus.success, reason: '${recon.error}');
      expect(statuses(), <String>['FILLED']);
      expect((held(), count('executions')), (3, 1));
      expect(count('trading_block WHERE cleared_at IS NULL'), 0);

      clock.now = kst(2027, 1, 5, 9, 10);
      await run('kr_order', '2027-01-05');
      expect((held(), count('executions')), (3, 1));
      expect(brokers['pension']!.submitCount, 0);
    });

    /// 어제까지 평가 8만 원(최고점도 8만) · 오늘 3만 원어치를 사서 증권사 현금이 5만 원으로 줄었다.
    void afterBuying() {
      db.execute(
        'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, cash_usd, fx_rate, positions_value, '
        "high_water_mark, drawdown, breaker_level, mode) VALUES ('2026-12-30', 80000, 80000, 0, NULL, 0, 80000, 0, "
        "'NORMAL', 'LIVE')",
      );
      db.execute(
        'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES ('2027-01-04', 'KR', ?, 10000, 10000, 10000, 10000, 10000, 1)",
        <Object?>[_symbol],
      );
      brokers['general']!.cashKrw = Decimal.zero;
      brokers['pension']!.cashKrw = Decimal.fromInt(50000);
    }

    Row snapshot() => db
        .select(
          'SELECT total_equity, drawdown, breaker_level FROM equity_snapshot '
          "WHERE trade_date = '2027-01-04'",
        )
        .single;

    test(
      '🔴 20:30 깨어남 = 마감을 먼저 다시 물어 산 것이 평가에 들어간다(거짓 낙폭 · 거짓 정지 0)',
      () async {
        afterBuying();
        clock.now = kst(2027, 1, 4, 15, 45);
        await run('kr_order_close', '2027-01-04');
        brokers['pension']!.fillsError = null;
        clock.now = kst(2027, 1, 4, 20, 30);
        for (final String job in wakesNow('2027-01-04').where(
          (String j) => j == 'kr_order_close' || j == 'equity_snapshot',
        )) {
          final JobRun<Object?> r = await run(job, '2027-01-04');
          expect(r.status, JobStatus.success, reason: '$job ${r.error}');
        }
        expect(snapshot()['total_equity'], 80000);
        expect(snapshot()['drawdown'], 0);
        expect(snapshot()['breaker_level'], 'NORMAL');
      },
    );
  });

  group('모의 원장 · 가상 체결 — 주문 접수부터 앱의 잡으로', () {
    void openSim() {
      mode = RunMode.simInternal;
      db = files.sim;
      importSeedBundle(db, <String, List<int>>{
        for (final SeedFile f in kSeedFiles)
          f.fileName: File('../../packages/data_sync/assets/seed/${f.fileName}')
              .readAsBytesSync(),
      }, importedAt: '2026-12-21T00:00:00.000Z');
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
                asOfTradeDate: const TradeDate('2026-12-21'),
                purpose: SelfReportPurpose.simOpening,
                sessionStartedAt: clock.now,
                lines: const <SelfReportLine>[],
                cashKrw: Decimal.parse('10000000'),
                accountAlias: 'general',
                declaredComplete: true,
                context: const CommandContext(
                  runMode: RunMode.simInternal,
                  operatingMode: OperatingMode.autoTrade,
                  leaseEpoch: 0,
                  deviceId: 'dev-1',
                ),
              ),
              accountByStrategy: _accounts,
              configHash: hash,
            )
            .ok,
        true,
      );
      expect(
        s
            .dryRunStart(
              card: const TierBCard(
                b1R12mFloor: -0.15,
                b2DdFloor: -0.34,
                b3TuwMonths: 31,
              ),
            )
            .ok,
        true,
      );
    }

    /// [day] 에 B 전략이 [_symbol] 을 40만 원어치 사는 계획.
    void plan(String id, String day) => db.execute(
      'INSERT INTO plan_snapshot (plan_id, kind, computed_at, as_of_trade_date, expires_at, '
      "inputs, outputs, config_hash) VALUES (?, 'REBALANCE', ?, '2026-12-30', '2027-01-31', '{}', ?, ?)",
      <Object?>[
        id,
        '${day}T00:00:00.000Z',
        jsonEncode(<String, Object?>{
          'execution_day': day,
          'decision_id': id,
          'targets': <Object?>[
            orderTargetToJson(
              OrderTarget(
                logicalDecisionId: 'B-$id',
                strategyId: P0sStrategyIds.sleeveB,
                symbol: _symbol,
                side: OrderSide.buy,
                sizing: AmountSizing(Decimal.parse('400000')),
                instrument: InstrumentKind.etf,
              ),
            ),
          ],
        }),
        cfg.configHash,
      ],
    );

    /// 01-04 에 접수하고 15:45 마감 조회가 실패한 폰.
    Future<int> failedClose() async {
      openSim();
      plan('REBAL-1', '2027-01-04');
      clock.now = kst(2027, 1, 4, 9, 10);
      final JobRun<Object?> open = await run('kr_order', '2027-01-04');
      expect(open.status, JobStatus.success, reason: '${open.error}');
      expect(statuses(), <String>['SUBMITTED']);
      feedBroken = true;
      clock.now = kst(2027, 1, 4, 15, 45);
      expect(
        (await run('kr_order_close', '2027-01-04')).status,
        JobStatus.failed,
      );
      expect(statuses(), <String>['SUBMITTED']);
      expect(held(), 0);
      return db.select('SELECT quantity FROM order_intents').single['quantity']!
          as int;
    }

    test('🔴 다음 거래일 아침에도 모르면 같은 종목 새 매수 = 0 · 알게 된 뒤 체결은 한 번만', () async {
      final int bought = await failedClose();
      plan('REBAL-2', '2027-01-05');
      clock.now = kst(2027, 1, 5, 9, 10);
      final JobRun<Object?> open = await run('kr_order', '2027-01-05');
      expect(open.status, JobStatus.success, reason: '${open.error}');
      expect(count('broker_orders'), 1);
      expect(statuses(), <String>['SUBMITTED', 'REJECTED']);
      expect(
        db
            .select(
              "SELECT error_message FROM order_intents WHERE status = 'REJECTED'",
            )
            .single['error_message'],
        startsWith('UNKNOWN_UNRESOLVED: '),
      );

      feedBroken = false;
      clock.now = kst(2027, 1, 5, 15, 45);
      final JobRun<Object?> close = await run('kr_order_close', '2027-01-05');
      expect(close.status, JobStatus.success, reason: '${close.error}');
      expect(statuses(), <String>['FILLED', 'REJECTED']);
      expect((held(), count('executions')), (bought, 1));
    });

    test('같은 날 저녁에 살아나면 그날 체결을 적는다', () async {
      final int bought = await failedClose();
      feedBroken = false;
      clock.now = kst(2027, 1, 4, 18, 30);
      expect(
        (await run('kr_order_close', '2027-01-04')).status,
        JobStatus.success,
      );
      expect(statuses(), <String>['FILLED']);
      expect((held(), count('executions')), (bought, 1));
    });
  });
}
