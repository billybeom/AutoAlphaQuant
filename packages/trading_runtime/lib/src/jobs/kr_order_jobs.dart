// 주문 잡 — `kr_order`(오전 09:10 · 마감 15:40 뒤) · `daily_reconcile`(07:00)(설계 13 §8 R42 S4~S7 · 00_SPEC 잡 표 v2.38 ·
// 01 §10 · 04 §4-2 · §3-5).
//
// 🔴 오전 순서 = 09:05~15:00 안에서만 · UNKNOWN 해소 → 앞 세션 실효 이월 + 오늘 대상 → 초안 → 배치 → 배치 직후 대사.
//    15:00 뒤면 내지 않고 «다음 거래일»(00_SPEC v2.38) · 09:05 앞이면 실패(알람 설정 오류 — LP 호가 공백).
// 🔴 마감 = UNKNOWN 해소 → 일 마감 체결 동기화(15:40 뒤 — core 가 막는다). 이월은 다음 오전이 앞 세션 EXPIRED 로 정한다.
// 🆕 R397(01 §8 미결 494) — 🔴 마감 조회가 실패하면 주문번호를 아는 주문은 **열린 채로** 두고 그 회차를 실패로 남긴다: 같은 날 다음
//    깨어남이 다시 묻고(늦은 끝 23:59), 그래도 안 되면 다음 거래일의 재개 가드가 그 날짜로 마저 마친다(R389). 그동안 오전 배치는
//    같은 (시장 · 종목 · 전략)을 내지 않는다(이중 매수 · 이중 매도 막음).
// 🆕 R408(01 §8 미결 501) — 🔴 대사는 오늘 난 체결을 원장에 먼저 적고 견준다(장중 동기화 — 실효는 쓰지 않는다). 전에는 15:45 마감만
//    적어서, 지정가가 바로 체결되면 09:10 대사가 멀쩡한 날에 거래를 멈췄다.
// 🆕 R433(01 §8 미결 575 ⓐ) — 🔴 한도에 쓸 계좌 값은 첫 주문 앞에 한 번 모은다: 못 모으면 하나도 내지 않고 회차를 실패로 끝낸다(거부로 적으면
//    그 달 계획에서 빠진다) → 같은 날 다음 깨어남이 다시 돈다(R430).
// 🆕 R435(01 §8 미결 578) — 매도가 있는 계좌는 매도 체결을 짧게(많아야 30초) 확인한 뒤 산다 · 덜 팔려 못 산 몫은 다음 세션으로 넘긴다(core
//    `runOrderBatch`). 모의는 기다리지 않는다 — 가상 체결은 15:40 뒤에만 난다(넘기는 것은 같다).
// 🔴 대사 · 순서기의 안전 판정은 core 가 한다 — 잡은 순서와 시각과 보고만 정한다(규칙을 다시 만들지 않는다).
// 🔵 대상 생성(월말 계획 → 대상 · 계절 분할 몫)은 [TargetSource] 너머다(이 판 밖 · R42 S9).

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;

import 'job_contract.dart';
import 'job_schedule.dart' show jobDeadlineUtc, jobSpecOf;
import 'ping_text.dart' show PingText;

/// 잡 이름(01 §10 · 04 §5-2).
abstract final class KrJobs {
  /// 오전 배치.
  static const String order = 'kr_order';

  /// 일 마감 확인(🟡 04 §5-2 표의 행 = 다음 SPEC 창 · R42 S5).
  static const String orderClose = 'kr_order_close';

  /// 장 시작 전 대사.
  static const String reconcile = 'daily_reconcile';
}

/// 발주 창 시작(KST) — 09:05 앞은 LP 호가 공백(03 §5-5 · 00_SPEC v2.38 09:10 시작).
const Duration kKrOrderEarliestKst = Duration(hours: 9, minutes: 5);

/// 발주 상한(KST) — 이 뒤면 그날은 내지 않는다(00_SPEC v2.38).
const Duration kKrOrderCutoffKst = Duration(hours: 15);

// 🆕 E11f2(R48 P2) — [TargetSource] 는 core_engine `orders/target_source.dart` 로 옮겼다(배럴이 다시 내보낸다).

/// 초안 시세(기준가 · 호가 · 상하한).
abstract interface class DraftQuoteSource {
  /// [symbols] 의 시세 — 없는 종목은 초안기가 사유로 남긴다.
  Future<Map<String, DraftQuote>> quotesFor(Set<String> symbols);
}

