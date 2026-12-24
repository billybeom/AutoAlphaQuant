// E11p3b-2 — 한도 입력의 원장 사실(설계 13 §8 R91).

import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show ExchangeCalendar, LimitLedgerFacts, Market, frozenExchangeCalendar;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late Database db;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('limf_');
    db = openLocalLedger(
      dir.path,
      RunMode.simInternal,
      clock: () => DateTime.utc(2026, 11, 14),
    );
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  void snap(String day, double equity) => db.execute(
    'INSERT INTO equity_snapshot (trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, mode) '
    "VALUES (?, ?, 0, 0, ?, 0, 'SIM_INTERNAL')",
    <Object?>[day, equity, equity],
  );

  void flow(String id, String day, double amount, {String kind = 'DEPOSIT'}) =>
      db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, recorded_at, account_alias) '
        "VALUES (?, ?, ?, 'KRW', ?, 'x', 'acct')",
        <Object?>[id, day, amount, kind],
      );

  test('빈 원장 = 평가 없음 · 입출금 0', () {
    final LimitLedgerFacts f = SqliteLimitLedgerFacts(db)
        .factsFor(const TradeDate('2026-11-16'));
    expect(f.previousSnapshotEquity, isNull);
    expect(f.flowsBefore, 0);
    expect(f.flowsToday, 0);
  });

  test('🔴 전일 평가 = 그날 **앞** 마지막 행(그날 행은 쓰지 않는다)', () {
    snap('2026-11-12', 100);
    snap('2026-11-13', 110);
    snap('2026-11-16', 999);
    expect(
      SqliteLimitLedgerFacts(db)
          .factsFor(const TradeDate('2026-11-16'))
          .previousSnapshotEquity,
      110,
    );
  });

  test('🔴 입출금(평가가 아직 없음) = 그날 앞 합 · 그날 합(입금 + · 출금 −)', () {
    flow('f1', '2026-11-02', 1000000);
    flow('f2', '2026-11-13', 50000);
    flow('f3', '2026-11-16', 100000);
    flow('f4', '2026-11-16', -30000);
    flow('f5', '2026-11-17', 7);
    final LimitLedgerFacts f = SqliteLimitLedgerFacts(db)
        .factsFor(const TradeDate('2026-11-16'));
    expect(f.flowsBefore, 1050000);
    expect(f.flowsToday, 70000);
  });

  // 🆕 R414(미결 519 ⓐ) — 전일 평가가 담지 못한 입출금은 전부 뺀다.
  test('🔴 평가가 빠진 날의 입출금도 «오늘 것»이다 — 앞 마지막 평가 뒤 전부(그 평가 날까지는 아니다)', () {
    snap('2026-11-12', 1000000);
    flow('f1', '2026-11-12', 50000);
    flow('f2', '2026-11-13', 200000); // 11-13(금) 평가가 빠졌다.
    flow('f3', '2026-11-14', -30000, kind: 'WITHDRAWAL'); // 토요일 날짜로 적은 출금.
    flow('f4', '2026-11-16', 7000);
    flow('f5', '2026-11-17', 9);
    final SqliteLimitLedgerFacts facts = SqliteLimitLedgerFacts(db);
    expect(
      facts.factsFor(const TradeDate('2026-11-16')).flowsToday,
      200000 - 30000 + 7000,
    );
    expect(facts.factsFor(const TradeDate('2026-11-16')).flowsBefore, 220000);
    // 월요일 평가가 서면 화요일에는 화요일 것만.
    snap('2026-11-16', 1177000);
    expect(facts.factsFor(const TradeDate('2026-11-17')).flowsToday, 9);
  });

  test('🔵 거래일마다 평가가 선 원장(모의 지금까지)은 «그날 합»과 같다', () {
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    TradeDate day = const TradeDate('2026-12-23');
    for (int i = 0; i < 40; i++, day = kr.nextSession(day)) {
      if (i % 3 == 0) flow('d$i', day.yyyyMmDd, 1000.0 + i);
      if (i % 7 == 0) flow('w$i', day.yyyyMmDd, -300.0 - i, kind: 'WITHDRAWAL');
      final double today = <double>[
        if (i % 3 == 0) 1000.0 + i,
        if (i % 7 == 0) -300.0 - i,
      ].fold(0, (double a, double b) => a + b);
      expect(SqliteLimitLedgerFacts(db).factsFor(day).flowsToday, today);
      snap(day.yyyyMmDd, 20000000);
    }
  });

  // 🆕 미결 495(R393) — 분배금 · 원천징수 · 단주 대금은 벌고 치른 돈이다(외부 입출금이 아니다 — C-45 ①). 그날 손익에서 빼면 안 된다.
  test('🔴 외부 입출금만 센다 — 분배금 · 원천징수 · 단주 대금은 손익에 남는다', () {
    flow('f1', '2026-11-13', 1000000);
    flow('f2', '2026-11-13', 12345, kind: 'DISTRIBUTION');
    flow('f3', '2026-11-16', -500000, kind: 'WITHDRAWAL');
    flow('f4', '2026-11-16', 7000, kind: 'DISTRIBUTION');
    flow('f5', '2026-11-16', -1078, kind: 'TAX_WITHHELD');
    flow('f6', '2026-11-16', 300, kind: 'CASH_IN_LIEU');
    final LimitLedgerFacts f = SqliteLimitLedgerFacts(db)
        .factsFor(const TradeDate('2026-11-16'));
    expect(f.flowsBefore, 1000000);
    expect(f.flowsToday, -500000);
  });
}
