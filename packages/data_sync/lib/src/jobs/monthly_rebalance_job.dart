// `monthly_rebalance` 본체 · 계획 보관 · 오늘의 대상(설계 13 §8 R48 P1~P10 · 🆕 06 M1-28 둘째 몫).
//
// 🔴 발화 = 월 마지막 KR 세션의 **다음 KR 세션 08:00**(발주자 결정 2026-11-04) — 판정은 월말 종가 + 그날 미국 종가까지 본다(골든과 같다).
//    그래서 이 잡이 먼저 국면을 다시 계산 · 덧붙이고, 월말 미국 세션 값이 아직 없으면 **계획 없이 실패**한다(fail-closed).
// 🔴 저장은 한 트랜잭션이다 — `plan_snapshot`(REBALANCE) · `rebalance_event`(MONTHLY_REGULAR) · `decision_log`(REBALANCE).
//    같은 월말 계획이 이미 있으면 아무것도 바꾸지 않고 그것을 보고한다(멱등 — 다시 돌려도 안전).
// 🔴 POT 현금 = 체결에서 다시 센다(🆕 E11f3 · R49 Q6 — `potCashFlowsSinceLiquidation`) · 예약 원화 = 0(S7).
// 🔴 계층 B 판정(E11g)은 저장 뒤에 건다 — 이 판에는 자리만 있다.
// 🆕 R247(R50 T10) — 🔴 계층 B 판정을 계획 **앞**으로 옮겼다: 계획이 판정 뒤 자금 상한(`p0sRiskCapsOf` — PROBATION 0.5 ·
//    RETIRED 0 · C = 회수처라 없음)을 읽어 전이한 달의 계획부터 상한이 걸린다(03 §1-5 «진입 즉시»). 판정 실패는 잡아 두고
//    계획을 저장한 뒤 던진다(R50 T8 «계획은 남는다 · 다시 돌리면 판정만» 그대로). 상한이 걸리면 `outputs.risk_caps` ·
//    A 를 아직 줄이지 않은 낮춤 전이가 있으면 A 축소 매도 대상(`RISK-P0S_A-{종목}-{월말}`)을 계획에 더한다.
// 🆕 E13d1 — 월말 이하 마지막 스냅숏이 STOPPED 면 계획 행 0(SPEC v2.40 04 §2 «리밸런싱 모두 중단» · R60 B2) ·
//    계층 B 판정은 그대로 · 🔴 `exposureMultiplier` 를 곱하지 않는다(곱하면 B · C 가 팔린다 = 청산).
// 🆕 E3d-3 — SAF-306 과세연도 금융소득 단계(04 §1 Level 3 v2.46 · [P0sIncomeWarnSetup] 을 넘길 때만) — 과세계좌의 해외 ETF
//    브로커 체결(처음부터 · 평균 단가) + 살아 있는 분배금 → 이달 말 누계 · 과세연도 첫 초과 월 = 알림 1건(보고 `alerts`).
//    계획 · 계층 B 와 무관하게 세 길(새로 · 이미 있음 · STOPPED) 모두 보고에 싣는다 · 셈 실패 = «계측 불가» 한 줄 · 알림 0.
// 🆕 E3d-4 — SAF-307 · 원화 유동성 월 집계(04 §1 Level 3 v2.46 «307 월간 보고(초과 일수)» · 앱 01 §36 K193 · [P0sWarnSetup] 을
//    넘길 때만) — 그 달 KR 세션마다 일간 잡과 같은 방식으로 노출을 다시 센다(지금 보유 − 그 뒤 체결 · 그날 종가 · 그날 평가 행 현금 ·
//    R176 «저장 0 · 재계산»). 기준선 넘은 날 · 원화 유동성 밑 날 · 계측 없는 날 → 보고 한 줄 · 알림 0 · 세 길 모두.
// 🆕 R381(01 §8 미결 481 · 482 · R23 D4 «계획 대상이 하나라도 결측 = 그날 계획 중단 · 부분 계획 금지») — 🔴 새 계획 · 재개 child 는
//    빈 시세를 먼저 받고([PlanDataRefill] — 이미 최신이면 부르지 않는다) · 그래도 계획 종목이나 가진 종목의 종가가 비면
//    [MonthEndDataGapError](아무것도 쓰지 않음). 계획기의 «안 가진 종목의 종가 없음 = 건너뜀»(R48 P4)까지 가지 않는다.

import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';

import '../local/advice_sql.dart' show kFillOwnerJoinSql, strandedReservedSql;
import '../local/deposit_ledger.dart';
import '../local/monthly_report_source.dart'
    show ledgerCloseTextsOf, ledgerExposureTallyOf;
import '../local/order_ledger.dart'
    show
        SqliteOrderLedger,
        carriedIntentSql,
        kBrokerRejectedPrefix,
        skippedBeforeBroker;
import '../local/planned_work_store.dart'
    show monthlyPlanOneLine, plannedWorkIdOf, registerPlannedWork;
import '../local/position_replay_sql.dart'
    show kLedgerFillColumnsSql, ledgerFillRowOf;
import '../market/market_store.dart';
import '../market/regime_store.dart';
import 'daily_jobs.dart';
import 'plan_data_refill.dart' show PlanDataRefill;
import 'seasonal_a_job.dart' show potCashFlowsSinceLiquidation;
import 'tier_b_step.dart';

/// 월말 계획 실패 — 🔴 사유 = 종목 · 계좌 별칭 · 날짜만(금액 0). 아무것도 쓰지 않았다.
class MonthlyRebalanceError implements Exception {
  /// 실패를 만든다.
  const MonthlyRebalanceError(this.reason);

  /// 사유.
  final String reason;

  @override
  String toString() => 'MonthlyRebalanceError($reason)';
}

/// 🆕 R381 — 월말 계획에 쓸 시세가 비어 있다(계획 종목 · 가진 종목의 종가 또는 월말 미국 국면 값) — 🔴 조립 앱이 이 실패에만
/// `DATA_SOURCE_DOWN`(P1)을 낸다(R23 D4).
class MonthEndDataGapError extends MonthlyRebalanceError {
  /// 실패를 만든다.
  const MonthEndDataGapError(super.reason);
}

/// 월말 계획 id.
String rebalancePlanIdOf(String monthEnd) => 'REBAL-$monthEnd';

/// 월말 결정 id.
String monthEndDecisionIdOf(String monthEnd) => 'MONTH-END-$monthEnd';

/// 🆕 E14d2a(R76 Q4) — 결정 id → 월말 계획 id. 원 = `MONTH-END-{M}` → `REBAL-{M}` · 재개 child =
/// `PW-MONTH-END-{M}#RESUME-{T}` → `REBAL-{M}#RESUME-{T}` · 🆕 R384 child 의 child(`PW-PW-…#RESUME-{T}#RESUME-{U}`) =
/// 마지막 재판정 날 `REBAL-{M}#RESUME-{U}` · 모르는 꼴 = null.
String? rebalancePlanIdOfDecision(String decisionId) {
  final RegExpMatch? m = _monthEndDecision.firstMatch(decisionId);
  if (m == null) return null;
  final String monthEnd = m.group(1)!;
  final String? last = m.group(2); // 되풀이 묶음 = 마지막 것
  return last == null
      ? rebalancePlanIdOf(monthEnd)
      : resumeRebalancePlanIdOf(monthEnd, last);
}

final RegExp _monthEndDecision = RegExp(
  r'^(?:PW-)*MONTH-END-(\d{4}-\d{2}-\d{2})(?:#RESUME-(\d{4}-\d{2}-\d{2}))*$',
);

/// 🆕 R384 — 저장된 계획([asOf] · [outputs])의 결정 id — 재개 child 는 출력에 싣고 원 계획은 as-of 로 짓는다.
String planDecisionIdOf(String asOf, Map<String, Object?> outputs) =>
    outputs['decision_id'] as String? ?? monthEndDecisionIdOf(asOf);