/// 주문 잡 설정.
class KrOrderConfig {
  /// 설정을 만든다.
  const KrOrderConfig({
    required this.runMode,
    required this.operatingMode,
    required this.execPolicy,
    required this.draft,
    required this.limits,
    required this.buyCostRate,
    required this.configHash,
    required this.fillCosts,
    required this.accountTypes,
    this.instruments = const <String, InstrumentKind>{},
    this.recheckDelay = kReconRecheckDelay,
  });

  /// 체크 이름 접두 축.
  final RunMode runMode;

  /// 체크 이름 접두 축 · 순서기 분기.
  final OperatingMode operatingMode;

  /// DRY_RUN · 집행.
  final ExecPolicy execPolicy;

  /// 지정가 오프셋 · 매수 비용 · 전략 → 계좌.
  final DraftConfig draft;

  /// 02 §4 한도.
  final LimitConfig limits;

  /// 예수금 축소의 매수 비용률.
  final double buyCostRate;

  /// config_hash.
  final String configHash;

  /// 체결 비용 추정.
  final FillCostRates fillCosts;

  /// 🆕 R342 — 발주자 등록 계좌 목록(별칭 → 유형 · SAF-309 · 필수 · 못 읽음 = 빈 목록 → 실전 POT 거부).
  final Map<String, TaxAccountType> accountTypes;

  /// 🆕 R342 — SAF-309 POT 계좌 게이트(배치 앞 · 주문 직전이 같은 것을 본다).
  PotAccountGate get potGate =>
      PotAccountGate(runMode: runMode, accountTypes: accountTypes);

  /// 이월 대상의 상품 구분(없으면 개별주 — fail-closed).
  final Map<String, InstrumentKind> instruments;

  /// 재대사 전 기다림.
  final Duration recheckDelay;
}

/// 오전 배치 보고.
class KrOrderOpenReport {
  /// 보고를 만든다.
  const KrOrderOpenReport({
    required this.skippedReason,
    this.unknowns,
    this.carry,
    this.targets = const <OrderTarget>[],
    this.draftIssues = const <DraftIssue>[],
    this.batch,
    this.recon,
  });

  /// 발주하지 않은 까닭(15:00 뒤) — 냈으면 null.
  final String? skippedReason;

  /// UNKNOWN 해소.
  final UnknownResolutionReport? unknowns;

  /// 앞 세션 실효의 이월 계획.
  final CarryPlan? carry;

  /// 초안기에 넣은 대상(오늘 대상 + 이월).
  final List<OrderTarget> targets;

  /// 초안 사유.
  final List<DraftIssue> draftIssues;

  /// 배치 결과.
  final BatchOutcome? batch;

  /// 배치 직후 대사.
  final ReconReport? recon;
}

/// 마감 확인 보고.
class KrOrderCloseReport {
  /// 보고를 만든다.
  const KrOrderCloseReport({
    required this.unknowns,
    required this.fills,
    required this.plannedSettled,
  });

  /// UNKNOWN 해소.
  final UnknownResolutionReport unknowns;

  /// 일 마감 체결 동기화.
  final FillSyncReport fills;

  /// 🆕 E14c2 — `planned_work` 평시 정리로 옮긴 행 수(DONE · EXPIRED · R74 M5).
  final int plannedSettled;
}

/// 🆕 R397(미결 494) — 마감 체결 조회를 못 한 계좌가 있다 → 그 회차 실패(다음 깨어남이 다시 묻는다).
/// 🔴 글자가 하트비트 메모로 바깥에 나간다 — 계좌 별칭 · 원래 오류를 싣지 않는다(곳 수만).
class _DayEndUnconfirmed implements Exception {
  /// 만든다.
  const _DayEndUnconfirmed(this.accounts);

  /// 조회를 못 한 계좌 수.
  final int accounts;

  @override
  String toString() =>
      '계좌 $accounts곳의 체결 내역을 조회하지 못했습니다. 주문은 그대로 두고 다음 작업에서 다시 조회합니다.';
}

/// 🆕 R417(01 §8 미결 537) — 앞서 낸 주문의 체결을 아직 모른다: 이 상태로 배치를 이어 가면 방금 산 돈이 하루 손실로 보여 남은 주문이 모두
/// 거부된다(거부 = 그 달 계획에서 빠진다) → 내지 않고 회차를 실패로 끝낸다(발주 상한 전 다음 깨어남이 다시 돈다).
/// 🆕 R430(미결 584) — 조회는 됐는데 아직 체결 전인 매수가 있을 때도 같다([KrOrderJobs._buysStillOpen]).
class _EarlierOrdersUnread implements Exception {
  const _EarlierOrdersUnread();

