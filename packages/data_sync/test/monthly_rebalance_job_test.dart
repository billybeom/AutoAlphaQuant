// `monthly_rebalance` 본체 · 계획 보관 · StoredPlanTargetSource(설계 13 §8 R48 P1~P10).
//
// 🔵 잡는 것: ① 한 트랜잭션 저장(plan_snapshot REBALANCE · rebalance_event · decision_log) · 집행 첫날 · 만료 · 램프 달
//    ② 멱등(다시 = 아무것도 안 바꿈) ③ 🔴 국면 준비 안 됨 · 귀속 불가 · 현금 실패 = 쓰지 않고 실패 · 🆕 POT 현금 = 체결 재계산
//    ④ 보유 → 상태(원가 종가) ⑤ TargetSource = 집행 첫날 ≤ 오늘 < 만료 · 낸 대상 걸러냄.
// 🔵 국면 = 시드 묶음(기준일 2026-08-14) — 월말 2026-07-31(금 · 미국 세션 있음 · 시드 안) · 다음 KR 세션 08-03(월).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _NoCarry implements CarryLedger {
  @override
  Future<List<ExpiredIntent>> expiredIntents(TradeDate tradeDate) async =>
      const <ExpiredIntent>[];

  @override
  Future<SplitProgress> splitProgress(
    String logicalDecisionId, {
    required String strategyId,
    required String symbol,
    required TradeDate before,
  }) async => const SplitProgress(planned: 0, filled: 0);
}

/// 부른 차례를 적고 [onKr] · [onUs] 로 원장을 채우는 가짜.
class _Refill implements PlanDataRefill {
  _Refill({this.onKr, this.onUs});

  final void Function()? onKr, onUs;
  final List<String> calls = <String>[];

  @override
  Future<void> kr() async {
    calls.add('kr');
    onKr?.call();
  }

  @override
  Future<void> us() async {
    calls.add('us');
    onUs?.call();
  }
}

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 7, 31, 23);
}

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);
final ExchangeCalendar _us = frozenExchangeCalendar(Market.us);
const String _seedAt = '2026-08-15T00:00:00.000Z';
const TradeDate _me = TradeDate('2026-07-31');

/// 예수금 조회를 세는 가짜.
class _CashBroker extends FakeOrderBroker {
  int asked = 0;

  @override
  Future<Decimal> orderableCashKrw() {
    asked++;
    return super.orderableCashKrw();
  }
}

void _bar(Database db, String symbol, String day, double close) => db.execute(
  'INSERT OR REPLACE INTO daily_prices(trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
  "VALUES (?, 'KR', ?, ?, ?, ?, ?, ?, 1)",
  <Object?>[day, symbol, close, close, close, close * 0.95, close],
);

void _prices(Database db) {
  final Map<String, double> base = <String, double>{
    '133690': 100000,
    '411060': 15000,
    '0085P0': 10000,
    '214980': 100000,
  };
  for (final MapEntry<String, double> e in base.entries) {
    for (int k = 0; k < 18; k++) {
      final DateTime m = DateTime.utc(2025, 2 + k, 20);
      final String d = m.toIso8601String().substring(0, 10);
      if (d.compareTo('2026-07-01') >= 0) continue;
      _bar(db, e.key, d, e.value * (1 + 0.01 * k));
    }
    _bar(db, e.key, '2026-07-31', e.value * 1.2);
  }
}

void _snapshot(
  Database db,
  String day,
  String level, {
  double hwm = 100,
  double dd = -0.4,
}) => db.execute(
  'INSERT OR REPLACE INTO equity_snapshot(trade_date, total_equity, cash_krw, cash_usd, fx_rate, positions_value, '
  "high_water_mark, drawdown, breaker_level, mode) VALUES (?, ?, ?, 0, NULL, 0, ?, ?, ?, 'LIVE')",
  <Object?>[day, hwm * (1 + dd), hwm * (1 + dd), hwm, dd, level],
);

int _count(Database db, String table) =>
    db.select('SELECT COUNT(*) AS n FROM $table').first['n'] as int;

// 접수했고 아직 체결을 확인하지 못한 주문 하나.
void _openOrder(Database db, String day) {
  db.execute(
    'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
    'decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES '
    "('o1', 'ko1', 'x', ?, 'KR', 'main', ?, ?, '411060', 'BUY', 'LIMIT', 1, 'SUBMITTED', 'c', 'x', 'LIVE')",
    <Object?>[day, P0sStrategyIds.deposit, 'DEP-1@$day'],
  );
  db.execute(
    'INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
    "VALUES (?, 'o1', 'x', 'SUBMITTED', 0, 1)",
    <Object?>['$day:1'],
  );
}

