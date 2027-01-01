// 재개 실행기 뼈대 R0~R8(06 X2-1 · 04 §3-1 v2.42 ②③④ · 08M 그림 10-1 · 설계 13 §8 R70 · R72 · R75 N1~N9).
//
// 🔴 재개는 주문을 내지 않는다(«집행 위임») — 회차를 열 때 `RESUME_INCOMPLETE`(전 주문 차단)를 세우고, R6 까지 마치고
//    멈출 사유가 없을 때만 푼다. 실제 발주 = 다음 `kr_order` 회차가 NR-1 그대로.
// 🔴 크래시 멱등 — 단계가 끝날 때마다 `resume_run.phase` 커밋 · 열린 회차는 다음 단계부터 이어간다.
// 🔴 «어떤 입력에서도 DONE» — 리스 · 브로커 · 재판정이 실패해도 단계는 끝난다(결과는 멈출 사유 · 보고로 남는다).
// 🔴 잡 본체다 — 핑 · 휴장 · `job_run` = 조립 앱이 `runJob` 으로 감싼다.
// 🆕 R384(미결 488) — 재개할 것이 없는 날에도 «막혀서 한 건도 못 나간 월말 계획»이 있으면 막힘이 풀린 날 그날 금액으로 다시
//    계산한다([ResumeJob._replanBlocked] · 회차 · 플래그 · 재개 알림 0 · 주문은 여전히 `kr_order` 가 낸다).
// 🆕 R389(미결 490 · 492) — 무엇보다 먼저 폰이 꺼져 15:45 마감 확인을 놓친 날의 주문을 마저 마감한다([ResumeJob._closePastDays]) ·
//    오늘 만든 재판정 계획은 그날 다시 갈음하지 않는다.
// 🆕 R409(미결 502) — 계획 날(월말 다음 세션)을 놓쳐 이번 달 계획이 아예 없으면, 재개를 마친 뒤 그날 금액으로 세운다
//    ([ResumeJob._planMissed] · 거래일 2일까지). 끝내 세우지 못하면 «제때 실행되지 않았다»(P1)를 말한다.
// 🆕 R410(미결 518) — 지난 날 결과를 모르는 주문도 여기서 끝낸다: 접수 도중 멈춘 의도([ResumeJob._settleInterrupted]) · 번호는
//    있는데 조회에 없던 주문([ResumeJob._recheckMissing]). 끝내지 않으면 R6 전제(UNKNOWN 0 · 잔류 0)가 영영 안 차 전 주문이 멈춘다.
// 🆕 R417(미결 535 ⓐ · 536 · 539 · 515 ⓐ) — 조회에 없는 «번호 없는 주문»을 닫는 곳은 여기 하나다([ResumeJob._closeUnsent] · 지난 날
//    주문을 다 적은 뒤 증권사 보유와 견준다) · 계획한 주문이 끝내 나가지 못했으면 한 번 말한다([ResumeJob._ordersMissed]).
// 🆕 R452(미결 583 ⓑ · 618) — «끝내 나가지 못했다»에 둘을 더한다: 달 끝까지 한 번도 못 낸 계획 대상([ResumeJob._planLeftOver] · 시세가 내내
//    비었다) · 앱이 취소하지 않았는데 «취소됨»으로 끝난 주문.
// 🆕 R504(미결 630 · 567 ⓒ) — 하나 더: 계절 매수 창이 끝나도록 못 낸 몫([ResumeJob._seasonalLeftOver]).
// 🆕 R434(미결 581) — 4월에 다 팔지 못한 계절 A 는 기한이 지나도 닫지 않는다: 재개할 것이 없는 날에도 다시 판정해 다음 주문에 넘기고
//    말한다([ResumeJob._seasonalRound]). 매수 · 월말 계획은 지금처럼 기한에 닫힌다.
// 🆕 R474(미결 705 ㉮ · 634 · 발주자 2026-12-30) — 사흘 넘게 쉬었어도(보수) 그날 아침 제때 세운 월말 계획은 접지 않고 그날 낸다
//    ([ResumeJob._keepsTodaysPlan] · 늦은 계획과 같은 규칙). 앞날에 세운 계획 · 관찰 날 · 안전 정지는 그대로다.
// 🟡 E14d1 판 밖 = 재판정 실물 · child 대상 원천 · R5 수집 · 소급 불가 `data_gap` · 선행 가드(E14d2).

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';

import '../local/job_run_store.dart' show SqliteJobRunLog;
import '../local/kill_switch_store.dart' show killCancelledIntents;
import '../local/mode_anchor.dart'
    show kMonthlyPlanKst, lastEvaluatedSessionOf, startedTooLateFor;
import '../local/order_ledger.dart'
    show SqliteOrderLedger, carriedIntentSql, kNeverSubmittedMessage;
import '../local/planned_work_store.dart'
    show
        PlannedWorkRow,
        SqlitePlannedWorkStore,
        movePlannedWork,
        plannedWorkIdOf;
import '../local/resume_release.dart'
    show resumeConfirmedDayOf, resumeReleaseDayOf;
import '../local/resume_store.dart' show ResumeRunRow, SqliteResumeStore;
import '../local/seasonal_exit.dart';
import '../market/market_store.dart' show inLedgerTransaction;
import 'daily_jobs.dart' show DailyJobReport;
import 'monthly_rebalance_job.dart'
    show
        MonthEndDataGapError,
        SqliteRebalancePlanStore,
        blockedPlanDay,
        blockedPlanDecisions,
        monthEndOfDecision,
        nothingToOrderOn,
        planDecisionIdOf,
        planExpiredOn,
        planFullyIssued,
        planMadeOnTime,
        planPricedOn;
import 'resume_reevaluator.dart'
    show isResumeChildOfDay, resumeChildDecisionIdOf;
import 'seasonal_a_job.dart' show unissuedSeasonalTargets;
import 'seasonal_choice.dart' show SqliteSeasonalChoice;

// 월말 계획의 마지막 날에 주문을 낼 수 있는 끝(KST 15:00 = trading_runtime `kKrOrderCutoffKst`)을 UTC 로.
const String _lastOrderUtc = 'T06:00:00Z';

/// 재개 회차 보고.
class ResumeJobReport implements DailyJobReport {
  /// 보고를 만든다.
  const ResumeJobReport({
    required this.resumeRunId,
    required this.continued,
    required this.mode,
    required this.gapTradingDays,
    required this.lease,
    required this.stopReasons,
    required this.items,
    required this.counts,
    required this.headline,
    required this.haltReason,
    required this.flagReleased,
    required this.reevaluationFailures,
    required this.alerts,
  });

  /// 할 일 없음(갭 0 · 플래그 없음 · 첫 가동).
  static const ResumeJobReport idle = ResumeJobReport(
    resumeRunId: null,
    continued: false,
    mode: null,
    gapTradingDays: null,
    lease: null,
    stopReasons: <String>[],
    items: <ResumeItem>[],
    counts: null,
    headline: null,
    haltReason: null,
    flagReleased: false,
    reevaluationFailures: 0,
    alerts: <String>{},
  );

  /// 🆕 R384 — 막혔던 월말 계획을 다시 계산하지 못했다(시세 · 현금 조회 실패 등 — 계획은 그대로 · 다음 회차가 다시 · 다른
  /// 주문은 막지 않는다 · 재개 회차 아님). 알림은 까닭을 아는 부르는 쪽이 싣는다(🆕 R507 · 미결 785).
  static const ResumeJobReport blockedPlanNotReplanned = ResumeJobReport(
    resumeRunId: null,
    continued: false,
    mode: null,
    gapTradingDays: null,
    lease: null,
    stopReasons: <String>[],
    items: <ResumeItem>[],
    counts: null,
    headline: null,
    haltReason: null,
    flagReleased: false,
    reevaluationFailures: 1,
    alerts: <String>{},
  );

  /// 회차 id(null = 할 일 없음).
  final String? resumeRunId;

  /// 열린 회차를 이어갔나(크래시 뒤).
  final bool continued;

  /// 재개 모드.
  final ResumeMode? mode;

  /// 갭(거래일).
  final int? gapTradingDays;

  /// R0 리스 판정(이번에 돌았을 때만).
  final LeaseVerdict? lease;

  /// R1 정지 사유(킬스위치 · 차단 플래그 · UNKNOWN · 잔류 — 회차를 멈추지 않는다).
  final List<String> stopReasons;

  /// R6 항목(우선순위 차례 · 이번에 돌았을 때만).
  final List<ResumeItem> items;

  /// 집계.
  final ResumeCounts? counts;

  /// 머리말.
  final String? headline;

  /// 매매를 멈춰 둔 사유(null = 풀었다).
  final String? haltReason;

  /// `RESUME_INCOMPLETE` 가 풀렸나.
  final bool flagReleased;

  /// 재판정 실패 수.
  final int reevaluationFailures;

  @override
  final Set<String> alerts;