  @override
  String toString() => '앞서 낸 주문의 체결을 확인하지 못했습니다. 남은 주문은 미루고 다음 작업에서 냅니다.';
}

/// 🆕 R433(01 §8 미결 575 ⓐ) — 한도에 쓸 계좌 값을 못 모았다: 이대로 배치를 돌면 첫 주문이 «확인 불가»로 거부돼 그 달 계획에서 빠진다 →
/// 아무것도 내지 않고 회차를 실패로 끝낸다. 🔴 글자가 하트비트 메모로 바깥에 나간다 — 계좌 별칭 · 원래 오류를 싣지 않는다.
class _LimitInputsUnread implements Exception {
  const _LimitInputsUnread();

  @override
  String toString() =>
      '주문 한도 계산에 필요한 계좌 정보를 확인하지 못했습니다. 주문을 하나도 내지 않고 다음 작업으로 미룹니다.';
}

/// 🆕 R478(01 §8 미결 619 ⓑ) — 앞 회차가 오늘 판 돈이 예수금에 아직 안 보이는 듯하다: 보유는 줄었는데 돈이 없어 하루 손실로 읽히고, 이대로
/// 배치를 돌면 남은 매수가 모두 거부돼 그 달 계획에서 빠진다 → 내지 않고 회차를 실패로 끝낸다(발주 상한 전 다음 깨어남이 다시 돈다).
/// 🔴 한도를 풀지 않는다 — 하루 손실이 한도 안으로 읽히기 전에는 한 주도 사지 않는다.
class _SaleProceedsUnseen implements Exception {
  const _SaleProceedsUnseen();

  @override
  String toString() =>
      '오늘 판 금액이 아직 예수금에 반영되지 않은 것 같습니다. 남은 주문은 미루고 다음 작업에서 냅니다.';
}

/// 🆕 R471(01 §8 미결 651 ①) — 첫 주문 앞에서 «이 기기가 주문해도 되는가»를 서버가 답하지 않았다: 이대로 배치를 돌면 주문이 모두 거부로 적혀 그날은
/// 다시 낼 수 없다(적힌 주문은 같은 날 다시 내지 않는다) → 하나도 적지 않고 회차를 실패로 끝낸다(발주 상한 전 다음 깨어남이 다시 돈다).
/// 🔴 «무효»(다른 기기가 쥠)는 서버의 답이다 — 미루지 않고 순서기가 거부한다.
class _LeaseUnread implements Exception {
  const _LeaseUnread();

  @override
  String toString() =>
      '이 폰의 주문 권한을 서버에서 확인하지 못했습니다. 이번에는 주문을 내지 않고 다음 작업으로 미룹니다.';
}

/// 🆕 R397 — 2.5단계(04 §3-1 ④)만 넓힌 원장: 지난 날 결과를 아직 모르는 주문이 있는 (시장 · 종목 · 전략)도 «미해소»로 답한다.
/// 나머지는 그대로 넘긴다(쓰기 포함).
class _UnsettledPastDays implements OrderLedger {
  const _UnsettledPastDays(this._ledger, this._unsettled);

  final OrderLedger _ledger;
  final Set<(String, String, String)> _unsettled;

  @override
  Future<bool> hasUnresolvedUnknown(
    String market,
    String symbol,
    String strategyId,
  ) async =>
      _unsettled.contains((market, symbol, strategyId)) ||
      await _ledger.hasUnresolvedUnknown(market, symbol, strategyId);

  @override
  Future<bool> killSwitchActive() => _ledger.killSwitchActive();

  @override
  Future<BreakerLevel> breakerLevel(TradeDate executionDate) =>
      _ledger.breakerLevel(executionDate);

  @override
  Future<Set<String>> activeBlockFlags() => _ledger.activeBlockFlags();

  @override
  Future<bool> strategyRegistered(String strategyId) =>
      _ledger.strategyRegistered(strategyId);

  @override
  Future<int> ordersToday(TradeDate tradeDate) =>
      _ledger.ordersToday(tradeDate);

  @override
  Future<bool> journalMissing() => _ledger.journalMissing();

  @override
  Future<bool> tierBUnjudged(TradeDate tradeDate) =>
      _ledger.tierBUnjudged(tradeDate);

  @override
  Future<bool> insertIntent(IntentRow row) => _ledger.insertIntent(row);

  @override
  Future<void> markSubmitting(String intentId) =>
      _ledger.markSubmitting(intentId);

  @override
  Future<void> markSubmitted(String intentId, String brokerOrderNo) =>
      _ledger.markSubmitted(intentId, brokerOrderNo);

