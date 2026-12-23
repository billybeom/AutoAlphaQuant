// 🆕 R280 — `M5-13` 원장 실사 해소 게이트 원장 원천(01 §8 미결 226 · 계약 v1.37 §46 K319 ~ K321) — 실 SQLite(live 원장).
//
// 🔴 같은 달 다시 실사 없음(미결 260) · 0오차 = 그 계좌 기준일까지 RESOLVED · 플래그 해제(K321 ④) = 실사 기록 트랜잭션 안 · 대응 계좌
//    전부 발동 뒤 기준일 0오차 · 보관 일괄 확정(K319) = 한 트랜잭션(앱은 막아 둠 — 미결 267) · 발동(K321 ①) = 문턱 값 없으면 0.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

final DateTime _t0 = DateTime.utc(2026, 10, 2, 3);

class _Clock implements Clock {
  _Clock(this.now);
  DateTime now;
  @override
  DateTime nowUtc() => now;
}

const CommandContext _ctx = CommandContext(
  runMode: RunMode.live,
  operatingMode: OperatingMode.advisory,
  leaseEpoch: 0,
  deviceId: 'dev-1',
);

const List<String> _accounts = <String>['일반', '연금저축'];

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

SelfReportBalance _wire(String alias, String asOf) => SelfReportBalance(
  asOfTradeDate: TradeDate(asOf),
  purpose: SelfReportPurpose.periodicAudit,
  sessionStartedAt: DateTime.utc(2026, 10, 2, 2),
  lines: const <SelfReportLine>[
    SelfReportLine(symbol: '133690', symbolLabel: '133690', quantity: 242),
  ],
  cashKrw: Decimal.fromInt(1250000),
  accountAlias: alias,
  declaredComplete: true,
  context: _ctx,
);