  /// 🆕 R389 — 알림을 더한 같은 보고.
  ResumeJobReport withAlerts(Set<String> more) => ResumeJobReport(
    resumeRunId: resumeRunId,
    continued: continued,
    mode: mode,
    gapTradingDays: gapTradingDays,
    lease: lease,
    stopReasons: stopReasons,
    items: items,
    counts: counts,
    headline: headline,
    haltReason: haltReason,
    flagReleased: flagReleased,
    reevaluationFailures: reevaluationFailures,
    alerts: <String>{...alerts, ...more},
  );
}

/// 재개 실행기(R75 N1).
class ResumeJob {
  /// 실행기를 만든다 — [runMode] = 이 원장 파일의 실행 모드 · [operatingMode] = 운영 모드(원장에 없다 · 주입) ·
  /// [backupGapDays] = 복원 백업 나이(null = 축 빠짐) · 🆕 R409 [planMissedMonthEnd] = 놓친 월말 계획을 그날 금액으로 세우는 길
  /// (낼 알림을 돌려준다 · null = 세우지 않는다 — 그날 주문이 이미 지난 15:45 마감 회차) · 🆕 R424 [judgeMissedSeasonal] = 놓친 계절 A
  /// 판정을 다시 보는 길(`SeasonalAJob.runMissed` · 알림까지 스스로 · 🔴 던지지 않는다 · null = 위와 같은 까닭으로 보지 않는다).
  ResumeJob(
    this._db, {
    required this._runMode,
    required this._operatingMode,
    required this._kr,
    required this._clock,
    required this._ledger,
    required this._brokers,
    required this._accountByStrategy,
    required this._fillCosts,
    required this._lease,
    required this._reevaluator,
    required this._ladder,
    this._backupGapDays,
    this._planMissedMonthEnd,
    this._judgeMissedSeasonal,
    this._recheckDelay = kReconRecheckDelay,
    Future<void> Function(Duration)? sleep,
  }) : _sleep = sleep ?? Future<void>.delayed;

  final Database _db;
  final RunMode _runMode;
  final OperatingMode _operatingMode;
  final ExchangeCalendar _kr;
  final Clock _clock;
  final SqliteOrderLedger _ledger;
  final Map<String, AccountBroker> _brokers;
  final Map<String, String> _accountByStrategy;
  final FillCostRates _fillCosts;
  final LeaseGate _lease;
  final ResumeReevaluator _reevaluator;
  final ResumeLadder _ladder;
  final int? _backupGapDays;
  final Future<Set<String>> Function(TradeDate monthEnd, TradeDate today)?
  _planMissedMonthEnd;
  final Future<void> Function(TradeDate today)? _judgeMissedSeasonal;
  final Duration _recheckDelay;
  final Future<void> Function(Duration) _sleep;

  late final SqliteSeasonalChoice _seasonal = SqliteSeasonalChoice(
    _db,
    runMode: _runMode,
    operatingMode: _operatingMode,
    clock: _clock,
    ledger: _ledger,
  );

  bool get _sim => _runMode == RunMode.simInternal;
  // 🆕 R493 — 재개 조건이 아직 없는 것은 실계좌의 투자 안내다. 모의 안내는 자동 매매 모의와 같이 잇는다(장부가 곧 계좌).
  bool get _advisory => !_sim && _operatingMode == OperatingMode.advisory;

  /// 한 번 돈다 — 지난 날 주문을 끝내고(R389 · 🆕 R410) → 열린 회차를 잇거나 새 회차를 연다(갭 > 0 ∨ 플래그) · 아니면 할 일 없음.
  Future<ResumeJobReport> run(TradeDate today) async {
    final SqlitePlannedWorkStore planned = SqlitePlannedWorkStore(
      _db,
      carry: _ledger,
      clock: _clock,
      kr: _kr,
      brokers: _brokers,
      accountByStrategy: _accountByStrategy,
    );
    final Set<String> late = <String>{
      ...await _settleInterrupted(today),
      ...await _closePastDays(planned, today),
      ...await _recheckMissing(planned, today),
      ...await _closeUnsent(planned, today),
    };
    // 🆕 R424(01 §8 미결 513) — 재개보다 먼저다: 막아 둔 진입을 이 회차가 사람에게 묻고, 청산은 이 회차가 다시 셈한다.
    if (!_advisory) await _judgeMissedSeasonal?.call(today);
    final ResumeJobReport r = await _round(planned, today);
    final Set<String> missedPlan = await _planMissed(today);
    // 🔴 맨 끝에 — 재개가 오늘 금액으로 다시 세운 계획이 남은 몫을 맡았으면 빠진 것이 아니다.
    return r.withAlerts(<String>{
      ...late,
      ...missedPlan,
      ...await _ordersMissed(today),
    });
  }

  // 🆕 R410(01 §8 미결 518 · 13 §8 R410) — 지난 날 접수 도중 앱이 멈춰 남은 의도를 끝낸다.
  //
  // RESERVED = 브로커를 부르기 전 → 나가지 않았다(SKIPPED). SUBMITTING = 부르는 중 → 나갔는지 모른다(UNKNOWN · 번호 없음) → 기존
  // 해소 절차가 체결조회에 맞춘다. 연결되면 바로 뒤 [_closePastDays] 가 체결을 적는다 — 대사(R3)보다 먼저라 거짓 불일치가 없다.
  // 🔴 안내 모드의 RESERVED 는 낸 안내의 평소 상태다(`AdviceSink`) — 건드리지 않는다(🆕 R493 안내가 난 것은 원장이 여기에 넘기지 않는다).
  // 🔴 그날 안에는 하지 않는다 — 지금 돌고 있는 배치의 의도일 수 있다.
  Future<Set<String>> _settleInterrupted(TradeDate today) async {
    final Set<String> alerts = <String>{};
    for (final (String id, IntentStatus s) in _ledger.interruptedBefore(
      today,
    )) {
      if (s == IntentStatus.submitting) {
        await _ledger.markUnknown(id, kSubmitInterruptedMessage);
        alerts.add(AlertCodes.orderOutcomeUnknown);
      } else if (!_advisory) {
        await _ledger.markSkipped(id, kNeverSubmittedMessage);
      }
    }
    try {
      if ((await _ledger.unknownIntents()).any(
        (UnknownIntent i) => i.tradeDate.yyyyMmDd.compareTo(today.yyyyMmDd) < 0,
      )) {
        final UnknownResolutionReport r = await resolveUnknownOrders(
          ledger: _ledger,
          brokers: _brokers,
          nowUtc: _clock.nowUtc(),
        );
        if (r.ambiguous.isNotEmpty) alerts.add(AlertCodes.orderOutcomeUnknown);
        if (r.unavailable.isNotEmpty) {
          alerts.add(AlertCodes.orderOutcomeUnknown);
        }
      }
    } on Object {
      // R4 와 같다 — 남은 UNKNOWN 은 R6 전제로 다시 센다.
    }
    return alerts;
  }

  // 🆕 R417(01 §8 미결 539 · 04 §3-3) — 지난 날 주문번호 없는 UNKNOWN 이 같은 날 두 번 조회에 없으면, 보유까지 견줘 닫는다(조건 = core
  // `UnsentOrderCheck` · 번호 있는 주문과 같다). 닫지 못한 것(보유가 «샀다»고 말함)은 그대로 두고 P0 — 그동안 평가 · 같은 종목 주문은 멈춘다.
  // 🔴 [_closePastDays] · [_recheckMissing] 뒤다 — 지난 날 체결을 다 적기 전에 견주면 장부 보유가 모자라 보인다.
  Future<Set<String>> _closeUnsent(
    SqlitePlannedWorkStore planned,
    TradeDate today,
  ) async {
    final DateTime now = _clock.nowUtc();
    if (!(await _ledger.unknownIntents()).any(
      (UnknownIntent i) =>
          i.tradeDate.yyyyMmDd.compareTo(today.yyyyMmDd) < 0 &&
          unknownMissStep(i.errorMessage, now) == UnknownMissStep.second,
    )) {
      return const <String>{};
    }
    final UnknownResolutionReport r = await resolveUnknownOrders(
      ledger: _ledger,
      brokers: _brokers,
      nowUtc: now,
      unsent: UnsentOrderCheck(
        ledger: _ledger,
        balances: _brokers,
        accountByStrategy: _accountByStrategy,
      ),
    );
    return <String>{
      if (r.kept.isNotEmpty ||
          r.ambiguous.isNotEmpty ||
          r.unavailable.isNotEmpty)
        AlertCodes.orderOutcomeUnknown,
      // 그 사이 행이 돌아와 연결됐으면 체결까지 지금 적는다(대사보다 먼저).
      if (r.resolutions.any((UnknownResolution x) => x is UnknownLinked))
        ...await _closePastDays(planned, today),
    };
  }