  @override
  Future<void> markBrokerRejected(String intentId, String message) =>
      _ledger.markBrokerRejected(intentId, message);

  @override
  Future<void> markNotSent(String intentId, String message) =>
      _ledger.markNotSent(intentId, message);

  @override
  Future<void> markUnknown(String intentId, String message) =>
      _ledger.markUnknown(intentId, message);

  @override
  Future<void> markSkipped(String intentId, String message) =>
      _ledger.markSkipped(intentId, message);
}

/// 주문 잡 묶음(R42 S4~S6) — 조립 앱이 원장 · 브로커 · 포트를 넣는다.
class KrOrderJobs {
  /// 잡을 만든다. [brokers] = 계좌 별칭 → 브로커(바꿔 끼울 수 있게 그대로 쓴다).
  KrOrderJobs({
    required this.ledger,
    required this.brokers,
    required this.kr,
    required this.config,
    required this.targets,
    required this.quotes,
    required this.collectLimitInputs,
    required this.limitStateFor,
    required this.heartbeat,
    required this.alerts,
    required this.nowUtc,
    required this.lease,
    required this.runLog,
    required this.plannedWork,
    required this.modeFacts,
    this.preGuard,
    this.openingCash,
    Future<void> Function(Duration)? sleep,
    this.advice,
  }) : sleep = sleep ?? Future<void>.delayed;

  /// 주문 경로 원장.
  final OrderPathLedger ledger;

  /// 계좌 → 브로커.
  final Map<String, AccountBroker> brokers;

  /// KR 거래소 달력(동결 XKRX).
  final ExchangeCalendar kr;

  /// 설정.
  final KrOrderConfig config;

  /// 오늘 대상.
  final TargetSource targets;

  /// 초안 시세.
  final DraftQuoteSource quotes;

  /// 🆕 R433 — 그날 한도에 쓸 계좌 값(모든 계좌의 잔고 · 시세)을 첫 주문 앞에 모은다 · 하나라도 못 모으면 던진다. [limitStateFor] 는 모은
  /// 값을 쓴다(다시 묻지 않는다).
  final Future<void> Function(TradeDate today) collectLimitInputs;

  /// 4단계 한도 입력.
  final Future<LimitState> Function(OrderIntentDraft draft) limitStateFor;

  /// 하트비트.
  final JobHeartbeat heartbeat;

  /// 알림.
  final AlertSink alerts;

  /// 시계.
  final DateTime Function() nowUtc;

  /// 재대사 잠.
  final Future<void> Function(Duration) sleep;

  /// 안내 모드 받는 쪽.
  final AdviceBook? advice;

  /// 🆕 E14a — 리스(NR-1 0 · 6.9 · 설계 13 §8 R71 · 필수).
  final LeaseGate lease;

  /// 🆕 E14c1 — 잡 실행 기록(02 v2.42 `job_run` · 설계 13 §8 R73 K4 · 필수).
  final JobRunLog runLog;

  /// 🆕 E14c2 — `planned_work` 평시 정리(마감 잡 끝 · 설계 13 §8 R74 M5 · 필수).
  final PlannedWorkLedger plannedWork;

  /// 🆕 E14d2b — 잡 앞 가드(재개 `ResumeJob.run` · 조립 앱이 넣는다 · R77 S2).
  final Future<void> Function(TradeDate sessionDay)? preGuard;

  /// 🆕 R478(01 §8 미결 619) — 오늘 첫 주문 앞의 계좌별 예수금(아침 대사가 적은 것 · 실전만 묻는다). 없거나 던지면 = 모른다: 판 돈이 들어왔는지
  /// 견줄 수 없는 날은 못 산 몫을 넘기는 쪽으로 본다.
  final OpeningCash Function(TradeDate today)? openingCash;

  /// 🆕 E15a — 모드 판정 입력(#12 세션 · 실키 검증 · 설계 13 §8 R81 V5 · 필수 · 예외 = 거부).
  final ModeFactsSource modeFacts;

  /// 🔴 세 잡 앞 모드 가드(R81 V4) — 조합 금지 · 실키 대기 hold = [ModeGuardRejected] → 그 잡 FAILED · 브로커 0.
  /// 🆕 R342(01 §8 미결 304) — 발주하는 잡(`kr_order`)만 SAF-309 도 본다(실전 · 지금 설정의 POT 계좌가 절세계좌로 확인 안 됨 = 배치
  /// 전체 거부 · 의도 행 0 → 고친 날 다시 낼 수 있다) · 대사 · 마감 확인은 그대로 돈다(조회는 주문이 아니다).
  Future<void> _modeGuard(String job) async {
    final String? code = orderJobModeReject(
      runMode: config.runMode,
      operatingMode: config.operatingMode,
      execPolicy: config.execPolicy,
      facts: await modeFacts.facts(),
    );
    if (code != null) throw ModeGuardRejected(code);
    if (job != KrJobs.order) return;
    final String? hold = orderHoldOf(
      config.potGate.startup(
        potAlias: config.draft.accountByStrategy[P0sStrategyIds.pot],
      ),
    );
    if (hold != null) throw ModeGuardRejected(hold);
  }

