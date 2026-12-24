// 🆕 R414(설계 01 §8 미결 234 · 13 §8 R414) — «이 입출금을 처음 담은 마감 평가는 어느 날인가»(순수 · 실전 · 브로커 모의).
//
// 🔴 까닭: 성과(TWR) · 계층 B · 하루 손실 한도는 입출금을 «그 돈을 처음 담은 평가» 구간에서 빼야 맞다. 실전은 돈이 증권사 계좌에 들어온 날
//    (평가가 담는 날)과 앱에 적은 날이 다를 수 있다 — 금요일 평가가 이미 담은 돈을 주말에 등록하고 월요일 날짜로 적으면, 월요일 아침에
//    그만큼 «잃은 것»으로 보여 새 매수가 막히고 계층 B 에 거짓 하락이 남는다.
// 🔴 증거 = 원장뿐(증권사에 다시 묻지 않는다): 평가마다 «설명 안 되는 현금» = 계좌 현금 변화 − 원장이 아는 변화(현금 줄 + 체결 대금 · 비용).
//    등록하지 않은 입금이 든 평가는 이 값이 그 금액만큼 +다.
// 🔴 새 숫자(허용 오차)를 만들지 않는다 — «0 과 그 금액 가운데 가까운 쪽»으로 가른다(이자 · 안 적은 분배금 같은 잔 차이를 견딘다 · 똑같이
//    멀면 «안 담음»).
// 🔴 모르면 지어내지 않는다 — 살아 있는 수기 체결 · 원화 아닌 줄이 낀 평가와 그보다 앞은 보지 않는다.
// 🔴 입금은 상계한 값으로 본다: 돈이 오기 전에 등록하면 등록한 평가는 −, 돈이 온 평가는 +다. 상계하지 않으면 이미 등록한 돈을 다음 입금의
//    것으로 잘못 잡아 한도가 느슨해진다. 출금은 상계하지 않은 값으로 본다(등록 안 한 입금에 가려지지 않는다).
// 🆕 R416(미결 540) — 같은 자취가 «지금 계좌 현금»([CashCloseTrail.cashNow])과 «이 입금 가운데 이미 담긴 몫»([CashCloseTrail.heldOf])도
//    말해 준다(실전 화면 — 보유 · 배분 · 입금 미리보기 · 리밸런싱 초안).

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' show TradeDate;

import '../calendar/exchange_calendar.dart' show ExchangeCalendar;
import 'self_report.dart' show SelfReportCashFacts, selfReportLedgerCashOf;

/// 마감 평가 하나.
class CashClose {
  /// 만든다.
  const CashClose({
    required this.tradeDate,
    required this.cashKrw,
    required this.ledger,
  });

  /// 평가 날.
  final TradeDate tradeDate;

  /// 그 평가의 계좌 현금 합(`equity_snapshot.cash_krw`).
  final double cashKrw;

  /// 그 구간(앞 평가 날 뒤 ~ 이 평가 날)에 원장이 아는 현금 변화 — `unattributed` = 셀 수 없는 줄이 있다(모름).
  final SelfReportCashFacts ledger;
}

/// 마감 평가들이 말해 주는 «언제 담았나».
class CashCloseTrail {
  /// 만든다 — [closes] = 개시 뒤 마감 평가(날짜 순) · 🆕 R416 [after] = 마지막 평가 뒤 원장이 아는 현금 변화(평가가 없으면 개시부터) ·
  /// [opening] = 개시 날(없으면 null).
  factory CashCloseTrail(
    List<CashClose> closes, {
    SelfReportCashFacts? after,
    TradeDate? opening,
  }) {
    final List<_Gap> gaps = <_Gap>[];
    TradeDate? unknownThrough;
    Decimal before = Decimal.zero;
    for (final CashClose c in closes) {
      final Decimal cash = Decimal.parse('${c.cashKrw}');
      final Decimal? known = selfReportLedgerCashOf(c.ledger);
      if (known == null) {
        unknownThrough = c.tradeDate;
        gaps.clear();
      } else {
        gaps.add(_Gap(c.tradeDate, cash - before - known));
      }
      before = cash;
    }
    // 상계 — 남은 값([open])은 늘 같은 부호다(반대 부호가 오면 가까운 것부터 지운다).
    final List<_Gap> open = <_Gap>[];
    for (final _Gap g in gaps) {
      while (open.isNotEmpty && open.last.left.sign * g.left.sign < 0) {
        final Decimal sum = open.last.left + g.left;
        if (sum.sign == open.last.left.sign) {
          open.last.left = sum;
          g.left = Decimal.zero;
        } else {
          open.removeLast().left = Decimal.zero;
          g.left = sum;
        }
      }
      if (g.left.sign != 0) open.add(g);
    }
    final TradeDate? asOf = closes.lastOrNull?.tradeDate ?? opening;
    final Decimal? moved = after == null ? null : selfReportLedgerCashOf(after);
    return CashCloseTrail._(
      closes.lastOrNull?.tradeDate,
      unknownThrough,
      gaps,
      asOf == null || moved == null ? null : (asOf: asOf, krw: before + moved),
    );
  }

  CashCloseTrail._(this.last, this._unknownThrough, this._gaps, this.cashNow);

  /// 마지막 마감 평가 날(없으면 null).
  final TradeDate? last;