  // 🆕 R417(01 §8 미결 535 ⓐ · 536 · 03 §5-4) — 계획한 주문이 끝내 나가지 못했으면 말한다(P1 한 번): 이월 상한(3세션)까지 못 산 · 못 판
  // 몫을 버림 · 접수하기 전에 끊겨 닫은 주문 · 결과를 모르다가 «접수 안 됨»으로 닫은 주문 · 🆕 R433(미결 574) 접수 직전 주문 권한(리스)을
  // 확인하지 못해 건너뛴 주문 · 🆕 R452(미결 583 ⓑ) 달 끝까지 한 번도 못 낸 계획 대상([_planLeftOver]) · 🆕 R452(미결 618) 앱이 취소를 보내지
  // 않았는데 «취소됨»으로 끝난 주문(증권사가 마감 때 정리했거나 사람이 증권사 앱에서 취소했다 — 가를 수 없어 다시 내지는 않는다) · 🆕 R504(미결
  // 630) 계절 매수 창이 끝나도록 못 낸 몫([_seasonalLeftOver]). 낼 알림을 돌려준다.
  //
  // 🔵 R433 — 리스로 건너뛴 것 가운데 앱이 다시 내는 것은 뺀다([_reissuedLater]): 이월하던 몫 · 통째로 막힌 월말 계획.
  //    0단계 거부는 배치가 «주문 거부»로 이미 말했고, 킬스위치는 사람이 눌렀다.
  // 🔴 새 월말 계획(재개 child 포함)이 서면 말하지 않는다 — 남은 차이를 그 계획이 셌다. 규칙이 알아서 다시 내는 것([_retriedByRule])도 같다.
  // 🔴 한 번 = 빠진 것이 정해진 뒤(버림 = 상한 다음 세션 0시 KST · 그 의도를 마감한 때 가운데 늦은 쪽)에 재개 묶음이 이 코드를 낸 적이 없을 때.
  //    원장에서 다시 세므로 알리기 전에 앱이 죽어도 다음 회차가 말한다.
  Future<Set<String>> _ordersMissed(TradeDate today) async {
    if (_advisory) return const <String>{};
    final (String, String, Map<String, Object?>)? latest =
        SqliteRebalancePlanStore(_db).latest();
    final Set<String> replanned = latest == null
        ? const <String>{}
        : blockedPlanDecisions(_db, latest.$3);
    final Set<String> killed = killCancelledIntents(_db);
    final List<DateTime> since = <DateTime>[
      for (final Row r in _db.select(
        'SELECT intent_id, decision_id, trade_date, strategy_id, symbol, order_type, status, error_message, updated_at '
        'FROM order_intents '
        "WHERE (status = 'SKIPPED' AND error_message IN (?, ?)) "
        "OR (status = 'REJECTED' AND substr(error_message, 1, ?) = ?) OR status = 'CANCELLED'",
        <Object?>[
          kNeverSubmittedMessage,
          kLeaseInvalidCode,
          kUnknownNotFoundPrefix.length,
          kUnknownNotFoundPrefix,
        ],
      ))
        if (!killed.contains(r['intent_id']) &&
            !_retriedByRule(r) &&
            !(r['error_message'] == kLeaseInvalidCode &&
                _reissuedLater(r, replanned)) &&
            !_ledger.replannedAfter(TradeDate(r['trade_date'] as String)))
          DateTime.parse(r['updated_at'] as String),
    ];
    final TradeDate oldest = _kr.nthSessionBefore(
      today,
      kCarrySessionLimit - 1,
    );
    for (final TradeDate d in _ledger.expiredDaysBefore(today)) {
      for (final ExpiredIntent e in planCarryOver(
        await _ledger.expiredIntents(d),
        oldestFirst: oldest,
      ).dropped) {
        final DateTime dropped = DateTime.parse(
          '${_kr.nthSessionAfter(e.firstSession, kCarrySessionLimit).yyyyMmDd}T00:00:00Z',
        ).subtract(const Duration(hours: 9));
        final DateTime closed = DateTime.parse(
          _db.select(
                'SELECT updated_at FROM order_intents WHERE intent_id = ?',
                <Object?>[e.intentId],
              ).single['updated_at']
              as String,
        );
        since.add(closed.isAfter(dropped) ? closed : dropped);
      }
    }
    final DateTime? said = _db
        .select(
          'SELECT raised_at FROM alert_event WHERE code = ? AND source = ?',
          <Object?>[AlertCodes.plannedOrdersMissed, kResumeAlertSource],
        )
        .map((Row r) => DateTime.parse(r['raised_at'] as String))
        .fold<DateTime?>(
          null,
          (DateTime? a, DateTime b) => a == null || b.isAfter(a) ? b : a,
        );
    bool untold(DateTime t) => said == null || said.isBefore(t);
    return since.any(untold) ||
            latest != null && await _planLeftOver(latest, untold) ||
            await _seasonalLeftOver(untold)
        ? const <String>{AlertCodes.plannedOrdersMissed}
        : const <String>{};
  }

  // 🆕 R452(01 §8 미결 583 ⓑ) — 가장 최근 월말 계획이 끝났는데(마지막 날 15:00 KST = 더는 낼 수 없다) 한 번도 못 낸 대상이 남았고, 그것을 아직
  // 말하지 않았나([untold]). 주문 직전 현재가의 칸 하나가 비면 그 종목만 그날 빠지고 다음 날 다시 낸다 — 달 내내 비면 여기까지 온다.
  // 🔵 말하지 않는 것: 다시 내도 0주(한 주 값이 안 된다 · 돈이 모자란다 — LF10) · 끝낸 계획(DONE) · 넘긴 계획(SUPERSEDED — 그때 말했다) · 새로
  //    판정한 계획(REEVALUATED — child 가 맡았다). 새 월말 계획이 서면 [SqliteRebalancePlanStore.latest] 가 그것이라 여기 오지 않는다.
  // 🔴 마지막 날 15:45 마감 회차가 먼저 보고, 그때 폰이 꺼져 있었으면 다음 계획을 세우기 전(07:00 대사)에 본다.
  Future<bool> _planLeftOver(
    (String, String, Map<String, Object?>) latest,
    bool Function(DateTime) untold,
  ) async {
    final (String asOf, String expires, Map<String, Object?> plan) = latest;
    final TradeDate last = _kr.nthSessionBefore(TradeDate(expires), 1);
    final DateTime end = _closesAt(last);
    if (_clock.nowUtc().isBefore(end) || !untold(end)) return false;
    final ResultSet work = _db.select(
      "SELECT 1 FROM planned_work WHERE work_id = ? AND state IN ('DONE', 'SUPERSEDED', 'REEVALUATED')",
      <Object?>[plannedWorkIdOf(planDecisionIdOf(asOf, plan))],
    );
    return work.isEmpty &&
        !await planFullyIssued(
          _db,
          plan,
          today: last, // 늦게 봐도 마지막 날의 기준가로 센다.
          kr: _kr,
          brokers: _brokers,
          accountByStrategy: _accountByStrategy,
          awaitsFirstMoney: false,
        );
  }

  // [day] 의 주문을 더는 낼 수 없는 때(15:00 KST).
  static DateTime _closesAt(TradeDate day) =>
      DateTime.parse('${day.yyyyMmDd}$_lastOrderUtc');

  // 🆕 R504(01 §8 미결 630 · 567 ⓒ) — 끝난 계절 창에 못 낸 대상이 남았고, 그것을 아직 말하지 않았나([untold]). 계절 매수는 이월하지 않고 월말
  // 계획도 메우지 않는다 → 마지막 날(시장가로 모두 메우는 날)에 그 종목의 시세가 비거나 폰이 꺼져 있었으면 그해에 그대로 빠진다.
  // 🔵 말하지 않는 것: 돈이 모자라 다시 내도 0주(LF10 · [_planLeftOver] 와 같다) · 다음 거래일에 이어 파는 청산(R434).
  // 🔴 정해진 뒤에 돈 첫 회차만 본다([_lookedSince]) — 다음 계절까지 반년 넘게 비는 자리라, 계속 보면 나중에 들어온 돈으로 뒤늦게 울린다.
  // 🔴 여기서 던지면 그날 주문이 모두 멈춘다 — 셈이 깨지는 판정은 주문 잡이 이미 말한다([SeasonalTargetSource]).
  Future<bool> _seasonalLeftOver(bool Function(DateTime) untold) async {
    final ({TradeDate last, List<(OrderTarget, DateTime)> left})? window;
    try {
      window = await unissuedSeasonalTargets(
        _db,
        _ledger,
        nowUtc: _clock.nowUtc(),
        closesAt: _closesAt,
      );
    } on SqliteException {
      rethrow;
    } on Object {
      return false;
    }
    if (window == null) return false;
    final List<OrderTarget> left = <OrderTarget>[
      for (final (OrderTarget t, DateTime since) in window.left)
        if (untold(since) && !_lookedSince(since)) t,
    ];
    return left.isNotEmpty &&
        !await nothingToOrderOn(
          _db,
          left,
          today: window.last, // 늦게 봐도 마지막 날의 기준가로 센다.
          kr: _kr,
          brokers: _brokers,
          accountByStrategy: _accountByStrategy,
          awaitsFirstMoney: false,
        );
  }