  /// [job] 의 체크 이름.
  String checkOf(String job) =>
      watchdogCheckName(config.runMode, config.operatingMode, job);

  /// 🆕 R471(I2-N1) — [sessionDay] = 부르는 쪽이 고른 회차의 세션일(없으면 지금 KST 날). 🔴 여기서 시계를 다시 읽어 정하면 조립하는 사이 자정이
  /// 지난 마감 확인이 다음 날의 것으로 적혀, 그날은 확인이 빠지고 다음 날은 «이미 돎»이 된다.
  Future<JobRun<T>> _run<T>(
    String job,
    TradeDate? sessionDay,
    Future<JobBody<T>> Function(TradeDate today) body,
  ) {
    final DateTime start = nowUtc();
    final TradeDate day = sessionDay ?? kstDateOf(start);
    return runJob<T>(
      check: checkOf(job),
      heartbeat: heartbeat,
      alerts: alerts,
      calendar: kr,
      nowUtc: start,
      body: body,
      runLog: runLog,
      clockUtc: nowUtc,
      // 🆕 E14c1(R73 K4) — 유예 끝 = 잡 표(예정 + 유예 · 잠정값) · 넘긴 성공 = LATE.
      deadlineUtc: jobDeadlineUtc(jobSpecOf(job), day),
      sessionDayOf: (DateTime _) => day,
      modeGuard: (TradeDate _) => _modeGuard(job),
      preGuard: preGuard,
    );
  }

  Future<ReconReport> _reconcile(TradeDate today) => runReconciliation(
    ledger: ledger,
    brokers: brokers,
    balances: brokers,
    accountByStrategy: config.draft.accountByStrategy,
    tradeDate: today,
    nowUtc: nowUtc,
    recheckDelay: config.recheckDelay,
    sleep: sleep,
    // 🆕 R433(미결 582 ⓐ) — 방금 응답을 잃은 주문도 먼저 잇는다.
    syncFills: () => syncFillsForRecon(
      ledger: ledger,
      brokers: brokers,
      today: today,
      nowUtc: nowUtc,
      costs: config.fillCosts,
    ),
  );

  /// 🆕 R397 — 지난 날 나갔는데 결과를 아직 모르는 주문의 (시장 · 종목 · 전략) — 이월 상한 세션까지 거슬러 본다.
  Future<Set<(String, String, String)>> _unsettledBefore(
    TradeDate today,
  ) async => <(String, String, String)>{
    for (int n = 1; n <= kCarrySessionLimit; n++)
      for (final OpenIntent i in await ledger.openIntents(
        kr.nthSessionBefore(today, n),
      ))
        (i.market, i.symbol, i.strategyId),
  };

  /// 🆕 R417 — 오늘 냈는데 결과를 모르는 주문이 실제로는 체결됐을 수 있나(증권사 보유가 장부와 다르다 · 잔고를 못 읽었다).
  Future<bool> _boughtUnseen(TradeDate today) async {
    final UnsentOrderCheck check = UnsentOrderCheck(
      ledger: ledger,
      balances: brokers,
      accountByStrategy: config.draft.accountByStrategy,
    );
    for (final UnknownIntent i in await ledger.unknownIntents()) {
      if (i.tradeDate == today &&
          await check.verdict(i.account, i.symbol, i.side) !=
              UnsentVerdict.unsent) {
        return true;
      }
    }
    return false;
  }

  /// 🆕 R430(01 §8 미결 584) — [drafts] 가 살 계좌에 오늘 낸 매수가 아직 다 체결되지 않은 채 있나(실전만). 그 돈은 체결돼야 예수금에서
  /// 빠지므로(D+2 예수금 — 설계 13 §8 R41 실측) 이어 내면 남은 매수가 계좌 돈에 맞게 줄지 않는다.
  /// 🔴 모의는 보지 않는다 — 가상 예수금은 기다리는 매수를 이미 빼고, 가상 체결은 15:40 뒤에만 난다(미루면 그날 끝까지 못 낸다).
  Future<bool> _buysStillOpen(
    Iterable<OrderIntentDraft> drafts,
    TradeDate today,
  ) async {
    if (config.runMode != RunMode.live) return false;
    final Set<String> buying = <String>{
      for (final OrderIntentDraft d in drafts)
        if (d.side == OrderSide.buy) d.account,
    };
    return (await ledger.openIntents(today)).any(
      (OpenIntent i) => i.side == OrderSide.buy && buying.contains(i.account),
    );
  }