/// 🆕 R384 — 월말 결정 id(원 · child)의 월말 M · 모르는 꼴 = null.
String? monthEndOfDecision(String decisionId) =>
    _monthEndDecision.firstMatch(decisionId)?.group(1);

/// 🆕 E14d2a(R76 Q1) — 재개 child 계획 id.
String resumeRebalancePlanIdOf(String monthEnd, String today) =>
    '${rebalancePlanIdOf(monthEnd)}#RESUME-$today';

/// 🆕 E14d2a(R76 Q1) — child 논리 id(원 계획의 «낸 적 있음»에 막히지 않게 · `@` · `+` 없음).
String resumeLogicalIdOf(String logicalDecisionId, String today) =>
    '$logicalDecisionId#R$today';

/// `monthly_rebalance` 보고.
class MonthlyRebalanceReport implements DailyJobReport {
  /// 보고를 만든다.
  const MonthlyRebalanceReport({
    required this.planId,
    required this.created,
    required this.monthEnd,
    required this.executionDay,
    required this.targets,
    required this.sleeveBHeld,
    required this.monthIndex,
    this.tierB,
    this.skippedReason,
    this.incomeWarn,
    this.exposureTally,
    this.capsStale = false,
  });

  /// 계획 id.
  final String planId;

  /// 이번에 만들었나(false = 이미 있던 것).
  final bool created;

  /// 판정한 월말.
  final String monthEnd;

  /// 집행 첫날.
  final String executionDay;

  /// 주문 대상.
  final List<OrderTarget> targets;

  /// B 보류(국면 모름).
  final bool sleeveBHeld;

  /// 램프 달.
  final int monthIndex;

  /// 🆕 E11g — 계층 B 판정 단계(R50 · 계획 저장 뒤).
  final TierBStepReport? tierB;

  /// 🆕 E13d1 — 계획을 만들지 않은 까닭(STOPPED = `BREAKER_STOPPED` · 만들었으면 null).
  final String? skippedReason;

  /// 🆕 E3d-3 — SAF-306 과세연도 금융소득 단계(단계를 켜지 않았으면 null).
  final P0sIncomeWarnStep? incomeWarn;

  /// 🆕 E3d-4 — SAF-307 · 원화 유동성 월 집계(단계를 켜지 않았으면 null · 알림 0).
  final P0sExposureTally? exposureTally;

  /// 🆕 R259(리뷰 3차 G-3) — «이미 있음» 길에서 이번 판정이 낮춤 전이를 냈는데 저장된 계획에 상한(`risk_caps`)이 없다
  /// (앞 회차 판정 실패 뒤 저장된 계획 · 그 달 계획은 상한 없이 집행 · 상한 · A 축소는 전이 뒤 첫 월말 계획부터).
  /// 🔵 보고 한 줄만 — 경보 코드는 계약 창 후보(지금 사전에 맞는 코드 없음).
  final bool capsStale;

  @override
  Set<String> get alerts => <String>{...?incomeWarn?.alerts};

  @override
  String toString() =>
      'MonthlyRebalanceReport($planId · ${created ? '새로' : '이미 있음'} · 대상 ${targets.length} · 집행 $executionDay · $tierB'
      '${incomeWarn == null ? '' : ' · 306 ${incomeWarn!.unavailable ?? (incomeWarn!.exceeded ? '넘음' : '안 넘음')}'}'
      '${exposureTally == null ? '' : ' · ${exposureTally!.line}'}'
      '${capsStale ? ' · 계획 상한 미반영(전이 뒤 첫 월말 계획부터)' : ''})';
}

List<Map<String, Object?>> _weightsJson(Map<String, double> w) =>
    <Map<String, Object?>>[
      for (final String k in <String>['A', 'B', 'C', 'POT'])
        <String, Object?>{'sleeve': k, 'weight': w[k]},
    ];

/// [day] 의 국면(같은 날짜 포함 as-of) — (방향 상태 · 쓴 행의 날짜). OK 가 아니거나 UNKNOWN = 상태 null.
/// 🆕 E11q2 — 월말 잡과 리밸런싱 미리보기(R173)가 같은 함수를 쓴다.
(DirectionState?, String?) monthEndRegimeAt(Database db, String day) {
  final ResultSet rs = db.select(
    'SELECT trade_date, status, direction_state FROM regime_score_daily WHERE trade_date <= ? '
    'ORDER BY trade_date DESC LIMIT 1',
    <Object?>[day],
  );
  if (rs.isEmpty) return (null, null);
  final String date = rs.first['trade_date'] as String;
  if (rs.first['status'] != 'OK') return (null, date);
  final Object? st = rs.first['direction_state'];
  for (final DirectionState d in DirectionState.values) {
    if (d.code == st) return (d, date);
  }
  return (null, date);
}

/// 월말 계획 저장소(`plan_snapshot` REBALANCE · R48 P7).
class SqliteRebalancePlanStore {
  /// 저장소를 만든다.
  SqliteRebalancePlanStore(this._db);

  final Database _db;

  /// [monthEnd] 의 계획 출력(없으면 null).
  Map<String, Object?>? outputsOf(String monthEnd) {
    final ResultSet rs = _db.select(
      "SELECT outputs FROM plan_snapshot WHERE kind = 'REBALANCE' AND plan_id = ?",
      <Object?>[rebalancePlanIdOf(monthEnd)],
    );
    return rs.isEmpty
        ? null
        : jsonDecode(rs.first['outputs'] as String) as Map<String, Object?>;
  }

  /// [before] 앞 마지막 계획의 (월말 · 출력)(없으면 null).
  (String, Map<String, Object?>)? lastBefore(String before) {
    final ResultSet rs = _db.select(
      "SELECT as_of_trade_date, outputs FROM plan_snapshot WHERE kind = 'REBALANCE' "
      'AND as_of_trade_date < ? ORDER BY as_of_trade_date DESC LIMIT 1',
      <Object?>[before],
    );
    if (rs.isEmpty) return null;
    return (
      rs.first['as_of_trade_date'] as String,
      jsonDecode(rs.first['outputs'] as String) as Map<String, Object?>,
    );
  }

  /// 가장 최근 계획의 (as-of · 만료 · 출력)(없으면 null) — 🆕 E14d2a 동률 차례 = 계산 시각 · 계획 id(R76 Q2).
  (String, String, Map<String, Object?>)? latest() {
    final ResultSet rs = _db.select(
      "SELECT as_of_trade_date, expires_at, outputs FROM plan_snapshot WHERE kind = 'REBALANCE' "
      'ORDER BY as_of_trade_date DESC, computed_at DESC, plan_id DESC LIMIT 1',
    );
    if (rs.isEmpty) return null;
    return (
      rs.first['as_of_trade_date'] as String,
      rs.first['expires_at'] as String,
      jsonDecode(rs.first['outputs'] as String) as Map<String, Object?>,
    );
  }
}

List<OrderTarget> _targetsOf(Map<String, Object?> outputs) => <OrderTarget>[
  for (final Object? t
      in (outputs['targets'] as List<Object?>? ?? const <Object?>[]))
    orderTargetFromJson(t! as Map<String, Object?>),
];

/// 🆕 R259(리뷰 3차 G-U1) — SQL: [col](`{논리 id}@{집행일}`)의 논리 id 를 `+` 로 쪼갠 조각 가운데 바인드 값(`?` 하나)이 있다.
/// 단일 id = 조각 하나 · 순매매 결합 id(`A+B@일` · R34 U6) = 조각 여럿. 🔴 `LIKE` 를 쓰지 않는다(`_` · `%` 가 와일드카드 ·
/// `P0S_A` 에 `_`) — `instr` 로 `+{조각}+` 를 찾는다. `@` 없는 값 = 빈 논리 id(맞는 조각 0).
String _decisionComponentSql(String col) =>
    "instr('+' || substr($col, 1, instr($col, '@') - 1) || '+', '+' || ? || '+') > 0";

