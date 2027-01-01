// 주문 잡 실물(E11p3c-3 · 설계 13 §8 R101 · R42 S4~S6 · R71 · R74 · R77 · R81) — `kr_order` · `kr_order_close` · `daily_reconcile`.
//
// 🔴 본체 = trading_runtime `KrOrderJobs` 그대로 — 잡 규약(핑 · 휴장 · 모드 가드 · 잡 앞 재개 가드 · `job_run`)을 **본체가 감싼다**.
//    여기서 `runOccurrence` 로 다시 감싸지 않는다(기록 두 번 · 핑 두 번).
// 🔴 브로커 = simInternal 계좌마다 가상 체결(`SimInternalBroker`) · 🆕 E11q-c1d(R207 · 실전 개시) live = 계좌마다 KIS 브로커
//    (별칭 → 세트) · 실키 검증 = 원장 키 검증 기록. 리스 = 로컬 단독(R71 · simInternal 만 유효) — 🔴 live 는 운영 리스 실물(E11k)
//    전까지 «모름» = 발주 0(6.9) · 커밋 첫 판 `dryRun` = 주문 0. simBroker · 실계좌 투자 안내 = `JobNotAssembled`(🆕 R493 모의 안내 = 안내 원장).
// 🔴 잡 앞 재개 가드 = `ResumeJob.run`(R77 S2) — 재판정은 월말 본체(c2 와 같은 조립)로.
// 🔴 본체는 «오늘(KST)» 로 돈다(R42) — 회차의 세션일이 오늘이 아니면 돌리지 않고 그 회차를 실패로 남긴다(지난 날 주문을 오늘 내지 않는다).
// 🔴 초안 시세 · 한도 현재가 = KIS 국내 현재가(모드 세트) — **쓸 때** 만든다(낼 주문이 없으면 KIS 키를 요구하지 않는다).

import 'package:broker_gateway/broker_gateway.dart'
    show KisPrice, KisPriceFetch, kisCurrentPrice;
import 'package:core_engine/core_engine.dart'
    show
        AccountBroker,
        AdviceBook,
        CompositeTargetSource,
        LimitInputsCollector,
        OrderIntentDraft,
        P0sOpsConfig,
        ResumeLadder,
        TargetSource,
        TaxAccountType,
        kResumeAlertSource,
        limitStateOf,
        watchdogCheckName;
import 'package:data_sync/data_sync.dart'
    show
        MonthlyRebalanceJob,
        ResumeJob,
        ResumeJobReport,
        SeasonalTargetSource,
        SqliteAdviceStore,
        SqliteLeaseGate,
        SqliteLimitLedgerFacts,
        SqliteModeFacts,
        SqliteOrderLedger,
        SqlitePlannedWorkStore,
        SqliteResumeReevaluator,
        StoredPlanTargetSource,
        cashBeforeFirstOrder;
import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, OperatingMode, RunMode, TradeDate;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobBody,
        JobOccurrence,
        JobRun,
        KisDraftQuotes,
        KrJobs,
        KrOrderConfig,
        KrOrderJobs,
        kstDateOf;

import 'account_types.dart' show accountTypesOrNone;
import 'data_job_runners.dart' show JobParts;
import 'engine_boot.dart' show registryLiveKeysVerified;
import 'job_runners.dart'
    show JobContext, JobNotAssembled, JobRunner, runOccurrence;
import 'lease_wiring.dart' show operatorLeaseGate;
import 'ledger_job_runners.dart'
    show
        cashBrokersOf,
        judgeMissedSeasonalA,
        monthlyRebalanceJobOf,
        opsConfigOf,
        seasonalAJobOf;
import 'x1_wiring.dart' show X1Wiring;

