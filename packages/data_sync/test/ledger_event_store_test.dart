// 🆕 미결 495 — 입출금 · 분배금 기록 저장소(`LEDGER_EVENT_RECORD` · 계약 v1.10 01 §19 · v1.59 01 §67 · 설계 13 §8 R393) — 실 SQLite 파일.
//
// 🔵 잡는 것: ① 한 번에 적는 표(결정 1 · 사건 1 · 현금 1~2 · 접수 1 — 그 밖 0) ② 같은 명령 재전달 = 새 행 0 ③ 거부 = 접수 1행만 · 무결성 = 쓰기 0
//    ④ 무효 = 상쇄 줄(현금 합 0) · 두 번째 무효 거부 · 무효 뒤 다시 적기 ⑤ 겹침 의심(다른 원장 행에서) ⑥ 지난 날 + 스탬프 = 정정 기록 1(정정 이력 목록이
//    그대로 선다) ⑦ 앱 안 모의(마감 평가 뒤 · 가상 현금) ⑧ 투자 안내 = 추정과 견줌 · 자동매매 = 견주지 않음 ⑨ 중간 실패 = 행 0
//    ⑩ 실사 현금 · 가상 현금 · 계층 B · 손실 한도가 새 줄을 제 뜻으로 센다 ⑪ 다른 원장 · 다른 명령 id = 던진다.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

/// 2026-12-23(수) 12:00 KST.
final DateTime _t0 = DateTime.utc(2026, 12, 23, 3);

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '일반',
};

const List<String> _tables = <String>[
  'decision_log',
  'ledger_event',
  'cash_flow',
  'command_inbox',
  'ledger_repair',
  'ledger_repair_detail',
  'ledger_diff',
  'order_intents',
  'positions',
];

