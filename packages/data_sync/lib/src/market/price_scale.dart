// 수정 종가의 눈금(배율) — 분할 · 병합 · 분배락(설계 13 §8 R436 · 01 §8 미결 580).
//
// 🔴 까닭 = 증권사는 그런 날이 오면 과거 수정 종가를 새 배율로 고쳐서 준다. 새 날만 덧붙이면 이력 한가운데서 눈금이 끊기고(100 … 110, 22)
//    B 추세 판정이 최장 12개월 틀린다. 겹친 날의 수정 종가가 달라지면 이력을 통째로 다시 받는다([QuoteCollector]).
// 🔴 원천이 소급하지 않거나 늦게 하면 겹친 날로는 모른다 → 이웃한 두 행이 하루 가격제한폭을 넘게 뛴 자리를 끊김으로 본다. 이미 있는 판정
//    (전 세션 대비 60% · `judgeKrPlanDay`)은 판정일 하루만 보고, 1:2 분할(−50%)도 놓친다.

import 'dart:math' show max, min;

import 'package:core_engine/core_engine.dart' show p0sMonthEndConfig;

/// KR 주식 · ETF 의 하루 가격제한폭(KRX ±30%) — 배율 변화 없이는 이웃한 거래일이 이보다 크게 벌어질 수 없다.
/// ⚠️ 지수를 그대로 따르는 ETF 기준이다(레버리지 2배 = ±60% — 지금 계획 종목에 없다).
const double kKrDailyPriceLimit = 0.3;

/// 눈금을 보는 창(달력일) — 추세가 읽는 월말 12개(약 1년)에 늦은 재개 한 달을 더해도 남는다. 첫 수집 창과 같다.
const int kKrScaleWindowDays = 400;

/// 겹쳐 견주는 창(달력일) — 마지막 저장일에서 이만큼 앞까지 다시 받아 종가를 견준다(한 쪽 100행 안이라 호출은 늘지 않는다). 원천이
/// 며칠 늦게 소급하면 마지막 날 하나로는 모른다.
const int kKrScaleOverlapDays = 14;

/// 🆕 R453(미결 623 ⓐ) — 수정 종가의 **추세**를 읽는 KR 종목(월말 계획기의 B 자산). 눈금이 끊겨서 계획이 틀리는 것은 이 종목들뿐이다 —
/// 나머지(채권 · 파킹)는 그날의 원 종가만 쓴다.
final Set<String> kKrTrendSymbols = <String>{
  for (final (String s, _) in p0sMonthEndConfig().bAssets) s,
};

/// 🆕 R453(미결 623 ⓑ) — 겹친 날의 (저장된 값 · 새로 받은 값)이 모두 **한** 배율로 이어지면 그 배율(저장된 눈금 ÷ 새 눈금) — 아니면 null.
///
/// 두 값 다 원 단위로 반올림된 것이라 1원씩은 어긋나도 같은 배율로 본다. 1 로도 이어지면 1 이다(배율이 바뀐 것이 아니다).
double? scaleRatioOf(Iterable<(double, double)> pairs) {
  double lo = 0, hi = double.infinity;
  for (final (double old, double fresh) in pairs) {
    if (fresh <= 1) return null;
    lo = max(lo, (old - 1) / (fresh + 1));
    hi = min(hi, (old + 1) / (fresh - 1));
  }
  if (lo > hi || hi == double.infinity) return null;
  return lo <= 1 && hi >= 1 ? 1 : (lo + hi) / 2;
}

/// 눈금이 끊긴 자리.
class ScaleBreak {
  /// 만든다.
  const ScaleBreak({
    required this.previousDate,
    required this.date,
    required this.change,
  });

  /// 끊기기 앞 행의 날 · 새 눈금이 시작된 날.
  final String previousDate, date;

  /// 앞 행 대비 변동(−0.8 = 1:5 분할).
  final double change;
}

/// [closes](날짜 오름차순 · 수정 종가)에서 **가장 최근에** 눈금이 끊긴 자리 — 없으면 null.
///
/// 수정 종가는 원 단위로 반올림되므로 1원까지는 제한폭을 넘어도 본 것으로 치지 않는다.
ScaleBreak? latestScaleBreak(List<(String, double)> closes) {
  for (int i = closes.length - 1; i > 0; i--) {
    final (String before, double a) = closes[i - 1];
    final (String day, double b) = closes[i];
    if ((b - a).abs() > a * kKrDailyPriceLimit + 1) {
      return ScaleBreak(previousDate: before, date: day, change: b / a - 1);
    }
  }
  return null;
}
