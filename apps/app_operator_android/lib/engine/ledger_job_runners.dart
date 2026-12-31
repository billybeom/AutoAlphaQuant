// 사람 값이 드는 잡 실물(E11p3c-2 · 설계 13 §8 R99 · 06 M1-28 · R47 F3 · F6~F9 · R48 · R49) —
// `daily_data` · `equity_snapshot` · `seasonal_a` · `monthly_rebalance`.
//
// 🔴 사람 값(A 종목 · 계좌 넷) = 지금 설정(`currentP0sOpsConfig` — 이 원장 모드의 개시 판 · 다시 지은 지문 대조). 못 얻으면 회차
//    실패(`OpsConfigUnavailable` · FAILED + fail 핑) — 지어내지 않는다.
//    🆕 리뷰 3차 A-1(R265 · 미결 231 ⓐ) — live = 실전 개시 판(simToAuto 커밋이 쓴 `OPENING_BALANCE`) · 모의 = 모의 개시 판.
// 🔴 현금 = 계좌 별칭마다 브로커 하나. simInternal = 엔진 내부 가상 체결(`SimInternalBroker` · 그 계좌 `cash_flow` 합 · R83).
//    🆕 R207 live = 계좌마다 KIS 브로커(별칭 → 세트 · 처음 쓸 때 만든다). simBroker 의 현금(KIS 모의 계좌)은 아직
//    `JobNotAssembled`(조용히 0원으로 돌지 않는다).
// 🔴 가상 체결의 봉 원천은 **쓸 때** 만든다(현금만 읽는 잡이 KIS 키를 요구하지 않게 · `_LazyFeed`).
// 🔴 본체는 data_sync 그대로 — 여기는 부품을 넣고 `runOccurrence` 로 감싸기만 한다.

import 'package:core_engine/core_engine.dart'
    show
        AccountBroker,
        DailyQuoteFeed,
        LazyAccountBroker,
        LedgerHolding,
        Market,
        OrderBroker,
        P0sIncomeWarnSetup,
        P0sOpsConfig,
        P0sStrategyIds,
        P0sWarnSetup,
        PriceAdjust,
        QuoteFetch,
        QuoteKind,
        SimInternalBroker,
        ledgerCheckModeOf,
        p0sExposureMap,
        selfReportAccountsOf;
import 'package:data_sync/data_sync.dart'
    show
        CollectorPlanDataRefill,
        DailyDataJob,
        DailyDataReport,
        EquitySnapshotJob,
        EquitySnapshotReport,
        MonthEndDataGapError,
        MonthlyRebalanceJob,
        MonthlyRebalanceReport,
        OpsConfigRead,
        OpsConfigReady,
        OpsConfigUnavailable,
        PlanDataRefill,
        QuoteCollector,
        SeasonalADataGapError,
        SeasonalAJob,
        SeasonalAReport,
        SqliteLedgerTrustSource,
        SqliteOrderLedger,
        SqliteSelfAuditResolveSource,
        SqliteSimLedgerView,
        currentP0sOpsConfig,
        raiseMonthlyReportPublishAlert;
import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, Clock, MarketDataSource, OperatingMode, RunMode, TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show JobBody, JobOccurrence, watchdogCheckName;

import 'data_job_runners.dart' show JobParts;
import 'job_runners.dart'
    show JobContext, JobNotAssembled, JobRunner, runOccurrence;

/// 🔴 지금 설정(잡 원장 · 잡 모드의 개시 판) — 못 얻으면 그 사유를 던진다(회차 실패).
P0sOpsConfig opsConfigOf(JobContext c) {
  final OpsConfigRead r = currentP0sOpsConfig(c.db, c.runMode);
  switch (r) {
    case OpsConfigReady(config: final P0sOpsConfig cfg):
      return cfg;
    case OpsConfigUnavailable():
      throw r;
  }
}

/// 봉 원천을 처음 쓸 때 만든다.
class _LazyFeed implements DailyQuoteFeed {
  _LazyFeed(this._make);

  final Future<DailyQuoteFeed> Function() _make;
  Future<DailyQuoteFeed>? _feed;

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
  }) async => (await (_feed ??= _make())).daily(
    market: market,
    symbol: symbol,
    kind: kind,
    adjust: adjust,
    from: from,
    to: to,
  );
}