  // [since] 뒤에 시작한 주문 잡이 끝까지 돌았나 — 재개 단계는 세 잡의 앞에서 돈다 → 그 회차가 이미 보고 판단했다.
  bool _lookedSince(DateTime since) {
    final SqliteJobRunLog log = SqliteJobRunLog(_db);
    return <String>['daily_reconcile', 'kr_order', 'kr_order_close'].any(
      (String job) => log
          .entriesOf(job)
          .any(
            (JobRunEntry e) =>
                e.status.succeeded && e.startedAtUtc.isAfter(since),
          ),
    );
  }

  // 🆕 R433 — [r] 의 몫을 앱이 다시 내나(결합 id = 조각 모두): 통째로 막힌 계획이 맡은 것([replanned]) · 앞날 실효된 몫(🆕 R435 못 산 몫도)을
  // 다시 내려던 이월 —
  // 상한(3세션) 안의 다음 세션이 또 내고, 끝내 못 내면 버림으로 한 번 말한다([_ordersMissed] 의 이월 쪽).
  bool _reissuedLater(Row r, Set<String> replanned) {
    // 월말 계획의 논리 id 는 종목이 달라도 같다 → 종목까지 본다.
    final Set<String> expired = <String>{
      for (final Row e in _db.select(
        'SELECT decision_id FROM order_intents WHERE $carriedIntentSql '
        "AND strategy_id = ? AND symbol = ? AND (trade_date < ? OR (trade_date = ? AND status = 'SKIPPED'))",
        <Object?>[
          r['strategy_id'],
          r['symbol'],
          r['trade_date'],
          r['trade_date'],
        ],
      ))
        ...logicalIdOf(e['decision_id'] as String).split('+'),
    };
    return logicalIdOf(r['decision_id'] as String)
        .split('+')
        .every((String p) => replanned.contains(p) || expired.contains(p));
  }

  // 나가지 못했어도 규칙이 다시 내는 주문인가(결합 id = 조각 모두) — 계절 분할의 마지막 날 앞 몫(마지막 날이 «목표 − 누적 체결»을 시장가로
  // 모두 낸다 · 03 §5-3-1) · 🆕 R434 계절 청산은 마지막 날 몫도(다음 거래일에 남은 만큼 다시 낸다) · 위험 축소 매도(거부 R259 G-1 ·
  // 🆕 R424 접수 전에 멈춤 — `planTargetIssued` 가 «냄»으로 보지 않아 다음 세션에 다시 낸다 · 🆕 R452 취소된 것은 «냄»이라 다시 내지 않는다).
  static bool _retriedByRule(Row r) => logicalIdOf(r['decision_id'] as String)
      .split('+')
      .every(
        (String p) =>
            p.startsWith('SEAS-A-OUT-') ||
            (p.startsWith('RISK-${P0sStrategyIds.sleeveA}-') &&
                r['status'] != 'CANCELLED') ||
            (p.startsWith('SEAS-A-') && r['order_type'] != OrderTypes.market),
      );

  // 🆕 R410 — 지난 날 «주문번호는 있는데 조회에 없던» 주문을 그 날짜로 다시 묻고 끝낸다(닫는 조건 = core `resolveMissingOrders`).
  Future<Set<String>> _recheckMissing(
    SqlitePlannedWorkStore planned,
    TradeDate today,
  ) async {
    final MissingOrderReport r = await resolveMissingOrders(
      ledger: _ledger,
      brokers: _brokers,
      balances: _brokers,
      accountByStrategy: _accountByStrategy,
      today: today,
      nowUtc: _clock.nowUtc(),
      costs: _fillCosts,
    );
    for (final TradeDate d in <TradeDate>{
      for (final FillVerdict v in r.applied) v.intent.tradeDate,
    }) {
      await planned.settle(d);
    }
    return <String>{
      if (r.kept.isNotEmpty ||
          r.unavailableAccounts.isNotEmpty ||
          r.unreadable.any(_outcomeUntold))
        AlertCodes.orderOutcomeUnknown,
    };
  }

  // 🆕 R479(01 §8 미결 637) — [i] 가 지금 까닭으로 «결과 모름»이 된 뒤 주문 결과 알림이 나간 적이 없나(낸 곳 무관 — 15:45 마감도 말한다).
  // 줄이 바뀌지 않는 한 조치도 그대로라 날마다 울리지 않는다 · 까닭이 바뀌면(그때 `updated_at` 을 새로 적는다) 한 번 더 말한다.
  bool _outcomeUntold(OpenIntent i) {
    DateTime at(Object? iso) => DateTime.parse(iso! as String);
    final DateTime since = at(
      _db.select(
        'SELECT updated_at FROM order_intents WHERE intent_id = ?',
        <Object?>[i.intentId],
      ).single['updated_at'],
    );
    return !_db
        .select('SELECT raised_at FROM alert_event WHERE code = ?', <Object?>[
          AlertCodes.orderOutcomeUnknown,
        ])
        .any((Row r) => !at(r['raised_at']).isBefore(since));
  }

  // 🆕 R409(01 §8 미결 502 · 13 §8 R409) — 계획 날(월말 다음 세션) 하루를 통째로 놓쳤거나 그날 계획이 끝내 실패해 이번 달 계획이
  // 없으면 그날 금액으로 세운다. 낼 알림을 돌려준다(주문은 여전히 `kr_order` 가 낸다).
  //
  // 🔴 이중 주문 0 — 계획이 하나라도 있으면 보지 않는다(그 뒤는 재개 재판정 · R384 의 몫) · 재개를 마친 뒤에만(대사 · 결과 모르는
  //    주문 전제 = child 와 같다) · 앞 세션에 실효된 주문이 있으면(오늘 이월이 나간다) 다음 세션으로 미룬다.
  // 🔴 만들지 않는 달 — 월말 잡이 일부러 세우지 않았다(차단기 정지 = 잡은 성공) · 계획 날 08:00 을 넘겨 시작한 원장(첫 계획 = 시작 뒤 첫
  //    월말 잡 · R85 AA6). 🆕 R507(01 §8 미결 782 ⓑ) — 잣대 = 월말 잡이 도는 원장인가. 월말 저녁 평가가 있나로 가르면 그 평가 뒤 ~ 08:00
  //    앞(월말 밤 · 주말)에 시작한 원장은 하루만 놓쳐도 그달을 말없이 건너뛴다.
  // 🔴 며칠까지 = 재개 사다리 NORMAL(R384 와 같은 셈) — 그 뒤는 다음 월말이 메운다 · 그 달에 한 번 말한다.
  Future<Set<String>> _planMissed(TradeDate today) async {
    final Future<Set<String>> Function(TradeDate, TradeDate)? plan =
        _planMissedMonthEnd;
    if (plan == null || _advisory) return const <String>{};
    TradeDate monthEnd = _kr.nthSessionBefore(today, 1);
    final TradeDate previous = monthEnd;
    while (!_kr.isLastSessionOfMonth(monthEnd)) {
      monthEnd = _kr.nthSessionBefore(monthEnd, 1);
    }
    final int gap = resumeGapSessions(
      calendar: _kr,
      lastSuccessSession: monthEnd,
      today: today,
    )!;
    final SqliteJobRunLog log = SqliteJobRunLog(_db);
    if (gap == 0 || // 오늘이 계획 날 — `monthly_rebalance` 의 몫
        SqliteRebalancePlanStore(_db).outputsOf(monthEnd.yyyyMmDd) != null ||
        log
            .doneSessions('monthly_rebalance', from: monthEnd)
            .contains(monthEnd) ||
        startedTooLateFor(_db, _kr.nextSession(monthEnd), kMonthlyPlanKst)) {
      return const <String>{};
    }
    final ResumeMode mode = resumeModeOf(
      gapSessions: gap,
      backupGapDays: _backupGapDays,
      ladder: _ladder,
    );
    // 🆕 R446(OD4 ⓒ) — 안전 정지 동안 지나간 월말은 세우지 않는다: 정지 중에 세워 둔 계획을 넘기는 것과 같은 규칙(다음 정기 회차로).
    if (mode != ResumeMode.normal || _releasedAfter(monthEnd)) {
      return _saidMissed(monthEnd)
          ? const <String>{}
          : const <String>{AlertCodes.watchdogLate};
    }
    if ((await _preconditions()).failureCode != null ||
        _expiredOn(previous) ||
        await _ordersBlocked(today)) {
      return const <String>{};
    }
    try {
      return await plan(monthEnd, today);
    } on Object catch (e) {
      return _planFailedAlerts(e);
    }
  }

  // 월말 계획을 세우지(다시 계산하지) 못한 까닭에 맞는 알림 — 시세가 비었으면 시세 쪽, 그 밖(계좌 조회 실패 등)은 «제때 실행되지 않았다»
  // (월말 잡과 같은 규칙 · R409 MP7 · 🆕 R507 다시 계산도 · 미결 785).
  static Set<String> _planFailedAlerts(Object e) => <String>{
    e is MonthEndDataGapError
        ? AlertCodes.dataSourceDown
        : AlertCodes.watchdogLate,
  };

