// E11p3c-3 주문 잡 실물(설계 13 §8 R101) — 실 SQLite(시드 · 설정 등재 · 모의 개시 · DRY_RUN 커밋) · KIS = 가짜(네트워크 0).

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/engine/account_types.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/ledger_job_runners.dart'
    show judgeMissedSeasonalA;
import 'package:app_operator_android/engine/order_job_runners.dart';
import 'package:broker_gateway/broker_gateway.dart' show KisPrice;
import 'package:core_engine/core_engine.dart'
    show
        AlertSink,
        AccountBroker,
        AmountSizing,
        DailyQuoteFeed,
        InstrumentKind,
        JobRunEntry,
        JobRunStatus,
        Market,
        ModeGuardRejected,
        OperationsConfig,
        OrderTarget,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        PingStatus,
        PriceAdjust,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        ReconReport,
        TaxAccountType,
        TierBCard,
        orderTargetToJson,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart' show FakeOrderBroker;
import 'package:data_sync/data_sync.dart'
    show
        FredClient,
        OfrClient,
        OpsConfigCodes,
        OpsConfigUnavailable,
        SeasonalAJob,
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
        OrderSide,
        MarketDataSource,
        OperatingMode,
        RunMode,
        Saf309Codes,
        SafetyHoldCodes,
        SelfReportBalance,
        SelfReportLine,
        SelfReportPurpose,
        TradeDate;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobCalendars,
        JobOccurrence,
        JobRun,
        JobStatus,
        KrOrderOpenReport,
        jobSpecOf,
        occurrenceOn;

import 'support.dart';

class _DownFeed implements DailyQuoteFeed {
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
  }) async => throw const QuoteFeedDown('시험', attempts: 1);
}

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'general',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'general',
};

/// 🆕 R150 — 운영 설정의 재개 사다리(SPEC 02 §4 `operations.resume`).
final OperationsConfig _ops = OperationsConfig.fromJson(<String, Object?>{
  'resume': <String, Object?>{
    'gap_ladder_trading_days': <int>[2, 5, 10],
    'backup_gap_days': 7,
  },
});

/// 적지 못하는 알림함.
class _BrokenAlerts implements AlertSink {
  @override
  Future<void> emit(String check, Set<String> codes) async =>
      throw StateError('알림함 쓰기 실패(시험)');
}

