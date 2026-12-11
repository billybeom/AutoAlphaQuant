// 🆕 계약 v1.51(01 §59 · 미결 321 · K23) — 월간 리포트 발행 알림 생산자(`raiseMonthlyReportPublishAlert`) 시험.
//
// 🔴 실제 v1 스키마(LIVE · sim 두 파일) 위:
// ① 개시 0 · 닫힌 달 없음(월말 세션 날 · 지난달 = 개시 전) = 0행
// ② 닫힌 달 · J-4 대기 0 = PUBLISHED 1행(P2 · 낸 곳 = 그 달) · 알림 읽기 링크 = 그 달 S7-1 · 같은 날 · 다음 날 다시 = 새 행 0
// ③ J-4 대기 ≥ 1(실전 원장) = REVIEW_PENDING 1행 · 링크 = 문구 사전의 J-4 · 🔴 모의 원장(같은 사실) = PUBLISHED(K24)
// ④ 다음 달이 닫히면 그 달 1행 더(달마다 하나)

import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show ExchangeCalendar, Market, P0sStrategyIds, frozenExchangeCalendar;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

/// 한국 시각 → UTC.
DateTime _kst(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 9));

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

void main() {
  late Directory dir;
  late Database live;
  late Database sim;
  late _Clock clock;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_mra_');
    clock = _Clock(_kst(2026, 9, 1, 18, 30));
    live = openLocalLedger(dir.path, RunMode.live, clock: () => clock.at);
    sim = openLocalLedger(dir.path, RunMode.simInternal, clock: () => clock.at);
  });
  tearDown(() {
    live.close();
    sim.close();
    dir.deleteSync(recursive: true);
  });

  void opening(Database d, String day) => d.execute(
    'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
    "VALUES (?, ?, 1000000, 'KRW', 'DEPOSIT', ?, '2026-07-30T00:00:00Z', NULL)",
    <Object?>['OPEN-$day', day, DecisionReasonCodes.openingBalance],
  );

  /// 이탈 결정 D28(08-11 매수 · 저널 작성) + 규칙대로 매도(08-28 · 전량 청산) — J-4 대상 1(blind_review_store_test 와 같은 사실).
  void seedReview(Database d, {required String mode}) {
    d.execute(
      'INSERT INTO decision_journal (journal_id, trade_date, strategy_id, signal_value, action_taken, '
      "is_deviation, rationale_before, expected_outcome, rule_cited, note, created_at) VALUES ('J28', "
      "'2026-08-11', 'P0S', '{}', '{}', 1, '근거', '기대', '재량 예산', NULL, '2026-08-11T04:55:00.000Z')",
    );
    d.execute(
      'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, '
      "reason_code, config_hash, journal_id) VALUES ('D28', '2026-08-11T00:05:00.000Z', '2026-08-11', "
      "?, 'MANUAL', 'P0S', '월간 정기 리밸런싱', 'MONTHLY_REGULAR', 'cfg', 'J28')",
      <Object?>[mode],
    );
    for (final (String id, String decision, String side, String day)
        in <(String, String, String, String)>[
          ('i28', 'D28', 'BUY', '2026-08-11'),
          ('iS', 'DS', 'SELL', '2026-08-28'),
        ]) {
      final String at = '${day}T05:30:00.000Z';
      d.execute(
        'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
        'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
        "updated_at, mode) VALUES (?, ?, ?, ?, 'KR', 'pension', ?, ?, '0085P0', ?, 'LIMIT', 10, 38250, "
        "'FILLED', 'cfg', ?, ?)",
        <Object?>[
          id,
          'k$id',
          at,
          day,
          P0sStrategyIds.sleeveC,
          decision,
          side,
          at,
          mode,
        ],
      );
      d.execute(
        'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status) '
        "VALUES (?, ?, ?, 'FILLED')",
        <Object?>['$day:B$id', id, at],
      );
      d.execute(
        'INSERT INTO executions (execution_id, broker_order_no, executed_at, quantity, price, commission, tax, '
        "fill_kind, reverses_fill_id) VALUES (?, ?, ?, 10, 38250, 57, 0, 'ORIGINAL', NULL)",
        <Object?>['x$id', '$day:B$id', '${day}T05:50:00.000Z'],
      );
    }
  }

  Future<String?> raise(Database d, RunMode mode) =>
      raiseMonthlyReportPublishAlert(d, kr: _kr, clock: clock, mode: mode);

  List<(Object?, Object?, Object?)> rows(
    Database d,
  ) => <(Object?, Object?, Object?)>[
    for (final Row r in d.select(
      'SELECT code, level, source FROM alert_event ORDER BY raised_at, code',
    ))
      (r['code'], r['level'], r['source']),
  ];

  Future<AlertItem> inbox(Database d) async =>
      (await SqliteAlertRepository(d, clock: clock).watchInbox().first).single;

  test('① 개시 0 · 닫힌 달 없음 = 0행', () async {
    expect(await raise(live, RunMode.live), isNull, reason: '개시 0');
    opening(live, '2026-09-01');
    expect(
      await raise(live, RunMode.live),
      isNull,
      reason: '9월 = 아직 · 8월 = 개시 전',
    );
    live.execute('DELETE FROM cash_flow');
    opening(live, '2026-08-03');
    clock.at = _kst(2026, 8, 31, 18, 30);
    expect(
      await raise(live, RunMode.live),
      isNull,
      reason: '월말 세션 날 = 8월 아직 · 7월 = 개시 전',
    );
    expect(rows(live), isEmpty);
  });

  test('② 닫힌 달 · 대기 0 = PUBLISHED 한 행 · 링크 = 그 달 S7-1 · 다시 = 0', () async {
    opening(live, '2026-08-03');
    expect(await raise(live, RunMode.live), AlertCodes.monthlyReportPublished);
    expect(rows(live), <(Object?, Object?, Object?)>[
      (AlertCodes.monthlyReportPublished, 'P2', 'monthly_report_2026-08'),
    ]);
    final AlertItem a = await inbox(live);
    expect(
      (a.deepLink, a.title, a.level),
      ('aaq://report/2026-08', '월간 리포트가 나왔습니다', AlertLevel.p2),
    );
    expect(await raise(live, RunMode.live), isNull, reason: '같은 날');
    clock.at = _kst(2026, 9, 2, 18, 30);
    expect(await raise(live, RunMode.live), isNull, reason: '다음 날 · 같은 달');
    expect(rows(live), hasLength(1));
  });

  test(
    '③ J-4 대기 ≥ 1 = REVIEW_PENDING · 링크 = J-4 · 🔴 모의 원장 = PUBLISHED(K24)',
    () async {
      opening(live, '2026-08-03');
      seedReview(live, mode: 'LIVE');
      expect(
        await raise(live, RunMode.live),
        AlertCodes.monthlyReportReviewPending,
      );
      final AlertItem a = await inbox(live);
      expect(
        (a.code, a.deepLink),
        (AlertCodes.monthlyReportReviewPending, AppRoutes.journalBlindReview),
      );
      opening(sim, '2026-08-03');
      seedReview(sim, mode: 'SIM_INTERNAL');
      expect(
        await raise(sim, RunMode.simInternal),
        AlertCodes.monthlyReportPublished,
      );
      expect((await inbox(sim)).deepLink, 'aaq://report/2026-08');
    },
  );

  test('④ 다음 달이 닫히면 그 달 한 행 더', () async {
    opening(live, '2026-08-03');
    await raise(live, RunMode.live);
    clock.at = _kst(2026, 10, 1, 18, 30);
    expect(await raise(live, RunMode.live), AlertCodes.monthlyReportPublished);
    expect(rows(live).map(((Object?, Object?, Object?) r) => r.$3), <Object?>[
      'monthly_report_2026-08',
      'monthly_report_2026-09',
    ]);
  });
}
