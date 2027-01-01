// E14d1 — 재개 실행기 뼈대 R0~R8(설계 13 §8 R75 N1~N9).
//
// 🔵 잡는 것: ① 할 일 없음(기준 없음 · 갭 0 · 플래그 없음 = 회차 0) ② NORMAL = 재판정 위임 → REEVALUATED + child(RESUME ·
//    parent) · 회차 행(R8 · 집계 · 머리말) · 플래그 세웠다 풂 · 완료 알림 ③ 할 일 없음 = 대체 · child 0 ④ CONSERVATIVE =
//    정기 리밸런싱 대체(재판정 안 부름) · 풂 ⑤ RECOVERY_DRY = 차단(관찰) · 플래그 유지 · 정지 알림 ⑥ 안내 = 유지
//    ⑦ 재판정 실패 = 항목 그대로 · 유지 · 머리말 꼬리 ⑧ 기한 지남 = EXPIRED ⑨ 크래시 — 열린 회차를 다음 단계부터 ·
//    R6 끝난 회차 = 전이에서 센다 ⑩ 플래그만 서 있어도 새 회차 ⑪ live — UNKNOWN 남음 = 전제 실패 · 정지 사유 ·
//    자기 플래그는 정지 사유 아님 ⑫ 원장 읽기 2(UNKNOWN 전체 · 잔류)
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2026, 11, 13); // KST 09:00 금
const TradeDate _today = TradeDate('2026-11-13');
final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

/// 🆕 R410 — 같은 날 두 번 묻는 시험만 옮긴다(null = [_now]).
DateTime? clockAt;

class _Clock implements Clock {
  @override
  DateTime nowUtc() => clockAt ?? _now;
}