/// 🔴 계좌 별칭 → 브로커(설정의 전략 → 계좌를 뒤집어 계좌마다 전략 묶음 · 현금 · 🆕 c3 주문 · 대사가 같이 쓴다).
///
/// 🆕 E11q-c1d(R207 · 실전 개시) live = 계좌마다 KIS 브로커([JobParts.liveAccountBroker] — 별칭 → 세트 · 처음 쓸 때 만든다 ·
/// 못 만들면 그 호출이 던진다) · 그 자리가 없으면 `cash_broker_LIVE` 미조립 · simBroker = 그대로 미조립.
Map<String, AccountBroker> cashBrokersOf(
  JobContext c,
  JobParts p,
  P0sOpsConfig cfg,
  String job,
) => cashBrokersFor(
  db: c.db,
  runMode: c.runMode,
  clock: c.clock,
  parts: p,
  cfg: cfg,
  job: job,
);

/// 🆕 E16j-a(01 §8 미결 217 ⓒ) — [cashBrokersOf] 의 몸(잡 문맥 없이 — 화면의 정정 직전 재대사가 같은 조립을 쓴다 · 동작 0 변경).
Map<String, AccountBroker> cashBrokersFor({
  required Database db,
  required RunMode runMode,
  required Clock clock,
  required JobParts parts,
  required P0sOpsConfig cfg,
  required String job,
}) {
  final Map<String, Set<String>> strategiesOf = <String, Set<String>>{};
  cfg.human.accountByStrategy.forEach((String strategy, String alias) {
    (strategiesOf[alias] ??= <String>{}).add(strategy);
  });
  final List<String> aliases = strategiesOf.keys.toList()..sort();
  switch (runMode) {
    case RunMode.simInternal:
      break;
    case RunMode.simBroker:
      throw JobNotAssembled(job, <String>['cash_broker_${runMode.wire}']);
    case RunMode.live:
      final Future<AccountBroker> Function(String alias) live =
          parts.liveAccountBroker ??
          (throw JobNotAssembled(job, <String>['cash_broker_${runMode.wire}']));
      return <String, AccountBroker>{
        for (final String alias in aliases)
          alias: LazyAccountBroker(() => live(alias)),
      };
  }
  final DailyQuoteFeed bars = _LazyFeed(() => parts.quoteFeed(runMode));
  return <String, AccountBroker>{
    for (final String alias in aliases)
      alias: SimInternalBroker(
        ledger: SqliteSimLedgerView(
          db,
          account: alias,
          strategies: strategiesOf[alias]!,
          clock: clock,
        ),
        bars: bars,
        nowUtc: clock.nowUtc,
      ),
  };
}

/// 원장 보유(KR · 전략 · 종목 · 수량).
Future<List<LedgerHolding>> Function() holdingsOf(JobContext c) =>
    SqliteOrderLedger(
      c.db,
      mode: c.runMode,
      clock: c.clock,
      kr: c.calendars.kr,
    ).krHoldings;

/// `daily_data`(18:30 KST) — KR 국면 대상 + 계획 종목(설정) 일봉 → KR 하루 판정 → `data_gap`.
/// 🆕 E11q-q6c(R240) — 먼저 X7 실사 예정 · 기한 표식을 맞춘다(종가 확정 18:00 뒤 · 안내 배치 앞 · 원장만 — 시세 원천이 죽어도 돈다) ·
/// 신뢰 시각 모름 = 손대지 않는다(기기 시계로 대신하지 않는다).
/// 🆕 v1.51(01 §59 · 미결 321 · K23) — 맨 앞 = 닫힌 달의 월간 리포트 발행 알림(설정 · 시세와 무관 · 한 달 한 건).
JobRunner dailyDataRunner(JobContext c, JobParts p) =>
    (JobOccurrence o) =>
        runOccurrence<DailyDataReport>(c, o, (TradeDate day) async {
          await raiseMonthlyReportAlertOf(c);
          final P0sOpsConfig cfg = opsConfigOf(c);
          refreshSelfAuditOf(c, cfg);
          final DailyQuoteFeed feed = await p.quoteFeed(c.runMode);
          final DailyDataReport r = await DailyDataJob(
            c.db,
            collector: QuoteCollector(
              c.db,
              feed: feed,
              clock: c.clock,
              kr: c.calendars.kr,
              us: c.calendars.us,
            ),
            kr: c.calendars.kr,
            clock: c.clock,
            krSymbols: cfg.krSymbols,
          ).run(day);
          return JobBody<DailyDataReport>(r, alerts: r.alerts);
        });