/// 🆕 R259(리뷰 3차 G-1) — 거부(REJECTED)된 의도를 «냄»으로 보지 않는 계획 대상: 계층 B 의 A 축소 매도
/// (`RISK-P0S_A-…` · 재개 child `…#R{T}` 포함). 거부(리스 무효 · 킬스위치 · UNKNOWN 미해소 · 원장 확인 불가 · 브로커 거절)면
/// 다음 세션에 같은 논리 id 의 새 키(`@{그날}`)로 다시 낸다 — 축소는 다음 달 계획이 대신 메우지 못한다(R247 한 번 · 03 §1-5 «진입 즉시»).
/// 🆕 R424(01 §8 미결 529) — 브로커를 부르기 전에 멈춘 건너뜀(SKIPPED · 접수 전에 앱이 멈춤 · 직전 킬스위치 · 리스 무효)도 거부와 같다.
/// 🔵 그 밖의 건너뜀(dryRun · 수량 0)은 «냄» 그대로(dryRun 날마다 같은 행이 쌓이지 않게) · 다른 대상은 지금처럼 거부도 «냄»
/// (다음 월말 계획이 흡수 — 리뷰 3차 G-1 범위).
bool _retriesRejectedPlanTarget(OrderTarget t) =>
    t.strategyId == P0sStrategyIds.sleeveA &&
    t.logicalDecisionId.startsWith('RISK-${P0sStrategyIds.sleeveA}-');

/// 이미 낸 대상인가 — 멱등키와 같은 축(논리 id@집행일 · 종목 · 방향 · 04 §3-2). 🔴 논리 id 만으로 보지 않는다 —
/// 한 논리 id 에 대상이 여럿이다(예 `C-REBAL-{월말}` = 채권 · 금).
/// 🆕 R259(리뷰 3차 G-U1) — 🔴 같은 (계좌 · 종목)의 대상 둘 이상은 순매매로 의도 하나(`A+B@일`)가 된다 → 논리 id 를 결합 id 의
/// **조각**과 비교한다(접두만 보면 둘 다 «안 냄» → 계획 만료까지 매 세션 같은 주문 재발주). 결합 의도의 방향은 순방향이라
/// 대상 방향과 다를 수 있다 → 결합 의도면 방향을 보지 않는다(그 대상은 상계로 이미 쓰였다) · 단일 id = 방향까지 같아야 한다.
/// 🆕 R259(G-1) · R424 — [_retriesRejectedPlanTarget] 대상은 나가지 않은 것이 확실한 의도(거부 · 브로커를 부르기 전 건너뜀)를 세지 않는다.
/// 🔴 결과를 모르는 것(UNKNOWN · SUBMITTING)은 늘 «냄»이다(두 번 팔지 않는다).
bool planTargetIssued(Database db, OrderTarget t) {
  final bool retries = _retriesRejectedPlanTarget(t);
  return db
      .select(
        'SELECT status, error_message FROM order_intents WHERE $_planTargetIntentSql',
        <Object?>[t.logicalDecisionId, t.symbol, t.side.wire],
      )
      .any(
        (Row r) =>
            !retries ||
            !(r['status'] == 'REJECTED' ||
                r['status'] == 'SKIPPED' &&
                    skippedBeforeBroker(r['error_message'] as String?)),
      );
}

/// 🆕 R424(01 §8 미결 529) — 다시 낼 대상([_retriesRejectedPlanTarget])의 의도가 아직 접수 전(RESERVED)에 멈춰 있나.
/// 접수 도중 앱이 죽은 것이다 — 다음 날 재개가 «나가지 않았다»(SKIPPED)로 닫아야 다시 낼 수 있으므로 그날 마감이 계획을 끝내면 안 된다.
/// 🔴 그날 안에 다시 내지는 않는다([planTargetIssued] 는 RESERVED 를 «냄»으로 본다 — 지금 도는 배치의 의도일 수 있다).
bool planTargetInterrupted(
  Database db,
  Map<String, Object?> outputs,
) => _targetsOf(outputs)
    .where(_retriesRejectedPlanTarget)
    .any(
      (OrderTarget t) => db.select(
        "SELECT 1 FROM order_intents WHERE $_planTargetIntentSql AND ${strandedReservedSql('order_intents')} LIMIT 1",
        <Object?>[t.logicalDecisionId, t.symbol, t.side.wire],
      ).isNotEmpty,
    );

// 대상의 의도 행 조건([planTargetIssued] 설명) — 인자 = 논리 id · 종목 · 방향.
final String _planTargetIntentSql =
    "${_decisionComponentSql('decision_id')} AND symbol = ? "
    "AND (side = ? OR instr(decision_id, '+') > 0)";

/// 🆕 R384(01 §8 미결 488) — **막혀서 한 건도 못 나간** 월말 계획이면 마지막으로 막힌 집행일 · 아니면 null.
///
/// 하나라도 나갔으면(접수 뒤 어느 상태든 · 안내 · 브로커 거절 · 결과 불명 뒤 없음) null — 남은 대상까지 다시 계산하면 이미 나간
/// 주문의 이월과 겹쳐 두 번 살 수 있다 → 지금처럼 다음 월말이 메운다. 막힘 = core `isTemporaryOrderBlock`.
/// 🔴 [planTargetIssued] 는 그대로 «냄»이다 — 낡은 **월말 금액**으로 다시 내지 않는다(R76). 되살리는 자리 = `ResumeJob`(그날 금액).
String? blockedPlanDay(Database db, Map<String, Object?> outputs) {
  String? last;
  for (final OrderTarget t in _targetsOf(outputs)) {
    for (final Row r in db.select(
      'SELECT status, error_message, trade_date FROM order_intents WHERE $_planTargetIntentSql',
      <Object?>[t.logicalDecisionId, t.symbol, t.side.wire],
    )) {
      final String? message = r['error_message'] as String?;
      final bool sent =
          (r['status'] != 'REJECTED' && r['status'] != 'SKIPPED') ||
          (message ?? '').startsWith(kBrokerRejectedPrefix) ||
          (message ?? '').startsWith(kUnknownNotFoundPrefix);
      if (sent) return null;
      final String day = r['trade_date'] as String;
      if (isTemporaryOrderBlock(message) && day.compareTo(last ?? '') > 0) {
        last = day;
      }
    }
  }
  return last;
}

/// 🆕 R433(01 §8 미결 574) — «막혀서 한 건도 못 나간» 계획([blockedPlanDay])이 맡은 논리 id 들(그런 계획이 아니면 빈 묶음).
/// 그 계획은 재개가 그날 금액으로 다시 계산한다(R384 · 끝내 못 하면 그때 말한다) → 빠진 주문이 아니다.
Set<String> blockedPlanDecisions(Database db, Map<String, Object?> outputs) =>
    blockedPlanDay(db, outputs) == null
    ? const <String>{}
    : <String>{
        for (final OrderTarget t in _targetsOf(outputs)) t.logicalDecisionId,
      };

/// 🆕 R389 — [decisionId] 의 월말 계획에서 [session] 에 실효된 주문(🆕 R435 매도가 덜 팔려 못 산 몫도)이 있나(있으면 다음 세션에 그대로 이월된다 —
/// 그 계획까지 다시 계산하면 두 번 산다 · child 는 논리 id 가 달라 서로를 모른다).
bool planExpiredOn(Database db, String decisionId, TradeDate session) {
  final String? planId = rebalancePlanIdOfDecision(decisionId);
  if (planId == null) return false;
  final ResultSet rs = db.select(
    "SELECT outputs FROM plan_snapshot WHERE plan_id = ? AND kind = 'REBALANCE'",
    <Object?>[planId],
  );
  if (rs.isEmpty) return false;
  return _targetsOf(
    jsonDecode(rs.first['outputs'] as String) as Map<String, Object?>,
  ).any(
    (OrderTarget t) => db.select(
      'SELECT 1 FROM order_intents WHERE $_planTargetIntentSql AND trade_date = ? AND $carriedIntentSql LIMIT 1',
      <Object?>[t.logicalDecisionId, t.symbol, t.side.wire, session.yyyyMmDd],
    ).isNotEmpty,
  );
}

