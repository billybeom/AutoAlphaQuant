// 🆕 R501(01 §8 미결 771) — 안내와 많이 다르게 적은 기록 = 한 번 되묻는다. R498 리뷰가 앱 안 모의에서 재현한 셋(T1b 수량 0 하나 더 ·
// T2 값 27% 비싸게 · T9 수수료 45,000원)을 기대값 있는 시험으로 옮겼다(시험 받침 = `sim_advisory_phone.dart`).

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

  /// 첫 안내가 나온 아침 10시.
  Future<AdvisoryPhone> firstMorning() async {
    final AdvisoryPhone p = AdvisoryPhone(ops, human, kst(2026, 12, 29, 8, 40));
    await p.open('20,000,000', OperatingMode.advisory);
    await p.alarmsUntil(kst(2027, 1, 4, 9, 11));
    p.clock.now = kst(2027, 1, 4, 10, 0);
    return p;
  }

  /// 되물었나 — 장부는 그대로다.
  void asked(AdvisoryPhone p, CommandReceipt r, {required int executions}) {
    expect(r.state, CommandState.rejected, reason: r.stateLabel);
    expect(r.retryCode, AdviceRetryCodes.duplicateAck, reason: r.stateLabel);
    expect(r.retryLabel, isNotEmpty);
    expect(p.count('executions'), executions);
  }

  test(
    '🔴 T1b 수량에 0 을 하나 더 적음 — 현금 안이어도 되묻는다 · 고쳐 적으면 안내대로 · 맞다고 하면 적은 대로',
    () async {
      AdviceItem smallGold(List<AdviceItem> rows) => rows.singleWhere(
        (AdviceItem a) => a.symbol == '411060' && a.quantity! < 20,
      );
      final AdvisoryPhone p = await firstMorning();
      final List<AdviceItem> rows = (await p.inbox()).rows;
      final AdviceItem few = smallGold(rows);
      final int q = few.quantity!;
      final CommandReceipt r = await recordAdvice(p, few, quantity: q * 10);
      asked(p, r, executions: 0);
      expect(r.stateLabel, allOf(contains('$q주'), contains('${q * 10}주')));
      expect(rows, hasLength(4));
      for (final AdviceItem a in rows) {
        expect((await recordAdvice(p, a)).state, CommandState.executed);
      }
      expect(p.advices("a.status <> 'FILLED'"), isEmpty);

      final AdvisoryPhone sure = await firstMorning();
      final AdviceItem gold = smallGold((await sure.inbox()).rows);
      final int many = gold.quantity! * 10;
      asked(
        sure,
        await recordAdvice(sure, gold, quantity: many),
        executions: 0,
      );
      final CommandReceipt yes = await recordAdvice(
        sure,
        gold,
        quantity: many,
        retry: const <String>[AdviceRetryCodes.duplicateAck],
      );
      expect(yes.state, CommandState.executed, reason: yes.stateLabel);
      expect(sure.held().values.single, many);
    },
    timeout: kSimLong,
  );

  test('🔴 T2 값을 27% 비싸게 적음 — 그날 값을 아직 모르는 아침에도 넷 다 되묻는다', () async {
    final AdvisoryPhone p = await firstMorning();
    final List<AdviceItem> rows = (await p.inbox()).rows;
    expect(rows, hasLength(4));
    for (final AdviceItem a in rows) {
      final double close = p.market.closeOf(a.symbol!, '2027-01-04');
      asked(
        p,
        await recordAdvice(p, a, quantity: 1, price: close * 1.27),
        executions: 0,
      );
    }
  }, timeout: kSimLong);

  test('🔴 T9 수수료 45,000원 — 되묻는다', () async {
    final AdvisoryPhone p = await firstMorning();
    final AdviceItem nq = (await p.inbox()).rows.firstWhere(
      (AdviceItem a) => a.symbol == '133690',
    );
    final CommandReceipt r = await p.api.recordManualFill(
      ManualFillSubmission(
        adviceId: nq.adviceId,
        input: ManualFillInput(
          tradeDate: const TradeDate('2027-01-04'),
          symbol: nq.symbol,
          side: nq.side,
          quantityText: '${nq.quantity}',
          priceText: '${p.market.closeOf('133690', '2027-01-04').round()}',
          commissionText: '45000',
          accountAlias: nq.accountAlias,
        ),
      ),
    );
    asked(p, r, executions: 0);
    expect(r.stateLabel, contains('45,000원'));
  }, timeout: kSimLong);
}
