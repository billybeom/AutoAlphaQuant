// 🆕 R437(설계 01 §8 미결 571 · R427 이 남긴 재현 시험을 바른 기대로 고침) — 체험 «월말 정기 리밸런싱» 줄이 월말 판정일 다음
// 날부터 집행일 아침까지도 그 집행일을 말한다(판정일 2026-12-30 · 집행일 2027-01-04 → 12-31 ~ 01-04 아침 = «2027-01-04 08:00»).
//
// 🔴 고치기 전에는 그 사이에 한 달 뒤(2027-02-01)를 말했다. 같은 시각의 홈(`nextRegularExecutionSession`)과 늘 같은 날이어야 한다.

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' show RunMode;
import 'package:test/test.dart';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

/// 한국 시각 → UTC.
DateTime _k(int y, int mo, int d, int h, [int m = 0]) =>
    DateTime.utc(y, mo, d, h, m).subtract(const Duration(hours: 9));

/// 그 시각에 체험 화면이 말하는 다음 정기 리밸런싱 날.
String? _said(DateTime atUtc) {
  final String detail =
      judgeSimTrial(
            SimTrialFacts(
              asOfUtc: atUtc,
              anchorUtc: _k(2026, 12, 23, 12, 46),
              runMode: RunMode.simInternal,
              batchOkDays: const <String>{},
              rebalances: const <SimTrialRebalance>[],
              recons: const <SimTrialRecon>[],
              openLedgerDiffs: 0,
              resumeRuns: const <SimTrialResumeRun>[],
              killEvents: const <SimTrialKillEvent>[],
              alertRaisedUtc: const <DateTime>[],
              interventionStartedUtc: const <DateTime>[],
            ),
            kr: _kr,
          ).items
          .singleWhere(
            (SimTrialItemResult i) => i.item == SimTrialItem.monthEndRebalance,
          )
          .detail;
  return RegExp(r'\d{4}-\d{2}-\d{2}').firstMatch(detail)?[0];
}

void main() {
  for (final (String name, DateTime at, String want)
      in <(String, DateTime, String)>[
        ('판정일 앞 12-28', _k(2026, 12, 28, 12), '2027-01-04'),
        ('판정일 밤 12-30', _k(2026, 12, 30, 23, 59), '2027-01-04'),
        ('🔴 12-31 휴장일', _k(2026, 12, 31, 12), '2027-01-04'),
        ('🔴 01-01 휴장일', _k(2027, 1, 1, 12), '2027-01-04'),
        ('🔴 01-04 아침(주문 전)', _k(2027, 1, 4, 7, 30), '2027-01-04'),
        ('01-04 주문 시각 뒤 = 다음 달', _k(2027, 1, 4, 9, 10), '2027-02-01'),
        ('🔴 01-30 토요일', _k(2027, 1, 30, 12), '2027-02-01'),
      ]) {
    test('$name — 체험 줄 = 홈 = $want', () {
      expect(nextRegularExecutionSession(_kr, at), want);
      expect(_said(at), want);
    });
  }
}
