// 🆕 R390 — `L-3` 실사 세션이 열려도 뷰어로 보내는 보유 · 일지는 가리지 않는다(01 §21-4 «뷰어는 가리지 않는다» W7 · §8 미결 489).
//
// 🔴 조립 앱의 실제 배선(`operatorShellOverrides` → `operatorReadModelReposOf`)으로 읽는다 — 까닭이 배선(화면 인스턴스를 나누어 씀)이었다.
// 🔴 원장 플래그(`LEDGER_INTEGRITY`) 가림은 그대로 뷰어에도 간다 — 세션 가림만 폰의 것이다.

import 'package:app_operator_android/app/operator_read_model_push.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_self_report.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show
        operatorHoldingsProvider,
        operatorJournalProvider,
        operatorSelfReportProvider,
        operatorShellOverrides;
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show P0sHumanInputs, P0sOpsConfig, P0sStrategyIds, TrustedClock;
import 'package:data_sync/data_sync.dart'
    show P0sHumanDecision, SqliteConfigVersionStore, SqliteOnboardingStore;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

const String _hidden = '숨김';
const String _pension = '연금저축';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: _pension,
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: _pension,
};

final P0sHumanInputs _inputs = P0sHumanInputs(
  aSymbol: '069500',
  accountByStrategy: _accounts,
);

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late OperatorRuntime rt;
  late ProviderContainer c;
  late OperatorSelfReport sr;
  late OperatorReadModelRepos push;

  setUp(() {
    final DateTime now = kst(2026, 8, 31, 18, 10);
    clock = FakeClock(now);
    files = openFiles(tempLedgerDir(), clock);
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'dev-op-1',
      trusted: _Trusted(now),
      humanDecision: P0sHumanDecision(
        inputs: _inputs,
        accountLabels: const <String, String>{},
        decisionRef: 'test',
      ),
    );
    rt.view.value = OperatorView(
      db: files.sim,
      flags: const FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.advisory,
        configHash: 'cfg_test',
      ),
    );
    // 자동으로 모의 개시(현금 1천만 원)한 뒤 «안내만 받기»로 바꾼 폰(실사 세션은 실계좌 안내에서만 열린다 → 여는 순간만 그 화면 상태) —
    // 보유 하나(133690 245주 · 종가 10,000원) + 그 주문.
    final String hash = SqliteConfigVersionStore(
      files.sim,
      clock: clock,
    ).register(P0sOpsConfig.of(_inputs).content());
    final SqliteOnboardingStore ob = SqliteOnboardingStore(
      files.sim,
      clock: clock,
    );
    expect(ob.selectOperatingMode(OperatingMode.autoTrade).ok, isTrue);
    expect(
      ob
          .declareSimOpening(
            SelfReportBalance(
              asOfTradeDate: const TradeDate('2026-08-03'),
              purpose: SelfReportPurpose.simOpening,
              sessionStartedAt: clock.nowUtc(),
              lines: const <SelfReportLine>[],
              cashKrw: Decimal.parse('10000000'),
              accountAlias: '일반',
              declaredComplete: true,
              context: const CommandContext(
                runMode: RunMode.simInternal,
                operatingMode: OperatingMode.autoTrade,
                leaseEpoch: 0,
                deviceId: 'dev-op-1',
              ),
            ),
            accountByStrategy: _accounts,
            configHash: hash,
          )
          .ok,
      isTrue,
    );
    files.sim.execute(
      'INSERT INTO order_intents (intent_id, idempotency_key, created_at, trade_date, market, account, '
      'strategy_id, decision_id, symbol, side, order_type, quantity, limit_price, status, config_hash, '
      "updated_at, mode) VALUES ('iB', 'kB', '2026-08-03T00:10:00.000Z', '2026-08-03', 'KR', ?, 'P0S_B', "
      "'D-B', '133690', 'BUY', 'LIMIT', 245, 10000, 'FILLED', 'cfg_test', '2026-08-03T00:10:00.000Z', 'SIM_INTERNAL')",
      <Object?>[_pension],
    );
    files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at, '
      "entry_decision_id) VALUES ('KR', '133690', 'P0S_B', 245, 10000, '2026-08-03', '2026-08-03T00:00:00Z', 'D-B')",
    );
    files.sim.execute(
      'INSERT OR IGNORE INTO daily_prices (trade_date, market, symbol, open, high, low, close, close_unadj, volume) '
      "VALUES ('2026-08-28', 'KR', '133690', 10000, 10000, 10000, 10000, 10000, 0)",
    );
    c = ProviderContainer(overrides: operatorShellOverrides(rt));
    sr = c.read(operatorSelfReportProvider);
    push = operatorReadModelReposOf(c);
  });

  tearDown(() {
    c.dispose();
    files.close();
  });

  Future<ListResult<TradeJournalEntry>> journal(JournalRepository r) => r
      .watchTimeline(
        range: const DateRange(
          from: TradeDate('2026-08-01'),
          to: TradeDate('2026-08-31'),
        ),
        mode: RunMode.simInternal,
      )
      .first;

  const Map<String, String> aug = <String, String>{
    'yyyy_mm': '2026-08',
    'account_alias': _pension,
  };

  test('🔴 실사 세션이 열려도 뷰어로 보내는 배분 · 일지 = 세션 전 그대로 — 이 폰의 화면만 «숨김»', () async {
    final SleeveAllocationVm allocation = await push.holdings
        .watchAllocation()
        .first;
    final ListResult<TradeJournalEntry> timeline = await journal(push.journal);
    expect(allocation.toString(), isNot(contains(_hidden)));
    expect(timeline.rows.single.quantityText, '245주');

    final OperatorView sim = rt.view.value!;
    rt.view.value = OperatorView(
      db: sim.db,
      flags: FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.live,
        operatingMode: OperatingMode.advisory,
        configHash: sim.flags.configHash,
      ),
    );
    expect(sr.start('a1', aug).level, UiLevel.ok);
    rt.view.value = sim;
    expect(await push.holdings.watchAllocation().first, allocation);
    expect(await journal(push.journal), timeline);
    // 화면(같은 앱 · 같은 때) = 가림 그대로.
    expect(
      (await c.read(operatorHoldingsProvider).watchAllocation().first)
          .toString(),
      contains(_hidden),
    );
    expect(
      (await journal(c.read(operatorJournalProvider))).rows.single.quantityText,
      _hidden,
    );
  });

  test('세션이 없으면 뷰어로 보내는 값 = 화면 값(링크까지 같다)', () async {
    expect(
      await push.holdings.watchAllocation().first,
      await c.read(operatorHoldingsProvider).watchAllocation().first,
    );
    // 보유 현황 = 아직 보내지 않지만 같은 창구다 — 상세 · 배분 링크가 화면과 같은 판정으로 선다.
    final HoldingsOverviewVm overview = await push.holdings
        .watchHoldingsOverview()
        .first;
    expect(overview.allocationLink, isNotNull);
    expect(
      overview,
      await c.read(operatorHoldingsProvider).watchHoldingsOverview().first,
    );
    expect(
      await journal(push.journal),
      await journal(c.read(operatorJournalProvider)),
    );
  });

  test('🔴 원장 플래그(LEDGER_INTEGRITY) 가림은 뷰어에도 그대로 간다', () async {
    files.sim.execute(
      "INSERT INTO trading_block (flag_id, set_at, reason) VALUES ('LEDGER_INTEGRITY', '2026-08-31T00:00:00.000Z', 'x')",
    );
    expect(
      (await push.holdings.watchAllocation().first).toString(),
      contains(_hidden),
    );
    expect((await journal(push.journal)).rows.single.quantityText, _hidden);
  });
}