/// 🆕 R409 — [decisionId] 의 월말 계획이 [today] 에 [today] 금액으로 세운 것인가(놓친 계획을 늦게 세운 것 · 재개 child).
/// 그날 안에는 다시 계산하지 않는다 — 아침에 낸 주문의 체결이 아직 원장에 없어 같은 매수를 또 계산한다(R389 와 같은 까닭).
bool planPricedOn(Database db, String decisionId, TradeDate today) =>
    _planFirstDueOn(db, decisionId, today)?['valuation_day'] != null;

/// 🆕 R474(01 §8 미결 705 ㉮) — [decisionId] 의 월말 계획이 [today] 아침에 제때 세운 것인가(집행 첫날 = 오늘 · 금액 = 어제 종가 = 월말 종가).
/// 늦게 세운 것 · 재개 child 는 [planPricedOn] 이다.
bool planMadeOnTime(Database db, String decisionId, TradeDate today) {
  final Map<String, Object?>? o = _planFirstDueOn(db, decisionId, today);
  return o != null && o['valuation_day'] == null;
}

// [decisionId] 의 월말 계획 가운데 집행 첫날이 [today] 인 것의 출력(아니면 null).
Map<String, Object?>? _planFirstDueOn(
  Database db,
  String decisionId,
  TradeDate today,
) {
  final String? planId = rebalancePlanIdOfDecision(decisionId);
  if (planId == null) return null;
  final ResultSet rs = db.select(
    "SELECT outputs FROM plan_snapshot WHERE plan_id = ? AND kind = 'REBALANCE'",
    <Object?>[planId],
  );
  if (rs.isEmpty) return null;
  final Map<String, Object?> o =
      jsonDecode(rs.first['outputs'] as String) as Map<String, Object?>;
  return o['execution_day'] == today.yyyyMmDd ? o : null;
}

/// 🆕 E14c2(R74 M4) — 계획의 대상 가운데 아직 낸 적 없는 것(`StoredPlanTargetSource` · 평시 정리가 같은 축).
List<OrderTarget> unissuedPlanTargets(
  Database db,
  Map<String, Object?> outputs,
) => <OrderTarget>[
  for (final OrderTarget x in _targetsOf(outputs))
    if (!planTargetIssued(db, x)) x,
];

/// 🆕 R405(01 §8 미결 514) — [today] 마감 때 계획에 더 낼 것이 없나: 대상마다 낸 적이 있거나([planTargetIssued]) **다시 내도 0주**다.
///
/// 0주로 끝난 대상(한 주 값이 안 되는 금액 · 계좌 돈이 모자라 0주로 줄어든 매수)은 의도 행을 남기지 못한다(`order_intents.quantity > 0`)
/// → 행만 보면 살 수 있는 것을 다 산 달도 끝나지 않고, 하루만 꺼져도 재개가 달 가운데에 그 달 계획을 다시 계산한다. 그래서 행이 없는 대상을
/// 오늘 주문 잡과 같은 기준가(전 세션 종가)로 다시 세어 본다(core [nothingToOrder]).
/// - 한 주 값이 안 되는 금액 · 서로 지워진 매매 = 그날 끝.
/// - 계좌 돈이 모자란 매수 = 집행일부터 [kCarrySessionLimit] 세션까지는 미완(이월된 매도 · 늦은 이체의 돈을 기다린다 — 03 §5-4) · 그날에도 계좌
///   예수금([brokers])으로 한 주를 못 사면 끝(남은 차이는 다음 월말이 메운다). 그 전에는 브로커 호출 0.
/// 🔴 다른 까닭으로 행이 없는 대상(조회 실패로 보류 · 주문 잡이 안 돎 · 종가 · 보유 · 예수금을 모름 · 첫 돈이 아직 안 들어온 계좌)은
///    지금처럼 미완이다 — 다음 날 `kr_order` 가 다시 낸다.
/// 🆕 R452 [awaitsFirstMoney] = false — 첫 돈이 안 들어온 계좌도 «돈이 모자란 것»으로 센다(계획이 끝난 뒤 «끝내 못 나갔나»를 묻는 재개만).
Future<bool> planFullyIssued(
  Database db,
  Map<String, Object?> outputs, {
  required TradeDate today,
  required ExchangeCalendar kr,
  required Map<String, OrderBroker> brokers,
  required Map<String, String> accountByStrategy,
  bool awaitsFirstMoney = true,
}) async {
  final List<OrderTarget> left = unissuedPlanTargets(db, outputs);
  if (left.isEmpty) return true;
  final bool waitsForCash =
      kr
          .nthSessionBefore(today, kCarrySessionLimit - 1)
          .yyyyMmDd
          .compareTo(outputs['execution_day']! as String) <
      0;
  return nothingToOrderOn(
    db,
    left,
    today: today,
    kr: kr,
    brokers: waitsForCash ? const <String, OrderBroker>{} : brokers,
    accountByStrategy: accountByStrategy,
    awaitsFirstMoney: awaitsFirstMoney,
  );
}

/// [left] 를 [today] 의 기준가(전 세션 종가) · 지금 보유 · 계좌 예수금([brokers])으로 다시 내 봐도 0주인가(core [nothingToOrder]).
/// 🆕 R504 — [planFullyIssued] 에서 떼었다(끝난 계절 매수의 남은 몫도 같은 눈으로 본다).
Future<bool> nothingToOrderOn(
  Database db,
  List<OrderTarget> left, {
  required TradeDate today,
  required ExchangeCalendar kr,
  required Map<String, OrderBroker> brokers,
  required Map<String, String> accountByStrategy,
  required bool awaitsFirstMoney,
}) => nothingToOrder(
  left,
  closeTexts: ledgerCloseTextsOf(
    db,
    kr.nthSessionBefore(today, 1).yyyyMmDd,
    <String>{for (final OrderTarget t in left) t.symbol},
  ),
  holdings: <(String, String), int>{
    for (final Row h in db.select(
      "SELECT strategy_id, symbol, quantity FROM positions WHERE market = 'KR'",
    ))
      (h['strategy_id'] as String, h['symbol'] as String): h['quantity'] as int,
  },
  config: DraftConfig(
    limitOffsetPct: kP0sLimitOffsetPct,
    buyCostRate: kP0sBuyCostRate,
    accountByStrategy: accountByStrategy,
  ),
  brokers: brokers,
  awaitsFirstMoney: awaitsFirstMoney,
);

/// `monthly_rebalance`(월말 다음 KR 세션 08:00 · R48).
class MonthlyRebalanceJob {
  /// 잡을 만든다 — [cash] = 계좌 별칭 → 브로커(D+2) · [pensionAlias] = 연금 계좌 별칭 ·
  /// [regimeConfigHash] = 국면 설정 지문 · [configHash] = 계획 설정 지문.
  MonthlyRebalanceJob(
    this._db, {
    required this._mode,
    required this._kr,
    required this._us,
    required this._clock,
    required Map<String, OrderBroker> cash,
    required this._holdings,
    required this._pensionAlias,
    required this._regimeConfigHash,
    required this._configHash,
    String pensionDeclaredOutsideText = '0',
    MonthEndConfig? config,
    this._parkingSymbol = kP0sParkingSymbol,
    this._tierBCard = p0sTierBCard,
    this._incomeWarn,
    this._exposureTally,
    this._refill,
  }) : _cash = Map<String, OrderBroker>.unmodifiable(cash),
       _pensionOutside = pensionDeclaredOutsideText,
       _config = config ?? p0sMonthEndConfig() {
    if (cash.isEmpty) throw ArgumentError('현금 계좌가 없다');
  }

