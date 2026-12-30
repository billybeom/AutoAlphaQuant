// 🆕 R446(01 §8 미결 579 · 13 §8 R431 OD3 · OD4) — 오래 쉰 뒤의 안전 정지는 사람이 확인해야 풀린다.
//
// 🔵 잡는 것: ① 이튿날 저절로 풀리지 않는다 · 묵은 월말 계획을 다시 세우지 않는다 ② 사람이 확인하면 다음 회차가 보수로 잇고 푼다
//    ③ 확인은 그 정지에만 — 다시 오래 쉬면 다시 묻는다 ④ 확인 거부(안전 정지 아님 · 이미 확인 · 대사 불일치 · 결과 모르는 주문 ·
//    처리 중 주문 = 쓰기 0) ⑤ 확인 = 저널 한 행뿐(차단 표시는 회차가 내린다) ⑥ 관찰은 하루 뒤 보수 ⑦ 끊긴 회차 = 날이 바뀌면 다시 잰다
//    ⑧ 확인 뒤 · 정지 동안 지나간 월말 계획을 «놓친 계획»으로 세우지 않는다 ⑨ 화면 원천 — 할 일 문단 · 단추
//    ⑩ 회차의 차례 = 원장에 적힌 차례(폰 시계가 한때 앞서 있었어도 — 미결 625 ⓓ)
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

/// 한국 [day] 09:00.
DateTime _at(TradeDate day) => DateTime.parse('${day.yyyyMmDd}T00:00:00Z');

class _Clock implements Clock {
  DateTime at = DateTime.utc(2026, 11, 13);
  @override
  DateTime nowUtc() => at;
}