  // 🆕 R446 — [monthEnd] 뒤에 안전 정지를 확인했나(= 그 월말은 정지 동안 지나갔다).
  bool _releasedAfter(TradeDate monthEnd) => _db.select(
    'SELECT 1 FROM decision_journal WHERE kind = ? AND trade_date > ? LIMIT 1',
    <Object?>[DecisionJournalKinds.resumeRelease, monthEnd.yyyyMmDd],
  ).isNotEmpty;

  // [monthEnd] 의 계획이 빠졌다고 이미 말했나(재개 묶음 알림의 출처 — 앱이 이 이름으로 적는다).
  bool _saidMissed(TradeDate monthEnd) => _db.select(
    'SELECT 1 FROM alert_event WHERE code = ? AND source = ? AND substr(raised_at, 1, 10) > ? LIMIT 1',
    <Object?>[AlertCodes.watchdogLate, kResumeAlertSource, monthEnd.yyyyMmDd],
  ).isNotEmpty;

  // 🆕 R389(01 §8 미결 492 · 13 §8 R389) — 폰이 꺼져 15:45 마감 확인을 놓친 날의 주문을 그 날짜로 마저 마감한다(체결 · 실효 → 계획
  // 정리 · 날짜 차례 · 마칠 것이 없으면 브로커 호출 0). 낼 알림을 돌려준다.
  //
  // 🔴 대사 · 재판정보다 먼저다 — 어제 산 것이 보유에 없으면 같은 매수를 다시 계산한다(이중 매수).
  // 🆕 R424(미결 505) — 조회 실패를 말하는 코드 = `ORDER_OUTCOME_UNKNOWN`(15:45 마감과 같다 — 못 받은 것은 시세가 아니라 주문 결과다).
  // 🔴 조회 실패 = 열린 채로 두고 다음 회차가 다시(뒷날도 미룬다 — 날짜 차례). 그동안 월말 계획 · 재판정은 `MonthlyRebalanceJob` 이
  //    거부한다. UNKNOWN 으로 보내지 않는다 — 못 물은 것은 «조회에 없는 주문»이 아니다(미결 494).
  // 🔴 적는 시각 = 지금 — 지난 날로 꾸미면 이미 굳은 그날 원장 해시와 어긋난다.
  Future<Set<String>> _closePastDays(
    SqlitePlannedWorkStore planned,
    TradeDate today,
  ) async {
    final Set<String> alerts = <String>{};
    for (final TradeDate d in SqliteOrderLedger.openDaysBefore(_db, today)) {
      final FillSyncReport r = await runFillSync(
        ledger: _ledger,
        brokers: _brokers,
        tradeDate: d,
        nowUtc: _clock.nowUtc(),
        dayEnd: true,
        costs: _fillCosts,
        keepOpenOnFailure: true,
      );
      if (r.unresolved.isNotEmpty) alerts.add(AlertCodes.orderOutcomeUnknown);
      if (r.unavailableAccounts.isNotEmpty) {
        alerts.add(AlertCodes.orderOutcomeUnknown);
        break;
      }
      // 🆕 R405 — 못 물은 계좌가 있으면 계획은 정리하지 않는다(체결 · 보유를 모른다 · 15:45 마감과 같은 규칙 R397).
      await planned.settle(d);
    }
    return alerts;
  }

