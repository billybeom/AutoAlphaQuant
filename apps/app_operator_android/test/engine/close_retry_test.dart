// 15:45 마감 체결 조회가 실패한 날(01 §8 미결 494 · 설계 13 §8 R397) — 앱이 조립하는 잡 · 재개 가드(R389) · 깨어남 판정을 실물 원장에 잇는다.
//
// 재료: 실물 SQLite 원장(임시 폴더) · 앱의 진짜 잡 실행기 · 깨어남 판정(`planWake`). 가짜 = 시계 · 시세 · 계좌 브로커(바깥 망 0).
// 🔴 못 보는 것 — 실제 KIS 응답(실전 마감 뒤 조회의 꼴) · 실기기의 알람.

import 'dart:async';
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
        kReconRecheckDelay,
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

    group('🆕 R404(미결 504) — 저녁 평가까지 결과를 모르는 주문', () {
      /// [day] 20:30 깨어남이 하는 일(마감 다시 묻기 → 평가) — 평가 회차를 돌려준다.
      Future<JobRun<Object?>> evening(String day) async {
        clock.now = kst(2027, 1, int.parse(day.substring(8)), 20, 30);
        late JobRun<Object?> last;
        for (final String job in wakesNow(day).where(
          (String j) => j == 'kr_order_close' || j == 'equity_snapshot',
        )) {
          last = await run(job, day);
        }
        return last;
      }

      void price(String day) => db.execute(
        'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES (?, 'KR', ?, 10000, 10000, 10000, 10000, 10000, 1)",
        <Object?>[day, _symbol],
      );

      List<(Object?, Object?, Object?, Object?)> evaluations() =>
          <(Object?, Object?, Object?, Object?)>[
            for (final Row r in db.select(
              'SELECT trade_date, total_equity, high_water_mark, breaker_level FROM equity_snapshot '
              "WHERE trade_date > '2026-12-30' ORDER BY trade_date",
            ))
              (
                r['trade_date'],
                r['total_equity'],
                r['high_water_mark'],
                r['breaker_level'],
              ),
          ];

      /// 어제(12-30) 저녁 평가를 앱의 잡으로 마친 폰 — 평가 8만 원 · 재개 갭을 셀 기준이 선다.
      Future<void> eveningBefore() async {
        clock.now = kst(2026, 12, 30, 20, 30);
        brokers['general']!.cashKrw = Decimal.zero;
        brokers['pension']!.cashKrw = Decimal.fromInt(80000);
        final JobRun<Object?> r = await run('equity_snapshot', '2026-12-30');
        expect(r.status, JobStatus.success, reason: '${r.error}');
      }

      /// 01-04 에 산 뒤 증권사 현금이 5만 원으로 줄었다.
      Future<void> bought() async {
        await eveningBefore();
        price('2027-01-04');
        price('2027-01-05');
        brokers['pension']!.cashKrw = Decimal.fromInt(50000);
        clock.now = kst(2027, 1, 4, 15, 45);
        await run('kr_order_close', '2027-01-04');
      }

      test(
        '🔴 산 것을 20:30 까지도 모르면 평가를 쓰지 않는다(거짓 낙폭 −37.5% · 거짓 정지 0)',
        () async {
          await bought();
          final JobRun<Object?> r = await evening('2027-01-04');
          expect(evaluations(), isEmpty);
          expect(r.status, JobStatus.failed);
          expect(count('incidents'), 0);
          expect(
            alerts(),
            isNot(contains(endsWith(AlertCodes.breakerStopped))),
          );
          // 그날 안에는 깨어날 때마다 다시 해 본다.
          clock.now = kst(2027, 1, 4, 21, 0);
          expect(
            wakesNow('2027-01-04'),
            containsAllInOrder(<String>['kr_order_close', 'equity_snapshot']),
          );
          // 알림 = 15:45 의 P0 한 건(같은 까닭으로 또 울리지 않는다).
          expect(
            alerts().where(
              (String a) => !a.endsWith('DEFENSIVE_FLOOR_BREACHED'),
            ),
            <String>[
              'live-auto-kr_order_close ${AlertCodes.orderOutcomeUnknown}',
            ],
          );
        },
      );

      test('🔴 다음 날 조회가 살아나면 스스로 돌아온다 — 체결 한 번 · 매매 멈춤 0 · 평가 8만 원', () async {
        await bought();
        await evening('2027-01-04');
        brokers['pension']!.fillsError = null;
        for (final (String job, int h, int m) in <(String, int, int)>[
          ('daily_reconcile', 7, 5),
          ('kr_order', 9, 10),
          ('kr_order_close', 15, 45),
        ]) {
          clock.now = kst(2027, 1, 5, h, m);
          final JobRun<Object?> r = await run(job, '2027-01-05');
          expect(r.status, JobStatus.success, reason: '$job ${r.error}');
        }
        final JobRun<Object?> r = await evening('2027-01-05');
        expect(r.status, JobStatus.success, reason: '${r.error}');
        expect(statuses(), <String>['FILLED']);
        expect((held(), count('executions')), (3, 1));
        expect(evaluations(), <(Object?, Object?, Object?, Object?)>[
          ('2027-01-05', 80000, 80000, 'NORMAL'),
        ]);
        expect(count('trading_block WHERE cleared_at IS NULL'), 0);
        expect(count('incidents'), 0);
        expect(brokers['pension']!.submitCount, 0);
      });

      test('🔴 판 것을 모르는 날 = 최고점을 부풀리지 않는다(다음 날 거짓 낙폭 0)', () async {
        await eveningBefore();
        price('2027-01-04');
        price('2027-01-05');
        db.execute(
          'INSERT INTO positions(market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
          "VALUES ('KR', ?, ?, 3, 10000, 'x', 'x')",
          <Object?>[_symbol, P0sStrategyIds.sleeveB],
        );
        db.execute("UPDATE order_intents SET side = 'SELL'");
        final DailyFillRow buy =
            brokers['pension']!.fills['2027-01-04']!.single;
        brokers['pension']!
          ..holdings.clear()
          ..cashKrw = Decimal.fromInt(80000)
          ..fills['2027-01-04'] = <DailyFillRow>[
            DailyFillRow(
              orderDate: buy.orderDate,
              odno: buy.odno,
              isCancelRow: false,
              symbol: _symbol,
              side: OrderSide.sell,
              orderQty: 3,
              orderPrice: buy.orderPrice,
              cumFilledQty: 3,
              cumFilledAmount: buy.cumFilledAmount,
              remainingQty: 0,
            ),
          ];
        await evening('2027-01-04');
        expect(evaluations(), isEmpty);
        brokers['pension']!.fillsError = null;
        clock.now = kst(2027, 1, 5, 7, 5);
        await run('daily_reconcile', '2027-01-05');
        expect(held(), 0);
        await evening('2027-01-05');
        expect(evaluations(), <(Object?, Object?, Object?, Object?)>[
          ('2027-01-05', 80000, 80000, 'NORMAL'),
        ]);
      });
    });

    group('🆕 R404 — 주문번호는 있는데 증권사에 주문이 없다(UNKNOWN)', () {
      /// 15:45 마감 조회는 됐지만 원주문 행이 없던 날의 20:30.
      Future<JobRun<Object?>> evening({int cash = 50000}) async {
        afterBuying();
        brokers['pension']!
          ..cashKrw = Decimal.fromInt(cash)
          ..fillsError = null
          ..fills.clear();
        clock.now = kst(2027, 1, 4, 15, 45);
        await run('kr_order_close', '2027-01-04');
        expect(statuses(), <String>['UNKNOWN']);
        clock.now = kst(2027, 1, 4, 20, 30);
        return run('equity_snapshot', '2027-01-04');
      }

      test('🔴 증권사 보유가 장부와 같으면 평가를 쓴다 — 모르는 주문 하나가 평가를 영영 막지 않는다', () async {
        brokers['pension']!.holdings.clear();
        final JobRun<Object?> r = await evening(cash: 80000);
        expect(r.status, JobStatus.success, reason: '${r.error}');
        expect(snapshot()['total_equity'], 80000);
        expect(snapshot()['breaker_level'], 'NORMAL');
        // 하루가 비지 않으니 다음 날 재개 회차도 서지 않는다.
        clock.now = kst(2027, 1, 5, 7, 5);
        final JobRun<Object?> next = await run('daily_reconcile', '2027-01-05');
        expect(next.status, JobStatus.success, reason: '${next.error}');
        expect(count('resume_run'), 0);
        expect(count('trading_block WHERE cleared_at IS NULL'), 0);
      });

      test('🔴 전부터 가진 종목이면 그 계좌 전략의 장부 보유와 견준다 — 같으면 쓴다', () async {
        db.execute(
          'INSERT INTO positions(market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
          "VALUES ('KR', ?, ?, 3, 10000, 'x', 'x')",
          <Object?>[_symbol, P0sStrategyIds.sleeveB],
        );
        final JobRun<Object?> r = await evening();
        expect(brokers['pension']!.holdings, <String, int>{_symbol: 3});
        expect(r.status, JobStatus.success, reason: '${r.error}');
        expect(snapshot()['total_equity'], 80000);
      });

      test('🔴 증권사 보유가 장부와 다르면 쓰지 않는다', () async {
        final JobRun<Object?> r = await evening();
        expect(r.status, JobStatus.failed);
        expect(
          db.select(
            "SELECT 1 FROM equity_snapshot WHERE trade_date = '2027-01-04'",
          ),
          isEmpty,
        );
        expect(count('incidents'), 0);
      });

      test('🔴 증권사 보유를 못 읽으면 쓰지 않는다', () async {
        brokers['pension']!
          ..holdings.clear()
          ..balanceError = StateError('잔고 응답 없음(시험)');
        final JobRun<Object?> r = await evening();
        expect(r.status, JobStatus.failed);
        expect(count("equity_snapshot WHERE trade_date = '2027-01-04'"), 0);
      });
    });

    group('🆕 R410(미결 518) — 주문번호는 있는데 증권사에 주문이 없고, 저녁 평가까지 하루 빠졌다', () {
      /// 어제(12-30) 평가는 마쳤다 → 01-04 마감 조회에 원주문 행이 없다(UNKNOWN) → 그날 저녁 폰이 꺼져 평가가 빈다.
      Future<void> missed({
        Map<String, int> holdings = const <String, int>{},
      }) async {
        brokers['general']!.cashKrw = Decimal.zero;
        brokers['pension']!
          ..cashKrw = Decimal.fromInt(80000)
          ..fillsError = null
          ..fills.clear()
          ..holdings.clear();
        clock.now = kst(2026, 12, 30, 20, 30);
        final JobRun<Object?> r = await run('equity_snapshot', '2026-12-30');
        expect(r.status, JobStatus.success, reason: '${r.error}');
        brokers['pension']!.holdings.addAll(holdings);
        clock.now = kst(2027, 1, 4, 15, 45);
        await run('kr_order_close', '2027-01-04');
        expect(statuses(), <String>['UNKNOWN']);
      }

      /// [day] 의 주문 잡 셋을 제시각에 돌린다(셋 다 재개 가드를 먼저 지난다).
      Future<void> tradingDay(String day) async {
        for (final (String job, int h, int m) in <(String, int, int)>[
          ('daily_reconcile', 7, 5),
          ('kr_order', 9, 10),
          ('kr_order_close', 15, 45),
        ]) {
          clock.now = kst(2027, 1, int.parse(day.substring(8)), h, m);
          await run(job, day);
        }
      }

      List<String> blocks() => <String>[
        for (final Row r in db.select(
          'SELECT flag_id FROM trading_block WHERE cleared_at IS NULL ORDER BY flag_id',
        ))
          r['flag_id']! as String,
      ];

      test('🔴 증권사에도 산 것이 없으면 스스로 풀린다 — 매매 멈춤이 영영 남지 않는다', () async {
        await missed();
        for (final String day in <String>[
          '2027-01-05',
          '2027-01-06',
          '2027-01-07',
        ]) {
          await tradingDay(day);
        }
        expect(blocks(), isEmpty);
        expect((held(), count('executions')), (0, 0));
      });

      /// 01-05 의 [h]:[m] 에 [job] 하나.
      Future<JobRun<Object?>> at(String job, int h, int m) {
        clock.now = kst(2027, 1, 5, h, m);
        return run(job, '2027-01-05');
      }

      test('07:05 에 한 번 · 09:10 에 두 번째로 없으면 닫는다 — 그날 주문 잡이 바로 돈다', () async {
        await missed();
        await at('daily_reconcile', 7, 5);
        expect(statuses(), <String>['UNKNOWN']);
        expect(blocks(), <String>['RESUME_INCOMPLETE']);
        final JobRun<Object?> open = await at('kr_order', 9, 10);
        expect(open.status, JobStatus.success, reason: '${open.error}');
        expect(statuses(), <String>['REJECTED']);
        expect(blocks(), isEmpty);
        expect(brokers['pension']!.submitCount, 0);
      });

      test('🔴 조회에 늦게 나왔다(실제로 샀다) = 체결 한 번 · 거짓 대사 불일치 0 · 멈춤이 풀린다', () async {
        final List<DailyFillRow> rows = List<DailyFillRow>.of(
          brokers['pension']!.fills['2027-01-04']!,
        );
        await missed(holdings: <String, int>{_symbol: 3});
        brokers['pension']!.fills['2027-01-04'] = rows;
        await at('daily_reconcile', 7, 5);
        expect(statuses(), <String>['FILLED']);
        expect((held(), count('executions')), (3, 1));
        expect(blocks(), isEmpty);
        await at('kr_order', 9, 10);
        await at('kr_order_close', 15, 45);
        expect((held(), count('executions')), (3, 1));
      });

      test('🔴 실제로 샀는데 조회에 끝내 안 나온다 = 닫지 않는다 · 매매 멈춤 · 날마다 알린다', () async {
        await missed(holdings: <String, int>{_symbol: 3});
        // 대사가 어긋남을 다시 확인하려고 쉬는 시간만 0 으로(다른 타이머는 그대로).
        await runZoned(
          () async {
            for (final String day in <String>['2027-01-05', '2027-01-06']) {
              await tradingDay(day);
            }
          },
          zoneSpecification: ZoneSpecification(
            createTimer: (_, ZoneDelegate parent, Zone zone, Duration d, f) =>
                parent.createTimer(
                  zone,
                  d == kReconRecheckDelay ? Duration.zero : d,
                  f,
                ),
          ),
        );
        expect(statuses(), <String>['UNKNOWN']);
        expect(blocks(), contains('RESUME_INCOMPLETE'));
        expect((held(), count('executions')), (0, 0));
        expect(brokers['pension']!.submitCount, 0);
        final Set<Object?> days = <Object?>{
          for (final Row r in db.select(
            'SELECT substr(raised_at, 1, 10) AS d FROM alert_event WHERE code = ?',
            <Object?>[AlertCodes.orderOutcomeUnknown],
          ))
            r['d'],
        };
        expect(days, containsAll(<String>['2027-01-05', '2027-01-06']));
      });
    });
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

    /// [day] 에 B 전략이 [symbol] 을 40만 원어치 사는 계획.
    void plan(String id, String day, {String symbol = _symbol}) => db.execute(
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
                symbol: symbol,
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

    test(
      '🔴 R404 — 저녁까지 모르면 모의도 평가를 쓰지 않는다(현금은 예약만큼 줄고 산 것은 없다) · 다음 날 스스로 돌아온다',
      () async {
        final int bought = await failedClose();
        for (final String day in <String>['2027-01-04', '2027-01-05']) {
          db.execute(
            'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
            "VALUES (?, 'KR', ?, 10000, 10000, 10000, 10000, 10000, 1)",
            <Object?>[day, _symbol],
          );
        }
        clock.now = kst(2027, 1, 4, 20, 30);
        await run('kr_order_close', '2027-01-04');
        final JobRun<Object?> r = await run('equity_snapshot', '2027-01-04');
        expect(r.status, JobStatus.failed);
        expect(count('equity_snapshot'), 0);

        feedBroken = false;
        clock.now = kst(2027, 1, 5, 15, 45);
        await run('kr_order_close', '2027-01-05');
        clock.now = kst(2027, 1, 5, 20, 30);
        final JobRun<Object?> next = await run('equity_snapshot', '2027-01-05');
        expect(next.status, JobStatus.success, reason: '${next.error}');
        final Row row = db.select('SELECT * FROM equity_snapshot').single;
        expect(row['positions_value'], bought * 10000);
        expect(row['total_equity'], closeTo(10000000, 1000));
      },
    );

    test(
      'R404 — 모르는 채로 다음 날 아침이 오면 다른 종목 매수도 하루 손실 한도가 막는다(막는 쪽) · 알고 나면 풀린다',
      () async {
        openSim();
        clock.now = kst(2026, 12, 30, 20, 30);
        final JobRun<Object?> before = await run(
          'equity_snapshot',
          '2026-12-30',
        );
        expect(before.status, JobStatus.success, reason: '${before.error}');
        plan('REBAL-1', '2027-01-04');
        clock.now = kst(2027, 1, 4, 9, 10);
        await run('kr_order', '2027-01-04');
        feedBroken = true;
        clock.now = kst(2027, 1, 4, 20, 30);
        await run('kr_order_close', '2027-01-04');
        expect(
          (await run('equity_snapshot', '2027-01-04')).status,
          JobStatus.failed,
        );

        plan('REBAL-2', '2027-01-05', symbol: '411060');
        clock.now = kst(2027, 1, 5, 9, 10);
        await run('kr_order', '2027-01-05');
        expect(statuses(), <String>['SUBMITTED', 'REJECTED']);
        expect(
          db
              .select(
                "SELECT error_message FROM order_intents WHERE status = 'REJECTED'",
              )
              .single['error_message'],
          startsWith('SAF-403'),
        );

        feedBroken = false;
        plan('REBAL-3', '2027-01-06', symbol: '411060');
        clock.now = kst(2027, 1, 6, 9, 10);
        await run('kr_order', '2027-01-06');
        expect(statuses(), <String>['FILLED', 'REJECTED', 'SUBMITTED']);
        expect(count('trading_block WHERE cleared_at IS NULL'), 0);
      },
    );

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
