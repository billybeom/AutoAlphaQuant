// 🆕 R309 시험 받침 — 접수된 주문 하나(실 SQLite) · 신뢰 시각 = 시험 시계 · 발동 뒤 기록 원문.

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart' show SqliteOrderLedger;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

/// 신뢰 시각 = 시험 시계.
class FixedTrusted implements TrustedClock {
  /// 만든다.
  FixedTrusted(this.clock);

  /// 시계.
  final FakeClock clock;

  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

/// 시험의 집행일.
const TradeDate killExec = TradeDate('2026-12-23');

/// 빠짐없는 발동 뒤 기록.
const KillChecklistSubmission killChecklistOk = KillChecklistSubmission(
  ruleAction: '규칙대로 신규 진입을 멈춘다',
  reasonKind: KillActivationReason.rule,
  scenarioId: 'W3',
  resumeCondition: '체결 오류 0',
  scope: KillActivationScope.newEntriesOnly,
  openOrdersQueried: true,
  openOrdersCancelled: true,
  remainingCountZero: true,
  note: '한 줄',
);

/// 주문 원장.
SqliteOrderLedger killLedger(
  Database db,
  Clock clock, {
  RunMode mode = RunMode.live,
}) => SqliteOrderLedger(
  db,
  mode: mode,
  clock: clock,
  kr: frozenExchangeCalendar(Market.kr),
);

/// 만든 의도(RESERVED 까지) — [logical] 마다 다른 의도.
Future<String> reservedIntent(
  Database db,
  Clock clock, {
  String logical = 'B-1',
  RunMode mode = RunMode.live,
}) async {
  final IntentRow r = IntentRow.fromDraft(
    OrderIntentDraft(
      executionDate: killExec,
      account: 'pension',
      strategyId: P0sStrategyIds.sleeveB,
      symbol: '133690',
      side: OrderSide.buy,
      quantity: 5,
      orderType: OrderTypes.limit,
      limitPrice: Decimal.parse('174180'),
      sizingPrice: Decimal.parse('174180'),
      logicalDecisionId: logical,
      decisionId: DecisionIds.forExecution(logical, killExec),
      instrument: InstrumentKind.etf,
    ),
    status: IntentStatus.reserved,
    configHash: 'cfg',
    execPolicy: ExecPolicy.execute,
    operatingMode: OperatingMode.autoTrade,
  );
  await killLedger(db, clock, mode: mode).insertIntent(r);
  return r.intentId;
}

/// 접수된 의도(SUBMITTED · 5주 잔량).
Future<String> submittedIntent(
  Database db,
  Clock clock, {
  required String no,
  String logical = 'B-1',
  RunMode mode = RunMode.live,
}) async {
  final String id = await reservedIntent(
    db,
    clock,
    logical: logical,
    mode: mode,
  );
  final SqliteOrderLedger ledger = killLedger(db, clock, mode: mode);
  await ledger.markSubmitting(id);
  await ledger.markSubmitted(id, '${killExec.yyyyMmDd}:$no');
  return id;
}

/// 실전 개시 판의 설정(시험 값 · 계좌 대응 = R153).
final P0sOpsConfig killOpsConfig = P0sOpsConfig.of(
  P0sHumanInputs(
    aSymbol: '999990',
    accountByStrategy: const <String, String>{
      P0sStrategyIds.sleeveA: 'general',
      P0sStrategyIds.sleeveB: 'pension',
      P0sStrategyIds.sleeveC: 'general',
      P0sStrategyIds.pot: 'general',
    },
  ),
);