  /// 🆕 R478 — [openingCash](못 읽으면 = 모른다).
  OpeningCash _openingCash(TradeDate today) {
    try {
      return openingCash?.call(today) ?? const <String, Never>{};
    } on Object {
      return const <String, Never>{};
    }
  }

  /// 🆕 R478(01 §8 미결 619 ⓑ) — [drafts] 의 매수를 막을 하루 손실(SAF-403)이 «오늘 판 돈이 아직 안 보여서»일 수 있나(실전만): 잰 손익은 한도
  /// 밖인데, 앞 회차([own] = 오늘 낸 주문의 번호)가 판 돈을 더하면 한도 안이다. 판 돈을 더해도 한도 밖이면 진짜 손실이다 — 전과 같이 거부된다.
  /// 🔵 평소(손익이 한도 안)에는 증권사에 더 묻지 않는다. 판 돈을 못 읽으면 가를 수 없다 = 미룬다.
  Future<bool> _saleProceedsUnseen(
    Iterable<OrderIntentDraft> drafts,
    TradeDate today,
    Set<String> own,
  ) async {
    if (own.isEmpty) return false;
    final OrderIntentDraft? buy = drafts
        .where((OrderIntentDraft d) => d.side == OrderSide.buy)
        .firstOrNull;
    if (buy == null) return false;
    final LimitState state;
    try {
      state = await limitStateFor(buy);
    } on Object {
      return false; // 잴 수 없다 — 순서기가 거부한다.
    }
    final double? equity = state.totalEquity?.toDouble();
    final double? pnl = state.dailyPnlPct;
    final double floor = -config.limits.maxDailyLossPct;
    if (equity == null || pnl == null || pnl > floor || pnl <= -1) return false;
    double sold = 0;
    for (final AccountBroker b in brokers.values) {
      try {
        for (final DailyFillRow r in await b.dailyFills(today)) {
          if (!r.isCancelRow &&
              r.side == OrderSide.sell &&
              own.contains(r.brokerOrderNo)) {
            sold += r.cumFilledAmount.toDouble();
          }
        }
      } on Object {
        return true;
      }
    }
    // 손익률의 분모(전일 평가 + 입출금) = 지금 총자산 ÷ (1 + 손익률).
    return pnl + sold * (1 + pnl) / equity > floor;
  }