  Future<ResumeJobReport> _round(
    SqlitePlannedWorkStore planned,
    TradeDate today,
  ) async {
    final SqliteResumeStore store = SqliteResumeStore(_db, clock: _clock);
    ResumeRunRow? r = store.openRun();
    // 🆕 R446(미결 579 · B5) — 날이 바뀐 끊긴 회차는 이어 가지 않는다: 그 모드는 그날 잰 공백이라, 그 뒤 오래 꺼져 있었으면 틀리다.
    final ResumeRunRow? cut = r != null && r.day != today ? r : null;
    if (cut != null) r = null;
    final bool continued = r != null;
    LeaseVerdict? lease;
    if (r == null) {
      final TradeDate? evaluated = lastEvaluatedSessionOf(_db, _kr);
      final int? gap = resumeGapSessions(
        calendar: _kr,
        lastSuccessSession: evaluated,
        today: today,
      );
      // 🔴 사람이 확인한 날이 마지막 평가보다 늦으면 확인한 날을 기준으로 센다 — 표시를 내린 뒤에도 그래야 한다(같은 날 다음 회차가 또 멈춘다).
      //    확인한 날 자신은 그날 저녁 평가가 성공해야 «쉬지 않은 날»이다 → 그 앞 세션까지 평가한 것과 같이 센다.
      final TradeDate? confirmed = resumeConfirmedDayOf(_db, through: today);
      final int? since =
          confirmed != null &&
              (evaluated == null ||
                  confirmed.yyyyMmDd.compareTo(evaluated.yyyyMmDd) > 0)
          ? resumeGapSessions(
              calendar: _kr,
              lastSuccessSession: _kr.nthSessionBefore(confirmed, 1),
              today: today,
            )
          : gap;
      if ((since ?? 0) == 0 && !store.flagActive()) {
        final ResumeJobReport? asked = await _seasonalRound(
          store,
          planned,
          today,
        );
        final ResumeJobReport replanned = await _replanBlocked(planned, today);
        final ResumeJobReport idle =
            asked?.withAlerts(replanned.alerts) ?? replanned;
        if (cut == null) return idle;
        // 회차를 열 때 세운 표시가 내려가 있다 = 할 일을 다 하고 적기 직전에 끊겼다 → 제 말로 닫고 제 알림을 낸다.
        final ResumeCounts counts = _countsOf(store, cut.resumeRunId);
        store.finishRun(
          cut.resumeRunId,
          counts: counts,
          headline: _settledHeadline(cut, counts),
        );
        return idle.withAlerts(
          _bundleOf(store, cut.resumeRunId, flagReleased: true),
        );
      }
      if (cut != null) {
        final bool settled = !store.flagActive();
        final ResumeCounts counts = _countsOf(store, cut.resumeRunId);
        store.interruptRun(
          cut.resumeRunId,
          headline: settled
              ? _settledHeadline(cut, counts)
              : resumeInterruptedHeadline,
          counts: settled ? counts : null,
        );
      }
      final (ResumeMode mode, int days) = _modeOf(
        store,
        today: today,
        since: since ?? 0,
        gap: gap ?? 0,
      );
      // R0 — 회차 열기 · 플래그(한 트랜잭션) · 리스는 보고만(발주를 안 한다).
      r = store.startRun(today: today, gapTradingDays: days, mode: mode);
      lease = await readLease(_lease);
    }
    final String id = r.resumeRunId;
    final ResumeMode mode = r.mode;
    int done = r.phase.index;
    bool due(ResumePhase p) => p.index > done;
    void commit(ResumePhase p) {
      store.commitPhase(id, p);
      done = p.index;
    }

    // R1 — 정지 사유 수집만.
    final List<String> stops = <String>[];
    if (due(ResumePhase.r1)) {
      if (await _ledger.killSwitchActive()) stops.add('KILL_SWITCH');
      final Set<String> flags = (await _ledger.activeBlockFlags())
        ..remove(FlagIds.resumeIncomplete);
      stops.addAll(flags.toList()..sort());
      if (_ledger.unknownCount() > 0) stops.add('UNKNOWN_ORDERS');
      if (_ledger.residualCount() > 0) stops.add('RESIDUAL_ORDERS');
      commit(ResumePhase.r1);
    }
    // R2 — 갭 · 모드는 회차를 열 때 정했다(같은 날 이어갈 때는 다시 재지 않는다).
    if (due(ResumePhase.r2)) commit(ResumePhase.r2);
    // R3 · R4 — 대사 · UNKNOWN 해소(simInternal = 자동 충족 · 실패해도 단계는 끝난다).
    // 🆕 R408(01 §8 미결 501) — 15:45 회차는 이 대사부터 돈다: 오늘 아침 체결을 먼저 적고 견준다(장중 동기화).
    bool cutToday = false;
    if (due(ResumePhase.r3)) {
      if (!_sim) {
        try {
          cutToday = (await _ledger.submittingOn(today)).isNotEmpty;
          await runReconciliation(
            ledger: _ledger,
            brokers: _brokers,
            balances: _brokers,
            accountByStrategy: _accountByStrategy,
            tradeDate: today,
            nowUtc: _clock.nowUtc,
            recheckDelay: _recheckDelay,
            sleep: _sleep,
            // 🆕 R433(미결 582 ⓐ) — 오늘 응답을 잃은 주문도 먼저 잇는다(R4 보다 앞 — 대사가 거짓으로 멈추지 않게).
            syncFills: () => syncFillsForRecon(
              ledger: _ledger,
              brokers: _brokers,
              today: today,
              nowUtc: _clock.nowUtc,
              costs: _fillCosts,
              // 🆕 R479(01 §8 미결 708) — 오늘 접수되는 순간 앱이 죽어 남은 주문도 잇는다. 🔴 재개는 배치 앞에서만 돈다(깨어남은 한 줄) —
              //    지금 보내는 중인 주문이 아니다.
              interrupted: true,
            ),
          );
        } on Object {
          // 결과는 R6 전제(대사 불일치 플래그)로 남는다.
        }
      }
      commit(ResumePhase.r3);
    }
    if (due(ResumePhase.r4)) {
      if (!_sim) {
        try {
          await resolveUnknownOrders(
            ledger: _ledger,
            brokers: _brokers,
            nowUtc: _clock.nowUtc(),
          );
        } on Object {
          // 남은 UNKNOWN 은 R6 전제로 다시 센다.
        }
      }
      commit(ResumePhase.r4);
    }
    // 🆕 R479 — 끊긴 주문을 잇지 못했으면 이 회차가 말한다: 이제 «접수 도중»이 아니라 그냥 결과 모름이라 내일 재개에게는 보이지 않는다.
    final bool unsureToday =
        cutToday &&
        (await _ledger.unknownIntents()).any(
          (UnknownIntent i) => i.tradeDate == today,
        );
    // R5 — 수집은 정기 잡이 증분으로 메운다 · 🆕 E14d2b(R77 S1) 소급 불가 `equity_snapshot` 공백 기록.
    if (due(ResumePhase.r5)) {
      _recordUnrecoverable(id, today);
      commit(ResumePhase.r5);
    }
    // R6 — 재판정.
    final ResumePreconditions pre = await _preconditions();
    final List<ResumeItem> items = <ResumeItem>[];
    int failures = 0;
    // 🆕 E14e1(R78) — 항목마다 `resume_item` 1행(차례 = 우선순위).
    void keep(ResumeItem item, String reason) {
      store.writeItem(id, seq: items.length, item: item, reasonCode: reason);
      items.add(item);
    }

    if (due(ResumePhase.r6)) {
      final List<ResumeWorkItem> work = resumePriorityOrder(<ResumeWorkItem>[
        for (final PlannedWorkRow w in <PlannedWorkRow>[
          ...planned.rows(state: PlannedWorkState.planned),
          ...planned.rows(state: PlannedWorkState.blocked),
        ])
          ?_itemOf(w),
      ]);
      for (final ResumeWorkItem item in work) {
        // 🔴 R389(미결 490) — 오늘 만든 재판정 계획은 아직 낼 차례가 안 왔을 뿐이다 — 또 갈음하면 주문이 0 이 된다(멈출 사유가
        //    있으면 아래 플래그가 막는다).
        //    🆕 R409 — 놓친 계획을 오늘 늦게 세운 것도 같다 · 🆕 R474 — 보수 회차에서는 오늘 제때 세운 것도 같다.
        if (isResumeChildOfDay(item.workId, today) ||
            _pricedToday(item, today) ||
            _keepsTodaysPlan(item, mode, today)) {
          continue;
        }
        final ResumeItemStep step = judgeResumeItem(
          item: item,
          today: today,
          mode: mode,
          advisory: _advisory,
          preconditions: pre,
        );
        ResumeItemJudgement? j;
        switch (step) {
          case ResumeItemUntouched():
            continue;
          case ResumeItemDecided(:final ResumeItemJudgement judgement):
            j = judgement;
          case ResumeItemNeedsReevaluation():
            // 🔴 R389 — 어제 실효분이 오늘 이월되는 계획은 그대로 둔다(다시 계산하면 두 번 산다).
            // 🆕 R434 — 기한이 지난 청산인데 그 종목의 앞날 주문 결과를 아직 모르면 다음 회차가 본다(다른 매매는 멈추지 않는다).
            if (_carriesToday(item, today) || _exitUnsettled(item, today)) {
              continue;
            }
            try {
              j = reevaluatedJudgement(
                actionNeeded: await _reevaluator.actionNeeded(item, today),
              );
            } on Object {
              failures++;
              j = null;
            }
        }
        if (j == null) {
          keep(
            resumeItemOf(
              item: item,
              judgement: const ResumeItemJudgement(
                nextState: PlannedWorkState.blocked,
                verdictCode: VerdictCodes.blocked,
                reasonCode: ResumeReasonCodes.reevaluationFailed,
              ),
              today: today,
            ),
            ResumeReasonCodes.reevaluationFailed,
          );
          continue;
        }
        final ResumeItemJudgement decided = j;
        // 🔴 옮긴 것과 그 까닭은 한 트랜잭션 — 사이에서 끊기면 계획은 끝났는데 «그달 주문이 없다»를 말할 근거가 없다.
        _apply(
          item,
          decided,
          today,
          why: '재개 $id',
          resumeRunId: id,
          record: () => keep(
            resumeItemOf(item: item, judgement: decided, today: today),
            decided.reasonCode,
          ),
        );
      }
      commit(ResumePhase.r6);
    }
    // R7 — 집행 위임 · 멈출 사유가 없으면 플래그를 푼다.
    final String? halt =
        resumeHaltReason(mode: mode, advisory: _advisory, preconditions: pre) ??
        (failures > 0 ? ResumeReasonCodes.reevaluationFailed : null);
    if (due(ResumePhase.r7)) {
      if (halt == null) store.clearFlag();
      commit(ResumePhase.r7);
    }
    // R8 — 집계 · 머리말 · 끝 · 묶음 알림(집계 = 이 회차의 `resume_item` — 크래시 뒤에도 같은 값).
    final ResumeCounts counts = _countsOf(store, id);
    final String headline = resumeHeadline(
      gapSessions: r.gapTradingDays,
      counts: counts,
      haltReason: halt,
      keepsTodaysPlan: planned.rows(state: PlannedWorkState.planned).any((
        PlannedWorkRow w,
      ) {
        final ResumeWorkItem? i = _itemOf(w);
        return i != null &&
            (_pricedToday(i, today) || _keepsTodaysPlan(i, mode, today));
      }),
    );
    store.finishRun(id, counts: counts, headline: headline);
    final bool released = !store.flagActive();
    return ResumeJobReport(
      resumeRunId: id,
      continued: continued,
      mode: mode,
      gapTradingDays: r.gapTradingDays,
      lease: lease,
      stopReasons: stops,
      items: items,
      counts: counts,
      headline: headline,
      haltReason: halt,
      flagReleased: released,
      reevaluationFailures: failures,
      alerts: <String>{
        ..._bundleOf(store, id, flagReleased: released),
        if (unsureToday) AlertCodes.orderOutcomeUnknown,
      },
    );
  }

  // 회차 끝의 알림 — 바로 앞에 끊긴 회차들이 못 낸 몫까지(그 회차의 «끝났다 · 멈췄다»는 이 회차의 말로 갈음한다).
  Set<String> _bundleOf(
    SqliteResumeStore store,
    String runId, {
    required bool flagReleased,
  }) {
    final List<String> told = <String>[
      runId,
      ...store.interruptedBefore(runId),
    ];
    return <String>{
      ...resumeBundleAlerts(
        flagReleased: flagReleased,
        unrecoverableGaps: told.fold(
          0,
          (int n, String r) => n + _unrecoverableOf(r),
        ),
      ),
      // 🆕 R417(미결 515 ⓐ) — 오래 쉬어 그달 월말 계획을 다음 정기 회차로 넘겼다 = 그달 주문은 나가지 않는다.
      if (told.any(store.deferredMonthlyPlan)) AlertCodes.plannedOrdersMissed,
    };
  }

  // 멈출 까닭 없이 끝난 회차의 머리말.
  String _settledHeadline(ResumeRunRow run, ResumeCounts counts) =>
      resumeHeadline(
        gapSessions: run.gapTradingDays,
        counts: counts,
        haltReason: null,
      );

  // 그 회차의 집계(원천 = `resume_item` · `data_gap` — 크래시 뒤에도 같은 값).
  ResumeCounts _countsOf(SqliteResumeStore store, String runId) =>
      resumeCountsOf(
        verdictCodes: store.roundVerdicts(runId),
        unrecoverableGaps: _unrecoverableOf(runId),
      );

  // 🆕 R446(01 §8 미결 579 · 13 §8 R431 OD3 · OD4) — 새로 여는 회차의 모드 · 쉰 날 수. 멈춤 표시가 서 있으면 앞 회차를 이어받는다.
  //
  // 🔴 [gap] 만 보면 안 된다 — 멈춘 동안에도 저녁 평가는 돌아서, 하룻밤 지나면 공백이 0 이 되고 안전 정지가 저절로 풀렸다.
  // 🔴 [since] = 사람이 확인한 날까지 헤아린 공백(위 [_round]) · [gap] = 평가만 본 공백(멈춘 동안 화면이 말하는 쉰 날 수).
  //    확인한 뒤 또 오래 꺼지면 다시 안전 정지이고, 옛 확인은 쓰이지 않는다(회차가 다르다).
  (ResumeMode, int) _modeOf(
    SqliteResumeStore store, {
    required TradeDate today,
    required int since,
    required int gap,
  }) {
    final ResumeMode measured = resumeModeOf(
      gapSessions: since,
      backupGapDays: _backupGapDays,
      ladder: _ladder,
    );
    final ResumeRunRow? held = store.flagActive() ? store.lastRun() : null;
    if (held == null) return (measured, since);
    return (
      resumeCarriedModeOf(
        measured: measured,
        held: held.mode,
        heldFinished: held.phase == ResumePhase.r8,
        sameDay: held.day == today,
        released:
            held.mode == ResumeMode.recoveryFull &&
            resumeReleaseDayOf(_db, held.resumeRunId) != null,
      ),
      gap > held.gapTradingDays ? gap : held.gapTradingDays,
    );
  }