  final Database _db;
  final RunMode _mode;
  final ExchangeCalendar _kr;
  final ExchangeCalendar _us;
  final Clock _clock;
  final Map<String, OrderBroker> _cash;
  final Future<List<LedgerHolding>> Function() _holdings;
  final String _pensionAlias;
  final String _regimeConfigHash;
  final String _configHash;
  final String _pensionOutside;
  final MonthEndConfig _config;
  final String _parkingSymbol;
  final TierBCard? Function() _tierBCard;
  final P0sIncomeWarnSetup? _incomeWarn;

  /// 🆕 E3d-4 — 켜면 SAF-307 · 원화 유동성 월 집계를 보고에 싣는다(범주 표 · 문턱 = 일간 잡과 같은 것).
  final P0sWarnSetup? _exposureTally;

  /// 🆕 R381 — 계획 앞에 빈 시세를 메우는 자리(null = 메우지 않는다 · 비었으면 실패는 그대로).
  final PlanDataRefill? _refill;

  List<String> get _planSymbols => <String>{
    for (final (String s, _) in _config.bAssets) s,
    _config.cBondSymbol,
    _config.cGoldSymbol,
    _parkingSymbol,
  }.toList()..sort();

  Map<String, String> _closeTexts(String day, Iterable<String> symbols) =>
      ledgerCloseTextsOf(_db, day, symbols);

  /// 🔴 R23 D4 — [day] 의 계획 종목 · 가진 종목 종가가 하나라도 없으면 [MonthEndDataGapError](판정 = `daily_data` 와 같은
  /// [judgeKrPlanDay] · 계획이 쓰는 원가 종가까지 본다).
  void _requireCloses(TradeDate day, List<LedgerHolding> held) {
    final List<String> symbols = <String>{
      ..._planSymbols,
      for (final LedgerHolding h in held) h.symbol,
    }.toList()..sort();
    final String d = day.yyyyMmDd;
    final KrDayVerdict v = judgeKrPlanDay(
      day,
      symbols,
      SqliteMarketStore(_db)
          .krBars(symbols, from: _kr.nthSessionBefore(day, 1).yyyyMmDd, to: d),
      _kr,
    );
    final Map<String, DataGapCause> bad = <String, DataGapCause>{
      for (final DataIssue i in v.issues)
        if (i.cause != DataGapCause.calendarSuspect) i.key: i.cause,
    };
    final Map<String, String> raw = _closeTexts(d, symbols);
    final List<String> why = <String>[
      for (final String s in symbols)
        if (bad[s] case final DataGapCause c)
          '$s ${c.wire}'
        else if (!raw.containsKey(s))
          '$s NO_RAW_CLOSE',
    ];
    if (why.isNotEmpty) {
      throw MonthEndDataGapError('종가 없음($d): ${why.join(' · ')}');
    }
  }

  /// 🔴 R389(미결 492) — [today] 앞 주문 가운데 체결을 아직 확인하지 못한 것이 있으면 보유를 모르는 것이다 → 계획하지 않는다
  /// (이미 산 것을 또 산다). 마감은 `ResumeJob` 이 주문 잡마다 다시 확인한다.
  void _requireSettled(TradeDate today) {
    final List<TradeDate> open = SqliteOrderLedger.openDaysBefore(_db, today);
    if (open.isEmpty) return;
    throw MonthlyRebalanceError(
      '체결을 확인하지 못한 지난 주문이 있다'
      '(${open.map((TradeDate d) => d.yyyyMmDd).join(' · ')})',
    );
  }

  /// 🔴 🆕 R451 — 09:10 에 계획이 없어 이월 주문만 나간 날, 늦게 선 계획은 그 몫을 모르고 또 산다(다시 하는 09:30 · 10:30) → 그날은 세우지 않고
  /// 던진다. 다음 거래일 아침에 재개가 그날 보유로 세운다(`ResumeJob._planMissed`).
  void _requireNothingSent(TradeDate today) {
    if (!SqliteOrderLedger.uncountedOn(_db, today)) return;
    throw const MonthlyRebalanceError('오늘 낸 주문이 아직 보유에 없다 — 다음 거래일에 세운다');
  }

  (DirectionState?, String?) _regimeAt(String day) =>
      monthEndRegimeAt(_db, day);

  bool _hasNext(ExchangeCalendar cal, String day) {
    try {
      cal.nextSession(TradeDate(day));
      return true;
    } on StateError {
      return false;
    }
  }

  /// [monthEnd] 다음 달 월말의 다음 KR 세션(만료 = 다음 판정 날).
  String _nextJudgementDay(String monthEnd) {
    TradeDate d = _kr.nextSession(TradeDate(monthEnd));
    while (!_kr.isLastSessionOfMonth(d)) {
      d = _kr.nextSession(d);
    }
    return _kr.nextSession(d).yyyyMmDd;
  }

  /// 계층 B 단계(R50 T1 · T8) — 실패 = [MonthlyRebalanceError](계획은 그대로 · 다시 돌리면 판정만).
  /// 월말 **이하** 마지막 스냅숏의 레벨(없으면 NORMAL).
  BreakerLevel _breakerAt(String monthEnd) {
    final ResultSet rs = _db.select(
      'SELECT breaker_level FROM equity_snapshot WHERE trade_date <= ? ORDER BY trade_date DESC LIMIT 1',
      <Object?>[monthEnd],
    );
    return rs.isEmpty
        ? BreakerLevel.normal
        : BreakerLevel.fromCode(rs.first['breaker_level'] as String);
  }

  TierBStepReport _tierB(TradeDate monthEnd) {
    try {
      return TierBStep(_db, clock: _clock, card: _tierBCard).run(monthEnd);
    } on TierBError catch (e) {
      throw MonthlyRebalanceError('계층 B: ${e.reason}');
    }
  }

  /// 🆕 E3d-3 — SAF-306 단계(켜지 않았으면 null). 과세계좌([P0sIncomeWarnSetup.taxableAccountAlias])의
  /// 해외 ETF 브로커 체결(종목별 · 입력 차례 · 처음부터 — 수기 체결은 포지션 재생과 같이 빠진다) · 살아 있는 분배금
  /// (`ledger_event` DISTRIBUTION 원 행 중 되돌려지지 않은 것 · 세전).
  P0sIncomeWarnStep? _incomeStep(String monthEnd) {
    final P0sIncomeWarnSetup? s = _incomeWarn;
    if (s == null) return null;
    final String month = monthEnd.substring(0, 7);
    final List<String> symbols = s.taxableSymbols.toList()..sort();
    final String marks = List<String>.filled(symbols.length, '?').join(', ');
    final Map<String, List<LedgerFillRow>> fills =
        <String, List<LedgerFillRow>>{};
    final List<P0sDistribution> dist = <P0sDistribution>[];
    try {
      for (final Row r in _db.select(
        'SELECT i.symbol AS fill_symbol, $kLedgerFillColumnsSql FROM executions e '
        '$kFillOwnerJoinSql '
        "WHERE i.market = 'KR' AND i.account = ? AND i.symbol IN ($marks) ORDER BY e.rowid",
        <Object?>[s.taxableAccountAlias, ...symbols],
      )) {
        (fills[r['fill_symbol'] as String] ??= <LedgerFillRow>[]).add(
          ledgerFillRowOf(r),
        );
      }
      for (final Row r in _db.select(
        'SELECT l.effective_date, l.symbol, l.amount_krw FROM ledger_event l '
        "WHERE l.kind = 'DISTRIBUTION' AND l.entry_kind = 'ORIGINAL' AND l.account_alias = ? "
        'AND l.symbol IS NOT NULL AND l.amount_krw IS NOT NULL AND NOT EXISTS ('
        "SELECT 1 FROM ledger_event v WHERE v.entry_kind = 'REVERSAL' AND v.reverses_event_id = l.event_id) "
        'ORDER BY l.effective_date, l.event_id',
        <Object?>[s.taxableAccountAlias],
      )) {
        dist.add(
          P0sDistribution.fromLedger(
            effectiveDate: r['effective_date'] as String,
            symbol: r['symbol'] as String,
            amountKrw: (r['amount_krw'] as num).toDouble(),
          ),
        );
      }
    } on ArgumentError catch (e) {
      return P0sIncomeWarnStep(
        month: month,
        ytd: null,
        previousYtd: null,
        exceeded: false,
        unavailable: '금융소득: 장부 행: ${e.message}',
        alerts: const <String>[],
      );
    }
    return p0sMonthlyIncomeWarnStep(
      month: month,
      fillsBySymbol: fills,
      distributions: dist,
      setup: s,
    );
  }