void main() {
  const TradeDate day0 = TradeDate('2026-11-13'); // 켠 날(금)
  final TradeDate day1 = _kr.nextSession(day0);
  final TradeDate day2 = _kr.nextSession(day1);
  const String plan = 'PW-MONTH-END-2026-10-30';

  late Directory dir;
  late Database db;
  late _Clock clock;
  late SqliteOrderLedger ledger;
  late FakeResumeReevaluator reeval;
  late RunMode runMode;

  void open(RunMode m) {
    runMode = m;
    db = openLocalLedger(dir.path, m, clock: () => _at(day0));
    ledger = SqliteOrderLedger(db, mode: m, clock: clock, kr: _kr);
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_stop_');
    clock = _Clock();
    reeval = FakeResumeReevaluator();
    open(RunMode.simInternal);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  Future<ResumeJobReport> go(
    TradeDate today, {
    int? backupGapDays,
    OperatingMode op = OperatingMode.autoTrade,
    Future<Set<String>> Function(TradeDate monthEnd, TradeDate today)? missed,
  }) {
    clock.at = _at(today);
    return ResumeJob(
      db,
      runMode: runMode,
      operatingMode: op,
      kr: _kr,
      clock: clock,
      ledger: ledger,
      brokers: const <String, AccountBroker>{},
      accountByStrategy: const <String, String>{},
      fillCosts: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
      lease: FakeLeaseGate(),
      reevaluator: reeval,
      ladder: ResumeLadder.defaults,
      backupGapDays: backupGapDays,
      planMissedMonthEnd: missed,
      recheckDelay: Duration.zero,
      sleep: (Duration d) async {},
    ).run(today);
  }

  // 그날 저녁 평가가 성공했다(공백을 세는 기준).
  Future<void> evening(TradeDate day) => SqliteJobRunLog(db).record(
    JobRunEntry(
      rid: 'rid-${day.yyyyMmDd}',
      checkName: '${runMode.isSim ? 'sim' : 'live'}-auto-equity_snapshot',
      sessionDay: day,
      startedAtUtc: _at(day).add(const Duration(hours: 11)),
      finishedAtUtc: _at(day).add(const Duration(hours: 11)),
      status: JobRunStatus.success,
    ),
  );

  // [today] 에 켰더니 거래일 [n] 일을 쉬었다.
  Future<void> offFor(int n, TradeDate today) =>
      evening(_kr.nthSessionBefore(today, n + 1));

  void monthlyPlan({
    String decision = 'MONTH-END-2026-10-30',
    String due = '2026-12-30',
  }) {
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

  Future<String?> confirm(TradeDate today, {String id = 'RSM-1'}) async {
    clock.at = _at(today).add(const Duration(minutes: 5));
    return SqliteResumeRelease(
      db,
      runMode: runMode,
      clock: clock,
    ).confirm(decisionId: id, today: today);
  }

  bool flag() => SqliteResumeStore(db, clock: clock).flagActive();
  String planState() =>
      db.select('SELECT state FROM planned_work WHERE work_id = ?', <Object?>[
            plan,
          ]).single['state']
          as String;
  int journals() =>
      db
              .select(
                "SELECT COUNT(*) AS n FROM decision_journal WHERE kind = 'RESUME_RELEASE'",
              )
              .single['n']!
          as int;

  void unknownOrder(String status) => db.execute(
    'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
    "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('u1', 'ku1', ?, "
    "?, 'KR', 'main', ?, 'X@u1', 'S1', 'BUY', 'LIMIT', 1, ?, 'c', 'x', 'LIVE')",
    <Object?>[
      _at(day0).toIso8601String(),
      day0.yyyyMmDd,
      P0sStrategyIds.deposit,
      status,
    ],
  );

  void reconFlag({required bool on}) => db.execute(
    on
        ? "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RECON_MISMATCH', 'x', 'y')"
        : "UPDATE trading_block SET cleared_at = 'z', cleared_by = 'human' WHERE flag_id = 'RECON_MISMATCH'",
  );

  group('🔴 안전 정지는 날이 바뀌어도 저절로 풀리지 않는다', () {
    test('14거래일 쉼 → 이튿날 · 사흘째도 멈춤 · 묵은 월말 계획 = 다시 계산 0 · 쉰 날 수 그대로', () async {
      await offFor(14, day0);
      monthlyPlan();
      final ResumeJobReport first = await go(day0);
      expect((first.mode, first.gapTradingDays), (ResumeMode.recoveryFull, 14));
      await evening(day0);
      for (final TradeDate d in <TradeDate>[day1, day2]) {
        final ResumeJobReport r = await go(d);
        expect(
          (r.mode, r.gapTradingDays, r.haltReason, r.flagReleased),
          (ResumeMode.recoveryFull, 14, ResumeReasonCodes.safetyStop, false),
          reason: d.yyyyMmDd,
        );
        expect(r.headline, startsWith('14거래일 미실행'));
        expect(r.alerts, contains(kResumeTradingHaltedAlertCode));
        await evening(d);
      }
      expect((flag(), planState()), (true, 'BLOCKED'));
      expect(reeval.calls, isEmpty);
    });

    test('오래된 백업으로 되살린 정지도 같다', () async {
      await offFor(0, day0);
      monthlyPlan();
      db.execute(
        "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RESUME_INCOMPLETE', 'x', 'y')",
      );
      expect((await go(day0, backupGapDays: 7)).mode, ResumeMode.recoveryFull);
      await evening(day0);
      expect((await go(day1, backupGapDays: 7)).mode, ResumeMode.recoveryFull);
      expect(flag(), isTrue);
    });
  });

  group('사람이 확인하면 다음 회차가 보수로 잇고 푼다', () {
    test(
      '🔴 이튿날 확인 → 멈춤 풀림 · 묵은 월말 계획 = 다음 정기 회차로(재판정 0) · 그달 주문이 없음을 말한다',
      () async {
        await offFor(14, day0);
        monthlyPlan();
        await go(day0);
        await evening(day0);
        expect(await confirm(day1), isNull);
        expect(flag(), isTrue, reason: '확인만으로 차단을 내리지 않는다');
        final ResumeJobReport r = await go(day1);
        expect(
          (r.mode, r.haltReason, r.flagReleased),
          (ResumeMode.conservative, null, true),
        );
        expect((flag(), planState()), (false, 'SUPERSEDED'));
        expect(reeval.calls, isEmpty);
        expect(r.alerts, contains(AlertCodes.plannedOrdersMissed));
        // 풀린 뒤 = 평소대로(회차 0).
        await evening(day1);
        expect((await go(day2)).resumeRunId, isNull);
      },
    );

    test(
      '🔴 오래된 백업의 정지 — 확인 뒤 백업 축이 빠지면(원천 = 복구 저널) 풀린다 · 남아 있으면 풀리지 않는다',
      () async {
        db.execute(
          "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RESUME_INCOMPLETE', 'x', 'y')",
        );
        await offFor(0, day0);
        await go(day0, backupGapDays: 7);
        expect(await confirm(day0), isNull);
        // 확인보다 뒤에 다시 복구했다 = 새 정지.
        final ResumeJobReport again = await go(day0, backupGapDays: 7);
        expect((again.mode, flag()), (ResumeMode.recoveryFull, true));
        expect(await confirm(day0, id: 'RSM-2'), isNull);
        final ResumeJobReport r = await go(day0);
        expect((r.mode, flag()), (ResumeMode.conservative, false));
      },
    );

    test('같은 날 확인 → 그날 다음 회차가 푼다(오늘 잰 공백은 아직 14 다)', () async {
      await offFor(14, day0);
      monthlyPlan();
      await go(day0);
      expect(await confirm(day0), isNull);
      final ResumeJobReport r = await go(day0);
      expect(
        (r.mode, r.gapTradingDays, r.flagReleased),
        (ResumeMode.conservative, 14, true),
      );
      expect(planState(), 'SUPERSEDED');
    });

    test('🔴 확인해서 풀린 그날의 나머지 회차가 다시 멈추지 않는다(그날 평가는 20:30 에야 돈다)', () async {
      await offFor(14, day0);
      await go(day0); // 07:00
      expect(await confirm(day0), isNull);
      expect((await go(day0)).flagReleased, isTrue); // 09:10
      for (int i = 0; i < 2; i++) {
        final ResumeJobReport r = await go(day0); // 09:30 · 15:45
        expect((r.resumeRunId, flag()), (null, false));
      }
      await evening(day0);
      expect((await go(day1)).resumeRunId, isNull);
    });

    test('🔴 확인한 날 저녁 평가가 실패했으면 그날도 쉰 날로 센다 · 확인은 남는다 · 빈 날을 적는다', () async {
      await offFor(14, day0);
      await go(day0);
      expect(await confirm(day0), isNull);
      expect((await go(day0)).flagReleased, isTrue);
      // 이튿날 = 하루 쉰 것과 같다(다시 멈추지 않는다 · 평가가 빠진 날은 남긴다).
      final ResumeJobReport next = await go(day1);
      expect(
        (next.mode, next.gapTradingDays, next.flagReleased),
        (ResumeMode.normal, 1, true),
      );
      expect(
        db.select('SELECT MAX(to_date) AS d FROM data_gap').single['d'],
        day0.yyyyMmDd,
      );
      expect((await go(day2)).gapTradingDays, 2);
    });

    for (final bool ranAfter in <bool>[true, false]) {
      test(
        '🔴 확인한 날부터 10거래일을 넘겨 꺼졌으면 다시 묻는다(확인 뒤 회차 ${ranAfter ? '돌았음' : '못 돌았음'})',
        () async {
          await offFor(14, day0);
          await go(day0);
          expect(await confirm(day0), isNull);
          if (ranAfter) expect((await go(day0)).flagReleased, isTrue);
          final ResumeJobReport again = await go(_kr.nthSessionAfter(day0, 11));
          expect(
            (again.mode, again.flagReleased),
            (ResumeMode.recoveryFull, false),
          );
          expect(
            SqliteResumeRelease(
              db,
              runMode: runMode,
              clock: clock,
            ).rejectCode(),
            isNull,
            reason: '옛 확인으로 넘어가지 않는다',
          );
        },
      );
    }

    test('쉬는 날(토)에 확인했으면 월요일 = 공백 0', () async {
      await offFor(14, day0);
      await go(day0);
      expect(await confirm(const TradeDate('2026-11-14')), isNull);
      expect((await go(day1)).flagReleased, isTrue);
      expect(((await go(day1)).resumeRunId, flag()), (null, false));
    });

    test('🔴 확인한 뒤 회차가 돌기 전에 또 오래 꺼졌으면 다시 안전 정지 · 다시 묻는다', () async {
      await offFor(14, day0);
      await go(day0);
      expect(await confirm(day0), isNull);
      final TradeDate later = _kr.nthSessionAfter(day0, 12);
      expect((await go(later)).mode, ResumeMode.recoveryFull);
      await evening(later);
      expect((await go(_kr.nextSession(later))).mode, ResumeMode.recoveryFull);
      expect(await confirm(_kr.nextSession(later), id: 'RSM-2'), isNull);
      expect((await go(_kr.nextSession(later))).flagReleased, isTrue);
    });

    test('🔴 확인한 뒤 대사 불일치가 생겼으면 풀지 않는다 · 풀린 날에도 보수(묵은 계획 재판정 0)', () async {
      db.close();
      open(RunMode.live);
      await offFor(14, day0);
      monthlyPlan();
      await go(day0);
      await evening(day0);
      expect(await confirm(day1), isNull);
      reconFlag(on: true);
      final ResumeJobReport held = await go(day1);
      expect(
        (held.mode, held.haltReason, held.flagReleased),
        (ResumeMode.conservative, ResumeReasonCodes.reconMismatch, false),
      );
      await evening(day1);
      reconFlag(on: false);
      final ResumeJobReport r = await go(day2);
      expect((r.mode, r.flagReleased), (ResumeMode.conservative, true));
      expect(planState(), 'SUPERSEDED');
      expect(reeval.calls, isEmpty);
    });
  });

  group('확인 = 저널 한 행 · 거부 = 쓰기 0', () {
    test('저널 — 종류 · 회차 · 쉰 날 수 · 이탈 아님 · 두 번째 = 이미 확인', () async {
      await offFor(14, day0);
      final ResumeJobReport first = await go(day0);
      expect(await confirm(day0), isNull);
      final Row j = db.select('SELECT * FROM decision_journal').single;
      expect(
        (j['journal_id'], j['kind'], j['trade_date'], j['is_deviation']),
        ('RSM-1', DecisionJournalKinds.resumeRelease, day0.yyyyMmDd, 0),
      );
      expect(jsonDecode(j['action_taken'] as String), <String, Object?>{
        'resume_run_id': first.resumeRunId,
        'released': true,
      });
      expect(jsonDecode(j['signal_value'] as String), <String, Object?>{
        'mode': 'RECOVERY_FULL',
        'gap_trading_days': 14,
      });
      expect(
        await confirm(day0, id: 'RSM-2'),
        ResumeReleaseResultCodes.already,
      );
      expect(journals(), 1);
      // 🔴 확인 행이 SAF-408(일지 빠짐 차단)을 세우지 않는다.
      await ledger.journalMissing();
      expect(
        await ledger.activeBlockFlags(),
        isNot(contains(FlagIds.journalMissing)),
      );
    });

    test('안전 정지가 아니면 = 거부(회차 0 · 관찰 · 이미 풀림 · 회차가 아직 도는 중)', () async {
      expect(await confirm(day0), ResumeReleaseResultCodes.notStopped);
      await offFor(9, day0);
      await go(day0);
      expect(await confirm(day0), ResumeReleaseResultCodes.notStopped);
      await evening(day0);
      await go(day1);
      expect(flag(), isFalse);
      expect(await confirm(day1), ResumeReleaseResultCodes.notStopped);
      clock.at = _at(day2);
      SqliteResumeStore(db, clock: clock).startRun(
        today: day2,
        gapTradingDays: 14,
        mode: ResumeMode.recoveryFull,
      );
      expect(await confirm(day2), ResumeReleaseResultCodes.notStopped);
      expect(journals(), 0);
    });

    test('🔴 대사 불일치 · 결과 모르는 주문 · 처리 중 주문이 남아 있으면 확인을 받지 않는다', () async {
      db.close();
      open(RunMode.live);
      await offFor(14, day0);
      await go(day0);
      reconFlag(on: true);
      expect(await confirm(day0), ResumeItemReasonCodes.reconMismatch);
      reconFlag(on: false);
      unknownOrder('UNKNOWN');
      expect(await confirm(day0), ResumeItemReasonCodes.unknownOrders);
      db.execute("UPDATE order_intents SET status = 'SUBMITTING'");
      expect(await confirm(day0), ResumeItemReasonCodes.residualOrders);
      expect(journals(), 0);
      db.execute("UPDATE order_intents SET status = 'SKIPPED'");
      expect(await confirm(day0), isNull);
    });

    test('빈 결정 번호 = 오류(구현이 짓는다)', () async {
      await offFor(14, day0);
      await go(day0);
      await expectLater(confirm(day0, id: ' '), throwsArgumentError);
    });
  });

  group('관찰(6 ~ 10거래일)은 하루 뒤 보수로 잇는다', () {
    test('🔴 이튿날 = 보수(평상이 아니다) · 묵은 월말 계획을 다시 계산하지 않는다', () async {
      await offFor(9, day0);
      monthlyPlan();
      expect((await go(day0)).mode, ResumeMode.recoveryDry);
      await evening(day0);
      final ResumeJobReport r = await go(day1);
      expect(
        (r.mode, r.gapTradingDays, r.flagReleased),
        (ResumeMode.conservative, 9, true),
      );
      expect(planState(), 'SUPERSEDED');
      expect(reeval.calls, isEmpty);
    });

    test('그날 저녁 평가가 끝난 뒤의 회차도 아직 관찰이다', () async {
      await offFor(9, day0);
      await go(day0);
      await evening(day0);
      expect((await go(day0)).mode, ResumeMode.recoveryDry);
      expect(flag(), isTrue);
    });
  });

  group('끊긴 회차 — 날이 바뀌었으면 공백을 다시 잰다(B5)', () {
    ResumeRunRow crashed(ResumeMode mode, int gap, ResumePhase phase) {
      clock.at = _at(day0);
      final SqliteResumeStore s = SqliteResumeStore(db, clock: clock);
      final ResumeRunRow r = s.startRun(
        today: day0,
        gapTradingDays: gap,
        mode: mode,
      );
      s.commitPhase(r.resumeRunId, phase);
      return r;
    }

    // 그 자리에서 앱이 죽는다(쓰기가 실패한다) · 다시 켠다.
    void dieAt(String when) => db.execute(
      "CREATE TEMP TRIGGER die $when BEGIN SELECT RAISE(ABORT, 'die'); END",
    );
    void revive() => db.execute('DROP TRIGGER die');

    void dataGap(String runId) => db.execute(
      'INSERT INTO data_gap (gap_id, dataset, from_date, to_date, recoverable, reason_code, detected_at) '
      "VALUES (?, 'equity_snapshot', '2026-11-09', '2026-11-12', 0, ?, 'x')",
      <Object?>[
        ResumeJob.unrecoverableGapIdOf(runId),
        GapReasonCodes.resumeGap,
      ],
    );

    // 그 회차가 월말 계획을 다음 정기 회차로 넘겨 둔 상태.
    void deferPlan(SqliteResumeStore s, String runId) {
      s.writeItem(
        runId,
        seq: 0,
        item: const ResumeItem(
          workId: plan,
          oneLine: '10월말 정기 리밸런싱',
          plannedLine: '-',
          reevaluatedLine: '-',
          verdictCode: VerdictCodes.superseded,
          verdictLabel: '-',
        ),
        reasonCode: ResumeItemReasonCodes.conservativeDefer,
      );
      db.execute(
        "UPDATE planned_work SET state = 'SUPERSEDED' WHERE work_id = ?",
        <Object?>[plan],
      );
    }

    test('🔴 하루 쉰 회차가 끊긴 채 14거래일 꺼졌으면 = 안전 정지(옛 평상으로 잇지 않는다)', () async {
      await offFor(1, day0);
      monthlyPlan();
      final ResumeRunRow old = crashed(ResumeMode.normal, 1, ResumePhase.r5);
      final TradeDate later = _kr.nthSessionAfter(day0, 13);
      final ResumeJobReport r = await go(later);
      expect(r.resumeRunId, isNot(old.resumeRunId));
      expect(
        (r.mode, r.continued, r.flagReleased),
        (ResumeMode.recoveryFull, false, false),
      );
      expect(planState(), 'BLOCKED');
      expect(reeval.calls, isEmpty);
      final Row o = db.select(
        'SELECT * FROM resume_run WHERE resume_run_id = ?',
        <Object?>[old.resumeRunId],
      ).single;
      expect((o['phase'], o['finished_at'] != null), ('R5', true));
      expect(o['headline'], resumeInterruptedHeadline);
      // 리포트 = 새 회차(끊긴 회차가 앞에 서지 않는다).
      expect(SqliteResumeRepository(db).latest()!.resumeRunId, r.resumeRunId);
    });

    test('관찰하다 끊긴 날은 관찰한 하루로 치지 않는다', () async {
      await offFor(9, day0);
      crashed(ResumeMode.recoveryDry, 9, ResumePhase.r2);
      await evening(day0);
      expect((await go(day1)).mode, ResumeMode.recoveryDry);
      await evening(day1);
      expect((await go(day2)).mode, ResumeMode.conservative);
    });

    test('🔴 안전 정지가 끊겼으면 이튿날도 안전 정지', () async {
      await offFor(14, day0);
      crashed(ResumeMode.recoveryFull, 14, ResumePhase.r3);
      await evening(day0);
      expect((await go(day1)).mode, ResumeMode.recoveryFull);
      expect(flag(), isTrue);
    });

    test('🔴 월말 계획을 다음 회차로 넘기고 알리기 전에 끊겼으면 = 새 회차가 «그달 주문이 없다»를 말한다', () async {
      await offFor(4, day0);
      monthlyPlan();
      final ResumeRunRow old = crashed(
        ResumeMode.conservative,
        4,
        ResumePhase.r4,
      );
      deferPlan(SqliteResumeStore(db, clock: clock), old.resumeRunId);
      await evening(day0);
      final ResumeJobReport r = await go(day1);
      expect(r.resumeRunId, isNot(old.resumeRunId));
      expect(r.alerts, contains(AlertCodes.plannedOrdersMissed));
    });

    for (final ResumePhase cutAt in <ResumePhase>[
      ResumePhase.r6, // 표시를 내리고 단계를 적기 전
      ResumePhase.r7,
    ]) {
      test(
        '🔴 할 일을 다 마치고 적기 직전(${cutAt.wire})에 끊긴 회차 = 제 말로 닫고 제 알림을 낸다(다시 점검했다고 하지 않는다)',
        () async {
          await offFor(4, day0);
          monthlyPlan();
          final ResumeRunRow old = crashed(ResumeMode.conservative, 4, cutAt);
          final SqliteResumeStore s = SqliteResumeStore(db, clock: clock);
          deferPlan(s, old.resumeRunId);
          s.clearFlag();
          await evening(day0);
          final ResumeJobReport r = await go(day1);
          expect((r.resumeRunId, flag()), (null, false));
          expect(
            r.alerts,
            containsAll(<String>[
              AlertCodes.plannedOrdersMissed,
              kResumeCompletedAlertCode,
            ]),
          );
          final Row o = db.select('SELECT * FROM resume_run').single;
          expect((o['phase'], o['finished_at'] != null), ('R8', true));
          expect(o['headline'], startsWith('4거래일 미실행'));
          // 한 번만 말한다.
          expect((await go(day1)).alerts, isEmpty);
        },
      );
    }

    test('🔴 새 회차까지 끊겼어도 앞 회차가 못 한 말을 잃지 않는다', () async {
      await offFor(4, day0);
      monthlyPlan();
      final ResumeRunRow old = crashed(
        ResumeMode.conservative,
        4,
        ResumePhase.r5,
      );
      deferPlan(SqliteResumeStore(db, clock: clock), old.resumeRunId);
      dataGap(old.resumeRunId);
      await evening(day0);
      for (final String phase in <String>['R1', 'R3', 'R7']) {
        dieAt("BEFORE UPDATE OF phase ON resume_run WHEN NEW.phase = '$phase'");
        await expectLater(go(day1), throwsA(isA<SqliteException>()));
        revive();
      }
      final ResumeJobReport r = await go(day1);
      expect(
        r.alerts,
        containsAll(<String>[
          AlertCodes.plannedOrdersMissed,
          kResumeDataGapAlertCode,
        ]),
      );
      // 말한 뒤에는 다시 하지 않는다.
      await evening(day1);
      expect((await go(day2)).alerts, isEmpty);
    });

    test('🔴 계획을 넘긴 것과 그 까닭은 함께 적힌다(사이에서 끊겨 알림을 잃지 않는다)', () async {
      await offFor(4, day0);
      monthlyPlan();
      dieAt('BEFORE INSERT ON resume_item');
      await expectLater(go(day0), throwsA(isA<SqliteException>()));
      expect(planState(), 'PLANNED');
      revive();
      final ResumeJobReport r = await go(day0);
      expect(planState(), 'SUPERSEDED');
      expect(r.alerts, contains(AlertCodes.plannedOrdersMissed));
    });

    test('끊긴 회차가 적어 둔 «되살릴 수 없는 빈 날»도 새 회차가 말한다', () async {
      await offFor(4, day0);
      final ResumeRunRow old = crashed(
        ResumeMode.conservative,
        4,
        ResumePhase.r5,
      );
      dataGap(old.resumeRunId);
      await evening(day0);
      final ResumeJobReport r = await go(day1);
      expect(r.flagReleased, isTrue);
      expect(r.alerts, contains(kResumeDataGapAlertCode));
    });

    test('🔴 그렇게 끊긴 뒤 오래 꺼졌으면 = 그 회차를 닫고 안전 정지', () async {
      await offFor(4, day0);
      crashed(ResumeMode.conservative, 4, ResumePhase.r7);
      SqliteResumeStore(db, clock: clock).clearFlag();
      await evening(day0);
      final ResumeJobReport r = await go(_kr.nthSessionAfter(day0, 12));
      expect((r.mode, flag()), (ResumeMode.recoveryFull, true));
      final Row o = db
          .select('SELECT * FROM resume_run ORDER BY started_at')
          .first;
      expect(o['finished_at'], isNotNull);
      expect(o['headline'], startsWith('4거래일 미실행'));
    });

    test('같은 날이면 지금처럼 이어 간다', () async {
      await offFor(1, day0);
      final ResumeRunRow old = crashed(ResumeMode.normal, 1, ResumePhase.r5);
      final ResumeJobReport r = await go(day0);
      expect((r.resumeRunId, r.continued), (old.resumeRunId, true));
    });
  });

  group('🔴 정지 동안 지나간 월말 — 확인한 뒤에도 «놓친 계획»으로 세우지 않는다', () {
    const TradeDate monthEnd = TradeDate('2026-10-30');
    const TradeDate on = TradeDate('2026-11-03'); // 월말 뒤 둘째 세션
    late List<TradeDate> built;
    setUp(() => built = <TradeDate>[]);

    Future<ResumeJobReport> at(TradeDate d) => go(
      d,
      missed: (TradeDate m, TradeDate t) async {
        built.add(m);
        return const <String>{};
      },
    );

    test('확인 → 풀림 · 월말 계획 0 · 제때 못 했다고 한 번 말한다', () async {
      await offFor(14, on);
      await at(on);
      expect(await confirm(on), isNull);
      final ResumeJobReport r = await at(on);
      expect(r.flagReleased, isTrue);
      expect(built, isEmpty);
      expect(r.alerts, contains(AlertCodes.watchdogLate));
    });

    test('확인이 월말보다 먼저였으면(멈춤이 풀린 뒤의 월말) 지금처럼 세운다', () async {
      final TradeDate before = _kr.nthSessionBefore(monthEnd, 3);
      await offFor(14, before);
      await at(before);
      expect(await confirm(before), isNull);
      expect((await at(before)).flagReleased, isTrue);
      for (
        TradeDate d = before;
        d.yyyyMmDd.compareTo(on.yyyyMmDd) < 0;
        d = _kr.nextSession(d)
      ) {
        await evening(d);
      }
      await at(on);
      expect(built, <TradeDate>[monthEnd]);
    });
  });

  // 🔵 회차의 차례 = 원장에 적힌 차례 — 시작 시각은 폰 시계라, 시계가 앞서 있던 때의 회차가 그 뒤 회차를 가리면 안 된다.
  group('🔴 폰 시계가 한때 앞서 있었어도 안전 정지는 사람이 푼다(미결 625 ⓓ)', () {
    TradeDate later(TradeDate from, int n) {
      TradeDate d = from;
      for (int i = 0; i < n; i++) {
        d = _kr.nextSession(d);
      }
      return d;
    }

    final TradeDate ahead = later(day0, 30);

    // 시계가 앞서 있던 때에 끝난 평상 회차 한 줄.
    void aheadNormalRun() {
      clock.at = _at(ahead);
      SqliteResumeStore(db, clock: clock).recordRun(
        today: ahead,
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
    }

    test('미래 시각의 평상 회차가 있어도 이튿날 풀리지 않는다 · 묵은 월말 계획 = 그대로 막힘', () async {
      aheadNormalRun();
      await offFor(14, day0);
      monthlyPlan();
      expect((await go(day0)).mode, ResumeMode.recoveryFull);
      await evening(day0);
      final ResumeJobReport r = await go(day1);
      expect(
        (r.mode, r.gapTradingDays, r.flagReleased),
        (ResumeMode.recoveryFull, 14, false),
      );
      expect((flag(), planState()), (true, 'BLOCKED'));
      expect(reeval.calls, isEmpty);
    });

    test('미래 시각의 평상 회차가 있어도 확인을 받고, 다음 회차가 보수로 푼다', () async {
      aheadNormalRun();
      await offFor(14, day0);
      await go(day0);
      expect(await confirm(day0), isNull);
      expect(journals(), 1);
      final ResumeJobReport r = await go(day0);
      expect(
        (r.mode, r.flagReleased, flag()),
        (ResumeMode.conservative, true, false),
      );
    });

    test('앞선 시계 때문에 멈춘 것을 확인한 적이 있어도, 그 확인이 뒤의 진짜 정지를 풀지 않는다', () async {
      await offFor(0, day0);
      expect((await go(ahead)).mode, ResumeMode.recoveryFull);
      // 시계를 바로잡고 확인했다.
      expect(await confirm(day0), isNull);
      expect((await go(day0)).mode, ResumeMode.conservative);
      expect(flag(), isFalse);
      await evening(day0);
      // 이번에는 정말로 14거래일을 쉬었다.
      final TradeDate back = later(day0, 15);
      expect((await go(back)).mode, ResumeMode.recoveryFull);
      await evening(back);
      final TradeDate next = _kr.nextSession(back);
      final ResumeJobReport r = await go(next);
      expect((r.mode, flag()), (ResumeMode.recoveryFull, true));
      expect(await confirm(next, id: 'RSM-2'), isNull);
      expect((await go(next)).mode, ResumeMode.conservative);
      expect(flag(), isFalse);
    });

    // 🔎 R472(미결 640 ⓑ) — 드문 일이라 고치지 않고 «지금 동작»만 적어 둔다.
    test(
      '미결 640 ⓑ — 앞선 시계로 누른 확인은, 그 날짜가 지난 뒤 처음 켰을 때의 긴 공백을 짧게 센다(지금 동작)',
      () async {
        for (final (bool wrong, ResumeMode want, int days)
            in <(bool, ResumeMode, int)>[
              (false, ResumeMode.recoveryFull, 14),
              (true, ResumeMode.conservative, 4),
            ]) {
          db.close();
          dir.deleteSync(recursive: true);
          dir = Directory.systemTemp.createTempSync('aaq_stop_');
          open(RunMode.simInternal);
          await offFor(0, day0);
          if (wrong) {
            // 시계가 30거래일 앞선 폰 = 가짜 안전 정지 → 그 날짜로 확인한다.
            expect((await go(ahead)).mode, ResumeMode.recoveryFull);
            expect(await confirm(ahead), isNull);
            expect((await go(ahead)).flagReleased, isTrue);
          }
          // 시계를 바로잡고 평소대로 지내다가, 진짜로 14거래일을 쉬고 그 날짜 뒤에 켰다.
          final TradeDate back = later(ahead, 4);
          await offFor(14, back);
          final ResumeJobReport r = await go(back);
          expect((r.mode, r.gapTradingDays), (want, days), reason: '$wrong');
        }
      },
    );

    test('재개 화면 · 미리보기 · 재개 리포트도 같은 회차를 본다', () async {
      aheadNormalRun();
      await offFor(14, day0);
      final String id = (await go(day0)).resumeRunId!;
      final ResumeGateVm g = SqliteResumeScreenSource(
        db,
        runMode: runMode,
        clock: clock,
        canChoose: true,
        hasBody: (String r) => false,
      ).gate();
      expect(
        (g.releaseText, g.release?.id),
        (ResumeScreenTexts.releaseReady, SafetyActionId.resumeRelease),
        reason: '재개 화면의 할 일',
      );
      expect(
        g.modeLabel,
        resumeModeLabel(gapSessions: 14, mode: ResumeMode.recoveryFull),
        reason: '재개 화면의 회차',
      );
      expect(
        SqliteResumeStatus(db, kr: _kr).recoveryActive(),
        isTrue,
        reason: '미리보기',
      );
      expect(
        SqliteResumeRepository(db).latest()!.resumeRunId,
        id,
        reason: '재개 리포트',
      );
    });

    test('열린 회차 = 마지막에 연 것 · 미래 시각에 끊긴 회차가 못 한 말도 다음 회차가 찾는다', () {
      final SqliteResumeStore store = SqliteResumeStore(db, clock: clock);
      clock.at = _at(ahead);
      final String cut = store
          .startRun(
            today: ahead,
            gapTradingDays: 4,
            mode: ResumeMode.conservative,
          )
          .resumeRunId;
      clock.at = _at(day0);
      final String now = store
          .startRun(
            today: day0,
            gapTradingDays: 4,
            mode: ResumeMode.conservative,
          )
          .resumeRunId;
      expect(store.openRun()!.resumeRunId, now);
      store.interruptRun(cut, headline: 'h');
      expect(store.interruptedBefore(now), <String>[cut]);
    });

    test('백업(VACUUM INTO)으로 되살려도 회차의 차례가 남는다', () async {
      aheadNormalRun();
      await offFor(14, day0);
      final String id = (await go(day0)).resumeRunId!;
      final String path = '${dir.path}/copy.db';
      db.execute('VACUUM INTO ?', <Object?>[path]);
      final Database copy = sqlite3.open(path);
      addTearDown(copy.close);
      expect(SqliteResumeStore(copy, clock: clock).lastRun()!.resumeRunId, id);
    });
  });

  group('X2 재개 게이트 — 안전 정지에서 할 일', () {
    ResumeGateVm gate({String? locked}) => SqliteResumeScreenSource(
      db,
      runMode: runMode,
      clock: clock,
      canChoose: true,
      hasBody: (String r) => false,
      lockedLabel: locked,
    ).gate();

    test('확인 전 = 할 일 문단 + 단추 · 확인 뒤 = 단추 0 + 기다림 문장 · 풀린 뒤 = 둘 다 없음', () async {
      await offFor(14, day0);
      expect((gate().releaseText, gate().release), (null, null));
      await go(day0);
      final ResumeGateVm g = gate();
      expect(g.releaseText, ResumeScreenTexts.releaseReady);
      expect(
        (g.release!.id, g.release!.label),
        (SafetyActionId.resumeRelease, ResumeScreenTexts.releaseButton),
      );
      expect(g.release!.args, isEmpty);
      expect(gate(locked: '잠김').release, isNull);
      await confirm(day0);
      expect(
        (gate().releaseText, gate().release),
        (ResumeScreenTexts.releaseConfirmed, null),
      );
      await go(day0);
      expect((gate().releaseText, gate().release), (null, null));
    });

    test('🔴 대사 불일치 · 결과 모르는 주문이 남았으면 단추 0 + 까닭', () async {
      db.close();
      open(RunMode.live);
      await offFor(14, day0);
      await go(day0);
      reconFlag(on: true);
      expect(
        (gate().releaseText, gate().release),
        (ResumeScreenTexts.releaseRecon, null),
      );
      reconFlag(on: false);
      unknownOrder('UNKNOWN');
      expect(
        (gate().releaseText, gate().release),
        (ResumeScreenTexts.releaseUnknown, null),
      );
      db.execute("UPDATE order_intents SET status = 'RESERVED'");
      expect(
        (gate().releaseText, gate().release),
        (ResumeScreenTexts.releaseResidual, null),
      );
    });

    test('관찰 · 보수의 멈춤에는 뜨지 않는다', () async {
      await offFor(9, day0);
      await go(day0);
      expect(flag(), isTrue);
      expect((gate().releaseText, gate().release), (null, null));
    });

    test('확인 · 주문 결과가 바뀌면 화면이 다시 읽는다', () {
      expect(
        SqliteResumeScreenSource.watchedTables,
        containsAll(<String>['decision_journal', 'order_intents']),
      );
    });
  });
}