void main() {
  late Directory dir;
  late Database db;
  late SqliteOrderLedger ledger;
  late FakeResumeReevaluator reeval;
  late FakeLeaseGate lease;
  late RunMode runMode;
  late Map<String, AccountBroker> brokers;

  Database open(RunMode m) {
    runMode = m;
    db = openLocalLedger(dir.path, m, clock: () => _now);
    ledger = SqliteOrderLedger(db, mode: m, clock: _Clock(), kr: _kr);
    return db;
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_resume_');
    reeval = FakeResumeReevaluator();
    lease = FakeLeaseGate();
    brokers = <String, AccountBroker>{};
    open(RunMode.simInternal);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  ResumeJob job({
    OperatingMode op = OperatingMode.autoTrade,
    Map<String, String> accounts = const <String, String>{},
    Future<Set<String>> Function(TradeDate monthEnd, TradeDate today)? missed,
    Future<void> Function(TradeDate today)? seasonal,
  }) => ResumeJob(
    db,
    runMode: runMode,
    operatingMode: op,
    kr: _kr,
    clock: _Clock(),
    ledger: ledger,
    brokers: brokers,
    accountByStrategy: accounts,
    fillCosts: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
    lease: lease,
    reevaluator: reeval,
    ladder: ResumeLadder.defaults,
    planMissedMonthEnd: missed,
    judgeMissedSeasonal: seasonal,
    recheckDelay: Duration.zero,
    sleep: (Duration d) async {},
  );

  Future<void> lastSuccess(String day) => SqliteJobRunLog(db).record(
    JobRunEntry(
      rid: 'rid-$day',
      checkName: '${runMode.isSim ? 'sim' : 'live'}-auto-equity_snapshot',
      sessionDay: TradeDate(day),
      startedAtUtc: _now.subtract(const Duration(days: 30)),
      finishedAtUtc: _now.subtract(const Duration(days: 30)),
      status: JobRunStatus.success,
    ),
  );

  void monthlyPlan(String decision, String due) {
    db.execute(
      'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
      "config_hash) VALUES (?, '2026-10-31T00:00:00.000Z', '2026-10-30', ?, 'REBALANCE', ?, 'r', 'MONTHLY_REGULAR', 'cfg')",
      <Object?>[decision, runMode.wire, P0sStrategyIds.deposit],
    );
    inLedgerTransaction(
      db,
      () => registerPlannedWork(
        db,
        kind: ResumeWorkKinds.monthlyPlan,
        decisionId: decision,
        dueBy: TradeDate(due),
        oneLine: '10월말 정기 리밸런싱',
        payloadJson: '{}',
        createdAtUtc: '2026-10-31T00:00:00.000Z',
      ),
    );
  }

  int count(String sql, [List<Object?> args = const <Object?>[]]) =>
      db.select('SELECT COUNT(*) AS n FROM $sql', args).first['n']! as int;

  bool flag() => SqliteResumeStore(db, clock: _Clock()).flagActive();

  Row run1() => db.select('SELECT * FROM resume_run').single;

  test('① 할 일 없음 — 기준 없음 · 갭 0 · 플래그 없음 = 회차 0', () async {
    expect((await job().run(_today)).resumeRunId, isNull);
    await lastSuccess('2026-11-12');
    final ResumeJobReport r = await job().run(_today);
    expect(r.resumeRunId, isNull);
    expect(r.alerts, isEmpty);
    expect(r.items, isEmpty);
    expect(count('resume_run'), 0);
    expect(flag(), isFalse);
  });

  test(
    '② NORMAL = 재판정 위임 → REEVALUATED + child · 회차 행 · 플래그 풂 · 완료 알림',
    () async {
      await lastSuccess('2026-11-11'); // 갭 1
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      final ResumeJobReport r = await job().run(_today);
      expect(r.resumeRunId, 'RR-2026-11-13-1');
      expect(
        (r.mode, r.gapTradingDays, r.continued, r.lease),
        (ResumeMode.normal, 1, false, LeaseVerdict.valid),
      );
      expect(reeval.calls, <(String, TradeDate)>[
        ('PW-MONTH-END-2026-10-30', _today),
      ]);
      final Row w = db.select('SELECT * FROM planned_work').single;
      expect(
        (w['state'], w['verdict_code']),
        ('REEVALUATED', 'EXECUTED_AS_REEVALUATED'),
      );
      final Row t = db
          .select(
            "SELECT * FROM planned_work_transition WHERE transition_id LIKE '%#1'",
          )
          .single;
      expect(
        (t['resume_run_id'], t['decision_id']),
        ('RR-2026-11-13-1', 'PW-MONTH-END-2026-10-30#RESUME-2026-11-13'),
      );
      final Row c = db
          .select("SELECT * FROM decision_log WHERE kind = 'RESUME'")
          .single;
      expect(
        (c['decision_id'], c['parent_decision_id'], c['reason_code']),
        (
          'PW-MONTH-END-2026-10-30#RESUME-2026-11-13',
          'MONTH-END-2026-10-30',
          'RESUME_CHILD',
        ),
      );
      final Row rr = run1();
      expect(
        (rr['phase'], rr['gap_trading_days'], rr['mode']),
        ('R8', 1, 'NORMAL'),
      );
      expect(rr['finished_at'], isNotNull);
      expect(rr['headline'], r.headline);
      expect(r.headline, startsWith('1거래일 미실행: 재판정 1 / 만료 0'));
      expect(r.counts!.executed, 1);
      expect((r.flagReleased, flag(), r.haltReason), (true, false, null));
      // 🆕 E14d2b — 갭 1세션 = 소급 불가 공백 1 → P2 묶음 더함.
      expect(r.alerts, <String>{
        kResumeCompletedAlertCode,
        kResumeDataGapAlertCode,
      });
      final Row b = db
          .select(
            "SELECT cleared_by FROM trading_block WHERE flag_id = 'RESUME_INCOMPLETE'",
          )
          .single;
      expect(b['cleared_by'], kResumeClearedBy);
      expect(r.items.single.verdictLabel, '다시 판정한 값으로 주문 예정');
      // 다시 돌리면 = 갭 그대로지만 열린 회차 0 · 플래그 0 → 새 회차(이미 끝난 항목은 건드리지 않음).
      final ResumeJobReport again = await job().run(_today);
      expect(again.resumeRunId, 'RR-2026-11-13-2');
      expect(again.items, isEmpty);
      expect(count("decision_log WHERE kind = 'RESUME'"), 1);
    },
  );

  test('③ 재판정 결과 할 일 없음 = REEVALUATED + 대체 · child 0', () async {
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    reeval.fallback = false;
    final ResumeJobReport r = await job().run(_today);
    final Row w = db.select('SELECT * FROM planned_work').single;
    expect((w['state'], w['verdict_code']), ('REEVALUATED', 'SUPERSEDED'));
    expect(count("decision_log WHERE kind = 'RESUME'"), 0);
    expect(r.counts!.superseded, 1);
    expect(r.flagReleased, isTrue);
  });

  test('④ CONSERVATIVE(갭 4) = 정기 리밸런싱 대체 · 재판정 안 부름 · 풂', () async {
    await lastSuccess('2026-11-06');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    final ResumeJobReport r = await job().run(_today);
    expect((r.mode, r.gapTradingDays), (ResumeMode.conservative, 4));
    expect(reeval.calls, isEmpty);
    expect(
      db.select('SELECT state FROM planned_work').single['state'],
      'SUPERSEDED',
    );
    expect(r.flagReleased, isTrue);
  });

  test('⑤ RECOVERY_DRY(갭 9) = 차단(관찰) · 플래그 유지 · 정지 알림 · 머리말 꼬리', () async {
    await lastSuccess('2026-10-30');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    final ResumeJobReport r = await job().run(_today);
    expect((r.mode, r.gapTradingDays), (ResumeMode.recoveryDry, 9));
    expect(
      db.select('SELECT state FROM planned_work').single['state'],
      'BLOCKED',
    );
    // 🆕 R474(미결 705) — 관찰 뒤의 회차는 월말 계획을 다시 판정하지 않고 넘긴다.
    expect(
      r.items.single.reevaluatedLine,
      '지금은 관찰만 하므로 주문하지 않습니다. 이 계획은 다음 정기 회차로 넘깁니다',
    );
    expect(
      (r.flagReleased, flag(), r.haltReason),
      (false, true, ResumeReasonCodes.observing),
    );
    expect(r.alerts, <String>{
      kResumeTradingHaltedAlertCode,
      kResumeDataGapAlertCode,
    });
    expect(r.headline, endsWith('지금은 관찰만 하므로 주문하지 않습니다.'));
    expect(run1()['finished_at'], isNotNull);
  });

  test('⑥ 실계좌 안내 모드 = 차단 · 유지(미결 19)', () async {
    db.close();
    open(RunMode.live);
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    final ResumeJobReport r = await job(op: OperatingMode.advisory).run(_today);
    expect(r.haltReason, ResumeReasonCodes.advisoryPending);
    expect((r.flagReleased, flag()), (false, true));
    expect(reeval.calls, isEmpty);
  });

  test('🆕 R493 — 모의 안내 모드 = 모의 자동 매매와 똑같이 다시 판정하고 푼다', () async {
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    final ResumeJobReport r = await job(op: OperatingMode.advisory).run(_today);
    expect((r.haltReason, r.flagReleased, flag()), (null, true, false));
    expect(reeval.calls, isNotEmpty);
  });

  test('⑦ 재판정 실패 = 항목 그대로 · 플래그 유지 · 실패 수 · 머리말 꼬리', () async {
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    reeval.throwingFor.add('PW-MONTH-END-2026-10-30');
    final ResumeJobReport r = await job().run(_today);
    expect(
      db.select('SELECT state, row_version FROM planned_work').single['state'],
      'PLANNED',
    );
    expect(
      (r.reevaluationFailures, r.haltReason, r.flagReleased),
      (1, ResumeReasonCodes.reevaluationFailed, false),
    );
    expect(r.items.single.reevaluatedLine, '재판정에 필요한 자료가 없어 미뤄 둡니다');
    expect(r.counts!.blocked, 1);
    expect(r.headline, endsWith('재판정을 마치지 못해 매매를 멈춰 둡니다.'));
    expect(r.alerts, <String>{
      kResumeTradingHaltedAlertCode,
      kResumeDataGapAlertCode,
    });
  });

  test('⑧ 기한 지남 = EXPIRED(재판정 안 부름)', () async {
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-09-30', '2026-11-12');
    final ResumeJobReport r = await job().run(_today);
    final Row w = db.select('SELECT * FROM planned_work').single;
    expect((w['state'], w['verdict_code']), ('EXPIRED', 'EXPIRED'));
    expect(reeval.calls, isEmpty);
    expect(r.counts!.expired, 1);
  });

  test('⑨ 크래시 — 열린 회차를 다음 단계부터(R0 · 리스 다시 안 봄) · R6 끝난 회차 = 전이에서 센다', () async {
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    final SqliteResumeStore s = SqliteResumeStore(db, clock: _Clock());
    final ResumeRunRow open = s.startRun(
      today: _today,
      gapTradingDays: 1,
      mode: ResumeMode.normal,
    );
    s.commitPhase(open.resumeRunId, ResumePhase.r5);
    final ResumeJobReport r = await job().run(_today);
    expect(
      (r.resumeRunId, r.continued, r.lease),
      (open.resumeRunId, true, null),
    );
    expect(lease.calls, 0);
    expect(r.counts!.executed, 1);
    expect(run1()['phase'], 'R8');
    // R6 끝난 뒤 끊긴 회차(R7 전) — 집계는 이 회차의 전이에서 · 재판정 다시 안 부름.
    final ResumeRunRow open2 = s.startRun(
      today: _today,
      gapTradingDays: 1,
      mode: ResumeMode.normal,
    );
    monthlyPlan('MONTH-END-2026-11-30', '2026-12-30');
    s.commitPhase(open2.resumeRunId, ResumePhase.r6);
    // 🆕 E14e1 — R6 이 남긴 항목(`resume_item`)이 집계 원천.
    db.execute(
      'INSERT INTO resume_item VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        open2.resumeRunId,
        'PW-X',
        'x',
        'p',
        'r',
        'EXECUTED_AS_REEVALUATED',
        '다시 판정한 값으로 주문 예정',
        'REEVALUATED',
      ],
    );
    final ResumeJobReport r2 = await job().run(_today);
    expect(r2.resumeRunId, open2.resumeRunId);
    expect(r2.items, isEmpty);
    expect(reeval.calls, hasLength(1));
    expect(r2.counts!.executed, 1);
    expect(
      db
          .select(
            "SELECT state FROM planned_work WHERE work_id = 'PW-MONTH-END-2026-11-30'",
          )
          .single['state'],
      'PLANNED',
    );
  });

  test('⑩ 갭 0 이어도 플래그가 서 있으면 새 회차(NORMAL) → 풂', () async {
    await lastSuccess('2026-11-12');
    db.execute(
      "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RESUME_INCOMPLETE', 'x', 'y')",
    );
    final ResumeJobReport r = await job().run(_today);
    expect((r.mode, r.gapTradingDays), (ResumeMode.normal, 0));
    expect(r.flagReleased, isTrue);
  });

  test('⑪ live — UNKNOWN 남음 = 전제 실패 · 정지 사유(자기 플래그 빼고) · 유지', () async {
    db.close();
    open(RunMode.live);
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    db.execute(
      'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
      "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('u1', 'ku1', '2026-11-11T00:10:00.000Z', "
      "'2026-11-11', 'KR', 'main', ?, 'X@2026-11-11', 'S1', 'BUY', 'LIMIT', 1, 'UNKNOWN', 'c', 'x', 'LIVE')",
      <Object?>[P0sStrategyIds.deposit],
    );
    final ResumeJobReport r = await job().run(_today);
    expect(r.stopReasons, contains('UNKNOWN_ORDERS'));
    expect(r.stopReasons, isNot(contains('RESUME_INCOMPLETE')));
    expect(r.haltReason, ResumeReasonCodes.unknownOrders);
    expect(
      db.select('SELECT state FROM planned_work').single['state'],
      'BLOCKED',
    );
    expect((r.flagReleased, flag()), (false, true));
  });

  void seasonalPlan(String decision, String side) {
    db.execute(
      'INSERT INTO decision_log(decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
      "config_hash) VALUES (?, '2026-10-28T00:00:00.000Z', '2026-10-28', ?, 'ENTRY', ?, 'r', 'SEASONAL_ENTRY', 'cfg')",
      <Object?>[decision, runMode.wire, P0sStrategyIds.sleeveA],
    );
    db.execute(
      'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, '
      "weights_before, weights_after, config_hash, created_at) VALUES (?, '2026-10-28', ?, 'SEASONAL', ?, ?, '[]', '[]', 'c', 'x')",
      <Object?>[
        'EV-$decision',
        runMode.wire,
        decision,
        '{"side":"$side","target_shares":10,"a_symbol":"A1"}',
      ],
    );
    inLedgerTransaction(
      db,
      () => registerPlannedWork(
        db,
        kind: ResumeWorkKinds.seasonalWindow,
        decisionId: decision,
        dueBy: const TradeDate('2026-11-27'),
        oneLine: '계절',
        payloadJson: '{}',
        createdAtUtc: '2026-10-28T00:00:00.000Z',
      ),
    );
  }

  group('🆕 R424(미결 513) — 놓친 계절 판정', () {
    const String entry = 'PW-AAA-SEAS-IN';
    void blockedEntry({String side = 'BUY'}) {
      seasonalPlan('AAA-SEAS-IN', side);
      db.execute(
        "UPDATE planned_work SET state = 'BLOCKED', verdict_code = 'BLOCKED'",
      );
    }

    String workState() =>
        db.select('SELECT state FROM planned_work').single['state'] as String;
    List<String> cards() => <String>[
      for (final ResumeGateRow r in SqliteResumeScreenSource(
        db,
        runMode: RunMode.simInternal,
        clock: _Clock(),
        canChoose: true,
        hasBody: (String _) => true,
      ).gate().rows)
        if (r.actions.isNotEmpty) r.workId,
    ];

    for (final (String what, String last) in <(String, String)>[
      ('하루 쉰 날', '2026-11-11'),
      ('쉬지 않은 날', '2026-11-12'),
    ]) {
      test(
        '🔴 놓친 진입을 막아 두면 그 회차에서 고르는 카드가 뜬다($what) · 한 번 물었으면 다시 묻지 않는다',
        () async {
          await lastSuccess(last);
          final List<TradeDate> asked = <TradeDate>[];
          final ResumeJobReport r = await job(
            seasonal: (TradeDate today) async {
              asked.add(today);
              blockedEntry();
            },
          ).run(_today);
          expect(asked, <TradeDate>[_today]);
          expect(r.items.single.workId, entry);
          expect(r.alerts, contains(kResumeCompletedAlertCode));
          expect(cards(), <String>[entry]);
          expect((workState(), flag()), ('BLOCKED', false));
          if (last != '2026-11-12') await lastSuccess('2026-11-12');
          expect((await job().run(_today)).resumeRunId, isNull);
          expect(cards(), <String>[entry]);
        },
      );
    }

    test('🔴 고르지 않은 채 기한이 지났다 = 닫는다(카드 · 남은 일이 사라진다) · 한 번만', () async {
      await lastSuccess('2026-11-11');
      blockedEntry();
      await job().run(_today);
      expect(cards(), <String>[entry]);
      await lastSuccess('2026-11-12');
      db.execute("UPDATE planned_work SET due_by = '2026-11-12'");
      final ResumeJobReport r = await job().run(_today);
      expect((r.counts!.expired, workState()), (1, 'EXPIRED'));
      expect(cards(), isEmpty);
      expect((await job().run(_today)).resumeRunId, isNull);
    });

    test('🔴 결과를 모르는 주문이 있으면 열지 않는다(이 일로 다른 주문을 멈추지 않는다) · 풀리면 연다', () async {
      db.close();
      open(RunMode.live);
      await lastSuccess('2026-11-12');
      blockedEntry();
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('u1', 'ku1', '2026-11-13T00:10:00.000Z', "
        "'2026-11-13', 'KR', 'main', ?, 'X@2026-11-13', 'S1', 'BUY', 'LIMIT', 1, 'UNKNOWN', 'c', 'x', 'LIVE')",
        <Object?>[P0sStrategyIds.deposit],
      );
      expect((await job().run(_today)).resumeRunId, isNull);
      expect(flag(), isFalse);
      db.execute("UPDATE order_intents SET status = 'FILLED'");
      expect((await job().run(_today)).resumeRunId, isNotNull);
      expect(cards(), <String>[entry]);
    });

    test('청산 · 막히지 않은 진입 · 실계좌 안내 모드 = 쉬지 않은 날에 회차를 열지 않는다', () async {
      db.close();
      open(RunMode.live);
      await lastSuccess('2026-11-12');
      blockedEntry(side: 'SELL');
      expect((await job().run(_today)).resumeRunId, isNull);
      db.execute(
        "UPDATE rebalance_event SET trigger_snapshot = replace(trigger_snapshot, 'SELL', 'BUY')",
      );
      db.execute("UPDATE planned_work SET state = 'PLANNED'");
      expect((await job().run(_today)).resumeRunId, isNull);
      db.execute("UPDATE planned_work SET state = 'BLOCKED'");
      int asked = 0;
      final ResumeJobReport r = await job(
        op: OperatingMode.advisory,
        seasonal: (TradeDate _) async => asked++,
      ).run(_today);
      expect((r.resumeRunId, asked), (null, 0));
      expect((await job().run(_today)).resumeRunId, isNotNull);
    });

    for (final (String what, String due) in <(String, String)>[
      ('아직 묻지 않았다', '2026-11-30'),
      ('기한이 지났다', '2026-11-12'),
    ]) {
      test(
        '🔴 쉬지 않은 날에는 막아 둔 진입만 본다($what) — 순서를 기다리는 월말 계획 · 다른 계절 판정을 다시 셈하지 않고 매매를 멈추지 않는다',
        () async {
          await lastSuccess('2026-11-12');
          blockedEntry();
          db.execute('UPDATE planned_work SET due_by = ?', <Object?>[due]);
          monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
          seasonalPlan('BBB-SEAS-IN', 'BUY');
          final ResumeJobReport r = await job().run(_today);
          expect(r.items.map((ResumeItem i) => i.workId), <String>[entry]);
          expect(reeval.calls, isEmpty);
          expect(
            <Object?>[
              for (final Row w in db.select(
                "SELECT state FROM planned_work WHERE work_id <> '$entry'",
              ))
                w['state'],
            ],
            <String>['PLANNED', 'PLANNED'],
          );
          expect(count("decision_log WHERE kind = 'RESUME'"), 0);
          expect(count('trading_block'), 0);
          expect(
            (run1()['phase'], run1()['finished_at'] != null, run1()['mode']),
            ('R8', true, 'NORMAL'),
          );
        },
      );
    }
  });

  group('🆕 R434(미결 581) — 기한까지 다 팔지 못한 계절 청산을 다음 거래일에 이어 판다', () {
    const String exit = 'SEAS-A-OUT-2026-11-12';
    const String work = 'PW-$exit';
    const TradeDate next = TradeDate('2026-11-16');

    // 어제가 기한인 청산(목표 10주 · [shares] 주 남음).
    void overdue({int shares = 4}) {
      seasonalPlan(exit, 'SELL');
      db.execute(
        "UPDATE planned_work SET due_by = '2026-11-12' WHERE work_id = ?",
        <Object?>[work],
      );
      db.execute(
        'INSERT INTO positions(market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', 'A1', 'P0S_A', ?, 1, '2026-10-28', 'x')",
        <Object?>[shares],
      );
    }

    void intent(String status, {String? no}) {
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES '
        "('x1', 'kx1', '2026-11-12T00:10:00.000Z', '2026-11-12', 'KR', 'main', 'P0S_A', ?, 'A1', 'SELL', 'MARKET', 4, ?, "
        "'c', 'x', ?)",
        <Object?>['$exit@2026-11-12', status, runMode.wire],
      );
      if (no != null) {
        db.execute(
          "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES (?, 'x1', 'x', ?)",
          <Object?>['2026-11-12:$no', status],
        );
      }
    }

    (Object?, Object?) row() {
      final Row w = db.select(
        'SELECT * FROM planned_work WHERE work_id = ?',
        <Object?>[work],
      ).single;
      return (w['state'], w['verdict_code']);
    }

    int children() => count(
      'decision_log WHERE decision_id = ? AND parent_decision_id = ? AND kind = ?',
      <Object?>['$work#RESUME-2026-11-13', exit, 'RESUME'],
    );

    const (Object?, Object?) handed = (
      'REEVALUATED',
      'EXECUTED_AS_REEVALUATED',
    );

    for (final (String what, String last, int gap) in <(String, String, int)>[
      ('마지막 날 하루 꺼짐', '2026-11-11', 1),
      ('그날 저녁에는 켜져 있었다', '2026-11-12', 0),
      ('나흘 꺼짐 — 방어 방향은 신중 재개에서도 자동이다', '2026-11-06', 4),
    ]) {
      test('🔴 $what = 만료로 닫지 않고 다음 주문에 넘기고 말한다 · 한 번만', () async {
        await lastSuccess(last);
        overdue();
        final ResumeJobReport r = await job().run(_today);
        expect((r.gapTradingDays, row()), (gap, handed));
        expect(r.items.single.workId, work);
        expect(r.items.single.verdictCode, 'EXECUTED_AS_REEVALUATED');
        expect(r.counts!.executed, 1);
        expect(children(), 1);
        expect(r.alerts, contains(kResumeCompletedAlertCode));
        expect((r.flagReleased, flag()), (true, false));
        expect(
          db
              .select(
                "SELECT decision_id FROM planned_work_transition WHERE to_state = 'REEVALUATED'",
              )
              .single['decision_id'],
          '$work#RESUME-2026-11-13',
        );
        await lastSuccess('2026-11-12');
        expect((await job().run(_today)).resumeRunId, isNull);
        expect(children(), 1);
      });
    }

    test('막아 둔 청산(앞 회차가 멈췄다)도 쉬지 않은 날에 넘긴다', () async {
      await lastSuccess('2026-11-12');
      overdue();
      db.execute(
        "UPDATE planned_work SET state = 'BLOCKED', verdict_code = 'BLOCKED' WHERE work_id = ?",
        <Object?>[work],
      );
      await job().run(_today);
      expect(row(), handed);
    });

    test('쉬지 않은 날에 남은 것이 없으면 회차를 열지 않는다(15:45 마감이 닫는다)', () async {
      await lastSuccess('2026-11-12');
      overdue(shares: 0);
      final ResumeJobReport r = await job().run(_today);
      expect((r.resumeRunId, r.alerts.length), (null, 0));
      expect(row(), ('PLANNED', null));
    });

    test('쉬지 않은 날에는 기한이 지난 청산만 넘긴다 — 월말 계획 · 기한 전 청산은 제 차례를 기다린다', () async {
      await lastSuccess('2026-11-12');
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      overdue();
      db.execute(
        "UPDATE planned_work SET due_by = '2026-11-13' WHERE work_id = ?",
        <Object?>[work],
      );
      expect((await job().run(_today)).resumeRunId, isNull);
      db.execute(
        "UPDATE planned_work SET due_by = '2026-11-12' WHERE work_id = ?",
        <Object?>[work],
      );
      final ResumeJobReport r = await job().run(_today);
      expect(r.items.map((ResumeItem i) => i.workId), <String>[work]);
      expect(count("planned_work WHERE state = 'PLANNED'"), 1);
      expect(count('trading_block'), 0);
    });

    test('실계좌 안내 모드 = 하지 않는다', () async {
      db.close();
      open(RunMode.live);
      await lastSuccess('2026-11-12');
      overdue();
      final ResumeJobReport r = await job(op: OperatingMode.advisory)
          .run(_today);
      expect((r.resumeRunId, row()), (null, ('PLANNED', null)));
    });

    test('🔴 결과를 모르는 주문이 있으면 넘기지 않는다 · 풀리면 넘긴다', () async {
      db.close();
      open(RunMode.live);
      await lastSuccess('2026-11-12');
      overdue();
      intent('UNKNOWN');
      expect((await job().run(_today)).resumeRunId, isNull);
      expect(row(), ('PLANNED', null));
      db.execute("UPDATE order_intents SET status = 'REJECTED'");
      await job().run(_today);
      expect(row(), handed);
    });

    for (final (String last, bool ran) in <(String, bool)>[
      ('2026-11-12', false),
      ('2026-11-11', true),
    ]) {
      test(
        '🔴 어제 매도의 체결을 아직 확인하지 못했으면(${ran ? '하루 꺼짐' : '쉬지 않은 날'}) 미룬다 — 다른 매매는 멈추지 않는다 · 다음 거래일에 이어 판다',
        () async {
          db.close();
          open(RunMode.live);
          final FakeOrderBroker broker = FakeOrderBroker();
          broker.holdings['A1'] = 4;
          brokers['main'] = broker;
          await lastSuccess(last);
          overdue();
          intent('SUBMITTED', no: '7');
          broker.fillsError = StateError('조회 실패');
          final ResumeJobReport r = await job(
            accounts: const <String, String>{'P0S_A': 'main'},
          ).run(_today);
          expect((r.resumeRunId != null, row()), (ran, ('PLANNED', null)));
          expect(r.items, isEmpty);
          expect(r.reevaluationFailures, 0);
          expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
          brokers.clear();
          db.execute("UPDATE order_intents SET status = 'REJECTED'");
          db.execute("UPDATE broker_orders SET status = 'REJECTED'");
          await lastSuccess('2026-11-13');
          await job().run(next);
          expect(row(), handed);
        },
      );
    }

    test('기한 전 청산은 지금처럼 — 어제 매도의 체결을 몰라도 다시 판정한다(그날 몫 셈이 맡는다)', () async {
      db.close();
      open(RunMode.live);
      final FakeOrderBroker broker = FakeOrderBroker();
      broker.holdings['A1'] = 4;
      brokers['main'] = broker;
      await lastSuccess('2026-11-11');
      overdue();
      db.execute(
        "UPDATE planned_work SET due_by = '2026-11-13' WHERE work_id = ?",
        <Object?>[work],
      );
      intent('SUBMITTED', no: '7');
      broker.fillsError = StateError('조회 실패');
      await job(accounts: const <String, String>{'P0S_A': 'main'}).run(_today);
      expect(reeval.calls, <(String, TradeDate)>[(work, _today)]);
    });

    test('오래 꺼져 관찰하는 회차 = 넘기지 않고 다음 회차가 넘긴다', () async {
      await lastSuccess('2026-10-30'); // 갭 9
      overdue();
      final ResumeJobReport r = await job().run(_today);
      expect(r.haltReason, ResumeReasonCodes.observing);
      expect(r.items.single.verdictCode, 'BLOCKED');
      expect(row().$1, isNot('EXPIRED'));
      await lastSuccess('2026-11-13');
      final ResumeJobReport after = await job().run(next);
      expect((after.flagReleased, row()), (true, handed));
    });

    test('기한이 지난 진입은 지금처럼 만료다(자동으로 사지 않는다)', () async {
      await lastSuccess('2026-11-11');
      seasonalPlan('SEAS-A-IN-2026-11-12', 'BUY');
      db.execute("UPDATE planned_work SET due_by = '2026-11-12'");
      await job().run(_today);
      expect(
        db.select('SELECT state FROM planned_work').single['state'],
        'EXPIRED',
      );
      expect(reeval.calls, isEmpty);
    });
  });

  test(
    '⑬ 리스 무효여도 회차는 끝까지(보고만) · 계절 진입 = 사람 결정 · 청산 = 방어 재판정 · 우선순위 차례',
    () async {
      await lastSuccess('2026-11-11');
      lease.verdict = LeaseVerdict.invalid;
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      seasonalPlan('AAA-SEAS-IN', 'BUY');
      seasonalPlan('ZZZ-SEAS-OUT', 'SELL');
      final ResumeJobReport r = await job().run(_today);
      expect(r.lease, LeaseVerdict.invalid);
      expect(run1()['phase'], 'R8');
      expect(r.items.map((ResumeItem i) => i.workId).toList(), <String>[
        'PW-ZZZ-SEAS-OUT',
        'PW-MONTH-END-2026-10-30',
        'PW-AAA-SEAS-IN',
      ]);
      expect(
        r.items.map((ResumeItem i) => i.reevaluatedLine).last,
        '계절 진입은 직접 결정해야 합니다',
      );
      expect(
        reeval.calls.map(((String, TradeDate) c) => c.$1).toList(),
        <String>['PW-ZZZ-SEAS-OUT', 'PW-MONTH-END-2026-10-30'],
      );
    },
  );

  test('⑭ simInternal = 대사 · 해소 자동 충족 — UNKNOWN 이 원장에 있어도 풂(D17)', () async {
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    db.execute(
      'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
      "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('u1', 'ku1', '2026-11-11T00:10:00.000Z', "
      "'2026-11-11', 'KR', 'main', ?, 'X@2026-11-11', 'S1', 'BUY', 'LIMIT', 1, 'UNKNOWN', 'c', 'x', ?)",
      <Object?>[P0sStrategyIds.deposit, runMode.wire],
    );
    final ResumeJobReport r = await job().run(_today);
    expect(r.stopReasons, contains('UNKNOWN_ORDERS'));
    expect((r.haltReason, r.flagReleased), (null, true));
  });

  test('⑮ live — 대사 불일치 플래그 = 전제 실패(대사 우선)', () async {
    db.close();
    open(RunMode.live);
    await lastSuccess('2026-11-11');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    db.execute(
      "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RECON_MISMATCH', 'x', 'y')",
    );
    final ResumeJobReport r = await job().run(_today);
    expect(r.stopReasons, contains('RECON_MISMATCH'));
    expect(r.haltReason, ResumeReasonCodes.reconMismatch);
    expect(r.flagReleased, isFalse);
  });

  // 매수 주문이 막혀 있는 상태들(재판정 · 놓친 계획이 기다려야 하는 까닭).
  final List<(String, void Function())> blocks = <(String, void Function())>[
    (
      '차단 표시',
      () => db.execute(
        "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('LEDGER_INTEGRITY', 'x', 'y')",
      ),
    ),
    ('리스 무효', () => lease.verdict = LeaseVerdict.invalid),
    (
      '킬스위치',
      () => db.execute(
        "INSERT INTO kill_switch_state(id, activated_at, activated_by) VALUES (1, 'x', 'user')",
      ),
    ),
    (
      '차단기 정지 STOPPED: 사람이 풀 때까지',
      () => db.execute(
        'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, positions_value, high_water_mark, '
        "drawdown, mode, breaker_level) VALUES ('2026-11-02', 1, 1, 0, 1, 0, 'SIM_INTERNAL', 'STOPPED')",
      ),
    ),
    (
      '이탈 저널 미작성(그날 다시 판정)',
      () => db.execute(
        'INSERT INTO decision_journal(journal_id, trade_date, strategy_id, signal_value, action_taken, is_deviation, '
        "created_at) VALUES ('j1', '2026-11-02', 'x', '{}', '{}', 1, 'x')",
      ),
    ),
  ];

  group('🆕 R384(미결 488) — 막혀서 한 건도 못 나간 월말 계획을 풀린 날 다시 계산한다', () {
    const TradeDate d1 = TradeDate('2026-11-02'); // 첫 집행일(월)
    const TradeDate d2 = TradeDate('2026-11-03');
    const String work = 'PW-MONTH-END-2026-10-30';

    void intent(
      String id,
      TradeDate day,
      String status, {
      String? error,
      String decision = 'C-REBAL-2026-10-30',
      String symbol = '0085P0',
    }) => db.execute(
      'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
      'decision_id, symbol, side, order_type, quantity, status, error_message, config_hash, updated_at, mode) VALUES '
      "(?, ?, 'x', ?, 'KR', 'main', ?, ?, ?, 'BUY', 'LIMIT', 3, ?, ?, 'c', 'x', ?)",
      <Object?>[
        id,
        'k$id',
        day.yyyyMmDd,
        P0sStrategyIds.sleeveC,
        '$decision@${day.yyyyMmDd}',
        symbol,
        status,
        error,
        runMode.wire,
      ],
    );

    // 10월말 계획(대상 1) + 첫 집행일의 의도 하나(기본 = 대사 불일치로 막힘).
    Future<void> blockedPlan({
      String status = 'REJECTED',
      String? error = 'SAF-407: RECON_MISMATCH',
      TradeDate lastDay = d1,
    }) async {
      await lastSuccess(lastDay.yyyyMmDd);
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2026-10-30', 'REBALANCE', 'x', '2026-10-30', '2026-11-30', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'targets': <Object?>[
              orderTargetToJson(
                OrderTarget(
                  logicalDecisionId: 'C-REBAL-2026-10-30',
                  strategyId: P0sStrategyIds.sleeveC,
                  symbol: '0085P0',
                  side: OrderSide.buy,
                  sizing: const ShareSizing(3),
                ),
              ),
            ],
            'execution_day': d1.yyyyMmDd,
            'decision_id': 'MONTH-END-2026-10-30',
          }),
        ],
      );
      intent('b1', d1, status, error: error);
    }

    (String, String?) row() {
      final Row w = db.select('SELECT * FROM planned_work').single;
      return (w['state'] as String, w['verdict_code'] as String?);
    }

    test(
      '🔴 막힘이 풀린 다음 세션 = 재판정 → REEVALUATED + child · 🔴 재개 회차 · 매매 정지 · 알림 0',
      () async {
        await blockedPlan();
        final ResumeJobReport r = await job().run(d2);
        expect(reeval.calls, <(String, TradeDate)>[(work, d2)]);
        expect(row(), ('REEVALUATED', 'EXECUTED_AS_REEVALUATED'));
        final Row c = db
            .select("SELECT * FROM decision_log WHERE kind = 'RESUME'")
            .single;
        expect(
          (c['decision_id'], c['parent_decision_id']),
          ('$work#RESUME-2026-11-03', 'MONTH-END-2026-10-30'),
        );
        expect(r.resumeRunId, isNull);
        expect(r.alerts, isEmpty);
        expect(count('resume_run'), 0);
        expect(flag(), isFalse);
        // 같은 날 다시(09:10 · 15:45) = 할 일 없음.
        await job().run(d2);
        expect(reeval.calls, hasLength(1));
      },
    );

    test('🆕 R433(미결 583 ⓐ) — 토큰을 못 받아 하나도 못 보낸 계획도 다시 계산한다', () async {
      await blockedPlan(error: 'BROKER_AUTH_FAILED: TOKEN: 1분 1회');
      await job().run(d2);
      expect(reeval.calls, <(String, TradeDate)>[(work, d2)]);
    });

    test(
      '🆕 R433(미결 574) — 통째로 막힌 계획은 «빠졌다»고 말하지 않는다 · 하나라도 나갔으면 말한다',
      () async {
        await blockedPlan(status: 'SKIPPED', error: 'LEASE_INVALID');
        db.execute(
          "UPDATE order_intents SET updated_at = '2026-11-02T00:10:00.000Z'",
        );
        expect((await job().run(d1)).alerts, isEmpty);
        // 합친 주문에 그 계획이 맡지 않는 몫이 섞였으면 그 몫은 빠졌다.
        void decision(String logical) => db.execute(
          'UPDATE order_intents SET decision_id = ?',
          <Object?>['$logical@${d1.yyyyMmDd}'],
        );
        decision('C-REBAL-2026-10-30+DEP-1');
        expect((await job().run(d1)).alerts, <String>{
          AlertCodes.plannedOrdersMissed,
        });
        decision('C-REBAL-2026-10-30');
        expect((await job().run(d1)).alerts, isEmpty);
        // 같은 계획의 다른 주문이 나갔다 → 다시 계산하지 않는다 → 이 몫은 정말 빠졌다.
        final Map<String, Object?> o = jsonDecode(
          db.select('SELECT outputs FROM plan_snapshot').single['outputs']
              as String,
        ) as Map<String, Object?>;
        (o['targets']! as List<Object?>).add(
          orderTargetToJson(
            OrderTarget(
              logicalDecisionId: 'C-REBAL-2026-10-30',
              strategyId: P0sStrategyIds.sleeveC,
              symbol: '411060',
              side: OrderSide.buy,
              sizing: const ShareSizing(1),
            ),
          ),
        );
        db.execute('UPDATE plan_snapshot SET outputs = ?', <Object?>[
          jsonEncode(o),
        ]);
        intent('b2', d1, 'FILLED', symbol: '411060');
        expect((await job().run(d1)).alerts, <String>{
          AlertCodes.plannedOrdersMissed,
        });
        expect(reeval.calls, isEmpty);
      },
    );

    test('🆕 R424 — 막아 둔 계절 진입을 묻는 날에도 막혔던 계획은 그대로 다시 계산한다', () async {
      await blockedPlan();
      seasonalPlan('AAA-SEAS-IN', 'BUY');
      db.execute(
        "UPDATE planned_work SET state = 'BLOCKED', verdict_code = 'BLOCKED' WHERE work_id = 'PW-AAA-SEAS-IN'",
      );
      final ResumeJobReport r = await job().run(d2);
      expect(r.items.map((ResumeItem i) => i.workId), <String>[
        'PW-AAA-SEAS-IN',
      ]);
      expect(reeval.calls, <(String, TradeDate)>[(work, d2)]);
      expect(r.alerts, <String>{kResumeCompletedAlertCode});
    });

    test('🆕 R424 — 그날 막혔던 계획을 다시 계산하지 못했으면 묻는 알림과 함께 그것도 알린다', () async {
      await blockedPlan();
      seasonalPlan('AAA-SEAS-IN', 'BUY');
      db.execute(
        "UPDATE planned_work SET state = 'BLOCKED', verdict_code = 'BLOCKED' WHERE work_id = 'PW-AAA-SEAS-IN'",
      );
      reeval.throwingFor.add(work);
      expect((await job().run(d2)).alerts, <String>{
        kResumeCompletedAlertCode,
        AlertCodes.watchdogLate,
      });
    });

    test('막힌 그날 안에는 다시 계산하지 않는다(15:45 마감 회차)', () async {
      await blockedPlan();
      await job().run(d1);
      expect(reeval.calls, isEmpty);
      expect(row(), ('PLANNED', null));
    });

    test('재판정 결과 살 것이 없으면 대체 · child 0', () async {
      await blockedPlan();
      reeval.fallback = false;
      await job().run(d2);
      expect(row(), ('REEVALUATED', 'SUPERSEDED'));
      expect(count("decision_log WHERE kind = 'RESUME'"), 0);
    });

    for (final (String name, void Function() block) in blocks) {
      test('🔴 아직 막혀 있으면($name) 다시 계산하지 않고 기다린다', () async {
        await blockedPlan();
        block();
        await job().run(d2);
        expect(reeval.calls, isEmpty);
        expect(row(), ('PLANNED', null));
      });
    }

    test('🔴 앞 세션에 실효된 주문이 있으면(그날 이월이 나간다) 다시 계산하지 않는다 — 이중 주문 0', () async {
      await blockedPlan();
      intent('e1', d1, 'EXPIRED', decision: 'DEP-2026-11', symbol: '411060');
      await job().run(d2);
      expect(reeval.calls, isEmpty);
      expect(row(), ('PLANNED', null));
    });

    test('🆕 R435 🔴 통째로 막힌 날에 «매도가 덜 팔려 못 산 몫»이 적혀 있어도 계획은 되살아난다 — 그 몫은 새 계획이 갈음한다', () async {
      await blockedPlan();
      intent(
        'u1',
        d1,
        'SKIPPED',
        error: '${kSellUnfilledPrefix}3주 가운데 3주 — 까닭',
      );
      expect((await ledger.expiredIntents(d1)).single.superseded, isFalse);
      await job().run(d2);
      expect(reeval.calls, hasLength(1));
      expect(row(), ('REEVALUATED', 'EXECUTED_AS_REEVALUATED'));
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2026-10-30#RESUME-2026-11-03', 'REBALANCE', 'y', '2026-11-03', '2026-11-30', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'targets': <Object?>[],
            'execution_day': d2.yyyyMmDd,
          }),
        ],
      );
      expect((await ledger.expiredIntents(d1)).single.superseded, isTrue);
    });

    test('거래일 2일까지만 되살린다(재개 사다리 NORMAL) — 그 뒤 = 다음 정기 회차로 대체', () async {
      await blockedPlan(lastDay: const TradeDate('2026-11-03'));
      await job().run(const TradeDate('2026-11-04')); // 막힌 세션 2
      expect(reeval.calls, hasLength(1));
      db.close();
      dir.deleteSync(recursive: true);
      dir.createSync();
      open(RunMode.simInternal);
      reeval = FakeResumeReevaluator();
      await blockedPlan(lastDay: const TradeDate('2026-11-04'));
      final ResumeJobReport r = await job().run(
        const TradeDate('2026-11-05'), // 막힌 세션 3
      );
      // 🆕 R417(미결 515 ⓐ) — 그달 주문은 나가지 않는다.
      expect(r.alerts, contains(AlertCodes.plannedOrdersMissed));
      expect(reeval.calls, isEmpty);
      expect(row(), ('SUPERSEDED', 'SUPERSEDED'));
    });

    test(
      '재판정 실패 = 계획 그대로(다음 회차가 다시) · 🔴 다른 주문은 막지 않는다 · 🆕 R507 까닭에 맞는 알림',
      () async {
        await blockedPlan();
        reeval.throwingFor.add(work);
        // 🆕 R507(미결 785) — 시세가 비었을 때만 시세 알림 · 계좌 조회 실패 같은 그 밖은 «제때 실행되지 않았다».
        for (final (Object error, String code) in <(Object, String)>[
          (
            const MonthEndDataGapError('종가 없음(2026-11-02)'),
            AlertCodes.dataSourceDown,
          ),
          (const MonthlyRebalanceError('현금 조회 실패'), AlertCodes.watchdogLate),
          (StateError('원 계획 없음'), AlertCodes.watchdogLate),
        ]) {
          reeval.error = error;
          final ResumeJobReport r = await job().run(d2);
          expect(row(), ('PLANNED', null));
          expect(r.reevaluationFailures, 1);
          expect(r.alerts, <String>{code}, reason: '$error');
          expect(flag(), isFalse);
        }
        reeval.throwingFor.clear();
        await job().run(d2);
        expect(row(), ('REEVALUATED', 'EXECUTED_AS_REEVALUATED'));
      },
    );

    test('실계좌 안내 모드 = 하지 않는다 · 막힘이 아닌 끝(한도 위반) · 나간 주문 = 하지 않는다', () async {
      db.close();
      open(RunMode.live);
      await blockedPlan();
      await job(op: OperatingMode.advisory).run(d2);
      expect(reeval.calls, isEmpty);
      for (final (String status, String? error) in <(String, String?)>[
        ('REJECTED', 'SAF-402: 한도 위반'),
        ('SUBMITTED', null),
      ]) {
        db.execute(
          'UPDATE order_intents SET status = ?, error_message = ?',
          <Object?>[status, error],
        );
        await job().run(d2);
        expect(reeval.calls, isEmpty, reason: status);
      }
      expect(row(), ('PLANNED', null));
    });

    test('🔴 이미 child 가 있으면(재판정 뒤 끊김) 옛 계획을 다시 계산하지 않는다', () async {
      await blockedPlan();
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2026-10-30#RESUME-2026-11-03', 'REBALANCE', 'y', '2026-11-03', '2026-11-30', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'targets': <Object?>[],
            'execution_day': '2026-11-03',
            'decision_id': '$work#RESUME-2026-11-03',
          }),
        ],
      );
      await job().run(d2);
      expect(reeval.calls, isEmpty);
    });
  });

  group('🆕 R389(미결 490 · 492) — 폰이 꺼졌던 날의 마감을 먼저 마저 한다', () {
    const TradeDate d0 = TradeDate('2026-11-11'); // 이틀 전
    const TradeDate d1 = TradeDate('2026-11-12'); // 어제(오늘 = 11-13)
    const String work = 'PW-MONTH-END-2026-10-30';
    late FakeOrderBroker broker;

    setUp(() {
      broker = FakeOrderBroker();
      brokers['main'] = broker;
    });

    DailyFillRow row(
      TradeDate day,
      String odno, {
      required int filled,
      OrderSide side = OrderSide.buy,
      int quantity = 3,
    }) => DailyFillRow(
      orderDate: day,
      odno: odno,
      isCancelRow: false,
      symbol: '0085P0',
      side: side,
      orderQty: quantity,
      orderPrice: Decimal.fromInt(100),
      cumFilledQty: filled,
      cumFilledAmount: Decimal.fromInt(100 * filled),
      remainingQty: quantity - filled,
      cancelConfirmedQty: 0,
    );

    // 접수까지 된 의도 하나(원장 = 의도 + 브로커 주문) · [filled] = 브로커 쪽 실제 체결(null = 그 행이 없다).
    void sent(
      TradeDate day,
      String odno, {
      int? filled = 3,
      OrderSide side = OrderSide.buy,
      String decision = 'C-REBAL-2026-10-30',
      String account = 'main',
    }) {
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, updated_at, mode) VALUES '
        "(?, ?, ?, ?, 'KR', ?, ?, ?, '0085P0', ?, 'LIMIT', 3, 100, 'SUBMITTED', 'c', 'x', ?)",
        <Object?>[
          'i$odno',
          'k$odno',
          '${day.yyyyMmDd}T00:10:00.000Z',
          day.yyyyMmDd,
          account,
          P0sStrategyIds.sleeveC,
          '$decision@${day.yyyyMmDd}',
          side.wire,
          runMode.wire,
        ],
      );
      db.execute(
        'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
        "VALUES (?, ?, 'x', 'SUBMITTED', 0, 3)",
        <Object?>['${day.yyyyMmDd}:$odno', 'i$odno'],
      );
      if (filled != null) {
        (broker.fills[day.yyyyMmDd] ??= <DailyFillRow>[]).add(
          row(day, odno, filled: filled, side: side),
        );
      }
    }

    // 10월말 계획 — 대상 = 채권 하나(+ [gold] = 금 하나 더).
    void plan({bool gold = false}) {
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2026-10-30', 'REBALANCE', 'x', '2026-10-30', '2026-11-30', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'targets': <Object?>[
              for (final String symbol in <String>[
                '0085P0',
                if (gold) '411060',
              ])
                orderTargetToJson(
                  OrderTarget(
                    logicalDecisionId: 'C-REBAL-2026-10-30',
                    strategyId: P0sStrategyIds.sleeveC,
                    symbol: symbol,
                    side: OrderSide.buy,
                    sizing: const ShareSizing(3),
                  ),
                ),
            ],
            'execution_day': '2026-11-02',
            'decision_id': 'MONTH-END-2026-10-30',
          }),
        ],
      );
    }

    String status(String odno) =>
        db.select(
              'SELECT status FROM order_intents WHERE intent_id = ?',
              <Object?>['i$odno'],
            ).single['status']
            as String;
    String planState([String id = work]) =>
        db.select('SELECT state FROM planned_work WHERE work_id = ?', <Object?>[
              id,
            ]).single['state']
            as String;
    int? held() {
      final ResultSet rs = db.select('SELECT quantity FROM positions');
      return rs.isEmpty ? null : rs.single['quantity'] as int;
    }

    for (final (Object? error, String want) in <(Object?, String)>[
      (null, 'DONE'),
      (StateError('조회 실패'), 'REEVALUATED'), // 정리하지 않고 재판정 자리로 넘긴다.
    ]) {
      test(
        '🔴 R405(미결 514) — 놓친 마감에서 남은 대상이 계좌 돈으로 0주 · 체결 조회 ${error == null ? '성공' : '실패'} = $want',
        () async {
          await lastSuccess(d0.yyyyMmDd); // 갭 1(어제)
          plan(gold: true);
          sent(d1, '1');
          db.execute(
            'INSERT INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
            "VALUES ('2026-11-11', 'KR', '411060', 30000, 30000, 30000, 30000, 30000, 1)",
          );
          db.execute(
            'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
            "VALUES ('KR', '0085P0', ?, 1, 100, '2026-10-01', 'x')",
            <Object?>[P0sStrategyIds.sleeveC],
          );
          broker
            ..cashKrw =
                Decimal.fromInt(30000) // 금 한 주 = 30,184.5원
            ..fillsError = error;
          await job(
            accounts: const <String, String>{P0sStrategyIds.sleeveC: 'main'},
          ).run(_today);
          expect(planState(), want);
          expect(reeval.calls, hasLength(error == null ? 0 : 1));
        },
      );
    }

    test(
      '🔴 492 — 어제 나간 주문의 체결을 재판정보다 먼저 적는다 · 다 나간 계획 = DONE · 재판정 0',
      () async {
        await lastSuccess(d0.yyyyMmDd); // 갭 1(어제)
        plan();
        sent(d1, '1');
        final ResumeJobReport r = await job().run(_today);
        expect((status('1'), held()), ('FILLED', 3));
        expect(planState(), 'DONE');
        expect(reeval.calls, isEmpty);
        expect((r.haltReason, r.flagReleased), (null, true));
        // 적은 시각 = 지금(어제 날짜로 꾸미지 않는다 — 어제 원장 해시는 이미 굳었다).
        expect(
          db.select('SELECT authored_at FROM executions').single['authored_at'],
          _now.toIso8601String(),
        );
        // 다시 돌아도 한 번뿐.
        await job().run(_today);
        expect((count('executions'), held()), (1, 3));
        expect(broker.fillReads, 1);
      },
    );

    test('🔴 R424 — 놓친 계절 판정은 지난 날 체결을 다 적은 뒤에 한다(보유를 알고 판정한다)', () async {
      sent(d1, '1');
      String? seen;
      await job(seasonal: (TradeDate _) async => seen = status('1'))
          .run(_today);
      expect(seen, 'FILLED');
    });

    test('재개 회차가 없는 날(갭 0)에도 어제 마감을 마저 한다', () async {
      await lastSuccess(d1.yyyyMmDd);
      plan();
      sent(d1, '1');
      final ResumeJobReport r = await job().run(_today);
      expect((status('1'), held(), planState()), ('FILLED', 3, 'DONE'));
      expect(r.resumeRunId, isNull);
      expect(r.alerts, isEmpty);
    });

    test('여러 날 = 날짜 차례(산 것을 다음 날 팔았다) · 못 산 것 = 실효', () async {
      sent(d1, '2', side: OrderSide.sell);
      sent(d0, '1');
      sent(d1, '3', filled: 0, decision: 'DEP-2026-11');
      await job().run(_today);
      expect(
        (status('1'), status('2'), status('3')),
        ('FILLED', 'FILLED', 'EXPIRED'),
      );
      expect(held(), isNull);
    });

    // 🆕 R408(01 §8 미결 501) — 15:45 회차는 재개 대사부터 돈다: 오늘 아침 체결을 먼저 적고 견준다.
    test('🔴 재개 날 오늘 나간 주문이 체결돼 있어도 재개 대사가 멈추지 않는다 · 플래그 풂', () async {
      db.close();
      open(RunMode.live);
      await lastSuccess(d0.yyyyMmDd); // 갭 1(어제)
      sent(_today, '1');
      broker.holdings['0085P0'] = 3;
      final ResumeJobReport r = await job(
        accounts: const <String, String>{P0sStrategyIds.sleeveC: 'main'},
      ).run(_today);
      expect(count('reconciliation_log WHERE matched = 1'), 1);
      expect(count("trading_block WHERE flag_id = 'RECON_MISMATCH'"), 0);
      expect((status('1'), held(), count('executions')), ('FILLED', 3, 1));
      expect((r.haltReason, r.flagReleased), (null, true));
    });

    test('마칠 것이 없으면 브로커를 부르지 않는다 · 오늘 나간 주문은 15:45 몫', () async {
      await job().run(_today);
      sent(_today, '1');
      await job().run(_today);
      expect(broker.fillReads, 0);
      expect(status('1'), 'SUBMITTED');
    });

    test(
      '🔴 체결조회 실패 = 열린 채로 둔다(UNKNOWN 아님 — 못 물은 것이다) · P1 · 다음 회차가 다시',
      () async {
        await lastSuccess(d1.yyyyMmDd);
        sent(d1, '1');
        broker.fillsError = StateError('조회 실패');
        final ResumeJobReport r = await job().run(_today);
        expect(status('1'), 'SUBMITTED');
        // 🆕 R424(미결 505) — 못 받은 것은 시세가 아니라 주문 결과다(15:45 마감과 같은 코드).
        expect(r.alerts, <String>{AlertCodes.orderOutcomeUnknown});
        broker.fillsError = null;
        expect((await job().run(_today)).alerts, isEmpty);
        expect((status('1'), held()), ('FILLED', 3));
      },
    );

    test('앞날을 확인하지 못하면 뒷날도 미룬다(날짜 차례 — 산 것을 모르고 판 것부터 적지 않는다)', () async {
      sent(d0, '1', account: 'gone'); // 그 계좌 브로커가 없다.
      sent(d1, '2');
      final ResumeJobReport r = await job().run(_today);
      expect((status('1'), status('2')), ('SUBMITTED', 'SUBMITTED'));
      expect(r.alerts, <String>{AlertCodes.orderOutcomeUnknown});
    });

    test('🔴 접수했는데 조회에 없는 주문 = UNKNOWN · P0(15:45 마감과 같다)', () async {
      await lastSuccess(d1.yyyyMmDd);
      sent(d1, '1', filled: null);
      final ResumeJobReport r = await job().run(_today);
      expect(status('1'), 'UNKNOWN');
      expect(r.alerts, <String>{AlertCodes.orderOutcomeUnknown});
    });

    test('🆕 R410 — 조회에 없던 주문의 행이 늦게 나오면 그 계획도 그 자리에서 끝난다(재판정 0)', () async {
      await lastSuccess(d1.yyyyMmDd);
      plan();
      sent(d1, '1');
      db.execute("UPDATE order_intents SET status = 'UNKNOWN'");
      final ResumeJobReport r = await job().run(_today);
      expect((status('1'), held(), planState()), ('FILLED', 3, 'DONE'));
      expect(reeval.calls, isEmpty);
      expect(r.alerts, isEmpty);
    });

    // 🆕 R479(01 §8 미결 637) — 전에는 그 줄이 바뀌지 않는 한 07:05 · 09:10 · 15:45 가 날마다 여기서 던져 주문이 0이었다.
    group('🔴 R479 지난 날 체결 줄 하나가 이상해도 재개는 끝까지 돈다(미결 637)', () {
      tearDown(() => clockAt = null);

      const TradeDate next = TradeDate('2026-11-16'); // 다음 거래일(월)

      // 이틀 전 주문의 줄이 이상하다 · 어제 주문은 멀쩡하다.
      Future<void> odd() async {
        await lastSuccess(d1.yyyyMmDd);
        sent(d0, '1', filled: 9); // 3주를 냈는데 9주 체결이라고 온다.
        sent(d1, '2');
      }

      Future<Set<String>> wake(TradeDate day, int hour) async {
        clockAt = DateTime.parse('${day.yyyyMmDd}T00:00:00Z')
            .add(Duration(hours: hour - 9));
        final Set<String> alerts = (await job().run(day)).alerts;
        await SqliteAlertSink(
          db,
          clock: _Clock(),
        ).emit(kResumeAlertSource, alerts);
        return alerts;
      }

      String? why(String odno) =>
          db.select(
                'SELECT error_message FROM order_intents WHERE intent_id = ?',
                <Object?>['i$odno'],
              ).single['error_message']
              as String?;

      test('그 주문만 결과 모름(까닭을 적는다) · 다음 날 주문은 마저 마감한다', () async {
        await odd();
        expect(await wake(_today, 9), <String>{AlertCodes.orderOutcomeUnknown});
        expect((status('1'), status('2')), ('UNKNOWN', 'FILLED'));
        expect(why('1'), startsWith('FILL_ROW_INVALID: '));
        expect((held(), count('executions')), (3, 1));
      });

      test('🔴 알림은 한 번 — 줄이 그대로면 뒤의 회차 · 다음 날은 조용하고 닫지도 않는다', () async {
        await odd();
        await wake(_today, 9);
        for (final (TradeDate day, int hour) in <(TradeDate, int)>[
          (_today, 10),
          (_today, 16),
          (next, 7),
          (next, 9),
          (next, 16),
        ]) {
          expect(
            await wake(day, hour),
            isNot(contains(AlertCodes.orderOutcomeUnknown)),
            reason: '${day.yyyyMmDd} $hour시',
          );
        }
        expect(status('1'), 'UNKNOWN');
        expect(count('executions'), 1);
      });

      test('15:45 마감이 이미 말했으면 다음 날 아침 재개는 다시 말하지 않는다', () async {
        await odd();
        clockAt = DateTime.utc(2026, 11, 12, 6, 45);
        await runFillSync(
          ledger: ledger,
          brokers: brokers,
          tradeDate: d0,
          nowUtc: clockAt!,
          dayEnd: true,
          costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
          keepOpenOnFailure: true,
        );
        expect(status('1'), 'UNKNOWN');
        clockAt = clockAt!.add(const Duration(seconds: 2));
        await SqliteAlertSink(db, clock: _Clock()).emit(
          'live-auto-kr_order_close',
          <String>{AlertCodes.orderOutcomeUnknown},
        );
        expect(await wake(_today, 7), isEmpty);
        expect(status('2'), 'FILLED');
      });

      test('줄이 바로잡히면 그 회차가 적고 끝낸다', () async {
        await odd();
        await wake(_today, 9);
        broker.fills[d0.yyyyMmDd] = <DailyFillRow>[row(d0, '1', filled: 3)];
        expect(await wake(_today, 10), isEmpty);
        expect((status('1'), held()), ('FILLED', 6));
      });

      test('조회에 없던 주문의 줄이 이상한 꼴로 나왔다 = 까닭을 바꿔 적고 한 번 더 말한다 · 닫지 않는다', () async {
        await lastSuccess(d1.yyyyMmDd);
        sent(d1, '1', filled: null);
        await wake(_today, 9); // 조회에 없다 → 놓침 1
        expect(status('1'), 'UNKNOWN');
        broker.fills[d1.yyyyMmDd] = <DailyFillRow>[
          row(d1, '1', filled: 3),
          row(d1, '1', filled: 3),
        ];
        expect(await wake(_today, 10), <String>{
          AlertCodes.orderOutcomeUnknown,
        });
        expect(why('1'), startsWith('FILL_ROW_INVALID: '));
        await wake(_today, 11);
        expect(status('1'), 'UNKNOWN');
        expect(count('executions'), 0);
      });
    });

    test('마감 알림은 재개 회차 알림에 얹힌다(회차 알림을 지우지 않는다)', () async {
      await lastSuccess(d0.yyyyMmDd);
      sent(d1, '1', filled: null);
      final ResumeJobReport r = await job().run(_today);
      expect(r.resumeRunId, isNotNull);
      expect(r.alerts, <String>{
        AlertCodes.orderOutcomeUnknown,
        kResumeCompletedAlertCode,
        kResumeDataGapAlertCode,
      });
    });

    test('🔴 490 — 오늘 만든 재판정 계획은 그날 다시 갈음하지 않는다 · 다음 날은 한다', () async {
      const String child = '$work#RESUME-2026-11-13';
      await lastSuccess(d0.yyyyMmDd);
      monthlyPlan(child, '2026-11-27');
      final ResumeJobReport r = await job().run(_today);
      expect(reeval.calls, isEmpty);
      expect(planState('PW-$child'), 'PLANNED');
      expect(r.items, isEmpty);
      expect((r.haltReason, r.flagReleased), (null, true));
      const TradeDate next = TradeDate('2026-11-16');
      await job().run(next);
      expect(reeval.calls, <(String, TradeDate)>[('PW-$child', next)]);
    });

    test('🔴 어제 실효돼 오늘 이월될 주문이 있는 계획은 다시 계산하지 않는다 — 이중 매수 0', () async {
      await lastSuccess(d0.yyyyMmDd);
      plan(gold: true); // 금은 아직 안 나갔다 → 계획은 끝나지 않는다.
      sent(d1, '1', filled: 1);
      final ResumeJobReport r = await job().run(_today);
      expect((status('1'), held()), ('EXPIRED', 1));
      expect(reeval.calls, isEmpty);
      expect(planState(), 'PLANNED');
      expect(r.haltReason, isNull);
    });

    test(
      '주문을 내다가 꺼졌다(하나는 다 체결 · 하나는 못 나감 — 이월할 것이 없다) = 남은 몫을 다시 계산한다',
      () async {
        await lastSuccess(d0.yyyyMmDd);
        plan(gold: true);
        sent(d1, '1');
        await job().run(_today);
        expect((status('1'), held()), ('FILLED', 3));
        expect(reeval.calls, <(String, TradeDate)>[(work, _today)]);
      },
    );

    test(
      '🆕 R435 🔴 어제 매도가 덜 팔려 못 산 몫은 오늘 이월된다 = 계획을 다시 계산하지 않는다(두 번 사지 않는다)',
      () async {
        await lastSuccess(d0.yyyyMmDd);
        plan(gold: true);
        sent(d1, '1');
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          'decision_id, symbol, side, order_type, quantity, limit_price, status, error_message, config_hash, updated_at, mode) VALUES '
          "('u', 'ku', 'x', ?, 'KR', 'main', ?, ?, '0085P0', 'BUY', 'LIMIT', 2, 100, 'SKIPPED', ?, 'c', 'x', ?)",
          <Object?>[
            d1.yyyyMmDd,
            P0sStrategyIds.sleeveC,
            'C-REBAL-2026-10-30@${d1.yyyyMmDd}#SELL_UNFILLED',
            '${kSellUnfilledPrefix}5주 가운데 2주 — 까닭',
            runMode.wire,
          ],
        );
        await job().run(_today);
        expect((status('1'), held()), ('FILLED', 3));
        expect(reeval.calls, isEmpty);
        expect(planState(), 'PLANNED');
      },
    );

    test('실효가 이틀 전이면(더는 이월되지 않는다) 남은 몫을 다시 계산한다', () async {
      await lastSuccess(const TradeDate('2026-11-10').yyyyMmDd);
      plan(gold: true);
      sent(d0, '1', filled: 1);
      await job().run(_today);
      expect(status('1'), 'EXPIRED');
      expect(reeval.calls, <(String, TradeDate)>[(work, _today)]);
    });

    test('실효가 이 계획의 주문이 아니면(입금 배분) 계획은 다시 계산한다', () async {
      await lastSuccess(d0.yyyyMmDd);
      plan(gold: true);
      sent(d1, '1', filled: 1, decision: 'DEP-2026-11');
      await job().run(_today);
      expect(status('1'), 'EXPIRED');
      expect(reeval.calls, <(String, TradeDate)>[(work, _today)]);
    });
  });

  group('🆕 R409(미결 502) — 계획 날을 놓친 월말 계획을 그날 금액으로 세운다', () {
    const TradeDate m = TradeDate('2026-10-30'); // 10월 마지막 세션(금)
    const TradeDate d1 = TradeDate('2026-11-02'); // 계획 날(월)
    const TradeDate d2 = TradeDate('2026-11-03');
    const TradeDate d3 = TradeDate('2026-11-04');
    const TradeDate d4 = TradeDate('2026-11-05');
    late List<(TradeDate, TradeDate)> calls;
    late List<(int, bool)> atCall; // 세우는 순간 — 재개 회차 수 · 매매 정지 표시
    Exception? failure;
    late Set<String> planAlerts;

    setUp(() {
      planAlerts = <String>{};
      calls = <(TradeDate, TradeDate)>[];
      atCall = <(int, bool)>[];
      failure = null;
    });

    Future<ResumeJobReport> go(
      TradeDate today, {
      OperatingMode op = OperatingMode.autoTrade,
    }) => job(
      op: op,
      missed: (TradeDate monthEnd, TradeDate t) async {
        calls.add((monthEnd, t));
        atCall.add((
          db.select('SELECT COUNT(*) AS n FROM resume_run').single['n']! as int,
          flag(),
        ));
        if (failure case final Exception e) throw e;
        return planAlerts;
      },
    ).run(today);

    // 월말까지 돌던 원장 — 평가는 [more] 까지 남고 이번 달 계획은 없다.
    Future<void> alive([List<TradeDate> more = const <TradeDate>[d1]]) async {
      await lastSuccess(m.yyyyMmDd);
      for (final TradeDate d in more) {
        await lastSuccess(d.yyyyMmDd);
      }
    }

    // 이번 달 계획 행(값은 최소) — [exec] 날 금액으로 세웠다.
    void planned(TradeDate exec, {bool late = true}) {
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES ('REBAL-2026-10-30', 'REBALANCE', 'x', '2026-10-30', '2026-11-30', '{}', ?, 'c')",
        <Object?>[
          jsonEncode(<String, Object?>{
            'targets': <Object?>[],
            'execution_day': exec.yyyyMmDd,
            if (late) 'valuation_day': d1.yyyyMmDd,
          }),
        ],
      );
    }

    test('🔴 켜져 있었는데 계획이 서지 않은 다음 세션 = 세운다 · 재개 회차 · 알림 0', () async {
      await alive();
      final ResumeJobReport r = await go(d2);
      expect(calls, <(TradeDate, TradeDate)>[(m, d2)]);
      expect(r.resumeRunId, isNull);
      expect(r.alerts, isEmpty);
    });

    test('세운 계획이 낸 알림(금융소득 상한)을 버리지 않는다', () async {
      await alive();
      planAlerts = <String>{AlertCodes.financialIncomeCapExceeded};
      expect((await go(d2)).alerts, planAlerts);
    });

    test('🔴 하루 꺼져 있었으면 재개 회차를 마친 뒤(매매 정지 표시가 내려간 뒤) 세운다', () async {
      await alive(const <TradeDate>[]);
      final ResumeJobReport r = await go(d2);
      expect((r.gapTradingDays, r.flagReleased), (1, true));
      expect(calls, <(TradeDate, TradeDate)>[(m, d2)]);
      expect(atCall, <(int, bool)>[(1, false)]);
      expect(r.alerts, contains(kResumeCompletedAlertCode));
      expect(r.alerts, isNot(contains(AlertCodes.watchdogLate)));
    });

    test('계획 날 당일은 그날 잡의 몫이다 · 거래일 2일까지 세운다', () async {
      await alive(const <TradeDate>[]);
      expect((await go(d1)).alerts, isEmpty);
      expect(calls, isEmpty);
      await lastSuccess(d1.yyyyMmDd);
      await lastSuccess(d2.yyyyMmDd);
      await go(d3);
      expect(calls, <(TradeDate, TradeDate)>[(m, d3)]);
    });

    test('🔴 사흘째부터는 세우지 않고 «제때 실행되지 않았다»를 한 번만 말한다', () async {
      await alive(const <TradeDate>[d1, d2, d3]);
      final ResumeJobReport r = await go(d4);
      expect(calls, isEmpty);
      expect(r.alerts, <String>{AlertCodes.watchdogLate});
      await SqliteAlertSink(
        db,
        clock: _Clock(),
      ).emit(kResumeAlertSource, r.alerts);
      expect((await go(d4)).alerts, isEmpty);
    });

    test('🔴 실패 = 까닭에 맞는 알림 · 다음 회차가 다시 · 다른 주문은 막지 않는다', () async {
      await alive();
      failure = const MonthEndDataGapError('종가 없음');
      expect((await go(d2)).alerts, <String>{AlertCodes.dataSourceDown});
      failure = const MonthlyRebalanceError('현금 조회 실패');
      expect((await go(d2)).alerts, <String>{AlertCodes.watchdogLate});
      expect(flag(), isFalse);
      failure = null;
      expect((await go(d2)).alerts, isEmpty);
      expect(calls, hasLength(3));
    });

    test('이미 있는 계획 = 다시 세우지 않는다 · 사흘째에도 말하지 않는다', () async {
      await alive();
      planned(d1, late: false);
      expect((await go(d2)).alerts, isEmpty);
      await lastSuccess(d2.yyyyMmDd);
      await lastSuccess(d3.yyyyMmDd);
      expect((await go(d4)).alerts, isEmpty);
      expect(calls, isEmpty);
    });

    test('🔴 월말 잡이 일부러 세우지 않은 달(차단기 정지) = 세우지 않고 말하지도 않는다', () async {
      await alive();
      await SqliteJobRunLog(db).record(
        JobRunEntry(
          rid: 'rid-monthly',
          checkName: 'sim-auto-monthly_rebalance',
          sessionDay: m,
          startedAtUtc: _now,
          finishedAtUtc: _now,
          status: JobRunStatus.success,
        ),
      );
      expect((await go(d2)).alerts, isEmpty);
      await lastSuccess(d2.yyyyMmDd);
      await lastSuccess(d3.yyyyMmDd);
      expect((await go(d4)).alerts, isEmpty);
      expect(calls, isEmpty);
    });

    // 🆕 R507(미결 782 ⓑ) — 월말 잡이 도는 원장인가로 가른다(그 아침 08:00 KST 전에 시작했나 · R85 AA6 «첫 계획 = 시작 뒤 첫 월말 잡»).
    void startedAt(DateTime utc) => db.execute(
      'INSERT INTO mode_transition(transition_id, axis, mode, exec_policy, decision_id, committed_at) '
      "VALUES ('MT-000001', 'RUN_MODE', ?, 'EXECUTE', 'D-1', ?)",
      <Object?>[runMode.wire, utc.toIso8601String()],
    );
    final DateTime planAt = DateTime.utc(2026, 11, 1, 23); // 계획 날 08:00 KST
    const Duration second = Duration(seconds: 1);

    String workState() =>
        db.select('SELECT state FROM planned_work').single['state'] as String;

    for (final (String name, DateTime start) in <(String, DateTime)>[
      ('월말 20:30 정각', DateTime.utc(2026, 10, 30, 11, 30)),
      ('계획 날 08:00 바로 앞', planAt.subtract(second)),
    ]) {
      test(
        '🔴 $name에 시작한 원장도 첫날을 놓쳤으면 세운다(거래일 2일까지) · 월말까지 돌던 원장처럼 재개를 마친 뒤',
        () async {
          startedAt(start);
          expect((await go(d1)).alerts, isEmpty); // 그날 잡의 몫
          expect(calls, isEmpty);
          for (final (TradeDate day, int gap) in <(TradeDate, int)>[
            (d2, 1),
            (d3, 2),
          ]) {
            final ResumeJobReport r = await go(day);
            expect((r.gapTradingDays, r.flagReleased), (gap, true));
            expect(r.alerts, contains(kResumeCompletedAlertCode));
            expect(r.alerts, isNot(contains(AlertCodes.watchdogLate)));
          }
          expect(calls, <(TradeDate, TradeDate)>[(m, d2), (m, d3)]);
          expect(
            db
                .select(
                  'SELECT from_date, to_date FROM data_gap ORDER BY to_date',
                )
                .map((Row r) => r.values.join(' ')),
            <String>['2026-11-02 2026-11-02', '2026-11-02 2026-11-03'],
          );
        },
      );

      test('🔴 $name에 시작한 원장 = 사흘째부터는 세우지 않고 한 번 말한다', () async {
        startedAt(start);
        final ResumeJobReport r = await go(d4);
        expect(calls, isEmpty);
        expect(r.alerts, contains(AlertCodes.watchdogLate));
        await SqliteAlertSink(
          db,
          clock: _Clock(),
        ).emit(kResumeAlertSource, r.alerts);
        expect((await go(d4)).alerts, isNot(contains(AlertCodes.watchdogLate)));
      });

      test('🔴 $name에 시작해 계획만 서고 꺼진 원장 = 사흘 넘게 쉬었으면 그 계획을 접는다', () async {
        startedAt(start);
        planned(d1, late: false);
        expect((await go(d4)).gapTradingDays, 3);
        expect(workState(), 'SUPERSEDED');
        expect(calls, isEmpty);
      });
    }

    test('월말 20:30 바로 앞에 시작했는데 평가가 없는 원장 = 세운다 · 쉰 날은 지금처럼 세지 않는다', () async {
      startedAt(DateTime.utc(2026, 10, 30, 11, 29, 59));
      final ResumeJobReport r = await go(d2);
      expect(r.resumeRunId, isNull);
      expect(calls, <(TradeDate, TradeDate)>[(m, d2)]);
    });

    test(
      '쉰 날을 세는 기준 — 시작 기록 없음 · 달 가운데 시작 = 없음 · 평가가 한 번이라도 있으면 그 날',
      () async {
        expect(lastEvaluatedSessionOf(db, _kr), isNull);
        startedAt(DateTime.utc(2026, 11, 3, 12));
        expect(lastEvaluatedSessionOf(db, _kr), isNull);
        await lastSuccess(d3.yyyyMmDd);
        expect(lastEvaluatedSessionOf(db, _kr), d3);
      },
    );

    for (final (String name, DateTime start) in <(String, DateTime)>[
      ('계획 날 08:00 정각', planAt),
      ('계획 날 11:00', planAt.add(const Duration(hours: 3))),
      ('다음 날', planAt.add(const Duration(days: 1, hours: 3))),
    ]) {
      test('🔴 $name에 시작한 원장 = 첫 계획은 다음 월말(R85 AA6) · 말하지 않는다', () async {
        startedAt(start);
        expect(lastEvaluatedSessionOf(db, _kr), isNull);
        await lastSuccess(d1.yyyyMmDd);
        expect((await go(d2)).alerts, isEmpty);
        await lastSuccess(d3.yyyyMmDd);
        expect((await go(d4)).alerts, isEmpty);
        expect(calls, isEmpty);
      });
    }

    test('실계좌 안내 모드 · 세울 길을 주지 않은 회차(15:45 마감) = 하지 않는다', () async {
      db.close();
      open(RunMode.live);
      await alive();
      await go(d2, op: OperatingMode.advisory);
      expect((await job().run(d2)).alerts, isEmpty);
      await lastSuccess(d2.yyyyMmDd);
      await lastSuccess(d3.yyyyMmDd);
      expect((await job().run(d4)).alerts, isEmpty);
      expect(calls, isEmpty);
    });

    for (final (String name, void Function() block) in blocks) {
      test('🔴 매수가 막혀 있으면($name) 세우지 않고 기다린다', () async {
        await alive();
        block();
        expect((await go(d2)).alerts, isEmpty);
        expect(calls, isEmpty);
      });
    }

    // 재개 회차가 있든(하루 꺼짐 — 매매를 멈춰 둔 채 끝난다) 없든(켜져 있었다 — 멈춤 표시 0) 같다.
    for (final bool wasOff in <bool>[true, false]) {
      test(
        '🔴 결과 모르는 주문이 있으면 세우지 않는다(${wasOff ? '하루 꺼짐' : '켜져 있었음'})',
        () async {
          db.close();
          dir.deleteSync(recursive: true);
          dir.createSync();
          open(RunMode.live);
          await alive(<TradeDate>[if (!wasOff) d1]);
          db.execute(
            'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
            'decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES '
            "('u1', 'ku1', '2026-10-29T00:10:00.000Z', '2026-10-29', 'KR', 'main', ?, 'X-1@2026-10-29', '0085P0', 'BUY', 'LIMIT', 1, 'UNKNOWN', "
            "'c', 'x', 'LIVE')",
            <Object?>[P0sStrategyIds.sleeveC],
          );
          final ResumeJobReport r = await go(d2);
          expect(r.resumeRunId == null, !wasOff);
          expect(flag(), wasOff);
          expect(calls, isEmpty);
        },
      );
    }

    test('🔴 앞 세션에 실효된 주문이 있으면(오늘 이월이 나간다) 다음 세션으로 미룬다', () async {
      await alive();
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES '
        "('e1', 'ke1', 'x', '2026-11-02', 'KR', 'main', ?, 'DEP-2026-11@2026-11-02', '411060', 'BUY', 'LIMIT', 1, "
        "'EXPIRED', 'c', 'x', ?)",
        <Object?>[P0sStrategyIds.deposit, runMode.wire],
      );
      expect((await go(d2)).alerts, isEmpty);
      expect(calls, isEmpty);
      await lastSuccess(d2.yyyyMmDd);
      await go(d3);
      expect(calls, <(TradeDate, TradeDate)>[(m, d3)]);
    });

    test('제때 세운 계획은 예전 그대로 — 계획 날의 재개가 다시 본다', () async {
      await lastSuccess('2026-10-29');
      planned(d1, late: false);
      await go(d1);
      expect(reeval.calls, <(String, TradeDate)>[
        ('PW-MONTH-END-2026-10-30', d1),
      ]);
      expect(calls, isEmpty);
    });

    test('🔴 오늘 금액으로 세운 계획은 그날 다시 갈음하지 않는다 · 다음 날은 한다 — 이중 주문 0', () async {
      await alive(const <TradeDate>[]);
      planned(d2);
      await go(d2);
      expect(reeval.calls, isEmpty);
      expect(
        db.select('SELECT state FROM planned_work').single['state'],
        'PLANNED',
      );
      await go(d3);
      expect(reeval.calls, <(String, TradeDate)>[
        ('PW-MONTH-END-2026-10-30', d3),
      ]);
    });
  });

  group('🆕 R410(미결 518) — 결과를 모르는 지난 날 주문을 끝낸다', () {
    const TradeDate d1 = TradeDate('2026-11-12'); // 어제(오늘 = 11-13)
    late FakeOrderBroker broker;
    late DateTime at;

    setUp(() {
      db.close();
      open(RunMode.live);
      broker = FakeOrderBroker();
      brokers['main'] = broker;
      at = _now; // KST 09:00
    });
    tearDown(() => clockAt = null);

    void intent(
      String id,
      String status, {
      TradeDate day = d1,
      String? no,
      String decision = 'C-REBAL-2026-10-30',
      String strategy = P0sStrategyIds.sleeveC,
      String type = 'LIMIT',
    }) {
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, updated_at, mode) VALUES '
        "(?, ?, ?, ?, 'KR', 'main', ?, ?, '0085P0', 'BUY', ?, 3, 100, ?, 'c', 'x', ?)",
        <Object?>[
          id,
          'k$id',
          '${day.yyyyMmDd}T00:10:00.000Z',
          day.yyyyMmDd,
          strategy,
          '$decision@${day.yyyyMmDd}',
          type,
          status,
          runMode.wire,
        ],
      );
      if (no == null) return;
      db.execute(
        'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
        "VALUES (?, ?, 'x', 'SUBMITTED', 0, 3)",
        <Object?>['${day.yyyyMmDd}:$no', id],
      );
    }

    void filledAtBroker(String odno, {TradeDate day = d1}) {
      broker.holdings['0085P0'] = 3;
      broker.fills[day.yyyyMmDd] = <DailyFillRow>[
        DailyFillRow(
          orderDate: day,
          odno: odno,
          isCancelRow: false,
          symbol: '0085P0',
          side: OrderSide.buy,
          orderQty: 3,
          orderPrice: Decimal.fromInt(100),
          orderTime: '091001',
          cumFilledQty: 3,
          cumFilledAmount: Decimal.fromInt(300),
          remainingQty: 0,
        ),
      ];
    }

    (String, String?) state(String id) {
      final Row r = db.select(
        'SELECT status, error_message FROM order_intents WHERE intent_id = ?',
        <Object?>[id],
      ).single;
      return (r['status'] as String, r['error_message'] as String?);
    }

    Future<ResumeJobReport> later(
      Duration after, {
      OperatingMode op = OperatingMode.autoTrade,
    }) {
      clockAt = at.add(after);
      return job(
        op: op,
        accounts: const <String, String>{P0sStrategyIds.sleeveC: 'main'},
      ).run(_today);
    }

    test('🔴 번호는 있는데 조회에 없다 = 두 번째 놓침에 닫는다 · 재개가 스스로 풀린다', () async {
      await lastSuccess('2026-11-11'); // 갭 1
      intent('m', 'UNKNOWN', no: '1');
      final ResumeJobReport first = await later(Duration.zero);
      expect(first.haltReason, ResumeReasonCodes.unknownOrders);
      expect((state('m').$1, flag()), ('UNKNOWN', true));
      final ResumeJobReport second = await later(kUnknownMissGap);
      expect(state('m').$1, 'REJECTED');
      expect((second.haltReason, flag()), (null, false));
      expect(second.alerts, isNot(contains(AlertCodes.orderOutcomeUnknown)));
    });

    test('🔴 실제로 샀다(보유가 다르다) = 그대로 · 날마다 P0 · 재개는 풀지 않는다', () async {
      await lastSuccess('2026-11-11');
      intent('m', 'UNKNOWN', no: '1');
      broker.holdings['0085P0'] = 3;
      await later(Duration.zero);
      final ResumeJobReport r = await later(kUnknownMissGap);
      expect((state('m').$1, flag()), ('UNKNOWN', true));
      expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
    });

    test('🔴 행이 늦게 나왔다 = 대사보다 먼저 적는다(거짓 대사 불일치 0)', () async {
      await lastSuccess('2026-11-11');
      intent('m', 'UNKNOWN', no: '1');
      filledAtBroker('1');
      final ResumeJobReport r = await later(Duration.zero);
      expect(state('m').$1, 'FILLED');
      expect((count('executions'), count('positions')), (1, 1));
      expect((r.haltReason, flag()), (null, false));
      expect(count('trading_block WHERE cleared_at IS NULL'), 0);
    });

    test(
      '🆕 R424(미결 505) — 잔고를 못 읽어 결과를 확인하지 못함 = 그대로 · 주문 결과 알림(시세 알림 아님)',
      () async {
        intent('m', 'UNKNOWN', no: '1');
        await later(Duration.zero);
        broker.balanceError = StateError('잔고 응답 없음');
        final ResumeJobReport r = await later(kUnknownMissGap);
        expect(state('m').$1, 'UNKNOWN');
        expect(r.alerts, <String>{AlertCodes.orderOutcomeUnknown});
      },
    );

    test('접수하기 전에 멈춘 의도(RESERVED) = 나가지 않음 · 재개가 풀린다', () async {
      await lastSuccess('2026-11-11');
      intent('r', 'RESERVED');
      final ResumeJobReport r = await later(Duration.zero);
      expect(state('r').$1, 'SKIPPED');
      expect(state('r').$2, startsWith('SUBMIT_INTERRUPTED'));
      expect((r.haltReason, flag()), (null, false));
      expect(broker.submitCount, 0);
    });

    test('🔴 안내 모드의 RESERVED = 낸 안내다 — 건드리지 않는다', () async {
      intent('r', 'RESERVED');
      await later(Duration.zero, op: OperatingMode.advisory);
      expect(state('r').$1, 'RESERVED');
    });

    test(
      '🔴 접수 도중 멈췄고(SUBMITTING) 실제로는 샀다 = 연결 → 체결 한 번 · 거짓 대사 불일치 0',
      () async {
        await lastSuccess('2026-11-11');
        intent('s', 'SUBMITTING');
        filledAtBroker('77');
        final ResumeJobReport r = await later(Duration.zero);
        expect(state('s').$1, 'FILLED');
        expect((count('executions'), count('positions')), (1, 1));
        expect((r.haltReason, flag()), (null, false));
        expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
        expect(broker.submitCount, 0);
      },
    );

    test('접수 도중 멈췄고 나가지 않았다(보유도 그대로) = 두 번째 놓침에 닫는다', () async {
      await lastSuccess('2026-11-11');
      intent('s', 'SUBMITTING');
      expect(
        (await later(Duration.zero)).haltReason,
        ResumeReasonCodes.unknownOrders,
      );
      final ResumeJobReport r = await later(kUnknownMissGap);
      expect(state('s').$1, 'REJECTED');
      expect((r.haltReason, flag()), (null, false));
    });

    test(
      '🔴 접수 도중 멈췄고 실제로는 샀는데 맞는 행이 없다 = 닫지 않는다(🆕 R417) · P0 · 대사가 매매를 멈춘다',
      () async {
        await lastSuccess('2026-11-11');
        intent('s', 'SUBMITTING');
        broker.holdings['0085P0'] = 3;
        List<Object?> blocks() => <Object?>[
          for (final Row r in db.select(
            'SELECT flag_id FROM trading_block WHERE cleared_at IS NULL',
          ))
            r['flag_id'],
        ];
        await later(Duration.zero);
        expect(state('s').$1, 'UNKNOWN');
        expect(blocks(), contains('RECON_MISMATCH'));
        final ResumeJobReport r = await later(kUnknownMissGap);
        expect(state('s').$1, 'UNKNOWN');
        expect(blocks(), contains('RECON_MISMATCH'));
        expect(r.flagReleased, isFalse);
        expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
        // 행이 늦게 나오면 그 자리에서 연결 · 체결까지 적는다 — 산 것을 없다고 적은 적이 없다.
        filledAtBroker('77');
        await later(kUnknownMissGap * 2);
        expect((state('s').$1, count('executions')), ('FILLED', 1));
      },
    );

    group('🆕 R417(미결 539 · 536) — 번호 없는 주문을 닫는 조건 · 끊긴 주문 알림', () {
      test('🔴 잔고를 못 읽음 = 닫지 않는다 · 🆕 R424(미결 505) 주문 결과 알림만', () async {
        intent('s', 'SUBMITTING');
        await later(Duration.zero);
        broker.balanceError = StateError('잔고 응답 없음');
        final ResumeJobReport r = await later(kUnknownMissGap);
        expect(state('s').$1, 'UNKNOWN');
        expect(r.alerts, <String>{AlertCodes.orderOutcomeUnknown});
      });

      test(
        '🆕 R424(미결 505) 🔴 결과 모르는 주문을 다시 물었는데 체결조회가 안 됨 = 주문 결과 알림만',
        () async {
          intent('s', 'UNKNOWN');
          broker.fillsError = StateError('조회 실패');
          final ResumeJobReport r = await later(Duration.zero);
          expect(state('s').$1, 'UNKNOWN');
          expect(r.alerts, <String>{AlertCodes.orderOutcomeUnknown});
        },
      );

      test(
        '🔴 같은 회차에서 지난 날 체결을 먼저 적은 뒤 견준다(다른 주문이 산 것을 이 주문 것으로 보지 않는다)',
        () async {
          await lastSuccess('2026-11-11');
          intent('s', 'SUBMITTING');
          intent('m', 'SUBMITTED', no: '1');
          broker.fillsError = StateError('조회 실패');
          await later(Duration.zero); // 아무것도 못 적었다(놓침 표시도 없다).
          broker.fillsError = null;
          await later(const Duration(minutes: 1)); // 행 없음 → 놓침 1 · m = UNKNOWN
          filledAtBroker('1'); // m 이 산 3주가 이제 보인다.
          await later(const Duration(minutes: 1) + kUnknownMissGap);
          expect((state('m').$1, state('s').$1), ('FILLED', 'REJECTED'));
        },
      );

      test('🔴 보내기 전에 끊긴 주문 = P1 한 번 · 다음 회차는 다시 말하지 않는다', () async {
        intent('r', 'RESERVED');
        final ResumeJobReport r = await later(Duration.zero);
        expect(r.alerts, <String>{AlertCodes.plannedOrdersMissed});
        // 알리기 전에 죽었으면 다음 회차가 말한다(원장에서 다시 센다).
        expect((await later(kUnknownMissGap)).alerts, <String>{
          AlertCodes.plannedOrdersMissed,
        });
        await SqliteAlertSink(
          db,
          clock: _Clock(),
        ).emit(kResumeAlertSource, r.alerts);
        expect((await later(kUnknownMissGap * 2)).alerts, isEmpty);
      });

      test('🔴 결과를 모르다가 «접수 안 됨»으로 닫은 주문도 P1 한 번(번호가 있든 없든)', () async {
        intent('s', 'SUBMITTING');
        expect((await later(Duration.zero)).alerts, <String>{
          AlertCodes.orderOutcomeUnknown,
        });
        final ResumeJobReport r = await later(kUnknownMissGap);
        expect(state('s').$1, 'REJECTED');
        expect(r.alerts, <String>{AlertCodes.plannedOrdersMissed});
        await SqliteAlertSink(
          db,
          clock: _Clock(),
        ).emit(kResumeAlertSource, r.alerts);
        expect((await later(kUnknownMissGap * 2)).alerts, isEmpty);

        intent('m', 'UNKNOWN', no: '1');
        await later(kUnknownMissGap * 3);
        expect((await later(kUnknownMissGap * 4)).alerts, <String>{
          AlertCodes.plannedOrdersMissed,
        });
        expect(state('m').$1, 'REJECTED');
      });

      test('🔴 나가지 못한 주문 — 규칙이 다시 내는 것만 말하지 않는다(계절 마지막 날 앞 몫 · 위험 축소 매도 — 🆕 R424 접수 전에 끊긴 것도)', () async {
        const String risk = 'RISK-P0S_A-S-2026-10-30';
        const String leg = 'SEAS-A-OUT-2026-10-30';
        int n = 0;
        for (final (String decision, String type, String status, bool told)
            in <(String, String, String, bool)>[
              (leg, 'LIMIT', 'RESERVED', false),
              (leg, 'LIMIT', 'SUBMITTING', false),
              // 🆕 R434(미결 581) — 청산은 마지막 날 몫도 다음 거래일에 다시 낸다 · 진입의 마지막 날 몫은 다시 내지 않는다.
              (leg, 'MARKET', 'RESERVED', false),
              (leg, 'MARKET', 'SUBMITTING', false),
              ('SEAS-A-IN-2026-10-30', 'MARKET', 'RESERVED', true),
              ('SEAS-A-IN-2026-10-30', 'MARKET', 'SUBMITTING', true),
              (risk, 'LIMIT', 'RESERVED', false),
              (risk, 'LIMIT', 'SUBMITTING', false),
              ('A-REBAL-2026-10-30+$risk', 'LIMIT', 'SUBMITTING', true),
              ('A-REBAL-2026-10-30+$risk', 'LIMIT', 'RESERVED', true),
              ('POT-LIQ-2026-10-30', 'LIMIT', 'RESERVED', true),
            ]) {
          db.execute('DELETE FROM order_intents');
          intent(
            's${++n}',
            status,
            decision: decision,
            type: type,
            strategy: P0sStrategyIds.sleeveA,
          );
          await later(Duration.zero);
          final ResumeJobReport r = await later(kUnknownMissGap);
          expect(
            state('s$n').$1,
            status == 'RESERVED' ? 'SKIPPED' : 'REJECTED',
          );
          expect(
            r.alerts,
            told ? <String>{AlertCodes.plannedOrdersMissed} : isEmpty,
            reason: '$decision · $type · $status',
          );
        }
      });

      test(
        '위험 축소 매도(`RISK-P0S_A-…`)는 거부되면 다음 세션에 다시 낸다 = «나가지 못했다»고 말하지 않는다',
        () async {
          intent(
            's',
            'SUBMITTING',
            decision: 'RISK-P0S_A-S-2026-10-30+SEAS-A-OUT-2026-10-30',
            strategy: P0sStrategyIds.sleeveA,
          );
          await later(Duration.zero);
          final ResumeJobReport r = await later(kUnknownMissGap);
          expect(state('s').$1, 'REJECTED');
          expect(r.alerts, isEmpty);
        },
      );

      test(
        '🔴 두 번째 물음 사이에 행이 돌아왔다 = 연결하고 체결까지 그 회차에 적는다(거짓 대사 불일치 0)',
        () async {
          // 재개 회차가 열리지 않는 날(갭 0) — 대사가 대신 적어 주지 않는다.
          intent('s', 'SUBMITTING');
          await later(Duration.zero);
          filledAtBroker('77');
          final _LateRows late = _LateRows(broker, hiddenReads: 1);
          brokers['main'] = late;
          await later(kUnknownMissGap);
          expect(late.fillReads, greaterThan(1));
          expect((state('s').$1, count('executions')), ('FILLED', 1));
          expect(count('trading_block WHERE cleared_at IS NULL'), 0);
        },
      );

      test('다시 세운 월말 계획이 그 몫을 맡으면 말하지 않는다', () async {
        intent('r', 'RESERVED');
        db.execute(
          'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
          "VALUES ('REBAL-2026-10-30#RESUME-2026-11-13', 'REBALANCE', 'x', '2026-10-30', '2026-11-30', '{}', "
          "'{\"targets\":[],\"execution_day\":\"2026-11-13\"}', 'c')",
        );
        expect((await later(Duration.zero)).alerts, isEmpty);
      });
    });

    test(
      '🆕 R433(미결 582 ⓐ) 🔴 오늘 응답을 잃은 주문이 이미 체결됐으면 재개의 대사도 먼저 잇고 견준다(거짓 불일치 0)',
      () async {
        await lastSuccess('2026-11-11'); // 갭 1 = 재개 회차가 열린다(R3 대사).
        intent('t', 'UNKNOWN', day: _today);
        filledAtBroker('9', day: _today);
        await later(const Duration(hours: 6, minutes: 45)); // 15:45
        expect((state('t').$1, count('executions')), ('FILLED', 1));
        expect(count('trading_block WHERE cleared_at IS NULL'), 0);
      },
    );

    // 🆕 R479(01 §8 미결 708) — 저녁 평가를 놓친 다음 날, 증권사가 접수한 바로 그 순간 앱이 죽었다가 다시 켜졌다.
    group('🔴 R479 재개의 대사는 오늘 접수 도중 끊긴 주문부터 잇는다(미결 708)', () {
      const Duration back = Duration(minutes: 40); // 09:40
      List<Object?> blocks() => <Object?>[
        for (final Row r in db.select(
          'SELECT flag_id FROM trading_block WHERE cleared_at IS NULL ORDER BY flag_id',
        ))
          r['flag_id'],
      ];

      test('🔴 산 주문이다 = 연결하고 체결까지 적은 뒤 견준다(거짓 불일치 0 · 재개가 풀린다)', () async {
        await lastSuccess('2026-11-11'); // 갭 1
        intent('t', 'SUBMITTING', day: _today);
        filledAtBroker('9', day: _today);
        final ResumeJobReport r = await later(back);
        expect((state('t').$1, count('executions')), ('FILLED', 1));
        expect(blocks(), isEmpty);
        expect((r.haltReason, r.flagReleased), (null, true));
        expect(r.alerts, isNot(contains(AlertCodes.orderOutcomeUnknown)));
        expect(broker.submitCount, 0);
      });

      test('🔴 진짜 불일치는 지금처럼 멈춘다 — 산 것이 보유에 있는데 맞는 줄이 없다', () async {
        await lastSuccess('2026-11-11');
        intent('t', 'SUBMITTING', day: _today);
        broker.holdings['0085P0'] = 3;
        final ResumeJobReport r = await later(back);
        expect(state('t').$1, 'UNKNOWN');
        expect(blocks(), contains('RECON_MISMATCH'));
        expect(r.flagReleased, isFalse);
        expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
      });

      test('🔴 이 주문과 상관없는 다른 종목의 불일치도 그대로 멈춘다', () async {
        await lastSuccess('2026-11-11');
        intent('t', 'SUBMITTING', day: _today);
        filledAtBroker('9', day: _today);
        broker.holdings['411060'] = 7;
        await later(back);
        expect(state('t').$1, 'FILLED');
        expect(blocks(), contains('RECON_MISMATCH'));
      });

      test('접수되지 않았다 = 결과 모름으로 두고 말한다 · 그날은 닫지 않는다(또 내지 않는다)', () async {
        await lastSuccess('2026-11-11');
        intent('t', 'SUBMITTING', day: _today);
        final ResumeJobReport r = await later(back);
        expect(state('t').$1, 'UNKNOWN');
        expect(blocks(), <Object?>['RESUME_INCOMPLETE']);
        expect(r.alerts, contains(AlertCodes.orderOutcomeUnknown));
        await later(back + kUnknownMissGap * 2);
        expect(state('t').$1, 'UNKNOWN');
        expect(broker.submitCount, 0);
      });
    });

    test('🔴 오늘 의도는 건드리지 않는다(지금 돌고 있는 배치일 수 있다)', () async {
      intent('r', 'RESERVED', day: _today);
      intent('s', 'SUBMITTING', day: _today);
      intent('m', 'UNKNOWN', day: _today, no: '1');
      await later(Duration.zero);
      await later(kUnknownMissGap);
      expect(
        <String>[for (final String i in 'rsm'.split('')) state(i).$1],
        <String>['RESERVED', 'SUBMITTING', 'UNKNOWN'],
      );
      expect(broker.fillReads, 0);
    });
  });

  group('🆕 R417(미결 535 ⓐ · 515 ⓐ) — 계획한 주문이 끝내 나가지 못하면 말한다', () {
    tearDown(() => clockAt = null);

    // [day] 에 냈다가 [left]주 남기고 끝난(EXPIRED) 의도 — 마감 = 그날 15:45 KST([closed] 로 바꿀 수 있다).
    void expired(
      String id,
      TradeDate day, {
      String decision = 'C-REBAL-2026-10-30',
      String symbol = '0085P0',
      String? closed,
    }) {
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, updated_at, mode) VALUES '
        "(?, ?, 'x', ?, 'KR', 'main', ?, ?, ?, 'BUY', 'LIMIT', 3, 100, 'EXPIRED', 'c', ?, ?)",
        <Object?>[
          id,
          'k$id',
          day.yyyyMmDd,
          P0sStrategyIds.sleeveC,
          '$decision@${day.yyyyMmDd}',
          symbol,
          closed ?? '${day.yyyyMmDd}T06:45:00.000Z',
          runMode.wire,
        ],
      );
      db.execute(
        'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty, raw_response) '
        "VALUES (?, ?, 'x', 'EXPIRED', 0, 3, ?)",
        <Object?>[
          '${day.yyyyMmDd}:$id',
          id,
          recordedFillJson(
            DailyFillRow(
              orderDate: day,
              odno: id,
              isCancelRow: false,
              symbol: '0085P0',
              side: OrderSide.buy,
              orderQty: 3,
              orderPrice: Decimal.fromInt(100),
              cumFilledQty: 0,
              cumFilledAmount: Decimal.zero,
              remainingQty: 3,
            ),
            _now,
          ),
        ],
      );
    }

    // [day] 아침(09:00 KST) 재개 단계.
    Future<Set<String>> morning(String day, {bool tell = true}) async {
      clockAt = DateTime.parse('${day}T00:00:00Z');
      final Set<String> alerts = (await job().run(TradeDate(day))).alerts;
      if (tell) {
        await SqliteAlertSink(
          db,
          clock: _Clock(),
        ).emit(kResumeAlertSource, alerts);
      }
      return alerts;
    }

    const Set<String> missed = <String>{AlertCodes.plannedOrdersMissed};

    test('🔴 셋째 세션까지 못 샀으면 넷째 세션 아침에 한 번 — 그 앞 사흘은 조용하다', () async {
      expired('1', const TradeDate('2026-11-02'));
      expect(await morning('2026-11-03'), isEmpty);
      expired('2', const TradeDate('2026-11-03'));
      expect(await morning('2026-11-04'), isEmpty);
      expired('3', const TradeDate('2026-11-04'));
      expect(await morning('2026-11-05', tell: false), missed);
      // 알리기 전에 죽었으면 다시 말하고, 말했으면 그 뒤로는 조용하다.
      expect(await morning('2026-11-05'), missed);
      expect(await morning('2026-11-05'), isEmpty);
      expect(await morning('2026-11-06'), isEmpty);
      expect(await morning('2026-11-13'), isEmpty);
    });

    test('🔴 가운데 날을 놓쳐도 상한은 첫 집행일부터 센다 · 폰이 꺼져 늦게 봐도 한 번은 말한다', () async {
      expired('1', const TradeDate('2026-11-02'));
      expect(await morning('2026-11-04'), isEmpty); // 셋째 세션 — 오늘 다시 낸다.
      expect(await morning('2026-11-10'), missed);
      expect(await morning('2026-11-11'), isEmpty);
    });

    test('마감이 늦었으면(폰이 꺼져 뒤늦게 닫힘) 닫힌 뒤에 말한다 · 다른 결정의 버림은 새로 말한다', () async {
      expired(
        '1',
        const TradeDate('2026-11-02'),
        closed: '2026-11-09T22:05:00.000Z',
      );
      expect(await morning('2026-11-10'), missed);
      expired('d', const TradeDate('2026-11-10'), decision: 'DEP-1');
      expect(await morning('2026-11-12'), isEmpty);
      expect(await morning('2026-11-13'), missed);
      expect(await morning('2026-11-13'), isEmpty);
    });

    test('🔴 그 사이 다른 몫으로 이미 말했어도, 그 뒤에 정해진 버림 · 그 뒤에야 닫힌 주문은 새로 말한다', () async {
      expired('0', const TradeDate('2026-10-30'), decision: 'DEP-0');
      expired('1', const TradeDate('2026-11-02'));
      expect(await morning('2026-11-04'), missed); // DEP-0
      // 닫힌 때(11-02 15:45)는 앞선 말보다 이르지만 버림은 오늘 정해졌다.
      expect(await morning('2026-11-05'), missed);
      expired('3', const TradeDate('2026-11-04'), decision: 'DEP-3');
      expect(await morning('2026-11-09'), missed);
      // 버림 날(11-06)은 앞선 말보다 이르지만 주문은 그 뒤에야 닫혔다.
      expired(
        '2',
        const TradeDate('2026-11-03'),
        decision: 'DEP-2',
        closed: '2026-11-09T22:05:00.000Z',
      );
      expect(await morning('2026-11-10'), missed);
      expect(await morning('2026-11-11'), isEmpty);
    });

    group('🆕 R435(미결 578) — 매도가 덜 팔려 못 산 몫', () {
      // [day] 에 3주를 못 사 넘긴 행(산 것 0).
      void unfunded(
        String id,
        TradeDate day, {
        String decision = 'C-REBAL-2026-10-30',
      }) => db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, limit_price, status, error_message, config_hash, updated_at, mode) VALUES '
        "(?, ?, 'x', ?, 'KR', 'main', ?, ?, '0085P0', 'BUY', 'LIMIT', 3, 100, 'SKIPPED', ?, 'c', ?, ?)",
        <Object?>[
          id,
          'k$id',
          day.yyyyMmDd,
          P0sStrategyIds.sleeveC,
          '$decision@${day.yyyyMmDd}#SELL_UNFILLED',
          '${kSellUnfilledPrefix}3주 가운데 3주 — 까닭',
          '${day.yyyyMmDd}T00:11:00.000Z',
          runMode.wire,
        ],
      );

      test('🔴 사흘을 넘겨도 못 샀으면 넷째 세션 아침에 한 번 말한다 — 그 앞은 조용하다', () async {
        unfunded('1', const TradeDate('2026-11-02'));
        expect(await morning('2026-11-03'), isEmpty);
        unfunded('2', const TradeDate('2026-11-03'));
        expect(await morning('2026-11-04'), isEmpty);
        unfunded('3', const TradeDate('2026-11-04'));
        expect(await morning('2026-11-05', tell: false), missed);
        expect(await morning('2026-11-05'), missed);
        expect(await morning('2026-11-05'), isEmpty);
        expect(await morning('2026-11-06'), isEmpty);
      });

      test('넘긴 몫을 뒷날 샀으면(체결) 조용하다', () async {
        unfunded('1', const TradeDate('2026-11-02'));
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          'decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, updated_at, mode) VALUES '
          "('f', 'kf', 'x', '2026-11-03', 'KR', 'main', ?, 'C-REBAL-2026-10-30@2026-11-03', '0085P0', 'BUY', 'LIMIT', 3, 100, "
          "'FILLED', 'c', '2026-11-03T06:45:00.000Z', ?)",
          <Object?>[P0sStrategyIds.sleeveC, runMode.wire],
        );
        expect(await morning('2026-11-05'), isEmpty);
        expect(await morning('2026-11-06'), isEmpty);
      });

      test('🔴 다시 내려다 주문 권한을 확인하지 못했으면 셋째 세션까지는 다시 낸다 — 넷째 세션에 한 번', () async {
        unfunded('1', const TradeDate('2026-11-02'));
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          'decision_id, symbol, side, order_type, quantity, limit_price, status, error_message, config_hash, updated_at, mode) VALUES '
          "('l', 'kl', 'x', '2026-11-03', 'KR', 'main', ?, 'C-REBAL-2026-10-30@2026-11-03', '0085P0', 'BUY', 'LIMIT', 3, 100, "
          "'SKIPPED', 'LEASE_INVALID', 'c', '2026-11-03T00:10:00.000Z', ?)",
          <Object?>[P0sStrategyIds.sleeveC, runMode.wire],
        );
        expect(await morning('2026-11-04'), isEmpty);
        expect(await morning('2026-11-05'), missed);
        expect(await morning('2026-11-05'), isEmpty);
      });

      test('못 산 몫을 적은 그날 나머지 주문이 접수 직전에 막혔으면 함께 넘어간다 = 그날은 말하지 않는다', () async {
        unfunded('1', const TradeDate('2026-11-02'));
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          'decision_id, symbol, side, order_type, quantity, limit_price, status, error_message, config_hash, updated_at, mode) VALUES '
          "('l', 'kl', 'x', '2026-11-02', 'KR', 'main', ?, 'C-REBAL-2026-10-30@2026-11-02', '0085P0', 'BUY', 'LIMIT', 1, 100, "
          "'SKIPPED', 'LEASE_INVALID', 'c', '2026-11-02T00:12:00.000Z', ?)",
          <Object?>[P0sStrategyIds.sleeveC, runMode.wire],
        );
        expect(await morning('2026-11-03'), isEmpty);
        expect(await morning('2026-11-05'), missed);
      });
    });

    group('🆕 R433(미결 574) — 접수 직전 주문 권한을 확인하지 못해 건너뛴 주문', () {
      void skipped(
        String id,
        TradeDate day, {
        String decision = 'C-REBAL-2026-10-30',
        String status = 'SKIPPED',
        String error = 'LEASE_INVALID',
        String type = 'LIMIT',
        String strategy = P0sStrategyIds.sleeveC,
      }) => db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, limit_price, status, error_message, config_hash, updated_at, mode) VALUES '
        "(?, ?, 'x', ?, 'KR', 'main', ?, ?, '0085P0', 'BUY', ?, 3, 100, ?, ?, 'c', ?, ?)",
        <Object?>[
          id,
          'k$id',
          day.yyyyMmDd,
          strategy,
          '$decision@${day.yyyyMmDd}',
          type,
          status,
          error,
          '${day.yyyyMmDd}T00:10:00.000Z',
          runMode.wire,
        ],
      );

      test('🔴 그날 한 번 말한다 — 알리기 전에 죽었으면 다시 · 말했으면 조용하다', () async {
        skipped('a', const TradeDate('2026-11-02'));
        clockAt = DateTime.utc(2026, 11, 2, 6, 45); // 그날 15:45
        final Set<String> same = (await job().run(
          const TradeDate('2026-11-02'),
        )).alerts;
        expect(same, missed);
        expect(await morning('2026-11-03'), missed);
        expect(await morning('2026-11-03'), isEmpty);
        expect(await morning('2026-11-04'), isEmpty);
      });

      test(
        '킬스위치(사람이 눌렀다) · dryRun · 0단계 거부(이미 «주문 거부»로 말했다)는 말하지 않는다',
        () async {
          const TradeDate day = TradeDate('2026-11-02');
          skipped('a', day, error: 'KILL_SWITCH');
          skipped('b', day, error: 'DRY_RUN');
          skipped('c', day, status: 'REJECTED');
          expect(await morning('2026-11-03'), isEmpty);
        },
      );

      test('🔴 이월하던 몫이면 셋째 세션까지는 다시 낸다 — 끝내 못 냈을 때 넷째 세션에 한 번', () async {
        expired('1', const TradeDate('2026-11-02'));
        skipped('2', const TradeDate('2026-11-03'));
        expect(await morning('2026-11-04'), isEmpty);
        expect(await morning('2026-11-05'), missed);
        expect(await morning('2026-11-05'), isEmpty);
      });

      test('🔴 같은 계획의 다른 종목이 이월 중인 것은 이 주문의 이월이 아니다 = 말한다', () async {
        expired('1', const TradeDate('2026-11-02'), symbol: '411060');
        skipped('2', const TradeDate('2026-11-03'));
        expect(await morning('2026-11-04'), missed);
      });

      test('🔴 합친 주문에 이월이 아닌 몫이 섞였으면 그 몫은 빠졌다 = 말한다', () async {
        expired('1', const TradeDate('2026-11-02'));
        skipped(
          '2',
          const TradeDate('2026-11-03'),
          decision: 'C-REBAL-2026-10-30+DEP-1',
        );
        expect(await morning('2026-11-04'), missed);
      });

      test(
        '규칙이 다시 내는 것(위험 축소 매도 · 계절 마지막 날 앞 몫)은 말하지 않는다 · 계절 마지막 날은 말한다',
        () async {
          const TradeDate day = TradeDate('2026-11-02');
          skipped(
            'r',
            day,
            decision: 'RISK-P0S_A-S-2026-10-30',
            strategy: P0sStrategyIds.sleeveA,
          );
          skipped(
            's',
            day,
            decision: 'SEAS-A-IN-2026-11-04',
            strategy: P0sStrategyIds.sleeveA,
          );
          expect(await morning('2026-11-03'), isEmpty);
          skipped(
            'm',
            day,
            decision: 'SEAS-A-IN-2026-11-02',
            strategy: P0sStrategyIds.sleeveA,
            type: 'MARKET',
          );
          expect(await morning('2026-11-03'), missed);
        },
      );
    });

    test('계절 매매는 이월하지 않으므로 여기서 말하지 않는다 · 실계좌 안내 모드 = 말하지 않는다', () async {
      db.close();
      open(RunMode.live);
      expired('s', const TradeDate('2026-11-02'), decision: 'SEAS-A-IN-2026');
      expect(await morning('2026-11-13'), isEmpty);
      expired('1', const TradeDate('2026-11-02'));
      clockAt = DateTime.utc(2026, 11, 13);
      expect(
        (await job(op: OperatingMode.advisory).run(_today)).alerts,
        isEmpty,
      );
    });

    test(
      '🔴 515 ⓐ — 신중한 재개가 그달 계획을 다음 회차로 넘기면 말한다 · 다시 판정해 살리면 말하지 않는다',
      () async {
        await lastSuccess('2026-11-06'); // 갭 4 = CONSERVATIVE
        monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
        final ResumeJobReport r = await job().run(_today);
        expect(r.mode, ResumeMode.conservative);
        expect(r.alerts, containsAll(missed));
        expect(r.alerts, contains(kResumeCompletedAlertCode));
        expect(r.headline, contains('새로 낼 주문은 없습니다'));
      },
    );

    test('515 ⓐ — 다시 판정해 살리면 말하지 않는다', () async {
      await lastSuccess('2026-11-11'); // 갭 1 = NORMAL
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      final ResumeJobReport r = await job().run(_today);
      expect(r.counts!.executed, 1);
      expect(r.alerts, isNot(contains(AlertCodes.plannedOrdersMissed)));
    });
  });

  test('🆕 E14d2b R5 — 갭 세션 = data_gap 1행(equity_snapshot · 복구 불가 · RESUME_GAP) · 집계 · P2 알림 · 이어가도 한 행', () async {
    await lastSuccess('2026-10-30');
    final ResumeJobReport r = await job().run(_today);
    final Row g = db.select('SELECT * FROM data_gap').single;
    expect(
      (
        g['gap_id'],
        g['dataset'],
        g['from_date'],
        g['to_date'],
        g['recoverable'],
        g['reason_code'],
      ),
      (
        'GAP-RR-2026-11-13-1-equity_snapshot',
        'equity_snapshot',
        '2026-11-02',
        '2026-11-12',
        0,
        'RESUME_GAP',
      ),
    );
    expect(r.counts!.unrecoverable, 1);
    expect(r.alerts, contains(kResumeDataGapAlertCode));
    // 갭 0 · 플래그만 = 공백 행 0.
    await lastSuccess('2026-11-12');
    final ResumeJobReport r2 = await job().run(_today);
    expect(r2.counts!.unrecoverable, 0);
    expect(r2.alerts, isNot(contains(kResumeDataGapAlertCode)));
    expect(db.select('SELECT * FROM data_gap'), hasLength(1));
  });

  test('🆕 E14d2b 계절 사람 선택 — 축소 = 재판정 집행 + 결정 행(HUMAN_REDUCED · parent) · 건너뛰기 = 대체 · 거부 차례', () async {
    seasonalPlan('AAA-SEAS-IN', 'BUY');
    seasonalPlan('BBB-SEAS-IN', 'BUY');
    monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
    final ResumeJob j = job();
    Future<String?> pick(
      String work,
      SeasonalWindowChoice c, {
      String decision = 'D-H1',
      TradeDate day = _today,
    }) => j.applySeasonalChoice(
      workId: work,
      choice: c,
      decisionId: decision,
      today: day,
    );
    expect(
      await pick('PW-AAA-SEAS-IN', SeasonalWindowChoice.reduced, decision: ' '),
      SeasonalChoiceCodes.decisionMissing,
    );
    expect(
      await pick('PW-MONTH-END-2026-10-30', SeasonalWindowChoice.asIs),
      SeasonalChoiceCodes.notSeasonalEntry,
    );
    expect(
      await pick('PW-NONE', SeasonalWindowChoice.asIs),
      PlannedWorkCodes.unknown,
    );
    expect(
      await pick(
        'PW-AAA-SEAS-IN',
        SeasonalWindowChoice.asIs,
        day: const TradeDate('2026-11-30'),
      ),
      SeasonalChoiceCodes.pastDue,
    );
    expect(await pick('PW-AAA-SEAS-IN', SeasonalWindowChoice.reduced), isNull);
    final Row w = db
        .select("SELECT * FROM planned_work WHERE work_id = 'PW-AAA-SEAS-IN'")
        .single;
    expect(
      (w['state'], w['verdict_code']),
      ('REEVALUATED', 'EXECUTED_AS_REEVALUATED'),
    );
    expect(
      db
          .select(
            "SELECT decision_id FROM planned_work_transition WHERE work_id = 'PW-AAA-SEAS-IN' AND to_state = 'REEVALUATED'",
          )
          .single['decision_id'],
      'D-H1',
    );
    final Row d = db
        .select("SELECT * FROM decision_log WHERE decision_id = 'D-H1'")
        .single;
    expect(
      (d['kind'], d['reason_code'], d['parent_decision_id'], d['strategy_id']),
      ('ENTRY', 'HUMAN_REDUCED', 'AAA-SEAS-IN', P0sStrategyIds.sleeveA),
    );
    expect(
      await pick('PW-AAA-SEAS-IN', SeasonalWindowChoice.skip, decision: 'D-H2'),
      SeasonalChoiceCodes.notPending,
    );
    expect(
      await pick('PW-BBB-SEAS-IN', SeasonalWindowChoice.skip, decision: 'D-H3'),
      isNull,
    );
    expect(
      db
          .select(
            "SELECT state FROM planned_work WHERE work_id = 'PW-BBB-SEAS-IN'",
          )
          .single['state'],
      'SUPERSEDED',
    );
  });

  test('🆕 E11q-b2b(R195) — 계절 선택 단독 적용(재개 실행기 없이) = 같은 판정 · X2 게이트 행 = 사람 결정 사유 · 3택 다시 0', () async {
    await lastSuccess('2026-11-11');
    seasonalPlan('AAA-SEAS-IN', 'BUY');
    await job().run(_today);
    SqliteResumeScreenSource src({bool canChoose = true}) =>
        SqliteResumeScreenSource(
          db,
          runMode: RunMode.simInternal,
          clock: _Clock(),
          canChoose: canChoose,
          hasBody: (String _) => true,
        );
    ResumeGateRow row() => src().gate().rows.singleWhere(
      (ResumeGateRow r) => r.workId == 'PW-AAA-SEAS-IN',
    );
    expect(row().reasonCode, ResumeItemReasonCodes.humanDecision);
    expect(
      row().actions.map((SafetyActionCall a) => a.args['choice']).toList(),
      <String>['SKIP', 'REDUCED', 'AS_IS'],
    );
    expect(src(canChoose: false).gate().rows.single.actions, isEmpty);
    final SqliteSeasonalChoice s = SqliteSeasonalChoice(
      db,
      runMode: runMode,
      operatingMode: OperatingMode.autoTrade,
      clock: _Clock(),
      ledger: ledger,
    );
    expect(
      await s.apply(
        workId: 'PW-AAA-SEAS-IN',
        choice: SeasonalWindowChoice.reduced,
        decisionId: 'SEA-1',
        today: _today,
      ),
      isNull,
    );
    final ResumeGateRow after = row();
    expect(
      (after.reasonCode, after.reasonLabel, after.level),
      (ResumeItemReasonCodes.humanReduced, '직접 줄여서 진입을 골랐습니다', UiLevel.info),
    );
    expect(after.actions, isEmpty);
    // 같은 행 두 번 = 이미 결정(재개 실행기 위임과 같은 코드).
    expect(
      await s.apply(
        workId: 'PW-AAA-SEAS-IN',
        choice: SeasonalWindowChoice.skip,
        decisionId: 'SEA-2',
        today: _today,
      ),
      SeasonalChoiceCodes.notPending,
    );
    expect(
      await job().applySeasonalChoice(
        workId: 'PW-AAA-SEAS-IN',
        choice: SeasonalWindowChoice.skip,
        decisionId: 'SEA-3',
        today: _today,
      ),
      SeasonalChoiceCodes.notPending,
    );
  });

  test(
    '🔴 625 ⓓ — 계절 선택의 모드 = 원장에 마지막으로 적힌 회차(폰 시계가 앞서 있던 때의 평상 회차가 가리지 않는다)',
    () async {
      clockAt = DateTime.utc(2027, 3, 2);
      SqliteResumeStore(db, clock: _Clock()).recordRun(
        today: const TradeDate('2027-03-02'),
        counts: const ResumeCounts(
          executed: 0,
          expired: 0,
          superseded: 0,
          blocked: 0,
          unrecoverable: 0,
        ),
        headline: 'h',
        body: (String id) {},
      );
      clockAt = null;
      await lastSuccess('2026-10-23'); // 갭 14 = 안전 정지
      seasonalPlan('AAA-SEAS-IN', 'BUY');
      expect((await job().run(_today)).mode, ResumeMode.recoveryFull);
      expect(
        await job().applySeasonalChoice(
          workId: 'PW-AAA-SEAS-IN',
          choice: SeasonalWindowChoice.reduced,
          decisionId: 'SEA-1',
          today: _today,
        ),
        ResumeReasonCodes.safetyStop,
      );
    },
  );

  test('🆕 E14d2b 실행 기록이 없어도(기준 없음) 플래그만으로 연 회차 = R5 건너뜀 · 끝까지', () async {
    db.execute(
      "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RESUME_INCOMPLETE', 'x', 'y')",
    );
    final ResumeJobReport r = await job().run(_today);
    expect((r.gapTradingDays, r.counts!.unrecoverable), (0, 0));
    expect(run1()['phase'], 'R8');
    expect(db.select('SELECT * FROM data_gap'), isEmpty);
  });

  test(
    '🆕 E14d2b 계절 선택 — 마지막 회차 FULL = 축소 · 그대로 거부(안전 정지) · 건너뛰기는 받음',
    () async {
      await lastSuccess('2026-10-23'); // 갭 > 10 = RECOVERY_FULL
      await job().run(_today);
      expect(run1()['mode'], 'RECOVERY_FULL');
      seasonalPlan('AAA-SEAS-IN', 'BUY');
      final ResumeJob j = job();
      expect(
        await j.applySeasonalChoice(
          workId: 'PW-AAA-SEAS-IN',
          choice: SeasonalWindowChoice.asIs,
          decisionId: 'D-H1',
          today: _today,
        ),
        ResumeReasonCodes.safetyStop,
      );
      expect(
        db.select("SELECT * FROM decision_log WHERE decision_id = 'D-H1'"),
        isEmpty,
      );
      expect(
        await j.applySeasonalChoice(
          workId: 'PW-AAA-SEAS-IN',
          choice: SeasonalWindowChoice.skip,
          decisionId: 'D-H2',
          today: _today,
        ),
        isNull,
      );
    },
  );

  group('🆕 E14e1 리포트 항목 저장 · 읽기 창구(R78)', () {
    test('열린 회차만 = null · 끝난 회차 둘 = 늦은 쪽 · 같은 항목 두 번 = 처음 그대로', () async {
      final SqliteResumeStore st = SqliteResumeStore(db, clock: _Clock());
      final ResumeRunRow open = st.startRun(
        today: _today,
        gapTradingDays: 1,
        mode: ResumeMode.normal,
      );
      expect(SqliteResumeRepository(db).latest(), isNull);
      ResumeItem it(String line) => ResumeItem(
        workId: 'PW-X',
        oneLine: line,
        plannedLine: 'p',
        reevaluatedLine: 'r',
        verdictCode: 'EXPIRED',
        verdictLabel: '만료',
      );
      st.writeItem(
        open.resumeRunId,
        seq: 0,
        item: it('첫'),
        reasonCode: 'DUE_PASSED',
      );
      st.writeItem(open.resumeRunId, seq: 5, item: it('둘'), reasonCode: 'X');
      final Row row = db.select('SELECT * FROM resume_item').single;
      expect(
        (row['one_line'], row['seq'], row['reason_code']),
        ('첫', 0, 'DUE_PASSED'),
      );
      db.execute('DELETE FROM resume_run');
      db.execute('DELETE FROM resume_item');
      await job().run(_today);
      db.execute(
        "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RESUME_INCOMPLETE', 'x', 'y') "
        'ON CONFLICT (flag_id) DO UPDATE SET cleared_at = NULL',
      );
      final ResumeJobReport second = await job().run(_today);
      expect(second.resumeRunId, 'RR-2026-11-13-2');
      expect(
        SqliteResumeRepository(db).latest()!.resumeRunId,
        'RR-2026-11-13-2',
      );
    });

    test('R6 항목 = resume_item(차례 · 사유) · 리포트 = 끝난 회차를 그대로 · 공백 라벨', () async {
      await lastSuccess('2026-11-06'); // 갭 4 = CONSERVATIVE
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      seasonalPlan('ZZZ-SEAS-OUT', 'SELL');
      final ResumeJobReport r = await job().run(_today);
      final List<Row> rows = db.select(
        'SELECT * FROM resume_item ORDER BY seq',
      );
      expect(
        rows
            .map((Row x) => (x['seq'], x['work_id'], x['reason_code']))
            .toList(),
        <(Object?, Object?, Object?)>[
          (0, 'PW-ZZZ-SEAS-OUT', 'REEVALUATED'),
          (1, 'PW-MONTH-END-2026-10-30', 'CONSERVATIVE_DEFER'),
        ],
      );
      // 같은 회차 접두의 복구 가능 공백은 리포트에 안 실린다.
      db.execute(
        "INSERT INTO data_gap VALUES (?, 'prices', '2026-11-09', '2026-11-09', 1, 'MISSING_ROW', 'x')",
        <Object?>['GAP-${r.resumeRunId}-prices'],
      );
      final ResumeReport rep = SqliteResumeRepository(db).latest()!;
      expect(rep.resumeRunId, r.resumeRunId);
      expect(rep.items, r.items);
      expect(rep.counts, r.counts);
      expect(rep.headline, r.headline);
      expect(
        (rep.mode, rep.gapTradingDays, rep.phase, rep.modeLabel),
        (ResumeMode.conservative, 4, ResumePhase.r8, '4거래일 미실행: 보수'),
      );
      expect(rep.finishedAt, isNotNull);
      final DataGapRow g = rep.unrecoverableGaps.single;
      expect(
        (g.dataset, g.recoverable, g.reasonCode, g.label),
        (
          'equity_snapshot',
          false,
          'RESUME_GAP',
          '11월 9일~11월 12일 평가액 기록 없음: 복구할 수 없음',
        ),
      );
    });

    test('회차 없음 = null · 열린 회차는 건너뛰고 앞의 끝난 회차 · 재판정 실패도 항목', () async {
      final SqliteResumeRepository repo = SqliteResumeRepository(db);
      expect(repo.latest(), isNull);
      await lastSuccess('2026-11-11');
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      reeval.throwingFor.add('PW-MONTH-END-2026-10-30');
      final ResumeJobReport done = await job().run(_today);
      expect(
        db.select('SELECT reason_code FROM resume_item').single['reason_code'],
        'REEVALUATION_FAILED',
      );
      SqliteResumeStore(
        db,
        clock: _Clock(),
      ).startRun(today: _today, gapTradingDays: 1, mode: ResumeMode.normal);
      expect(repo.latest()!.resumeRunId, done.resumeRunId);
      expect(
        await repo.watchLatest().first,
        isA<ResumeReport>().having(
          (ResumeReport x) => x.resumeRunId,
          'id',
          done.resumeRunId,
        ),
      );
    });

    test('계획 목록 = planned_work → 요약(상태 라벨 · 행 판 · epoch 0 · 원문 없음)', () async {
      monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
      seasonalPlan('AAA-SEAS-IN', 'BUY');
      SqlitePlannedWorkStore(db, carry: ledger, clock: _Clock()).transition(
        'PW-AAA-SEAS-IN',
        PlannedWorkState.blocked,
        today: _today,
        verdictCode: VerdictCodes.blocked,
      );
      final List<PlannedWorkSummary> l = SqliteResumeRepository(db)
          .plannedWork();
      expect(
        l
            .map(
              (PlannedWorkSummary x) =>
                  (x.workId, x.stateLabel, x.rowVersion, x.leaseEpoch),
            )
            .toList(),
        <(String, String, int, int)>[
          ('PW-AAA-SEAS-IN', '차단', 1, 0),
          ('PW-MONTH-END-2026-10-30', '예정', 0, 0),
        ],
      );
      expect(l.last.oneLine, '10월말 정기 리밸런싱');
      expect(l.last.digest, hasLength(12));
      expect(l.last.dueBy, const TradeDate('2026-11-27'));
      expect(
        (await SqliteResumeRepository(db).watchPlannedWork().first).length,
        2,
      );
    });
  });

  group('🆕 E14e2 홈 한 줄 · recovery · 미러 행(R79)', () {
    SqliteResumeStatus status() => SqliteResumeStatus(db, kr: _kr);

    test(
      '홈 한 줄 — 실행 기록 없음 = null · D+n · 대기 = PLANNED · BLOCKED 만 · 링크',
      () async {
        expect(status().resumeLine(_today), isNull);
        await lastSuccess('2026-11-12');
        expect(
          status().resumeLine(_today),
          const LinkAction(
            label: '마지막으로 정상 작동한 날부터 0거래일 지남 · 대기 작업 없음',
            deepLink: AppRoutes.x2ResumeReport,
          ),
        );
        monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
        seasonalPlan('AAA-SEAS-IN', 'BUY');
        seasonalPlan('BBB-SEAS-IN', 'BUY');
        final SqlitePlannedWorkStore pw = SqlitePlannedWorkStore(
          db,
          carry: ledger,
          clock: _Clock(),
        );
        pw.transition(
          'PW-AAA-SEAS-IN',
          PlannedWorkState.blocked,
          today: _today,
          verdictCode: VerdictCodes.blocked,
        );
        pw.transition(
          'PW-BBB-SEAS-IN',
          PlannedWorkState.superseded,
          today: _today,
          verdictCode: VerdictCodes.superseded,
        );
        await lastSuccess('2026-11-06');
        expect(
          status().resumeLine(_today)!.label,
          '마지막으로 정상 작동한 날부터 0거래일 지남 · 대기 작업 2건',
        );
        db.execute("DELETE FROM job_run WHERE session_day = '2026-11-12'");
        expect(
          status().resumeLine(_today)!.label,
          '마지막으로 정상 작동한 날부터 4거래일 지남 · 대기 작업 2건',
        );
      },
    );

    test('recovery — 플래그 ∧ 최근 회차 DRY · FULL 만', () async {
      expect(status().recoveryActive(), isFalse);
      db.execute(
        "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RESUME_INCOMPLETE', 'x', 'y')",
      );
      expect(status().recoveryActive(), isFalse);
      await lastSuccess('2026-10-30'); // 갭 9 = DRY(플래그 유지)
      await job().run(_today);
      expect(status().recoveryActive(), isTrue);
      // 🔵 625 ⓓ — 최근 = 마지막에 적힌 회차(적힌 시각이 더 일러도 · 시계가 앞서 있다 바로잡힌 폰).
      db.execute(
        'INSERT INTO resume_run (resume_run_id, started_at, finished_at, gap_trading_days, mode, phase, counts, headline) '
        "VALUES ('RR-2026-11-13-9', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', 0, 'NORMAL', 'R8', '{}', 'h')",
      );
      expect(status().recoveryActive(), isFalse);
      db.execute("UPDATE resume_run SET mode = 'RECOVERY_FULL'");
      expect(status().recoveryActive(), isTrue);
      db.execute("UPDATE resume_run SET mode = 'CONSERVATIVE'");
      expect(status().recoveryActive(), isFalse);
      db.execute("UPDATE resume_run SET mode = 'RECOVERY_DRY'");
      db.execute(
        "UPDATE trading_block SET cleared_at = 'x' WHERE flag_id = 'RESUME_INCOMPLETE'",
      );
      expect(status().recoveryActive(), isFalse);
    });

    test(
      '🔴 미러 행 — 칸 정확히(원문 0) · 모드 · epoch · 원격 epoch 이 더 높으면 0행 · 같으면 행',
      () async {
        await lastSuccess('2026-11-11');
        monthlyPlan('MONTH-END-2026-10-30', '2026-11-27');
        await job().run(_today);
        final ResumeMirrorPayload p = status().mirrorPayload(
          mode: RunMode.simInternal,
          leaseEpoch: 3,
          remoteEpoch: 3,
        );
        expect(p.plannedWork, hasLength(1));
        expect(p.plannedWork.single.keys.toSet(), <String>{
          'work_id',
          'mode',
          'digest',
          'one_line',
          'due_by',
          'state',
          'row_version',
          'lease_epoch',
        });
        expect(
          (
            p.plannedWork.single['work_id'],
            p.plannedWork.single['mode'],
            p.plannedWork.single['state'],
            p.plannedWork.single['row_version'],
            p.plannedWork.single['lease_epoch'],
            p.plannedWork.single['due_by'],
          ),
          (
            'PW-MONTH-END-2026-10-30',
            'SIM_INTERNAL',
            'REEVALUATED',
            1,
            3,
            '2026-11-27',
          ),
        );
        final Row pw = db
            .select('SELECT digest, one_line FROM planned_work')
            .first;
        expect(
          (p.plannedWork.single['digest'], p.plannedWork.single['one_line']),
          (pw['digest'], pw['one_line']),
        );
        expect(p.resumeRuns.single.keys.toSet(), <String>{
          'resume_run_id',
          'gap_trading_days',
          'mode',
          'resume_mode', // 🆕 미결 244 ⓐ(R271 O2) — NOT NULL(K62) · 로컬 재개 모드
          'phase',
          'headline',
        });
        expect(
          (
            p.resumeRuns.single['resume_run_id'],
            p.resumeRuns.single['gap_trading_days'],
            p.resumeRuns.single['mode'],
            p.resumeRuns.single['resume_mode'],
            p.resumeRuns.single['phase'],
          ),
          (
            'RR-2026-11-13-1',
            1,
            'SIM_INTERNAL',
            db.select('SELECT mode FROM resume_run').first['mode'],
            'R8',
          ),
        );
        expect(
          ResumeMode.values.map((ResumeMode m) => m.wire),
          contains(p.resumeRuns.single['resume_mode']),
        );
        expect(
          p.resumeRuns.single['headline'],
          db.select('SELECT headline FROM resume_run').first['headline'],
        );
        expect(
          status()
              .mirrorPayload(
                mode: RunMode.live,
                leaseEpoch: 0,
                remoteEpoch: null,
              )
              .plannedWork
              .single['mode'],
          'LIVE',
        );
        final ResumeMirrorPayload low = status().mirrorPayload(
          mode: RunMode.simInternal,
          leaseEpoch: 2,
          remoteEpoch: 3,
        );
        expect(low.plannedWork, isEmpty);
        expect(low.resumeRuns, isEmpty);
      },
    );
  });

  test('⑫ 원장 읽기 — UNKNOWN 전체 · RESERVED/SUBMITTING 잔류', () {
    void intent(String id, String status) => db.execute(
      'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
      "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
      "'2026-11-11', 'KR', 'main', ?, ?, 'S1', 'BUY', 'LIMIT', 1, ?, 'c', 'x', ?)",
      <Object?>[
        id,
        'k$id',
        P0sStrategyIds.deposit,
        'D$id@2026-11-11',
        status,
        runMode.wire,
      ],
    );
    expect((ledger.unknownCount(), ledger.residualCount()), (0, 0));
    intent('a', 'UNKNOWN');
    intent('b', 'RESERVED');
    intent('c', 'SUBMITTING');
    intent('d', 'SUBMITTED');
    intent('e', 'UNKNOWN');
    expect((ledger.unknownCount(), ledger.residualCount()), (2, 2));
  });
}

/// 체결 조회의 첫 [hiddenReads] 번은 빈 답이고 그 뒤에 행이 나온다.
class _LateRows extends FakeOrderBroker {
  _LateRows(FakeOrderBroker of, {required this.hiddenReads})
    : super(fills: of.fills) {
    holdings.addAll(of.holdings);
  }

  final int hiddenReads;

  @override
  Future<List<DailyFillRow>> dailyFills(TradeDate orderDate) async {
    final List<DailyFillRow> rows = await super.dailyFills(orderDate);
    return fillReads <= hiddenReads ? const <DailyFillRow>[] : rows;
  }
}