void main() {
  late Directory template;

  setUpAll(() async {
    template = Directory.systemTemp.createTempSync('aaq_me_tpl_');
    final Database db = openLocalLedger(template.path, RunMode.live);
    importSeedBundle(db, <String, List<int>>{
      for (final SeedFile f in kSeedFiles)
        f.fileName: File('assets/seed/${f.fileName}').readAsBytesSync(),
    }, importedAt: _seedAt);
    await DailySignalJob(db, configHash: 'cfg_regime').run(_me);
    _prices(db);
    db.close();
  });
  tearDownAll(() => template.deleteSync(recursive: true));

  late Directory dir;
  late Database db;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_me_');
    for (final FileSystemEntity f in template.listSync()) {
      if (f is File) {
        f.copySync('${dir.path}/${f.uri.pathSegments.last}');
      }
    }
    db = openLocalLedger(dir.path, RunMode.live);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  MonthlyRebalanceJob job({
    List<LedgerHolding> held = const <LedgerHolding>[],
    Map<String, OrderBroker>? cash,
    TierBCard? Function() tierBCard = p0sTierBCard,
    PlanDataRefill? refill,
  }) => MonthlyRebalanceJob(
    db,
    mode: RunMode.live,
    kr: _kr,
    us: _us,
    clock: _Clock(),
    cash:
        cash ??
        <String, OrderBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.parse('10000000')),
        },
    holdings: () async => held,
    pensionAlias: 'pension',
    regimeConfigHash: 'cfg_regime',
    configHash: 'cfg_plan',
    tierBCard: tierBCard,
    refill: refill,
  );

  test('🔴 R389 — 체결을 확인하지 못한 지난 주문이 있으면 월말 계획을 만들지 않는다 · 확인하면 만든다', () async {
    _openOrder(db, '2026-07-30');
    await expectLater(job().run(_me), throwsA(isA<MonthlyRebalanceError>()));
    expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
    db.execute("UPDATE order_intents SET status = 'FILLED'");
    expect((await job().run(_me)).created, isTrue);
  });

  // 🆕 R451 — 09:10 에 이월 주문이 나간 뒤 09:30 에 계획이 서는 날(미결 620 의 다시 하기).
  group('🔴 오늘 낸 주문이 장부 보유에 아직 없으면 그날은 계획을 만들지 않는다(그 몫을 또 산다)', () {
    void today(String status, {String? message}) {
      _openOrder(
        db,
        _Clock()
            .nowUtc()
            .add(const Duration(hours: 9))
            .toIso8601String()
            .substring(0, 10),
      );
      db.execute(
        'UPDATE order_intents SET status = ?, error_message = ?',
        <Object?>[status, message],
      );
    }

    for (final (String status, String? message) in <(String, String?)>[
      ('SUBMITTING', null), // 보내는 중에 앱이 죽었다
      ('SUBMITTED', null),
      ('PARTIAL', null),
      ('UNKNOWN', 'timeout'),
      ('EXPIRED', null), // 내일 다시 낸다
      ('SKIPPED', '${kSellUnfilledPrefix}1'), // 매도가 덜 팔려 못 산 몫 — 내일 다시 낸다
    ]) {
      test('$status = 만들지 않는다(쓰기 0) · 체결을 적고 나면 만든다', () async {
        today(status, message: message);
        await expectLater(
          job().run(_me),
          throwsA(isA<MonthlyRebalanceError>()),
        );
        expect(db.select('SELECT 1 FROM plan_snapshot'), isEmpty);
        db.execute("UPDATE order_intents SET status = 'FILLED'");
        expect((await job().run(_me)).created, isTrue);
      });
    }

    for (final (String status, String? message) in <(String, String?)>[
      ('CANCELLED', null), // 산 만큼은 보유에 있고 나머지는 다시 내지 않는다
      ('REJECTED', 'BROKER: 거절'),
      ('SKIPPED', kNeverSubmittedMessage),
    ]) {
      test('$status = 막지 않는다(나가지 않았거나 끝났다)', () async {
        today(status, message: message);
        expect((await job().run(_me)).created, isTrue);
      });
    }

    test('지난 날 실효된 주문은 막지 않는다(새 계획이 그 몫까지 센다)', () async {
      _openOrder(db, '2026-07-30');
      db.execute("UPDATE order_intents SET status = 'EXPIRED'");
      expect((await job().run(_me)).created, isTrue);
    });

    test('이미 선 계획은 그대로 돌려준다(그 계획의 주문이 나가 있는 평소 날)', () async {
      expect((await job().run(_me)).created, isTrue);
      today('SUBMITTED');
      expect((await job().run(_me)).created, isFalse);
    });
  });

  test(
    '한 트랜잭션 저장 · 집행 첫날 08-03 · 만료 = 다음 판정 날 09-01 · 램프 달 1 · 대상 왕복',
    () async {
      final MonthlyRebalanceReport r = await job().run(_me);
      expect(
        (r.created, r.planId, r.monthEnd, r.executionDay, r.monthIndex),
        (true, 'REBAL-2026-07-31', '2026-07-31', '2026-08-03', 1),
      );
      expect(r.targets, isNotEmpty);
      expect(r.alerts, isEmpty);
      final Row p = db
          .select("SELECT * FROM plan_snapshot WHERE kind = 'REBALANCE'")
          .single;
      expect(
        (
          p['plan_id'],
          p['as_of_trade_date'],
          p['expires_at'],
          p['config_hash'],
        ),
        ('REBAL-2026-07-31', '2026-07-31', '2026-09-01', 'cfg_plan'),
      );
      final Map<String, Object?> out =
          jsonDecode(p['outputs'] as String) as Map<String, Object?>;
      expect(
        (out['targets']! as List<Object?>)
            .map((Object? t) => orderTargetFromJson(t! as Map<String, Object?>))
            .map(orderTargetToJson)
            .toList(),
        r.targets.map(orderTargetToJson).toList(),
      );
      expect((out['weights_before']! as List<Object?>).length, 4);
      final Map<String, Object?> inputs =
          jsonDecode(p['inputs'] as String) as Map<String, Object?>;
      expect(inputs['krw_cash'], '10000000');
      final Row e = db.select('SELECT * FROM rebalance_event').single;
      expect(
        (e['event_id'], e['kind'], e['mode'], e['decision_id']),
        (
          'REB-MONTHLY-2026-07-31',
          'MONTHLY_REGULAR',
          'LIVE',
          'MONTH-END-2026-07-31',
        ),
      );
      final Map<String, Object?> trig =
          jsonDecode(e['trigger_snapshot'] as String) as Map<String, Object?>;
      expect(trig['regime_ref'], '2026-07-31');
      expect(trig['month_index'], 1);
      final Row l = db.select('SELECT * FROM decision_log').single;
      expect(
        (
          l['decision_id'],
          l['kind'],
          l['reason_code'],
          l['regime_ref'],
          l['strategy_id'],
        ),
        (
          'MONTH-END-2026-07-31',
          'REBALANCE',
          'MONTHLY_REGULAR',
          '2026-07-31',
          'P0S',
        ),
      );
    },
  );

  test('멱등 — 다시 돌리면 아무것도 안 바꾸고 같은 대상을 보고', () async {
    final MonthlyRebalanceReport a = await job().run(_me);
    final MonthlyRebalanceReport b = await job(
      cash: <String, OrderBroker>{
        'main': FakeOrderBroker(cashKrw: Decimal.parse('1')),
      },
    ).run(_me);
    expect(b.created, isFalse);
    expect(
      b.targets.map(orderTargetToJson).toList(),
      a.targets.map(orderTargetToJson).toList(),
    );
    for (final String t in <String>[
      'plan_snapshot',
      'rebalance_event',
      'decision_log',
    ]) {
      expect(_count(db, t), 1, reason: t);
    }
  });

  test('🆕 E13d1 🔴 월말 이하 마지막 스냅숏 = STOPPED → 계획 행 0 · 대상 0 · 계층 B 는 판정 · HALTED = 계획(R60 B2)', () async {
    _snapshot(db, '2026-07-30', 'STOPPED');
    _snapshot(db, '2026-08-03', 'NORMAL'); // 월말 뒤 = 보지 않는다
    final MonthlyRebalanceReport r = await job().run(_me);
    expect(
      (
        r.created,
        r.skippedReason,
        r.planId,
        r.executionDay,
        r.monthIndex,
        r.sleeveBHeld,
      ),
      (false, 'BREAKER_STOPPED', 'REBAL-2026-07-31', '2026-08-03', 0, false),
    );
    expect(r.targets, isEmpty);
    expect(r.tierB, isNotNull);
    for (final String t in <String>[
      'plan_snapshot',
      'rebalance_event',
      'decision_log',
      'planned_work',
      'planned_work_transition',
    ]) {
      expect(_count(db, t), 0, reason: t);
    }
    _snapshot(db, '2026-07-31', 'HALTED');
    final MonthlyRebalanceReport made = await job().run(_me);
    expect(
      (made.created, made.skippedReason, made.monthIndex),
      (true, null, 1),
    );
    expect(_count(db, 'plan_snapshot'), 1);
  });

  test('앞 계획이 있으면 램프 달 = 앞 + 1', () async {
    db.execute(
      'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
      "VALUES ('REBAL-2026-06-30', 'REBALANCE', 'x', '2026-06-30', '2026-08-03', '{}', ?, 'c')",
      <Object?>[
        jsonEncode(<String, Object?>{
          'month_index': 3,
          'targets': <Object?>[],
          'execution_day': '2026-07-01',
        }),
      ],
    );
    expect((await job().run(_me)).monthIndex, 4);
  });

  test('보유 → 상태(원가 종가 × 수량 · C 재분류 파킹)', () async {
    await job(
      held: const <LedgerHolding>[
        LedgerHolding('P0S_B', '133690', 10),
        LedgerHolding('P0S_C', '214980', 2),
      ],
    ).run(_me);
    final Map<String, Object?> inputs = jsonDecode(
      db.select('SELECT inputs FROM plan_snapshot').single['inputs'] as String,
    ) as Map<String, Object?>;
    expect((inputs['b_assets']! as Map<String, Object?>)['133690'], '1200000');
    expect(inputs['b_parking_reclassified'], '240000');
    // 월별 종가 = 수정 종가(close · 시험 데이터 = 원가 × 0.95)의 달마다 마지막 값 — 17달 + 7월(감사용으로 inputs 에 남는다).
    final List<Object?> mc =
        (inputs['monthly_closes']! as Map<String, Object?>)['133690']!
            as List<Object?>;
    expect(mc, hasLength(18));
    expect(mc.last, 114000.0);
    expect(mc.first, 95000.0);
  });

  test('🔴 국면 준비 안 됨(08-31 · 시드 끝 08-14) = 실패 · 아무것도 안 씀', () async {
    await expectLater(
      job().run(const TradeDate('2026-08-31')),
      throwsA(
        isA<MonthlyRebalanceError>().having(
          (MonthlyRebalanceError e) => e.reason,
          'r',
          '월말 국면 준비 안 됨: 2026-08-31',
        ),
      ),
    );
    expect(_count(db, 'plan_snapshot'), 0);
  });

  test(
    '🆕 POT 보유 = POT 자산 · POT 현금 = 체결에서 다시 셈(E11f3 · R49 Q6) · C 원화 = 현금 − POT',
    () async {
      // 계절 A 청산 판정이 없으니 처음부터 센다 — SEAS-A-OUT 매도 순대금 1,000,000 − 30.
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES ('i1', 'k1', 'x', "
        "'2026-04-28', 'KR', 'main', 'P0S_A', 'SEAS-A-OUT-2026-04-30@2026-04-28', '229200', 'SELL', 'LIMIT', 100, 'FILLED', 'c', 'x', 'LIVE')",
      );
      db.execute(
        "INSERT INTO broker_orders(broker_order_no, intent_id, submitted_at, status) VALUES ('b1', 'i1', 'x', 'FILLED')",
      );
      db.execute(
        'INSERT INTO executions(execution_id, broker_order_no, executed_at, quantity, price, commission, tax) '
        "VALUES ('e1', 'b1', '2026-04-28T01:00:00Z', 100, 10000, 30, 0)",
      );
      await job(
        held: const <LedgerHolding>[LedgerHolding('P0S_POT', '133690', 1)],
      ).run(_me);
      final Map<String, Object?> inputs = jsonDecode(
        db.select('SELECT inputs FROM plan_snapshot').single['inputs']
            as String,
      ) as Map<String, Object?>;
      expect(inputs['pot_cash'], '999970');
      expect(
        (inputs['pot_assets']! as Map<String, Object?>)['133690'],
        '120000',
      );
      expect(inputs['krw_cash'], '9000030');
    },
  );

  test('🔴 귀속 불가 · 현금 실패 = 실패 · 아무것도 안 씀 · 월말 아님 = ArgumentError', () async {
    for (final (MonthlyRebalanceJob j, String why)
        in <(MonthlyRebalanceJob, String)>[
          (
            job(
              held: const <LedgerHolding>[LedgerHolding('P0S_X', '133690', 1)],
            ),
            '귀속 불가 보유: P0S_X 133690',
          ),
          (
            job(
              cash: <String, OrderBroker>{
                'isa': FakeOrderBroker(cashError: StateError('끊김')),
              },
            ),
            '현금 조회 실패: isa',
          ),
        ]) {
      await expectLater(
        j.run(_me),
        throwsA(
          isA<MonthlyRebalanceError>().having(
            (MonthlyRebalanceError e) => e.reason,
            'r',
            why,
          ),
        ),
      );
    }
    for (final String t in <String>[
      'plan_snapshot',
      'rebalance_event',
      'decision_log',
      'planned_work',
      'planned_work_transition',
    ]) {
      expect(_count(db, t), 0, reason: t);
    }
    await expectLater(
      job().run(const TradeDate('2026-07-30')),
      throwsArgumentError,
    );
  });

  group('🆕 E14c2 planned_work(R74 M1 · M2 · M4 · M6)', () {
    SqlitePlannedWorkStore store() =>
        SqlitePlannedWorkStore(db, carry: _NoCarry(), clock: _Clock());

    void issue(OrderTarget t, int n) => db.execute(
      'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
      "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
      "'2026-08-03', 'KR', 'main', ?, ?, ?, ?, 'LIMIT', 1, 'SUBMITTED', 'c', 'x', 'LIVE')",
      <Object?>[
        'pw$n',
        'kpw$n',
        t.strategyId,
        '${t.logicalDecisionId}@2026-08-03',
        t.symbol,
        t.side.wire,
      ],
    );

    test(
      '계획 저장 트랜잭션에 1행 + 등록 전이 · 마지막 유효 세션 = 다음 판정 날의 앞 세션 · 다시 돌려도 1행',
      () async {
        await job().run(_me);
        final Row p = db
            .select(
              "SELECT computed_at, outputs FROM plan_snapshot WHERE kind = 'REBALANCE'",
            )
            .single;
        final Row w = db.select('SELECT * FROM planned_work').single;
        expect(
          (
            w['work_id'],
            w['idempotency_key'],
            w['kind'],
            w['due_by'],
            w['state'],
            w['verdict_code'],
          ),
          (
            'PW-MONTH-END-2026-07-31',
            'MONTHLY_PLAN|MONTH-END-2026-07-31',
            'MONTHLY_PLAN',
            '2026-08-31',
            'PLANNED',
            null,
          ),
        );
        expect(
          (
            w['one_line'],
            w['decision_id'],
            w['origin'],
            w['row_version'],
            w['created_at'],
          ),
          ('7월말 정기 리밸런싱', 'MONTH-END-2026-07-31', 'LOCAL', 0, p['computed_at']),
        );
        expect(w['digest'], plannedWorkDigestOf(p['outputs'] as String));
        expect(w['digest'], hasLength(12));
        final Row t = db.select('SELECT * FROM planned_work_transition').single;
        expect(
          (
            t['transition_id'],
            t['work_id'],
            t['from_state'],
            t['to_state'],
            t['decision_id'],
            t['occurred_at'],
          ),
          (
            'PWT-PW-MONTH-END-2026-07-31#0',
            'PW-MONTH-END-2026-07-31',
            null,
            'PLANNED',
            'MONTH-END-2026-07-31',
            p['computed_at'],
          ),
        );
        await job().run(_me);
        expect(_count(db, 'planned_work'), 1);
        expect(_count(db, 'planned_work_transition'), 1);
      },
    );

    test(
      '평시 정리 — 집행일 전 = 그대로 · 대상 일부만 = 그대로 · 전부 낸 날 = DONE · 끝난 행은 다시 안 건드림',
      () async {
        final MonthlyRebalanceReport r = await job().run(_me);
        final SqlitePlannedWorkStore s = store();
        expect(await s.settle(const TradeDate('2026-07-31')), 0);
        expect(await s.settle(const TradeDate('2026-08-03')), 0);
        for (int i = 0; i < r.targets.length - 1; i++) {
          issue(r.targets[i], i);
        }
        expect(await s.settle(const TradeDate('2026-08-03')), 0);
        issue(r.targets.last, 99);
        // 🔴 집행일(08-03) 전에는 대상을 다 냈어도 그대로.
        expect(await s.settle(const TradeDate('2026-07-31')), 0);
        expect(await s.settle(const TradeDate('2026-08-03')), 1);
        final PlannedWorkRow w = s.rows().single;
        expect(
          (w.state, w.verdictCode, w.rowVersion),
          (PlannedWorkState.done, null, 1),
        );
        final Row t = db
            .select(
              "SELECT * FROM planned_work_transition WHERE transition_id LIKE '%#1'",
            )
            .single;
        expect(
          (t['from_state'], t['to_state'], t['verdict_code'], t['occurred_at']),
          ('PLANNED', 'DONE', null, '2026-07-31T23:00:00.000Z'),
        );
        expect(await s.settle(const TradeDate('2026-09-01')), 0);
        expect(s.rows().single.state, PlannedWorkState.done);
      },
    );

    test('🔴 기한(08-31) 안 = 그대로 · 다음 날 = EXPIRED(verdict EXPIRED) — 대상이 끝내 안 나가도 DONE 0', () async {
      await job().run(_me);
      final SqlitePlannedWorkStore s = store();
      expect(await s.settle(const TradeDate('2026-08-31')), 0);
      expect(await s.settle(const TradeDate('2026-09-01')), 1);
      final PlannedWorkRow w = s.rows().single;
      expect(
        (w.state, w.verdictCode, w.rowVersion),
        (PlannedWorkState.expired, 'EXPIRED', 1),
      );
    });
  });

  group('🆕 E14d2a 재개 재판정 — M 의 판정 + T 의 금액 · 낡은 계획 차단(R76)', () {
    const TradeDate t = TradeDate('2026-08-05');
    const String parent = 'PW-MONTH-END-2026-07-31';
    const String child = 'PW-MONTH-END-2026-07-31#RESUME-2026-08-05';

    // T 앞 마지막 세션(08-04) 종가 = 월말의 1.25배(금액이 T 의 가격으로 다시 지어지는지 본다 · 제한폭 30% 안 = 눈금 끊김이 아니다).
    void valuationBars() {
      for (final Row r in db.select(
        "SELECT symbol, close FROM daily_prices WHERE trade_date = '2026-07-31'",
      )) {
        _bar(
          db,
          r['symbol'] as String,
          '2026-08-04',
          (r['close'] as num) * 1.25,
        );
      }
    }

    Future<int> replan(MonthlyRebalanceJob j) => j.replanAsOf(
      _me,
      t,
      parentWorkId: parent,
      childDecisionId: child,
      dueBy: const TradeDate('2026-08-31'),
    );

    // B 보유 20주 — 평가 종가가 금액에 들어가게.
    MonthlyRebalanceJob jh() => job(
      held: <LedgerHolding>[
        const LedgerHolding(P0sStrategyIds.sleeveB, '133690', 20),
      ],
    );

    SqlitePlannedWorkStore store() =>
        SqlitePlannedWorkStore(db, carry: _NoCarry(), clock: _Clock());

    test('child 계획 = REBAL-{M}#RESUME-{T} · as-of T · 만료 = 원 · 램프 달 = 원 · 논리 id #R{T} · child planned_work(부모)', () async {
      final MonthlyRebalanceReport r = await jh().run(_me);
      valuationBars();
      final int n = await replan(jh());
      expect(n, greaterThan(0));
      final Row p = db
          .select(
            "SELECT * FROM plan_snapshot WHERE plan_id = 'REBAL-2026-07-31#RESUME-2026-08-05'",
          )
          .single;
      expect(
        (p['kind'], p['as_of_trade_date'], p['expires_at'], p['config_hash']),
        ('REBALANCE', '2026-08-05', '2026-09-01', 'cfg_plan'),
      );
      final Map<String, Object?> o =
          jsonDecode(p['outputs'] as String) as Map<String, Object?>;
      expect(
        (
          o['execution_day'],
          o['month_index'],
          o['decision_id'],
          o['resume_of'],
          o['valuation_day'],
        ),
        ('2026-08-05', r.monthIndex, child, 'REBAL-2026-07-31', '2026-08-04'),
      );
      final List<Object?> ts = o['targets']! as List<Object?>;
      expect(ts, hasLength(n));
      for (final Object? x in ts) {
        expect(
          (x! as Map<String, Object?>)['logical_decision_id'] as String,
          endsWith('#R2026-08-05'),
        );
      }
      final Row w = db.select(
        'SELECT * FROM planned_work WHERE decision_id = ?',
        <Object?>[child],
      ).single;
      expect(
        (w['kind'], w['parent_work_id'], w['due_by'], w['state'], w['work_id']),
        ('MONTHLY_PLAN', parent, '2026-08-31', 'PLANNED', 'PW-$child'),
      );
      expect(w['one_line'], '7월말 정기 리밸런싱 · 재개 재판정');
      // 🔴 금액 = T 의 가격 — 원 계획과 다르다.
      expect(
        jsonEncode(
          ts
              .map((Object? x) => (x! as Map<String, Object?>)['sizing'])
              .toList(),
        ),
        isNot(
          jsonEncode(
            r.targets
                .map((OrderTarget x) => orderTargetToJson(x)['sizing'])
                .toList(),
          ),
        ),
      );
    });

    test(
      '🔴 R389 — 체결을 확인하지 못한 지난 주문이 있으면 재판정하지 않는다(보유를 모른다 · 쓰기 0) · 확인하면 한다',
      () async {
        await jh().run(_me);
        valuationBars();
        _openOrder(db, '2026-08-04');
        await expectLater(
          replan(jh()),
          throwsA(
            isA<MonthlyRebalanceError>().having(
              (MonthlyRebalanceError e) => e.reason,
              'reason',
              '체결을 확인하지 못한 지난 주문이 있다(2026-08-04)',
            ),
          ),
        );
        expect(
          db.select("SELECT 1 FROM plan_snapshot WHERE plan_id LIKE '%#%'"),
          isEmpty,
        );
        db.execute("UPDATE order_intents SET status = 'FILLED'");
        expect(await replan(jh()), greaterThan(0));
      },
    );

    test('같은 날 다시 = 있는 child 그대로 · 원 계획 없음 = 오류', () async {
      await jh().run(_me);
      valuationBars();
      final int n = await replan(jh());
      expect(await replan(jh()), n);
      expect(
        db
            .select(
              "SELECT COUNT(*) AS c FROM plan_snapshot WHERE plan_id LIKE 'REBAL-2026-07-31#%'",
            )
            .first['c'],
        1,
      );
      await expectLater(
        jh().replanAsOf(
          const TradeDate('2026-06-30'),
          t,
          parentWorkId: 'x',
          childDecisionId: 'y',
          dueBy: t,
        ),
        throwsStateError,
      );
    });

    test('🔴 낡은 계획 차단 — 원 계획 PLANNED 아님 = 0 · child = 그 대상(#R) · child 도 PLANNED 아니면 0 · 행 없는 옛 계획 = 지금처럼', () async {
      final MonthlyRebalanceReport r = await jh().run(_me);
      final StoredPlanTargetSource src = StoredPlanTargetSource(db);
      expect(await src.targetsFor(t), hasLength(r.targets.length));
      store().transition(
        parent,
        PlannedWorkState.superseded,
        today: t,
        verdictCode: VerdictCodes.superseded,
      );
      expect(await src.targetsFor(t), isEmpty);
      valuationBars();
      final int n = await replan(jh());
      final List<OrderTarget> fromChild = await src.targetsFor(t);
      expect(fromChild, hasLength(n));
      expect(
        fromChild.every(
          (OrderTarget x) => x.logicalDecisionId.endsWith('#R2026-08-05'),
        ),
        isTrue,
      );
      store().transition(
        'PW-$child',
        PlannedWorkState.blocked,
        today: t,
        verdictCode: VerdictCodes.blocked,
      );
      expect(await src.targetsFor(t), isEmpty);
      db.execute('DELETE FROM planned_work');
      expect(await src.targetsFor(t), hasLength(n));
    });

    test(
      'child «끝남» = 계획 id 를 결정 id 에서(REBAL-{M}#RESUME-{T}) · 낸 날 DONE',
      () async {
        await jh().run(_me);
        valuationBars();
        await replan(jh());
        final SqlitePlannedWorkStore s = store();
        final List<OrderTarget> ts = await StoredPlanTargetSource(db)
            .targetsFor(t);
        int i = 0;
        for (final OrderTarget x in ts) {
          db.execute(
            'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
            "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
            "'2026-08-05', 'KR', 'main', ?, ?, ?, ?, 'LIMIT', 1, 'SUBMITTED', 'c', 'x', 'LIVE')",
            <Object?>[
              'c$i',
              'kc$i',
              x.strategyId,
              '${x.logicalDecisionId}@2026-08-05',
              x.symbol,
              x.side.wire,
            ],
          );
          i++;
        }
        expect(await s.settle(t), 1);
        expect(
          db.select(
            'SELECT state FROM planned_work WHERE work_id = ?',
            <Object?>['PW-$child'],
          ).single['state'],
          'DONE',
        );
        expect(
          rebalancePlanIdOfDecision('MONTH-END-2026-07-31'),
          'REBAL-2026-07-31',
        );
        expect(
          rebalancePlanIdOfDecision(child),
          'REBAL-2026-07-31#RESUME-2026-08-05',
        );
        expect(rebalancePlanIdOfDecision('SEAS-A-IN-2026-10-30'), isNull);
        // 🆕 R384 — child 의 child(다시 막힌 뒤) = 마지막 재판정 날의 계획(`resumeRebalancePlanIdOf` 와 같은 id).
        expect(
          rebalancePlanIdOfDecision(
            'PW-PW-MONTH-END-2026-07-31#RESUME-2026-08-04#RESUME-2026-08-05',
          ),
          resumeRebalancePlanIdOf('2026-07-31', '2026-08-05'),
        );
      },
    );

    test('대상 0 = 아무것도 안 씀 · 재판정 = 할 일 없음(현금 0 · 보유 0)', () async {
      await job().run(_me);
      valuationBars();
      MonthlyRebalanceJob broke() => job(
        cash: <String, OrderBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.zero),
        },
      );
      expect(await replan(broke()), 0);
      expect(
        db
            .select(
              "SELECT COUNT(*) AS c FROM plan_snapshot WHERE plan_id LIKE '%#RESUME-%'",
            )
            .first['c'],
        0,
      );
      expect(
        db
            .select(
              'SELECT COUNT(*) AS c FROM planned_work WHERE parent_work_id IS NOT NULL',
            )
            .first['c'],
        0,
      );
      final SqliteResumeReevaluator re = SqliteResumeReevaluator(
        db,
        monthly: broke(),
        carry: _NoCarry(),
      );
      final PlannedWorkRow row = store().rows().single;
      expect(
        await re.actionNeeded(
          ResumeWorkItem(
            workId: parent,
            kind: ResumeWorkKinds.monthlyPlan,
            oneLine: row.oneLine,
            state: PlannedWorkState.planned,
            plannedOn: _me,
            dueBy: row.dueBy,
            direction: ResumeDirection.rebalance,
            sell: false,
          ),
          t,
        ),
        isFalse,
      );
    });

    test('latest() 동률(as-of 같음) = 늦게 계산한 쪽 · 계획 id 큰 쪽', () async {
      final SqliteRebalancePlanStore plans = SqliteRebalancePlanStore(db);
      void plan(String id, String computed, String exec) => db.execute(
        'INSERT INTO plan_snapshot(plan_id, kind, computed_at, as_of_trade_date, expires_at, inputs, outputs, config_hash) '
        "VALUES (?, 'REBALANCE', ?, '2026-08-05', '2026-09-01', '{}', ?, 'c')",
        <Object?>[id, computed, '{"execution_day":"$exec","targets":[]}'],
      );
      plan('REBAL-A', '2026-08-05T00:00:00Z', 'old');
      plan('REBAL-B', '2026-08-05T01:00:00Z', 'new');
      expect(plans.latest()!.$3['execution_day'], 'new');
      plan('REBAL-C', '2026-08-05T01:00:00Z', 'tie');
      expect(plans.latest()!.$3['execution_day'], 'tie');
    });

    test('재판정 실물(월말) — child 를 남기고 할 일 있음 · 결정 없는 행 · 모르는 종류 = 오류', () async {
      await jh().run(_me);
      valuationBars();
      final SqliteResumeReevaluator re = SqliteResumeReevaluator(
        db,
        monthly: jh(),
        carry: _NoCarry(),
      );
      final PlannedWorkRow row = store().rows().single;
      ResumeWorkItem item(String kind, String workId) => ResumeWorkItem(
        workId: workId,
        kind: kind,
        oneLine: row.oneLine,
        state: PlannedWorkState.planned,
        plannedOn: _me,
        dueBy: row.dueBy,
        direction: ResumeDirection.rebalance,
        sell: false,
      );
      expect(
        await re.actionNeeded(item(ResumeWorkKinds.monthlyPlan, parent), t),
        isTrue,
      );
      expect(
        db.select(
          'SELECT COUNT(*) AS c FROM planned_work WHERE parent_work_id = ?',
          <Object?>[parent],
        ).first['c'],
        1,
      );
      await expectLater(
        re.actionNeeded(item(ResumeWorkKinds.monthlyPlan, 'PW-NONE'), t),
        throwsStateError,
      );
      await expectLater(
        re.actionNeeded(item('OTHER', parent), t),
        throwsArgumentError,
      );
      expect(resumeChildDecisionIdOf(parent, t), child);
    });
  });

  group('🆕 R409(미결 502) — 놓친 월말 계획을 늦게 세운다(M 의 판정 + T 의 금액)', () {
    const TradeDate t = TradeDate('2026-08-05');

    // T 앞 마지막 세션(08-04) 종가 = 월말의 1.25배(제한폭 안).
    void valuationBars([Database? on]) {
      final Database d = on ?? db;
      for (final Row r in d.select(
        "SELECT symbol, close FROM daily_prices WHERE trade_date = '2026-07-31'",
      )) {
        _bar(
          d,
          r['symbol'] as String,
          '2026-08-04',
          (r['close'] as num) * 1.25,
        );
      }
    }

    MonthlyRebalanceJob jh() => job(
      held: <LedgerHolding>[
        const LedgerHolding(P0sStrategyIds.sleeveB, '133690', 20),
      ],
    );

    Map<String, Object?> outputs(String planId) => jsonDecode(
      db.select(
            'SELECT outputs FROM plan_snapshot WHERE plan_id = ?',
            <Object?>[planId],
          ).single['outputs']
          as String,
    ) as Map<String, Object?>;

    List<Object?> sizes(Map<String, Object?> o) => <Object?>[
      for (final Object? x in o['targets']! as List<Object?>)
        <Object?>[
          (x! as Map<String, Object?>)['symbol'],
          (x as Map<String, Object?>)['side'],
          x['sizing'],
        ],
    ];

    test(
      '🔴 원 계획 자리에 한 번에 — 판정 · 만료 · 램프 달 = M · 집행 · 금액 = T(재개 child 와 같은 수량)',
      () async {
        // 견줄 값 — 제때 선 계획을 T 에 재판정한 child.
        await jh().run(_me);
        valuationBars();
        await jh().replanAsOf(
          _me,
          t,
          parentWorkId: 'PW-MONTH-END-2026-07-31',
          childDecisionId: 'PW-MONTH-END-2026-07-31#RESUME-2026-08-05',
          dueBy: const TradeDate('2026-08-31'),
        );
        final List<Object?> child = sizes(
          outputs('REBAL-2026-07-31#RESUME-2026-08-05'),
        );
        final List<Object?> onTime = sizes(outputs('REBAL-2026-07-31'));
        db.close();
        for (final FileSystemEntity f in template.listSync()) {
          if (f is File) {
            f.copySync('${dir.path}/${f.uri.pathSegments.last}');
          }
        }
        db = openLocalLedger(dir.path, RunMode.live);
        expect(_count(db, 'plan_snapshot'), 0);

        valuationBars();
        final MonthlyRebalanceReport r = await jh().run(_me, executionDay: t);
        expect(
          (r.created, r.planId, r.monthEnd, r.executionDay, r.monthIndex),
          (true, 'REBAL-2026-07-31', '2026-07-31', '2026-08-05', 1),
        );
        final Row p = db.select('SELECT * FROM plan_snapshot').single;
        expect(
          (p['as_of_trade_date'], p['expires_at']),
          ('2026-07-31', '2026-09-01'),
        );
        final Map<String, Object?> o = outputs('REBAL-2026-07-31');
        expect(
          (o['execution_day'], o['valuation_day']),
          ('2026-08-05', '2026-08-04'),
        );
        expect(sizes(o), child);
        expect(sizes(o), isNot(onTime));
        expect(
          db.select('SELECT regime_ref FROM decision_log').single['regime_ref'],
          '2026-07-31',
        );
        final Row w = db.select('SELECT * FROM planned_work').single;
        expect(
          (w['work_id'], w['state'], w['due_by']),
          ('PW-MONTH-END-2026-07-31', 'PLANNED', '2026-08-31'),
        );
        // 그날부터만 대상이 된다.
        final StoredPlanTargetSource source = StoredPlanTargetSource(db);
        expect(await source.targetsFor(const TradeDate('2026-08-04')), isEmpty);
        expect(await source.targetsFor(t), hasLength(r.targets.length));
        // 그날도 놓치면 다음 날 재판정이 이 계획에서 이어진다.
        for (final Row b in db.select(
          "SELECT symbol, close FROM daily_prices WHERE trade_date = '2026-08-04'",
        )) {
          _bar(db, b['symbol'] as String, '2026-08-05', b['close'] as double);
        }
        expect(
          await jh().replanAsOf(
            _me,
            const TradeDate('2026-08-06'),
            parentWorkId: 'PW-MONTH-END-2026-07-31',
            childDecisionId: 'PW-MONTH-END-2026-07-31#RESUME-2026-08-06',
            dueBy: const TradeDate('2026-08-31'),
          ),
          greaterThan(0),
        );
      },
    );

    // 🆕 R474(미결 705 ㉮ · 634 · 발주자 2026-12-30 «주문하게 바꿔») — 며칠 쉬었든 그날 아침에 막 세운 월말 계획은 낸다(늦은 계획과 같은 규칙).
    // 🔴 그대로인 것 — 관찰 날 0건 · 안전 정지 · 앞날에 세운 묵은 계획은 접는다.
    group('🆕 R474(미결 705 ㉮) — 사흘 넘게 쉰 폰을 계획하는 날 켜도 막 세운 계획은 접지 않는다', () {
      const TradeDate planDay = TradeDate('2026-08-03');
      const TradeDate dayAfter = TradeDate('2026-08-04');
      const String kept = '오늘 새로 세운 월말 계획대로 주문합니다.';
      late FakeResumeReevaluator reeval;
      setUp(() => reeval = FakeResumeReevaluator());

      // 그날 저녁 평가가 성공했다(쉰 날을 세는 기준).
      Future<void> evening(TradeDate day) {
        final DateTime at = DateTime.parse('${day.yyyyMmDd}T11:30:00Z');
        return SqliteJobRunLog(db).record(
          JobRunEntry(
            rid: 'rid-${day.yyyyMmDd}',
            checkName: 'live-auto-equity_snapshot',
            sessionDay: day,
            startedAtUtc: at,
            finishedAtUtc: at,
            status: JobRunStatus.success,
          ),
        );
      }

      // [planDay] 까지 거래일 [gap] 일을 쉬었다(폰이 꺼졌든 저녁 평가만 실패했든 재개는 똑같이 센다 — 미결 634).
      Future<void> offUntilPlanDay(int gap) {
        for (final Row b in db.select(
          "SELECT symbol, close FROM daily_prices WHERE trade_date = '2026-07-31' AND market = 'KR'",
        )) {
          _bar(db, b['symbol'] as String, '2026-08-03', b['close'] as double);
        }
        return evening(_kr.nthSessionBefore(planDay, gap + 1));
      }

      // 주문 잡 앞의 재개 점검 한 번(07:05 · 09:10 · 15:45 이 저마다 돈다).
      Future<ResumeJobReport> resume(
        TradeDate today, {
        OperatingMode op = OperatingMode.autoTrade,
      }) => ResumeJob(
        db,
        runMode: RunMode.live,
        operatingMode: op,
        kr: _kr,
        clock: _Clock(),
        ledger: SqliteOrderLedger(
          db,
          mode: RunMode.live,
          clock: _Clock(),
          kr: _kr,
        ),
        brokers: const <String, AccountBroker>{},
        accountByStrategy: const <String, String>{},
        fillCosts: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
        lease: FakeLeaseGate(),
        reevaluator: reeval,
        ladder: ResumeLadder.defaults,
        planMissedMonthEnd: (TradeDate m, TradeDate t) async {
          await jh().run(m, executionDay: t);
          return const <String>{};
        },
        recheckDelay: Duration.zero,
        sleep: (Duration d) async {},
      ).run(today);

      String? confirm(TradeDate day) => SqliteResumeRelease(
        db,
        runMode: RunMode.live,
        clock: _Clock(),
      ).confirm(decisionId: 'RSM-1', today: day);

      // 마지막 점검이 적은 까닭.
      Object? why() => db
          .select('SELECT reason_code FROM resume_item ORDER BY rowid')
          .last['reason_code'];
      String state() =>
          db.select('SELECT state FROM planned_work').single['state'] as String;
      bool halted() => SqliteResumeStore(db, clock: _Clock()).flagActive();
      Future<int> orders(TradeDate day) async =>
          (await StoredPlanTargetSource(db).targetsFor(day)).length;

      for (final int gap in <int>[3, 5]) {
        test('🔴 $gap거래일 쉬고 계획하는 날 아침에 켜면 = 08:00 에 막 세운 계획을 그날 낸다', () async {
          await offUntilPlanDay(gap);
          final ResumeJobReport early = await resume(planDay);
          expect(
            (early.mode, early.gapTradingDays, early.flagReleased),
            (ResumeMode.conservative, gap, true),
          );
          expect(early.headline, endsWith('새로 낼 주문은 없습니다.'));
          await jh().run(_me);
          final int all = await orders(planDay);
          expect((state(), all > 0), ('PLANNED', true));
          // 09:10 · 09:30(다시 하는 회차) · 15:45 — 몇 번을 봐도 접지도 · 다시 세우지도 않는다(다시 세우면 나간 주문을 또 산다).
          for (int i = 0; i < 3; i++) {
            final ResumeJobReport r = await resume(planDay);
            expect(
              (r.mode, r.items.length, r.haltReason, r.flagReleased),
              (ResumeMode.conservative, 0, null, true),
            );
            expect(r.headline, endsWith(kept));
            expect(r.alerts, isNot(contains(AlertCodes.plannedOrdersMissed)));
            expect((state(), await orders(planDay)), ('PLANNED', all));
          }
          expect(reeval.calls, isEmpty);
          expect(
            (_count(db, 'plan_snapshot'), _count(db, 'planned_work')),
            (1, 1),
          );
        });
      }

      test('같은 폰을 하루 늦게 켜도 = 그날 세운 늦은 계획을 그날 낸다(지금까지와 같다)', () async {
        await offUntilPlanDay(3);
        final ResumeJobReport early = await resume(dayAfter);
        expect(
          (early.mode, early.gapTradingDays),
          (ResumeMode.conservative, 4),
        );
        final ResumeJobReport r = await resume(dayAfter);
        expect(r.items, isEmpty);
        expect(r.headline, endsWith(kept));
        expect((state(), await orders(dayAfter) > 0), ('PLANNED', true));
      });

      test('🔴 앞날에 세운 묵은 계획은 지금처럼 접는다(그날 말한다)', () async {
        await offUntilPlanDay(3);
        await jh().run(_me);
        await resume(planDay);
        expect(state(), 'PLANNED');
        // 그날 주문이 못 나가고 저녁 평가도 실패했다 → 이튿날 이 계획은 전날 가격의 것이다.
        final ResumeJobReport next = await resume(dayAfter);
        expect((next.mode, next.gapTradingDays), (ResumeMode.conservative, 4));
        expect(why(), ResumeReasonCodes.conservativeDefer);
        expect(next.alerts, contains(AlertCodes.plannedOrdersMissed));
        expect((state(), await orders(dayAfter)), ('SUPERSEDED', 0));
        expect(reeval.calls, isEmpty);
      });

      for (final int gap in <int>[6, 10]) {
        test(
          '🔴 $gap거래일을 쉬었으면 = 켠 날은 관찰만(0건) · 이튿날은 전날 가격의 계획이라 접는다',
          () async {
            await offUntilPlanDay(gap);
            expect((await resume(planDay)).mode, ResumeMode.recoveryDry);
            await jh().run(_me);
            final ResumeJobReport first = await resume(planDay);
            expect(why(), ResumeReasonCodes.observing);
            expect(
              first.items.single.reevaluatedLine,
              '지금은 관찰만 하므로 주문하지 않습니다. 이 계획은 다음 정기 회차로 넘깁니다',
            );
            expect(
              first.alerts,
              isNot(contains(AlertCodes.plannedOrdersMissed)),
            );
            expect(
              (state(), await orders(planDay), halted()),
              ('BLOCKED', 0, true),
            );
            await evening(planDay);
            final ResumeJobReport next = await resume(dayAfter);
            expect(next.mode, ResumeMode.conservative);
            expect(why(), ResumeReasonCodes.conservativeDefer);
            expect(next.alerts, contains(AlertCodes.plannedOrdersMissed));
            expect((state(), await orders(dayAfter)), ('SUPERSEDED', 0));
          },
        );
      }

      test('관찰 하루(6거래일)를 전날 마쳤으면 = 계획하는 날은 보수로 잇고, 그날 막 세운 계획은 낸다', () async {
        await offUntilPlanDay(7);
        final ResumeJobReport dry = await resume(_me);
        expect((dry.mode, dry.gapTradingDays), (ResumeMode.recoveryDry, 6));
        await evening(_me);
        await jh().run(_me);
        expect(halted(), isTrue);
        final ResumeJobReport r = await resume(planDay);
        expect(
          (r.mode, r.items.length, halted()),
          (ResumeMode.conservative, 0, false),
        );
        expect(r.headline, endsWith(kept));
        expect((state(), await orders(planDay) > 0), ('PLANNED', true));
      });

      for (final bool planFirst in <bool>[true, false]) {
        test(
          '🔴 11거래일을 쉬어 안전 정지 = 그날 확인해도(계획 ${planFirst ? '뒤' : '앞'}) 그달 계획은 접는다',
          () async {
            await offUntilPlanDay(11);
            expect((await resume(planDay)).mode, ResumeMode.recoveryFull);
            if (planFirst) {
              await jh().run(_me);
              await resume(planDay);
              expect(
                (state(), await orders(planDay), halted()),
                ('BLOCKED', 0, true),
              );
            }
            expect(confirm(planDay), isNull);
            if (!planFirst) await jh().run(_me);
            final ResumeJobReport r = await resume(planDay);
            expect((r.mode, r.flagReleased), (ResumeMode.conservative, true));
            expect(why(), ResumeReasonCodes.conservativeDefer);
            expect(r.alerts, contains(AlertCodes.plannedOrdersMissed));
            expect((state(), await orders(planDay)), ('SUPERSEDED', 0));
          },
        );
      }

      void mismatch({required bool on}) => db.execute(
        on
            ? "INSERT INTO trading_block(flag_id, set_at, reason) VALUES ('RECON_MISMATCH', 'x', 'y')"
            : "UPDATE trading_block SET cleared_at = 'z', cleared_by = 'human' WHERE flag_id = 'RECON_MISMATCH'",
      );

      test('🔴 그날 잔고가 안 맞으면 멈춘 채 두고, 그날 안에 풀리면 그날 낸다', () async {
        await offUntilPlanDay(3);
        await jh().run(_me);
        mismatch(on: true);
        final ResumeJobReport stop = await resume(planDay);
        expect(
          (stop.haltReason, stop.flagReleased, halted()),
          (ResumeReasonCodes.reconMismatch, false, true),
        );
        expect(stop.headline, isNot(endsWith(kept)));
        mismatch(on: false);
        final ResumeJobReport r = await resume(planDay);
        expect((r.haltReason, halted()), (null, false));
        expect(r.headline, endsWith(kept));
        expect((state(), await orders(planDay) > 0), ('PLANNED', true));
      });

      test('🔴 잔고가 이튿날에야 풀리면 전날 가격의 계획이라 접는다', () async {
        await offUntilPlanDay(3);
        await jh().run(_me);
        mismatch(on: true);
        await resume(planDay);
        await evening(planDay);
        mismatch(on: false);
        final ResumeJobReport r = await resume(dayAfter);
        expect(r.mode, ResumeMode.conservative);
        expect((state(), await orders(dayAfter)), ('SUPERSEDED', 0));
        expect(r.alerts, contains(AlertCodes.plannedOrdersMissed));
      });

      test('투자 안내 모드는 지금처럼 막아 둔다', () async {
        await offUntilPlanDay(3);
        await jh().run(_me);
        final ResumeJobReport r = await resume(
          planDay,
          op: OperatingMode.advisory,
        );
        expect(r.haltReason, ResumeReasonCodes.advisoryPending);
        expect((state(), await orders(planDay)), ('BLOCKED', 0));
        // 그날 자동매매로 바꿔도 막아 둔 계획을 되살리지 않는다(지금까지와 같다).
        expect((await resume(planDay)).mode, ResumeMode.conservative);
        expect((state(), await orders(planDay)), ('SUPERSEDED', 0));
      });

      for (final int gap in <int>[1, 2]) {
        test('$gap거래일만 쉬었으면 = 지금처럼 그날 다시 판정한다', () async {
          await offUntilPlanDay(gap);
          await jh().run(_me);
          expect((await resume(planDay)).mode, ResumeMode.normal);
          expect(reeval.calls, hasLength(1));
        });
      }
    });

    test('🔴 T 앞 세션 종가가 없으면 실패(시세) · 아무것도 안 씀', () async {
      await expectLater(
        jh().run(_me, executionDay: t),
        throwsA(isA<MonthEndDataGapError>()),
      );
      for (final String x in <String>[
        'plan_snapshot',
        'rebalance_event',
        'decision_log',
        'planned_work',
      ]) {
        expect(_count(db, x), 0, reason: x);
      }
    });

    test('계획 날 그대로면 평소와 같은 계획 · 계획 날보다 앞 · 휴장 = ArgumentError', () async {
      await jh().run(_me, executionDay: const TradeDate('2026-08-03'));
      final Map<String, Object?> o = outputs('REBAL-2026-07-31');
      expect(o['execution_day'], '2026-08-03');
      expect(o.containsKey('valuation_day'), isFalse);
      for (final String bad in <String>['2026-07-31', '2026-08-08']) {
        await expectLater(
          jh().run(_me, executionDay: TradeDate(bad)),
          throwsArgumentError,
          reason: bad,
        );
      }
    });
  });

  group('🆕 R381 계획 종목의 종가가 비면 — 부분 계획 금지(R23 D4 · 미결 481 · 482)', () {
    const List<String> plan = <String>['0085P0', '133690', '214980', '411060'];

    void drop(String symbol, String day) => db.execute(
      "DELETE FROM daily_prices WHERE market = 'KR' AND symbol = ? AND trade_date = ?",
      <Object?>[symbol, day],
    );

    // 월말(07-31) 종가 — 뒷날에도 그대로 이어진 것으로 본다(눈금 끊김이 아니다).
    double monthEndClose(String symbol) =>
        (db.select(
                  "SELECT close FROM daily_prices WHERE symbol = ? AND trade_date = '2026-07-31'",
                  <Object?>[symbol],
                ).single['close']
                as num)
            .toDouble();

    Matcher gap(String reason) => throwsA(
      isA<MonthEndDataGapError>().having(
        (MonthEndDataGapError e) => e.reason,
        'r',
        reason,
      ),
    );

    List<Object?> wire(MonthlyRebalanceReport r) =>
        r.targets.map(orderTargetToJson).toList();

    for (final String s in plan) {
      test('🔴 $s 월말 종가 없음 = 실패(시세) · 아무것도 안 씀', () async {
        drop(s, '2026-07-31');
        await expectLater(
          job().run(_me),
          gap('종가 없음(2026-07-31): $s MISSING_ROW'),
        );
        for (final String t in <String>[
          'plan_snapshot',
          'rebalance_event',
          'decision_log',
          'planned_work',
        ]) {
          expect(_count(db, t), 0, reason: t);
        }
      });
    }

    test('🔴 가진 종목(계획 종목 밖)의 월말 종가 없음도 같은 실패', () async {
      await expectLater(
        job(held: const <LedgerHolding>[LedgerHolding('P0S_A', '229200', 7)])
            .run(_me),
        gap('종가 없음(2026-07-31): 229200 MISSING_ROW'),
      );
      expect(_count(db, 'plan_snapshot'), 0);
    });

    test('🔴 행은 있는데 원가 종가가 없음 · 전 세션 대비 60% 넘게 뜀 = 실패(D4 판정 그대로)', () async {
      db.execute(
        "UPDATE daily_prices SET close_unadj = NULL WHERE symbol = '411060' AND trade_date = '2026-07-31'",
      );
      await expectLater(
        job().run(_me),
        gap('종가 없음(2026-07-31): 411060 NO_RAW_CLOSE'),
      );
      _bar(db, '411060', '2026-07-31', 18000);
      _bar(db, '411060', '2026-07-30', 90000);
      await expectLater(
        job().run(_me),
        gap('종가 없음(2026-07-31): 411060 PRICE_JUMP'),
      );
      expect(_count(db, 'plan_snapshot'), 0);
    });

    test('빈 종가를 먼저 받아 채우면 평소와 같은 계획', () async {
      final List<Object?> usual = wire(await job().run(_me));
      db.execute('DELETE FROM planned_work_transition');
      db.execute('DELETE FROM planned_work');
      db.execute('DELETE FROM plan_snapshot');
      db.execute('DELETE FROM rebalance_event');
      db.execute('DELETE FROM decision_log');
      drop('133690', '2026-07-31');
      drop('411060', '2026-07-31');
      final _Refill refill = _Refill(
        onKr: () {
          _bar(db, '133690', '2026-07-31', 120000);
          _bar(db, '411060', '2026-07-31', 18000);
        },
      );
      expect(wire(await job(refill: refill).run(_me)), usual);
      expect(refill.calls, <String>['kr', 'us']);
    });

    test('🔴 미국 월말 값도 국면을 계산하기 앞에 받는다(481) · 끝내 없으면 실패(시세)', () async {
      const TradeDate aug = TradeDate('2026-08-31');
      void krBars() {
        for (final String s in plan) {
          _bar(db, s, '2026-08-31', monthEndClose(s));
        }
      }

      await expectLater(
        job(refill: _Refill(onKr: krBars)).run(aug),
        gap('월말 국면 준비 안 됨: 2026-08-31'),
      );
      final MonthlyRebalanceReport r = await job(
        refill: _Refill(
          onKr: krBars,
          onUs: () => SqliteMarketStore(db).insertBars(
            'US',
            MarketSymbols.gspc,
            const <PriceBar>[
              PriceBar(
                tradeDate: '2026-08-31',
                open: 6000,
                high: 6000,
                low: 6000,
                close: 6000,
                volume: 1,
              ),
            ],
            source: MarketDataSource.kis,
            fetchedAt: _seedAt,
          ),
        ),
      ).run(aug);
      expect((r.created, r.monthEnd), (true, '2026-08-31'));
    });

    test(
      '🔴 R463(미결 661) — 월말이 미국 휴장이면 그 앞 미국 세션 값이 있어야 계획이 선다(05-31 ← 05-28)',
      () async {
        const TradeDate may = TradeDate('2027-05-31');
        void gspc(String from, String to) => SqliteMarketStore(db).insertBars(
          'US',
          MarketSymbols.gspc,
          <PriceBar>[
            for (String d = from; d.compareTo(to) <= 0; d = plusDays(d, 1))
              if (_us.isSession(TradeDate(d)))
                PriceBar(
                  tradeDate: d,
                  open: 6000,
                  high: 6000,
                  low: 6000,
                  close: 6000,
                  volume: 1,
                ),
          ],
          source: MarketDataSource.kis,
          fetchedAt: _seedAt,
        );
        for (final String s in plan) {
          _bar(db, s, '2027-05-31', monthEndClose(s));
        }
        // 금요일(05-28) 값만 못 받았다 — 월요일(05-31)은 미국이 쉬어 새 값이 오지 않는다.
        gspc('2026-08-15', '2027-05-27');
        await expectLater(
          job(refill: _Refill()).run(may),
          gap('월말 국면 준비 안 됨: 2027-05-31'),
        );
        for (final String t in <String>[
          'plan_snapshot',
          'rebalance_event',
          'decision_log',
          'planned_work',
        ]) {
          expect(_count(db, t), 0, reason: t);
        }
        final MonthlyRebalanceReport r = await job(
          refill: _Refill(onUs: () => gspc('2027-05-28', '2027-05-28')),
        ).run(may);
        expect((r.created, r.monthEnd), (true, '2027-05-31'));
        expect(monthEndRegimeAt(db, '2027-05-31').$2, '2027-05-28');
      },
    );

    test('이미 있는 계획 · STOPPED = 받으러 가지 않는다', () async {
      await job().run(_me);
      final _Refill refill = _Refill();
      expect((await job(refill: refill).run(_me)).created, isFalse);
      db.execute('DELETE FROM planned_work_transition');
      db.execute('DELETE FROM planned_work');
      db.execute('DELETE FROM plan_snapshot');
      _snapshot(db, '2026-07-30', 'STOPPED');
      expect(
        (await job(refill: refill).run(_me)).skippedReason,
        'BREAKER_STOPPED',
      );
      expect(refill.calls, isEmpty);
    });

    test(
      '🔴 재개 재판정(child)도 같다 — 평가 종가가 비면 KR 만 받아 채우고 · 끝내 비면 실패 · child 0',
      () async {
        await job().run(_me);
        void valuation(Iterable<String> symbols) {
          for (final String s in symbols) {
            _bar(db, s, '2026-08-04', monthEndClose(s));
          }
        }

        Future<int> replan(PlanDataRefill r) => job(refill: r).replanAsOf(
          _me,
          const TradeDate('2026-08-05'),
          parentWorkId: 'PW-MONTH-END-2026-07-31',
          childDecisionId: 'PW-MONTH-END-2026-07-31#RESUME-2026-08-05',
          dueBy: const TradeDate('2026-08-31'),
        );
        int children() =>
            db
                    .select(
                      "SELECT COUNT(*) AS n FROM plan_snapshot WHERE plan_id LIKE '%#RESUME-%'",
                    )
                    .single['n']
                as int;

        valuation(plan.where((String s) => s != '411060'));
        await expectLater(
          replan(_Refill()),
          gap('종가 없음(2026-08-04): 411060 MISSING_ROW'),
        );
        expect(children(), 0);

        final _Refill refill = _Refill(
          onKr: () => valuation(<String>['411060']),
        );
        expect(await replan(refill), 4);
        expect(children(), 1);
        expect(refill.calls, <String>['kr']);
        // 같은 날 다시 = 있는 child 그대로(받으러 가지 않는다).
        expect(await replan(refill), 4);
        expect(refill.calls, <String>['kr']);
      },
    );
  });

  group('StoredPlanTargetSource(P8)', () {
    test('계획 없음 · 집행 첫날 전 · 만료 = 빈 목록 · 집행 첫날 ~ 만료 전 = 대상', () async {
      final StoredPlanTargetSource src = StoredPlanTargetSource(db);
      expect(await src.targetsFor(const TradeDate('2026-08-03')), isEmpty);
      final MonthlyRebalanceReport r = await job().run(_me);
      expect(await src.targetsFor(const TradeDate('2026-07-31')), isEmpty);
      expect(
        (await src.targetsFor(const TradeDate('2026-08-03')))
            .map(orderTargetToJson)
            .toList(),
        r.targets.map(orderTargetToJson).toList(),
      );
      expect(
        await src.targetsFor(const TradeDate('2026-08-31')),
        hasLength(r.targets.length),
      );
      expect(await src.targetsFor(const TradeDate('2026-09-01')), isEmpty);
    });

    test('🔴 이미 낸 대상 = 빠진다(논리 id@집행일 · 종목 · 방향) · 같은 논리 id 의 다른 종목 · 앞이 같은 다른 id = 남는다', () async {
      final MonthlyRebalanceReport r = await job().run(_me);
      final Map<String, List<OrderTarget>> byId = <String, List<OrderTarget>>{};
      for (final OrderTarget t in r.targets) {
        byId.putIfAbsent(t.logicalDecisionId, () => <OrderTarget>[]).add(t);
      }
      final List<OrderTarget> shared = byId.values.firstWhere(
        (List<OrderTarget> l) => l.length > 1,
      );
      final OrderTarget gone = shared.first;
      void intent(String id, String decision, String symbol, String side) =>
          db.execute(
            'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
            "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
            "'2026-08-03', 'KR', 'main', ?, ?, ?, ?, 'LIMIT', 1, 'SUBMITTED', 'c', 'x', 'LIVE')",
            <Object?>[id, 'k$id', gone.strategyId, decision, symbol, side],
          );
      intent(
        'i1',
        '${gone.logicalDecisionId}@2026-08-03',
        gone.symbol,
        gone.side.wire,
      );
      intent(
        'i2',
        '${gone.logicalDecisionId}X@2026-08-03',
        shared[1].symbol,
        shared[1].side.wire,
      );
      final List<OrderTarget> left = await StoredPlanTargetSource(db)
          .targetsFor(const TradeDate('2026-08-04'));
      expect(left, hasLength(r.targets.length - 1));
      expect(
        left.any(
          (OrderTarget t) =>
              t.logicalDecisionId == gone.logicalDecisionId &&
              t.symbol == gone.symbol,
        ),
        isFalse,
      );
      expect(
        left.any(
          (OrderTarget t) =>
              t.logicalDecisionId == gone.logicalDecisionId &&
              t.symbol == shared[1].symbol,
        ),
        isTrue,
      );
    });
  });

  group('🆕 E11g — 계층 B 단계(R50 T1 · T8)', () {
    const TierBCard card = TierBCard(
      b1R12mFloor: -0.15,
      b2DdFloor: -0.05,
      b3TuwMonths: 31,
    );
    void strategies() {
      for (final String id in <String>[
        P0sStrategyIds.sleeveB,
        P0sStrategyIds.sleeveC,
      ]) {
        db.execute(
          'INSERT INTO strategy_state_current(strategy_id, state, since, capital_cap) VALUES (?, ?, ?, 1.0)',
          <Object?>[id, 'ACTIVE', '2026-01-02'],
        );
      }
    }

    void snap(String day, double equity) => db.execute(
      'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, mode) '
      "VALUES (?, ?, 0, ?, ?, 0, 'LIVE')",
      <Object?>[day, equity, equity, equity],
    );

    test('카드 미등록(주입 null) → 계획은 만들고 판정 행 0 · 보고 «카드 없음»', () async {
      strategies();
      final MonthlyRebalanceReport r = await job(tierBCard: () => null)
          .run(_me);
      expect(r.created, isTrue);
      expect(r.tierB!.cardMissing, isTrue);
      expect(r.tierB!.judgedMonth, '2026-07');
      expect(r.toString(), contains('카드 없음'));
      expect(_count(db, 'tier_b_judgement'), 0);
    });

    test(
      '🆕 기본 = P0S 확정 카드(R158) → 판정 · DD −10% 는 B2(−24%) 안 = 전환 0',
      () async {
        strategies();
        snap('2026-06-30', 100);
        snap('2026-07-31', 90);
        final MonthlyRebalanceReport r = await job().run(_me);
        expect(r.created, isTrue);
        expect(r.tierB!.cardMissing, isFalse);
        expect(r.tierB!.judged, <String>[
          P0sStrategyIds.sleeveB,
          P0sStrategyIds.sleeveC,
        ]);
        expect(r.tierB!.transitioned, isEmpty);
        expect(_count(db, 'tier_b_judgement'), 2);
      },
    );

    test('카드 등록 → 저장 뒤 판정 · 전 전략 행 · ACTIVE → PROBATION', () async {
      strategies();
      snap('2026-06-30', 100);
      snap('2026-07-31', 90);
      final MonthlyRebalanceReport r = await job(tierBCard: () => card)
          .run(_me);
      expect(r.created, isTrue);
      expect(r.tierB!.judged, <String>[
        P0sStrategyIds.sleeveB,
        P0sStrategyIds.sleeveC,
      ]);
      expect(r.tierB!.transitioned, r.tierB!.judged);
      expect(_count(db, 'tier_b_judgement'), 2);
      expect(_count(db, 'plan_snapshot'), 1);
    });

    test('🔴 판정 실패 = 월말 잡 실패 · 계획은 남는다 → 다시 돌리면 판정만', () async {
      strategies();
      snap('2026-06-30', 100);
      await expectLater(
        job(tierBCard: () => card).run(_me),
        throwsA(
          isA<MonthlyRebalanceError>().having(
            (MonthlyRebalanceError e) => e.reason,
            'reason',
            '계층 B: 2026-07 스냅숏 없음',
          ),
        ),
      );
      expect(_count(db, 'plan_snapshot'), 1);
      expect(_count(db, 'rebalance_event'), 1);
      expect(_count(db, 'tier_b_judgement'), 0);

      snap('2026-07-31', 99);
      final MonthlyRebalanceReport again = await job(tierBCard: () => card)
          .run(_me);
      expect(again.created, isFalse);
      expect(again.tierB!.judged, hasLength(2));
      expect(again.tierB!.transitioned, isEmpty);
      expect(_count(db, 'plan_snapshot'), 1);
      expect(_count(db, 'tier_b_judgement'), 2);

      final MonthlyRebalanceReport third = await job(tierBCard: () => card)
          .run(_me);
      expect(third.tierB!.judged, isEmpty);
      expect(_count(db, 'tier_b_judgement'), 2);
    });

    test(
      '🆕 R507(미결 782 ⓐ) — 월말 저녁 평가 뒤에 시작한 원장 = 성공 · 계획 · 판정 행 · 다시 돌려도 성공',
      () async {
        strategies();
        // 2026-07-31 20:31 KST.
        db.execute(
          'INSERT INTO mode_transition(transition_id, axis, mode, exec_policy, decision_id, committed_at) '
          "VALUES ('MT-000001', 'RUN_MODE', ?, 'EXECUTE', 'D-1', '2026-07-31T11:31:00.000Z')",
          <Object?>[RunMode.live.wire],
        );
        final MonthlyRebalanceReport r = await job().run(_me);
        expect(r.created, isTrue);
        expect(r.tierB!.judged, hasLength(2));
        expect(_count(db, 'plan_snapshot'), 1);
        expect(_count(db, 'tier_b_judgement'), 2);
        expect((await job().run(_me)).created, isFalse);
      },
    );
  });

  // ── 🆕 R247(R50 T10) — 판정이 계획 앞 · 전이 달 계획부터 상한 · A 축소 매도 ──
  group('🆕 R247 계층 B 상한 → 계획', () {
    const TierBCard breach = TierBCard(
      b1R12mFloor: -0.15,
      b2DdFloor: -0.05,
      b3TuwMonths: 31,
    );
    void seed() {
      for (final String id in <String>[
        P0sStrategyIds.sleeveA,
        P0sStrategyIds.sleeveB,
        P0sStrategyIds.sleeveC,
        P0sStrategyIds.pot,
      ]) {
        db.execute(
          'INSERT INTO strategy_state_current(strategy_id, state, since, capital_cap) VALUES (?, ?, ?, 1.0)',
          <Object?>[id, 'ACTIVE', '2026-01-02'],
        );
      }
      for (final (String day, double eq) in <(String, double)>[
        ('2026-06-30', 100),
        ('2026-07-31', 90),
      ]) {
        db.execute(
          'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, mode) '
          "VALUES (?, ?, 0, ?, ?, 0, 'LIVE')",
          <Object?>[day, eq, eq, eq],
        );
      }
    }

    const List<LedgerHolding> held = <LedgerHolding>[
      LedgerHolding('P0S_A', '0085P0', 7),
      LedgerHolding('P0S_B', '133690', 100),
    ];
    Map<String, Object?> outputs() => jsonDecode(
      db
              .select(
                "SELECT outputs FROM plan_snapshot WHERE kind = 'REBALANCE'",
              )
              .single['outputs']
          as String,
    ) as Map<String, Object?>;

    test('🔴 판정이 계획 앞 — 전이한 달의 계획에 상한(risk_caps) · B 축소 · A 축소 매도(RISK-P0S_A · 보유 7 → 4주 매도)', () async {
      seed();
      final MonthlyRebalanceReport r = await job(
        held: held,
        tierBCard: () => breach,
      ).run(_me);
      expect(r.created, isTrue);
      expect(r.tierB!.transitioned, hasLength(4));
      expect(outputs()['risk_caps'], <String, Object?>{
        'A': 0.5,
        'B': 0.5,
        'POT': 0.5,
      });
      final OrderTarget trim = r.targets.singleWhere(
        (OrderTarget t) => t.strategyId == P0sStrategyIds.sleeveA,
      );
      expect(
        (trim.logicalDecisionId, trim.symbol, trim.side),
        ('RISK-P0S_A-0085P0-2026-07-31', '0085P0', OrderSide.sell),
      );
      expect((trim.sizing as ShareSizing).shares, 4);
      expect(
        r.targets.where(
          (OrderTarget t) =>
              t.logicalDecisionId == 'BAND-B-2026-07-31' &&
              t.side == OrderSide.sell,
        ),
        isNotEmpty,
      );
      // 저장된 대상 = 보고 대상(축소 매도 포함) · 행 1개씩.
      expect((outputs()['targets']! as List<Object?>).length, r.targets.length);
      expect(_count(db, 'plan_snapshot'), 1);
    });

    test(
      '상한 없음(판정은 했으나 안 걸림) = risk_caps 없음 · A 축소 0 · B 축소 0(램프 중)',
      () async {
        seed();
        final MonthlyRebalanceReport r = await job(held: held)
            .run(_me); // P0S 카드 = −10% 안 걸림
        expect(r.tierB!.transitioned, isEmpty);
        expect(outputs().containsKey('risk_caps'), isFalse);
        expect(
          r.targets.where(
            (OrderTarget t) =>
                t.strategyId == P0sStrategyIds.sleeveA ||
                t.logicalDecisionId.startsWith('BAND-B-'),
          ),
          isEmpty,
        );
      },
    );

    test('카드 없음 = 판정 0 · 상한 1 · 계획은 평소대로', () async {
      seed();
      final MonthlyRebalanceReport r = await job(
        held: held,
        tierBCard: () => null,
      ).run(_me);
      expect(r.tierB!.cardMissing, isTrue);
      expect(outputs().containsKey('risk_caps'), isFalse);
    });

    test('🔴 판정 실패여도 계획은 저장(상한 = 이미 있던 값) 뒤 실패 · 다시 돌리면 판정만', () async {
      seed();
      db.execute("DELETE FROM equity_snapshot WHERE trade_date = '2026-07-31'");
      await expectLater(
        job(held: held, tierBCard: () => breach).run(_me),
        throwsA(isA<MonthlyRebalanceError>()),
      );
      expect(_count(db, 'plan_snapshot'), 1);
      expect(outputs().containsKey('risk_caps'), isFalse);
      expect(_count(db, 'tier_b_judgement'), 0);
    });

    test('🆕 R259 G-3 🔴 판정 실패 뒤 저장된 계획 → 다시 돌려 전이가 나면 = 보고 «계획 상한 미반영» · 이미 상한이 실린 계획 · 전이 없음 = 표시 0', () async {
      seed();
      db.execute("DELETE FROM equity_snapshot WHERE trade_date = '2026-07-31'");
      await expectLater(
        job(held: held, tierBCard: () => breach).run(_me),
        throwsA(isA<MonthlyRebalanceError>()),
      );
      db.execute(
        'INSERT INTO equity_snapshot(trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, mode) '
        "VALUES ('2026-07-31', 90, 0, 90, 90, 0, 'LIVE')",
      );
      final MonthlyRebalanceReport again = await job(
        held: held,
        tierBCard: () => breach,
      ).run(_me);
      expect(again.created, isFalse);
      expect(again.tierB!.transitioned, hasLength(4));
      expect(again.capsStale, isTrue);
      expect(again.toString(), contains('계획 상한 미반영'));
      // 같은 달 또 돌림 = 이미 판정 · 전이 0 → 표시 0.
      final MonthlyRebalanceReport third = await job(
        held: held,
        tierBCard: () => breach,
      ).run(_me);
      expect(third.capsStale, isFalse);
    });

    test('🆕 R259 G-3 — 다시 돌려 또 전이가 나도 저장된 계획 상한 = 지금 상한이면 표시 0', () async {
      seed();
      await job(held: held, tierBCard: () => breach).run(_me);
      expect(outputs()['risk_caps'], isNotNull);
      // 판정만 되돌린다(계획은 상한 0.5 가 실린 채) → 다시 돌리면 같은 전이 · 같은 상한.
      db.execute("DELETE FROM tier_b_judgement WHERE judged_month = '2026-07'");
      db.execute(
        "DELETE FROM strategy_state_log WHERE log_id LIKE 'TIERB-2026-07-%'",
      );
      db.execute(
        "UPDATE strategy_state_current SET state = 'ACTIVE', capital_cap = 1.0",
      );
      final MonthlyRebalanceReport again = await job(
        held: held,
        tierBCard: () => breach,
      ).run(_me);
      expect(again.created, isFalse);
      expect(again.tierB!.transitioned, hasLength(4));
      expect(again.capsStale, isFalse);
    });

    test('🆕 R259 G-3 — 판정이 계획 앞에서 전이 · 상한 실림 = 표시 0', () async {
      seed();
      final MonthlyRebalanceReport r = await job(
        held: held,
        tierBCard: () => breach,
      ).run(_me);
      expect(r.tierB!.transitioned, hasLength(4));
      expect(r.capsStale, isFalse);
    });

    // 🆕 R409 — 늦게 세운 계획은 T 앞 세션(08-04) 종가로 센다(재료 = 월말 수정주가 11,400 의 1.25배).
    for (final (String name, TradeDate? exec, int close)
        in <(String, TradeDate?, int)>[
          ('월말 종가 12,000', null, 12000),
          ('🆕 R409 늦게 세움 · 08-04 종가 14,250', TradeDate('2026-08-05'), 14250),
        ]) {
      test(
        '🆕 R259 G-5 🔴 전이 달 weights_after = A 축소 매도(4주 × $name) 만큼 A → C(계획 · rebalance_event 같은 값 · 합 1)',
        () async {
          seed();
          if (exec != null) {
            for (final Row b in db.select(
              "SELECT symbol, close FROM daily_prices WHERE trade_date = '2026-07-31'",
            )) {
              _bar(
                db,
                b['symbol'] as String,
                '2026-08-04',
                (b['close'] as num) * 1.25,
              );
            }
          }
          await job(
            held: held,
            tierBCard: () => breach,
          ).run(_me, executionDay: exec);
          final Map<String, Object?> o = outputs();
          Map<String, double> weights(Object? j) => <String, double>{
            for (final Object? e in j! as List<Object?>)
              (e! as Map<String, Object?>)['sleeve']! as String:
                  ((e as Map<String, Object?>)['weight']! as num).toDouble(),
          };
          final Map<String, double> after = weights(o['weights_after']);
          // 계획기 after 상태로 다시 센 «축소 전» 비중(sleeveWeightsOf 와 같은 셈).
          final Map<String, Object?> st = o['after']! as Map<String, Object?>;
          Decimal p(Object? v) =>
              v == null ? Decimal.zero : Decimal.parse(v as String);
          Decimal sum(Object? m) => (m! as Map<String, Object?>).values.fold(
            Decimal.zero,
            (Decimal x, Object? y) => x + p(y),
          );
          final Decimal total = p(st['total_equity']);
          final Decimal b = sum(st['b_assets']) + p(st['b_parking']);
          final Decimal c =
              p(st['c_bond']) +
              p(st['c_gold']) +
              p(st['b_parking_reclassified']) +
              p(st['krw_cash']) +
              p(st['reserved_krw']);
          final Decimal pot = p(st['pot_cash']) + sum(st['pot_assets']);
          final double t = total.toDouble();
          final double shift = 4 * close / t;
          expect(
            after['A'],
            closeTo((total - b - c - pot).toDouble() / t - shift, 1e-12),
          );
          expect(after['C'], closeTo(c.toDouble() / t + shift, 1e-12));
          expect(after['B'], closeTo(b.toDouble() / t, 1e-12));
          expect(
            after.values.fold(0.0, (double x, double y) => x + y),
            closeTo(1, 1e-9),
          );
          final Row e = db
              .select('SELECT weights_after FROM rebalance_event')
              .single;
          expect(weights(jsonDecode(e['weights_after'] as String)), after);
        },
      );
    }
  });

  group('🆕 R259 리뷰 3차 카드 ② — 계획 대상 «냄» 판정(G-U1 · G-1)', () {
    const DraftConfig draftCfg = DraftConfig(
      limitOffsetPct: 0.005,
      buyCostRate: 0.00015,
      accountByStrategy: <String, String>{
        P0sStrategyIds.sleeveA: 'isa',
        P0sStrategyIds.sleeveB: 'pension',
        P0sStrategyIds.sleeveC: 'main',
      },
    );
    final DraftQuote quote = DraftQuote(
      previousClose: Decimal.parse('120000'),
      tickSize: Decimal.parse('5'),
      upperLimit: Decimal.parse('156000'),
      lowerLimit: Decimal.parse('84000'),
    );
    const Map<(String, String), int> holdings = <(String, String), int>{
      (P0sStrategyIds.sleeveA, '0085P0'): 7,
      (P0sStrategyIds.sleeveB, '133690'): 100,
    };
    OrderTarget target(
      String logical,
      String strategy,
      String symbol,
      OrderSide side,
      OrderSizing sizing,
    ) => OrderTarget(
      logicalDecisionId: logical,
      strategyId: strategy,
      symbol: symbol,
      side: side,
      sizing: sizing,
      instrument: InstrumentKind.etf,
    );
    // 월말 계획을 만든 뒤 대상만 갈아 끼운다(계획 · planned_work 행은 진짜 잡이 쓴 것).
    Future<void> planWith(List<OrderTarget> targets) async {
      await job().run(_me);
      final Row p = db
          .select(
            "SELECT plan_id, outputs FROM plan_snapshot WHERE kind = 'REBALANCE'",
          )
          .single;
      final Map<String, Object?> o =
          jsonDecode(p['outputs'] as String) as Map<String, Object?>;
      o['targets'] = <Object?>[
        for (final OrderTarget t in targets) orderTargetToJson(t),
      ];
      db.execute(
        'UPDATE plan_snapshot SET outputs = ? WHERE plan_id = ?',
        <Object?>[jsonEncode(o), p['plan_id']],
      );
    }

    // 그 세션 kr_order 와 같은 축: 계획 출처 → 초안(순매매) → 의도 행(상태 [status]).
    Future<List<OrderIntentDraft>> session(
      String day, {
      String status = 'SUBMITTED',
      String? error,
      (String, String?) Function(OrderIntentDraft)? outcome,
      bool Function(OrderIntentDraft)? held,
    }) async {
      final TradeDate d = TradeDate(day);
      final List<OrderTarget> ts = await StoredPlanTargetSource(db)
          .targetsFor(d);
      final DraftResult r = draftOrders(
        ts,
        executionDate: d,
        quotes: <String, DraftQuote>{
          for (final OrderTarget t in ts) t.symbol: quote,
        },
        holdings: holdings,
        config: draftCfg,
      );
      for (final OrderIntentDraft x in r.drafts) {
        // 보류 · 예수금 축소 0주 = 행을 남기지 않는다(`runOrderBatch` 의 held · shortfalls).
        if (held?.call(x) ?? false) continue;
        db.execute(
          'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
          'decision_id, symbol, side, order_type, quantity, status, error_message, config_hash, updated_at, mode) VALUES '
          "(?, ?, ?, ?, 'KR', ?, ?, ?, ?, ?, 'LIMIT', ?, ?, ?, 'c', 'x', 'LIVE')",
          <Object?>[
            'I-${x.idempotencyKey}',
            x.idempotencyKey,
            '${day}T00:10:00Z',
            day,
            x.account,
            x.strategyId,
            x.decisionId,
            x.symbol,
            x.side.wire,
            x.quantity,
            outcome?.call(x).$1 ?? status,
            outcome == null ? error : outcome(x).$2,
          ],
        );
      }
      return r.drafts;
    }

    test('🔴 G-U1 이틀 연속 — 같은 (계좌 · 종목) 대상 둘(반대 방향)이 상계된 의도 B-SMA+BAND-B@d1 = 두 대상 다 «냄» · d2 · d3 재발주 0 · planned_work DONE', () async {
      await planWith(<OrderTarget>[
        target(
          'BAND-B-2026-07-31',
          P0sStrategyIds.sleeveB,
          '133690',
          OrderSide.sell,
          const ShareSizing(10),
        ),
        target(
          'B-SMA-2026-07-31',
          P0sStrategyIds.sleeveB,
          '133690',
          OrderSide.buy,
          const ShareSizing(4),
        ),
        target(
          'C-REBAL-2026-07-31',
          P0sStrategyIds.sleeveC,
          '0085P0',
          OrderSide.buy,
          const ShareSizing(3),
        ),
      ]);
      final List<OrderIntentDraft> d1 = await session('2026-08-03');
      expect(
        d1
            .map((OrderIntentDraft x) => (x.decisionId, x.side, x.quantity))
            .toSet(),
        <(String, OrderSide, int)>{
          ('B-SMA-2026-07-31+BAND-B-2026-07-31@2026-08-03', OrderSide.sell, 6),
          ('C-REBAL-2026-07-31@2026-08-03', OrderSide.buy, 3),
        },
      );
      expect(await session('2026-08-04'), isEmpty);
      expect(await session('2026-08-05'), isEmpty);
      expect(
        await SqlitePlannedWorkStore(
          db,
          carry: _NoCarry(),
          clock: _Clock(),
        ).settle(const TradeDate('2026-08-04')),
        1,
      );
    });

    test('planTargetIssued — 결합 조각 · 단일 · 앞이 같은 다른 id(`…X`) · 재개 child(`#R`) · 다른 종목 · 단일 id 반대 방향 = 구분', () {
      void intent(String id, String decision, String symbol, String side) =>
          db.execute(
            'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
            "decision_id, symbol, side, order_type, quantity, status, config_hash, updated_at, mode) VALUES (?, ?, 'x', "
            "'2026-08-03', 'KR', 'pension', 'P0S_B', ?, ?, ?, 'LIMIT', 1, 'SUBMITTED', 'c', 'x', 'LIVE')",
            <Object?>[id, 'k$id', decision, symbol, side],
          );
      OrderTarget t(
        String logical, {
        String symbol = '133690',
        OrderSide side = OrderSide.sell,
      }) => target(
        logical,
        P0sStrategyIds.sleeveB,
        symbol,
        side,
        const ShareSizing(1),
      );
      intent('i1', 'A-1+B-SMA-M+Z-9@2026-08-03', '133690', 'BUY');
      intent('i2', 'SOLO-1@2026-08-03', '133690', 'SELL');
      expect(planTargetIssued(db, t('B-SMA-M')), isTrue); // 결합 가운데 · 반대 방향
      expect(planTargetIssued(db, t('A-1')), isTrue); // 결합 첫 조각
      expect(planTargetIssued(db, t('Z-9')), isTrue); // 결합 끝 조각
      expect(planTargetIssued(db, t('B-SMA')), isFalse); // 조각의 앞부분
      expect(planTargetIssued(db, t('SMA-M')), isFalse); // 조각의 뒷부분
      expect(
        planTargetIssued(db, t('B-SMA-M#R2026-08-05')),
        isFalse,
      ); // 재개 child
      expect(planTargetIssued(db, t('B-SMA-M', symbol: '411060')), isFalse);
      expect(planTargetIssued(db, t('SOLO-1')), isTrue);
      expect(planTargetIssued(db, t('SOLO-1', side: OrderSide.buy)), isFalse);
      expect(planTargetIssued(db, t('SOLO')), isFalse);
    });

    test('🆕 R435 🔴 한 주도 못 사고 «매도가 덜 팔려 못 산 몫»만 적힌 대상 = «냄» — 내는 곳은 이월 하나다(계획과 이월이 둘 다 내지 않는다)', () async {
      const TradeDate day = TradeDate('2026-08-03');
      db.execute(
        'INSERT INTO order_intents(intent_id, idempotency_key, created_at, trade_date, market, account, strategy_id, '
        'decision_id, symbol, side, order_type, quantity, status, error_message, config_hash, updated_at, mode) VALUES '
        "('u1', 'ku1', 'x', ?, 'KR', 'general', ?, ?, '0085P0', 'BUY', 'LIMIT', 3, 'SKIPPED', ?, 'c', 'x', 'LIVE')",
        <Object?>[
          day.yyyyMmDd,
          P0sStrategyIds.sleeveC,
          'C-REBAL-2026-07-31@${day.yyyyMmDd}#SELL_UNFILLED',
          '${kSellUnfilledPrefix}3주 가운데 3주 — 까닭',
        ],
      );
      expect(
        planTargetIssued(
          db,
          target(
            'C-REBAL-2026-07-31',
            P0sStrategyIds.sleeveC,
            '0085P0',
            OrderSide.buy,
            const ShareSizing(3),
          ),
        ),
        isTrue,
      );
      final CarryPlan next = await carryOverOn(
        SqliteOrderLedger(db, mode: RunMode.live, clock: _Clock(), kr: _kr),
        today: const TradeDate('2026-08-04'),
        kr: _kr,
      );
      expect(
        <(String, Object)>[
          for (final OrderTarget t in next.targets)
            (t.symbol, (t.sizing as ShareSizing).shares),
        ],
        <(String, Object)>[('0085P0', 3)],
      );
    });

    test('🔴 G-1 A 축소(RISK-P0S_A) 거부(REJECTED) = 다음 세션 다시(새 키 @d2) · 건너뜀(SKIPPED) = 그대로 «냄» · 다른 대상 거부 = 지금처럼 «냄»', () async {
      final OrderTarget trim = sleeveACapTrim(
        symbol: '0085P0',
        heldShares: 7,
        capA: 0.5,
        judgmentDate: _me,
      )!;
      await planWith(<OrderTarget>[
        trim,
        target(
          'C-REBAL-2026-07-31',
          P0sStrategyIds.sleeveC,
          '0085P1',
          OrderSide.buy,
          const ShareSizing(3),
        ),
      ]);
      final List<OrderIntentDraft> d1 = await session(
        '2026-08-03',
        status: 'REJECTED',
      );
      expect(d1, hasLength(2));
      final List<OrderIntentDraft> d2 = await session(
        '2026-08-04',
        status: 'SKIPPED',
      );
      expect(
        d2
            .map((OrderIntentDraft x) => (x.decisionId, x.side, x.quantity))
            .toList(),
        <(String, OrderSide, int)>[
          ('RISK-P0S_A-0085P0-2026-07-31@2026-08-04', OrderSide.sell, 4),
        ],
      );
      expect(await session('2026-08-05'), isEmpty);
    });

    group('🆕 R424(미결 529) — 브로커를 부르기 전에 멈춘 A 축소 매도는 다음 세션에 다시 낸다', () {
      Future<List<String>> secondDay(String status, String? error) async {
        await planWith(<OrderTarget>[
          sleeveACapTrim(
            symbol: '0085P0',
            heldShares: 7,
            capA: 0.5,
            judgmentDate: _me,
          )!,
          target(
            'C-REBAL-2026-07-31',
            P0sStrategyIds.sleeveC,
            '0085P1',
            OrderSide.buy,
            const ShareSizing(3),
          ),
        ]);
        expect(
          await session('2026-08-03', status: status, error: error),
          hasLength(2),
        );
        return <String>[
          for (final OrderIntentDraft x in await session('2026-08-04'))
            x.decisionId,
        ];
      }

      for (final String error in <String>[
        kNeverSubmittedMessage,
        'KILL_SWITCH',
        kLeaseInvalidCode,
      ]) {
        test('🔴 SKIPPED «$error» = 다시(축소 하나만 · 다른 대상은 지금처럼 «냄»)', () async {
          expect(await secondDay('SKIPPED', error), <String>[
            'RISK-P0S_A-0085P0-2026-07-31@2026-08-04',
          ]);
        });
      }

      for (final (String status, String? error) in <(String, String?)>[
        ('SKIPPED', 'DRY_RUN'),
        ('SKIPPED', 'SAF-104: 축소 후 0주(SAF-402)'),
        ('SKIPPED', null),
        ('RESERVED', null),
        ('SUBMITTING', null),
        ('UNKNOWN', 'SUBMIT_INTERRUPTED: 접수 도중에 앱이 멈췄다'),
        ('SUBMITTED', null),
        ('EXPIRED', null),
        ('FILLED', null),
      ]) {
        test('🔴 $status «$error» = 다시 내지 않는다(두 번 팔지 않는다)', () async {
          expect(await secondDay(status, error), isEmpty);
        });
      }

      test('다시 낸 것이 나갔으면 거기서 끝난다(셋째 날 0)', () async {
        expect(
          await secondDay('SKIPPED', kNeverSubmittedMessage),
          hasLength(1),
        );
        expect(await session('2026-08-05'), isEmpty);
      });

      test(
        '🔴 접수 전에 끊긴 채(RESERVED) 그날 마감을 지났다 = 계획을 끝내지 않는다 → 다음 세션에 다시 낸다',
        () async {
          final SqlitePlannedWorkStore store = SqlitePlannedWorkStore(
            db,
            carry: _NoCarry(),
            clock: _Clock(),
          );
          String state() =>
              db.select('SELECT state FROM planned_work').single['state']
                  as String;
          expect(await secondDay('RESERVED', null), isEmpty);
          expect(await store.settle(const TradeDate('2026-08-03')), 0);
          expect(state(), 'PLANNED');
          // 다음 날 재개가 «나가지 않았다»로 닫는다 → 축소만 다시 낸다.
          db.execute(
            "UPDATE order_intents SET status = 'SKIPPED', error_message = ?",
            <Object?>[kNeverSubmittedMessage],
          );
          expect(
            (await session('2026-08-05'))
                .map((OrderIntentDraft x) => x.decisionId),
            <String>['RISK-P0S_A-0085P0-2026-07-31@2026-08-05'],
          );
          expect(await store.settle(const TradeDate('2026-08-05')), 1);
          expect(state(), 'DONE');
        },
      );

      test('다시 내지 않는 대상이 접수 전에 끊긴 것 = 전과 같다(계획은 끝난다)', () async {
        await secondDay('RESERVED', null);
        db.execute(
          "UPDATE order_intents SET status = 'FILLED' WHERE decision_id LIKE 'RISK-%'",
        );
        expect(
          await SqlitePlannedWorkStore(
            db,
            carry: _NoCarry(),
            clock: _Clock(),
          ).settle(const TradeDate('2026-08-03')),
          1,
        );
      });
    });

    group('🆕 R384(미결 488) — 막혀서 한 건도 못 나간 계획은 끝난 것이 아니다', () {
      Future<void> twoBuys() => planWith(<OrderTarget>[
        target(
          'B-SMA-2026-07-31',
          P0sStrategyIds.sleeveB,
          '133690',
          OrderSide.buy,
          const ShareSizing(4),
        ),
        target(
          'C-REBAL-2026-07-31',
          P0sStrategyIds.sleeveC,
          '0085P0',
          OrderSide.buy,
          const ShareSizing(3),
        ),
      ]);
      SqlitePlannedWorkStore store() =>
          SqlitePlannedWorkStore(db, carry: _NoCarry(), clock: _Clock());
      String state() =>
          db.select('SELECT state FROM planned_work').single['state'] as String;

      for (final (String status, String error) in <(String, String)>[
        ('REJECTED', 'SAF-407: RECON_MISMATCH'),
        ('REJECTED', 'LEASE_INVALID'),
        ('SKIPPED', 'KILL_SWITCH'),
      ]) {
        test(
          '🔴 전부 막힘($status $error) = PLANNED 로 남는다 · 🔴 월말 금액 그대로 다시 내지는 않는다(R76) · 기한 뒤 EXPIRED',
          () async {
            await twoBuys();
            expect(
              await session('2026-08-03', status: status, error: error),
              hasLength(2),
            );
            expect(await store().settle(const TradeDate('2026-08-03')), 0);
            expect(state(), 'PLANNED');
            expect(await session('2026-08-04'), isEmpty);
            expect(await store().settle(const TradeDate('2026-08-04')), 0);
            expect(await store().settle(const TradeDate('2026-09-01')), 1);
            expect(state(), 'EXPIRED');
          },
        );
      }

      for (final (String status, String? error) in <(String, String?)>[
        ('REJECTED', 'SAF-402: 한도 위반'),
        ('REJECTED', 'BREAKER_STOPPED'),
        ('REJECTED', 'BROKER: APBK0919: 주문가능금액 부족'),
        ('SKIPPED', 'DRY_RUN'),
        ('SUBMITTED', null),
      ]) {
        test('막힘이 아닌 끝($status $error) = 지금처럼 DONE', () async {
          await twoBuys();
          await session('2026-08-03', status: status, error: error);
          expect(await store().settle(const TradeDate('2026-08-03')), 1);
          expect(state(), 'DONE');
        });
      }

      for (final (String status, String? error) in <(String, String?)>[
        ('SUBMITTED', null),
        ('EXPIRED', null),
        ('UNKNOWN', '제출 결과 불명'),
        ('RESERVED', null),
        ('REJECTED', 'BROKER: APBK0919: 주문가능금액 부족'),
        ('REJECTED', 'UNKNOWN_NOT_FOUND: 조회에 없음'),
      ]) {
        test(
          '🔴 하나라도 나갔으면($status $error) 다른 대상이 막혔어도 = 지금처럼 DONE(이월과 겹친 이중 주문 0)',
          () async {
            await twoBuys();
            await session(
              '2026-08-03',
              outcome: (OrderIntentDraft x) => x.symbol == '133690'
                  ? (status, error)
                  : ('REJECTED', 'SAF-407: JOURNAL_MISSING'),
            );
            expect(await store().settle(const TradeDate('2026-08-03')), 1);
            expect(state(), 'DONE');
          },
        );
      }
    });

    group('🆕 R405(미결 514) — 다시 내도 0주인 대상은 «낸 것»으로 센다', () {
      // 월말 종가 = 133690 · 214980 이 120,000원 → 한 주 값 = 매수 120,738.69원(지정가 120,600 × 비용) · 매도 119,400원.
      OrderTarget b(
        OrderSizing sizing, {
        OrderSide side = OrderSide.buy,
        String logical = 'B-SMA-2026-07-31',
      }) => target(logical, P0sStrategyIds.sleeveB, '133690', side, sizing);
      OrderTarget c(int krw) => target(
        'C-REBAL-2026-07-31',
        P0sStrategyIds.sleeveC,
        '214980',
        OrderSide.buy,
        AmountSizing(Decimal.fromInt(krw)),
      );
      AmountSizing won(int krw) => AmountSizing(Decimal.fromInt(krw));
      const TradeDate exec = TradeDate('2026-08-03');
      const TradeDate day2 = TradeDate('2026-08-04');
      const TradeDate day3 = TradeDate('2026-08-05');
      late _CashBroker main, pension;
      setUp(() {
        main = _CashBroker();
        pension = _CashBroker();
        for (final String symbol in <String>['133690', '214980']) {
          _bar(db, symbol, '2026-08-03', 120000);
          _bar(db, symbol, '2026-08-04', 120000);
        }
      });
      SqlitePlannedWorkStore store() => SqlitePlannedWorkStore(
        db,
        carry: _NoCarry(),
        clock: _Clock(),
        kr: _kr,
        brokers: <String, OrderBroker>{'pension': pension, 'main': main},
        accountByStrategy: draftCfg.accountByStrategy,
      );
      String state() =>
          db.select('SELECT state FROM planned_work').single['state'] as String;
      void hold(String strategy, String symbol, int quantity) => db.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', ?, ?, ?, 1, '2026-07-01', 'x')",
        <Object?>[symbol, strategy, quantity],
      );
      void holdB(int quantity) =>
          hold(P0sStrategyIds.sleeveB, '133690', quantity);

      test('🔴 살 것을 다 샀고 남은 대상이 0주 = 주문일에 DONE · 다음 날 대상 0', () async {
        await planWith(<OrderTarget>[b(const ShareSizing(4)), c(50000)]);
        expect(await session('2026-08-03'), hasLength(1));
        expect(await store().settle(exec), 1);
        expect(state(), 'DONE');
        expect(await session('2026-08-04'), isEmpty);
      });

      test('🔴 대상이 전부 0주인 달 = 주문일 전에는 그대로 · 주문일에 DONE', () async {
        await planWith(<OrderTarget>[b(won(50000)), c(50000)]);
        expect(await session('2026-08-03'), isEmpty);
        // 전날 종가를 알아도(= 0주인 것을 알아도) 주문일 전에는 끝내지 않는다.
        _bar(db, '133690', '2026-07-30', 120000);
        _bar(db, '214980', '2026-07-30', 120000);
        expect(await store().settle(_me), 0);
        expect(state(), 'PLANNED');
        expect(await store().settle(exec), 1);
        expect(state(), 'DONE');
      });

      for (final (OrderSide side, int krw, bool zero)
          in <(OrderSide, int, bool)>[
            (OrderSide.buy, 120738, true),
            (OrderSide.buy, 120739, false),
            (OrderSide.sell, 119399, true),
            (OrderSide.sell, 119400, false),
          ]) {
        test(
          '🔴 한 주 값 경계 — ${side.wire} $krw원 = ${zero ? '0주 → DONE' : '한 주 → PLANNED'}',
          () async {
            holdB(3);
            await planWith(<OrderTarget>[b(won(krw), side: side)]);
            expect(await store().settle(exec), zero ? 1 : 0);
            expect(state(), zero ? 'DONE' : 'PLANNED');
          },
        );
      }

      test('🔴 매수 · 매도가 서로 지워진 0주(NETTED_OUT)도 낼 것이 없다 = DONE', () async {
        holdB(10);
        await planWith(<OrderTarget>[
          b(
            const ShareSizing(2),
            side: OrderSide.sell,
            logical: 'BAND-B-2026-07-31',
          ),
          b(const ShareSizing(2)),
        ]);
        expect(await session('2026-08-03'), isEmpty);
        expect(await store().settle(exec), 1);
        expect(state(), 'DONE');
      });

      test(
        '🔴 행 없이 보류된 대상(예수금 조회 실패 등)이 있으면 = PLANNED · 다음 날 그 대상을 낸다',
        () async {
          await planWith(<OrderTarget>[b(const ShareSizing(4)), c(500000)]);
          await session(
            '2026-08-03',
            held: (OrderIntentDraft x) => x.symbol == '214980',
          );
          expect(await store().settle(exec), 0);
          expect(state(), 'PLANNED');
          expect(
            (await session('2026-08-04')).map((OrderIntentDraft x) => x.symbol),
            <String>['214980'],
          );
          expect(await store().settle(const TradeDate('2026-08-04')), 1);
        },
      );

      // B 는 다 사고 C 매수(4주)는 계좌 돈이 모자라 0주 — `runOrderBatch` 의 예수금 축소는 행을 남기지 않는다.
      Future<void> cashShort() async {
        await planWith(<OrderTarget>[b(const ShareSizing(4)), c(500000)]);
        await session(
          '2026-08-03',
          held: (OrderIntentDraft x) => x.symbol == '214980',
        );
      }

      for (final (String cash, String want) in <(String, String)>[
        ('120738', 'DONE'),
        ('482954', 'PLANNED'), // 네 주 값(482,954.76원)에서 1원 모자람 = 세 주
      ]) {
        test(
          '🔴 계좌 돈이 모자란 매수 = 세 세션까지 기다린다 · 셋째 날 남은 돈 $cash원 = $want',
          () async {
            hold(P0sStrategyIds.sleeveC, '0085P0', 30);
            main.cashKrw = Decimal.parse(cash);
            await cashShort();
            for (final TradeDate d in <TradeDate>[exec, day2]) {
              expect(await store().settle(d), 0, reason: '$d');
            }
            expect((state(), main.asked), ('PLANNED', 0));
            await store().settle(day3);
            expect((state(), main.asked), (want, 1));
          },
        );
      }

      test(
        '🔴 그날 안 팔린 매도의 돈으로 살 매수가 남았다 = PLANNED · 다음 날 그 매수를 낸다(03 §5-4)',
        () async {
          holdB(10);
          await planWith(<OrderTarget>[
            b(const ShareSizing(2), side: OrderSide.sell),
            target(
              'B-SMA-2026-07-31',
              P0sStrategyIds.sleeveB,
              '214980',
              OrderSide.buy,
              const ShareSizing(1),
            ),
          ]);
          await session(
            '2026-08-03',
            status: 'EXPIRED',
            held: (OrderIntentDraft x) => x.symbol == '214980',
          );
          pension.cashKrw = Decimal.zero;
          expect(await store().settle(exec), 0);
          expect(
            (await session('2026-08-04')).map((OrderIntentDraft x) => x.symbol),
            <String>['214980'],
          );
        },
      );

      test(
        '🔴 든 것이 없는 계좌에 돈이 없다 = 첫 돈을 기다린다(PLANNED) · 들어온 날 그 대상을 낸다',
        () async {
          main.cashKrw = Decimal.zero;
          await cashShort();
          expect(await store().settle(day3), 0);
          expect(state(), 'PLANNED');
          expect(
            (await session('2026-08-06')).map((OrderIntentDraft x) => x.symbol),
            <String>['214980'],
          );
        },
      );

      test('🔴 계좌 돈을 못 물었으면 0주라고 말하지 않는다 = PLANNED', () async {
        hold(P0sStrategyIds.sleeveC, '0085P0', 30);
        main.cashError = StateError('조회 실패');
        await cashShort();
        expect(await store().settle(day3), 0);
        expect((state(), main.asked), ('PLANNED', 1));
      });

      test('🔴 막혀서 한 건도 못 나갔으면 0주 대상이 섞여 있어도 = PLANNED(R384)', () async {
        await planWith(<OrderTarget>[b(const ShareSizing(4)), c(50000)]);
        await session(
          '2026-08-03',
          status: 'REJECTED',
          error: 'SAF-407: RECON_MISMATCH',
        );
        expect(await store().settle(exec), 0);
        expect(state(), 'PLANNED');
      });

      test('🔴 종가를 모르면 0주라고 말하지 않는다 = PLANNED', () async {
        await planWith(<OrderTarget>[b(won(50000))]);
        db.execute(
          "DELETE FROM daily_prices WHERE symbol = '133690' AND trade_date = '2026-07-31'",
        );
        expect(await store().settle(exec), 0);
        expect(state(), 'PLANNED');
      });

      test('🔴 보유를 모르는 매도는 0주라고 말하지 않는다 = PLANNED', () async {
        await planWith(<OrderTarget>[b(won(50000), side: OrderSide.sell)]);
        expect(await store().settle(exec), 0);
        expect(state(), 'PLANNED');
      });

      test('🔴 기준가 = 그날 주문 잡과 같은 전 세션 종가(계획이 선 날의 종가가 아니다)', () async {
        // 130,000원 = 월말 종가(120,000)로는 한 주 · 다음 날 기준가(180,000)로는 0주.
        _bar(db, '133690', '2026-08-03', 180000);
        await planWith(<OrderTarget>[b(won(130000))]);
        expect(await store().settle(exec), 0);
        expect(await store().settle(day2), 1);
        expect(state(), 'DONE');
      });

      test('달력을 주지 않은 저장소 = 안 낸 대상이 있으면 PLANNED(다시 세지 않는다)', () async {
        await planWith(<OrderTarget>[b(won(50000))]);
        final SqlitePlannedWorkStore bare = SqlitePlannedWorkStore(
          db,
          carry: _NoCarry(),
          clock: _Clock(),
        );
        expect(await bare.settle(exec), 0);
        expect(state(), 'PLANNED');
      });
    });
  });

  test('🆕 E11j — 🔴 월 납입 운영값은 config_hash 밖: 기록이 있어도 월말 계획 바이트 불변(06 M3-6 ⓕ · R54 J7)', () async {
    // 같은 시작 원장 사본 둘 — 하나에만 월 납입 변경 2건.
    final Directory other = Directory.systemTemp.createTempSync('aaq_me_b_');
    for (final FileSystemEntity f in template.listSync()) {
      if (f is File) f.copySync('${other.path}/${f.uri.pathSegments.last}');
    }
    final Database db2 = openLocalLedger(other.path, RunMode.live);
    try {
      for (final (int n, String amount) in <(int, String)>[
        (1, '150000'),
        (2, '0'),
      ]) {
        db.execute(
          'INSERT INTO operating_param_log(param_key, value_text, changed_at, effective_from, action_run_id, device_id) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          <Object?>[
            OperatingParamKeys.monthlyContribution,
            amount,
            '2026-07-0${n}T00:00:00.000Z',
            '2026-07-01',
            'run-$n',
            'dev-1',
          ],
        );
      }
      await job().run(_me);
      await MonthlyRebalanceJob(
        db2,
        mode: RunMode.live,
        kr: _kr,
        us: _us,
        clock: _Clock(),
        cash: <String, OrderBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.parse('10000000')),
        },
        holdings: () async => const <LedgerHolding>[],
        pensionAlias: 'pension',
        regimeConfigHash: 'cfg_regime',
        configHash: 'cfg_plan',
      ).run(_me);
      String plan(Database d) {
        final Row p = d
            .select(
              "SELECT inputs, outputs, config_hash, expires_at FROM plan_snapshot WHERE kind = 'REBALANCE'",
            )
            .single;
        return '${p['inputs']}|${p['outputs']}|${p['config_hash']}|${p['expires_at']}';
      }

      String event(Database d) {
        final Row e = d
            .select(
              'SELECT weights_before, weights_after, trigger_snapshot, config_hash FROM rebalance_event',
            )
            .single;
        return '${e['weights_before']}|${e['weights_after']}|${e['trigger_snapshot']}|${e['config_hash']}';
      }

      expect(plan(db), plan(db2));
      expect(event(db), event(db2));
      expect(_count(db, 'operating_param_log'), 2);
      expect(_count(db2, 'operating_param_log'), 0);
    } finally {
      db2.close();
      other.deleteSync(recursive: true);
    }
  });

  group('🆕 E3d-3 SAF-306 과세연도 금융소득 단계(04 §1 Level 3 v2.46)', () {
    int seq = 0;

    /// 브로커 체결 1건(의도 · 주문 · 체결) — 체결 id 를 돌려준다.
    String fill(
      String day,
      String symbol,
      int qty,
      double price, {
      String side = 'BUY',
      String account = 'GEN',
      String strategy = 'P0S_C',
    }) {
      seq++;
      final String id = 'i$seq';
      final String no = '$day:$seq';
      db.execute(
        'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
        'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
        "updated_at, mode) VALUES (?, ?, '2026-01-01T00:00:00Z', ?, 'KR', ?, ?, ?, ?, ?, 'LIMIT', ?, 1, "
        "'FILLED', 'cfg', '2026-01-01T00:00:00Z', 'LIVE')",
        <Object?>[
          id,
          'k$seq',
          day,
          account,
          strategy,
          'd$seq@$day',
          symbol,
          side,
          qty,
        ],
      );
      db.execute(
        'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status) '
        "VALUES (?, ?, '2026-01-01T00:00:00Z', 'FILLED')",
        <Object?>[no, id],
      );
      final String exec = '$no#$qty';
      db.execute(
        'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price) '
        "VALUES (?, ?, '2026-01-01T01:00:00Z', ?, ?)",
        <Object?>[exec, no, qty, price],
      );
      return exec;
    }

    /// 앞 체결을 되돌린다(같은 브로커 주문 · REVERSAL).
    void reverse(String exec, int qty, double price) {
      final String no = exec.substring(0, exec.lastIndexOf('#'));
      db.execute(
        'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, fill_kind, '
        "reverses_fill_id) VALUES (?, ?, '2026-01-01T02:00:00Z', ?, ?, 'REVERSAL', ?)",
        <Object?>['$exec|REV', no, qty, price, exec],
      );
    }

    /// 분배금 사실 1건(원 행) — [reversed] 면 되돌림 행도.
    void distribution(
      String day,
      String symbol,
      double amount, {
      String account = 'GEN',
      bool reversed = false,
    }) {
      seq++;
      final String id = 'ev$seq';
      void row(String eventId, String entry, String? target) => db.execute(
        'INSERT INTO ledger_event (event_id, kind, entry_kind, reverses_event_id, effective_date, account_alias, '
        'symbol, amount_krw, tax_withheld_krw, decision_id, command_id, authored_by_device_id, authored_at) '
        "VALUES (?, 'DISTRIBUTION', ?, ?, ?, ?, ?, ?, NULL, 'dec', ?, 'dev', '2026-07-31T00:00:00Z')",
        <Object?>[
          eventId,
          entry,
          target,
          day,
          account,
          symbol,
          amount,
          'cmd-$eventId',
        ],
      );
      row(id, 'ORIGINAL', null);
      if (reversed) row('$id|REV', 'REVERSAL', id);
    }

    MonthlyRebalanceJob incomeJob() => MonthlyRebalanceJob(
      db,
      mode: RunMode.live,
      kr: _kr,
      us: _us,
      clock: _Clock(),
      cash: <String, OrderBroker>{
        'main': FakeOrderBroker(cashKrw: Decimal.parse('10000000')),
      },
      holdings: () async => const <LedgerHolding>[],
      pensionAlias: 'pension',
      regimeConfigHash: 'cfg_regime',
      configHash: 'cfg_plan',
      incomeWarn: P0sIncomeWarnSetup(taxableAccountAlias: 'GEN'),
    );

    test('끈 잡 = 단계 없음 · 알림 0', () async {
      fill('2026-01-05', '0085P0', 2000, 10000);
      fill('2026-07-15', '0085P0', 1000, 30001, side: 'SELL');
      final MonthlyRebalanceReport r = await job().run(_me);
      expect(r.incomeWarn, isNull);
      expect(r.alerts, isEmpty);
    });

    test(
      '🔴 이달 넘은 첫 월 = 알림 1건 — 과세계좌 해외 ETF 이익만(다른 계좌 · 국내 종목 빠짐) · 계획은 그대로',
      () async {
        fill('2026-01-05', '0085P0', 2000, 10000);
        fill(
          '2026-07-15',
          '0085P0',
          1000,
          30001,
          side: 'SELL',
        ); // 1,000 × 20,001
        fill('2026-01-05', '411060', 10, 1, account: 'ISA', strategy: 'POT');
        fill(
          '2026-07-16',
          '411060',
          10,
          90000000,
          side: 'SELL',
          account: 'ISA',
          strategy: 'POT',
        );
        fill('2026-01-05', '214980', 1, 100);
        fill('2026-07-16', '214980', 1, 90000000, side: 'SELL');
        final MonthlyRebalanceReport r = await incomeJob().run(_me);
        expect(r.created, true);
        final P0sIncomeWarnStep s = r.incomeWarn!;
        expect(s.month, '2026-07');
        expect(s.unavailable, isNull);
        expect(s.ytd!.realizedGainKrw, Decimal.parse('20001000'));
        expect(s.previousYtd!.totalKrw, Decimal.zero);
        expect(s.exceeded, true);
        expect(r.alerts, <String>{kFinancialIncomeAlertCode});
      },
    );

    test('지난달에 이미 넘었다 = 머묾 · 알림 0', () async {
      fill('2026-01-05', '0085P0', 2000, 10000);
      fill('2026-06-15', '0085P0', 1000, 30001, side: 'SELL');
      final MonthlyRebalanceReport r = await incomeJob().run(_me);
      expect(r.incomeWarn!.exceeded, true);
      expect(r.incomeWarn!.previousYtd!.totalKrw, Decimal.parse('20001000'));
      expect(r.alerts, isEmpty);
    });

    test('되돌린 매수는 평단에 들지 않는다(REVERSAL 체결)', () async {
      fill('2026-01-05', '0085P0', 1000, 10000);
      final String b = fill('2026-01-06', '0085P0', 1000, 30000);
      reverse(b, 1000, 30000);
      // 평단 10,000 → 20,001,000(되돌림을 세면 평단 20,000 → 10,001,000 = 안 넘음)
      fill('2026-07-15', '0085P0', 1000, 30001, side: 'SELL');
      final MonthlyRebalanceReport r = await incomeJob().run(_me);
      expect(r.incomeWarn!.ytd!.realizedGainKrw, Decimal.parse('20001000'));
      expect(r.alerts, <String>{kFinancialIncomeAlertCode});
    });

    test('분배금(세전) 더함 · 되돌린 분배금 · 다른 계좌 분배금 빠짐 · 상한과 같다 = 통과', () async {
      fill('2026-01-05', '0085P0', 1000, 10000);
      fill('2026-07-15', '0085P0', 500, 20000, side: 'SELL'); // 5,000,000
      distribution('2026-07-10', '411060', 15000000);
      distribution('2026-03-02', '0085P0', 9000000, reversed: true);
      distribution('2026-04-02', '133690', 30000000, account: 'ISA');
      final MonthlyRebalanceReport r = await incomeJob().run(_me);
      final P0sIncomeWarnStep s = r.incomeWarn!;
      expect(s.ytd!.realizedGainKrw, Decimal.parse('5000000'));
      expect(s.ytd!.distributionKrw, Decimal.parse('15000000'));
      expect(s.ytd!.totalKrw, Decimal.parse('20000000'));
      expect(s.exceeded, false);
      expect(r.alerts, isEmpty);
    });

    test('🔴 셈 실패(평균 단가 모름) = 계측 불가 · 알림 0 · 계획은 그대로', () async {
      fill('2026-07-15', '0085P0', 10, 30001, side: 'SELL');
      final MonthlyRebalanceReport r = await incomeJob().run(_me);
      expect(r.created, true);
      expect(r.incomeWarn!.ytd, isNull);
      expect(r.incomeWarn!.unavailable, contains('평균 단가 모름'));
      expect(r.alerts, isEmpty);
      expect(r.toString(), contains('306 금융소득'));
    });

    test('이미 있는 계획 · STOPPED 길도 단계를 싣는다', () async {
      fill('2026-01-05', '0085P0', 2000, 10000);
      fill('2026-07-15', '0085P0', 1000, 30001, side: 'SELL');
      expect((await incomeJob().run(_me)).created, true);
      final MonthlyRebalanceReport again = await incomeJob().run(_me);
      expect(again.created, false);
      expect(again.alerts, <String>{kFinancialIncomeAlertCode});
      expect(again.toString(), contains('306 넘음'));

      db.execute("DELETE FROM plan_snapshot WHERE kind = 'REBALANCE'");
      _snapshot(db, '2026-07-30', 'STOPPED');
      final MonthlyRebalanceReport stopped = await incomeJob().run(_me);
      expect(stopped.skippedReason, 'BREAKER_STOPPED');
      expect(stopped.alerts, <String>{kFinancialIncomeAlertCode});
    });
  });

  group(
    '🆕 E3d-4 SAF-307 · 원화 유동성 월 집계(04 §1 Level 3 v2.46 · 앱 01 §36 K193)',
    () {
      int seq = 0;

      /// 브로커 체결 1건(의도 · 주문 · 체결).
      void fill(String day, String strategy, String symbol, int qty) {
        seq++;
        final String id = 't$seq';
        final String no = '$day:t$seq';
        db.execute(
          'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
          'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
          "updated_at, mode) VALUES (?, ?, '2026-01-01T00:00:00Z', ?, 'KR', 'main', ?, ?, ?, 'BUY', 'LIMIT', ?, 1, "
          "'FILLED', 'cfg', '2026-01-01T00:00:00Z', 'LIVE')",
          <Object?>[id, 'tk$seq', day, strategy, 'td$seq@$day', symbol, qty],
        );
        db.execute(
          'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status) '
          "VALUES (?, ?, '2026-01-01T00:00:00Z', 'FILLED')",
          <Object?>[no, id],
        );
        db.execute(
          'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price) '
          "VALUES (?, ?, '2026-01-01T01:00:00Z', ?, 1)",
          <Object?>['$no#$qty', no, qty],
        );
      }

      /// 평가 행 — 원화 현금 [cash](총자산 칸은 집계가 읽지 않는다).
      void snap(String day, double cash, {String level = 'NORMAL'}) =>
          db.execute(
            'INSERT OR REPLACE INTO equity_snapshot(trade_date, total_equity, cash_krw, cash_usd, fx_rate, '
            "positions_value, high_water_mark, drawdown, breaker_level, mode) VALUES (?, ?, ?, 0, NULL, 0, ?, 0, ?, 'LIVE')",
            <Object?>[day, cash, cash, cash, level],
          );

      List<String> julySessions() => <String>[
        for (int k = 1; k <= 31; k++)
          if (_kr.isSession(
            TradeDate('2026-07-${k.toString().padLeft(2, '0')}'),
          ))
            '2026-07-${k.toString().padLeft(2, '0')}',
      ];

      const List<LedgerHolding> held = <LedgerHolding>[
        LedgerHolding('P0S_B', '133690', 10),
      ];

      MonthlyRebalanceJob tallyJob() => MonthlyRebalanceJob(
        db,
        mode: RunMode.live,
        kr: _kr,
        us: _us,
        clock: _Clock(),
        cash: <String, OrderBroker>{
          'main': FakeOrderBroker(cashKrw: Decimal.parse('10000000')),
        },
        holdings: () async => held,
        pensionAlias: 'pension',
        regimeConfigHash: 'cfg_regime',
        configHash: 'cfg_plan',
        exposureTally: P0sWarnSetup(),
      );

      /// 7월 마지막 주 — 27 재생 실패 · 28 종가 없음 · 29 넘음 · 30 기준선과 같음 · 31 넘음 + 원화 밑.
      void lastWeek({String level31 = 'NORMAL'}) {
        fill('2026-07-28', 'P0S_A', 'A_GONE', 7); // 27 기준 = 0 − 7 → 음수 보유
        fill('2026-07-30', 'P0S_B', '133690', 5); // 29 이전 보유 = 10 − 5
        snap('2026-07-27', 1000);
        snap('2026-07-28', 1000);
        snap('2026-07-29', 400000); // 5 × 100,000 ÷ 900,000 = 0.556 넘음
        snap('2026-07-30', 1000000); // 10 × 100,000 ÷ 2,000,000 = 0.50 통과
        snap(
          '2026-07-31',
          10000,
          level: level31,
        ); // 10 × 120,000 · 원화 10,000 ÷ 1,210,000 < 1%
        _bar(db, '133690', '2026-07-29', 100000);
        _bar(db, '133690', '2026-07-30', 100000);
      }

      test('끈 잡 = 집계 없음', () async {
        lastWeek();
        final MonthlyRebalanceReport r = await job(held: held).run(_me);
        expect(r.exposureTally, isNull);
        expect(r.toString(), isNot(contains('307 초과')));
      });

      test(
        '🔴 그 달 KR 세션마다 다시 센다 — 넘은 날 · 밑 날 · 계측 없는 날(까닭) · 알림 0 · 계획은 그대로',
        () async {
          lastWeek();
          final List<String> sessions = julySessions();
          final MonthlyRebalanceReport r = await tallyJob().run(_me);
          expect(r.created, true);
          final P0sExposureTally t = r.exposureTally!;
          expect(t.month, '2026-07');
          expect(t.tradingDays, sessions.length);
          expect(t.usdOverDays, 2);
          expect(t.krwLowDays, 1);
          expect(t.unmeasuredDays, sessions.length - 3);
          final Map<String, String> why = <String, String>{
            for (final (String d, String w) in t.unmeasured) d: w,
          };
          expect(why.keys.toList(), <String>[
            for (final String d in sessions)
              if (d.compareTo('2026-07-29') < 0) d,
          ]);
          expect(why['2026-07-01'], '평가 행 없음');
          expect(why['2026-07-27'], contains('음수 보유'));
          expect(why['2026-07-28'], contains('종가 없음'));
          expect(r.alerts, isEmpty);
          expect(r.toString(), contains(t.line));
        },
      );

      test('이미 있는 계획 · STOPPED 길도 집계를 싣는다', () async {
        lastWeek();
        expect((await tallyJob().run(_me)).created, true);
        final MonthlyRebalanceReport again = await tallyJob().run(_me);
        expect(again.created, false);
        expect(again.exposureTally!.usdOverDays, 2);

        db.execute("DELETE FROM plan_snapshot WHERE kind = 'REBALANCE'");
        snap('2026-07-31', 10000, level: 'STOPPED');
        final MonthlyRebalanceReport stopped = await tallyJob().run(_me);
        expect(stopped.skippedReason, 'BREAKER_STOPPED');
        expect(stopped.exposureTally!.krwLowDays, 1);
        expect(stopped.alerts, isEmpty);
      });
    },
  );
}
