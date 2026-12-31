// 🆕 R477(미결 706 · 112) — 추가 입금 미리보기가 «빠진 돈»을 말한다: 장부 파일 → 상태 → 엔진 창구 → 계획 글.
//
// 🔴 개시 때 연금저축에 있던 돈은 올해 납입 누계에 들지 않는다(SPEC v2.44 · R85 AA5) — 그 셈은 그대로이고 글 한 줄만 는다.
//    배분 · 누계 · 주문 초안 · 한도 카드의 글은 개시 행이 없던 때와 한 글자도 다르지 않다.
// 🔴 모의 장부의 가상 초기금은 진짜 납입이 아니다 — 그 줄이 나오지 않는다.
// 🔵 다음 해에는 나오지 않는 것 = core_engine `deposit_pension_opening_test`(굳힌 달력이 2027 년 끝까지라 여기서는 못 만든다).

import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show
        EngineWhatIfApi,
        InMemoryPlanSnapshotStore,
        Market,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        WhatIfState,
        frozenExchangeCalendar,
        p0sKrPlanSymbols;
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/ops_config_seed.dart';

class _Clock implements Clock {
  _Clock(this.at);
  final DateTime at;
  @override
  DateTime nowUtc() => at;
}

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'isa',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'isa',
};

/// 2027-01-25 16:00 KST — 실전 확정(개시).
final DateTime _opened = DateTime.utc(2027, 1, 25, 7);

/// 2027-01-29 18:40 KST — 추가 입금을 미리 본다.
final DateTime _now = DateTime.utc(2027, 1, 29, 9, 40);

const String _notice =
    '연금 한도 계산에는 실전을 시작할 때 연금저축에 있던 840만원과 다른 금융사 연금에 넣은 돈이 빠져 있습니다. 남은 한도는 증권사 앱에서 확인하세요.';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('r477_'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// 개시만 끝난 장부 — [opening] = 계좌 → 개시 현금(0 인 계좌는 행이 없다 · 실전 커밋과 같은 꼴).
  (Database, SqliteRebalanceSource) ledger(
    RunMode mode, {
    Map<String, int> opening = const <String, int>{
      'isa': 4000000,
      'pension': 8400000,
      'general': 7600000,
    },
  }) {
    final Database db = openLocalLedger(dir.path, mode, clock: () => _opened);
    addTearDown(db.close);
    final _Clock clock = _Clock(_opened);
    seedOpening(
      db,
      mode,
      clock: clock,
      hash: SqliteConfigVersionStore(db, clock: clock).register(
        P0sOpsConfig.of(
          P0sHumanInputs(aSymbol: '229200', accountByStrategy: _accounts),
        ).content(),
      ),
    );
    for (final MapEntry<String, int> e in opening.entries) {
      if (e.value == 0) continue;
      db.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
        "VALUES (?, '2027-01-25', ?, 'KRW', 'DEPOSIT', ?, ?, ?)",
        <Object?>[
          'OPEN-${e.key}',
          e.value.toDouble(),
          openingReasonCodeOf(mode),
          _opened.toIso8601String(),
          e.key,
        ],
      );
    }
    // 마감 평가가 아직 없는 실전 장부의 기준일 = 개시한 날 — 그날 종가만 넣어 두 장부의 기준일을 같게 한다.
    for (final String s in <String>{'229200', ...p0sKrPlanSymbols()}) {
      db.execute(
        'INSERT INTO daily_prices (trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
        "VALUES ('2027-01-25', 'KR', ?, 10000, 10000, 10000, 10000, 10000, 0)",
        <Object?>[s],
      );
    }
    final _Clock at = _Clock(_now);
    return (
      db,
      SqliteRebalanceSource(
        db,
        clock: at,
        kr: frozenExchangeCalendar(Market.kr),
        us: frozenExchangeCalendar(Market.us),
        holdings: SqliteHoldingsOverviewSource(
          db,
          clock: at,
          kr: frozenExchangeCalendar(Market.kr),
          runMode: mode,
          accountLabels: const <String, String>{},
          hasBody: (String _) => false,
        ),
        activeFlags: () => const <BlockFlag>[],
        hasBody: (String _) => false,
      ),
    );
  }

  Future<DepositPlan> preview(SqliteRebalanceSource src, String amount) async =>
      (await EngineWhatIfApi(
        source: SqliteWhatIfStateSource(src),
        store: InMemoryPlanSnapshotStore(),
        clock: _Clock(_now),
      ).simulateDeposit(amountInput: amount)).plan!;

  test('🔴 실전 장부 · 개시한 해 — 빠진 840만 원과 다른 금융사 몫을 말한다 · 누계와 배분은 그대로', () async {
    final (Database _, SqliteRebalanceSource src) = ledger(RunMode.live);
    final WhatIfState s = src.whatIfState();
    expect(s.pensionUsedThisYear, Decimal.zero, reason: '개시 행은 누계에 들지 않는다');

    final DepositPlan p = await preview(src, '1000000');
    // 손셈: (2천만 + 100만) × 42% − 840만 = 42만.
    expect(
      <String>[
        for (final SleeveAllocation a in p.allocations)
          '${a.sleeve.wire}|${a.accountAlias}|${a.amount}',
      ],
      <String>['A|isa|200000', 'B|pension|420000', 'C|general|380000'],
    );
    expect(p.pensionLimitConsumed, Decimal.parse('420000'));
    expect(
      p.pensionLimit!.annualLimitText,
      '올해 연금 합산 납입한도 1,800만원 가운데 42만원을 썼습니다(이번 입금 포함).',
    );
    expect(
      p.pensionLimit!.taxCreditText,
      '세액공제 대상 구간 900만원 가운데 42만원을 채웠습니다. '
      '900만원은 IRP 같은 퇴직연금까지 합친 값이고, 연금저축만 쓰면 세액공제는 600만원까지입니다.',
    );
    expect(p.warningLines, <String>[_notice]);
  });

  test('🔴 모의 장부 — 가상 초기금은 납입이 아니라 말하지 않는다 · 나머지 계획은 실전 장부와 같다', () async {
    final (Database _, SqliteRebalanceSource sim) = ledger(RunMode.simInternal);
    final (Database _, SqliteRebalanceSource live) = ledger(RunMode.live);
    final DepositPlan s = await preview(sim, '1000000');
    final DepositPlan l = await preview(live, '1000000');
    expect(s.warningLines, isEmpty);
    expect(
      l.copyWith(warningLines: const <String>[]).toJson(),
      s.toJson(),
      reason: '다른 것은 그 한 줄뿐',
    );
  });

  test('개시 때 연금저축이 0원이면 말하지 않는다', () async {
    final (Database _, SqliteRebalanceSource src) = ledger(
      RunMode.live,
      opening: const <String, int>{
        'isa': 10000000,
        'pension': 0,
        'general': 10000000,
      },
    );
    expect((await preview(src, '1000000')).warningLines, isEmpty);
  });

  test('개시 뒤 등록한 입금은 누계에 들고, 빠진 돈의 금액은 개시 행 그대로다', () async {
    final (Database db, SqliteRebalanceSource src) = ledger(RunMode.live);
    db.execute(
      'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
      "VALUES ('DEP-1-PENSION', '2027-01-28', 2100000, 'KRW', 'DEPOSIT', NULL, '2027-01-28T01:00:00.000Z', 'pension')",
    );
    expect(src.whatIfState().pensionUsedThisYear, Decimal.parse('2100000'));
    expect((await preview(src, '1000000')).warningLines, <String>[_notice]);
  });
}