/// 🆕 E11m-a(설계 13 §8 R274 A5) — 이 깨어남에 뷰어 명령을 확인하지 못했다(리스는 쥐었는데 명령 표를 못 읽음 · 소비가 던짐) —
/// 🔴 주문 잡은 돌지 않고 실패로 남는다(뷰어 킬스위치가 주문 전에 닿는다는 보장 · 늦은 끝 안 = 다음 깨어남에 다시).
class OrderJobCommandsUnconfirmed implements Exception {
  /// 만든다.
  const OrderJobCommandsUnconfirmed(this.job);

  /// 잡.
  final String job;

  @override
  String toString() =>
      'OrderJobCommandsUnconfirmed: 뷰어에서 보낸 명령이 있는지 확인하지 못했습니다.';
}

/// 명령 확인을 앞세우는 주문 잡(`daily_reconcile` = 주문 0 → 막지 않는다).
const Set<String> kCommandGatedOrderJobs = <String>{
  KrJobs.order,
  KrJobs.orderClose,
};

/// 회차 세션일이 오늘(KST)이 아니다 — 주문 잡은 오늘로만 돈다.
class OrderJobNotToday implements Exception {
  /// 만든다.
  const OrderJobNotToday(this.job, this.sessionDay, this.today);

  /// 잡.
  final String job;

  /// 회차 세션일 · 오늘.
  final TradeDate sessionDay, today;

  @override
  String toString() =>
      'OrderJobNotToday: $job 회차 ${sessionDay.yyyyMmDd} ≠ 오늘 ${today.yyyyMmDd}';
}

