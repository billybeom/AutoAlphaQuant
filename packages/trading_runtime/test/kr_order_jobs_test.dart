// 잡 규약 · 주문 잡(설계 13 §8 R42 S3~S10 · 01 §10 · 00_SPEC 잡 표 v2.38 · 04 §4-2 · §3-5 · §5-2).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

Decimal _d(String s) => Decimal.parse(s);

const TradeDate _d1 = TradeDate('2026-11-04'); // 수
const TradeDate _d2 = TradeDate('2026-11-05'); // 목
const TradeDate _sat = TradeDate('2026-11-07');

/// [day] 의 KST 시각(UTC 값).
DateTime _kst(TradeDate day, int h, int m) =>
    DateTime.parse('${day.yyyyMmDd}T00:00:00Z')
        .add(Duration(hours: h - 9, minutes: m));

final LimitConfig _limits = LimitConfig(
  maxNotionalPct: 0.05,
  riskBudgetPct: 0.0035,
  satelliteMaxPositions: 8,
  satelliteMaxPerSector: 3,
  maxRiskExposure: 0.85,
  maxLeverage: 1.0,
  maxPositions: 30,
  maxOrdersPerDay: 60,
  maxOrderValueKrw: _d('20000000'),
  maxDailyLossPct: 0.03,
  orderTypeWhitelist: const <String>{OrderTypes.limit, OrderTypes.market},
);

final LimitState _ok = LimitState(
  totalEquity: _d('100000000'),
  ordersToday: null,
  riskExposureAfter: 0.5,
  leverageAfter: 0.9,
  positionsAfter: 5,
  satellitePositionsAfter: null,
  satelliteSectorCountAfter: null,
  satelliteAllocation: null,
  satelliteExposure: null,
  satelliteDeployedBefore: null,
  dailyPnlPct: 0,
  fxRateUsdKrw: null,
  strategyRegistered: null,
  tradingBlocked: null,
  journalMissing: null,
  tierBUnjudged: null,
);

final DraftQuote _quote = DraftQuote(
  previousClose: _d('173315'),
  tickSize: _d('5'),
  upperLimit: _d('225305'),
  lowerLimit: _d('121325'),
);

/// 🆕 R342 — 발주자 등록 목록(정상 — 이 시험의 POT = `pension` · 계좌 하나로 대사가 그대로 돈다).
const Map<String, TaxAccountType> _types = <String, TaxAccountType>{
  'isa': TaxAccountType.isa,
  'pension': TaxAccountType.pensionSavings,
  'general': TaxAccountType.taxable,
};

KrOrderConfig _config({
  RunMode run = RunMode.live,
  OperatingMode op = OperatingMode.autoTrade,
  ExecPolicy exec = ExecPolicy.execute,
  String? potAlias = 'pension',
  Map<String, TaxAccountType> types = _types,
}) => KrOrderConfig(
  runMode: run,
  operatingMode: op,
  execPolicy: exec,
  draft: DraftConfig(
    limitOffsetPct: 0.005,
    buyCostRate: 0.00015,
    accountByStrategy: <String, String>{
      P0sStrategyIds.sleeveB: 'pension',
      P0sStrategyIds.pot: ?potAlias,
    },
  ),
  limits: _limits,
  buyCostRate: 0.00015,
  configHash: 'cfg-test',
  fillCosts: const FillCostRates(commissionRate: 0.00015, sellTaxRate: 0),
  accountTypes: types,
  instruments: const <String, InstrumentKind>{'133690': InstrumentKind.etf},
);

OrderTarget _target(int shares) => OrderTarget(
  logicalDecisionId: 'B-SMA-2026-10-30',
  strategyId: P0sStrategyIds.sleeveB,
  symbol: '133690',
  side: OrderSide.buy,
  sizing: ShareSizing(shares),
  instrument: InstrumentKind.etf,
);

/// 🆕 R342 — POT 종목(다른 전략과 겹치지 않는다).
const String _potSym = '069500';

/// 🆕 R342 — POT 목표 하나.
OrderTarget _potTarget({OrderSide side = OrderSide.buy}) => OrderTarget(
  logicalDecisionId: 'POT-SMA-2026-10-30',
  strategyId: P0sStrategyIds.pot,
  symbol: _potSym,
  side: side,
  sizing: const ShareSizing(3),
  instrument: InstrumentKind.etf,
);

DailyFillRow _row(
  TradeDate day, {
  required int qty,
  required int cum,
  String odno = '0000000001',
  Decimal? price,
}) => DailyFillRow(
  orderDate: day,
  odno: odno,
  isCancelRow: false,
  symbol: '133690',
  side: OrderSide.buy,
  orderQty: qty,
  orderPrice: price ?? _d('174185'),
  orderTime: '091005',
  cumFilledQty: cum,
  cumFilledAmount: Decimal.fromInt(174185 * cum),
  remainingQty: qty - cum,
);

/// 🆕 R435 — 접수한 주문을 체결조회에 «미체결»로 올리는 증권사(매도 값은 체결돼야 예수금에 든다 — 실전 D+2 예수금 꼴).
class _SellingBroker extends FakeOrderBroker {
  _SellingBroker({
    required TradeDate day,
    required Decimal cash,
    required this.sold,
    required this.soldAt,
  }) : super(orderDate: day, cashKrw: cash);

  /// [soldAt] 번째 체결조회 때 팔려 있는 수량(그 앞은 0).
  final int sold;
  final int soldAt;

  /// 🆕 R478 — 판 돈이 예수금에 아직 안 보인다([pay] 를 부르면 보인다).
  bool cashLags = false;
  Decimal _late = Decimal.zero;

  void pay() {
    cashKrw += _late;
    _late = Decimal.zero;
  }

  List<DailyFillRow> get _rows =>
      fills[orderDate.yyyyMmDd] ??= <DailyFillRow>[];

  /// 🆕 R478 — 이 번째 체결조회만 실패한다(0 = 없음).
  int failRead = 0;

  @override
  Future<List<DailyFillRow>> dailyFills(TradeDate day) async {
    if (day == orderDate && sold > 0 && fillReads + 1 == soldAt) {
      fillSells(sold);
    }
    final int read = fillReads + 1;
    final List<DailyFillRow> rows = await super.dailyFills(day);
    if (read == failRead) throw StateError('조회 실패');
    return rows;
  }

  @override
  Future<BrokerSubmitResult> submit(BrokerOrderRequest r) async {
    final BrokerSubmitResult out = await super.submit(r);
    if (out is BrokerAccepted) {
      _rows.add(_of(out.odno, r.symbol, r.side, r.quantity, 0, r.limitPrice!));
    }
    return out;
  }

  DailyFillRow _of(
    String odno,
    String symbol,
    OrderSide side,
    int qty,
    int cum,
    Decimal price,
  ) => DailyFillRow(
    orderDate: orderDate,
    odno: odno,
    isCancelRow: false,
    symbol: symbol,
    side: side,
    orderQty: qty,
    orderPrice: price,
    orderTime: '091005',
    cumFilledQty: cum,
    cumFilledAmount: price * Decimal.fromInt(cum),
    remainingQty: qty - cum,
  );

  void _fill(OrderSide side, int Function(DailyFillRow r) cumOf) {
    final List<DailyFillRow> rows = _rows;
    for (int i = 0; i < rows.length; i++) {
      final DailyFillRow r = rows[i];
      if (r.side != side) continue;
      final int more = cumOf(r) - r.cumFilledQty;
      if (more <= 0) continue;
      final Decimal money = r.orderPrice! * Decimal.fromInt(more);
      rows[i] = _of(
        r.odno,
        r.symbol,
        side,
        r.orderQty,
        r.cumFilledQty + more,
        r.orderPrice!,
      );
      if (side == OrderSide.sell && cashLags) {
        _late += money;
      } else {
        cashKrw += side == OrderSide.sell ? money : -money;
      }
      holdings[r.symbol] =
          (holdings[r.symbol] ?? 0) + (side == OrderSide.sell ? -more : more);
    }
  }

  void fillSells(int cum) =>
      _fill(OrderSide.sell, (DailyFillRow r) => cum.clamp(0, r.orderQty));

  void fillBuys() => _fill(OrderSide.buy, (DailyFillRow r) => r.orderQty);

  /// 🆕 R452 사람이 증권사 앱에서 안 팔린 매도를 취소한다.
  void cancelSells() {
    final List<DailyFillRow> rows = _rows;
    for (int i = 0; i < rows.length; i++) {
      final DailyFillRow r = rows[i];
      if (r.side != OrderSide.sell || r.remainingQty == 0) continue;
      rows[i] = DailyFillRow(
        orderDate: orderDate,
        odno: r.odno,
        isCancelRow: false,
        symbol: r.symbol,
        side: r.side,
        orderQty: r.orderQty,
        orderPrice: r.orderPrice,
        orderTime: r.orderTime,
        cumFilledQty: r.cumFilledQty,
        cumFilledAmount: r.cumFilledAmount,
        remainingQty: 0,
        cancelConfirmedQty: r.remainingQty,
      );
    }
  }
}

class _Targets implements TargetSource {
  final Map<String, List<OrderTarget>> byDay = <String, List<OrderTarget>>{};
  Error? error;

  @override
  Future<List<OrderTarget>> targetsFor(TradeDate today) async {
    final Error? e = error;
    if (e != null) throw e;
    return byDay[today.yyyyMmDd] ?? const <OrderTarget>[];
  }
}

class _Quotes implements DraftQuoteSource {
  final List<Set<String>> asked = <Set<String>>[];

  /// 🆕 R452 — 시세의 칸이 비는 종목.
  final Set<String> empty = <String>{};

  @override
  Future<Map<String, DraftQuote>> quotesFor(Set<String> symbols) async {
    asked.add(symbols);
    return <String, DraftQuote>{
      for (final String s in symbols)
        if (!empty.contains(s)) s: _quote,
    };
  }
}

class _Beat implements JobHeartbeat {
  final List<(String, PingStatus, String?)> pings =
      <(String, PingStatus, String?)>[];
  bool failing = false;

  final List<String?> rids = <String?>[];

  @override
  Future<void> ping(
    String check,
    PingStatus status, {
    String? note,
    String? rid,
  }) async {
    pings.add((check, status, note));
    rids.add(rid);
    if (failing) throw StateError('핑 실패');
  }

  List<PingStatus> get statuses => <PingStatus>[
    for (final (String _, PingStatus s, String? _) in pings) s,
  ];
}

class _Alerts implements AlertSink {
  final List<(String, Set<String>)> sent = <(String, Set<String>)>[];
  bool failing = false;

  @override
  Future<void> emit(String check, Set<String> codes) async {
    if (failing) throw StateError('발송 실패');
    sent.add((check, codes));
  }
}

class _Rig {
  _Rig({
    DateTime? now,
    KrOrderConfig? config,
    Future<void> Function(TradeDate)? preGuard,
  }) {
    clock = now ?? _kst(_d1, 9, 10);
    jobs = KrOrderJobs(
      ledger: ledger,
      brokers: brokers,
      kr: frozenExchangeCalendar(Market.kr),
      config: config ?? _config(),
      targets: targets,
      quotes: quotes,
      collectLimitInputs: (TradeDate day) async {
        collected.add((day, broker.submitCount));
        final Error? e = limitInputsError;
        if (e != null) throw e;
      },
      limitStateFor: (OrderIntentDraft d) async {
        heldAtLimit[d.symbol] = ledger.positions.values.fold<int>(
          0,
          (int a, int b) => a + b,
        );
        return limitOf?.call(d) ?? _ok;
      },
      heartbeat: beat,
      alerts: alerts,
      nowUtc: () => clock,
      lease: lease,
      runLog: runLog,
      plannedWork: plannedWork,
      modeFacts: modeFacts,
      preGuard: preGuard,
      openingCash: (TradeDate day) => openingCash(day),
      sleep: (Duration d) async => sleeps.add(d),
    );
  }

  /// 🆕 R478 — 오늘 첫 주문 앞의 계좌별 예수금(없으면 = 모른다).
  OpeningCash Function(TradeDate day) openingCash = (TradeDate _) =>
      <String, Decimal>{};

  /// 🆕 R433 — 한도 원재료를 모은 (날 · 그때까지 낸 주문 수) · 모으기 실패.
  final List<(TradeDate, int)> collected = <(TradeDate, int)>[];
  Error? limitInputsError;

  /// 🆕 R478 — 한도 입력(없으면 [_ok]).
  LimitState Function(OrderIntentDraft d)? limitOf;

  /// 🆕 R417 — 종목마다 한도를 볼 때 장부 보유 합(주).
  final Map<String, int> heldAtLimit = <String, int>{};

  final FakePlannedWorkLedger plannedWork = FakePlannedWorkLedger();

  final FakeLeaseGate lease = FakeLeaseGate();
  final FakeModeFacts modeFacts = FakeModeFacts();
  final FakeJobRunLog runLog = FakeJobRunLog();

  final FakeOrderLedger ledger = FakeOrderLedger(
    registeredStrategies: <String>{P0sStrategyIds.sleeveB, P0sStrategyIds.pot},
  );
  final Map<String, AccountBroker> brokers = <String, AccountBroker>{
    'pension': FakeOrderBroker(orderDate: _d1),
  };
  final _Targets targets = _Targets();
  final _Quotes quotes = _Quotes();
  final _Beat beat = _Beat();
  final _Alerts alerts = _Alerts();
  final List<Duration> sleeps = <Duration>[];
  late DateTime clock;
  late final KrOrderJobs jobs;

  FakeOrderBroker get broker => brokers['pension']! as FakeOrderBroker;

  void at(TradeDate day, int h, int m) {
    clock = _kst(day, h, m);
    ledger.clock = () => clock;
  }
}