  /// 🆕 E3d-4 — [monthEnd] 의 달 KR 세션마다 노출을 다시 센다(04 §1 Level 3 v2.46 · R176 «저장 0 · 재계산»):
  /// 그날 보유 = [held] − 그 뒤 집행일의 체결([holdingsBeforeFills]) · 종가 = 그날 저장 종가 · 현금 = 그날 평가 행.
  /// 평가 행 없음 · 원장 재생 실패 · 종가 없음 = 그날 계측 없음(까닭) · 알림 0.
  P0sExposureTally _tallyStep(
    TradeDate monthEnd,
    List<LedgerHolding> held,
    P0sWarnSetup setup,
  ) => ledgerExposureTallyOf(
    _db,
    mode: _mode,
    kr: _kr,
    monthEnd: monthEnd,
    held: held,
    setup: setup,
  );

  /// 🆕 R247 — A 축소 매도 대상(상한 < 1 · 아직 줄이지 않은 낮춤 전이가 있을 때만 · 종목 순).
  List<OrderTarget> _aCapTrims(
    List<LedgerHolding> held,
    TradeDate judgment,
    P0sRiskCaps caps,
  ) {
    if (caps.a >= 1.0 || !sleeveACapTrimDue(_db)) return const <OrderTarget>[];
    final Map<String, int> qty = <String, int>{};
    for (final LedgerHolding h in held) {
      if (h.strategyId != P0sStrategyIds.sleeveA) continue;
      qty[h.symbol] = (qty[h.symbol] ?? 0) + h.quantity;
    }
    return <OrderTarget>[
      for (final String sym in qty.keys.toList()..sort())
        if (sleeveACapTrim(
              symbol: sym,
              heldShares: qty[sym]!,
              capA: caps.a,
              judgmentDate: judgment,
            )
            case final OrderTarget t)
          t,
    ];
  }

  /// 🆕 R259(리뷰 3차 G-5) — 계획기 after 비중에 A 축소 매도를 반영한다(계획기와 같은 [day] 종가 · 같은 총평가 ·
  /// 판 돈 = 회수처 C). 축소 0 = 계획기 값 그대로.
  Map<String, double> _afterWithTrims(
    MonthEndRun run,
    List<OrderTarget> trims,
    List<LedgerHolding> held,
    String day,
  ) {
    if (trims.isEmpty) return run.weightsAfter;
    final Map<String, int> aShares = <String, int>{};
    for (final LedgerHolding h in held) {
      if (h.strategyId != P0sStrategyIds.sleeveA) continue;
      aShares[h.symbol] = (aShares[h.symbol] ?? 0) + h.quantity;
    }
    return weightsAfterACapTrims(
      run.weightsAfter,
      trims: trims,
      heldShares: aShares,
      closeTexts: _closeTexts(day, <String>{
        for (final OrderTarget t in trims) t.symbol,
      }),
      totalEquity: run.state.totalEquity,
    );
  }

  MonthlyRebalanceReport _report(
    String monthEnd,
    Map<String, Object?> o, {
    required bool created,
    required TierBStepReport tierB,
    required P0sIncomeWarnStep? incomeWarn,
    required P0sExposureTally? exposureTally,
    bool capsStale = false,
  }) => MonthlyRebalanceReport(
    planId: rebalancePlanIdOf(monthEnd),
    created: created,
    monthEnd: monthEnd,
    executionDay: o['execution_day']! as String,
    targets: _targetsOf(o),
    sleeveBHeld: o['sleeve_b_held'] == true,
    monthIndex: o['month_index']! as int,
    tierB: tierB,
    incomeWarn: incomeWarn,
    exposureTally: exposureTally,
    capsStale: capsStale,
  );