  // 🆕 R424(01 §8 미결 513) — 쉬지 않은 날: 막아 둔 계절 진입을 아직 사람에게 묻지 않았으면 묻고(카드 = `resume_item`), 고르지 않은 채
  // 기한이 지났으면 닫는다(카드 · 남은 일이 사라진다) · 할 일이 없으면 null.
  // 🆕 R434(01 §8 미결 581) — 기한이 지났는데 다 팔지 못한 계절 청산도 여기서 다시 판정해 다음 주문에 넘긴다.
  // 🔴 이 둘만 본다 — 쉬지 않은 날의 월말 계획 · 제때 한 계절 판정은 제 차례를 기다리는 것이다. 다시 셈하면 이미 나간 몫과 겹친다.
  // 🔴 전제(대사 · 결과 모르는 주문)가 안 되면 하지 않는다(다음 회차가 다시 본다).
  Future<ResumeJobReport?> _seasonalRound(
    SqliteResumeStore store,
    SqlitePlannedWorkStore planned,
    TradeDate today,
  ) async {
    if (_advisory) return null;
    final List<ResumeWorkItem> entries = <ResumeWorkItem>[
      for (final PlannedWorkRow w in planned.rows(
        state: PlannedWorkState.blocked,
      ))
        if (_itemOf(w) case final ResumeWorkItem i when i.seasonalEntry) i,
    ];
    final bool asks = entries.any(
      (ResumeWorkItem i) =>
          plannedWorkPastDue(dueBy: i.dueBy, today: today) ||
          _db.select(
            'SELECT 1 FROM resume_item WHERE work_id = ? LIMIT 1',
            <Object?>[i.workId],
          ).isEmpty,
    );
    final List<ResumeWorkItem> exits = <ResumeWorkItem>[
      for (final PlannedWorkRow w in <PlannedWorkRow>[
        ...planned.rows(state: PlannedWorkState.planned),
        ...planned.rows(state: PlannedWorkState.blocked),
      ])
        if (_itemOf(w) case final ResumeWorkItem i
            when i.seasonalExit &&
                plannedWorkPastDue(dueBy: i.dueBy, today: today) &&
                !_exitUnsettled(i, today) &&
                await unsoldSeasonalExit(
                      _db,
                      _ledger,
                      w.decisionId!,
                      before: today,
                    ) >
                    0)
          i,
    ];
    if (!asks && exits.isEmpty) return null;
    final ResumePreconditions pre = await _preconditions();
    if (pre.failureCode != null) return null;
    final List<(ResumeWorkItem, ResumeItemJudgement)> judged =
        <(ResumeWorkItem, ResumeItemJudgement)>[
          // 남은 주식이 있는 것만 골랐다 = 할 일 있음.
          for (final ResumeWorkItem i in exits)
            (i, reevaluatedJudgement(actionNeeded: true)),
          for (final ResumeWorkItem i in entries)
            if (judgeResumeItem(
                  item: i,
                  today: today,
                  mode: ResumeMode.normal,
                  advisory: false,
                  preconditions: pre,
                )
                case ResumeItemDecided(:final ResumeItemJudgement judgement))
              (i, judgement),
        ];
    final List<ResumeItem> items = <ResumeItem>[
      for (final (ResumeWorkItem i, ResumeItemJudgement j) in judged)
        resumeItemOf(item: i, judgement: j, today: today),
    ];
    final ResumeCounts counts = resumeCountsOf(
      verdictCodes: <String>[for (final ResumeItem i in items) i.verdictCode],
      unrecoverableGaps: 0,
    );
    final String headline = resumeHeadline(
      gapSessions: 0,
      counts: counts,
      haltReason: null,
    );
    final String id = store.recordRun(
      today: today,
      counts: counts,
      headline: headline,
      body: (String run) {
        for (final (int n, (ResumeWorkItem i, ResumeItemJudgement j))
            in judged.indexed) {
          if (j.nextState != i.state) {
            movePlannedWork(
              _db,
              i.workId,
              j.nextState,
              today: today,
              occurredAtUtc: _clock.nowUtc().toUtc().toIso8601String(),
              verdictCode: j.verdictCode,
              decisionId: j.delegates ? _childIdOf(i, today) : null,
              resumeRunId: run,
            );
          }
          if (j.delegates) _writeChild(i, today, '재개 $run');
          store.writeItem(
            run,
            seq: n,
            item: items[n],
            reasonCode: j.reasonCode,
          );
        }
      },
    );
    return ResumeJobReport(
      resumeRunId: id,
      continued: false,
      mode: ResumeMode.normal,
      gapTradingDays: 0,
      lease: null,
      stopReasons: const <String>[],
      items: items,
      counts: counts,
      headline: headline,
      haltReason: null,
      flagReleased: true,
      reevaluationFailures: 0,
      alerts: resumeBundleAlerts(flagReleased: true, unrecoverableGaps: 0),
    );
  }

  // 🆕 R384(01 §8 미결 488 · 13 §8 R384) — 막혀서 한 건도 못 나간 월말 계획(`blockedPlanDay`)을 막힘이 풀린 날 다시 계산한다.
  //
  // 🔴 «M 의 판정 + T 의 금액»(R76) — 막힌 사이 보유 · 현금이 바뀌었을 수 있어(대사 정정 · 수동 주문) 월말 금액을 그대로 내지 않는다.
  // 🔴 이중 주문 0 — 하나라도 나간 계획은 보지 않는다 · 가장 최근 계획만(child 가 있으면 원 계획은 끝) · 앞 세션에 실효된 주문이
  //    있으면(그날 이월이 나간다) 다음 세션으로 미룬다 · 막힌 그날 안에는 하지 않는다.
  // 🔴 며칠까지 = 재개 사다리 그대로(막힌 세션 수 = 못 돈 세션 수) — NORMAL 만 · 그 뒤 = 다음 정기 회차로 대체(그림 10-3).
  Future<ResumeJobReport> _replanBlocked(
    SqlitePlannedWorkStore planned,
    TradeDate today,
  ) async {
    final (String, String, Map<String, Object?>)? plan =
        SqliteRebalancePlanStore(_db).latest();
    if (plan == null) return ResumeJobReport.idle;
    final String? blockedOn = blockedPlanDay(_db, plan.$3);
    if (blockedOn == null || blockedOn.compareTo(today.yyyyMmDd) >= 0) {
      return ResumeJobReport.idle;
    }
    final String decision = planDecisionIdOf(plan.$1, plan.$3);
    final String? monthEnd = monthEndOfDecision(decision);
    final PlannedWorkRow? row = planned
        .rows(state: PlannedWorkState.planned)
        .where((PlannedWorkRow w) => w.workId == plannedWorkIdOf(decision))
        .firstOrNull;
    final ResumeWorkItem? item = row == null ? null : _itemOf(row);
    if (item == null || monthEnd == null) return ResumeJobReport.idle;
    final ResumeItemStep step = judgeResumeItem(
      item: item,
      today: today,
      mode: resumeModeOf(
        gapSessions: resumeGapSessions(
          calendar: _kr,
          lastSuccessSession: TradeDate(monthEnd),
          today: today,
        )!,
        backupGapDays: null,
        ladder: _ladder,
      ),
      advisory: _advisory,
      preconditions: await _preconditions(),
    );
    if (step case ResumeItemDecided(:final ResumeItemJudgement judgement)
        when judgement.nextState == PlannedWorkState.superseded) {
      _apply(item, judgement, today, why: '막힘');
      // 🆕 R417(미결 515 ⓐ) — 그달 주문은 나가지 않는다(계획이 끝나므로 한 번만 온다).
      return ResumeJobReport.idle.withAlerts(const <String>{
        AlertCodes.plannedOrdersMissed,
      });
    }
    if (step is! ResumeItemNeedsReevaluation ||
        _expiredOn(_kr.nthSessionBefore(today, 1)) ||
        await _ordersBlocked(today)) {
      return ResumeJobReport.idle;
    }
    final bool needed;
    try {
      needed = await _reevaluator.actionNeeded(item, today);
    } on Object catch (e) {
      return ResumeJobReport.blockedPlanNotReplanned.withAlerts(
        _planFailedAlerts(e),
      );
    }
    _apply(
      item,
      reevaluatedJudgement(actionNeeded: needed),
      today,
      why: '막힘이 풀린 뒤',
    );
    return ResumeJobReport.idle;
  }

