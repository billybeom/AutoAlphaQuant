// 계획 앞에 빈 시세를 먼저 받는다(미결 481 · 482 · 설계 13 §8 R381).
//
// 🔴 까닭 = 월말 계획(다음 KR 세션 08:00)은 정기 수집보다 먼저 돌 수 있다 — 월말이 휴장 앞이면 `daily_data`(18:30) · `us_data`(07:30)의
//    그 회차는 늦은 끝이 지나 다시 돌지 않고, 다음 회차는 계획보다 늦다. 그날 시세가 한 번 실패해도 같다.
// 🔴 이미 최신인 대상은 부르지 않는다(수집기 규칙) → 평소에는 바깥 호출 0. 🆕 R436 — 예외 = 눈금이 끊긴 채인 종목은 이력을 한 번 더 묻는다
//    (분할 뒤 원천이 늦게 고쳤을 수 있다 · 그래도 끊겨 있으면 계획이 멈춘다).
// 🔴 던지지 않는다 — 받지 못한 것은 수집 기록 · `data_gap` 이 말하고, 비었는지는 계획이 본다(`MonthEndDataGapError`).

import 'package:core_engine/core_engine.dart'
    show DailyQuoteFeed, ExchangeCalendar, Market, lastFinishedSession;
import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../market/macro_collector.dart';
import '../market/quote_collector.dart';
import '../market/series_clients.dart' show FredClient, OfrClient;

/// 계획 앞에 빈 시세를 메우는 자리.
abstract interface class PlanDataRefill {
  /// KR — 국면 대상(`KQ11`) + 계획 종목.
  Future<void> kr();

  /// US — 국면 대상 4 · 하나라도 비어 있었으면 매크로도(국면을 낡은 계열로 계산해 남기지 않게).
  Future<void> us();
}

/// 정기 잡과 같은 수집기로 메운다.
class CollectorPlanDataRefill implements PlanDataRefill {
  /// 만든다 — 부품 = `daily_data` · `us_data` 와 같은 것.
  CollectorPlanDataRefill(
    Database db, {
    required DailyQuoteFeed feed,
    required FredClient fred,
    required OfrClient ofr,
    required this._clock,
    required ExchangeCalendar kr,
    required this._us,
    required List<String> krSymbols,
  }) : _krSymbols = List<String>.unmodifiable(krSymbols),
       _quotes = QuoteCollector(db, feed: feed, clock: _clock, kr: kr, us: _us),
       _macro = MacroCollector(db, fred: fred, ofr: ofr, clock: _clock);

  final Clock _clock;
  final ExchangeCalendar _us;
  final List<String> _krSymbols;
  final QuoteCollector _quotes;
  final MacroCollector _macro;

  @override
  Future<void> kr() async {
    await _collect(<QuoteTarget>[
      ...kRegimeQuoteTargets.where((QuoteTarget t) => t.market == Market.kr),
      ..._krSymbols.map(QuoteTarget.krPlan),
    ]);
  }

  @override
  Future<void> us() async {
    final bool wasBehind = await _collect(
      kRegimeQuoteTargets.where((QuoteTarget t) => t.market == Market.us),
    );
    if (!wasBehind) return;
    try {
      await _macro.collect(
        asOf: lastFinishedSession(_us, _clock.nowUtc()),
        withStandIns: true,
      );
    } on Object {
      // 매크로 결측은 계획을 멈추지 않는다(R23 D4 후반 — 재정규화 · 신선도 상한이 이어받는다).
    }
  }

  /// [targets] 를 차례로 받는다(하나의 실패가 다음을 막지 않는다) → 최신이 아닌 대상이 있었나.
  Future<bool> _collect(Iterable<QuoteTarget> targets) async {
    bool behind = false;
    for (final QuoteTarget t in targets) {
      try {
        final QuoteCollectResult r = await _quotes.collectOne(t);
        behind = behind || !r.upToDate;
      } on Object {
        behind = true;
      }
    }
    return behind;
  }
}