  /// 🆕 E14d2a(R76 Q1 · 🔴 발주자 결정 2026-11-13 «M 의 판정 + T 의 금액») — 낡은 월말 계획 [monthEnd] 의 재개일
  /// [today] child. 판정 입력(국면 · 브레이커 · 램프 달 · 월 종가 · 다음 세션 유무)은 원 계획(M) 그대로 · 보유 · 현금 ·
  /// 평가 종가 = T 앞 마지막 세션. 대상 수를 돌려준다(0 = 할 일 없음 · 아무것도 쓰지 않음).
  ///
  /// child 계획 `REBAL-{M}#RESUME-{T}`(as-of = T · 만료 = 원 계획 · 집행 = T · 논리 id = `{원}#R{T}`) + child
  /// `planned_work`(부모 = [parentWorkId]) = 한 트랜잭션 · 같은 날 다시 = 있는 child 그대로. 실패 = 예외(실행기가 센다).
  Future<int> replanAsOf(
    TradeDate monthEnd,
    TradeDate today, {
    required String parentWorkId,
    required String childDecisionId,
    required TradeDate dueBy,
  }) async {
    final String d = monthEnd.yyyyMmDd;
    final String t = today.yyyyMmDd;
    final String childPlanId = resumeRebalancePlanIdOf(d, t);
    final ResultSet have = _db.select(
      'SELECT outputs FROM plan_snapshot WHERE plan_id = ?',
      <Object?>[childPlanId],
    );
    if (have.isNotEmpty) {
      return _targetsOf(
        jsonDecode(have.first['outputs'] as String) as Map<String, Object?>,
      ).length;
    }
    final ResultSet orig = _db.select(
      "SELECT expires_at, outputs FROM plan_snapshot WHERE kind = 'REBALANCE' AND plan_id = ?",
      <Object?>[rebalancePlanIdOf(d)],
    );
    if (orig.isEmpty) {
      throw StateError('원 계획 없음: ${rebalancePlanIdOf(d)}');
    }
    final String expires = orig.first['expires_at'] as String;
    final Map<String, Object?> original =
        jsonDecode(orig.first['outputs'] as String) as Map<String, Object?>;
    final int monthIndex = original['month_index']! as int;
    // 🆕 R247 — 상한도 «M 의 판정» 그대로(원 계획에 실린 값 · 없으면 상한 없음).
    final P0sRiskCaps caps = P0sRiskCaps.fromJson(original['risk_caps']);
    final TradeDate valuationDay = _kr.nthSessionBefore(today, 1);
    final String valuation = valuationDay.yyyyMmDd;
    _requireSettled(today);
    await _refill?.kr();
    final List<LedgerHolding> held = await _holdings();
    _requireCloses(valuationDay, held);
    final String month = d.substring(0, 7);
    final SqliteMarketStore market = SqliteMarketStore(_db);
    final Map<String, List<double>> monthly = <String, List<double>>{
      for (final (String s, _) in _config.bAssets)
        s: monthlyLastCloses(<(String, double)>[
          for (final PriceBar b in market.readBars('KR', s))
            (b.tradeDate, b.close),
        ], month),
    };
    final (DirectionState?, String?) regime = _regimeAt(d);
    final MonthEndRun run;
    try {
      run = await computeMonthEndRun(
        monthEnd: monthEnd,
        holdings: held,
        closeTexts: _closeTexts(valuation, <String>{
          ..._planSymbols,
          for (final LedgerHolding h in held) h.symbol,
        }),
        cashAccounts: _cash,
        pensionRows: SqliteDepositLedger(_db).cashRows(_pensionAlias),
        pensionAlias: _pensionAlias,
        pensionOutsideText: _pensionOutside,
        potCashText: potCashOf(potCashFlowsSinceLiquidation(_db)).toString(),
        monthIndex: monthIndex,
        regimeState: regime.$1,
        monthlyCloses: monthly,
        hasNextKrSession: _hasNext(_kr, d),
        hasNextUsSession: _hasNext(_us, d),
        config: _config,
        parkingSymbol: _parkingSymbol,
        instruments: <String, InstrumentKind>{
          for (final String s in _planSymbols) s: InstrumentKind.etf,
        },
        caps: caps,
      );
    } on MonthEndInputError catch (e) {
      throw MonthlyRebalanceError(e.reason);
    }
    final List<OrderTarget> trims = _aCapTrims(held, monthEnd, caps);
    final List<OrderTarget> targets = <OrderTarget>[
      for (final OrderTarget x in <OrderTarget>[...run.targets, ...trims])
        orderTargetFromJson(<String, Object?>{
          ...orderTargetToJson(x),
          'logical_decision_id': resumeLogicalIdOf(x.logicalDecisionId, t),
        }),
    ];
    if (targets.isEmpty) return 0;
    final String now = _clock.nowUtc().toIso8601String();
    final String outputsJson = jsonEncode(<String, Object?>{
      'targets': <Object?>[
        for (final OrderTarget x in targets) orderTargetToJson(x),
      ],
      'execution_day': t,
      'month_index': monthIndex,
      'sleeve_b_held': run.plan.sleeveBHeld,
      'weights_before': _weightsJson(run.weightsBefore),
      'weights_after': _weightsJson(
        _afterWithTrims(run, trims, held, valuation),
      ),
      'actions': <Object?>[
        for (final MonthEndAction a in run.plan.actions)
          monthEndActionToJson(a),
      ],
      'after': monthEndStateToJson(run.plan.after),
      'decision_id': childDecisionId,
      'resume_of': rebalancePlanIdOf(d),
      'valuation_day': valuation,
      if (!caps.isFull) 'risk_caps': caps.toJson(),
    });
    inLedgerTransaction(_db, () {
      _db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES (?, 'REBALANCE', ?, ?, ?, ?, ?, ?)",
        <Object?>[
          childPlanId,
          now,
          t,
          expires,
          jsonEncode(<String, Object?>{
            ...monthEndStateToJson(run.state),
            'monthly_closes': monthly,
          }),
          outputsJson,
          _configHash,
        ],
      );
      registerPlannedWork(
        _db,
        kind: ResumeWorkKinds.monthlyPlan,
        decisionId: childDecisionId,
        dueBy: dueBy,
        oneLine: '${monthlyPlanOneLine(d)} · 재개 재판정',
        payloadJson: outputsJson,
        createdAtUtc: now,
        parentWorkId: parentWorkId,
      );
    });
    return targets.length;
  }

  /// [monthEnd](월 마지막 KR 세션)의 계획을 만든다 — 실패면 [MonthlyRebalanceError](아무것도 쓰지 않음).
  ///
  /// 🆕 R409(01 §8 미결 502) — [executionDay] = 계획 날(월말 다음 세션)을 놓쳐 늦게 세우는 날. «M 의 판정 + T 의 금액»(R76 과 같은
  /// 규칙): 국면 · 브레이커 · 램프 달 · 월 종가 = M 그대로 · 보유 · 현금 = 지금 · 평가 종가 = T 앞 마지막 세션. 원 계획 자리에
  /// 한 번에 적으므로 월말 금액이 나갈 틈이 없다. 계획 날보다 앞 · 휴장 = [ArgumentError].
  Future<MonthlyRebalanceReport> run(
    TradeDate monthEnd, {
    TradeDate? executionDay,
  }) async {
    final String d = monthEnd.yyyyMmDd;
    if (!_kr.isLastSessionOfMonth(monthEnd)) {
      throw ArgumentError.value(d, 'monthEnd', '월 마지막 KR 세션이 아니다');
    }
    final TradeDate planDay = _kr.nextSession(monthEnd);
    final TradeDate execDay = executionDay ?? planDay;
    final String execution = execDay.yyyyMmDd;
    if (!_kr.isSession(execDay) || execution.compareTo(planDay.yyyyMmDd) < 0) {
      throw ArgumentError.value(execution, 'executionDay', '계획 날 뒤 세션이 아니다');
    }
    // 평가 종가의 날 — 제때면 월말 그날이다.
    final TradeDate valuationDay = _kr.nthSessionBefore(execDay, 1);
    final String valuation = valuationDay.yyyyMmDd;
    final P0sIncomeWarnStep? income = _incomeStep(d);
    final P0sWarnSetup? tallySetup = _exposureTally;
    final P0sExposureTally? tally = tallySetup == null
        ? null
        : _tallyStep(monthEnd, await _holdings(), tallySetup);
    final SqliteRebalancePlanStore plans = SqliteRebalancePlanStore(_db);
    final Map<String, Object?>? existing = plans.outputsOf(d);
    if (existing != null) {
      final TierBStepReport tierB = _tierB(monthEnd);
      // 🆕 R259(리뷰 3차 G-3) — 이번 판정이 상태를 옮겼고(앞 회차 판정 실패 뒤 재실행) 저장된 계획의 상한이 지금 상한과 다르면
      //    보고에 한 줄(계획은 바꾸지 않는다 — 이미 일부 나갔을 수 있다 · 상한 · A 축소는 전이 뒤 첫 월말 계획부터).
      final bool moved =
          tierB.transitioned.isNotEmpty ||
          tierB.returned.isNotEmpty ||
          tierB.retired.isNotEmpty;
      return _report(
        d,
        existing,
        created: false,
        tierB: tierB,
        incomeWarn: income,
        exposureTally: tally,
        capsStale:
            moved &&
            P0sRiskCaps.fromJson(existing['risk_caps']) != p0sRiskCapsOf(_db),
      );
    }
    if (_breakerAt(d) == BreakerLevel.stopped) {
      return MonthlyRebalanceReport(
        planId: rebalancePlanIdOf(d),
        created: false,
        monthEnd: d,
        executionDay: execution,
        targets: const <OrderTarget>[],
        sleeveBHeld: false,
        monthIndex: 0,
        tierB: _tierB(monthEnd),
        skippedReason: kBreakerStoppedAlertCode,
        incomeWarn: income,
        exposureTally: tally,
      );
    }

    final TradeDate today = TradeDate(
      _clock
          .nowUtc()
          .toUtc()
          .add(const Duration(hours: 9))
          .toIso8601String()
          .substring(0, 10),
    );
    _requireSettled(today);
    _requireNothingSent(today);
    // 🆕 R381 — 🔴 판정 · 국면 계산 앞에 빈 시세를 먼저 받는다(국면 행은 덧붙이기만이라 첫 계산이 그대로 남는다).
    await _refill?.kr();
    await _refill?.us();

    // 🆕 R247 — 계층 B 판정을 계획 앞으로(실패는 잡아 두고 계획 저장 뒤 던진다 · R50 T8).
    TierBStepReport? tierB;
    MonthlyRebalanceError? tierBError;
    try {
      tierB = _tierB(monthEnd);
    } on MonthlyRebalanceError catch (e) {
      tierBError = e;
    }
    final P0sRiskCaps caps = p0sRiskCapsOf(_db);

    // P3 — 국면을 다시 계산 · 덧붙이고 월말 미국 세션 값이 들어왔는지 본다.
    await DailySignalJob(_db, configHash: _regimeConfigHash).run(monthEnd);
    final String? lastUs = SqliteRegimeStore(_db).lastDate();
    if (lastUs == null || !monthEndRegimeReady(d, lastUs, _us)) {
      throw MonthEndDataGapError('월말 국면 준비 안 됨: $d');
    }

    final List<LedgerHolding> held = await _holdings();
    _requireCloses(valuationDay, held);
    final String month = d.substring(0, 7);
    final SqliteMarketStore market = SqliteMarketStore(_db);
    final Map<String, List<double>> monthly = <String, List<double>>{
      for (final (String s, _) in _config.bAssets)
        s: monthlyLastCloses(<(String, double)>[
          for (final PriceBar b in market.readBars('KR', s))
            (b.tradeDate, b.close),
        ], month),
    };
    final (String, Map<String, Object?>)? prev = plans.lastBefore(d);
    final int monthIndex = prev == null
        ? 1
        : (prev.$2['month_index']! as int) + 1;
    final (DirectionState?, String?) regime = _regimeAt(d);
    final MonthEndRun run;
    try {
      run = await computeMonthEndRun(
        monthEnd: monthEnd,
        holdings: held,
        closeTexts: _closeTexts(valuation, <String>{
          ..._planSymbols,
          for (final LedgerHolding h in held) h.symbol,
        }),
        cashAccounts: _cash,
        pensionRows: SqliteDepositLedger(_db).cashRows(_pensionAlias),
        pensionAlias: _pensionAlias,
        pensionOutsideText: _pensionOutside,
        potCashText: potCashOf(potCashFlowsSinceLiquidation(_db)).toString(),
        monthIndex: monthIndex,
        regimeState: regime.$1,
        monthlyCloses: monthly,
        hasNextKrSession: _hasNext(_kr, d),
        hasNextUsSession: _hasNext(_us, d),
        config: _config,
        parkingSymbol: _parkingSymbol,
        instruments: <String, InstrumentKind>{
          for (final String s in _planSymbols) s: InstrumentKind.etf,
        },
        caps: caps,
      );
    } on MonthEndInputError catch (e) {
      throw MonthlyRebalanceError(e.reason);
    }
    final MonthEndState state = run.state;
    final MonthEndPlan plan = run.plan;
    final List<OrderTarget> trims = _aCapTrims(held, monthEnd, caps);
    final List<OrderTarget> targets = <OrderTarget>[...run.targets, ...trims];
    final String now = _clock.nowUtc().toIso8601String();
    final Map<String, double> before = run.weightsBefore;
    final Map<String, double> after = _afterWithTrims(
      run,
      trims,
      held,
      valuation,
    );
    final Map<String, Object?> outputs = <String, Object?>{
      'targets': <Object?>[
        for (final OrderTarget t in targets) orderTargetToJson(t),
      ],
      'execution_day': execution,
      'month_index': monthIndex,
      'sleeve_b_held': plan.sleeveBHeld,
      'weights_before': _weightsJson(before),
      'weights_after': _weightsJson(after),
      'actions': <Object?>[
        for (final MonthEndAction a in plan.actions) monthEndActionToJson(a),
      ],
      'after': monthEndStateToJson(plan.after),
      if (valuation != d) 'valuation_day': valuation,
      if (!caps.isFull) 'risk_caps': caps.toJson(),
    };
    final String decisionId = monthEndDecisionIdOf(d);
    final String expires = _nextJudgementDay(d);
    final String outputsJson = jsonEncode(outputs);
    inLedgerTransaction(_db, () {
      _db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES (?, 'REBALANCE', ?, ?, ?, ?, ?, ?)",
        <Object?>[
          rebalancePlanIdOf(d),
          now,
          d,
          expires,
          jsonEncode(<String, Object?>{
            ...monthEndStateToJson(state),
            'monthly_closes': monthly,
          }),
          outputsJson,
          _configHash,
        ],
      );
      _db.execute(
        'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, '
        "weights_before, weights_after, config_hash, created_at) VALUES (?, ?, ?, 'MONTHLY_REGULAR', ?, ?, ?, ?, ?, ?)",
        <Object?>[
          'REB-MONTHLY-$d',
          d,
          _mode.wire,
          decisionId,
          jsonEncode(<String, Object?>{
            'regime_state': state.regimeState?.code,
            'regime_ref': regime.$2,
            'regime_last_us_date': lastUs,
            'month_index': monthIndex,
            'sleeve_b_held': plan.sleeveBHeld,
            'targets': targets.length,
          }),
          jsonEncode(_weightsJson(before)),
          jsonEncode(_weightsJson(after)),
          _configHash,
          now,
        ],
      );
      _db.execute(
        'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
        "regime_ref, config_hash) VALUES (?, ?, ?, ?, 'REBALANCE', ?, ?, 'MONTHLY_REGULAR', ?, ?)",
        <Object?>[
          decisionId,
          now,
          d,
          _mode.wire,
          P0sStrategyIds.deposit,
          '월말 정기 리밸런싱: 대상 ${targets.length}건 · 주문일 $execution',
          regime.$2,
          _configHash,
        ],
      );
      // 🆕 E14c2(R74 M1 · M2) — 같은 트랜잭션에 `planned_work` 1행 · 낼 수 있는 마지막 세션 = 다음 판정 날의 앞 세션.
      registerPlannedWork(
        _db,
        kind: ResumeWorkKinds.monthlyPlan,
        decisionId: decisionId,
        dueBy: _kr.nthSessionBefore(TradeDate(expires), 1),
        oneLine: monthlyPlanOneLine(d),
        payloadJson: outputsJson,
        createdAtUtc: now,
      );
    });
    // 🆕 E11g — 계층 B 판정 실패여도 계획은 남는다 → 다시 돌리면 판정만(R50 T1 · T8) · 🆕 R247 판정은 이미 앞에서 돌았다.
    if (tierBError != null) throw tierBError;
    return _report(
      d,
      outputs,
      created: true,
      tierB: tierB!,
      incomeWarn: income,
      exposureTally: tally,
    );
  }
}