  /// 오전 배치(09:10 · R42 S4).
  Future<JobRun<KrOrderOpenReport>> runOpen({
    TradeDate? sessionDay,
  }) => _run<KrOrderOpenReport>(KrJobs.order, sessionDay, (
    TradeDate today,
  ) async {
    final DateTime now = nowUtc();
    final Duration at = kstTimeOfDay(now);
    if (at < kKrOrderEarliestKst) {
      throw StateError('09:05 전에는 주문하지 않습니다. 폰의 알람 설정을 확인해 주세요.');
    }
    if (at >= kKrOrderCutoffKst) {
      const String why = '주문 마감 시각인 15:00이 지나 오늘은 주문하지 않고 다음 거래일로 넘깁니다.';
      return const JobBody<KrOrderOpenReport>(
        KrOrderOpenReport(skippedReason: why),
        note: why,
      );
    }
    // 🆕 R417(미결 537) — 배치 도중 앱이 죽어 같은 날 다시 도는 회차: 앞서 낸 주문부터 확인하고 적는다(결과 모름 → 연결 → 체결).
    // 안 적으면 돈은 줄었는데 보유가 없어 하루 손실 한도에 걸린다. 오늘 낸 것이 없으면(평소) 브로커 호출 0.
    for (final String id in await ledger.submittingOn(today)) {
      await ledger.markUnknown(id, kSubmitInterruptedMessage);
    }
    final UnknownResolutionReport unknowns = await resolveUnknownOrders(
      ledger: ledger,
      brokers: brokers,
      nowUtc: now,
    );
    final FillSyncReport earlier = await runFillSync(
      ledger: ledger,
      brokers: brokers,
      tradeDate: today,
      nowUtc: now,
      dayEnd: false,
      costs: config.fillCosts,
    );
    // 🔴 오늘 낸 주문의 결과를 아직 모르면 이 회차가 말한다 — 앞 회차는 알리기 전에 끊겼고, 내일 재개에게는 «접수 도중»이 아니라 그냥 UNKNOWN 이다.
    final bool unsure =
        unknowns.ambiguous.isNotEmpty ||
        (await ledger.unknownIntents()).any(
          (UnknownIntent i) => i.tradeDate == today,
        );
    final CarryPlan carry = await carryOverOn(
      ledger,
      today: today,
      kr: kr,
      instruments: config.instruments,
    );
    final List<OrderTarget> all = <OrderTarget>[
      ...await targets.targetsFor(today),
      ...carry.targets,
    ];
    final Map<(String, String), int> holdings = <(String, String), int>{
      for (final LedgerHolding h in await ledger.krHoldings())
        (h.strategyId, h.symbol): h.quantity,
    };
    final Set<String> symbols = <String>{
      for (final OrderTarget t in all) t.symbol,
    };
    final DraftResult draft = draftOrders(
      all,
      executionDate: today,
      quotes: symbols.isEmpty
          ? const <String, DraftQuote>{}
          : await quotes.quotesFor(symbols),
      holdings: holdings,
      config: config.draft,
    );
    // 남은 주문을 미루고 회차를 실패로 끝낸다(거부로 적지 않는다 — 그 달 계획에 남는다).
    Future<Never> hold(Exception why) async {
      await alerts.emit(checkOf(KrJobs.order), <String>{
        AlertCodes.staleOrdersHeld,
        if (unsure) AlertCodes.orderOutcomeUnknown,
      });
      throw why;
    }

    // 🆕 R478 — 앱이 오늘 앞 회차에서 낸 주문의 번호(평소 = 비었다 · 모의는 늘 비운다: 가상 돈은 늦지 않는다).
    final bool live = config.runMode == RunMode.live;
    final Set<String> own = <String>{
      if (live)
        for (final LedgerOrderFill f in await ledger.orderFills(today))
          f.brokerOrderNo,
    };
    if (draft.drafts.isNotEmpty) {
      // 🆕 R479 — 오늘 낸 주문의 체결 줄을 읽을 수 없는 것도 같다(산 것이 장부에 없으면 남은 주문이 하루 손실 한도에 거짓으로 걸린다).
      if (earlier.unavailableAccounts.isNotEmpty ||
          earlier.unreadable.isNotEmpty ||
          await _boughtUnseen(today) ||
          await _buysStillOpen(draft.drafts, today)) {
        await hold(const _EarlierOrdersUnread());
      }
      try {
        await collectLimitInputs(today);
      } on Object {
        await hold(const _LimitInputsUnread());
      }
      if (await _saleProceedsUnseen(draft.drafts, today, own)) {
        await hold(const _SaleProceedsUnseen());
      }
      // 🆕 R471(미결 651 ①) — 첫 주문에 가장 가까운 자리에서 한 번 묻는다. 🔴 첫 주문이 나간 뒤에 끊기는 것은 그대로다(그 주문만 거부).
      if (await confirmLease(lease) == LeaseVerdict.unknown) {
        await hold(const _LeaseUnread());
      }
    }
    // 🆕 R493 — 기한이 지난 안내는 새 안내보다 먼저 닫는다.
    final int lapsed = advice?.lapse() ?? 0;
    final BatchOutcome batch = await runOrderBatch(
      draft.drafts,
      brokers: brokers,
      ledger: _UnsettledPastDays(ledger, await _unsettledBefore(today)),
      limitStateFor: limitStateFor,
      limitConfig: config.limits,
      buyCostRate: config.buyCostRate,
      execPolicy: config.execPolicy,
      operatingMode: config.operatingMode,
      configHash: config.configHash,
      lease: lease,
      potGate: config.potGate,
      advice: advice,
      advisedCash: switch (advice) {
        final AdviceBook a =>
          (String account, List<OrderIntentDraft> issuing) async =>
              a.openCashEffect(account, issuing, costRate: config.buyCostRate),
        null => null,
      },
      sellWait: config.runMode == RunMode.simInternal
          ? const SellWait.none()
          : SellWait(sleep: sleep),
      carried: carry.carried,
      unsentSells: draft.unsentSells,
      cancelledSells: await cancelledSellsOf(ledger, carry, today: today),
      ownOrders: own,
      openingCash: live ? _openingCash(today) : const <String, Never>{},
    );
    final ReconReport recon = await _reconcile(today);
    return JobBody<KrOrderOpenReport>(
      KrOrderOpenReport(
        skippedReason: null,
        unknowns: unknowns,
        carry: carry,
        targets: all,
        draftIssues: draft.issues,
        batch: batch,
        recon: recon,
      ),
      alerts: <String>{
        ...batch.alertCodes,
        // 🆕 R493 — 오늘 새 안내가 났다(한 회차에 하나로 묶는다 · 끊긴 뒤 다시 돈 회차도 말한다).
        if (batch.outcomes.any(
          (ExecutionOutcome o) => o.status == ExecutionStatus.advised,
        ))
          AlertCodes.adviceIssued,
        if (lapsed > 0) AlertCodes.adviceExpired,
        // 🆕 R417(미결 538 · 04 §3-1 ③-5 «배치를 막고 P1») — 계좌를 못 읽었거나 지난 날 주문이 보여 통째로 보류한 계좌가 있다.
        if (batch.held.isNotEmpty) AlertCodes.staleOrdersHeld,
        ...recon.alertCodes,
        if (unsure) AlertCodes.orderOutcomeUnknown,
      },
      note:
          '초안 ${draft.drafts.length} · 이월 ${carry.targets.length} · 버림 ${carry.dropped.length} · 대사 ${recon.action.code}'
          '${batch.deferred.isEmpty ? '' : ' · 넘김 ${batch.deferred.length}'}'
          '${batch.warnings.map((String w) => ' · $w').join()}',
    );
  });