void main() {
  tearDownAll(deleteTempDirs);
  final JobCalendars cals = calendars();
  final http.Client down = MockClient(
    (http.Request r) async => http.Response('', 503),
  );
  final P0sOpsConfig cfg = P0sOpsConfig.of(
    P0sHumanInputs(aSymbol: '999990', accountByStrategy: _accounts),
  );

  late FakeClock clock;
  late LedgerFiles files;
  late RecordingHeartbeat hb;
  late SqliteJobRunLog log;
  late int pricesAsked;
  KisPrice? price;

  JobParts parts({Future<AccountBroker> Function(String alias)? live}) =>
      JobParts(
        quoteFeed: (RunMode m) async => _DownFeed(),
        priceFetch: (RunMode m) async {
          pricesAsked++;
          return (String code) async =>
              price ?? (throw StateError('현재가 없음(시험)'));
        },
        fred: FredClient(down, sleep: (Duration _) async {}),
        ofr: OfrClient(down, sleep: (Duration _) async {}),
        regimeConfigHash: p0sRegimeConfigHash(),
        liveAccountBroker: live,
      );

  JobContext ctx({
    RunMode mode = RunMode.simInternal,
    OperatingMode operating = OperatingMode.autoTrade,
    bool withOperations = true,
    bool commandsBlocked = false,
    AlertSink? alerts,
    AccountTypesSource accountTypes = registeredAccountTypes,
  }) => JobContext(
    db: files.sim,
    runMode: mode,
    operatingMode: operating,
    execPolicy: ExecPolicy.execute,
    calendars: cals,
    heartbeat: hb,
    alerts: alerts ?? SqliteAlertSink(files.sim, clock: clock),
    runLog: log,
    clock: clock,
    operations: withOperations ? _ops : null,
    commandsBlocked: commandsBlocked,
    accountTypes: accountTypes,
  );

  /// 설정 등재 + 모의 개시(1,000만 원) + DRY_RUN 커밋(simInternal × 자동 매매 × 집행).
  void openSim() {
    final String hash = SqliteConfigVersionStore(
      files.sim,
      clock: clock,
    ).register(cfg.content());
    final SqliteOnboardingStore s = SqliteOnboardingStore(
      files.sim,
      clock: clock,
    );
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

  setUp(() {
    clock = FakeClock(kst(2026, 12, 21, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    importSeedBundle(files.sim, <String, List<int>>{
      for (final SeedFile f in kSeedFiles)
        f.fileName: File('../../packages/data_sync/assets/seed/${f.fileName}')
            .readAsBytesSync(),
    }, importedAt: '2026-12-21T00:00:00.000Z');
    hb = RecordingHeartbeat();
    log = SqliteJobRunLog(files.sim);
    pricesAsked = 0;
    price = null;
  });
  tearDown(() => files.close());

  JobOccurrence occ(String job, String fireDay) =>
      occurrenceOn(jobSpecOf(job), TradeDate(fireDay), cals);

  Future<JobRun<Object?>> run(
    String job,
    String fireDay, {
    JobContext? c,
    JobParts? p,
  }) => composeJobRunners(c ?? ctx(), parts: p ?? parts())[job]!(
    occ(job, fireDay),
  );

  /// 12월 월말(12-30 · 12-31 = KRX 휴장) 계획 · 집행 첫날 2027-01-04 — B 전략 매수 40만 원 하나.
  /// 월말 본체가 쓰는 꼴 그대로. 집행 첫날은 월초 3거래일 유예 안이라 SAF-410(전월 계층 B 판정)을 아직 묻지 않는다.
  void seedPlan(String symbol) {
    final Map<String, Object?> outputs = <String, Object?>{
      'execution_day': '2027-01-04',
      'decision_id': 'MONTH-END-2026-12-30',
      'targets': <Object?>[
        orderTargetToJson(
          OrderTarget(
            logicalDecisionId: 'B-REBAL-2026-12-30',
            strategyId: P0sStrategyIds.sleeveB,
            symbol: symbol,
            side: OrderSide.buy,
            sizing: AmountSizing(Decimal.parse('400000')),
            instrument: InstrumentKind.etf,
          ),
        ),
      ],
    };
    files.sim.execute(
      'INSERT INTO plan_snapshot (plan_id, kind, computed_at, as_of_trade_date, expires_at, '
      "inputs, outputs, config_hash) VALUES (?, 'REBALANCE', ?, ?, ?, '{}', ?, ?)",
      <Object?>[
        'REBAL-2026-12-30',
        '2027-01-03T23:00:00.000Z',
        '2026-12-30',
        '2027-01-31',
        jsonEncode(outputs),
        cfg.configHash,
      ],
    );
  }

  int brokerOrders() =>
      files.sim.select('SELECT COUNT(*) AS n FROM broker_orders').first['n']
          as int;

  test('🔴 daily_reconcile = 가상 체결 브로커 · 원장 대사 성공 · 체크 이름 = 모드 2축', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 7, 10);
    final JobRun<Object?> r = await run('daily_reconcile', '2026-12-22');
    expect(r.status, JobStatus.success, reason: '${r.error}');
    expect(r.report, isA<ReconReport>());
    expect(r.check, 'sim-auto-daily_reconcile');
    expect(
      log.entriesOf('daily_reconcile').single.status,
      JobRunStatus.success,
    );
    expect(pricesAsked, 0);
  });

  test('🔴 kr_order = 계획 없음 → 주문 0 · 성공 · 낼 주문이 없으면 KIS 현재가를 묻지 않는다', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 9, 15);
    final JobRun<Object?> r = await run('kr_order', '2026-12-22');
    expect(r.status, JobStatus.success, reason: '${r.error}');
    expect(brokerOrders(), 0);
    expect(pricesAsked, 0);
    expect(log.entriesOf('kr_order').single.status, JobRunStatus.success);
    // 본체가 잡 규약을 감싼다 — 핑 시작 · 성공 한 쌍(두 번 감싸지 않는다).
    expect(hb.pings.map((Ping p) => p.status), <PingStatus>[
      PingStatus.start,
      PingStatus.success,
    ]);
  });

  test(
    '🔴 계획이 있으면 = 초안(KIS 현재가 · 기준가) → 한도 → 가상 체결 브로커에 지정가 접수(연금 계좌)',
    () async {
      openSim();
      final String b = cfg.krSymbols.firstWhere((String s) => s != cfg.aSymbol);
      seedPlan(b);
      price = KisPrice(
        price: 10000,
        basePrice: Decimal.parse('10000'),
        tickSize: Decimal.parse('5'),
        upperLimit: Decimal.parse('13000'),
        lowerLimit: Decimal.parse('7000'),
        halted: false,
      );
      clock.now = kst(2027, 1, 4, 9, 15);
      final JobRun<Object?> r = await run('kr_order', '2027-01-04');
      expect(r.status, JobStatus.success, reason: '${r.error}');
      expect(pricesAsked, 1);
      final List<Map<String, Object?>> rows = <Map<String, Object?>>[
        for (final row in files.sim.select(
          'SELECT b.broker_order_no, i.account, i.symbol, i.side, i.order_type '
          'FROM broker_orders b JOIN order_intents i ON i.intent_id = b.intent_id',
        ))
          <String, Object?>{for (final String k in row.keys) k: row[k]},
      ];
      expect(
        rows,
        hasLength(1),
        reason: '$rows · ${(r.report! as KrOrderOpenReport).batch?.outcomes}',
      );
      expect(rows.single['account'], 'pension');
      expect(rows.single['symbol'], b);
      expect('${rows.single['broker_order_no']}', contains('SIM'));
    },
  );

  test('🔴 R504(미결 624) — 계절 셈이 깨져도 그날의 월말 주문은 나가고, 빠진 몫은 알린다', () async {
    openSim();
    final String b = cfg.krSymbols.firstWhere((String s) => s != cfg.aSymbol);
    seedPlan(b);
    // 목표 주수가 숫자가 아니다 = 셀 수 없다.
    files.sim.execute(
      'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, weights_before, '
      "weights_after, config_hash, created_at) VALUES ('E', '2026-12-30', 'SIM_INTERNAL', 'SEASONAL', "
      "'SEAS-A-IN-2027-01-04', ?, '[]', '[]', 'c', 'x')",
      <Object?>[
        jsonEncode(<String, Object?>{
          'outcome': 'enter',
          'anchor': '2027-01-04',
          'execution_days': <String>['2026-12-29', '2026-12-30', '2027-01-04'],
          'a_symbol': cfg.aSymbol,
          'side': 'BUY',
          'target_shares': 'x',
          'liquidate_pot': false,
        }),
      ],
    );
    price = KisPrice(
      price: 10000,
      basePrice: Decimal.parse('10000'),
      tickSize: Decimal.parse('5'),
      upperLimit: Decimal.parse('13000'),
      lowerLimit: Decimal.parse('7000'),
      halted: false,
    );
    clock.now = kst(2027, 1, 4, 9, 15);
    final JobRun<Object?> r = await run('kr_order', '2027-01-04');
    expect(r.status, JobStatus.success, reason: '${r.error}');
    expect(
      files.sim
          .select('SELECT symbol FROM order_intents')
          .map((row) => row['symbol']),
      <String>[b],
    );
    expect(brokerOrders(), 1);
    final List<Object?> told = files.sim
        .select(
          "SELECT source FROM alert_event WHERE code = '${AlertCodes.plannedOrdersMissed}'",
        )
        .map((row) => row['source'])
        .toList();
    expect(told, hasLength(1));
  });

  test(
    '🔴 잡 앞 재개 가드(R77) — 마지막 성공 스냅숏 뒤 갭이 있으면 kr_order 가 재개 회차를 먼저 연다',
    () async {
      openSim();
      // 마지막 성공 equity_snapshot = 12-14 → 12-22 까지 갭(거래일) > 0.
      await log.record(
        JobRunEntry(
          rid: 'rid-snap-1214',
          checkName: 'sim-auto-equity_snapshot',
          sessionDay: const TradeDate('2026-12-14'),
          startedAtUtc: DateTime.utc(2026, 12, 14, 11, 30),
          finishedAtUtc: DateTime.utc(2026, 12, 14, 11, 31),
          status: JobRunStatus.success,
        ),
      );
      int resumeRuns() =>
          files.sim.select('SELECT COUNT(*) AS n FROM resume_run').first['n']
              as int;
      List<String> alerts() => files.sim
          .select('SELECT source, code, level FROM alert_event ORDER BY code')
          .map((Row r) => r.values.join(' '))
          .toList();
      expect(resumeRuns(), 0);
      clock.now = kst(2026, 12, 22, 9, 15);
      await run('kr_order', '2026-12-22');
      expect(resumeRuns(), 1);
      // 🆕 R383(미결 483 ⓑ) — 회차가 만든 묶음 알림이 알림함에 남는다(낸 곳 = RESUME · 잡 이름 아님).
      expect(alerts(), <String>[
        'RESUME RESUME_COMPLETED P1',
        'RESUME RESUME_DATA_GAP P2',
      ]);
    },
  );

  test(
    '🔴 R383 — 재개 알림을 적지 못하면 그 주문 잡은 실패(본체 알림과 같은 규칙) · 본체는 돌지 않는다',
    () async {
      openSim();
      // 마지막 성공 equity_snapshot = 12-14 → 재개 회차가 열린다.
      await log.record(
        JobRunEntry(
          rid: 'rid-snap-1214',
          checkName: 'sim-auto-equity_snapshot',
          sessionDay: const TradeDate('2026-12-14'),
          startedAtUtc: DateTime.utc(2026, 12, 14, 11, 30),
          finishedAtUtc: DateTime.utc(2026, 12, 14, 11, 31),
          status: JobRunStatus.success,
        ),
      );
      clock.now = kst(2026, 12, 22, 9, 15);
      final JobRun<Object?> r = await run(
        'kr_order',
        '2026-12-22',
        c: ctx(alerts: _BrokenAlerts()),
      );
      expect(r.status, JobStatus.failed);
      expect('${r.error}', contains('알림함 쓰기 실패(시험)'));
      expect(r.report, isNull);
      expect(log.entriesOf('kr_order').single.status, JobRunStatus.failed);
    },
  );

  test('🔴 R383 — 재개할 것이 없으면 재개 알림도 없다', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 9, 15);
    final JobRun<Object?> r = await run('kr_order', '2026-12-22');
    expect(r.status, JobStatus.success, reason: '${r.error}');
    expect(
      files.sim.select("SELECT 1 FROM alert_event WHERE source = 'RESUME'"),
      isEmpty,
    );
  });

  group('🔴 R424(미결 513) — 놓친 계절 판정을 주문 잡의 재개가 다시 본다', () {
    /// 판정 전날까지 돌던 원장(계절 판정만 놓침).
    Future<void> missed() async {
      openSim();
      await log.record(
        JobRunEntry(
          rid: 'rid-snap-1026',
          checkName: 'sim-auto-equity_snapshot',
          sessionDay: const TradeDate('2027-10-26'),
          startedAtUtc: DateTime.utc(2027, 10, 26, 11, 30),
          finishedAtUtc: DateTime.utc(2027, 10, 26, 11, 31),
          status: JobRunStatus.success,
        ),
      );
    }

    List<String> said() => <String>[
      for (final Row r in files.sim.select(
        "SELECT source, code, level FROM alert_event WHERE source LIKE '%seasonal_a' ORDER BY code",
      ))
        r.values.join(' '),
    ];

    test('시세가 아직 없으면 = 시세 알림(계절 판정의 이름) · 그 회차의 주문은 막지 않는다', () async {
      await missed();
      clock.now = kst(2027, 10, 27, 9, 15);
      final JobRun<Object?> r = await run('kr_order', '2027-10-27');
      expect(r.status, JobStatus.success, reason: '${r.error}');
      expect(said(), <String>['sim-auto-seasonal_a DATA_SOURCE_DOWN P1']);
    });

    test('다른 까닭의 실패 = «제때 실행되지 않았다» · 던지지 않는다(그 회차의 주문을 막지 않는다)', () async {
      await missed();
      clock.now = kst(2027, 10, 27, 9, 15);
      await judgeMissedSeasonalA(
        ctx(),
        SeasonalAJob(
          files.sim,
          mode: RunMode.simInternal,
          kr: cals.kr,
          clock: clock,
          cash: <String, FakeOrderBroker>{'general': FakeOrderBroker()},
          holdings: () async => throw StateError('보유 조회 실패(시험)'),
          aSymbol: cfg.aSymbol,
          configHash: cfg.configHash,
        ),
        const TradeDate('2027-10-27'),
        ordering: true,
      );
      expect(said(), <String>['sim-auto-seasonal_a WATCHDOG_LATE P1']);
    });

    test('판정 날 아침의 대사(07:05) · 15:45 마감은 보지 않는다', () async {
      await missed();
      clock.now = kst(2027, 10, 27, 7, 10);
      await run('daily_reconcile', '2027-10-27');
      clock.now = kst(2027, 10, 27, 15, 50);
      await run('kr_order_close', '2027-10-27');
      expect(said(), isEmpty);
      // 둘째 날 마감도 같다(그날 주문은 이미 지났다).
      clock.now = kst(2027, 10, 28, 15, 50);
      await run('kr_order_close', '2027-10-28');
      expect(said(), isEmpty);
    });

    test('다음 날 아침의 대사(07:05)가 본다', () async {
      await missed();
      clock.now = kst(2027, 10, 28, 7, 10);
      await run('daily_reconcile', '2027-10-28');
      expect(said(), <String>['sim-auto-seasonal_a DATA_SOURCE_DOWN P1']);
    });
  });

  test('kr_order_close = 마감 확인 성공', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 15, 50);
    final JobRun<Object?> r = await run('kr_order_close', '2026-12-22');
    expect(r.status, JobStatus.success, reason: '${r.error}');
    expect(log.entriesOf('kr_order_close').single.status, JobRunStatus.success);
  });

  test('🆕 E11m-a(R274 A5) — 뷰어 명령 확인 못 함 = kr_order · kr_order_close 실패(기록 · 주문 0 · 현재가 0) · daily_reconcile 그대로 · 풀리면 다시 돈다', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 7, 10);
    final JobRun<Object?> recon = await run(
      'daily_reconcile',
      '2026-12-22',
      c: ctx(commandsBlocked: true),
    );
    expect(recon.status, JobStatus.success, reason: '${recon.error}');
    clock.now = kst(2026, 12, 22, 9, 15);
    final JobRun<Object?> r = await run(
      'kr_order',
      '2026-12-22',
      c: ctx(commandsBlocked: true),
    );
    expect(r.status, JobStatus.failed);
    expect(r.error, isA<OrderJobCommandsUnconfirmed>());
    expect((r.error! as OrderJobCommandsUnconfirmed).job, 'kr_order');
    // 🆕 R454 — 텔레그램에 그대로 실리는 글.
    expect(
      hb.pings.last.note,
      '[12월 22일 09:15] 작업이 실패했습니다.\n이유: 뷰어에서 보낸 명령이 있는지 확인하지 못했습니다.',
    );
    expect(log.entriesOf('kr_order').single.status, JobRunStatus.failed);
    expect((brokerOrders(), pricesAsked), (0, 0));
    expect(hb.pings.last.status, PingStatus.fail);
    final JobRun<Object?> again = await run('kr_order', '2026-12-22');
    expect(again.status, JobStatus.success, reason: '${again.error}');
    clock.now = kst(2026, 12, 22, 15, 50);
    final JobRun<Object?> close = await run(
      'kr_order_close',
      '2026-12-22',
      c: ctx(commandsBlocked: true),
    );
    expect(close.error, isA<OrderJobCommandsUnconfirmed>());
    expect(kCommandGatedOrderJobs, <String>{'kr_order', 'kr_order_close'});
  });

  test('🔴 R471(I2-N1) — 조립하는 사이 자정이 지나도 마감 확인은 그 회차의 날로 적힌다', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 23, 58);
    final JobRun<Object?> r = await run(
      'kr_order_close',
      '2026-12-22',
      c: ctx(
        accountTypes: () async {
          clock.now = kst(2026, 12, 23, 0, 0);
          return registeredAccountTypes();
        },
      ),
    );
    expect(r.status, JobStatus.success, reason: '${r.error}');
    expect(
      log.entriesOf('kr_order_close').single.sessionDay,
      const TradeDate('2026-12-22'),
    );
  });

  test('🔴 회차 세션일 ≠ 오늘 = 돌리지 않고 그 회차 실패(지난 날 주문을 오늘 내지 않는다)', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 9, 15);
    final JobRun<Object?> r = await run('kr_order', '2026-12-21');
    expect(r.status, JobStatus.failed);
    expect(r.error, isA<OrderJobNotToday>());
    expect(
      log.entriesOf('kr_order').single.sessionDay,
      const TradeDate('2026-12-21'),
    );
    expect(brokerOrders(), 0);
  });

  test('🔴 투자 안내 — 모의는 돈다(🆕 R493) · 실계좌 안내는 안내 받는 쪽이 아직 없다 → 미조립', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 9, 15);
    final JobRun<Object?> sim = await run(
      'kr_order',
      '2026-12-22',
      c: ctx(operating: OperatingMode.advisory),
    );
    expect(sim.status, JobStatus.success, reason: '${sim.error}');
    expect(brokerOrders(), 0);
    final JobRun<Object?> r = await run(
      'kr_order',
      '2026-12-22',
      c: ctx(mode: RunMode.live, operating: OperatingMode.advisory),
    );
    expect('${r.error}', 'UNASSEMBLED kr_order: advice_sink');
  });

  test('🔴 simBroker = KIS 계좌 · 원격 리스가 아직 없다 → 미조립', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 7, 10);
    final JobRun<Object?> r = await run(
      'daily_reconcile',
      '2026-12-22',
      c: ctx(mode: RunMode.simBroker),
    );
    expect('${r.error}', 'UNASSEMBLED daily_reconcile: cash_broker_SIM_BROKER');
  });

  group('🆕 R207 실전 개시 — live 주문 잡 = 계좌마다 KIS 브로커 · 실키 사실 = 원장 키 검증 기록', () {
    late List<String> made;
    late Database live;

    JobParts liveParts() => parts(
      live: (String alias) async {
        made.add(alias);
        return FakeOrderBroker();
      },
    );

    // 🆕 리뷰 3차 A-1(R265) — 실전 잡 = 실전 원장(커밋의 live 몫: 모드 행 · 실전 개시 판 · 키 검증 기록) · dryRun.
    //    (옛 시험은 모의 원장을 실전 모드로 돌려 «모의 개시 판»을 빌렸다 — 실물 커밋 → 잡 = `operator_handover_test` A-1.)
    JobContext liveCtx({
      Future<Map<String, TaxAccountType>> Function()? accountTypes,
    }) => JobContext(
      db: live,
      runMode: RunMode.live,
      operatingMode: OperatingMode.autoTrade,
      execPolicy: ExecPolicy.dryRun,
      calendars: cals,
      heartbeat: hb,
      alerts: SqliteAlertSink(live, clock: clock),
      runLog: SqliteJobRunLog(live),
      clock: clock,
      operations: _ops,
      accountTypes:
          accountTypes ??
          () async => const <String, TaxAccountType>{
            'general': TaxAccountType.isa,
            'pension': TaxAccountType.pensionSavings,
          },
    );

    void verify(String kind, String ref) =>
        SqliteCredentialRegistry(live, clock: clock).recordVerification(
          alias: ref.replaceAll('.', '_'),
          kind: kind,
          keystoreRef: ref,
          passed: true,
        );

    setUp(() {
      made = <String>[];
      live = writeLiveMode(Directory(files.directory), clock);
      writeLiveOpening(live, clock, cfg);
    });
    tearDown(() => live.close());

    test('🔴 실전 계좌 브로커 자리가 없으면 = 미조립(조용히 다른 길로 돌지 않는다)', () async {
      clock.now = kst(2026, 12, 22, 7, 10);
      final JobRun<Object?> r = await run(
        'daily_reconcile',
        '2026-12-22',
        c: liveCtx(),
      );
      expect(
        r.error.toString(),
        'UNASSEMBLED daily_reconcile: cash_broker_LIVE',
      );
    });

    test('🔴 키 검증 기록 없음(🔵 R387 위탁 · ISA 만 = 연금저축 없음) = LIVE_AWAITING_KEYS 로 막힌다 · 실전 브로커 0', () async {
      verify('KIS_LIVE', 'kis.live');
      verify('KIS_ISA', 'kis.isa');
      clock.now = kst(2026, 12, 22, 7, 10);
      final JobRun<Object?> r = await run(
        'daily_reconcile',
        '2026-12-22',
        c: liveCtx(),
        p: liveParts(),
      );
      expect(r.status, JobStatus.failed);
      expect(r.error, isA<ModeGuardRejected>());
      expect(r.error.toString(), contains(SafetyHoldCodes.liveAwaitingKeys));
      expect(made, isEmpty);
    });

    test('🔴 실전 세트 셋 다 검증 = 가드 통과 → 계좌 별칭마다 실전 브로커(처음 쓸 때 · 한 번)', () async {
      verify('KIS_LIVE', 'kis.live');
      verify('KIS_ISA', 'kis.isa');
      verify('KIS_PENSION', 'kis.pension');
      clock.now = kst(2026, 12, 22, 7, 10);
      final JobRun<Object?> r = await run(
        'daily_reconcile',
        '2026-12-22',
        c: liveCtx(),
        p: liveParts(),
      );
      expect(r.status, JobStatus.success, reason: '${r.error}');
      expect(made.toSet(), <String>{'general', 'pension'});
      expect(made, hasLength(2));
    });

    test('🆕 R478(미결 619) — 아침 대사가 읽은 계좌별 예수금을 그날 주문 잡이 받는다', () async {
      verify('KIS_LIVE', 'kis.live');
      verify('KIS_ISA', 'kis.isa');
      verify('KIS_PENSION', 'kis.pension');
      const TradeDate day = TradeDate('2026-12-22');
      final JobParts p = parts(
        live: (String alias) async => FakeOrderBroker(
          cashKrw: Decimal.fromInt(alias == 'general' ? 1300000 : 700000),
        ),
      );
      Map<String, Decimal> known() => orderJobsOf(
        liveCtx(),
        p,
        'kr_order',
        accountTypes: const <String, TaxAccountType>{},
      ).openingCash!(day);
      clock.now = kst(2026, 12, 22, 7, 10);
      expect(known(), isEmpty);
      await run('daily_reconcile', '2026-12-22', c: liveCtx(), p: p);
      expect(known(), <String, Decimal>{
        'general': Decimal.fromInt(1300000),
        'pension': Decimal.fromInt(700000),
      });
    });

    group('🆕 R342 SAF-309 POT 계좌(01 §8 미결 304)', () {
      setUp(() {
        verify('KIS_LIVE', 'kis.live');
        verify('KIS_ISA', 'kis.isa');
        verify('KIS_PENSION', 'kis.pension');
      });

      Future<JobRun<Object?>> at(
        String job,
        int h,
        int m, {
        Future<Map<String, TaxAccountType>> Function()? types,
      }) {
        clock.now = kst(2026, 12, 22, h, m);
        return run(
          job,
          '2026-12-22',
          c: liveCtx(accountTypes: types),
          p: liveParts(),
        );
      }

      test('회차 문맥 기본 원천 = 실물 자산(엔진이 따로 넣지 않아도 막이가 꺼지지 않는다)', () {
        expect(identical(ctx().accountTypes, registeredAccountTypes), isTrue);
      });

      test('정상 설정(POT 계좌 = 절세계좌) = 실전 세 잡 그대로 성공', () async {
        for (final (String job, int h, int m) in <(String, int, int)>[
          ('daily_reconcile', 7, 10),
          ('kr_order', 9, 15),
          ('kr_order_close', 15, 50),
        ]) {
          final JobRun<Object?> r = await at(job, h, m);
          expect(r.status, JobStatus.success, reason: '$job ${r.error}');
        }
      });

      for (final (
            String name,
            Future<Map<String, TaxAccountType>> Function() types,
            String code,
          )
          in <(String, Future<Map<String, TaxAccountType>> Function(), String)>[
            (
              '과세 계좌',
              () async => const <String, TaxAccountType>{
                'general': TaxAccountType.taxable,
                'pension': TaxAccountType.pensionSavings,
                'isa': TaxAccountType.isa,
              },
              Saf309Codes.denyTaxableAccount,
            ),
            (
              '유형 없음(목록에 그 별칭이 없다)',
              () async => const <String, TaxAccountType>{
                'isa': TaxAccountType.isa,
              },
              Saf309Codes.denyUnverifiedFailClosed,
            ),
            (
              '자산 읽기 실패(예외)',
              () async => throw const FormatException('꼴 틀림'),
              Saf309Codes.denyUnverifiedFailClosed,
            ),
            (
              '자산 읽기 실패(Error)',
              () => throw StateError('자산 없음'),
              Saf309Codes.denyUnverifiedFailClosed,
            ),
          ]) {
        test('🔴 실전 · $name = kr_order 만 막힘 · 대사 · 마감 확인은 돈다', () async {
          final JobRun<Object?> recon = await at(
            'daily_reconcile',
            7,
            10,
            types: types,
          );
          expect(recon.status, JobStatus.success, reason: '${recon.error}');
          made.clear();
          final JobRun<Object?> order = await at(
            'kr_order',
            9,
            15,
            types: types,
          );
          expect(order.status, JobStatus.failed);
          expect(order.error, isA<ModeGuardRejected>());
          expect((order.error! as ModeGuardRejected).code, code);
          expect(made, isEmpty);
          expect(hb.pings.last.status, PingStatus.fail);
          expect(
            live.select('SELECT COUNT(*) AS n FROM order_intents').first['n'],
            0,
          );
          final JobRun<Object?> close = await at(
            'kr_order_close',
            15,
            50,
            types: types,
          );
          expect(close.status, JobStatus.success, reason: '${close.error}');
        });
      }
    });

    test('🆕 리뷰 3차 A-1(R265) — 실전 모드 잡은 실전 개시 판만 — 모의 원장(모의 개시 판만)을 실전 모드로 = 개시 없음 · 회차 실패', () async {
      openSim();
      clock.now = kst(2026, 12, 22, 7, 10);
      final JobRun<Object?> r = await run(
        'daily_reconcile',
        '2026-12-22',
        c: ctx(mode: RunMode.live),
        p: liveParts(),
      );
      expect(r.status, JobStatus.failed);
      expect(
        r.error,
        isA<OpsConfigUnavailable>().having(
          (OpsConfigUnavailable u) => u.code,
          'code',
          OpsConfigCodes.noOpening,
        ),
      );
      expect(made, isEmpty);
    });
  });

  test('🔴 운영 설정(재개 사다리) 없음 = 미조립 — core 기본값으로 조용히 돌지 않는다', () async {
    openSim();
    clock.now = kst(2026, 12, 22, 9, 15);
    final JobRun<Object?> r = await run(
      'kr_order',
      '2026-12-22',
      c: ctx(withOperations: false),
    );
    expect('${r.error}', 'UNASSEMBLED kr_order: operations.resume');
    expect(log.entriesOf('kr_order').single.status, JobRunStatus.failed);
  });

  test('모의 개시 전 = 설정 없음 → 회차 실패(기록 남김)', () async {
    clock.now = kst(2026, 12, 22, 7, 10);
    final JobRun<Object?> r = await run('daily_reconcile', '2026-12-22');
    expect(r.error, isA<OpsConfigUnavailable>());
    expect(log.entriesOf('daily_reconcile').single.status, JobRunStatus.failed);
  });
}