  /// 🆕 R416(미결 540) — 지금 계좌 현금(합) = 마지막 평가의 계좌 현금 + 그 뒤 원장이 아는 변화(체결 대금 · 비용 · 현금 줄) · `asOf` = 그 평가 날.
  /// 첫 평가 전 = 개시부터의 원장 합 · 개시 날.
  ///
  /// 🔴 평가의 현금만 쓰면 그날 산 돈이 보유와 현금에 두 번 잡힌다(저녁 평가 전까지). 원장에 적지 않은 돈은 다음 평가가 담는다 — 그래서 이 값은
  ///    늘 [cashNow] 의 `asOf` 와 함께 보인다.
  /// 🔴 null = 모른다(평가도 개시 현금도 없다 · 그 뒤에 셀 수 없는 줄이 있다) — 지어내지 않는다.
  final ({TradeDate asOf, Decimal krw})? cashNow;

  /// 이 날까지는 모른다(셀 수 없는 줄이 낀 마지막 평가 · 없으면 null).
  final TradeDate? _unknownThrough;

  /// 그 뒤의 평가들(날짜 순).
  final List<_Gap> _gaps;

  /// 입금 [amounts](원 · > 0 · 계좌마다 하나)를 처음 담은 평가 날 — 아직 안 담았거나 모르면 null.
  ///
  /// 한 평가가 전부를 담았으면 그날(가까운 평가부터) · 아니면 계좌마다 따로 찾는다(계좌마다 다른 날에 들어온 돈).
  List<TradeDate?> depositsHeldAt(List<Decimal> amounts) {
    final int all = (1 << amounts.length) - 1;
    for (final _Gap g in _gaps.reversed) {
      if (_closest(g.left, amounts, all) == all) {
        return List<TradeDate?>.filled(amounts.length, g.day);
      }
    }
    final List<TradeDate?> out = List<TradeDate?>.filled(amounts.length, null);
    int rest = all;
    for (final _Gap g in _gaps.reversed) {
      final int held = _closest(g.left, amounts, rest);
      for (int i = 0; i < amounts.length; i++) {
        if (held & (1 << i) != 0) out[i] = g.day;
      }
      rest &= ~held;
    }
    return out;
  }

  /// 🆕 R416(미결 540) — 입금 [amount](원 · > 0) 가운데 이미 평가의 현금에 담겨 있는 몫(0 ~ [amount]).
  ///
  /// 가르는 자 = [depositsHeldAt] 와 같다(0 과 그 금액 가운데 가까운 쪽) · 나누어 들어온 돈은 남은 몫으로 다시 찾는다.
  Decimal heldOf(Decimal amount) {
    final List<Decimal> came = <Decimal>[
      for (final _Gap g in _gaps.reversed)
        if (g.left > Decimal.zero) g.left,
    ];
    Decimal rest = amount;
    while (rest > Decimal.zero) {
      final int k = came.indexWhere(
        (Decimal c) => _closest(c, <Decimal>[rest], 1) == 1,
      );
      if (k < 0) break;
      final Decimal c = came.removeAt(k);
      rest -= c < rest ? c : rest;
    }
    return amount - rest;
  }

  /// [stated](사람이 적은 날)에 나간 출금 [amount](원 · > 0)의 현금 날짜.
  ///
  /// 적은 날의 평가(없으면 그 다음 평가)가 담았으면 적은 날 그대로 · 더 뒤 평가가 처음 담았으면 그 평가 날 · 적은 날의 평가가 마지막인데
  /// 안 담았으면 그 평가 뒤에 나간 돈이라 다음 거래일 · 모르면 적은 날 그대로(출금을 뒤로 미루면 한도가 느슨해진다).
  TradeDate withdrawalDate(
    TradeDate stated,
    Decimal amount,
    ExchangeCalendar kr,
  ) {
    final TradeDate? unknown = _unknownThrough;
    if (unknown != null && _order(stated, unknown) <= 0) return stated;
    bool same = true;
    for (final _Gap g in _gaps) {
      if (_order(g.day, stated) < 0) continue;
      if (_closest(g.raw, <Decimal>[-amount], 1) == 1) {
        return same ? stated : g.day;
      }
      same = false;
    }
    final TradeDate? l = last;
    return l != null && _order(l, stated) == 0 ? kr.nextSession(l) : stated;
  }

  static int _order(TradeDate a, TradeDate b) =>
      a.yyyyMmDd.compareTo(b.yyyyMmDd);

  /// [gap] 에 합이 가장 가까운 [amounts] 묶음(비트 · [among] 안에서만) — 똑같이 멀면 작은 쪽(0 = 아무것도 안 담음).
  static int _closest(Decimal gap, List<Decimal> amounts, int among) {
    int best = 0;
    Decimal off = gap.abs();
    for (int set = 1; set <= among; set++) {
      if (set & ~among != 0) continue;
      Decimal d = gap;
      for (int i = 0; i < amounts.length; i++) {
        if (set & (1 << i) != 0) d -= amounts[i];
      }
      if (d.abs() < off) {
        best = set;
        off = d.abs();
      }
    }
    return best;
  }
}

/// 평가 하나의 «설명 안 되는 현금».
class _Gap {
  _Gap(this.day, this.raw) : left = raw;

  final TradeDate day;

  /// 그 평가의 값.
  final Decimal raw;

  /// 반대 부호와 상계하고 남은 값.
  Decimal left;
}