/// 🔴 주문 잡 묶음을 조립한다 — 설정(사람 값) · 모드 · 운영 방식이 맞지 않으면 던진다.
/// 🆕 R342 — [accountTypes] = 발주자 등록 계좌 목록(SAF-309 · 빈 목록 = 실전 `kr_order` 거부).
KrOrderJobs orderJobsOf(
  JobContext c,
  JobParts p,
  String job, {
  required Map<String, TaxAccountType> accountTypes,
}) {
  // 🆕 R493 — 투자 안내 = 앱 안 모의에서만(주문 대신 안내를 적고 사람이 산 것을 기록한다). 실계좌 안내 = E18 몫(신뢰 등급 · 실사 규칙 전).
  final AdviceBook? advice = switch (c.operatingMode) {
    OperatingMode.autoTrade => null,
    OperatingMode.advisory when c.runMode == RunMode.simInternal =>
      SqliteAdviceStore(
        c.db,
        mode: c.runMode,
        clock: c.clock,
        kr: c.calendars.kr,
      ),
    OperatingMode.advisory => throw JobNotAssembled(job, const <String>[
      'advice_sink',
    ]),
  };
  final P0sOpsConfig cfg = opsConfigOf(c);
  final Map<String, AccountBroker> brokers = cashBrokersOf(c, p, cfg, job);
  final SqliteOrderLedger ledger = SqliteOrderLedger(
    c.db,
    mode: c.runMode,
    clock: c.clock,
    kr: c.calendars.kr,
  );
  // 🆕 E11k-e3(R229) — 주문 직전 판정 = 원격 리스(live · simBroker) · simInternal = 로컬 단독 그대로.
  final SqliteLeaseGate lease = operatorLeaseGate(
    c.db,
    mode: c.runMode,
    clock: c.clock,
    remote: c.leaseRemote,
  );
  // 🆕 E16t2a(R141 V4 · V5) — X1 끼울 자리(기기 id ∧ live 일 때만 · 꺼짐 = 지금과 같다).
  final X1Wiring x1 = X1Wiring.of(
    c.db,
    runMode: c.runMode,
    deviceId: c.deviceId,
    trusted: c.trusted,
    lease: lease,
  );
  // 현재가는 쓸 때 만든다 — 낼 주문이 없으면 KIS 키가 없어도 잡이 돈다.
  Future<KisPriceFetch>? fetch;
  Future<KisPrice> price(String code) async =>
      (await (fetch ??= p.priceFetch(c.runMode)))(code);
  final LimitInputsCollector limits = LimitInputsCollector(
    holdings: ledger.krHoldings,
    cash: brokers,
    price: kisCurrentPrice(price),
    riskSymbols: cfg.riskSymbols,
    ledger: SqliteLimitLedgerFacts(c.db),
  );
  // 🔴 R150 — 재개 사다리 = 운영 설정에서만(없음 = 조립하지 않는다 · core 기본값으로 조용히 돌지 않는다).
  final ResumeLadder ladder =
      c.operations?.resumeLadder ??
      (throw JobNotAssembled(job, const <String>['operations.resume']));
  final MonthlyRebalanceJob monthly = monthlyRebalanceJobOf(c, p, cfg, brokers);
  final ResumeJob resume = ResumeJob(
    c.db,
    runMode: c.runMode,
    operatingMode: c.operatingMode,
    kr: c.calendars.kr,
    clock: c.clock,
    ledger: ledger,
    brokers: brokers,
    accountByStrategy: cfg.human.accountByStrategy,
    fillCosts: cfg.fillCosts,
    lease: lease,
    reevaluator: SqliteResumeReevaluator(c.db, monthly: monthly, carry: ledger),
    ladder: ladder,
    backupGapDays: x1.backupGapDays(),
    // 🆕 R409(미결 502) — 놓친 월말 계획을 그날 금액으로 세운다. 🔴 15:45 마감 앞에서는 세우지 않는다(그날 주문이 이미 지나, 하루 묵은
    //    금액이 다음 날 나간다 — 다음 날 아침에 세운다).
    planMissedMonthEnd: job == 'kr_order_close'
        ? null
        : (TradeDate monthEnd, TradeDate today) async =>
              (await monthly.run(monthEnd, executionDay: today)).alerts,
    // 🆕 R424(미결 513) — 놓친 계절 판정(청산 = 남은 날로 판다 · 진입 = 고르게 막아 둔다). 15:45 마감 앞에서는 하지 않는다(위와 같은 까닭).
    judgeMissedSeasonal: job == 'kr_order_close'
        ? null
        : (TradeDate today) => judgeMissedSeasonalA(
            c,
            seasonalAJobOf(c, p, cfg, brokers),
            today,
            ordering: job == 'kr_order',
          ),
  );
  return KrOrderJobs(
    ledger: ledger,
    advice: advice,
    brokers: brokers,
    kr: c.calendars.kr,
    config: KrOrderConfig(
      runMode: c.runMode,
      operatingMode: c.operatingMode,
      execPolicy: c.execPolicy,
      draft: cfg.draft,
      limits: cfg.limits,
      buyCostRate: cfg.buyCostRate,
      configHash: cfg.configHash,
      fillCosts: cfg.fillCosts,
      accountTypes: accountTypes,
      instruments: cfg.instruments,
    ),
    targets: CompositeTargetSource(<TargetSource>[
      StoredPlanTargetSource(c.db),
      SeasonalTargetSource(
        c.db,
        ledger: ledger,
        // 🆕 R504(미결 624) — 계절 셈이 깨지면 그 몫만 빼고 나머지 주문은 낸다. 빠진 것은 이 알림이 말한다(못 적으면 그 회차 실패).
        onBroken: (Object _) => c.alerts.emit(
          watchdogCheckName(c.runMode, c.operatingMode, 'kr_order'),
          const <String>{AlertCodes.plannedOrdersMissed},
        ),
      ),
    ]),
    quotes: KisDraftQuotes(price),
    collectLimitInputs: limits.inputsFor,
    // 🆕 R493 — 안내는 사람이 판 뒤에 산다: 열린 파는 안내를 따른 뒤의 모습으로 한도를 잰다(이번 회차에 방금 낸 것도).
    limitStateFor: advice == null
        ? limits.stateFor
        : (OrderIntentDraft d) async => limitStateOf(
            (await limits.inputsFor(d.executionDate))
                .afterSelling(advice.openSells()),
            d,
          ),
    openingCash: (TradeDate day) => cashBeforeFirstOrder(c.db, day),
    heartbeat: c.heartbeat,
    alerts: c.alerts,
    nowUtc: c.clock.nowUtc,
    lease: x1.orderLease(lease),
    runLog: c.runLog,
    plannedWork: SqlitePlannedWorkStore(
      c.db,
      carry: ledger,
      clock: c.clock,
      kr: c.calendars.kr,
      brokers: brokers,
      accountByStrategy: cfg.human.accountByStrategy,
    ),
    modeFacts: SqliteModeFacts(
      c.db,
      clock: c.clock,
      // 🆕 R207 — 실키 검증 = 그 원장의 키 검증 기록(기동 판정과 같은 원천 · 없음 · 거절 = `LIVE_AWAITING_KEYS` hold).
      liveKeysVerified: () => registryLiveKeysVerified(c.db),
    ),
    preGuard: (TradeDate day) async {
      // 🔴 봉인이 먼저 — 재구성 전에는 재개 회차도 열지 않는다.
      x1.checkOrderSeal();
      // 🔴 R383(미결 483 ⓑ) — 회차가 만든 묶음 알림(완료 · 매매 정지 P0 · 되살릴 수 없는 공백)을 여기서 낸다 — `runJob` 은 잡 앞 가드의 보고를
      //    받지 않는다 · 못 적으면 그 잡 실패(본체 알림과 같은 규칙).
      final ResumeJobReport r = await resume.run(day);
      await c.alerts.emit(kResumeAlertSource, r.alerts);
    },
  );
}

