// 🆕 R478(설계 01 §8 미결 619) — 오늘 첫 주문 앞의 계좌별 예수금 읽기(대사가 적어 둔 관측값에서).

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const TradeDate _day = TradeDate('2027-03-02');

/// [day] 의 KST [h]시 [m]분.
DateTime _kst(TradeDate day, int h, int m) =>
    DateTime.parse('${day.yyyyMmDd}T00:00:00Z')
        .add(Duration(hours: h - 9, minutes: m));

class _Clock implements Clock {
  _Clock(this.at);

  DateTime at;

  @override
  DateTime nowUtc() => at;
}

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late SqliteOrderLedger ledger;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_opening_cash_');
    clock = _Clock(_kst(_day, 7, 0));
    db = openLocalLedger(dir.path, RunMode.live, clock: () => clock.at);
    ledger = SqliteOrderLedger(
      db,
      mode: RunMode.live,
      clock: clock,
      kr: frozenExchangeCalendar(Market.kr),
    );
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// [day] [h]:[m] 의 대사 한 줄(진짜 대사가 적는 꼴 그대로).
  Future<void> recon(
    int h,
    int m,
    String cash, {
    TradeDate day = _day,
    String extra = '"trade_date":"x"',
  }) => ledger.recordReconciliation(
    ReconRecord(
      runAtUtc: _kst(day, h, m),
      tradeDate: day,
      action: ReconAction.matched,
      blocking: const <ReconDiff>[],
      discrepanciesJson: cash.isEmpty
          ? '{$extra}'
          : '{$extra,"cash_krw_observed":{$cash}}',
    ),
  );

  Future<void> order(int h, int m, {TradeDate day = _day}) async {
    clock.at = _kst(day, h, m);
    final OrderIntentDraft d = OrderIntentDraft(
      executionDate: day,
      account: 'general',
      strategyId: P0sStrategyIds.sleeveC,
      symbol: '411060',
      side: OrderSide.sell,
      quantity: 15,
      orderType: OrderTypes.limit,
      limitPrice: Decimal.fromInt(107785),
      sizingPrice: Decimal.fromInt(107785),
      logicalDecisionId: 'C-REBAL-2027-02-26',
      decisionId: DecisionIds.forExecution('C-REBAL-2027-02-26', day),
      instrument: InstrumentKind.etf,
    );
    expect(
      await ledger.insertIntent(
        IntentRow.fromDraft(
          d,
          status: IntentStatus.reserved,
          configHash: 'cfg-test',
          execPolicy: ExecPolicy.execute,
          operatingMode: OperatingMode.autoTrade,
        ),
      ),
      isTrue,
    );
  }

  Map<String, String> read() => <String, String>{
    for (final MapEntry<String, Decimal> e in cashBeforeFirstOrder(
      db,
      _day,
    ).entries)
      e.key: '${e.value}',
  };

  test('아침 대사가 적은 계좌별 예수금', () async {
    await recon(7, 0, '"general":"22000","pension":"1310000.5"');
    expect(read(), <String, String>{
      'general': '22000',
      'pension': '1310000.5',
    });
  });

  test('🔴 첫 주문 뒤의 대사는 쓰지 않는다 — 판 돈이 섞였을 수 있다', () async {
    await recon(7, 0, '"general":"22000"');
    await order(9, 10);
    await recon(9, 11, '"general":"1638000"');
    expect(read(), <String, String>{'general': '22000'});
  });

  test('첫 주문 앞의 것이 여럿이면 마지막 값 · 못 읽은 계좌는 앞의 값', () async {
    await recon(7, 0, '"general":"1","pension":"2"');
    await recon(8, 30, '"general":"3","pension":null');
    expect(read(), <String, String>{'general': '3', 'pension': '2'});
  });

  test('🔴 어제 것은 쓰지 않는다 — 그 사이 돈이 오갔을 수 있다 · 어제 주문은 오늘의 «첫 주문»이 아니다', () async {
    const TradeDate before = TradeDate('2027-02-26');
    await order(9, 10, day: before);
    await recon(15, 45, '"general":"9"', day: before);
    expect(read(), isEmpty);
    await recon(7, 0, '"general":"22000"');
    expect(read(), <String, String>{'general': '22000'});
  });

  test('못 읽은 대사 · 예수금 칸이 없는 줄 · 무결성 줄은 건너뛴다', () async {
    await recon(7, 0, '"general":null');
    await recon(7, 1, '');
    db.execute(
      "INSERT INTO reconciliation_log (recon_id, run_at, matched, action_taken) VALUES ('integrity-1', ?, 1, 'INTEGRITY_OK')",
      <Object?>[_kst(_day, 7, 2).toIso8601String()],
    );
    expect(read(), isEmpty);
  });
}
