// 🆕 R493 — «안내만 받기» 모의 첫 달들(시험 받침 = `sim_advisory_phone.dart` · 한 해 = `sim_advisory_full_year_test.dart`).

import 'dart:convert';
import 'dart:io';
import 'dart:math' show min, pow;

import 'package:app_operator_android/app/operator_journal.dart';
import 'package:app_operator_android/app/operator_ops_summary.dart'
    show OperatorHoldingsRepository, OperatorOpsSummaryRepository;
import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:core_engine/core_engine.dart' show OperationsConfig;

import 'package:data_sync/data_sync.dart' show P0sHumanDecision;

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'sim_advisory_phone.dart';
import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  Future<AdvisoryPhone> opened(
    DateTime at, {
    String cash = '10,000,000',
    OperatingMode mode = OperatingMode.advisory,
    Future<void> Function(AdvisoryPhone p)? person,
  }) async {
    final AdvisoryPhone p = AdvisoryPhone(ops, human, at)..person = person;
    await p.open(cash, mode);
    return p;
  }

  test('🔴 첫 달 — 안내 넷이 나오고, 다 기록하면 보유 · 현금 · 홈 · 일지 · 리포트가 선다', () async {
    final AdvisoryPhone p = await opened(kst(2026, 12, 29, 8, 40));
    await p.alarmsUntil(kst(2027, 1, 4, 9, 11));
    // 앱은 주문을 내지 않는다 — 안내 넷 · 자동 매매의 첫 주문과 같은 종목 · 수량.
    expect(p.advices(), <String>[
      '2027-01-04 P0S_B 133690 BUY 3 OPEN',
      '2027-01-04 P0S_B 411060 BUY 5 OPEN',
      '2027-01-04 P0S_C 0085P0 BUY 319 OPEN',
      '2027-01-04 P0S_C 411060 BUY 16 OPEN',
    ]);
    expect(p.count('broker_orders'), 0);
    expect(p.count('executions'), 0);
    expect(alertsOf(p)['2027-01 ${AlertCodes.adviceIssued}'], 1);
    final AdviceInboxSummary head = await p.advice.watchSummary().first;
    expect((head.openCount, head.overdueUnrecordedCount), (4, 0));

    p.clock.now = kst(2027, 1, 4, 10, 0);
    final ListResult<AdviceItem> box = await p.inbox();
    expect(box.rows, hasLength(4));
    for (final AdviceItem a in box.rows) {
      stdout.writeln(
        '${a.symbolLabel} ${a.sideLabel} ${a.sizingLabel} · ${a.priceBand?.label} · ${a.validityLabel} · ${a.reasons.single.label}',
      );
      final CommandReceipt r = await recordAdvice(p, a);
      expect(r.state, CommandState.executed, reason: r.stateLabel);
    }
    expect((await p.inbox()).rows, isEmpty);
    expect(p.held(), <String, int>{
      'P0S_B 133690': 3,
      'P0S_B 411060': 5,
      'P0S_C 0085P0': 319,
      'P0S_C 411060': 16,
    });
    final OpsDailySummary home = await OperatorOpsSummaryRepository(p.rt)
        .watchToday()
        .first;
    expect(home.toString(), contains('오늘 기록 4건'));
    expect(home.toString(), contains('안내 4건 중 4건 기록'));

    await p.alarmsUntil(kst(2027, 1, 5, 21, 0));
    expect(auditAdvisory(p, openedOn: '2026-12-29'), isEmpty);
    // 다음 날 새 안내 0.
    expect(p.advices("a.trade_date > '2027-01-04'"), isEmpty);

    final OperatorJournalRepository journal = OperatorJournalRepository(
      p.rt,
      hasBody: (String _) => true,
    );
    final ListResult<TradeJournalEntry> rows = await journal
        .watchTimeline(
          range: DateRange(
            from: const TradeDate('2027-01-01'),
            to: const TradeDate('2027-01-31'),
          ),
          mode: RunMode.simInternal,
        )
        .first;
    expect(rows.rows, hasLength(4));
    expect(
      rows.rows.map((TradeJournalEntry e) => e.statusLabel).toSet(),
      <String>{'기록 완료'},
    );
    final DecisionDetailVm d = await journal
        .watchDecisionDetail(rows.rows.first.decision.decisionId)
        .first;
    expect(d.fills, isNotEmpty);
    expect(await p.advice.fillsOfAdvice(box.rows.first.adviceId), hasLength(1));
    final HoldingsOverviewVm h = await OperatorHoldingsRepository(
      p.rt,
      hasBody: (String _) => true,
    ).watchHoldingsOverview(includePnl: true).first;
    expect(h.toString(), contains('0085P0'));
  }, timeout: kSimLong);

  test(
    '🔴 기록하지 않는 사람 — 기한이 지나 알리고, 보유 · 돈은 그대로, 다음 달 안내가 앞의 것을 대신한다',
    () async {
      final AdvisoryPhone p = await opened(kst(2026, 12, 29, 8, 40));
      await p.alarmsUntil(kst(2027, 1, 8, 21, 0));
      expect(p.advices(), everyElement(endsWith(' EXPIRED')));
      expect(
        alertsOf(p),
        containsPair('2027-01 ${AlertCodes.adviceDueSoon}', 1),
      );
      expect(
        alertsOf(p),
        containsPair('2027-01 ${AlertCodes.adviceExpired}', 1),
      );
      final AdviceInboxSummary head = await p.advice.watchSummary().first;
      expect((head.openCount, head.overdueUnrecordedCount), (0, 4));
      final Iterable<AdviceItem> asked = (await p.inbox()).rows.where(
        (AdviceItem a) => a.expiredConfirmLabel != null,
      );
      expect(asked, hasLength(3));
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(auditAdvisory(p, openedOn: '2026-12-29'), isEmpty);
      expect(p.held(), isEmpty);
      expect(p.advices("a.trade_date = '2027-02-01'"), isNotEmpty);
      expect(
        p.advices("a.trade_date = '2027-02-01'"),
        everyElement(endsWith(' OPEN')),
      );
      // 앞달 안내는 더 묻지 않고 기록도 받지 않는다.
      expect((await p.advice.watchSummary().first).overdueUnrecordedCount, 0);
      stdout.writeln(p.advices().join('\n'));
      stdout.writeln(alertsOf(p));
    },
    timeout: kSimLong,
  );

  test(
    '🔴 파는 안내와 사는 안내가 겹치는 달 — 판 돈으로 사는 안내까지 함께 나오고, 차례대로 적으면 자동 매매와 보유가 같다',
    () async {
      // 금값이 02-15 부터 열 거래일 동안 네 배로 오른다(R435 실전 시험과 같은 달) → 03-02 에 금을 팔아 채권 · 나스닥을 산다.
      double gold(String symbol, String day) {
        if (symbol != '411060' || day.compareTo('2027-02-15') < 0) return 1;
        int weekdays = 0;
        for (
          DateTime d = dayOf('2027-02-15');
          !d.isAfter(dayOf(day));
          d = d.add(const Duration(days: 1))
        ) {
          if (d.weekday <= DateTime.friday) weekdays++;
        }
        return pow(4, min(1, weekdays / 10)).toDouble();
      }

      Future<AdvisoryPhone> run(OperatingMode mode) async {
        final AdvisoryPhone x = AdvisoryPhone(
          ops,
          human,
          kst(2026, 12, 29, 8, 40),
        )..person = mode == OperatingMode.advisory ? followsAll : null;
        x.market.shape = gold;
        await x.open('20,000,000', mode);
        return x;
      }

      final AdvisoryPhone p = await run(OperatingMode.advisory);
      await p.alarmsUntil(kst(2027, 2, 26, 21, 0));
      p.person = null;
      await p.alarmsUntil(kst(2027, 3, 2, 9, 11));
      stdout.writeln(p.advices("a.trade_date = '2027-03-02'").join('\n'));
      stdout.writeln(
        p.q(
          "SELECT symbol, side, quantity, status, error_message FROM order_intents WHERE trade_date = '2027-03-02'",
        ),
      );
      final List<AdviceItem> rows = (await p.inbox()).rows;
      final AdviceItem sell = rows.singleWhere(
        (AdviceItem a) =>
            a.side == OrderSide.sell && a.accountAlias == 'general',
      );
      final AdviceItem buy = rows.singleWhere(
        (AdviceItem a) =>
            a.side == OrderSide.buy && a.accountAlias == 'general',
      );
      expect(buy.dependsOnAdviceId, sell.adviceId);
      expect(buy.holdReasonLabel, isNotNull);
      expect(alertsOf(p)['2027-03 ${AlertCodes.orderRejected}'], isNull);

      p.clock.now = kst(2027, 3, 2, 10, 0);
      // 팔기 전에는 돈이 모자라 사는 기록을 받지 않는다.
      expect((await recordAdvice(p, buy)).state, CommandState.rejected);
      await followsAll(p);
      await p.alarmsUntil(kst(2027, 3, 4, 21, 0));
      expect(auditAdvisory(p, openedOn: '2026-12-29'), isEmpty);
      expect(p.advices("a.status <> 'FILLED'"), isEmpty);

      final AdvisoryPhone auto = await run(OperatingMode.autoTrade);
      await auto.alarmsUntil(kst(2027, 3, 4, 21, 0));
      stdout.writeln(auto.orders().join('\n'));
      stdout.writeln('${p.held()} / ${auto.held()}');
      expect(p.held(), auto.held());
      expect(p.weights(), isNotEmpty);
      expect(p.weights(), auto.weights());
    },
    timeout: kSimLong,
  );

  test(
    '🔴 R504(미결 772 ⓑ) 계절 첫날에 안내보다 많이 산 사람 — 둘째 · 셋째 날은 남은 몫만 나온다',
    () async {
      final String a = human.inputs.aSymbol;
      final AdvisoryPhone p = await opened(
        kst(2027, 9, 28, 8, 40),
        cash: '20,000,000',
        person: followsAll,
      );
      await p.alarmsUntil(kst(2027, 10, 26, 21, 0));
      p.person = null;
      await p.alarmsUntil(kst(2027, 10, 27, 9, 11));
      final AdviceItem first = (await p.inbox()).rows.singleWhere(
        (AdviceItem x) => x.symbol == a,
      );
      final int part = int.parse(first.prefillQuantityText!);
      final int more = part * 3 ~/ 2;
      p.clock.now = kst(2027, 10, 27, 10, 0);
      final CommandReceipt r = await recordAdvice(
        p,
        first,
        quantity: more,
        // 안내보다 많다고 되물으면 «맞다»고 답한 사람.
        retry: const <String>[AdviceRetryCodes.duplicateAck],
      );
      expect(r.state, CommandState.executed, reason: r.stateLabel);
      p.person = followsAll;
      await p.alarmsUntil(kst(2027, 10, 29, 21, 0));
      final int want =
          (jsonDecode(
                p
                        .q(
                          "SELECT trigger_snapshot FROM rebalance_event WHERE kind = 'SEASONAL'",
                        )
                        .single['trigger_snapshot']!
                    as String,
              ) as Map<String, Object?>)['target_shares']!
              as int;
      final int second = ((want - more) / 2).ceil();
      expect(p.advices("i.strategy_id = 'P0S_A'"), <String>[
        '2027-10-27 P0S_A $a BUY $part FILLED',
        '2027-10-28 P0S_A $a BUY $second FILLED',
        '2027-10-29 P0S_A $a BUY ${want - more - second} FILLED',
      ]);
      expect(p.held()['P0S_A $a'], want);
      expect(auditAdvisory(p, openedOn: '2027-09-28'), isEmpty);
    },
    timeout: kSimLong,
  );
}
