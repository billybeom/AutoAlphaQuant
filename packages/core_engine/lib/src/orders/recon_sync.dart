// 대사가 견주기 직전의 장중 동기화(01 §8 미결 501 · 582 ⓐ · 708 · 설계 13 §8 R408 · R433 · R479).
//
// 🔴 부르는 곳 둘(`KrOrderJobs` 배치 직후 · 07:00 대사 · `ResumeJob` R3)이 같은 것을 쓴다 — 한쪽만 고치면 다른 쪽이 거래를 멈춘다.

import 'package:domain_contracts/domain_contracts.dart' show TradeDate;

import 'fill_sync.dart';
import 'order_path_ports.dart' show OrderPathLedger;
import 'order_ports.dart' show OrderBroker;
import 'unknown_resolution.dart';

/// 오늘 응답을 잃은 주문을 체결조회에 먼저 잇고 → 오늘 난 체결을 원장에 적는다(실효는 쓰지 않는다).
///
/// 잇지 않으면 이미 체결된 우리 주문이 «장부에 없는 보유»로 보여 대사가 멀쩡한 날에 거래를 멈춘다. 오늘 결과를 모르는 주문이 없으면(평소)
/// 잇기는 건너뛴다. 🔴 닫지 않는다(연결 · 놓침 표시만) · 잇다가 실패해도 체결은 적는다(실패는 던진다 — 대사가 세고 그대로 견준다 · 🆕 R479
/// 읽을 수 없는 체결 줄도 다른 주문을 다 적은 뒤에 던진다).
///
/// 🆕 R479 — [interrupted] = 오늘 접수 도중 앱이 죽어 남은 의도(SUBMITTING)도 «결과 모름»으로 돌려 함께 잇는다. 🔴 **재개만 켠다** — 재개는 늘
/// 배치 앞에서 돌고 깨어남은 한 줄로 서므로 그때의 SUBMITTING 은 죽은 앱의 것이다. 배치 직후의 대사가 켜면 지금 보내는 주문을 끊긴 것으로 본다.
Future<void> syncFillsForRecon({
  required OrderPathLedger ledger,
  required Map<String, OrderBroker> brokers,
  required TradeDate today,
  required DateTime Function() nowUtc,
  required FillCostRates costs,
  bool interrupted = false,
}) async {
  if (interrupted) {
    for (final String id in await ledger.submittingOn(today)) {
      await ledger.markUnknown(id, kSubmitInterruptedMessage);
    }
  }
  final FillSyncReport fills;
  try {
    if ((await ledger.unknownIntents()).any(
      (UnknownIntent i) => i.tradeDate == today,
    )) {
      await resolveUnknownOrders(
        ledger: ledger,
        brokers: brokers,
        nowUtc: nowUtc(),
      );
    }
  } finally {
    fills = await runFillSync(
      ledger: ledger,
      brokers: brokers,
      tradeDate: today,
      nowUtc: nowUtc(),
      dayEnd: false,
      costs: costs,
    );
  }
  if (fills.unreadable.isNotEmpty) {
    throw StateError('읽을 수 없는 체결 줄 ${fills.unreadable.length}건');
  }
}