/// 🔴 회차 → 본체 하나 — 조립 실패 · 오늘 아님은 그 회차를 실패로 남긴다(같은 체크 이름 · `job_run`).
JobRunner _orderRunner(
  JobContext c,
  JobParts p,
  String job,
  // 🆕 R471(I2-N1) — 회차의 세션일을 그대로 넘긴다(본체가 시계를 다시 읽어 정하지 않게).
  Future<JobRun<Object?>> Function(KrOrderJobs jobs, TradeDate sessionDay) body,
) => (JobOccurrence o) async {
  final TradeDate today = kstDateOf(c.clock.nowUtc());
  final KrOrderJobs jobs;
  try {
    // 🆕 E11m-a(R274 A5) — 명령 확인이 먼저(조립 · 키 · 시세보다 앞 — 막힌 깨어남엔 브로커를 만들지 않는다).
    if (c.commandsBlocked && kCommandGatedOrderJobs.contains(job)) {
      throw OrderJobCommandsUnconfirmed(job);
    }
    if (o.sessionDay != today) throw OrderJobNotToday(job, o.sessionDay, today);
    jobs = orderJobsOf(
      c,
      p,
      job,
      accountTypes: await accountTypesOrNone(c.accountTypes),
    );
  } on Object catch (e, st) {
    return runOccurrence<Object?>(
      c,
      o,
      (TradeDate _) => Future<JobBody<Object?>>.error(e, st),
    );
  }
  return body(jobs, o.sessionDay);
};

/// `kr_order`(09:10 KST) — 오전 배치.
JobRunner krOrderRunner(JobContext c, JobParts p) => _orderRunner(
  c,
  p,
  'kr_order',
  (KrOrderJobs j, TradeDate d) => j.runOpen(sessionDay: d),
);

/// `kr_order_close`(장 마감 뒤) — 마감 확인.
JobRunner krOrderCloseRunner(JobContext c, JobParts p) => _orderRunner(
  c,
  p,
  'kr_order_close',
  (KrOrderJobs j, TradeDate d) => j.runClose(sessionDay: d),
);

/// `daily_reconcile`(07:05 KST) — 대사.
JobRunner dailyReconcileRunner(JobContext c, JobParts p) => _orderRunner(
  c,
  p,
  'daily_reconcile',
  (KrOrderJobs j, TradeDate d) => j.runDailyReconcile(sessionDay: d),
);
