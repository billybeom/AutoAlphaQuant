// 배율이 바뀌는 증권사 흉내(네트워크 0) — `price_rescale_test`(R436) · `scale_guard_test`(R453) 가 같이 쓴다.

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;

/// 증권사 흉내 — 원 종가 이력 + 배율이 바뀐 날들. 수정 종가 = 그날 뒤(그날 제외)의 배율을 모두 곱한 값(원 단위 반올림).
class ScaleBroker implements DailyQuoteFeed {
  final Map<String, Map<String, double>> raw = <String, Map<String, double>>{};

  /// 종목 → (그 배율이 처음 붙는 날, 그 앞 가격에 곱하는 수, 이 날부터 소급해 보여 준다).
  final Map<String, List<(String, double, String)>> events =
      <String, List<(String, double, String)>>{};

  /// 응답에서 빼는 (종목 · 날).
  final Set<(String, String)> hidden = <(String, String)>{};

  /// 이 종목의 [n]번째 요청부터 죽는다.
  final Map<String, int> dieAt = <String, int>{};

  /// 이 종목의 [n]번째 요청은 배율이 바뀌기 전 값을 준다.
  final Map<String, int> staleAt = <String, int>{};

  /// 이 종목은 긴 이력(100일 넘는 창)을 물으면 죽는다 — 짧은 창(겹친 날 · 새 날)은 준다.
  final Set<String> noHistory = <String>{};

  /// 긴 이력 안에서 이 (종목 · 날)만 배율이 바뀌기 전 값을 준다(쪽마다 다른 서버).
  final Set<(String, String)> staleInHistory = <(String, String)>{};
  final List<String> calls = <String>[];
  double volume = 1000;
  String today = '';

  @override
  MarketDataSource get source => MarketDataSource.kis;

  @override
  Future<QuoteFetch> daily({
    required Market market,
    required String symbol,
    required QuoteKind kind,
    PriceAdjust adjust = PriceAdjust.raw,
    required String from,
    required String to,
  }) async {
    calls.add('$symbol ${adjust.name} $from~$to');
    final int nth = calls.where((String c) => c.startsWith('$symbol ')).length;
    if (nth >= (dieAt[symbol] ?? 1 << 30)) {
      throw const QuoteFeedDown('HTTP 503', attempts: 4);
    }
    final bool long = from.compareTo(plusDays(to, -100)) < 0;
    if (noHistory.contains(symbol) && long) {
      throw const QuoteFeedDown('HTTP 503(이력)', attempts: 4);
    }
    double shown(String day, double close) {
      if (adjust == PriceAdjust.raw || nth == staleAt[symbol]) return close;
      if (long && staleInHistory.contains((symbol, day))) return close;
      double f = 1;
      for (final (String first, double k, String seen)
          in events[symbol] ?? const <(String, double, String)>[]) {
        if (day.compareTo(first) < 0 && today.compareTo(seen) >= 0) f *= k;
      }
      return (close * f).roundToDouble();
    }

    return QuoteFetch(
      bars: <QuoteBar>[
        for (final MapEntry<String, double> e
            in (raw[symbol] ?? const <String, double>{}).entries)
          if (e.key.compareTo(from) >= 0 &&
              e.key.compareTo(to) <= 0 &&
              e.key.compareTo(today) <= 0 &&
              !hidden.contains((symbol, e.key)))
            QuoteBar(
              date: e.key,
              close: shown(e.key, e.value),
              open: shown(e.key, e.value),
              high: shown(e.key, e.value) + 1,
              low: shown(e.key, e.value) - 1,
              volume: volume,
              tradeValue: volume * 7,
            ),
      ],
      pageBodies: <String>['{"p":"$symbol ${adjust.name} $from $to"}'],
      attempts: 1,
    );
  }
}