Decimal _d(String s) => Decimal.parse(s);

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  int seq = 0;

  void open(RunMode mode) {
    db = openLocalLedger(dir.path, mode, clock: () => _t0);
    db.execute(
      'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
      "VALUES ('open', '2026-12-01', 10000000, 'KRW', 'DEPOSIT', ?, '2026-12-01T01:00:00.000Z', '일반')",
      <Object?>[
        mode == RunMode.simInternal
            ? DecisionReasonCodes.simOpeningBalance
            : DecisionReasonCodes.openingBalance,
      ],
    );
  }

  setUp(() {
    seq = 0;
    dir = Directory.systemTemp.createTempSync('aaq_le_');
    clock = _Clock(_t0);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  SqliteLedgerEventStore store(RunMode mode) => SqliteLedgerEventStore(
    db,
    mode: mode,
    clock: clock,
    kr: frozenExchangeCalendar(Market.kr),
  );

  LedgerEventRecord rec({
    LedgerEventKind kind = LedgerEventKind.withdrawal,
    String date = '2026-12-21',
    String account = '일반',
    String? symbol,
    String? amount = '500000',
    String? tax,
    String? voids,
    bool ack = false,
    String? note,
    RunMode mode = RunMode.live,
    OperatingMode op = OperatingMode.advisory,
  }) => LedgerEventRecord(
    kind: kind,
    effectiveDate: TradeDate(date),
    accountAlias: account,
    symbol: symbol,
    amountKrw: amount == null ? null : _d(amount),
    taxWithheldKrw: tax == null ? null : _d(tax),
    voidsEventId: voids,
    duplicateAck: ack,
    note: note,
    context: CommandContext(
      runMode: mode,
      operatingMode: op,
      leaseEpoch: 7,
      deviceId: 'dev-1',
    ),
  );

  CommandReceipt submit(LedgerEventRecord r, {String? id}) =>
      store(r.context.runMode).submit(
        LedgerEventCommand(
          commandId: id ?? 'cmd-${++seq}',
          nonce: 'n',
          issuedByDeviceId: 'dev-1',
          requestedAt: clock.at,
          record: r,
        ),
        configHash: 'cfg_test',
        accountByStrategy: _accounts,
      );

  Map<String, int> counts() => <String, int>{
    for (final String t in _tables)
      t: db.select('SELECT COUNT(*) AS n FROM $t').first['n'] as int,
  };

  Map<String, int> grown(Map<String, int> before) {
    final Map<String, int> now = counts();
    return <String, int>{
      for (final String t in _tables)
        if (now[t] != before[t]) t: now[t]! - before[t]!,
    };
  }

  Row one(String sql, [List<Object?> args = const <Object?>[]]) =>
      db.select(sql, args).single;

  num cashSum(String alias) =>
      one(
            'SELECT COALESCE(SUM(amount), 0) AS s FROM cash_flow WHERE account_alias = ?',
            <Object?>[alias],
          )['s']
          as num;

  void raise(String flag) => db.execute(
    'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
    <Object?>[flag, _t0.toIso8601String(), '시험'],
  );

  void stamp(String day) => db.execute(
    'INSERT INTO ledger_daily_hash (authored_date, day_hash, chain_hash, hash_format_version, row_counts, created_at) '
    "VALUES (?, ?, ?, 1, '{}', 'x')",
    <Object?>[day, 'd' * 64, 'c' * 64],
  );

  void snap(String day, {String mode = 'SIM_INTERNAL'}) => db.execute(
    'INSERT INTO equity_snapshot (trade_date, total_equity, cash_krw, positions_value, high_water_mark, drawdown, mode) '
    'VALUES (?, 10000000, 0, 0, 10000000, 0, ?)',
    <Object?>[day, mode],
  );

  group('① 적는다', () {
    test('출금 — 결정 · 사건 · 현금 · 접수 한 줄씩(그 밖 0) · 칸 값', () {
      open(RunMode.live);
      final Map<String, int> before = counts();
      final CommandReceipt r = submit(rec(note: '생활비'));
      expect(r.state, CommandState.executed);
      expect(r.stateLabel, LedgerEventTexts.recorded);
      expect(grown(before), <String, int>{
        'decision_log': 1,
        'ledger_event': 1,
        'cash_flow': 1,
        'command_inbox': 1,
      });
      final Row e = one('SELECT * FROM ledger_event');
      expect(e['event_id'], ledgerEventIdOf('cmd-1'));
      expect(e['kind'], 'WITHDRAWAL');
      expect(e['entry_kind'], 'ORIGINAL');
      expect(e['effective_date'], '2026-12-21');
      expect(e['account_alias'], '일반');
      expect(e['amount_krw'], 500000.0);
      expect(e['tax_withheld_krw'], isNull);
      expect(e['command_id'], 'cmd-1');
      expect(e['authored_by_device_id'], 'dev-1');
      expect(e['authored_at'], _t0.toIso8601String());
      expect(e['note'], '생활비');
      final Row d = one('SELECT * FROM decision_log');
      expect(d['decision_id'], e['decision_id']);
      expect(d['kind'], 'WITHDRAWAL');
      expect(d['reason_code'], DecisionReasonCodes.ledgerEventWithdrawal);
      expect(d['trade_date'], '2026-12-23');
      expect(d['mode'], 'LIVE');
      expect(d['strategy_id'], P0sStrategyIds.deposit);
      expect(d['config_hash'], 'cfg_test');
      // 🔴 메모는 사건 표에만 — 현금 줄 note 는 개시 행 표식이 쓰는 칸이다.
      final Row c = one(
        'SELECT * FROM cash_flow WHERE source_event_id = ?',
        <Object?>[e['event_id']],
      );
      expect(c['kind'], 'WITHDRAWAL');
      expect(c['amount'], -500000.0);
      expect(c['trade_date'], '2026-12-21');
      expect(c['currency'], 'KRW');
      expect(c['account_alias'], '일반');
      expect(c['note'], isNull);
      expect(c['recorded_at'], _t0.toIso8601String());
      final Row i = one('SELECT * FROM command_inbox');
      expect(i['kind'], 'LEDGER_EVENT_RECORD');
      expect(i['state'], 'EXECUTED');
      expect(i['decision_id'], e['decision_id']);
      expect(i['run_mode'], 'LIVE');
      expect(i['operating_mode'], 'ADVISORY');
      expect(i['lease_epoch'], 7);
      expect(i['payload_digest'], matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('분배금 + 원천징수 = 현금 두 줄 · 월간 리포트 분배금 읽기 칸(계좌 · 종목 · 금액)', () {
      open(RunMode.live);
      submit(
        rec(
          kind: LedgerEventKind.distribution,
          symbol: '148070',
          amount: '12345',
          tax: '1901',
        ),
      );
      expect(
        <(Object?, Object?)>[
          for (final Row r in db.select(
            'SELECT kind, amount FROM cash_flow WHERE source_event_id IS NOT NULL ORDER BY kind',
          ))
            (r['kind'], r['amount']),
        ],
        <(Object?, Object?)>[
          ('DISTRIBUTION', 12345.0),
          ('TAX_WITHHELD', -1901.0),
        ],
      );
      final Row e = one('SELECT * FROM ledger_event');
      expect(e['symbol'], '148070');
      expect(e['tax_withheld_krw'], 1901.0);
      expect(one('SELECT kind FROM decision_log')['kind'], 'MANUAL');
    });
  });

  test('② 같은 명령 재전달 = 처음 접수 그대로 · 새 행 0 · 다른 명령의 id = 던진다', () {
    open(RunMode.live);
    final CommandReceipt a = submit(rec(), id: 'c1');
    final Map<String, int> after = counts();
    clock.at = _t0.add(const Duration(minutes: 5));
    final CommandReceipt b = submit(rec(), id: 'c1');
    expect(b.state, a.state);
    expect(b.stateLabel, a.stateLabel);
    expect(counts(), after);
    db.execute(
      "UPDATE command_inbox SET kind = 'ALERT_ACK' WHERE command_id = 'c1'",
    );
    expect(() => submit(rec(), id: 'c1'), throwsStateError);
  });

  test('③ 거부 = 접수 1행만 · 무결성 = 쓰기 0 · 풀리면 다시 낼 수 있다', () {
    open(RunMode.live);
    Map<String, int> before = counts();
    final CommandReceipt r = submit(rec(date: '2026-12-20'));
    expect(r.state, CommandState.rejected);
    expect(r.rejectReasonCode, LedgerEventRejectCodes.dateInvalid);
    expect(grown(before), <String, int>{'command_inbox': 1});
    raise(FlagIds.ledgerIntegrity);
    before = counts();
    final CommandReceipt h = submit(rec(), id: 'held');
    expect(h.state, CommandState.heldForIntegrity);
    expect(h.rejectReasonCode, isNull);
    expect(grown(before), isEmpty);
    db.execute('UPDATE trading_block SET cleared_at = ?', <Object?>[
      _t0.toIso8601String(),
    ]);
    expect(submit(rec(), id: 'held').state, CommandState.executed);
  });

  test('④ 무효 = 상쇄 줄(현금 합 그대로) · 원 줄 그대로 · 두 번째 무효 거부 · 무효 뒤 같은 값 다시 적기', () {
    open(RunMode.live);
    final num start = cashSum('일반');
    submit(
      rec(
        kind: LedgerEventKind.distribution,
        symbol: '148070',
        amount: '12345',
        tax: '1901',
      ),
      id: 'c1',
    );
    expect(cashSum('일반'), start + 12345 - 1901);
    final String id = ledgerEventIdOf('c1');
    final LedgerEventRecord v = rec(
      kind: LedgerEventKind.distribution,
      amount: null,
      voids: id,
    );
    final Map<String, int> before = counts();
    final CommandReceipt r = submit(v, id: 'v1');
    expect(r.stateLabel, LedgerEventTexts.voidRecorded);
    expect(grown(before), <String, int>{
      'decision_log': 1,
      'ledger_event': 1,
      'cash_flow': 2,
      'command_inbox': 1,
    });
    expect(cashSum('일반'), start);
    final Row e = one(
      "SELECT * FROM ledger_event WHERE entry_kind = 'REVERSAL'",
    );
    expect(e['reverses_event_id'], id);
    expect(e['amount_krw'], isNull);
    expect(e['symbol'], isNull);
    final SqliteLedgerEventStore s = store(RunMode.live);
    expect(s.originalOf(id)!.reversed, isTrue);
    expect(s.originalOf(ledgerEventIdOf('v1')), isNull);
    expect(s.recent(limit: 10), hasLength(1));
    final CommandReceipt again = submit(v, id: 'v2');
    expect(again.rejectReasonCode, LedgerEventRejectCodes.voidTargetNotActive);
    expect(cashSum('일반'), start);
    expect(
      submit(
        rec(
          kind: LedgerEventKind.distribution,
          symbol: '148070',
          amount: '12345',
        ),
      ).state,
      CommandState.executed,
    );
  });

  test('④ 최근 기록 = 나중에 적은 것부터 · 줄 수를 넘으면 오래된 것이 빠진다', () {
    open(RunMode.live);
    for (final String amount in <String>['100', '200', '300']) {
      submit(rec(amount: amount));
      clock.at = clock.at.add(const Duration(minutes: 1));
    }
    List<String?> amounts(int limit) => <String?>[
      for (final StoredLedgerEvent e in store(
        RunMode.live,
      ).recent(limit: limit))
        e.amountKrw?.toString(),
    ];
    expect(amounts(10), <String>['300', '200', '100']);
    expect(amounts(2), <String>['300', '200']);
  });

  test('⑤ 겹침 의심 = 거부 + 재제출 선택지 · 확인하면 적는다 · 하루 지나면 묻지 않는다', () {
    open(RunMode.live);
    submit(rec());
    final CommandReceipt r = submit(rec());
    expect(r.rejectReasonCode, LedgerEventRejectCodes.duplicateSuspected);
    expect(r.retryCode, AdviceRetryCodes.duplicateAck);
    expect(r.retryLabel, LedgerEventTexts.duplicateRetry);
    expect(submit(rec(ack: true)).state, CommandState.executed);
    clock.at = _t0.add(const Duration(hours: 24));
    expect(submit(rec()).state, CommandState.executed);
  });

  test('⑥ 지난 날 + 스탬프 = 정정 기록 1 · 정정 이력이 그대로 선다 · 오늘 · 스탬프 없음 = 0', () {
    open(RunMode.live);
    submit(rec());
    expect(counts()['ledger_repair'], 0);
    stamp('2026-12-22');
    submit(rec(date: '2026-12-23', amount: '1000'));
    expect(counts()['ledger_repair'], 0);
    submit(
      rec(date: '2026-12-22', amount: '2000'),
      id: 'past',
    );
    expect(counts()['ledger_repair'], 1);
    final StoredLedgerRepair r = storedLedgerRepairs(db).single;
    expect(r.originCode, OriginCodes.externalCashflow);
    expect(r.recomputedFrom, '2026-12-22');
    expect(r.chainHash, 'c' * 64);
    expect(r.diffId, ledgerEventIdOf('past'));
    final LedgerRepairRow row = SqliteLedgerRepository(
      db,
      clock: clock,
    ).repairs().rows.single;
    expect(row.toJson().toString(), contains('2026-12-22'));
    expect(row.toJson().toString(), isNot(contains('2,000')));
  });

  group('⑦ 앱 안 모의', () {
    test('마감 평가가 끝난 날 = 현금은 그다음 거래일 · 정정 기록 0', () {
      open(RunMode.simInternal);
      snap('2026-12-22');
      stamp('2026-12-22');
      submit(rec(mode: RunMode.simInternal, op: OperatingMode.autoTrade));
      final Row c = one(
        'SELECT trade_date FROM cash_flow WHERE source_event_id IS NOT NULL',
      );
      expect(c['trade_date'], '2026-12-23');
      expect(
        one('SELECT effective_date FROM ledger_event')['effective_date'],
        '2026-12-21',
      );
      expect(counts()['ledger_repair'], 0);
    });

    test('가상 현금보다 큰 출금 = 거부 · 딱 맞는 출금 = 적음(가상 현금 0) · 그 계좌만 본다', () {
      open(RunMode.simInternal);
      CommandReceipt w(String amount, {String account = '일반'}) => submit(
        rec(
          mode: RunMode.simInternal,
          op: OperatingMode.autoTrade,
          amount: amount,
          account: account,
        ),
      );
      final CommandReceipt r = w('10000001');
      expect(r.rejectReasonCode, LedgerEventRejectCodes.amountInvalid);
      expect(r.stateLabel, contains('10,000,000원'));
      expect(
        w('1', account: '연금저축').rejectReasonCode,
        LedgerEventRejectCodes.amountInvalid,
      );
      expect(w('10000000').state, CommandState.executed);
      expect(
        SqliteSimLedgerView(
          db,
          account: '일반',
          strategies: const <String>{P0sStrategyIds.sleeveA},
          clock: clock,
        ).orderableCashTextNow(),
        '0',
      );
    });
  });

  group('⑧ 추정과 견주기', () {
    test('투자 안내 — 추정보다 큰 출금 · 모르는 종목의 분배금 = 적고 실사를 가리킨다', () {
      open(RunMode.live);
      expect(
        submit(rec(amount: '10000001')).stateLabel,
        '${LedgerEventTexts.recorded}${LedgerEventTexts.driftTail}',
      );
      db.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', '148070', ?, 3, 1000, '2026-12-03', 'x')",
        <Object?>[P0sStrategyIds.sleeveC],
      );
      CommandReceipt dist(String symbol) => submit(
        rec(
          kind: LedgerEventKind.distribution,
          symbol: symbol,
          amount: '${100 + seq}',
        ),
      );
      expect(dist('148070').stateLabel, LedgerEventTexts.recorded);
      expect(dist('069500').stateLabel, contains(LedgerEventTexts.driftTail));
    });

    test('다른 계좌가 든 종목 = 이 계좌에는 모르는 종목이다', () {
      open(RunMode.live);
      db.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', '379800', ?, 3, 1000, '2026-12-03', 'x')",
        <Object?>[P0sStrategyIds.sleeveB],
      );
      CommandReceipt dist(String account) => submit(
        rec(
          kind: LedgerEventKind.distribution,
          account: account,
          symbol: '379800',
          amount: '${100 + seq}',
        ),
      );
      expect(dist('연금저축').stateLabel, LedgerEventTexts.recorded);
      expect(dist('일반').stateLabel, contains(LedgerEventTexts.driftTail));
    });

    test('자동매매(실전) = 견주지 않는다(브로커 대조 몫)', () {
      open(RunMode.live);
      expect(
        submit(rec(amount: '10000001', op: OperatingMode.autoTrade)).stateLabel,
        LedgerEventTexts.recorded,
      );
    });
  });

  test('⑨ 중간 실패 = 행 0 · ⑪ 다른 원장의 명령 = 던진다', () {
    open(RunMode.live);
    final Map<String, int> before = counts();
    db.execute(
      'CREATE TEMP TRIGGER t_fail BEFORE INSERT ON command_inbox '
      "BEGIN SELECT RAISE(ABORT, 'x'); END",
    );
    expect(() => submit(rec()), throwsA(isA<SqliteException>()));
    db.execute('DROP TRIGGER t_fail');
    expect(counts(), before);
    expect(db.autocommit, isTrue);
    final LedgerEventRecord other = rec(mode: RunMode.simInternal);
    expect(
      () => store(RunMode.live).submit(
        LedgerEventCommand(
          commandId: 'x',
          nonce: 'n',
          issuedByDeviceId: 'dev-1',
          requestedAt: _t0,
          record: other,
        ),
        configHash: 'cfg_test',
        accountByStrategy: _accounts,
      ),
      throwsStateError,
    );
    expect(counts(), before);
  });

  test('⑩ 다른 셈이 새 줄을 제 뜻으로 센다 — 실사 현금(전부) · 손실 한도(외부 입출금만)', () {
    open(RunMode.live);
    submit(rec(date: '2026-12-23', amount: '300000'));
    submit(
      rec(
        kind: LedgerEventKind.distribution,
        date: '2026-12-23',
        symbol: '148070',
        amount: '10000',
        tax: '1540',
      ),
    );
    expect(
      selfReportLedgerCashOf(
        SqliteSelfReportSource(
          db,
          clock: clock,
        ).cashFactsOf(TradeDate('2026-12-23'), '일반'),
      ),
      _d('9708460'),
    );
    expect(
      SqliteLimitLedgerFacts(db).factsFor(TradeDate('2026-12-23')).flowsToday,
      -300000,
    );
    expect(store(RunMode.live).openedOn(), TradeDate('2026-12-01'));
  });
}