  /// 일 마감 확인(15:40 뒤 · R42 S5).
  Future<JobRun<KrOrderCloseReport>> runClose({TradeDate? sessionDay}) =>
      _run<KrOrderCloseReport>(KrJobs.orderClose, sessionDay, (
        TradeDate today,
      ) async {
        final DateTime now = nowUtc();
        final UnknownResolutionReport unknowns = await resolveUnknownOrders(
          ledger: ledger,
          brokers: brokers,
          nowUtc: now,
        );
        final FillSyncReport fills = await runFillSync(
          ledger: ledger,
          brokers: brokers,
          tradeDate: today,
          nowUtc: now,
          dayEnd: true,
          costs: config.fillCosts,
          keepOpenOnFailure: true,
        );
        // 🆕 R397(미결 494) — 못 물은 계좌가 있으면 여기서 멈춘다: 계획은 정리하지 않고(체결을 모른다) · 알림은 전과 같은 P0(하루 한 건) ·
        // 회차는 실패(= 늦은 끝까지 다음 깨어남이 다시 돈다).
        if (fills.unavailableAccounts.isNotEmpty) {
          await alerts.emit(checkOf(KrJobs.orderClose), const <String>{
            AlertCodes.orderOutcomeUnknown,
          });
          throw _DayEndUnconfirmed(fills.unavailableAccounts.length);
        }
        // 🆕 E14c2(R74 M4 · M5) — 그날 발주 · 체결이 끝난 뒤 계획 행을 정리(끝남 = DONE · 기한 지남 = EXPIRED).
        final int settled = await plannedWork.settle(today);
        // 🆕 R493 — 지난 안내를 닫고 · 오늘까지인데 아직 적지 않은 것을 한 번 더 말한다.
        final int lapsed = advice?.lapse() ?? 0;
        final int due = advice?.dueOn(today) ?? 0;
        return JobBody<KrOrderCloseReport>(
          KrOrderCloseReport(
            unknowns: unknowns,
            fills: fills,
            plannedSettled: settled,
          ),
          alerts: <String>{
            if (fills.unresolved.isNotEmpty || unknowns.ambiguous.isNotEmpty)
              AlertCodes.orderOutcomeUnknown,
            if (lapsed > 0) AlertCodes.adviceExpired,
            if (due > 0) AlertCodes.adviceDueSoon,
          },
          note:
              '체결 ${fills.applied.length}건을 반영했습니다. '
              '체결되지 않고 끝난 주문은 ${fills.expired.length}건, '
              '아직 결과를 모르는 주문은 ${fills.unresolved.length}건, '
              '정리한 계획은 $settled건입니다.',
        );
      });

  /// 장 시작 전 대사(07:00 · R42 S6).
  Future<JobRun<ReconReport>> runDailyReconcile({TradeDate? sessionDay}) =>
      _run<ReconReport>(KrJobs.reconcile, sessionDay, (TradeDate today) async {
        final ReconReport r = await _reconcile(today);
        return JobBody<ReconReport>(
          r,
          alerts: r.alertCodes,
          note: switch (r.action) {
            ReconAction.matched => PingText.reconMatched,
            ReconAction.transient => PingText.reconTransient,
            ReconAction.blocked => PingText.reconBlocked,
            ReconAction.unavailable => PingText.reconUnavailable,
          },
        );
      });
}