/// 🆕 E11q-q6c(R240) — 실사 예정 · 기한 표식(엔진 일정) — 신뢰 시각 모름 = 0(돌려준 값 = 맞췄나).
/// 🆕 R280(01 §8 미결 226 ⓒ · K321 ①) — 이어서 `ADVICE_LEDGER_UNVERIFIED` 발동 맞춤(미처리 갭 ≥ 강등 문턱) — 🔴 문턱 = 미결 118 ⓐ
/// 발주자 수치 대기 → null(발동 0 · 엔진 기본값 없음).
bool refreshSelfAuditOf(JobContext c, P0sOpsConfig cfg) {
  final DateTime? trusted = c.trusted.trustedNowUtc();
  if (trusted == null) return false;
  final List<String> accounts = selfReportAccountsOf(
    cfg.human.accountByStrategy,
  );
  final OperatingMode checks = ledgerCheckModeOf(c.runMode, c.operatingMode);
  SqliteLedgerTrustSource(c.db, clock: c.clock).refreshSelfAuditFor(
    operatingMode: checks,
    accounts: accounts,
    trustedNowUtc: trusted,
    kr: c.calendars.kr,
  );
  SqliteSelfAuditResolveSource(c.db).refreshUnverified(
    operatingMode: checks,
    accounts: accounts,
    trustedNowUtc: trusted,
    kr: c.calendars.kr,
    thresholdTradingDays: null,
  );
  return true;
}

/// 🆕 v1.51(01 §59 · 미결 321 · K23) — 월간 리포트 발행 알림(P2 · 낸 곳 = 그 달 · 목적지 갈래 = 엔진) · 낸 코드(없음 = null).
/// 🔴 못 내도 `daily_data` 를 실패시키지 않는다(P2 안내 · 낸 곳 = 그 달이라 다음 세션 회차가 한 건 낸다). 휴장 회차 = 본체 0 →
/// 2026-12 = 2027-01-04 18:30.
Future<String?> raiseMonthlyReportAlertOf(JobContext c) async {
  try {
    return await raiseMonthlyReportPublishAlert(
      c.db,
      kr: c.calendars.kr,
      clock: c.clock,
      mode: c.runMode,
    );
  } on Object {
    return null;
  }
}

/// `equity_snapshot`(20:30 KST · 늦은 끝 23:59) — 종가 × 보유 + 현금 → 스냅숏 · 브레이커(설정 값) · 🆕 P0S 일간 경고(E3d-2).
JobRunner equitySnapshotRunner(JobContext c, JobParts p) =>
    (JobOccurrence o) =>
        runOccurrence<EquitySnapshotReport>(c, o, (TradeDate day) async {
          final P0sOpsConfig cfg = opsConfigOf(c);
          final EquitySnapshotReport r = await EquitySnapshotJob(
            c.db,
            cash: cashBrokersOf(c, p, cfg, 'equity_snapshot'),
            // 🆕 R404(미결 504) — 결과 모르는 주문이 있으면 계좌별 보유를 맞춰 본다.
            accountByStrategy: cfg.human.accountByStrategy,
            mode: c.runMode,
            holdings: holdingsOf(c),
            clock: c.clock,
            config: cfg.breaker,
            // 🆕 E3d-2 — P0S 일간 경고(302 · 308 · 원화 유동성 = 넘은 첫날 알림 · 307 계측 · 04 §1 Level 3 v2.46).
            warn: P0sWarnSetup(map: p0sExposureMap(cfg.monthEnd)),
          ).run(day);
          return JobBody<EquitySnapshotReport>(r, alerts: r.alerts);
        });

/// `seasonal_a`(KR 평일 08:00 · 판정 날에만).
JobRunner seasonalARunner(JobContext c, JobParts p) =>
    (JobOccurrence o) =>
        runOccurrence<SeasonalAReport>(c, o, (TradeDate day) async {
          final P0sOpsConfig cfg = opsConfigOf(c);
          final SeasonalAReport r = await seasonalAJobOf(
            c,
            p,
            cfg,
            cashBrokersOf(c, p, cfg, 'seasonal_a'),
          ).run(day);
          return JobBody<SeasonalAReport>(r, alerts: r.alerts);
        });

/// 계절 판정 본체 — A 종목 = 설정 값 · 🆕 R424(미결 513) 놓친 판정을 알아채는 재개도 같은 본체를 쓴다.
SeasonalAJob seasonalAJobOf(
  JobContext c,
  JobParts p,
  P0sOpsConfig cfg,
  Map<String, OrderBroker> cash,
) => SeasonalAJob(
  c.db,
  mode: c.runMode,
  kr: c.calendars.kr,
  clock: c.clock,
  cash: cash,
  holdings: holdingsOf(c),
  aSymbol: cfg.aSymbol,
  configHash: cfg.configHash,
  config: cfg.seasonalA,
  refill: planDataRefillOf(c, p, cfg),
);