List<SelfReportDiffRow> _qty(String alias, String asOf, Map<String, int> d) =>
    selfReportDiffRowsOf(
      asOf: TradeDate(asOf),
      alias: alias,
      diffs: <SelfReportQuantityDiff>[
        for (final MapEntry<String, int> e in d.entries)
          SelfReportQuantityDiff(symbol: e.key, ledger: e.value, reported: 0),
      ],
    );

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  int seq = 0;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('r280_');
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t0);
    clock = _Clock(_t0);
    seq = 0;
  });

  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  SqliteSelfReportSource sr() => SqliteSelfReportSource(db, clock: clock);
  SqliteSelfAuditResolveSource gate() => SqliteSelfAuditResolveSource(db);

  void record(
    String alias,
    String asOf, {
    List<SelfReportDiffRow> diffs = const <SelfReportDiffRow>[],
    List<String> accounts = _accounts,
    DateTime? at,
    SelfReportCashCheck check = SelfReportCashCheck.noTolerance,
    double? tolerance,
  }) => sr().record(
    wire: _wire(alias, asOf),
    commandId: 'cmd-${++seq}',
    deviceId: 'dev-1',
    reportedAtUtc: at ?? _t0,
    diffs: diffs,
    cashCheck: check,
    cashToleranceKrw: tolerance,
    stateLabel: SelfReportTexts.executed,
    runMode: RunMode.live,
    operatingMode: OperatingMode.advisory,
    leaseEpoch: 0,
    accounts: accounts,
  );

  Map<String, String> statuses() => <String, String>{
    for (final Row r in db.select(
      'SELECT diff_id, status FROM ledger_diff ORDER BY diff_id',
    ))
      r['diff_id'] as String: r['status'] as String,
  };

  int count(String sql, [List<Object?> args = const <Object?>[]]) =>
      db.select(sql, args).first.columnAt(0) as int;

  void flag(String flagId, String setAt) => db.execute(
    'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
    <Object?>[flagId, setAt, 'test'],
  );

  group('한 번 · 0오차 닫기(R234 · K320)', () {
    test('🔴 같은 기준일 · 계좌 두 번째 = 거부 — 열린 차이가 있어도 · 0오차로 와도(원장 숫자 베끼기) · 쓰기 0 · 차이 · 플래그 그대로', () {
      const String asOf = '2026-09-30';
      flag(FlagIds.adviceLedgerUnverified, '2026-09-01T00:30:00.000Z');
      record('일반', asOf);
      record(
        '연금저축',
        asOf,
        diffs: _qty('연금저축', asOf, <String, int>{'133690': 245}),
      );
      final String diffs = db.select('SELECT * FROM ledger_diff').toString();
      expect(statuses().values, <String>['OPEN']);
      expect(() => record('연금저축', asOf), throwsStateError);
      expect(
        () => record(
          '연금저축',
          asOf,
          diffs: _qty('연금저축', asOf, <String, int>{'069500': 1}),
        ),
        throwsStateError,
      );
      expect(db.select('SELECT * FROM ledger_diff').toString(), diffs);
      expect(count('SELECT COUNT(*) FROM self_report_balance'), 2);
      expect(count('SELECT COUNT(*) FROM command_inbox'), 2);
      expect(gate().unverifiedSetAt(), isNotNull);
    });

    test('🔴 0오차 = 그 계좌 · 그 기준일까지만 RESOLVED(다른 계좌 · 더 늦은 기준일 = 그대로) · 닫혀도 그 달 실사는 «0오차 아님»', () {
      String one(String alias, String asOf) {
        final List<SelfReportDiffRow> d = _qty(alias, asOf, <String, int>{
          '133690': 1,
        });
        record(alias, asOf, diffs: d);
        return d.single.diffId;
      }

      final String jul = one('연금저축', '2026-07-31');
      final String aug = one('연금저축', '2026-08-31');
      final String other = one('일반', '2026-08-31');
      final String oct = one('연금저축', '2026-10-30');
      expect(statuses().values.toSet(), <String>{'OPEN'});
      record('연금저축', '2026-09-30');
      expect(statuses(), <String, String>{
        jul: 'RESOLVED',
        aug: 'RESOLVED',
        other: 'OPEN',
        oct: 'OPEN',
      });
      expect(
        sr().zeroErrorAudit(const TradeDate('2026-08-31'), '연금저축'),
        isFalse,
      );
      expect(
        sr().zeroErrorAudit(const TradeDate('2026-09-30'), '연금저축'),
        isTrue,
      );
      expect(gate().latestZeroError(), <String, TradeDate>{
        '연금저축': const TradeDate('2026-09-30'),
      });
      expect(
        gate()
            .openSelfReportDiffs()
            .map((StoredLedgerDiff d) => d.diffId)
            .toSet(),
        <String>{other, oct},
      );
    });

    test(
      '🔴 차이를 남긴 실사는 그 행이 다른 길로 닫혀도(받아들임 · 해소) «0오차» 가 되지 않는다 — 해제에 세지 않는다',
      () {
        flag(FlagIds.adviceLedgerUnverified, '2026-09-01T00:30:00.000Z');
        record('일반', '2026-09-30');
        record(
          '연금저축',
          '2026-09-30',
          diffs: _qty('연금저축', '2026-09-30', <String, int>{'133690': 1}),
        );
        for (final String st in <String>['ACCEPTED', 'RESOLVED']) {
          db.execute('UPDATE ledger_diff SET status = ?', <Object?>[st]);
          expect(gate().latestZeroError().keys, <String>['일반'], reason: st);
          expect(
            releaseAdviceLedgerUnverifiedIn(
              db,
              accounts: _accounts,
              nowUtc: _t0,
            ),
            isFalse,
            reason: st,
          );
        }
        expect(gate().unverifiedSetAt(), isNotNull);
      },
    );
  });

  group('플래그 해제(K321 ④)', () {
    test('🔴 대응 계좌 전부 발동한 날 이후 기준일 0오차 = 그 실사 트랜잭션에서 내림(수동 해제 0)', () {
      flag(FlagIds.adviceLedgerUnverified, '2026-09-01T00:30:00.000Z');
      expect(gate().unverifiedSetAt(), DateTime.utc(2026, 9, 1, 0, 30));
      record('일반', '2026-09-30');
      expect(gate().unverifiedSetAt(), isNotNull, reason: '연금저축 아직');
      record('연금저축', '2026-08-31');
      expect(gate().unverifiedSetAt(), isNotNull, reason: '기준일이 발동일 앞');
      record(
        '연금저축',
        '2026-09-30',
        diffs: _qty('연금저축', '2026-09-30', <String, int>{'133690': 1}),
      );
      expect(gate().unverifiedSetAt(), isNotNull, reason: '0오차 아님');
      record('연금저축', '2026-10-30', at: DateTime.utc(2026, 11, 2, 5));
      expect(gate().unverifiedSetAt(), isNull);
      final Row r = db.select(
        'SELECT cleared_at, cleared_by FROM trading_block WHERE flag_id = ?',
        <Object?>[FlagIds.adviceLedgerUnverified],
      ).single;
      expect(r['cleared_by'], 'auto:self_audit_resolve');
      expect(r['cleared_at'], '2026-11-02T05:00:00.000Z');
    });

    test('대응 계좌 0 = 풀지 않는다 · 플래그 없음 = 쓰기 0', () {
      flag(FlagIds.adviceLedgerUnverified, '2026-09-01T00:30:00.000Z');
      record('일반', '2026-09-30', accounts: const <String>[]);
      expect(gate().unverifiedSetAt(), isNotNull);
      expect(
        releaseAdviceLedgerUnverifiedIn(
          db,
          accounts: const <String>['일반'],
          nowUtc: _t0,
        ),
        isTrue,
      );
      expect(
        releaseAdviceLedgerUnverifiedIn(
          db,
          accounts: const <String>['일반'],
          nowUtc: _t0,
        ),
        isFalse,
      );
    });
  });

  group('🔴 R291 해제 · 닫기를 좁힘(#364 안전 검토 F5 · F12)', () {
    const SelfReportCashCheck compared = SelfReportCashCheck.compared;
    void up() =>
        flag(FlagIds.adviceLedgerUnverified, '2026-09-15T00:30:00.000Z');
    bool standing() => gate().unverifiedSetAt() != null;
    List<SelfReportDiffRow> cash(String alias, String asOf) =>
        selfReportCashDiffRowsOf(
          asOf: TradeDate(asOf),
          alias: alias,
          verdict: SelfReportCashMismatch(
            ledgerKrw: Decimal.fromInt(1300000),
            reportedKrw: Decimal.fromInt(1250000),
            toleranceKrw: Decimal.fromInt(1000),
          ),
        );
    List<SelfReportDiffRow> one(String alias, String asOf) =>
        _qty(alias, asOf, <String, int>{'133690': 1});

    test('F5 — 0오차 뒤의 실사가 차이를 남겼으면 풀지 않는다 · 그 계좌의 다음 0오차에서 내린다', () {
      up();
      record('일반', '2026-09-30');
      record('연금저축', '2026-09-30', diffs: one('연금저축', '2026-09-30'));
      record('일반', '2026-10-30', diffs: one('일반', '2026-10-30'));
      record('연금저축', '2026-10-30');
      expect(standing(), isTrue, reason: '일반 10월 실사 = 차이');
      expect(gate().latestZeroError(), <String, TradeDate>{
        '연금저축': const TradeDate('2026-10-30'),
        '일반': const TradeDate('2026-09-30'),
      }, reason: '미처리 갭의 원천은 그대로');
      record('일반', '2026-11-30');
      expect(standing(), isFalse);
    });

    test('🔴 R392 — 차이가 열린 계좌를 대응에서 빼도 나머지만으로 풀지 않는다 → 그 계좌의 0오차 실사가 차이를 닫고 같은 트랜잭션에서 내린다(미결 282)', () {
      const List<String> now = <String>['일반'];
      up();
      record('연금저축', '2026-09-30', diffs: one('연금저축', '2026-09-30'));
      record('일반', '2026-09-30', accounts: now);
      expect(standing(), isTrue, reason: '연금저축 차이가 열려 있다');
      record(
        '연금저축',
        '2026-10-30',
        accounts: now,
        at: DateTime.utc(2026, 11, 2, 5),
      );
      expect(statuses().values, <String>['RESOLVED']);
      expect(standing(), isFalse);
    });

    test('F5 — 나중에 낸 옛 달 0오차가 더 늦은 달의 열린 차이를 넘어 풀지 못한다', () {
      up();
      record('연금저축', '2026-10-30');
      record('일반', '2026-10-30', diffs: one('일반', '2026-10-30'));
      record('일반', '2026-09-30');
      expect(standing(), isTrue);
      expect(statuses().values, <String>['OPEN']);
    });

    test('F5 — 마지막 실사의 차이 행이 다른 길로 닫혀도(받아들임 · 해소) 그 실사는 0오차가 아니다', () {
      up();
      record('일반', '2026-09-30');
      record('연금저축', '2026-09-30', accounts: const <String>[]);
      record(
        '일반',
        '2026-10-30',
        diffs: one('일반', '2026-10-30'),
        accounts: const <String>[],
      );
      for (final String st in <String>['ACCEPTED', 'RESOLVED']) {
        db.execute('UPDATE ledger_diff SET status = ?', <Object?>[st]);
        expect(
          releaseAdviceLedgerUnverifiedIn(db, accounts: _accounts, nowUtc: _t0),
          isFalse,
          reason: st,
        );
      }
      expect(standing(), isTrue);
    });

    test('마지막 실사가 0오차여도 늦게 낸 옛 달의 열린 차이가 남았으면 풀지 않는다 · 다음 0오차가 닫고 내린다', () {
      up();
      record('일반', '2026-09-30');
      record('일반', '2026-08-31', diffs: one('일반', '2026-08-31'));
      record('연금저축', '2026-09-30');
      expect(standing(), isTrue, reason: '일반 8월 차이가 열려 있다');
      record('일반', '2026-10-30');
      expect(statuses().values, <String>['RESOLVED']);
      expect(standing(), isFalse);
    });

    test('🔴 R392 — 대응에서 빠진 계좌의 열린 차이도 막는다(그 계좌의 L-3 가 열려 닫을 길이 있다) · 차이 없이 빠진 계좌는 막지 않는다', () {
      up();
      record(
        '옛계좌',
        '2026-09-30',
        diffs: one('옛계좌', '2026-09-30'),
        accounts: const <String>[],
      );
      record('빈계좌', '2026-08-31', accounts: const <String>[]);
      record('일반', '2026-09-30');
      record('연금저축', '2026-09-30');
      expect(standing(), isTrue);
      record('옛계좌', '2026-10-30', at: DateTime.utc(2026, 11, 2, 5));
      expect(standing(), isFalse);
    });

    for (final SelfReportCashCheck check in <SelfReportCashCheck>[
      SelfReportCashCheck.noTolerance,
      SelfReportCashCheck.ledgerUnknown,
    ]) {
      test(
        'F12 — 현금을 대조하지 않은 0오차(${check.wire}) = 수량 차이만 닫는다 · 현금 차이 · 플래그 그대로',
        () {
          up();
          const String sep = '2026-09-30';
          final List<SelfReportDiffRow> q = one('일반', sep);
          final List<SelfReportDiffRow> c = cash('일반', sep);
          record('연금저축', sep, check: compared, tolerance: 1000);
          record(
            '일반',
            sep,
            diffs: <SelfReportDiffRow>[...q, ...c],
            check: compared,
            tolerance: 1000,
          );
          record('일반', '2026-10-30', check: check);
          expect(statuses(), <String, String>{
            q.single.diffId: 'RESOLVED',
            c.single.diffId: 'OPEN',
          });
          expect(
            sr().zeroErrorAudit(const TradeDate('2026-10-30'), '일반'),
            isTrue,
            reason: '0오차 뜻은 그대로(현금 = 대조한 때만 · K321 ④)',
          );
          expect(standing(), isTrue, reason: '열린 현금 차이가 남았다');
          record('일반', '2026-11-30', check: compared, tolerance: 1000);
          expect(statuses().values.toSet(), <String>{'RESOLVED'});
          expect(standing(), isFalse);
        },
      );
    }

    test('F12 — 현금을 대조한 실사라도 차이를 남겼으면 아무것도 닫지 않는다', () {
      record(
        '일반',
        '2026-09-30',
        diffs: cash('일반', '2026-09-30'),
        check: compared,
        tolerance: 1000,
      );
      record(
        '일반',
        '2026-10-30',
        diffs: one('일반', '2026-10-30'),
        check: compared,
        tolerance: 1000,
      );
      expect(statuses().values, <String>['OPEN', 'OPEN']);
    });

    test('대조하지 않는 축(체결 줄 · 체인 해시)의 열린 자가 보고 행은 실사가 닫지 않는다', () {
      record('일반', '2026-09-30', diffs: one('일반', '2026-09-30'));
      for (final String axis in <String>['EXECUTION_ROW', 'CHAIN_HASH']) {
        db.execute('UPDATE ledger_diff SET axis = ?', <Object?>[axis]);
        record(
          '일반',
          axis == 'EXECUTION_ROW' ? '2026-10-30' : '2026-11-30',
          check: compared,
          tolerance: 1000,
        );
        expect(statuses().values, <String>['OPEN'], reason: axis);
      }
    });
  });

  group('🔴 R302 발동 앞에 낸 실사는 세지 않는다(01 §8 미결 268 · #364 안전 검토 F13)', () {
    const String sep = '2026-09-30';
    // 9월 기준일 = 09-30 · `L-3` 는 그날 18:00 KST 부터 열린다 · 발동 = 18:30 KST(엔진 일정 `daily_data`) · 앞 = 18:10 · 뒤 = 21:00.
    const String raised = '2026-09-30T09:30:00.000Z';
    final DateTime before = DateTime.utc(2026, 9, 30, 9, 10);
    final DateTime after = DateTime.utc(2026, 9, 30, 12);
    void up([String at = raised]) => flag(FlagIds.adviceLedgerUnverified, at);
    bool standing() => gate().unverifiedSetAt() != null;

    test('같은 날 기준일이라도 발동 앞에 낸 0오차는 풀지 못한다 · 그 계좌의 다음 달 0오차에서 내린다', () {
      record('일반', sep, at: before);
      up();
      record('연금저축', sep, at: after);
      expect(standing(), isTrue, reason: '일반 = 발동 앞에 낸 실사');
      expect(gate().latestZeroError(), <String, TradeDate>{
        '연금저축': const TradeDate(sep),
        '일반': const TradeDate(sep),
      }, reason: '미처리 갭의 원천은 그대로');
      expect(gate().zeroErrorFiledAt(), <String, DateTime>{
        '연금저축': after,
        '일반': before,
      });
      record('일반', '2026-10-30', at: DateTime.utc(2026, 11, 2, 3));
      expect(standing(), isFalse);
    });

    test('대응 계좌의 뒤쪽 차례여도 같다 · 전부 발동 앞이면 풀지 않는다', () {
      record('연금저축', sep, at: before);
      record('일반', sep, at: before);
      up();
      expect(
        releaseAdviceLedgerUnverifiedIn(db, accounts: _accounts, nowUtc: after),
        isFalse,
      );
      record('일반', '2026-10-30', at: DateTime.utc(2026, 11, 2, 3));
      expect(standing(), isTrue, reason: '연금저축 = 발동 앞에 낸 실사');
      record('연금저축', '2026-10-30', at: DateTime.utc(2026, 11, 2, 4));
      expect(standing(), isFalse);
    });

    for (final (int, bool) c in <(int, bool)>[
      (-1, true),
      (0, true),
      (1, false),
    ]) {
      test('경계 — 낸 시각 = 발동 시각 ${c.$1}µs → 플래그 ${c.$2 ? '그대로' : '내림'}', () {
        const String at = '2026-09-30T11:30:00.500Z';
        up(at);
        record(
          '일반',
          sep,
          accounts: const <String>['일반'],
          at: DateTime.parse(at).add(Duration(microseconds: c.$1)),
        );
        expect(standing(), c.$2);
      });
    }

    test('발동 뒤에 낸 옛 달 0오차가 발동 앞에 낸 이번 달 실사를 대신하지 못한다', () {
      record('일반', sep, at: before);
      up();
      record('일반', '2026-08-31', at: after);
      record('연금저축', sep, at: after);
      expect(standing(), isTrue);
    });

    test('발동 앞에 낸 옛 달 0오차는 발동 뒤에 낸 이번 달 실사를 막지 않는다', () {
      record('일반', '2026-08-31', at: before);
      up();
      record('일반', sep, at: after);
      record('연금저축', sep, at: after);
      expect(standing(), isFalse);
    });

    test('내린 뒤 같은 날 다시 서면 먼저 낸 실사를 다시 쓰지 못한다', () {
      up();
      record('일반', sep, at: after);
      record('연금저축', sep, at: after);
      expect(standing(), isFalse);
      expect(
        gate().raiseUnverified(
          raise: true,
          nowUtc: DateTime.utc(2026, 9, 30, 13),
          reason: 'test',
        ),
        isTrue,
      );
      expect(
        releaseAdviceLedgerUnverifiedIn(
          db,
          accounts: _accounts,
          nowUtc: DateTime.utc(2026, 9, 30, 14),
        ),
        isFalse,
      );
      expect(standing(), isTrue);
    });

    test('발동한 날 = 한국 날 — UTC 로는 같은 날이라도 기준일이 발동일 앞이면 낸 시각이 뒤여도 세지 않는다', () {
      // 2026-09-30T15:30Z = 10-01 00:30 KST.
      up('2026-09-30T15:30:00.000Z');
      record(
        '일반',
        sep,
        accounts: const <String>['일반'],
        at: DateTime.utc(2026, 9, 30, 16),
      );
      expect(standing(), isTrue);
    });

    test(
      '같은 기준일 · 계좌 줄이 둘이면(원장에 직접 든 줄) 먼저 낸 시각으로 본다 · 시각을 읽지 못하는 줄 = 세지 않는다',
      () {
        void raw(String id, String alias, String at) => db.execute(
          'INSERT INTO self_report_balance (report_id, as_of_trade_date, account_alias, session_started_at, '
          'cash_krw, declared_complete, device_id, command_id, reported_at, cash_check) '
          "VALUES (?, ?, ?, '2026-09-30T06:40:00.000Z', 0, 1, 'dev-1', ?, ?, 'NO_TOLERANCE')",
          <Object?>[id, sep, alias, id, at],
        );
        bool release(String alias) => releaseAdviceLedgerUnverifiedIn(
          db,
          accounts: <String>[alias],
          nowUtc: after,
        );
        up();
        const String bad = '어제 밤';
        final String b = before.toIso8601String();
        final String a = after.toIso8601String();
        raw('a1', '먼저', b);
        raw('a2', '먼저', a);
        raw('b1', '나중', a);
        raw('b2', '나중', b);
        raw('c1', '못읽음', bad);
        raw('d1', '섞임', a);
        raw('d2', '섞임', bad);
        raw('e1', '섞임2', bad);
        raw('e2', '섞임2', a);
        raw('f1', '둘 다 뒤', a);
        raw('f2', '둘 다 뒤', DateTime.utc(2026, 9, 30, 13).toIso8601String());
        for (final String x in <String>['먼저', '나중', '못읽음', '섞임', '섞임2']) {
          expect(release(x), isFalse, reason: x);
        }
        // 읽지 못하는 줄이 있어도 새 실사 기록은 막히지 않는다(미처리 갭의 원천 = 기준일만 · 그대로).
        record('연금저축', '2026-10-30', at: DateTime.utc(2026, 11, 2, 3));
        expect(gate().latestZeroError()['못읽음'], const TradeDate(sep));
        expect(gate().zeroErrorFiledAt(), <String, DateTime>{
          '먼저': before,
          '나중': before,
          '둘 다 뒤': after,
          '연금저축': DateTime.utc(2026, 11, 2, 3),
        });
        expect(standing(), isTrue);
        expect(release('둘 다 뒤'), isTrue);
      },
    );
  });

  group('보관 일괄 확정(K319)', () {
    void held(String id, String at, {String kind = 'SELF_REPORT_BALANCE'}) =>
        db.execute(
          'INSERT INTO command_inbox(command_id, kind, ingested_at, state, state_label, reject_reason_code, '
          "decision_id, run_mode, operating_mode, lease_epoch, payload_digest) VALUES (?, ?, ?, 'HELD_FOR_INTEGRITY', "
          "'보류됨', NULL, NULL, 'LIVE', 'ADVISORY', 0, 'd')",
          <Object?>[id, kind, at],
        );

    test('🔴 판정(인자 → 무결성 → 묶음) · 거부 = 쓰기 0 · 확정 = 묶음 전부 RECEIVED(엔진 글자 · 확정 시각) · 버림 0', () {
      held('cmd_b', '2026-09-02T01:31:00.000Z');
      held('cmd_a', '2026-09-02T01:14:00.000Z', kind: 'JOURNAL_DRAFT');
      final List<StoredHeldCommand> h = gate().heldCommands();
      final String id = heldReviewIdOf(h)!;
      final DateTime now = DateTime.utc(2026, 9, 2, 1, 40);
      HeldReviewWrite go(Map<String, String> a) =>
          gate().confirmHeld(args: a, nowUtc: now);
      expect(
        go(const <String, String>{'review_id': '그냥 다 확정'}).code,
        HeldReviewResultCodes.argsInvalid,
      );
      flag(FlagIds.ledgerIntegrity, '2026-09-02T00:00:00.000Z');
      expect(gate().integrityActive(), isTrue);
      expect(
        go(<String, String>{'review_id': id}).code,
        HeldReviewResultCodes.integrityActive,
      );
      db.execute(
        "UPDATE trading_block SET cleared_at = '2026-09-02T01:35:00.000Z' WHERE flag_id = ?",
        <Object?>[FlagIds.ledgerIntegrity],
      );
      expect(
        go(const <String, String>{'review_id': 'hr_000000000000'}).code,
        HeldReviewResultCodes.stale,
      );
      expect(
        count(
          "SELECT COUNT(*) FROM command_inbox WHERE state = 'HELD_FOR_INTEGRITY'",
        ),
        2,
      );
      // 판정만(읽기) = 같은 차례 · 쓰기 0.
      expect(gate().judgeHeld(<String, String>{'review_id': id}), isNull);
      expect(
        gate().judgeHeld(const <String, String>{'review_id': '전부'}),
        HeldReviewResultCodes.argsInvalid,
      );
      expect(gate().heldCommands(), hasLength(2));
      final HeldReviewWrite ok = go(<String, String>{'review_id': id});
      expect((ok.code, ok.confirmed), (null, 2));
      expect(
        <(String, String, String)>[
          for (final Row r in db.select(
            'SELECT command_id, state, state_label FROM command_inbox ORDER BY command_id',
          ))
            (
              r['command_id'] as String,
              r['state'] as String,
              r['state_label'] as String,
            ),
        ],
        <(String, String, String)>[
          (
            'cmd_a',
            'RECEIVED',
            '접수됨: 2026-09-02 10:40 보관 확정 · 같은 요청이 다시 들어오면 처리합니다',
          ),
          (
            'cmd_b',
            'RECEIVED',
            '접수됨: 2026-09-02 10:40 보관 확정 · 같은 요청이 다시 들어오면 처리합니다',
          ),
        ],
      );
      expect(gate().heldCommands(), isEmpty);
      expect(
        go(<String, String>{'review_id': id}).code,
        HeldReviewResultCodes.stale,
      );
    });
  });

  group('미처리 갭 원천 · 발동(K321 ① ②)', () {
    void advice(
      String id, {
      required String from,
      required String until,
      String status = 'EXPIRED',
      String kind = 'ENTRY',
      String? account = '일반',
      String? close,
    }) => db.execute(
      'INSERT INTO advice (advice_id, batch_id, decision_id, mode, trade_date, valid_until_date, kind, sleeve, '
      'reason, reason_code, account_alias, status, close_reason_code, sizing_label, config_hash, created_at) '
      "VALUES (?, 'b1', 'd1', 'LIVE', ?, ?, ?, 'A', 'r', 'rc', ?, ?, ?, 's', 'cfg', '2026-09-01T00:00:00Z')",
      <Object?>[id, from, until, kind, account, status, close],
    );

    test('만료 = 저장 EXPIRED ∪ 마감 지난 OPEN · PARTIAL — 회수 · NO_ACTION 제외 · 창 = NO_ACTION 제외', () {
      advice('a1', from: '2026-08-25', until: '2026-09-01');
      advice(
        'a2',
        from: '2026-08-25',
        until: '2026-09-02',
        status: 'OPEN',
        account: null,
      );
      advice('a3', from: '2026-09-07', until: '2026-09-30', status: 'OPEN');
      advice('a4', from: '2026-08-25', until: '2026-09-01', kind: 'NO_ACTION');
      advice(
        'a5',
        from: '2026-08-25',
        until: '2026-09-01',
        status: 'REVOKED',
        close: 'HANDOVER_CLOSED',
      );
      advice(
        'a6',
        from: '2026-08-25',
        until: '2026-09-01',
        status: 'EXPIRED',
        close: 'HANDOVER_CLOSED',
      );
      advice('a7', from: '2026-08-25', until: '2026-09-01', status: 'FILLED');
      final List<LapsedAdvice> l = gate().lapsedAdvices(
        const TradeDate('2026-09-10'),
      );
      expect(
        l.map((LapsedAdvice a) => (a.deadline.yyyyMmDd, a.accountAlias)),
        <(String, String?)>[('2026-09-01', '일반'), ('2026-09-02', null)],
      );
      expect(gate().adviceWindows(), hasLength(6));
      expect(
        gate().unprocessedGap(
          accounts: _accounts,
          today: const TradeDate('2026-09-10'),
          kr: _kr,
        ),
        // 09-01 뒤 · 창이 열린 거래일 = 09-02(a2) · 09-07 · 08 · 09 · 10(a3) = 5.
        5,
      );
    });

    test(
      '🔴 문턱 null = 발동 0(미결 118 ⓐ) · 문턱 있음 ∧ 갭 ≥ 문턱 = 한 번 세움 · 이미 서 있음 = 그대로',
      () {
        advice('a1', from: '2026-08-25', until: '2026-09-01');
        advice('a3', from: '2026-09-02', until: '2026-09-30', status: 'OPEN');
        final DateTime now = DateTime.utc(2026, 9, 10, 9);
        bool refresh(int? t, {OperatingMode mode = OperatingMode.advisory}) =>
            gate().refreshUnverified(
              operatingMode: mode,
              accounts: _accounts,
              trustedNowUtc: now,
              kr: _kr,
              thresholdTradingDays: t,
            );
        expect(refresh(null), isFalse);
        expect(gate().unverifiedSetAt(), isNull);
        expect(refresh(3, mode: OperatingMode.autoTrade), isFalse);
        expect(refresh(100), isFalse);
        expect(refresh(3), isTrue);
        expect(gate().unverifiedSetAt(), now);
        expect(
          db.select(
            'SELECT reason FROM trading_block WHERE flag_id = ?',
            <Object?>[FlagIds.adviceLedgerUnverified],
          ).single['reason'],
          '안내를 기록하지 않은 지 7거래일 · 3거래일부터 신뢰 등급이 내려갑니다',
        );
        expect(refresh(3), isFalse);
      },
    );
  });
}