  // 지금 매수 주문이 막혀 있나 — `executeIntent` 0~2단계와 같은 차례(매수 판정 408 · 410 을 먼저 갱신해야 풀린 플래그가 내려간다 ·
  // R36 W9) · 읽지 못하면 막힌 것으로 본다.
  Future<bool> _ordersBlocked(TradeDate today) async {
    try {
      if (await readLease(_lease) != LeaseVerdict.valid ||
          await _ledger.killSwitchActive() ||
          await _ledger.breakerLevel(today) == BreakerLevel.stopped) {
        return true;
      }
      await _ledger.journalMissing();
      await _ledger.tierBUnjudged(today);
      return blockingFlagsFor(
        await _ledger.activeBlockFlags(),
        isBuy: true,
        advisory: _advisory,
      ).isNotEmpty;
    } on Object {
      return true;
    }
  }

  // 그날 실효된 주문이 있나. 🔵 R435 매도가 덜 팔려 못 산 몫은 세지 않는다 — 통째로 막힌 날에도 적힐 수 있어(같은 계좌에 열린 다른 매도) 세면
  // 그 달 계획이 되살아나지 못한다. 새 계획이 서면 그 몫은 갈음된다(`SqliteOrderLedger.replannedAfter`) = 두 번 사지 않는다.
  bool _expiredOn(TradeDate session) => _db.select(
    "SELECT 1 FROM order_intents WHERE trade_date = ? AND status = 'EXPIRED' LIMIT 1",
    <Object?>[session.yyyyMmDd],
  ).isNotEmpty;

  bool _carriesToday(ResumeWorkItem item, TradeDate today) {
    final String? decision = _parentOf(item.workId);
    return decision != null &&
        planExpiredOn(_db, decision, _kr.nthSessionBefore(today, 1));
  }

  // 🆕 R434 — 기한이 지난 계절 청산의 종목에 결과를 모르는 주문이 있나(기한 전 = 지금처럼 그날 몫 셈이 맡는다).
  bool _exitUnsettled(ResumeWorkItem item, TradeDate today) {
    final String? decision = _parentOf(item.workId);
    return item.seasonalExit &&
        plannedWorkPastDue(dueBy: item.dueBy, today: today) &&
        decision != null &&
        seasonalExitUnsettled(_db, decision);
  }

  bool _pricedToday(ResumeWorkItem item, TradeDate today) {
    final String? decision = _parentOf(item.workId);
    return decision != null && planPricedOn(_db, decision, today);
  }

  // 🆕 R474(01 §8 미결 705 ㉮ · 634) — 보수 회차가 접지 않을 계획인가: 오늘 아침 제때 세워 아직 예정인 월말 계획.
  //
  // 🔴 다시 계산하지도 않는다 — 아침에 낸 주문의 체결이 아직 원장에 없어 같은 매수를 또 계산한다(R389 · R409 와 같은 까닭).
  // 🔴 안전 정지를 확인해 푼 달은 접는다 — 확인 화면이 «밀린 월말 계획은 새로 주문하지 않는다»고 말했다(R446 OD4 ⓒ).
  // 🔵 전제(대사 · 결과 모르는 주문)가 안 되면 멈춤 표시가 주문을 막는다 — 그날 안에 풀리면 그날 나가고, 못 풀면 이튿날 묵은 계획으로 접힌다.
  bool _keepsTodaysPlan(ResumeWorkItem item, ResumeMode mode, TradeDate today) {
    if (_advisory ||
        mode != ResumeMode.conservative ||
        item.state != PlannedWorkState.planned) {
      return false;
    }
    final String? decision = _parentOf(item.workId);
    final String? monthEnd = decision == null
        ? null
        : monthEndOfDecision(decision);
    return monthEnd != null &&
        planMadeOnTime(_db, decision!, today) &&
        !_releasedAfter(TradeDate(monthEnd));
  }

  // 판정 적용 — 전이(같은 상태면 0) + child 결정 행(위임일 때만) + [record](그 까닭) = 한 트랜잭션.
  void _apply(
    ResumeWorkItem item,
    ResumeItemJudgement j,
    TradeDate today, {
    required String why,
    String? resumeRunId,
    void Function()? record,
  }) => inLedgerTransaction(_db, () {
    if (j.nextState != item.state) {
      movePlannedWork(
        _db,
        item.workId,
        j.nextState,
        today: today,
        occurredAtUtc: _clock.nowUtc().toUtc().toIso8601String(),
        verdictCode: j.verdictCode,
        decisionId: j.delegates ? _childIdOf(item, today) : null,
        resumeRunId: resumeRunId,
      );
    }
    if (j.delegates) _writeChild(item, today, why);
    record?.call();
  });

  // child 전제(R3 · R4 결과 · simInternal = 자동 충족) — 🆕 E11q-b2b: 계절 선택 적용과 한 원천(`SqliteSeasonalChoice`).
  Future<ResumePreconditions> _preconditions() => _seasonal.preconditions();

  /// 소급 불가 공백 id(R77 S1).
  static String unrecoverableGapIdOf(String resumeRunId) =>
      'GAP-$resumeRunId-equity_snapshot';

  // 갭 세션(마지막 성공 다음 ~ 오늘 앞)을 `data_gap` 1행으로(같은 회차 두 번 = 한 행).
  void _recordUnrecoverable(String runId, TradeDate today) {
    final TradeDate? last = lastEvaluatedSessionOf(_db, _kr);
    if (last == null) return;
    final List<String> gap = <String>[];
    for (
      TradeDate d = _kr.nextSession(last);
      d.yyyyMmDd.compareTo(today.yyyyMmDd) < 0;
      d = _kr.nextSession(d)
    ) {
      gap.add(d.yyyyMmDd);
    }
    if (gap.isEmpty) return;
    _db.execute(
      'INSERT OR IGNORE INTO data_gap (gap_id, dataset, from_date, to_date, recoverable, reason_code, detected_at) '
      "VALUES (?, 'equity_snapshot', ?, ?, 0, ?, ?)",
      <Object?>[
        unrecoverableGapIdOf(runId),
        gap.first,
        gap.last,
        GapReasonCodes.resumeGap,
        _clock.nowUtc().toUtc().toIso8601String(),
      ],
    );
  }

  int _unrecoverableOf(String runId) =>
      _db.select(
            'SELECT COUNT(*) AS n FROM data_gap WHERE gap_id = ? AND recoverable = 0',
            <Object?>[unrecoverableGapIdOf(runId)],
          ).first['n']!
          as int;

  /// 🆕 E14d2b(R77 S3) — 계절 A 진입 사람 선택 적용 — 거부 코드(쓰기 0) · null = 적용 · 🆕 E11q-b2b: 판정 · 쓰기 =
  /// `SqliteSeasonalChoice.apply`(같은 코드를 옮김 — 조립 앱 안전 동작이 주문 잡 조립 없이 부른다).
  Future<String?> applySeasonalChoice({
    required String workId,
    required SeasonalWindowChoice choice,
    required String decisionId,
    required TradeDate today,
  }) => _seasonal.apply(
    workId: workId,
    choice: choice,
    decisionId: decisionId,
    today: today,
  );

  /// child 결정 id(D15 — 원 결정의 RESUME 자식 · 같은 날 다시 = 같은 id).
  static String _childIdOf(ResumeWorkItem item, TradeDate today) =>
      resumeChildDecisionIdOf(item.workId, today);

  // child 결정 행(kind RESUME · parent = 원 계획 결정) — 같은 id 두 번 = 무시(크래시 멱등).
  void _writeChild(ResumeWorkItem item, TradeDate today, String why) {
    final String? parent = _parentOf(item.workId);
    if (parent == null) return;
    _db.execute(
      'INSERT OR IGNORE INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, '
      "reason_code, config_hash, parent_decision_id) SELECT ?, ?, ?, mode, 'RESUME', strategy_id, ?, "
      "'RESUME_CHILD', config_hash, decision_id FROM decision_log WHERE decision_id = ?",
      <Object?>[
        _childIdOf(item, today),
        _clock.nowUtc().toUtc().toIso8601String(),
        today.yyyyMmDd,
        '$why: ${item.oneLine} 다시 판정한 값을 다음 주문으로 넘김',
        parent,
      ],
    );
  }

  String? _parentOf(String workId) {
    final ResultSet rs = _db.select(
      'SELECT decision_id FROM planned_work WHERE work_id = ?',
      <Object?>[workId],
    );
    return rs.isEmpty ? null : rs.first['decision_id'] as String?;
  }

  // `planned_work` 행 → 판정 입력(🆕 E11q-b2b: `SqliteSeasonalChoice.itemOf` 와 한 원천).
  ResumeWorkItem? _itemOf(PlannedWorkRow w) => _seasonal.itemOf(w);
}