void main() {
  group('잡 규약(runJob · 01 §10 · R42 S3)', () {
    test('체크 이름 = {sim|live}-{auto|advisory}-{잡}(04 §5-2 2축 접두)', () {
      expect(
        watchdogCheckName(RunMode.live, OperatingMode.autoTrade, 'kr_order'),
        'live-auto-kr_order',
      );
      expect(
        watchdogCheckName(
          RunMode.simBroker,
          OperatingMode.advisory,
          'kr_order',
        ),
        'sim-advisory-kr_order',
      );
      expect(
        watchdogCheckName(RunMode.simInternal, OperatingMode.autoTrade, 'x'),
        'sim-auto-x',
      );
      expect(
        _Rig(config: _config(run: RunMode.simBroker)).jobs
            .checkOf(KrJobs.order),
        'sim-auto-kr_order',
      );
    });

    test('휴장(토요일) = 성공 핑 «휴장» 하나 · 본체를 돌리지 않는다', () async {
      final _Rig rig = _Rig(now: _kst(_sat, 9, 10));
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.holiday);
      expect(r.report, isNull);
      expect(rig.beat.pings, <(String, PingStatus, String?)>[
        (
          'live-auto-kr_order',
          PingStatus.success,
          '[11월 7일 09:10] 휴장일이라 작업하지 않았습니다.',
        ),
      ]);
      expect(rig.ledger.calls, isEmpty);
      expect(rig.broker.fillReads, 0);
    });

    test('본체 예외 = start → fail 핑 · 결과에 오류 · 다시 던지지 않는다 · 주문 0', () async {
      final _Rig rig = _Rig();
      rig.at(_d1, 9, 10);
      rig.targets.error = StateError('계획을 못 읽었다');
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.failed);
      expect(r.error, isA<StateError>());
      expect(r.note, contains('계획을 못 읽었다'));
      expect(rig.beat.statuses, <PingStatus>[
        PingStatus.start,
        PingStatus.fail,
      ]);
      expect(rig.broker.submitCount, 0);
    });

    test('🔴 핑 실패는 잡 결과를 바꾸지 않는다(센다)', () async {
      final _Rig rig = _Rig();
      rig.at(_d1, 7, 0);
      rig.beat.failing = true;
      final JobRun<ReconReport> r = await rig.jobs.runDailyReconcile();
      expect(r.status, JobStatus.success);
      expect(r.pingFailures, 2);
      expect(r.report!.action, ReconAction.matched);
    });

    test('🔴 알림 발송 실패 = fail 핑 · 결과는 남긴다', () async {
      final _Rig rig = _Rig();
      rig.at(_d1, 7, 0);
      rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')] = 5;
      rig.alerts.failing = true;
      final JobRun<ReconReport> r = await rig.jobs.runDailyReconcile();
      expect(r.status, JobStatus.failed);
      expect(r.report!.action, ReconAction.blocked);
      expect(r.alerts, <String>{AlertCodes.reconMismatch});
      expect(rig.beat.statuses, <PingStatus>[
        PingStatus.start,
        PingStatus.fail,
      ]);
      expect(
        rig.beat.pings.last.$3,
        contains('작업은 끝났지만 앱 알림을 보내지 못했습니다.\n이유: '),
      );
    });

    test('달력 범위 밖 = start → fail(무엇도 판정하지 않는다)', () async {
      final _Rig rig = _Rig(now: DateTime.utc(2099, 1, 5, 1));
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.failed);
      expect(rig.beat.statuses, <PingStatus>[
        PingStatus.start,
        PingStatus.fail,
      ]);
      expect(rig.ledger.calls, isEmpty);
    });
  });

  group('kr_order 시각 창(R42 S4 · S5 · 00_SPEC v2.38)', () {
    test('09:05 앞 = 실패(알람 설정 오류) · 주문 0', () async {
      final _Rig rig = _Rig();
      rig.at(_d1, 9, 4);
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.failed);
      expect(r.note, contains('09:05'));
      expect(rig.broker.submitCount, 0);
      expect(kKrOrderEarliestKst, const Duration(hours: 9, minutes: 5));
    });

    test(
      '15:00 뒤 = 내지 않고 성공 «발주 상한 지남 — 다음 거래일» · 원장 · 브로커를 건드리지 않는다',
      () async {
        final _Rig rig = _Rig();
        rig.at(_d1, 15, 0);
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.status, JobStatus.success);
        expect(r.report!.skippedReason, contains('15:00'));
        expect(r.report!.batch, isNull);
        expect(rig.beat.pings.last.$3, contains('다음 거래일'));
        expect(rig.broker.submitCount, 0);
        expect(rig.ledger.calls, isEmpty);
        expect(kKrOrderCutoffKst, const Duration(hours: 15));
      },
    );

    test('마감 확인은 15:40 뒤에만 — 15:39 = 실패(core 가 막는다)', () async {
      final _Rig rig = _Rig();
      rig.at(_d1, 15, 39);
      final JobRun<KrOrderCloseReport> r = await rig.jobs.runClose();
      expect(r.status, JobStatus.failed);
      expect(r.check, 'live-auto-kr_order_close');
      expect(rig.beat.statuses, <PingStatus>[
        PingStatus.start,
        PingStatus.fail,
      ]);
    });
  });

  test(
    '🔴 E14a 리스 무효 = 배치 의도 REJECTED LEASE_INVALID · 브로커 제출 0(NR-1 0 · R71)',
    () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.lease.verdict = LeaseVerdict.invalid;
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
      expect(open.status, JobStatus.success);
      final ExecutionOutcome o = open.report!.batch!.outcomes.single;
      expect(
        (o.status, o.message),
        (ExecutionStatus.rejected, 'LEASE_INVALID'),
      );
      expect(rig.broker.submitted, isEmpty);
      expect(rig.lease.calls, greaterThan(0));
    },
  );

  test('🔴 R471(I2-N1) — 자정 바로 앞에 시작한 마감 확인은 다음 날이 아니라 그 회차의 날로 적힌다', () async {
    final _Rig rig = _Rig();
    rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
    await rig.jobs.runOpen(sessionDay: _d1);
    rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
      _row(_d1, qty: 10, cum: 10),
    ];
    // 회차는 _d1 의 것인데 시작하는 순간 시계가 다음 날 00:00 을 넘었다.
    rig.at(_d2, 0, 0);
    final JobRun<KrOrderCloseReport> close = await rig.jobs.runClose(
      sessionDay: _d1,
    );
    expect(close.sessionDay, _d1);
    expect(close.status, JobStatus.success);
    expect(rig.runLog.entries.last.sessionDay, _d1);
    expect(rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')], 10);
  });

  test('🆕 E14c1 job_run — 잡마다 1행(체크 · 세션일 · 시작) · 유예 끝(09:10 + 60분) 안 = SUCCESS · 넘김 = LATE · 휴장 = HOLIDAY(R73 K2 · K4)', () async {
    final _Rig rig = _Rig();
    rig.at(_d1, 9, 10);
    await rig.jobs.runOpen();
    rig.at(_d1, 10, 11);
    await rig.jobs.runOpen();
    final _Rig sat = _Rig(now: _kst(_sat, 9, 10));
    await sat.jobs.runOpen();
    expect(
      rig.runLog.entries
          .map(
            (JobRunEntry e) =>
                (e.checkName, e.sessionDay, e.startedAtUtc, e.status),
          )
          .toList(),
      <(String, TradeDate, DateTime, JobRunStatus)>[
        ('live-auto-kr_order', _d1, _kst(_d1, 9, 10), JobRunStatus.success),
        ('live-auto-kr_order', _d1, _kst(_d1, 10, 11), JobRunStatus.late),
      ],
    );
    expect(jobDeadlineUtc(jobSpecOf(KrJobs.order), _d1), _kst(_d1, 10, 10));
    expect(sat.runLog.entries.single.status, JobRunStatus.holiday);
  });

  test('🆕 E14c2 마감 끝 = planned_work 평시 정리 1번(그날) · 보고 · 정리 실패 = 마감 FAILED · 15:39 실패 = 정리 0(R74 M5)', () async {
    final _Rig rig = _Rig();
    rig.plannedWork.settled = 2;
    rig.at(_d1, 15, 45);
    final JobRun<KrOrderCloseReport> r = await rig.jobs.runClose();
    expect(r.status, JobStatus.success);
    expect(r.report!.plannedSettled, 2);
    expect(r.note, endsWith('정리한 계획은 2건입니다.'));
    expect(rig.plannedWork.calls, <TradeDate>[_d1]);
    final _Rig bad = _Rig();
    bad.plannedWork.throwing = Exception('정리 실패');
    bad.at(_d1, 15, 45);
    final JobRun<KrOrderCloseReport> f = await bad.jobs.runClose();
    expect(f.status, JobStatus.failed);
    expect(f.error, isA<Exception>());
    final _Rig early = _Rig();
    early.at(_d1, 15, 39);
    await early.jobs.runClose();
    expect(early.plannedWork.calls, isEmpty);
  });

  test('🆕 E14d2b KrOrderJobs 가드 = 잡마다 그 세션일로 한 번(R77 S2)', () async {
    final List<TradeDate> calls = <TradeDate>[];
    final _Rig rig = _Rig(preGuard: (TradeDate d) async => calls.add(d));
    rig.at(_d1, 9, 10);
    await rig.jobs.runOpen();
    rig.at(_d1, 15, 45);
    await rig.jobs.runClose();
    expect(calls, <TradeDate>[_d1, _d1]);
  });

  group('🆕 R342 SAF-309 POT 계좌(01 §8 미결 304) — 실전 주문 배치만 멈추고 대사 · 마감 확인은 돈다', () {
    const Map<String, TaxAccountType> accounts = <String, TaxAccountType>{
      '연금저축': TaxAccountType.pensionSavings,
      'ISA': TaxAccountType.isa,
      '일반': TaxAccountType.taxable,
      '미확인': TaxAccountType.unverified,
    };
    final Map<String, Object?> vector = jsonDecode(
      File('../core_engine/test/vectors/saf309_vector.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[
      for (final String key in <String>['truth_table_core', 'truth_table_ext'])
        for (final Object? r in vector[key]! as List<Object?>)
          r! as Map<String, Object?>,
    ];

    int brokerTouches(_Rig rig) =>
        rig.broker.submitCount +
        rig.broker.fillReads +
        rig.broker.cashReads +
        rig.broker.balanceReads +
        rig.broker.cancelled.length;

    /// 막힌 날 — 주문 배치 = 원장 · 브로커 · 재개 가드 0 · 대사와 마감 확인 = 성공(브로커 조회는 한다).
    Future<void> expectHeld(
      KrOrderConfig config,
      String code, {
      String? reason,
    }) async {
      final List<TradeDate> guards = <TradeDate>[];
      final _Rig rig = _Rig(
        config: config,
        preGuard: (TradeDate d) async => guards.add(d),
      );
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
        _target(10),
        _potTarget(),
      ];
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.failed, reason: reason);
      expect((r.error! as ModeGuardRejected).code, code, reason: reason);
      expect(rig.beat.pings.last.$2, PingStatus.fail, reason: reason);
      expect(rig.beat.pings.last.$3, contains(code), reason: reason);
      expect(
        rig.runLog.entries.single.status,
        JobRunStatus.failed,
        reason: reason,
      );
      expect(guards, isEmpty, reason: reason);
      expect(rig.ledger.calls, isEmpty, reason: reason);
      expect(rig.ledger.records, isEmpty, reason: reason);
      expect(brokerTouches(rig), 0, reason: reason);

      rig.at(_d1, 7, 0);
      final JobRun<ReconReport> recon = await rig.jobs.runDailyReconcile();
      expect(recon.status, JobStatus.success, reason: '$reason ${recon.error}');
      expect(recon.report!.action, ReconAction.matched, reason: reason);
      expect(rig.broker.balanceReads, greaterThan(0), reason: reason);
      rig.at(_d1, 15, 45);
      final JobRun<KrOrderCloseReport> close = await rig.jobs.runClose();
      expect(close.status, JobStatus.success, reason: '$reason ${close.error}');
      expect(guards, <TradeDate>[_d1, _d1], reason: reason);
      expect(rig.broker.submitCount, 0, reason: reason);
    }

    for (final Map<String, Object?> r in rows) {
      final String name =
          '${r['case']} — ${r['account_type']} · ${r['order']} · ${r['mode']}';
      final String code = r['reason_code']! as String;
      final String expected = r['expected']! as String;
      final Map<String, TaxAccountType> types = <String, TaxAccountType>{
        'pension': accounts[r['account_type']]!,
      };
      for (final RunMode mode
          in r['mode'] == 'LIVE'
              ? <RunMode>[RunMode.live]
              : <RunMode>[RunMode.simInternal, RunMode.simBroker]) {
        test('🔴 진리표 $name · ${mode.wire}', () async {
          final KrOrderConfig config = _config(run: mode, types: types);
          if (r['order'] == 'POT_QUERY') {
            // 조회 = 대사 — 어떤 유형 · 모드에서도 막지 않는다.
            final _Rig rig = _Rig(config: config);
            rig.at(_d1, 7, 0);
            final JobRun<ReconReport> q = await rig.jobs.runDailyReconcile();
            expect(expected, 'ALLOW');
            expect(q.status, JobStatus.success, reason: '${q.error}');
            expect(rig.broker.balanceReads, greaterThan(0));
            return;
          }
          if (expected == 'DENY') return expectHeld(config, code);
          final _Rig rig = _Rig(config: config);
          rig.ledger.positions[(P0sStrategyIds.pot, _potSym)] = 3; // 매도 행의 보유
          rig.broker.holdings[_potSym] = 3;
          rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
            _potTarget(
              side: r['order'] == 'POT_SELL' ? OrderSide.sell : OrderSide.buy,
            ),
          ];
          rig.at(_d1, 9, 10);
          final JobRun<KrOrderOpenReport> o = await rig.jobs.runOpen();
          expect(o.error, isNull);
          expect(rig.broker.submitted.single.quantity, 3);
          expect(
            o.note,
            '초안 1 · 이월 0 · 버림 0 · 대사 ${o.report!.recon!.action.code}'
            '${expected == 'WARN_ALLOW' ? ' · $code' : ''}',
          );
        });
      }
    }

    test(
      '🔴 실전 · 별칭이 과세 계좌로 바뀐 판 · 모르는 별칭 · 별칭 없음 · 빈 목록 = 막힘(dryRun 도)',
      () async {
        for (final ExecPolicy exec in ExecPolicy.values) {
          for (final (String name, KrOrderConfig c, String code)
              in <(String, KrOrderConfig, String)>[
                (
                  '과세 별칭',
                  _config(exec: exec, potAlias: 'general'),
                  Saf309Codes.denyTaxableAccount,
                ),
                (
                  '모르는 별칭',
                  _config(exec: exec, potAlias: 'isa-2'),
                  Saf309Codes.denyUnverifiedFailClosed,
                ),
                (
                  '별칭 없음',
                  _config(exec: exec, potAlias: null),
                  Saf309Codes.denyUnverifiedFailClosed,
                ),
                (
                  '빈 목록',
                  _config(exec: exec, types: const <String, TaxAccountType>{}),
                  Saf309Codes.denyUnverifiedFailClosed,
                ),
              ]) {
            final String reason = '$name ${exec.wire}';
            final _Rig rig = _Rig(config: c);
            rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
            rig.at(_d1, 9, 10);
            final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
            expect((r.error! as ModeGuardRejected).code, code, reason: reason);
            expect(brokerTouches(rig), 0, reason: reason);
            expect(rig.ledger.records, isEmpty, reason: reason);
          }
        }
      },
    );

    test('🔴 고친 날 다시 — 막힌 배치는 의도 행이 없어 같은 날 그대로 낸다', () async {
      final _Rig bad = _Rig(config: _config(potAlias: 'general'));
      bad.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      bad.at(_d1, 9, 10);
      expect((await bad.jobs.runOpen()).status, JobStatus.failed);
      expect(bad.ledger.records, isEmpty);
      final _Rig good = _Rig();
      good.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      good.at(_d1, 9, 40);
      final JobRun<KrOrderOpenReport> r = await good.jobs.runOpen();
      expect(r.status, JobStatus.success, reason: '${r.error}');
      expect(good.broker.submitted.single.quantity, 10);
    });

    test('🔴 모의 = 경고만 — 과세 POT 여도 다른 전략 · POT 모두 나가고 코드가 메모에 한 번', () async {
      final _Rig rig = _Rig(
        config: _config(
          run: RunMode.simInternal,
          types: const <String, TaxAccountType>{
            'pension': TaxAccountType.taxable,
          },
        ),
      );
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
        _target(10),
        _potTarget(),
      ];
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 2);
      expect(
        r.note!.split(Saf309Codes.warnTaxableAccount),
        hasLength(2),
        reason: r.note,
      );
      expect(r.alerts, isNot(contains(AlertCodes.orderRejected)));
    });
  });

  group('🆕 E15a 모드 가드 — 세 잡 본체 앞 · 재개 가드보다 먼저(R81 V4 · C-19 ⑦ 실엔진)', () {
    // 01 §10-2 #1~#12 · bool = 세션 없이 허용되나.
    const List<(RunMode, OperatingMode, ExecPolicy, bool)>
    cells = <(RunMode, OperatingMode, ExecPolicy, bool)>[
      (RunMode.simInternal, OperatingMode.autoTrade, ExecPolicy.execute, true),
      (RunMode.simInternal, OperatingMode.autoTrade, ExecPolicy.dryRun, false),
      (RunMode.simInternal, OperatingMode.advisory, ExecPolicy.execute, true),
      (RunMode.simInternal, OperatingMode.advisory, ExecPolicy.dryRun, false),
      (RunMode.simBroker, OperatingMode.autoTrade, ExecPolicy.execute, true),
      (RunMode.simBroker, OperatingMode.autoTrade, ExecPolicy.dryRun, false),
      (RunMode.simBroker, OperatingMode.advisory, ExecPolicy.execute, false),
      (RunMode.simBroker, OperatingMode.advisory, ExecPolicy.dryRun, false),
      (RunMode.live, OperatingMode.autoTrade, ExecPolicy.dryRun, true),
      (RunMode.live, OperatingMode.autoTrade, ExecPolicy.execute, true),
      (RunMode.live, OperatingMode.advisory, ExecPolicy.execute, true),
      (RunMode.live, OperatingMode.advisory, ExecPolicy.dryRun, false),
    ];

    // 세 잡을 그 시각에 한 번씩.
    Future<List<JobRun<Object?>>> runAll(_Rig rig) async {
      rig.at(_d1, 7, 0);
      final JobRun<Object?> a = await rig.jobs.runDailyReconcile();
      rig.at(_d1, 9, 10);
      final JobRun<Object?> b = await rig.jobs.runOpen();
      rig.at(_d1, 15, 45);
      final JobRun<Object?> c = await rig.jobs.runClose();
      return <JobRun<Object?>>[a, b, c];
    }

    int brokerTouches(_Rig rig) =>
        rig.broker.submitCount +
        rig.broker.fillReads +
        rig.broker.cashReads +
        rig.broker.balanceReads +
        rig.broker.cancelled.length;

    test('C-19 ⑦ 금지 5칸 + 세션 없는 #12 = 세 잡 전부 FAILED · 거부 코드 · 핑 «모드 가드 거부» · 원장 · 브로커 · 재개 가드 0', () async {
      int denied = 0;
      for (final (RunMode r, OperatingMode o, ExecPolicy e, bool ok) in cells) {
        if (ok) continue;
        denied++;
        final List<TradeDate> guards = <TradeDate>[];
        final _Rig rig = _Rig(
          config: _config(run: r, op: o, exec: e),
          preGuard: (TradeDate d) async => guards.add(d),
        );
        final String cell = '${r.wire}×${o.wire}×${e.wire}';
        for (final JobRun<Object?> res in await runAll(rig)) {
          expect(res.status, JobStatus.failed, reason: cell);
          expect(
            (res.error! as ModeGuardRejected).code,
            kModeCombinationDenied,
            reason: cell,
          );
          expect(res.report, isNull, reason: cell);
        }
        final List<String?> failNotes = <String?>[
          for (final (String _, PingStatus s, String? n) in rig.beat.pings)
            if (s == PingStatus.fail) n,
        ];
        expect(failNotes, hasLength(3), reason: cell);
        for (final String? n in failNotes) {
          expect(
            n,
            contains('지금 설정으로는 할 수 없는 작업이라 멈췄습니다.\n이유: '),
            reason: cell,
          );
          expect(n, contains(kModeCombinationDenied), reason: cell);
        }
        expect(
          rig.runLog.entries.map((JobRunEntry x) => x.status).toSet(),
          <JobRunStatus>{JobRunStatus.failed},
          reason: cell,
        );
        expect(guards, isEmpty, reason: cell);
        expect(rig.ledger.calls, isEmpty, reason: cell);
        expect(brokerTouches(rig), 0, reason: cell);
        expect(rig.lease.calls, 0, reason: cell);
        expect(rig.modeFacts.calls, 3, reason: cell);
      }
      expect(denied, 6);
    });

    test('허용 6칸 = 가드 통과(재개 가드까지 감 · 거부 아님) · #12 + 유효 세션 = 통과', () async {
      for (final (RunMode r, OperatingMode o, ExecPolicy e, bool ok) in cells) {
        final bool conditional =
            r == RunMode.live &&
            o == OperatingMode.advisory &&
            e == ExecPolicy.dryRun;
        if (!ok && !conditional) continue;
        final List<TradeDate> guards = <TradeDate>[];
        final _Rig rig = _Rig(
          config: _config(run: r, op: o, exec: e),
          preGuard: (TradeDate d) async => guards.add(d),
        );
        rig.modeFacts.handoverSessionValid = conditional;
        rig.at(_d1, 7, 0);
        final JobRun<Object?> res = await rig.jobs.runDailyReconcile();
        final String cell = '${r.wire}×${o.wire}×${e.wire}';
        expect(res.error, isNot(isA<ModeGuardRejected>()), reason: cell);
        expect(guards, <TradeDate>[_d1], reason: cell);
        expect(rig.modeFacts.calls, 1, reason: cell);
      }
    });

    test('🔴 실키 대기(live × 자동 매매 · 미검증) = 세 잡 FAILED · LIVE_AWAITING_KEYS · 브로커 0 · 안내 모드 = 통과', () async {
      final _Rig rig = _Rig();
      rig.modeFacts.liveKeysVerified = false;
      for (final JobRun<Object?> res in await runAll(rig)) {
        expect(res.status, JobStatus.failed);
        expect(
          (res.error! as ModeGuardRejected).code,
          SafetyHoldCodes.liveAwaitingKeys,
        );
      }
      expect(brokerTouches(rig), 0);
      expect(rig.ledger.calls, isEmpty);
      final _Rig adv = _Rig(config: _config(op: OperatingMode.advisory));
      adv.modeFacts.liveKeysVerified = false;
      adv.at(_d1, 7, 0);
      final JobRun<Object?> ok = await adv.jobs.runDailyReconcile();
      expect(ok.error, isNot(isA<ModeGuardRejected>()));
    });

    test(
      '🔴 입력 포트 예외 = FAILED(fail-closed) · 재개 가드 · 브로커 0 · 휴장 = 가드 안 부름',
      () async {
        final List<TradeDate> guards = <TradeDate>[];
        final _Rig rig = _Rig(preGuard: (TradeDate d) async => guards.add(d));
        rig.modeFacts.throwing = Exception('정본을 못 읽었다');
        rig.at(_d1, 9, 10);
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.status, JobStatus.failed);
        expect(r.error.toString(), contains('정본을 못 읽었다'));
        expect(
          rig.beat.pings.last.$3,
          contains('지금 설정으로는 할 수 없는 작업이라 멈췄습니다.\n이유: '),
        );
        expect(guards, isEmpty);
        expect(brokerTouches(rig), 0);
        final _Rig hol = _Rig(now: _kst(_sat, 9, 10));
        await hol.jobs.runOpen();
        expect(hol.modeFacts.calls, 0);
      },
    );
  });

  group('하루 — 07:00 대사 → 09:10 배치 → 15:40 마감 실효 → 다음 날 이월(R42 S10)', () {
    test('목표 10 → 1일 6 체결 · 4 실효 → 2일 이월 4 발주 · 대사 일치 · 핑 · 알림 없음', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];

      rig.at(_d1, 7, 0);
      final JobRun<ReconReport> pre = await rig.jobs.runDailyReconcile();
      expect(pre.status, JobStatus.success);
      expect(pre.check, 'live-auto-daily_reconcile');
      expect(pre.report!.action, ReconAction.matched);

      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> open1 = await rig.jobs.runOpen();
      expect(open1.status, JobStatus.success);
      final KrOrderOpenReport o1 = open1.report!;
      expect(o1.batch!.outcomes.single.status, ExecutionStatus.submitted);
      expect(o1.carry!.targets, isEmpty);
      expect(o1.recon!.action, ReconAction.matched);
      expect(rig.quotes.asked.single, <String>{'133690'});
      expect(rig.broker.submitted.single.quantity, 10);
      expect(open1.alerts, isEmpty);
      expect(rig.alerts.sent, isEmpty);

      rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
        _row(_d1, qty: 10, cum: 6),
      ];
      rig.broker.holdings['133690'] = 6;
      rig.at(_d1, 15, 45);
      final JobRun<KrOrderCloseReport> close1 = await rig.jobs.runClose();
      expect(close1.status, JobStatus.success);
      expect(close1.report!.fills.expired.single.expiredQty, 4);
      expect(rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')], 6);

      rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
        ..holdings['133690'] = 6;
      rig.at(_d2, 9, 10);
      final JobRun<KrOrderOpenReport> open2 = await rig.jobs.runOpen();
      expect(open2.status, JobStatus.success);
      final KrOrderOpenReport o2 = open2.report!;
      expect(o2.carry!.targets.single.logicalDecisionId, 'B-SMA-2026-10-30');
      expect(rig.broker.submitted.single.quantity, 4);
      expect(o2.batch!.outcomes.single.status, ExecutionStatus.submitted);
      expect(o2.recon!.action, ReconAction.matched);
      expect(open2.note, contains('이월 1'));

      expect(rig.beat.statuses, <PingStatus>[
        for (int i = 0; i < 4; i++) ...<PingStatus>[
          PingStatus.start,
          PingStatus.success,
        ],
      ]);
      expect(
        rig.beat.pings.map(((String, PingStatus, String?) p) => p.$1).toSet(),
        <String>{
          'live-auto-daily_reconcile',
          'live-auto-kr_order',
          'live-auto-kr_order_close',
        },
      );
    });

    test('🆕 R259 G-U1b 🔴 같은 종목 대상 둘이 합쳐진 의도(A+B@d1)가 실효 → 다음 날 이월 = 실패 0 · 결합 id 그대로(A+B@d2)', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
        _target(10),
        OrderTarget(
          logicalDecisionId: 'BAND-B-2026-10-30',
          strategyId: P0sStrategyIds.sleeveB,
          symbol: '133690',
          side: OrderSide.buy,
          sizing: const ShareSizing(2),
          instrument: InstrumentKind.etf,
        ),
      ];
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> open1 = await rig.jobs.runOpen();
      expect(open1.status, JobStatus.success);
      expect(rig.broker.submitted.single.quantity, 12);
      rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
        _row(_d1, qty: 12, cum: 6),
      ];
      rig.broker.holdings['133690'] = 6;
      rig.at(_d1, 15, 45);
      final JobRun<KrOrderCloseReport> close1 = await rig.jobs.runClose();
      expect(close1.report!.fills.expired.single.expiredQty, 6);

      rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
        ..holdings['133690'] = 6;
      rig.at(_d2, 9, 10);
      final JobRun<KrOrderOpenReport> open2 = await rig.jobs.runOpen();
      expect(open2.error, isNull);
      expect(open2.status, JobStatus.success);
      expect(
        open2.report!.carry!.targets.single.logicalDecisionId,
        'B-SMA-2026-10-30+BAND-B-2026-10-30',
      );
      expect(rig.broker.submitted.single.quantity, 6);
      expect(
        rig.ledger.records.values
            .map((FakeIntentRecord r) => r.row.decisionId)
            .toList(),
        <String>[
          'B-SMA-2026-10-30+BAND-B-2026-10-30@2026-11-04',
          'B-SMA-2026-10-30+BAND-B-2026-10-30@2026-11-05',
        ],
      );
    });

    test(
      '결과 불명 = P0 ORDER_OUTCOME_UNKNOWN 알림(배치) · 마감에 원주문이 없으면 다시 P0',
      () async {
        final _Rig rig = _Rig();
        rig.brokers['pension'] = FakeOrderBroker(
          orderDate: _d1,
          script: <FakeSubmitStep>[const FakeUnknown()],
        );
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
        rig.at(_d1, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(open.status, JobStatus.success);
        expect(open.alerts, contains(AlertCodes.orderOutcomeUnknown));
        expect(rig.alerts.sent.single, ('live-auto-kr_order', open.alerts));

        // 해소 2행 이상 = P0 그대로(사람이 본다).
        // 행 단가 = 실제로 보낸 지정가(초안기가 호가에 맞춘 값).
        final Decimal sent = rig.broker.submitted.single.limitPrice!;
        rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
          _row(_d1, qty: 10, cum: 0, price: sent),
          _row(_d1, qty: 10, cum: 0, price: sent, odno: '0000000002'),
        ];
        rig.at(_d1, 15, 45);
        final JobRun<KrOrderCloseReport> close = await rig.jobs.runClose();
        expect(close.report!.unknowns.ambiguous.single.candidates, 2);
        expect(close.alerts, <String>{AlertCodes.orderOutcomeUnknown});

        // 다음 날 오전도 앞날 UNKNOWN 을 먼저 맞춘다 — 여전히 2행 = 오전 배치도 P0.
        final List<DailyFillRow> prevRows = rig.broker.fills[_d1.yyyyMmDd]!;
        rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
          ..fills[_d1.yyyyMmDd] = prevRows;
        rig.at(_d2, 9, 10);
        final JobRun<KrOrderOpenReport> next = await rig.jobs.runOpen();
        expect(next.report!.unknowns!.ambiguous, hasLength(1));
        expect(next.alerts, contains(AlertCodes.orderOutcomeUnknown));
      },
    );

    test(
      '배치 직후 대사가 어긋나면 재대사 뒤 P0 RECON_MISMATCH · 다음 오전 배치는 SAF-407 로 막힌다',
      () async {
        final _Rig rig = _Rig();
        rig.broker.holdings['133690'] = 3; // 원장에 없는 보유(수동 매매 등)
        rig.at(_d1, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(open.report!.recon!.action, ReconAction.blocked);
        expect(rig.sleeps, <Duration>[kReconRecheckDelay]);
        expect(open.alerts, <String>{AlertCodes.reconMismatch});

        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[_target(1)];
        rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
          ..holdings['133690'] = 3;
        rig.at(_d2, 9, 10);
        final JobRun<KrOrderOpenReport> next = await rig.jobs.runOpen();
        expect(
          next.report!.batch!.outcomes.single.status,
          ExecutionStatus.rejected,
        );
        expect(
          next.report!.batch!.outcomes.single.message,
          startsWith('SAF-407'),
        );
        expect(rig.broker.submitCount, 0);
      },
    );

    // 🆕 R408(01 §8 미결 501) — 09:10 배치 직후 대사는 방금 난 체결을 먼저 적고 견준다.
    test('🔴 주문이 바로 체결돼도 09:10 대사가 거래를 멈추지 않는다 · 마감은 두 번 적지 않는다', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.broker.onSubmit = (BrokerOrderRequest q) async {
        rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
          _row(_d1, qty: 10, cum: 10),
        ];
        rig.broker.holdings['133690'] = 10;
      };
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
      expect(open.status, JobStatus.success);
      expect(open.report!.recon!.action, ReconAction.matched);
      expect(open.alerts, isEmpty);
      expect(rig.sleeps, isEmpty);
      expect(rig.ledger.flags, isNot(contains(FlagIds.reconMismatch)));
      expect(rig.ledger.records.values.single.status, IntentStatus.filled);

      rig.at(_d1, 15, 45);
      final JobRun<KrOrderCloseReport> close = await rig.jobs.runClose();
      expect(close.status, JobStatus.success);
      expect(close.report!.fills.applied, isEmpty);
      expect(rig.ledger.executions, hasLength(1));
      expect(rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')], 10);
    });

    group('🆕 R433(미결 582 ⓐ) — 응답을 잃은 주문이 바로 체결됐다', () {
      Future<(_Rig, JobRun<KrOrderOpenReport>)> lost({
        void Function(_Rig rig)? before,
      }) async {
        final _Rig rig = _Rig();
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
        rig.broker
          ..script.add(const FakeUnknown())
          ..onSubmit = (BrokerOrderRequest q) async {
            rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
              _row(_d1, qty: 10, cum: 10, price: q.limitPrice),
            ];
            rig.broker.holdings['133690'] = 10;
          };
        rig.at(_d1, 9, 10);
        before?.call(rig);
        return (rig, await rig.jobs.runOpen());
      }

      test(
        '🔴 배치 직후 대사가 먼저 잇고 적은 뒤 견준다 = 일치 · 거래를 멈추지 않는다 · 다시 내지 않는다',
        () async {
          final (_Rig rig, JobRun<KrOrderOpenReport> open) = await lost();
          expect(open.report!.recon!.action, ReconAction.matched);
          expect(rig.ledger.flags, isNot(contains(FlagIds.reconMismatch)));
          expect(rig.ledger.records.values.single.status, IntentStatus.filled);
          expect(rig.ledger.executions, hasLength(1));
          expect(rig.broker.submitCount, 1);
          // 결과를 몰랐던 일은 그대로 말한다.
          expect(open.alerts, contains(AlertCodes.orderOutcomeUnknown));
        },
      );

      test('🔴 잇지 못해도 대사는 그대로 견준다 = 어긋남은 막는다', () async {
        final (_Rig rig, JobRun<KrOrderOpenReport> open) = await lost(
          before: (_Rig rig) =>
              rig.ledger.failOn = (String m) =>
                  m == 'linkUnknown' ? StateError('디스크') : null,
        );
        expect(open.report!.recon!.action, ReconAction.blocked);
        expect(rig.ledger.flags, contains(FlagIds.reconMismatch));
        expect(rig.ledger.records.values.single.status, IntentStatus.unknown);
      });
    });

    test('🔴 일부만 바로 체결 = 09:10 에 그만큼 · 15:45 에 실효 · 다음 날 남은 몫만 이월', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.broker.onSubmit = (BrokerOrderRequest q) async {
        rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
          _row(_d1, qty: 10, cum: 6),
        ];
        rig.broker.holdings['133690'] = 6;
      };
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
      expect(open.report!.recon!.action, ReconAction.matched);
      expect(rig.ledger.records.values.single.status, IntentStatus.partial);
      rig.at(_d1, 15, 45);
      final JobRun<KrOrderCloseReport> close = await rig.jobs.runClose();
      expect(close.report!.fills.expired.single.expiredQty, 4);
      expect(rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')], 6);
      rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
        ..holdings['133690'] = 6;
      rig.at(_d2, 9, 10);
      await rig.jobs.runOpen();
      expect(rig.broker.submitted.single.quantity, 4);
    });

    test('대상 없는 날 = 초안 0 · 시세 묻지 않음 · 대사만', () async {
      final _Rig rig = _Rig();
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.success);
      expect(r.report!.batch!.outcomes, isEmpty);
      expect(rig.quotes.asked, isEmpty);
      expect(r.report!.recon!.action, ReconAction.matched);
      expect(r.note, startsWith('초안 0'));
    });
  });

  group('🆕 R397(미결 494) — 마감 조회 실패는 열린 채로 두고 다음 회차가 이어받는다', () {
    IntentStatus only(_Rig rig) => rig.ledger.records.values.single.status;

    /// 09:10 에 10주를 내고 15:45 마감 조회가 실패한 하루.
    Future<(_Rig, JobRun<KrOrderCloseReport>)> failedClose() async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.at(_d1, 9, 10);
      await rig.jobs.runOpen();
      rig.broker.fillsError = StateError('조회 실패');
      rig.at(_d1, 15, 45);
      return (rig, await rig.jobs.runClose());
    }

    test(
      '🔴 조회 실패 = 주문은 열린 채(UNKNOWN 아님) · 그 회차 실패 · 전과 같은 P0 · 계획 정리 0',
      () async {
        final (_Rig rig, JobRun<KrOrderCloseReport> close) =
            await failedClose();
        expect(only(rig), IntentStatus.submitted);
        expect(close.status, JobStatus.failed);
        expect('${close.error}', startsWith('계좌 1곳의 체결 내역을 조회하지 못했습니다.'));
        expect(rig.alerts.sent.single.$1, 'live-auto-kr_order_close');
        expect(rig.alerts.sent.single.$2, <String>{
          AlertCodes.orderOutcomeUnknown,
        });
        // 실패 회차 = 돈 것이 아니다 → 늦은 끝(23:59) 안의 다음 깨어남이 다시 돌린다.
        expect(rig.runLog.entries.last.status, JobRunStatus.failed);
        expect(rig.beat.pings.last.$2, PingStatus.fail);
        // 🔴 바깥으로 나가는 핑 글자에 계좌 별칭 · 원문 오류를 싣지 않는다.
        expect(rig.beat.pings.last.$3, isNot(contains('pension')));
        expect(rig.beat.pings.last.$3, isNot(contains('Bad state')));
        // 체결을 모르는 채 계획을 끝난 것으로 닫지 않는다.
        expect(rig.plannedWork.calls, isEmpty);
      },
    );

    test('🔴 같은 날 저녁 회차가 체결을 한 번만 적고 · 다음 날 이월도 평소와 같다', () async {
      final (_Rig rig, _) = await failedClose();
      rig.broker
        ..fillsError = null
        ..fills[_d1.yyyyMmDd] = <DailyFillRow>[_row(_d1, qty: 10, cum: 6)];
      rig.at(_d1, 18, 30);
      final JobRun<KrOrderCloseReport> again = await rig.jobs.runClose();
      expect(again.status, JobStatus.success);
      expect(again.alerts, isEmpty);
      expect(rig.runLog.entries.last.status, JobRunStatus.late);
      expect(only(rig), IntentStatus.expired);
      expect(rig.ledger.positions.values.single, 6);
      expect(rig.ledger.executions, hasLength(1));
      expect(rig.plannedWork.calls, <TradeDate>[_d1]);
      // 또 돌아도 그대로.
      rig.at(_d1, 20, 0);
      await rig.jobs.runClose();
      expect(rig.ledger.executions, hasLength(1));

      rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
        ..holdings['133690'] = 6;
      rig.at(_d2, 9, 10);
      final JobRun<KrOrderOpenReport> next = await rig.jobs.runOpen();
      expect(next.status, JobStatus.success);
      expect(rig.broker.submitted.single.quantity, 4);
    });

    test('킬스위치가 켜져 있어도 마감은 다시 묻고 체결을 적는다(조회는 주문이 아니다)', () async {
      final (_Rig rig, _) = await failedClose();
      rig.ledger.killSwitch = true;
      rig.at(_d1, 18, 30);
      expect((await rig.jobs.runClose()).status, JobStatus.failed);
      rig.broker
        ..fillsError = null
        ..fills[_d1.yyyyMmDd] = <DailyFillRow>[_row(_d1, qty: 10, cum: 10)];
      rig.at(_d1, 20, 0);
      expect((await rig.jobs.runClose()).status, JobStatus.success);
      expect(only(rig), IntentStatus.filled);
      expect(rig.broker.submitCount, 1);
    });

    test('계좌 하나만 실패 = 다른 계좌는 그대로 적는다 · 원주문 행 없음은 지금처럼 UNKNOWN · P0', () async {
      final _Rig rig = _Rig(
        config: _config(potAlias: 'isa', types: _types),
      );
      rig.brokers['isa'] = FakeOrderBroker(orderDate: _d1);
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
        _target(10),
        _potTarget(),
      ];
      rig.at(_d1, 9, 10);
      await rig.jobs.runOpen();
      expect(rig.ledger.records, hasLength(2));
      // 연금 = 조회 실패 · ISA = 조회는 됐는데 원주문 행이 없다.
      rig.broker.fillsError = StateError('조회 실패');
      rig.at(_d1, 15, 45);
      final JobRun<KrOrderCloseReport> close = await rig.jobs.runClose();
      expect(close.status, JobStatus.failed);
      expect(
        <String, IntentStatus>{
          for (final FakeIntentRecord r in rig.ledger.records.values)
            r.row.account: r.status,
        },
        <String, IntentStatus>{
          'pension': IntentStatus.submitted,
          'isa': IntentStatus.unknown,
        },
      );
      expect(rig.alerts.sent.last.$2, <String>{AlertCodes.orderOutcomeUnknown});
    });

    group('🔴 R479 체결 줄 하나가 이상한 날(미결 637)', () {
      /// 연금 = 이상한 줄([rows]) · ISA = 멀쩡하게 다 체결 — 09:10 에 둘을 내고 15:45 에 마감한다.
      Future<(_Rig, JobRun<KrOrderOpenReport>, JobRun<KrOrderCloseReport>)>
      oddDay(List<DailyFillRow> rows) async {
        final _Rig rig = _Rig(
          config: _config(potAlias: 'isa', types: _types),
        );
        final FakeOrderBroker isa = rig.brokers['isa'] = FakeOrderBroker(
          orderDate: _d1,
          script: <FakeSubmitStep>[const FakeAccept(odno: '0000000101')],
        );
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
          _target(10),
          _potTarget(),
        ];
        rig.broker.onSubmit = (BrokerOrderRequest _) async =>
            rig.broker.fills[_d1.yyyyMmDd] = rows;
        isa.onSubmit = (BrokerOrderRequest _) async => isa
          ..holdings[_potSym] = 3
          ..fills[_d1.yyyyMmDd] = <DailyFillRow>[
            _row(_d1, qty: 3, cum: 3, odno: '0000000101'),
          ];
        rig.at(_d1, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        rig.at(_d1, 15, 45);
        return (rig, open, await rig.jobs.runClose());
      }

      Map<String, IntentStatus> states(_Rig rig) => <String, IntentStatus>{
        for (final FakeIntentRecord r in rig.ledger.records.values)
          r.row.symbol: r.status,
      };

      test(
        '마감은 끝까지 돈다 — 그 주문만 결과 모름(P0 한 번) · 다른 계좌는 적힌다 · 계획 정리도 한다',
        () async {
          final (_Rig rig, _, JobRun<KrOrderCloseReport> close) = await oddDay(
            <DailyFillRow>[_row(_d1, qty: 10, cum: 12)],
          );
          expect(close.status, JobStatus.success);
          expect(states(rig), <String, IntentStatus>{
            '133690': IntentStatus.unknown,
            _potSym: IntentStatus.filled,
          });
          expect(close.alerts, <String>{AlertCodes.orderOutcomeUnknown});
          expect(rig.plannedWork.calls, <TradeDate>[_d1]);
          expect(rig.ledger.executions, hasLength(1));
        },
      );

      test('🔴 배치 직후 대사도 끝까지 돈다 — 장부와 다르면 지금처럼 멈춘다(엄격함은 그대로)', () async {
        // 같은 번호의 줄이 둘 — 전에는 대사가 던져 09:10 회차 전체가 실패했다.
        final (_Rig rig, JobRun<KrOrderOpenReport> open, _) = await oddDay(
          <DailyFillRow>[
            _row(_d1, qty: 10, cum: 10),
            _row(_d1, qty: 10, cum: 10),
          ],
        );
        expect(open.status, JobStatus.success);
        expect(open.report!.recon!.action, ReconAction.blocked);
        expect(
          open.report!.recon!.blocking.map(
            (ReconDiff d) => (d.account, d.kind, d.ledger, d.broker),
          ),
          <(String, ReconKind, int, int)>[
            ('pension', ReconKind.fillCount, 0, 10),
          ],
        );
        expect(open.alerts, contains(AlertCodes.reconMismatch));
        expect(rig.ledger.positions[(P0sStrategyIds.pot, _potSym)], 3);
      });

      test('다음 날 다른 종목 주문은 그대로 나간다 · 이상한 주문은 다시 내지 않는다', () async {
        final (_Rig rig, _, _) = await oddDay(<DailyFillRow>[
          _row(_d1, qty: 10, cum: 12),
        ]);
        // 사람이 증권사 보유를 보고(이 주문은 체결되지 않았다) 대사 차단을 풀었다.
        rig.ledger.flags.clear();
        final FakeOrderBroker isa = rig.brokers['isa'] = FakeOrderBroker(
          orderDate: _d2,
        )..holdings[_potSym] = 3;
        rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2);
        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[
          OrderTarget(
            logicalDecisionId: 'POT-SMA-2026-11-04',
            strategyId: P0sStrategyIds.pot,
            symbol: _potSym,
            side: OrderSide.buy,
            sizing: const ShareSizing(2),
            instrument: InstrumentKind.etf,
          ),
        ];
        rig.at(_d2, 9, 10);
        final JobRun<KrOrderOpenReport> next = await rig.jobs.runOpen();
        expect(next.status, JobStatus.success);
        expect(next.report!.carry!.targets, isEmpty);
        expect(isa.submitted.single.quantity, 2);
        expect(rig.broker.submitCount, 0);
      });
    });

    test('🔴 알림을 적지 못해도 그 회차는 실패로 남는다(다시 돈다)', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.at(_d1, 9, 10);
      await rig.jobs.runOpen();
      rig.broker.fillsError = StateError('조회 실패');
      rig.alerts.failing = true;
      rig.at(_d1, 15, 45);
      expect((await rig.jobs.runClose()).status, JobStatus.failed);
      expect(rig.runLog.entries.last.status, JobRunStatus.failed);
      expect(only(rig), IntentStatus.submitted);
    });

    group('🔴 지난 날 주문의 결과를 아직 모르면 같은 종목을 내지 않는다(04 §3-1 2.5단계)', () {
      const TradeDate d3 = TradeDate('2026-11-06'); // 금
      const String split = 'SEAS-A-OUT-2026-11-06';

      /// 사흘 분할 9주(3 · 3 · 3) — 마지막 날 = 목표 − 누적 체결(시장가 · 03 §5-3-1).
      Future<OrderTarget> share(_Rig rig, TradeDate today) async {
        final SplitDay day = await seasonalShareToday(
          rig.ledger,
          logicalDecisionId: split,
          strategyId: P0sStrategyIds.sleeveB,
          symbol: '133690',
          target: 9,
          executionDays: const <TradeDate>[_d1, _d2, d3],
          today: today,
        );
        return OrderTarget(
          logicalDecisionId: split,
          strategyId: P0sStrategyIds.sleeveB,
          symbol: '133690',
          side: OrderSide.buy,
          sizing: ShareSizing(day.quantity),
          instrument: InstrumentKind.etf,
          marketOrder: day.marketOrder,
        );
      }

      /// 첫날 3주 체결 · 둘째 날 3주도 실제로는 체결됐는데 그날 조회가 끝내 실패했다.
      Future<_Rig> twoDays() async {
        final _Rig rig = _Rig();
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[await share(rig, _d1)];
        rig.at(_d1, 9, 10);
        await rig.jobs.runOpen();
        rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
          _row(_d1, qty: 3, cum: 3),
        ];
        rig.at(_d1, 15, 45);
        await rig.jobs.runClose();
        rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
          ..holdings['133690'] = 3;
        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[await share(rig, _d2)];
        rig.at(_d2, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.broker.submitted.single.quantity, 3);
        rig.broker.fillsError = StateError('조회 실패');
        rig.at(_d2, 15, 45);
        await rig.jobs.runClose();
        rig.brokers['pension'] = FakeOrderBroker(orderDate: d3)
          ..holdings['133690'] = 6;
        return rig;
      }

      test('마지막 날까지 모르면 0주 · 거부 까닭 = UNKNOWN_UNRESOLVED(이중 매수 0)', () async {
        final _Rig rig = await twoDays();
        // 원장은 3주만 안다 → 몫이 6주로 나온다(실제로 필요한 것은 3주).
        final OrderTarget last = await share(rig, d3);
        expect((last.sizing as ShareSizing).shares, 6);
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[last];
        rig.at(d3, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(open.status, JobStatus.success);
        expect(rig.broker.submitCount, 0);
        final ExecutionOutcome o = open.report!.batch!.outcomes.single;
        expect(o.status, ExecutionStatus.rejected);
        expect(o.message, startsWith('UNKNOWN_UNRESOLVED: '));
        // 스스로 풀리는 막힘이다(월말 계획이면 다음 날 다시 낸다 · R384).
        expect(isTemporaryOrderBlock(o.message), isTrue);
      });

      test('아침에 어제 체결을 적으면 남은 3주만 나간다', () async {
        final _Rig rig = await twoDays();
        rig.broker.fills[_d2.yyyyMmDd] = <DailyFillRow>[
          _row(_d2, qty: 3, cum: 3),
        ];
        rig.at(d3, 7, 5);
        // 앱에서는 재개 가드(`ResumeJob` · R389)가 이 일을 한다 — 실물 = 운영 앱 시험.
        await runFillSync(
          ledger: rig.ledger,
          brokers: rig.brokers,
          tradeDate: _d2,
          nowUtc: rig.clock,
          dayEnd: true,
          costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
          keepOpenOnFailure: true,
        );
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[await share(rig, d3)];
        rig.at(d3, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.broker.submitted.single.quantity, 3);
      });

      test('다른 종목 · 다른 전략은 막지 않는다 · 매도도 같은 종목이면 막는다', () async {
        final _Rig rig = await twoDays();
        rig.ledger.positions[(P0sStrategyIds.pot, _potSym)] = 3;
        rig.broker.holdings[_potSym] = 3;
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[
          _potTarget(side: OrderSide.sell),
          OrderTarget(
            logicalDecisionId: 'BAND-B-2026-11-06',
            strategyId: P0sStrategyIds.sleeveB,
            symbol: '133690',
            side: OrderSide.sell,
            sizing: const ShareSizing(1),
            instrument: InstrumentKind.etf,
          ),
        ];
        rig.at(d3, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.broker.submitted.single.symbol, _potSym);
      });

      test('같은 종목이라도 다른 전략의 주문은 막지 않는다(범위 = 시장 · 종목 · 전략)', () async {
        final _Rig rig = await twoDays();
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[
          OrderTarget(
            logicalDecisionId: 'POT-SMA-2026-11-05',
            strategyId: P0sStrategyIds.pot,
            symbol: '133690',
            side: OrderSide.buy,
            sizing: const ShareSizing(2),
            instrument: InstrumentKind.etf,
          ),
        ];
        rig.at(d3, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.broker.submitted.single.quantity, 2);
      });

      test('같은 전략이라도 다른 종목은 막지 않는다', () async {
        final _Rig rig = await twoDays();
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[
          OrderTarget(
            logicalDecisionId: 'B-SMA-2026-11-05',
            strategyId: P0sStrategyIds.sleeveB,
            symbol: _potSym,
            side: OrderSide.buy,
            sizing: const ShareSizing(2),
            instrument: InstrumentKind.etf,
          ),
        ];
        rig.at(d3, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.broker.submitted.single.quantity, 2);
      });

      test('🔴 접수 결과를 모르는 주문(주문번호 없음 · UNKNOWN)은 전과 같이 같은 종목을 막는다', () async {
        final _Rig rig = _Rig();
        rig.broker.script.add(const FakeUnknown());
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(3)];
        rig.at(_d1, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.ledger.records.values.single.status, IntentStatus.unknown);
        // 열린 의도가 아니라서 지난 날 살피기에는 안 잡힌다 — 원장의 답이 막는다.
        expect(await rig.ledger.openIntents(_d1), isEmpty);
        rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2);
        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[
          OrderTarget(
            logicalDecisionId: 'B-SMA-2026-11-02',
            strategyId: P0sStrategyIds.sleeveB,
            symbol: '133690',
            side: OrderSide.buy,
            sizing: const ShareSizing(3),
            instrument: InstrumentKind.etf,
          ),
        ];
        rig.at(_d2, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(rig.broker.submitCount, 0);
        expect(
          open.report!.batch!.outcomes.single.message,
          startsWith('UNKNOWN_UNRESOLVED: '),
        );
      });

      test('🔴 하루 주문 수 한도는 원장이 센 수로 막는다', () async {
        final _Rig rig = await twoDays();
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[
          for (int i = 0; i <= _limits.maxOrdersPerDay; i++)
            OrderTarget(
              logicalDecisionId: 'B-SMA-CAP-$i',
              strategyId: P0sStrategyIds.sleeveB,
              symbol: '${200000 + i}',
              side: OrderSide.buy,
              sizing: const ShareSizing(1),
              instrument: InstrumentKind.etf,
            ),
        ];
        rig.at(d3, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(rig.broker.submitCount, _limits.maxOrdersPerDay);
        final ExecutionOutcome last = open.report!.batch!.outcomes.last;
        expect(last.status, ExecutionStatus.rejected);
        expect(last.message, startsWith('SAF-401'));
      });

      test('🔴 의도를 적은 뒤 킬스위치가 켜지면 SKIPPED 로 원장에 남는다 · 주문 0', () async {
        final _Rig rig = await twoDays();
        rig.ledger.failOn = (String method) {
          if (method == 'insertIntent') rig.ledger.killSwitch = true;
          return null;
        };
        rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[_potTarget()];
        rig.at(d3, 9, 10);
        await rig.jobs.runOpen();
        expect(rig.broker.submitCount, 0);
        expect(rig.ledger.records.values.last.status, IntentStatus.skipped);
      });

      test('🔴 지난 날 주문이 열려 있어도 다른 관문 · 기록은 원장 그대로다', () async {
        // 관문 하나씩 세우고 열린 주문과 무관한 매수 하나를 낸다 → 그 관문의 까닭으로 거부.
        for (final (void Function(FakeOrderLedger l) arm, String why)
            in <(void Function(FakeOrderLedger), String)>[
              ((FakeOrderLedger l) => l.killSwitch = true, 'KILL_SWITCH'),
              (
                (FakeOrderLedger l) => l.breaker = BreakerLevel.stopped,
                'BREAKER_STOPPED',
              ),
              (
                (FakeOrderLedger l) => l.flags.add(FlagIds.reconMismatch),
                'SAF-407: RECON_MISMATCH',
              ),
              (
                (FakeOrderLedger l) => l.journalMissingValue = true,
                'SAF-407: JOURNAL_MISSING',
              ),
              (
                (FakeOrderLedger l) => l.tierBUnjudgedValue = true,
                'SAF-407: TIER_B_UNJUDGED',
              ),
              (
                (FakeOrderLedger l) => l.registeredStrategies.clear(),
                'SAF-406',
              ),
            ]) {
          final _Rig rig = await twoDays();
          arm(rig.ledger);
          rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[_potTarget()];
          rig.at(d3, 9, 10);
          final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
          final ExecutionOutcome o = open.report!.batch!.outcomes.single;
          expect((why, rig.broker.submitCount), (why, 0));
          expect(o.status, ExecutionStatus.rejected);
          expect(o.message, contains(why));
        }
        // 접수 뒤 기록 — 거절 · 결과 불명 · 판정 날짜도 원장까지 간다.
        for (final (FakeSubmitStep step, IntentStatus status)
            in <(FakeSubmitStep, IntentStatus)>[
              (const FakeReject('40310000', '거절(시험)'), IntentStatus.rejected),
              (const FakeUnknown(), IntentStatus.unknown),
              (const FakeAccept(), IntentStatus.submitted),
            ]) {
          final _Rig rig = await twoDays();
          rig.broker.script.add(step);
          rig.targets.byDay[d3.yyyyMmDd] = <OrderTarget>[_potTarget()];
          rig.at(d3, 9, 10);
          await rig.jobs.runOpen();
          expect(rig.ledger.records.values.last.status, status);
          expect(rig.ledger.lastTierBDate, d3);
        }
      });

      test('이월 상한(3세션) 안의 지난 날은 모두 본다', () async {
        final _Rig rig = _Rig();
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
        rig.at(_d1, 9, 10);
        await rig.jobs.runOpen();
        const TradeDate later = TradeDate('2026-11-09'); // 세 세션 뒤(월)
        rig.brokers['pension'] = FakeOrderBroker(orderDate: later);
        rig.targets.byDay[later.yyyyMmDd] = <OrderTarget>[_target(1)];
        rig.at(later, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(rig.broker.submitCount, 0);
        expect(
          open.report!.batch!.outcomes.single.message,
          startsWith('UNKNOWN_UNRESOLVED: '),
        );
      });
    });
  });

  group('🆕 R417(미결 537 · 538) — 같은 날 다시 도는 배치는 앞서 낸 주문부터 확인한다', () {
    IntentStatus of(_Rig rig, String symbol) => rig.ledger.records.values
        .singleWhere((FakeIntentRecord r) => r.row.symbol == symbol)
        .status;

    /// 09:10 배치가 첫 주문(10주)만 내고 끊긴 뒤 09:20 에 다시 깨어난다 — 둘째 주문(POT)은 아직 안 나갔다.
    Future<_Rig> interrupted({
      FakeSubmitStep? step,
      KrOrderConfig? config,
    }) async {
      final _Rig rig = _Rig(config: config);
      if (step != null) rig.broker.script.add(step);
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.at(_d1, 9, 10);
      await rig.jobs.runOpen();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
        _target(10),
        _potTarget(),
      ];
      rig.alerts.sent.clear();
      rig.at(_d1, 9, 20);
      return rig;
    }

    void bought(_Rig rig) => rig.broker
      ..holdings['133690'] = 10
      ..fills[_d1.yyyyMmDd] = <DailyFillRow>[
        _row(
          _d1,
          qty: 10,
          cum: 10,
          price: rig.ledger.records.values.first.row.limitPrice,
        ),
      ];

    test('🔴 방금 산 것을 장부에 적은 뒤에 남은 주문을 낸다(하루 손실로 보이지 않는다)', () async {
      final _Rig rig = await interrupted();
      bought(rig);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.success);
      expect(rig.heldAtLimit[_potSym], 10);
      expect(rig.ledger.executions, hasLength(1));
      expect(
        rig.broker.submitted.map((BrokerOrderRequest q) => q.symbol),
        <String>['133690', _potSym],
      );
    });

    test('🔴 앞서 낸 주문의 체결을 못 읽음 = 남은 주문 0 · 회차 실패 · P1 → 다음 깨어남이 낸다', () async {
      final _Rig rig = await interrupted();
      bought(rig);
      rig.broker.fillsError = StateError('조회 실패');
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.failed);
      expect(rig.runLog.entries.last.status, JobRunStatus.failed);
      expect(rig.broker.submitCount, 1);
      expect(rig.ledger.records, hasLength(1)); // 거부로 적지 않았다 — 그 달 계획에 남는다.
      expect(rig.alerts.sent.single.$1, 'live-auto-kr_order');
      expect(rig.alerts.sent.single.$2, <String>{AlertCodes.staleOrdersHeld});
      // 🔴 바깥으로 나가는 핑 글자에 계좌 별칭 · 원문 오류를 싣지 않는다.
      expect(rig.beat.pings.last.$3, isNot(contains('pension')));
      expect(rig.beat.pings.last.$3, isNot(contains('Bad state')));

      rig.broker.fillsError = null;
      rig.at(_d1, 9, 40);
      expect((await rig.jobs.runOpen()).status, JobStatus.success);
      expect(rig.broker.submitCount, 2);
      expect(rig.heldAtLimit[_potSym], 10);
    });

    group('앞서 낸 매수가 아직 체결 전(미결 584) — 그 돈이 예수금에 남아 보인다', () {
      void waiting(_Rig rig, int cum) => rig.broker.fills[_d1.yyyyMmDd] =
          <DailyFillRow>[_row(_d1, qty: 10, cum: cum)];

      test('🔴 같은 계좌의 남은 매수를 미룬다 · 회차 실패 · P1 → 체결된 뒤 다음 깨어남이 낸다', () async {
        for (final int cum in <int>[0, 4]) {
          final _Rig rig = await interrupted();
          waiting(rig, cum);
          final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
          expect(r.status, JobStatus.failed, reason: '$cum주 체결');
          expect(rig.broker.submitCount, 1);
          expect(rig.ledger.records, hasLength(1)); // 거부로 적지 않았다.
          expect(rig.alerts.sent.single.$2, <String>{
            AlertCodes.staleOrdersHeld,
          });

          bought(rig);
          rig.at(_d1, 9, 30);
          expect((await rig.jobs.runOpen()).status, JobStatus.success);
          expect(rig.broker.submitCount, 2);
        }
      });

      test('그 계좌에 살 것이 없다(매도만 남음) = 미루지 않는다', () async {
        final _Rig sell = await interrupted();
        waiting(sell, 0);
        sell.ledger.positions[(P0sStrategyIds.pot, _potSym)] = 3;
        sell.broker.holdings[_potSym] = 3;
        sell.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
          _potTarget(side: OrderSide.sell),
        ];
        expect((await sell.jobs.runOpen()).status, JobStatus.success);
        expect(sell.broker.submitCount, 2);
      });

      test(
        '🔴 모의 = 그대로 낸다(가상 체결은 15:40 뒤에만 나고, 가상 예수금은 기다리는 매수를 이미 뺀다)',
        () async {
          final _Rig rig = await interrupted(
            config: _config(run: RunMode.simInternal),
          );
          waiting(rig, 0);
          expect((await rig.jobs.runOpen()).status, JobStatus.success);
          expect(rig.broker.submitCount, 2);
        },
      );
    });

    // 🆕 R479(01 §8 미결 637) — 전에는 체결을 적다가 던져서 회차가 실패했다. 지금은 던지지 않으므로 여기서 미뤄야 한다: 산 것이 장부에 없는
    // 채로 이어 내면 다른 계좌의 주문까지 하루 손실 한도에 거짓으로 걸려 그달에서 빠진다.
    test(
      '🔴 R479 앞서 낸 주문의 체결 줄을 읽을 수 없다 = 다른 계좌의 남은 주문도 미룬다 → 바로잡히면 낸다',
      () async {
        final _Rig rig = await interrupted(
          config: _config(potAlias: 'isa', types: _types),
        );
        final FakeOrderBroker isa = rig.brokers['isa'] = FakeOrderBroker(
          orderDate: _d1,
          script: <FakeSubmitStep>[const FakeAccept(odno: '0000000101')],
        );
        // 남은 것은 ISA 의 주문뿐이다 — 연금의 매수가 초안에 없어 «체결 전» 규칙(미결 584)은 막지 않는다.
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_potTarget()];
        rig.broker.fills[_d1.yyyyMmDd] = <DailyFillRow>[
          _row(_d1, qty: 10, cum: 12),
        ];
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.status, JobStatus.failed);
        expect(rig.ledger.records, hasLength(1)); // 거부로 적지 않았다.
        expect(isa.submitCount, 0);
        expect(rig.alerts.sent.single.$2, <String>{AlertCodes.staleOrdersHeld});

        bought(rig);
        rig.at(_d1, 9, 30);
        await rig.jobs.runOpen();
        expect(of(rig, '133690'), IntentStatus.filled);
        expect(isa.submitCount, 1);
      },
    );

    test('못 읽었어도 새로 낼 것이 없으면 실패가 아니다', () async {
      final _Rig rig = await interrupted();
      rig.targets.byDay.clear();
      rig.broker.fillsError = StateError('조회 실패');
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.success);
      expect(rig.alerts.sent, isEmpty);
    });

    group('접수 도중 끊긴 주문(나갔는지 모른다)', () {
      Future<_Rig> submitting() async {
        final _Rig rig = await interrupted(step: const FakeUnknown());
        rig.ledger.records.values.single.status = IntentStatus.submitting;
        return rig;
      }

      test('🔴 실제로 샀고 조회에 있다 = 연결 · 체결을 적고 남은 주문을 낸다 · 다시 사지 않는다', () async {
        final _Rig rig = await submitting();
        bought(rig);
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.alerts, isNot(contains(AlertCodes.orderOutcomeUnknown)));
        expect(of(rig, '133690'), IntentStatus.filled);
        expect(rig.heldAtLimit[_potSym], 10);
        expect(rig.broker.submitted.last.symbol, _potSym);
        expect(rig.ledger.records, hasLength(2));
      });

      test('🔴 보유는 늘었는데 조회에 없다 = 남은 주문을 미룬다 · P1', () async {
        final _Rig rig = await submitting();
        rig.broker.holdings['133690'] = 10;
        final int sent = rig.broker.submitCount;
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.status, JobStatus.failed);
        expect(rig.broker.submitCount, sent);
        expect(rig.alerts.sent.single.$2, <String>{
          AlertCodes.staleOrdersHeld,
          AlertCodes.orderOutcomeUnknown,
        });
        expect(of(rig, '133690'), IntentStatus.unknown);
      });

      test('🔴 잔고를 못 읽음 = 미룬다', () async {
        final _Rig rig = await submitting();
        rig.broker.balanceError = StateError('잔고 응답 없음');
        final int sent = rig.broker.submitCount;
        expect((await rig.jobs.runOpen()).status, JobStatus.failed);
        expect(rig.broker.submitCount, sent);
      });

      test('나가지 않았다(보유 그대로) = 그 종목은 다시 내지 않고 남은 주문만 낸다', () async {
        final _Rig rig = await submitting();
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.status, JobStatus.success);
        // 🔴 여기서 «접수 도중»이 «결과 모름»으로 바뀌면 다음 날 재개는 끊긴 줄 모른다 → 지금 말한다.
        expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
        expect(rig.broker.submitted.last.symbol, _potSym);
        expect(of(rig, '133690'), IntentStatus.unknown);
        expect(rig.ledger.records, hasLength(2));
      });

      test('응답을 못 받고 알리기 전에 끊겼다(이미 «결과 모름») = 다시 도는 회차가 말한다', () async {
        final _Rig rig = await interrupted(step: const FakeUnknown());
        expect(
          (await rig.jobs.runOpen()).alerts,
          contains(AlertCodes.orderOutcomeUnknown),
        );
      });
    });

    test('지난 날의 모르는 주문은 여기서 막지 않는다(아침 대사 · 재개가 맡는다)', () async {
      final _Rig rig = await interrupted(step: const FakeUnknown());
      rig.brokers['pension'] = FakeOrderBroker(orderDate: _d2)
        ..holdings['133690'] = 10;
      rig.targets.byDay
        ..clear()
        ..[_d2.yyyyMmDd] = <OrderTarget>[_potTarget()];
      rig.at(_d2, 9, 10);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(of(rig, '133690'), IntentStatus.unknown);
      expect(r.status, JobStatus.success);
      expect(r.alerts, isNot(contains(AlertCodes.orderOutcomeUnknown)));
      expect(rig.broker.submitted.single.symbol, _potSym);
    });

    group('🆕 R433(미결 575 ⓐ) — 한도에 쓸 계좌 값을 첫 주문 앞에 한 번 모은다', () {
      _Rig two() {
        final _Rig rig = _Rig();
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
          _target(10),
          _potTarget(),
        ];
        rig.at(_d1, 9, 10);
        return rig;
      }

      test(
        '🔴 못 모으면 하나도 내지 않고 거부로도 적지 않는다 · 회차 실패 · P1 → 다음 깨어남이 한 벌을 낸다',
        () async {
          final _Rig rig = two()..limitInputsError = StateError('isa 잔고 응답 없음');
          final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
          expect(r.status, JobStatus.failed);
          expect(rig.broker.submitCount, 0);
          expect(rig.ledger.records, isEmpty);
          expect(rig.alerts.sent.single.$1, 'live-auto-kr_order');
          expect(rig.alerts.sent.single.$2, <String>{
            AlertCodes.staleOrdersHeld,
          });
          // 🔴 바깥으로 나가는 핑 글자에 계좌 별칭 · 원문 오류를 싣지 않는다.
          expect(rig.beat.pings.last.$3, isNot(contains('isa')));
          expect(rig.beat.pings.last.$3, isNot(contains('Bad state')));

          rig.limitInputsError = null;
          rig.at(_d1, 9, 30);
          expect((await rig.jobs.runOpen()).status, JobStatus.success);
          expect(
            rig.broker.submitted.map((BrokerOrderRequest q) => q.symbol),
            unorderedEquals(<String>['133690', _potSym]),
          );
          expect(rig.ledger.records, hasLength(2));
        },
      );

      test('첫 주문 앞에 한 번 · 낼 것이 없으면 묻지 않는다', () async {
        final _Rig rig = two();
        await rig.jobs.runOpen();
        expect(rig.collected, <(TradeDate, int)>[(_d1, 0)]);
        final _Rig idle = _Rig()..limitInputsError = StateError('응답 없음');
        idle.at(_d1, 9, 10);
        expect((await idle.jobs.runOpen()).status, JobStatus.success);
        expect(idle.collected, isEmpty);
      });
    });

    group('🆕 R471(미결 651 ①) — 첫 주문 앞에서 주문 권한을 한 번 확인한다', () {
      _Rig two() {
        final _Rig rig = _Rig();
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
          _target(10),
          _potTarget(),
        ];
        rig.at(_d1, 9, 10);
        return rig;
      }

      test(
        '🔴 서버가 답하지 않으면 하나도 내지 않고 거부로도 적지 않는다 · 회차 실패 · P1 → 다음 깨어남이 한 벌을 낸다',
        () async {
          final _Rig rig = two()..lease.verdict = LeaseVerdict.unknown;
          final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
          expect(r.status, JobStatus.failed);
          expect(rig.broker.submitCount, 0);
          expect(rig.ledger.records, isEmpty);
          expect(rig.alerts.sent, hasLength(1));
          expect(rig.alerts.sent.single.$2, <String>{
            AlertCodes.staleOrdersHeld,
          });
          expect(rig.beat.pings.last.$2, PingStatus.fail);
          expect(rig.beat.pings.last.$3, contains('주문 권한'));

          rig.lease.verdict = LeaseVerdict.valid;
          rig.at(_d1, 9, 30);
          expect((await rig.jobs.runOpen()).status, JobStatus.success);
          expect(
            rig.broker.submitted.map((BrokerOrderRequest q) => q.symbol),
            unorderedEquals(<String>['133690', _potSym]),
          );
          expect(rig.ledger.records, hasLength(2));
        },
      );

      test('한 번 답이 없으면 곧바로 한 번만 더 묻는다(R433 과 같은 규칙)', () async {
        final _Rig rig = two()..lease.script.add(LeaseVerdict.unknown);
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect(rig.broker.submitCount, 2);
        // 앞 확인 둘 + 주문마다 둘(0단계 · 접수 직전).
        expect(rig.lease.calls, 6);
      });

      test('🔴 «무효»는 서버의 답이다 — 미루지 않고 지금처럼 거부로 적는다', () async {
        final _Rig rig = two()..lease.verdict = LeaseVerdict.invalid;
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(r.status, JobStatus.success);
        expect(rig.broker.submitCount, 0);
        expect(
          rig.ledger.records.values.map((FakeIntentRecord i) => i.status),
          everyElement(IntentStatus.rejected),
        );
        expect(rig.ledger.records, hasLength(2));
      });

      test('낼 것이 없으면 묻지 않는다', () async {
        final _Rig idle = _Rig()..lease.verdict = LeaseVerdict.unknown;
        idle.at(_d1, 9, 10);
        expect((await idle.jobs.runOpen()).status, JobStatus.success);
        expect(idle.lease.calls, 0);
      });
    });

    test('🔴 538 — 계좌를 못 읽어 통째로 보류한 날 = P1 `STALE_ORDERS_HELD`', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.broker.cashError = StateError('잔고 응답 없음');
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.report!.batch!.held, isNotEmpty);
      expect(rig.broker.submitCount, 0);
      expect(r.alerts, contains(AlertCodes.staleOrdersHeld));
    });

    test('보류가 없으면 그 알림도 없다', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.at(_d1, 9, 10);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 1);
      expect(r.alerts, isNot(contains(AlertCodes.staleOrdersHeld)));
    });
  });

  group('🆕 R417(미결 535 ⓑ) — 하루를 놓쳐도 셋째 세션까지는 못 산 몫을 다시 낸다', () {
    const TradeDate d3 = TradeDate('2026-11-06'); // 금
    const TradeDate d4 = TradeDate('2026-11-09'); // 월

    /// [day] 09:10 배치 → 15:45 마감. [fill] = 그날 체결(주) · 낸 수량을 돌려준다(null = 안 냈다).
    Future<int?> day(_Rig rig, TradeDate day, {required int fill}) async {
      final int held = rig.ledger.positions.values.fold<int>(
        0,
        (int a, int b) => a + b,
      );
      rig.brokers['pension'] = FakeOrderBroker(orderDate: day)
        ..holdings['133690'] = held;
      rig.at(day, 9, 10);
      await rig.jobs.runOpen();
      final int? qty = rig.broker.submitted.isEmpty
          ? null
          : rig.broker.submitted.single.quantity;
      if (qty != null) {
        rig.broker.fills[day.yyyyMmDd] = <DailyFillRow>[
          _row(day, qty: qty, cum: fill),
        ];
        rig.at(day, 15, 45);
        await rig.jobs.runClose();
      }
      return qty;
    }

    Future<_Rig> first() async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      expect(await day(rig, _d1, fill: 6), 10);
      return rig;
    }

    test('🔴 둘째 날 폰이 꺼졌어도 셋째 날 남은 4주를 낸다 · 넷째 날은 없다', () async {
      final _Rig rig = await first();
      expect(await day(rig, d3, fill: 1), 4);
      expect(await day(rig, d4, fill: 0), isNull);
    });

    test('🔴 둘째 날 이미 다시 냈으면 셋째 날은 그날 못 산 몫만(첫날 몫을 두 번 사지 않는다)', () async {
      final _Rig rig = await first();
      expect(await day(rig, _d2, fill: 1), 4);
      expect(await day(rig, d3, fill: 0), 3);
      expect(await day(rig, d4, fill: 0), isNull);
    });

    test(
      '🆕 R433(미결 575 ⓑ) 🔴 둘째 날 주문 권한을 못 물어 막혔으면 셋째 날 남은 4주를 낸다 · 넷째 날은 없다',
      () async {
        final _Rig rig = await first();
        // 🆕 R471 — 회차 앞 확인은 됐고 그 주문을 낼 때 끊겼다(앞에서 끊기면 회차가 미뤄지고 행이 남지 않는다).
        rig.lease
          ..script.add(LeaseVerdict.valid)
          ..verdict = LeaseVerdict.unknown;
        expect(await day(rig, _d2, fill: 0), isNull);
        expect(rig.ledger.records, hasLength(2));
        rig.lease.verdict = LeaseVerdict.valid;
        expect(await day(rig, d3, fill: 4), 4);
        expect(await day(rig, d4, fill: 0), isNull);
        expect(rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')], 10);
      },
    );

    test('둘째 · 셋째 날을 다 놓치면 넷째 날 다시 내지 않는다(상한이 늘지 않는다)', () async {
      final _Rig rig = await first();
      expect(await day(rig, d4, fill: 0), isNull);
    });
  });

  group('🆕 R435(미결 578) — 같은 계좌의 매도가 팔린 만큼 사고, 덜 팔려 못 산 몫은 다음 날 낸다', () {
    const TradeDate d3 = TradeDate('2026-11-06'); // 금
    const TradeDate d4 = TradeDate('2026-11-09'); // 월
    const String gold = '411060';

    // 10주씩 — 금을 팔아 QQQ 를 산다(현금 0 · 두 종목 값이 같다).
    OrderTarget sellGold() => OrderTarget(
      logicalDecisionId: 'B-SMA-2026-10-30',
      strategyId: P0sStrategyIds.sleeveB,
      symbol: gold,
      side: OrderSide.sell,
      sizing: const ShareSizing(10),
      instrument: InstrumentKind.etf,
    );

    _Rig rigOf({RunMode run = RunMode.live}) {
      final _Rig rig = _Rig(config: _config(run: run));
      rig.ledger.positions[(P0sStrategyIds.sleeveB, gold)] = 10;
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[sellGold(), _target(10)];
      return rig;
    }

    int bought(_Rig rig) => rig.broker.submitted
        .where((BrokerOrderRequest r) => r.side == OrderSide.buy)
        .fold(0, (int a, BrokerOrderRequest r) => a + r.quantity);

    int wait5(_Rig rig) =>
        rig.sleeps.where((Duration d) => d == kSellWaitInterval).length;

    // [day] 의 증권사 — [cash] = 아침 예수금 · [soldAt] 번째 체결조회 때 금이 [sold] 주 팔린다.
    _SellingBroker open(
      _Rig rig,
      TradeDate day, {
      String cash = '0',
      int sold = 0,
      int soldAt = 0,
    }) {
      final _SellingBroker b = _SellingBroker(
        day: day,
        cash: _d(cash),
        sold: sold,
        soldAt: soldAt,
      );
      for (final MapEntry<(String, String), int> e
          in rig.ledger.positions.entries) {
        b.holdings[e.key.$2] = e.value;
      }
      rig.brokers['pension'] = b;
      rig.at(day, 9, 10);
      return b;
    }

    // 낸 매수를 모두 체결시키고([buysFill]) 마감한다 · 그날 끝 예수금.
    Future<Decimal> close(
      _Rig rig,
      TradeDate day, {
      bool buysFill = true,
    }) async {
      final _SellingBroker b = rig.broker as _SellingBroker;
      if (buysFill) b.fillBuys();
      rig.at(day, 15, 45);
      final JobRun<KrOrderCloseReport> c = await rig.jobs.runClose();
      expect(c.status, JobStatus.success);
      return b.cashKrw;
    }

    int held(_Rig rig) =>
        rig.ledger.positions[(P0sStrategyIds.sleeveB, '133690')] ?? 0;

    test('🔴 실전 — 기다리는 사이 다 팔리면 그날 다 산다(5초마다 · 상한 30초)', () async {
      final _Rig rig = rigOf();
      open(rig, _d1, cash: '20000', sold: 10, soldAt: 5);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(r.status, JobStatus.success);
      expect(bought(rig), 10);
      expect(wait5(rig), inInclusiveRange(1, kSellWaitAttempts));
      expect(r.note, isNot(contains('넘김')));
    });

    test('🔴 실전 — 첫날 3주만 팔리면 3주만 사고, 남은 7주를 다음 날 이월로 산다 · 합 = 10주', () async {
      final _Rig rig = rigOf();
      open(rig, _d1, cash: '20000', sold: 3, soldAt: 3);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect((bought(rig), wait5(rig)), (3, kSellWaitAttempts));
      expect(r.note, contains('넘김 1'));
      expect(r.alerts, isEmpty);
      final Decimal cash = await close(rig, _d1);
      expect(held(rig), 3);

      // 둘째 날 — 안 팔린 금 7주와 못 산 7주가 함께 이월된다.
      rig.sleeps.clear();
      final _SellingBroker b = open(
        rig,
        _d2,
        cash: '$cash',
        sold: 7,
        soldAt: 3,
      );
      await rig.jobs.runOpen();
      expect(b.submitted.first.side, OrderSide.sell);
      expect((b.submitted.first.quantity, bought(rig)), (7, 7));
      await close(rig, _d2);
      expect(held(rig), 10);

      // 셋째 날 — 더 낼 것이 없다.
      open(rig, d3);
      await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 0);
    });

    test('🔴 산 3주도 안 팔려 실효되면 — 다음 날 실효 3주와 못 산 7주를 한 주문으로 낸다(10주 · 둘 중 하나가 사라지지 않는다)', () async {
      final _Rig rig = rigOf();
      open(rig, _d1, cash: '20000', sold: 3, soldAt: 3);
      await rig.jobs.runOpen();
      expect(bought(rig), 3);
      final Decimal cash = await close(rig, _d1, buysFill: false);
      expect(held(rig), 0);
      final _SellingBroker b = open(
        rig,
        _d2,
        cash: '$cash',
        sold: 7,
        soldAt: 3,
      );
      await rig.jobs.runOpen();
      expect(
        <(OrderSide, int)>[
          for (final BrokerOrderRequest r in b.submitted) (r.side, r.quantity),
        ],
        <(OrderSide, int)>[(OrderSide.sell, 7), (OrderSide.buy, 10)],
      );
      await close(rig, _d2);
      expect(held(rig), 10);
      open(rig, d3);
      await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 0);
    });

    test('🔴 R430 — 같은 날 09:30 · 10:30 에 다시 돌아도 더 사지 않고 넘긴 몫도 그대로다', () async {
      final _Rig rig = rigOf();
      final _SellingBroker b = open(
        rig,
        _d1,
        cash: '20000',
        sold: 3,
        soldAt: 3,
      );
      await rig.jobs.runOpen();
      b.fillSells(10); // 그사이 다 팔렸다.
      for (final (int h, int m) in <(int, int)>[(9, 30), (10, 30)]) {
        rig.at(_d1, h, m);
        await rig.jobs.runOpen();
      }
      expect(bought(rig), 3);
      final Decimal cash = await close(rig, _d1);
      open(rig, _d2, cash: '$cash');
      await rig.jobs.runOpen();
      expect(bought(rig), 7);
      rig.at(_d2, 9, 30);
      await rig.jobs.runOpen();
      expect(bought(rig), 7);
    });

    test('셋째 세션까지 못 팔면 넷째 날은 사지도 팔지도 않는다(상한이 늘지 않는다)', () async {
      final _Rig rig = rigOf();
      for (final TradeDate d in <TradeDate>[_d1, _d2, d3]) {
        final _SellingBroker b = open(rig, d, cash: '20000');
        await rig.jobs.runOpen();
        expect(b.submitted.single.side, OrderSide.sell, reason: d.yyyyMmDd);
        await close(rig, d);
      }
      open(rig, d4);
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 0);
      expect(
        <(OrderSide, int)>[
          for (final ExpiredIntent e in r.report!.carry!.dropped)
            (e.side, e.expiredQty),
        ],
        unorderedEquals(<(OrderSide, int)>[
          (OrderSide.sell, 10),
          (OrderSide.buy, 10),
        ]),
      );
      expect(held(rig), 0);
    });

    test(
      '🔴 R434 — 이어 파는 계절 청산과 겹쳐도: 넘긴 매수는 한 번만, 다시 파는 몫은 그날 계획이 맡는다',
      () async {
        OrderTarget exit(int shares) => OrderTarget(
          logicalDecisionId: 'SEAS-A-OUT-2026-11-04',
          strategyId: P0sStrategyIds.sleeveB,
          symbol: gold,
          side: OrderSide.sell,
          sizing: ShareSizing(shares),
          instrument: InstrumentKind.etf,
        );
        final _Rig rig = rigOf();
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[exit(10), _target(10)];
        open(rig, _d1, cash: '20000', sold: 4, soldAt: 3);
        await rig.jobs.runOpen();
        expect(bought(rig), 4);
        final Decimal cash = await close(rig, _d1);
        // 둘째 날 — 계절은 이월이 아니라 그날 셈이 남은 6주를 다시 판다.
        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[exit(6)];
        final _SellingBroker b = open(
          rig,
          _d2,
          cash: '$cash',
          sold: 6,
          soldAt: 4,
        );
        await rig.jobs.runOpen();
        expect(
          <(OrderSide, int)>[
            for (final BrokerOrderRequest r in b.submitted)
              (r.side, r.quantity),
          ],
          <(OrderSide, int)>[(OrderSide.sell, 6), (OrderSide.buy, 6)],
        );
        await close(rig, _d2);
        expect(held(rig), 10);
        open(rig, d3);
        await rig.jobs.runOpen();
        expect(rig.broker.submitCount, 0);
      },
    );

    test('🔴 R452(미결 583 ⓑ) — 팔 종목의 시세가 하루 비면 가진 돈으로 2주를 사고, 나머지 8주는 이튿날 그것이 팔린 뒤 산다', () async {
      final _Rig rig = rigOf();
      rig.quotes.empty.add(gold);
      open(rig, _d1, cash: '400000');
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect((bought(rig), r.note!.contains('넘김 1')), (2, true));
      final Decimal cash = await close(rig, _d1);
      // 그 매도는 월말 계획이 이튿날 다시 낸다(행이 없는 대상).
      rig.quotes.empty.clear();
      rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[sellGold()];
      final _SellingBroker b = open(
        rig,
        _d2,
        cash: '$cash',
        sold: 10,
        soldAt: 3,
      );
      await rig.jobs.runOpen();
      expect((b.submitted.first.side, bought(rig)), (OrderSide.sell, 8));
      await close(rig, _d2);
      expect(held(rig), 10);
      open(rig, d3, cash: '4000000');
      await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 0);
    });

    test(
      '🔴 R452(미결 616) — 매도가 취소돼 넘긴 10주를 돈이 있는 만큼 나눠 산다(2주 → 8주) · 넷째 날은 없다',
      () async {
        final _Rig rig = rigOf();
        final _SellingBroker first = open(rig, _d1, cash: '20000');
        await rig.jobs.runOpen();
        expect(bought(rig), 0);
        first.cancelSells();
        await close(rig, _d1);
        for (final (TradeDate day, String cash, int now)
            in <(TradeDate, String, int)>[
              (_d2, '400000', 2),
              (d3, '4000000', 8),
              (d4, '4000000', 0),
            ]) {
          open(rig, day, cash: cash);
          await rig.jobs.runOpen();
          expect(bought(rig), now, reason: day.yyyyMmDd);
          await close(rig, day);
        }
        expect(held(rig), 10);
      },
    );

    group('🆕 R478(미결 619 ⓑ) — 매도만 내고 꺼졌다 켜졌는데 판 돈이 아직 예수금에 안 보인다', () {
      // 09:10 매도만 내고 꺼짐 → 다 팔림(돈은 [late] 면 아직) → 09:20 다시.
      // [before] = 전일 평가. 한도 입력은 모을 때의 장부 보유 · 예수금으로 센다(`LimitInputsCollector` 와 같은 셈).
      Future<(_Rig, _SellingBroker)> killed({
        RunMode run = RunMode.live,
        bool late = true,
        String? before = '2133150',
      }) async {
        final _Rig rig = rigOf(run: run);
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[sellGold()];
        final _SellingBroker b = open(rig, _d1, cash: '400000')
          ..cashLags = late;
        if (before != null) {
          int seen = 0;
          late LimitInputs inputs;
          rig.limitOf = (OrderIntentDraft d) {
            if (seen != rig.collected.length) {
              seen = rig.collected.length;
              inputs = LimitInputs(
                holdings: <LedgerHolding>[
                  for (final MapEntry<(String, String), int> e
                      in rig.ledger.positions.entries)
                    LedgerHolding(e.key.$1, e.key.$2, e.value),
                ],
                prices: <String, Decimal>{
                  for (final String s in <String>[gold, '133690'])
                    s: _d('173315'),
                },
                cashKrw: rig.broker.cashKrw,
                previousEquity: _d(before),
                flowsToday: Decimal.zero,
                riskSymbols: const <String>{},
              );
            }
            return limitStateOf(inputs, d);
          };
        }
        await rig.jobs.runOpen();
        expect(b.submitted.single.side, OrderSide.sell);
        b.fillSells(10);
        rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
          sellGold(),
          _target(10),
        ];
        rig.alerts.sent.clear();
        rig.at(_d1, 9, 20);
        return (rig, b);
      }

      List<String?> rejected(_Rig rig) => <String?>[
        for (final FakeIntentRecord r in rig.ledger.records.values)
          if (r.status == IntentStatus.rejected) r.errorMessage,
      ];

      test('🔴 하루 손실로 잘못 보이면 거부하지 않고 미룬다 → 돈이 보이는 09:30 에 다 산다', () async {
        final (_Rig rig, _SellingBroker b) = await killed();
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect(rejected(rig), isEmpty);
        expect(r.status, JobStatus.failed);
        expect(rig.alerts.sent.single.$2, <String>{AlertCodes.staleOrdersHeld});
        // 🔴 바깥으로 나가는 핑 글자에 계좌 별칭을 싣지 않는다.
        expect(rig.beat.pings.last.$3, contains('판 금액'));
        expect(rig.beat.pings.last.$3, isNot(contains('pension')));
        expect((bought(rig), rig.ledger.records.length), (0, 1));

        b.pay();
        rig.at(_d1, 9, 30);
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect((bought(rig), rejected(rig).length), (10, 0));
        rig.at(_d1, 10, 30);
        await rig.jobs.runOpen();
        expect(bought(rig), 10);
      });

      test('🔴 그날 끝까지 안 보이면 다음 날 산다 · 거부로 적히지 않는다', () async {
        final (_Rig rig, _SellingBroker b) = await killed();
        for (final (int h, int m) in <(int, int)>[(9, 20), (9, 30), (10, 30)]) {
          rig.at(_d1, h, m);
          expect((await rig.jobs.runOpen()).status, JobStatus.failed);
        }
        expect((bought(rig), rejected(rig).length), (0, 0));
        b.pay();
        final Decimal cash = await close(rig, _d1);
        // 행이 없는 대상은 월말 계획이 이튿날 다시 낸다.
        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[_target(10)];
        open(rig, _d2, cash: '$cash');
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect(bought(rig), 10);
      });

      test('🔴 하루 손실이 진짜면 전과 같이 거부한다 — 판 돈을 더해도 한도 밖이다', () async {
        final (_Rig rig, _SellingBroker _) = await killed(before: '2250000');
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect(bought(rig), 0);
        expect(rejected(rig).single, startsWith('SAF-403'));
      });

      test('사람이 손으로 판 돈은 손실에서 빼 주지 않는다 — 전과 같이 거부한다', () async {
        final (_Rig rig, _SellingBroker b) = await killed(before: '2250000');
        b.fills[_d1.yyyyMmDd]!.add(
          DailyFillRow(
            orderDate: _d1,
            odno: '9000000001',
            isCancelRow: false,
            symbol: gold,
            side: OrderSide.sell,
            orderQty: 10,
            orderPrice: _d('10000'),
            cumFilledQty: 10,
            cumFilledAmount: _d('100000'),
            remainingQty: 0,
          ),
        );
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect(rejected(rig).single, startsWith('SAF-403'));
      });

      test('모의투자는 전과 같다 — 미루지 않는다', () async {
        final (_Rig rig, _SellingBroker _) = await killed(
          run: RunMode.simInternal,
        );
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect(rejected(rig).single, startsWith('SAF-403'));
      });

      test('🔴 돈이 이미 들어와 있으면 미루지 않고 바로 산다 · 더 묻지 않는다', () async {
        final (_Rig rig, _SellingBroker b) = await killed(late: false);
        final int reads = b.fillReads;
        expect((await rig.jobs.runOpen()).status, JobStatus.success);
        expect(bought(rig), 10);
        // 앞서 낸 주문 확인 1 · 첫 주문 앞 1 · 매도 확인 1 · 배치 뒤 대사 2.
        expect(b.fillReads - reads, 5);
      });

      test('오늘 판 것이 없으면 하루 손실은 전과 같이 거부한다', () async {
        final (_Rig rig, _SellingBroker b) = await killed(before: '2300000');
        rig.ledger.positions[(P0sStrategyIds.sleeveB, gold)] = 10;
        rig.targets.byDay[_d2.yyyyMmDd] = <OrderTarget>[_target(1)];
        b.pay();
        open(rig, _d2, cash: '400000');
        await rig.jobs.runOpen();
        expect(rejected(rig).single, startsWith('SAF-403'));
        expect(
          rig.alerts.sent.last.$2,
          isNot(contains(AlertCodes.staleOrdersHeld)),
        );
      });

      test('🔴 판 돈을 확인하려는 체결조회가 막히면 미룬다', () async {
        final (_Rig rig, _SellingBroker b) = await killed();
        final int reads = b.fillReads;
        b.failRead = reads + 2; // 1 = 앞서 낸 주문 확인 · 2 = 판 돈 확인.
        expect((await rig.jobs.runOpen()).status, JobStatus.failed);
        expect((bought(rig), rejected(rig).length), (0, 0));
      });

      test('손실 한도에 안 걸리는 만큼이면 가진 돈만큼 사고 나머지를 다음 날로 넘긴다', () async {
        final (_Rig rig, _SellingBroker b) = await killed(before: null);
        final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
        expect((r.status, r.note!.contains('넘김 1')), (JobStatus.success, true));
        expect((bought(rig), wait5(rig)), (2, 0));
        b.pay();
        final Decimal cash = await close(rig, _d1);
        open(rig, _d2, cash: '$cash');
        await rig.jobs.runOpen();
        expect(bought(rig), 8);
      });

      test(
        '🔴 계획이 돈보다 큰 달 — 아침 예수금을 알면 돈이 들어온 날은 넘기지 않는다 · 모르면 넘기는 쪽',
        () async {
          for (final (OpeningCash Function(TradeDate) opening, int deferred)
              in <(OpeningCash Function(TradeDate), int)>[
                (
                  (TradeDate _) => <String, Decimal>{'pension': _d('400000')},
                  0,
                ),
                (
                  (TradeDate _) => <String, Decimal>{'general': _d('400000')},
                  1,
                ),
                ((TradeDate _) => throw StateError('못 읽음'), 1),
              ]) {
            final (_Rig rig, _SellingBroker _) = await killed(
              before: null,
              late: false,
            );
            rig.openingCash = opening;
            rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[
              sellGold(),
              _target(30),
            ];
            final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
            expect(r.status, JobStatus.success);
            expect(bought(rig), 12);
            expect(r.report!.batch!.deferred, hasLength(deferred));
          }
        },
      );
    });

    test('모의 — 가상 체결은 15:40 뒤에만 난다 = 기다리지 않고 바로 넘긴다 · 다음 날 산다', () async {
      final _Rig rig = rigOf(run: RunMode.simInternal);
      final _SellingBroker b = open(rig, _d1, cash: '20000');
      await rig.jobs.runOpen();
      expect((bought(rig), wait5(rig)), (0, 0));
      b.fillSells(10); // 15:40 가상 체결.
      final Decimal cash = await close(rig, _d1);
      open(rig, _d2, cash: '$cash');
      await rig.jobs.runOpen();
      expect(bought(rig), 10);
    });

    test('🔴 전부 매수인 날(02-01 첫 주문) = 기다림 0 · 넘기는 몫 0', () async {
      final _Rig rig = _Rig();
      rig.targets.byDay[_d1.yyyyMmDd] = <OrderTarget>[_target(10)];
      open(rig, _d1, cash: '400000');
      final JobRun<KrOrderOpenReport> r = await rig.jobs.runOpen();
      expect((bought(rig), wait5(rig)), (2, 0));
      expect(r.report!.batch!.deferred, isEmpty);
      final Decimal cash = await close(rig, _d1);
      open(rig, _d2, cash: '$cash');
      await rig.jobs.runOpen();
      expect(rig.broker.submitCount, 0);
    });
  });

  test('🆕 E15e1 «승격 전 브로커 주문 0» — live × auto × dryRun 이틀 · 목표 있음 = 제출 0 · 회차 SUCCESS · 대사 일치(06 M1-22 · R89 AC9)', () async {
    final _Rig rig = _Rig(config: _config(exec: ExecPolicy.dryRun));
    for (final TradeDate d in <TradeDate>[_d1, _d2]) {
      rig.targets.byDay[d.yyyyMmDd] = <OrderTarget>[_target(10)];
      rig.at(d, 9, 10);
      final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
      expect(open.status, JobStatus.success, reason: d.yyyyMmDd);
      expect(open.check, 'live-auto-kr_order');
      expect(open.report!.recon!.action, ReconAction.matched);
      final List<ExecutionOutcome> outs = open.report!.batch!.outcomes;
      expect(outs, isNotEmpty, reason: d.yyyyMmDd);
      for (final ExecutionOutcome o in outs) {
        expect(o.status, ExecutionStatus.skipped, reason: d.yyyyMmDd);
      }
    }
    expect(rig.broker.submitCount, 0);
    expect(rig.broker.submitted, isEmpty);
    expect(
      <(String, JobRunStatus)>[
        for (final JobRunEntry e in rig.runLog.entries) (e.checkName, e.status),
      ],
      <(String, JobRunStatus)>[
        ('live-auto-kr_order', JobRunStatus.success),
        ('live-auto-kr_order', JobRunStatus.success),
      ],
    );
  });

  group('🆕 E15f5 전환 구간 재생(설계 13 §8 R108 AM5 · SPEC 04 :400 ① «실계좌 첫 주문 = 승격 뒤 첫 배치»)', () {
    test('위저드 조회 → 전환(감시 체크 바꿈) → live dryRun 이틀(리스 유효 = SKIPPED · 모름 = LEASE_INVALID) → 관찰 2일 = 승격 가능 · 승격 판정 = 리스 모름이면 막힘 · 실계좌 제출 내내 0', () async {
      final _Rig rig = _Rig(config: _config(exec: ExecPolicy.dryRun));

      // ① 위저드 S3 · 커밋 직전 조회 = 조회만.
      final LiveAccountProbe p = (await probeLiveAccount(
        alias: 'pension',
        accountMark: 'mark-pension',
        broker: rig.broker,
        today: _d1,
        fetchedAtUtc: _kst(_d1, 8, 0),
      ))!;
      expect((p.holdingsCount, p.activityToday), (0, 0));
      expect(rig.broker.balanceReads, 1);
      expect(rig.broker.submitCount, 0);

      // ② 전환 — 새 live-auto 체크 생성 → 커밋 → 마감 → 옛 sim-auto 체크 멈춤.
      final FakeWatchdogRemote remote = FakeWatchdogRemote(
        initial: <RemoteCheck>[
          for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
            RunMode.simInternal,
            OperatingMode.autoTrade,
          ))
            RemoteCheck(slug: s.slug, status: RemoteCheckStatus.up),
        ],
      );
      final SimToAutoSwitchResult sw = await runSimToAutoSwitch(
        remote: remote,
        newSpecs: watchdogCheckSpecsFor(RunMode.live, OperatingMode.autoTrade),
        newPrefix: 'live-auto',
        oldPrefix: 'sim-auto',
        commit: () async =>
            const SimToAutoSwitchCommit.ok('LIVEOPEN-1', '옮겼습니다.'),
        finish: () async {},
      );
      expect(sw.committed, isTrue);
      final Iterable<RemoteCheck> sims = remote.store.values.where(
        (RemoteCheck c) => c.slug.startsWith('sim-auto-'),
      );
      final Iterable<RemoteCheck> lives = remote.store.values.where(
        (RemoteCheck c) => c.slug.startsWith('live-auto-'),
      );
      expect(sims, hasLength(8));
      expect(
        sims.every((RemoteCheck c) => c.status == RemoteCheckStatus.paused),
        isTrue,
      );
      expect(lives, hasLength(8));
      expect(
        lives.every((RemoteCheck c) => c.status == RemoteCheckStatus.fresh),
        isTrue,
      );
      expect(rig.broker.submitCount, 0);

      // ③ live × auto × dryRun 이틀 — 첫날 리스 유효 · 둘째 날 모름(E11k 전).
      final Map<TradeDate, (LeaseVerdict, ExecutionStatus, String?)> days =
          <TradeDate, (LeaseVerdict, ExecutionStatus, String?)>{
            _d1: (LeaseVerdict.valid, ExecutionStatus.skipped, null),
            _d2: (
              LeaseVerdict.unknown,
              ExecutionStatus.rejected,
              'LEASE_INVALID',
            ),
          };
      for (final MapEntry<TradeDate, (LeaseVerdict, ExecutionStatus, String?)> e
          in days.entries) {
        // 🆕 R471 — 회차 앞 확인은 됐고 그 뒤에 모른다(앞에서 모르면 회차가 미뤄져 판정할 결과가 없다).
        rig.lease
          ..script.add(LeaseVerdict.valid)
          ..verdict = e.value.$1;
        rig.targets.byDay[e.key.yyyyMmDd] = <OrderTarget>[_target(10)];
        rig.at(e.key, 9, 10);
        final JobRun<KrOrderOpenReport> open = await rig.jobs.runOpen();
        expect(open.status, JobStatus.success, reason: e.key.yyyyMmDd);
        expect(open.check, 'live-auto-kr_order');
        final List<ExecutionOutcome> outs = open.report!.batch!.outcomes;
        expect(outs, isNotEmpty);
        for (final ExecutionOutcome o in outs) {
          expect(o.status, e.value.$2, reason: e.key.yyyyMmDd);
          if (e.value.$3 != null) expect(o.message, e.value.$3);
        }
      }
      expect(rig.broker.submitCount, 0);
      expect(rig.broker.submitted, isEmpty);

      // ④ 관찰 판정 — 회차(잡 기록 그대로) + 그날 대사(일치).
      final DateTime since = _kst(_d1, 8, 0);
      final LiveObservationFacts facts = LiveObservationFacts(
        asOfUtc: _kst(_d2, 18, 0),
        runMode: RunMode.live,
        execPolicy: ExecPolicy.dryRun,
        currentSinceUtc: since,
        runs: <LiveObservationRun>[
          for (final JobRunEntry r in rig.runLog.entries)
            LiveObservationRun(
              r.sessionDay.yyyyMmDd,
              r.startedAtUtc,
              succeeded: r.status == JobRunStatus.success,
            ),
        ],
        recons: <LiveObservationRecon>[
          LiveObservationRecon(_kst(_d1, 9, 11), matched: true),
          LiveObservationRecon(_kst(_d2, 9, 11), matched: true),
        ],
        unknownOrders: 0,
        killSwitchActive: false,
        blockingFlags: const <String>[],
      );
      final LiveObservationReport report = judgeLiveObservation(
        facts,
        kr: frozenExchangeCalendar(Market.kr),
        config: LiveObservationConfig(requiredTradingDays: 2),
      );
      expect(report.observedTradingDays, 2);
      expect(report.promotionAvailable, isTrue);

      // ⑤ 승격 판정 — 실전 리스 모름(E11k 전) = 막힘 · 유효 = 통과.
      String? promote(LeaseVerdict lease) => livePromotionReject(
        biometricConfirmed: true,
        sessionValid: null,
        runMode: RunMode.live,
        execPolicy: ExecPolicy.dryRun,
        operatingMode: OperatingMode.autoTrade,
        currentSinceUtc: since,
        nowUtc: _kst(_d2, 18, 0),
        lease: lease,
        configReadable: true,
        report: report,
      );
      expect(promote(LeaseVerdict.unknown), 'LEASE_INVALID');
      expect(promote(LeaseVerdict.valid), isNull);
      expect(rig.broker.submitCount, 0);
    });
  });
}