/// `TargetSource` 구현(R48 P8) — 가장 최근 월말 계획 하나 · 집행 첫날 ≤ 오늘 < 만료 · 아직 낸 적 없는 대상만
/// (논리 id@집행일 · 종목 · 방향 — 멱등키 축).
class StoredPlanTargetSource implements TargetSource {
  /// 출처를 만든다.
  StoredPlanTargetSource(this._db);

  final Database _db;

  @override
  Future<List<OrderTarget>> targetsFor(TradeDate today) async {
    final (String, String, Map<String, Object?>)? p = SqliteRebalancePlanStore(
      _db,
    ).latest();
    if (p == null) return const <OrderTarget>[];
    final (String asOf, String expires, Map<String, Object?> o) = p;
    final String t = today.yyyyMmDd;
    final String exec = o['execution_day']! as String;
    if (t.compareTo(exec) < 0 || t.compareTo(expires) >= 0) {
      return const <OrderTarget>[];
    }
    // 🆕 E14d2a(R76 Q2) — 🔴 낡은 계획 차단: 그 계획의 `planned_work` 가 PLANNED 일 때만(없으면 = 옛 계획 · 지금처럼).
    final String decision = planDecisionIdOf(asOf, o);
    final ResultSet w = _db.select(
      'SELECT state FROM planned_work WHERE work_id = ?',
      <Object?>[plannedWorkIdOf(decision)],
    );
    if (w.isNotEmpty && w.first['state'] != 'PLANNED') {
      return const <OrderTarget>[];
    }
    return unissuedPlanTargets(_db, o);
  }
}