/// 🆕 R424(미결 513) — 놓친 계절 판정을 다시 하고 말한다(주문 잡의 재개가 부른다 · [ordering] = 바로 뒤에 KR 주문을 내나).
///
/// 🔴 던지지 않는다 — 판정 실패가 그 회차의 다른 주문(이미 세운 계획 · 청산)을 막지 않는다. 대신 말하고 다음 회차가 다시 한다.
/// 🔴 알림은 계절 판정의 체크 이름으로 남긴다 — «창마다 한 번»을 그 이름으로 센다.
Future<void> judgeMissedSeasonalA(
  JobContext c,
  SeasonalAJob job,
  TradeDate today, {
  required bool ordering,
}) async {
  final String check = watchdogCheckName(
    c.runMode,
    c.operatingMode,
    'seasonal_a',
  );
  Set<String> codes;
  try {
    codes = (await job.runMissed(
      today,
      ordering: ordering,
      saidBy: check,
    )).alerts;
  } on SeasonalADataGapError {
    codes = const <String>{AlertCodes.dataSourceDown};
  } on Object {
    codes = const <String>{AlertCodes.watchdogLate};
  }
  await c.alerts.emit(check, codes);
}

/// `monthly_rebalance`(월말 다음 KR 세션 08:00 · 세션일 = 월말) — 연금 계좌 = B 전략의 계좌.
/// 🆕 R381(미결 481 · 482) — 🔴 시세가 비어 계획을 세우지 못하면 회차 실패 + `DATA_SOURCE_DOWN`(P1 · R23 D4 · 하루 한 건).
/// 🆕 R409(미결 483 ⓐ) — 다른 까닭의 실패(현금 조회 실패 등)는 `WATCHDOG_LATE`(P1 «자동 작업이 제때 실행되지 않았습니다» · 하루 한 건) — 이 잡은
/// 바깥 감시에 없어(`kWatchdogSpecExcluded`) 여기서 말하지 않으면 아무도 말하지 않는다.
JobRunner monthlyRebalanceRunner(JobContext c, JobParts p) =>
    (JobOccurrence o) =>
        runOccurrence<MonthlyRebalanceReport>(c, o, (TradeDate monthEnd) async {
          final P0sOpsConfig cfg = opsConfigOf(c);
          Future<void> say(String code) => c.alerts.emit(
            watchdogCheckName(c.runMode, c.operatingMode, o.spec.job),
            <String>{code},
          );
          try {
            final MonthlyRebalanceReport r = await monthlyRebalanceJobOf(
              c,
              p,
              cfg,
              cashBrokersOf(c, p, cfg, 'monthly_rebalance'),
            ).run(monthEnd);
            return JobBody<MonthlyRebalanceReport>(r, alerts: r.alerts);
          } on MonthEndDataGapError {
            await say(AlertCodes.dataSourceDown);
            rethrow;
          } on Object {
            await say(AlertCodes.watchdogLate);
            rethrow;
          }
        });

/// 월말 계획 본체 — 🆕 c3 재개 재판정(`SqliteResumeReevaluator`)도 같은 본체를 쓴다.
MonthlyRebalanceJob monthlyRebalanceJobOf(
  JobContext c,
  JobParts p,
  P0sOpsConfig cfg,
  Map<String, OrderBroker> cash,
) => MonthlyRebalanceJob(
  c.db,
  mode: c.runMode,
  kr: c.calendars.kr,
  us: c.calendars.us,
  clock: c.clock,
  cash: cash,
  holdings: holdingsOf(c),
  pensionAlias: cfg.pensionAlias,
  regimeConfigHash: cfg.regimeConfigHash,
  configHash: cfg.configHash,
  config: cfg.monthEnd,
  // 🆕 E3d-3 — SAF-306 과세연도 금융소득(과세계좌 = 슬리브 C 의 계좌 · 04 §1 Level 3 v2.46 · 설계 13 R153).
  incomeWarn: P0sIncomeWarnSetup(
    taxableAccountAlias: cfg.human.accountByStrategy[P0sStrategyIds.sleeveC]!,
    monthEnd: cfg.monthEnd,
  ),
  // 🆕 E3d-4 — SAF-307 · 원화 유동성 월 집계(범주 표 · 문턱 = 일간 잡과 같은 것 · 알림 0 · 앱 01 §36 K193).
  exposureTally: P0sWarnSetup(map: p0sExposureMap(cfg.monthEnd)),
  refill: planDataRefillOf(c, p, cfg),
);

/// 🆕 R381 — 계획 앞에 빈 시세를 메우는 부품(정기 수집과 같은 원천 · 봉 원천은 쓸 때 만든다 → 다 최신이면 KIS 키를 요구하지 않는다).
PlanDataRefill planDataRefillOf(JobContext c, JobParts p, P0sOpsConfig cfg) =>
    CollectorPlanDataRefill(
      c.db,
      feed: _LazyFeed(() => p.quoteFeed(c.runMode)),
      fred: p.fred,
      ofr: p.ofr,
      clock: c.clock,
      kr: c.calendars.kr,
      us: c.calendars.us,
      krSymbols: cfg.krSymbols,
    );
