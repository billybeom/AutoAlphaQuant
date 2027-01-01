// 🆕 R493 — 안내를 따른 기록(`A-3`) · 건너뜀(`A-4`) · 「내일 다시」의 판정(순수) · 접수증. 저장 = data_sync `SqliteAdviceStore`.
//
// 🔴 판정 차례(01 §10-6): 안내가 열려 있나 → 칸 → 날짜 → 가격 → 겹침 → 가진 수량 · 돈 → 🆕 R501 되묻기. 거부 = 장부에 0행(접수함 1행) · 화면의 입력값은 남는다.
// 🔴 만료는 닫힌 것이 아니다 — 기한 안에 매매하고 늦게 적은 것은 받는다(`LATE_FILL` · 안내 상태는 그대로).
// 🆕 R501(01 §8 미결 771) — 받을 수 있지만 안내와 많이 다른 기록(남은 수량보다 많음 · 직전 종가에서 멂 · 큰 비용)은 한 번 되묻는다(기록은
//    지우거나 고칠 수 없다). 의심은 한 번에 모아 말하고 확인 코드도 하나다(`DUPLICATE_ACK` · 계약 무변경) — 따로 물으면 겹침에 한
//    «맞다»가 묻지 않은 수량까지 넘긴다. 받을 수 없는 기록은 묻지 않고 거부한다.
// 🔴 이 회차의 안내는 앱 안 모의뿐이다 — 가상 현금보다 많이 사거나 가진 것보다 많이 판 기록은 장부가 설 수 없으므로 받지 않는다.

import 'dart:convert';
import 'dart:math' show Random;

import 'package:crypto/crypto.dart' show sha256;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        AdviceRejectCodes,
        AdviceRetryCodes,
        AdviceSkipReason,
        AdviceStatus,
        CommandKind,
        CommandReceipt,
        CommandState,
        ManualFillInput,
        OrderSide,
        TradeDate;

import '../calendar/exchange_calendar.dart' show ExchangeCalendar;
import '../decimal_rules.dart' show demoteToDouble, multiply, promoteRatio;
import '../ops/ledger_views.dart' show kstDateText;
import '../ops/sim_opening_command.dart' show SimOpeningCommand, cashKrwOfText;
import '../orders/fill_sync.dart' show FillCostRates;
import '../whatif/what_if_text.dart' show commaWonText;
import 'advice_state.dart';

/// 한 번에 적을 수 있는 수량.
const int kAdviceQuantityMax = 9999;

/// 겹침 의심 창(같은 안내 · 거래일 · 수량 · 가격).
const Duration kAdviceDuplicateWindow = Duration(hours: 24);

/// 장 밖 거래로 받아 주는 폭(그날 고가 · 저가에서).
final Decimal kOffHourBand = Decimal.parse('0.1');

/// 그날 가격을 아직 모를 때의 폭(전 거래일 종가에서 — KRX 하루 가격 제한과 같다).
final Decimal kDailyLimitBand = Decimal.parse('0.3');

/// 🆕 R501 — 직전 종가에서 이만큼 넘게 멀면 되묻는다(그날 일봉이 없을 때 — 있으면 그 폭이 더 좁은 잣대다).
final Decimal kAdvicePriceDoubt = Decimal.parse('0.05');

/// 🆕 R501 — 비용이 거래 금액의 이만큼을 넘으면 되묻는다.
final Decimal kAdviceCostDoubt = Decimal.parse('0.01');

/// 장이 열리는 시각(한국 · 분).
const int _kOpenMinuteKst = 9 * 60;

/// 접수증 · 거부 글자.
abstract final class AdviceRecordTexts {
  static const String _refused = '거부됨: ';
  static const String _kept = ' 입력값은 그대로 남아 있습니다.';

  /// 기록함.
  static const String recorded = '기록됨: 체결이 장부에 남았습니다';

  /// 🆕 R506 — 지난 날 매매를 기록함(그사이의 평가는 다시 세지 않는다).
  static const String recordedLate =
      '기록됨: 체결이 장부에 남았습니다. 보유와 현금은 지금부터 바뀌고 지난 날의 평가 금액은 그대로 둡니다';

  /// 건너뜀.
  static const String skipped = '기록됨: 이 안내를 하지 않은 것으로 닫았습니다';

  /// 미룸.
  static const String deferred = '기록됨: 이 확인은 내일 다시 묻습니다';

  /// 보류.
  static const String held =
      '보류됨: 장부를 점검하는 중이라 지금은 기록할 수 없습니다. 점검이 끝난 뒤 다시 기록하세요.';

  /// 이 앱이 이 안내를 모른다.
  static const String unknown = '안내를 찾지 못했습니다. 안내 목록에서 다시 여세요.';

  /// 닫힌 안내.
  static const String closed = '이미 닫힌 안내입니다.';

  /// 새 안내가 갈음함(건너뛰기 · 미루기) — 🆕 R506 매매했으면 이 안내에 그대로 적는다.
  static const String replaced = '이 안내는 새 안내로 바뀌었습니다. 매매하지 않았으면 그대로 두어도 됩니다.';

  /// 다 적음.
  static const String complete = '안내한 수량을 이미 모두 기록했습니다.';

  /// 다른 종목 · 방향.
  static const String mismatch = '안내한 종목이나 매매 방향과 다릅니다.';

  /// 다른 계좌.
  static const String account = '안내한 계좌와 다릅니다.';

  /// 날짜 빈칸.
  static const String dateBlank = '거래일을 고르세요.';

  /// 쉬는 날 · 모르는 날.
  static const String notTradingDay = '장이 열린 날이 아닙니다.';

  /// 앞날.
  static const String future = '아직 오지 않은 날입니다.';

  /// 장 전.
  static const String beforeOpen = '아직 장이 열리지 않았습니다. 09:00 뒤에 기록하세요.';

  /// 창 밖.
  static String outsideWindow(TradeDate from, TradeDate to) =>
      '이 안내에는 ${from.yyyyMmDd}부터 ${to.yyyyMmDd}까지의 매매만 기록할 수 있습니다.';

  /// 🆕 R506 — 창 밖인데 그날 매매를 받는 안내가 따로 있다([open] = 아직 열려 있다).
  static String otherAdvice(TradeDate issued, {required bool open}) {
    final String day = adviceDayText(issued);
    return open
        ? '그날 매매는 $day에 나온 안내에 기록합니다. 안내 목록에서 그 안내를 여세요.'
        : '그날 매매는 $day에 나온 안내에 기록합니다. 안내 목록 아래의 ‘지난 안내’에서 그 안내를 여세요.';
  }

  /// 🆕 R506 — 기한이 지난 뒤에 한 매매(받을 안내가 없다).
  static const String afterDeadline =
      '기한이 지난 뒤에 한 매매는 장부에 넣을 수 없습니다. 다음 안내는 그 매매를 모르고 나오니, 이미 매매한 수량만큼 빼고 따르세요.';

  /// 수량.
  static const String quantity = '수량 칸을 확인하세요.';

  /// 가격.
  static const String price = '가격 칸을 확인하세요.';

  /// 비용.
  static const String cost = '수수료와 세금 칸을 확인하세요.';

  /// 가격 폭 밖.
  static String range(Decimal low, Decimal high) =>
      '그날 거래된 가격은 ${commaWonText(low.floor())}에서 ${commaWonText(high.ceil())} 사이입니다.';

  /// 가격 폭 밖(당일 — 아직 그날 가격을 모른다).
  static String rangeOfDay(Decimal low, Decimal high) =>
      '오늘 거래될 수 있는 가격은 ${commaWonText(low.ceil())}에서 ${commaWonText(high.floor())} 사이입니다.';

  /// 돈이 모자람.
  static String cashShort(Decimal need, Decimal cash) =>
      '가상 현금이 모자랍니다. 필요한 돈은 ${commaWonText(need.ceil())}, 지금 있는 돈은 ${commaWonText(cash < Decimal.zero ? Decimal.zero : cash.floor())}입니다.';

  /// 같은 날 난 파는 안내를 아직 적지 않음.
  static const String sellFirst = '같은 계좌에서 파는 안내를 먼저 기록하세요. 판 돈으로 사는 안내입니다.';

  /// 🆕 R506 — 앞 안내에 적은 매매를 뺀 남은 몫의 돈이 모자람(앞 안내와 이 안내의 값이 달라 생긴다).
  static const String cashAfterCredit =
      '앞 안내에서 매매한 가격이 지금과 달라 돈이 조금 모자랄 수 있습니다. 살 수 있는 만큼만 사고 나머지는 건너뛰어도 됩니다.';

  /// 가진 것보다 많이 팜.
  static String tooMany(int held) => '가진 수량은 $held주입니다. 그보다 많이 팔 수 없습니다.';

  /// 겹침.
  static const String duplicate = '24시간 안에 같은 안내·거래일·수량·가격의 기록이 있습니다.';

  /// 🆕 R506 — 같은 자리의 다른 안내에 같은 줄.
  static const String duplicateElsewhere =
      '24시간 안에 같은 거래일·수량·가격으로 다른 안내에 적은 기록이 있습니다.';

  /// 🆕 R506 — 뒤 안내에 이미 적은 것과 겹칠 수 있음.
  static String laterRecorded(TradeDate issued, int recorded) {
    final String day = adviceDayText(issued);
    return '$day에 나온 안내에 이미 $recorded주를 기록했습니다. 그때 적은 매매라면 또 적지 마세요.';
  }

  /// 겹침 아님.
  static const String duplicateRetry = '같은 체결이 아닙니다. 다시 제출';

  /// 🆕 R501 — 남은 수량보다 많음.
  static String quantityDoubt(int remaining, int quantity) =>
      '안내에 남은 수량은 $remaining주인데 $quantity주로 적었습니다.';

  /// 🆕 R506 — 앞 안내에 적은 매매로 이미 다 찬 안내.
  static String creditDoubt(int quantity) =>
      '앞 안내에 기록한 매매로 이 안내의 수량은 다 찼는데 $quantity주를 더 적었습니다.';

  /// 🆕 R501 — 직전 종가에서 멂.
  static String priceDoubt(Decimal close, Decimal price) =>
      '직전 종가는 ${_won(close)}인데 가격을 ${_won(price)}으로 적었습니다.';

  /// 🆕 R501 — 큰 비용.
  static String costDoubt(Decimal cost) =>
      '수수료와 세금으로 적은 ${_won(cost)}이 거래 금액의 1%를 넘습니다.';

  /// 🆕 R501 — 적은 대로가 맞다.
  static const String doubtRetry = '적은 대로 거래했습니다. 다시 제출';

  // 원 아래까지 적은 값은 적은 그대로 보인다.
  static String _won(Decimal v) => v.isInteger ? commaWonText(v) : '$v원';

  /// 장 밖 거래.
  static const String offHourRetry = '장이 끝난 뒤 거래한 가격입니다. 다시 제출';

  /// 건너뛸 까닭 없음.
  static const String reasonBlank = '이유를 고르세요.';

  /// 이미 미룸.
  static const String deferUsed = '이 안내는 이미 한 번 미뤘습니다. 했는지 안 했는지 골라 주세요.';

  /// 미룰 수 없음.
  static const String deferClosed = '기한이 지난 안내만 내일로 미룰 수 있습니다.';

  /// 안내 방식이 아님.
  static const String wrongMode = '지금은 투자 안내를 받는 모의투자에서만 기록할 수 있습니다.';

  /// 다른 폰이 운영 중.
  static const String leaseSealed = '이 폰에 운영 권한이 없습니다. 운영 권한을 다시 받은 뒤 제출하세요.';

  /// 거부 한 문장.
  static String refused(String why) => '$_refused$why$_kept';
}

const List<String> _weekdays = <String>['월', '화', '수', '목', '금', '토', '일'];

/// «1월 4일(월)».
String adviceDayText(TradeDate d) {
  final DateTime t = DateTime.parse('${d.yyyyMmDd}T00:00:00Z');
  return '${t.month}월 ${t.day}일(${_weekdays[t.weekday - 1]})';
}

/// 안내에 적은 체결 한 줄(겹침 판정이 본다).
class AdviceFillFact {
  /// 만든다.
  const AdviceFillFact({
    required this.tradeDate,
    required this.quantity,
    required this.price,
    required this.authoredAtUtc,
  });

  /// 거래일.
  final TradeDate tradeDate;

  /// 수량 · 가격.
  final int quantity;

  /// 가격(REAL 그대로).
  final double price;

  /// 적은 시각.
  final DateTime authoredAtUtc;
}

/// 그날 가격의 근거 — 그날 일봉([low] · [high]) 또는 그 앞 종가([close]).
class AdvicePriceFacts {
  /// 그날 일봉.
  const AdvicePriceFacts.bar(
    this.day, {
    required double this.low,
    required double this.high,
  }) : close = null;

  /// 앞 종가만.
  const AdvicePriceFacts.previousClose(this.day, double this.close)
    : low = null,
      high = null;

  /// 근거일.
  final TradeDate day;

  /// 저가 · 고가 · 종가.
  final double? low, high, close;
}

/// 판정이 읽는 장부 사실(같은 트랜잭션에서 읽는다).
class AdviceRecordFacts {
  /// 만든다.
  const AdviceRecordFacts({
    required this.advice,
    required this.held,
    required this.cashText,
    required this.fills,
    required this.price,
    this.others = const <StoredAdvice>[],
    this.otherFills = const <AdviceFillFact>[],
    this.sellUnrecorded = false,
  });

  /// 그 안내(없으면 null).
  final StoredAdvice? advice;

  /// 그 전략의 그 종목 보유 수량.
  final int held;

  /// 그 계좌의 가상 현금 글자.
  final String cashText;

  /// 이 안내에 적힌 체결(되돌린 것 제외).
  final List<AdviceFillFact> fills;

  /// 거래일의 가격 근거(모르면 null — 안내의 기준값을 쓴다).
  final AdvicePriceFacts? price;

  /// 🆕 R506 같은 (계좌 · 종목 · 전략)의 다른 안내(낸 차례).
  final List<StoredAdvice> others;

  /// 🆕 R506 [others] 에 적힌 같은 방향의 체결(되돌린 것 제외).
  final List<AdviceFillFact> otherFills;

  /// 🆕 R506 같은 계좌에 같은 날 난 파는 안내가 아직 적을 것을 남겼나(기한이 지났어도).
  final bool sellUnrecorded;
}

/// 판정 결과.
sealed class AdviceOutcome {
  const AdviceOutcome();
}

/// 거부.
final class AdviceRejected extends AdviceOutcome {
  /// 만든다.
  const AdviceRejected(this.code, this.why, {this.retryCode, this.retryLabel});

  /// 거부 코드.
  final String code;

  /// 까닭.
  final String why;

  /// 다시 제출하면 받을 코드 · 버튼 글자.
  final String? retryCode, retryLabel;

  /// 접수증 문장.
  String get stateLabel => AdviceRecordTexts.refused(why);
}

/// 체결을 적는다.
final class AdviceFillAccepted extends AdviceOutcome {
  /// 만든다.
  const AdviceFillAccepted({
    required this.advice,
    required this.tradeDate,
    required this.quantity,
    required this.price,
    required this.commission,
    required this.tax,
    required this.estimated,
    required this.offHour,
    required this.priceSourceDay,
    required this.backdate,
    required this.prefilled,
    required this.toStatus,
    required this.late,
  });

  /// 안내.
  final StoredAdvice advice;

  /// 거래일.
  final TradeDate tradeDate;

  /// 수량.
  final int quantity;

  /// 가격 · 수수료 · 세금(REAL 열 값).
  final double price, commission, tax;

  /// 사람이 비워 앱이 채운 비용 칸(`commission` · `tax`).
  final List<String> estimated;

  /// 장 밖 거래로 받았나.
  final bool offHour;

  /// 가격 근거일(모르면 null).
  final TradeDate? priceSourceDay;

  /// 며칠 늦게 적었나(거래일).
  final int backdate;

  /// 「안내 수량 채우기」를 쓴 칸.
  final List<String> prefilled;

  /// 적은 뒤의 상태(늦은 기록이면 지금 상태 그대로 = 만료 · 새 안내로 바뀜).
  final AdviceStatus toStatus;

  /// 기한이 지났거나 새 안내로 바뀐 뒤 적었나.
  final bool late;
}

/// 건너뛴다.
final class AdviceSkipAccepted extends AdviceOutcome {
  /// 만든다.
  const AdviceSkipAccepted(this.advice, this.reason);

  /// 안내.
  final StoredAdvice advice;

  /// 까닭.
  final AdviceSkipReason reason;
}

/// 확인을 하루 미룬다.
final class AdviceDeferAccepted extends AdviceOutcome {
  /// 만든다.
  const AdviceDeferAccepted(this.advice);

  /// 안내.
  final StoredAdvice advice;
}

// 체결을 받지 않는 안내인가 — 🆕 R506 기한이 지났거나 새 안내로 바뀌었어도 그날 한 매매는 받는다.
AdviceRejected? _unrecordable(StoredAdvice? a) => switch (a?.status) {
  null => const AdviceRejected(
    AdviceRejectCodes.adviceNotOpen,
    AdviceRecordTexts.unknown,
  ),
  AdviceStatus.skipped || AdviceStatus.revoked => const AdviceRejected(
    AdviceRejectCodes.adviceNotOpen,
    AdviceRecordTexts.closed,
  ),
  _ => null,
};

// 건너뛰거나 미룰 수 없는 안내인가.
AdviceRejected? _closed(StoredAdvice? a, TradeDate today) {
  if (a == null) return _unrecordable(a);
  return switch (a.effectiveStatus(today)) {
    AdviceStatus.superseded => const AdviceRejected(
      AdviceRejectCodes.adviceNotOpen,
      AdviceRecordTexts.replaced,
    ),
    AdviceStatus.skipped || AdviceStatus.revoked => _unrecordable(a),
    AdviceStatus.expired when a.replacedBy != null => const AdviceRejected(
      AdviceRejectCodes.adviceNotOpen,
      AdviceRecordTexts.replaced,
    ),
    _ => null,
  };
}

final RegExp _quantityPattern = RegExp(r'^\d{1,3}(?:,?\d{3})*$|^\d+$');

/// 🔴 체결 기록 판정.
AdviceOutcome judgeAdviceFill(
  ManualFillInput input, {
  required Set<String> retryCodes,
  required AdviceRecordFacts facts,
  required FillCostRates rates,
  required ExchangeCalendar kr,
  required DateTime nowUtc,
}) {
  final TradeDate today = TradeDate(kstDateText(nowUtc));
  final StoredAdvice? stored = facts.advice;
  final AdviceRejected? closed = _unrecordable(stored);
  if (closed != null) return closed;
  final StoredAdvice a = stored!;
  AdviceRejected bad(String why) =>
      AdviceRejected(AdviceRejectCodes.inputInvalid, why);

  // 칸 — 종목 · 방향 · 계좌는 안내가 정한다(화면이 채워 보낸다).
  if ((input.symbol != null && input.symbol != a.symbol) ||
      (input.side != null && input.side != a.side)) {
    return const AdviceRejected(
      AdviceRejectCodes.adviceFillSymbolMismatch,
      AdviceRecordTexts.mismatch,
    );
  }
  if (input.accountAlias != null && input.accountAlias != a.accountAlias) {
    return bad(AdviceRecordTexts.account);
  }

  // 날짜.
  final TradeDate? day = input.tradeDate;
  if (day == null) return bad(AdviceRecordTexts.dateBlank);
  if (day.yyyyMmDd.compareTo(today.yyyyMmDd) > 0) {
    return bad(AdviceRecordTexts.future);
  }
  bool session(TradeDate d) {
    try {
      return kr.isSession(d);
    } on Object {
      return false;
    }
  }

  if (!session(day)) {
    return const AdviceRejected(
      AdviceRejectCodes.fillDateNotTradingDay,
      AdviceRecordTexts.notTradingDay,
    );
  }
  final DateTime kst = nowUtc.toUtc().add(const Duration(hours: 9));
  if (day == today && kst.hour * 60 + kst.minute < _kOpenMinuteKst) {
    return bad(AdviceRecordTexts.beforeOpen);
  }
  if (!a.takes(day)) {
    // 🆕 R506 — 그날을 받는 안내가 따로 있으면 그것을 말한다(거기서도 받지 않는 안내는 가리키지 않는다).
    final StoredAdvice? owner = facts.others
        .where(
          (StoredAdvice o) => o.side == a.side && o.canRecord && o.takes(day),
        )
        .lastOrNull;
    return AdviceRejected(
      AdviceRejectCodes.fillDateOutsideAdviceWindow,
      owner != null
          ? AdviceRecordTexts.otherAdvice(
              owner.tradeDate,
              open: owner.isOpen(today),
            )
          : <String>[
              AdviceRecordTexts.outsideWindow(a.recordableFrom, a.validUntil),
              if (day.yyyyMmDd.compareTo(a.validUntil.yyyyMmDd) > 0)
                AdviceRecordTexts.afterDeadline,
            ].join(' '),
    );
  }

  // 수량 · 가격 · 비용 원문.
  final String q = input.quantityText.trim();
  final int? quantity = _quantityPattern.hasMatch(q)
      ? int.tryParse(q.replaceAll(',', ''))
      : null;
  if (quantity == null || quantity < 1 || quantity > kAdviceQuantityMax) {
    return bad(AdviceRecordTexts.quantity);
  }
  final Decimal? price = cashKrwOfText(input.priceText);
  if (price == null || price <= Decimal.zero) {
    return bad(AdviceRecordTexts.price);
  }
  final bool noCommission = input.commissionText.trim().isEmpty;
  final bool noTax = input.taxText.trim().isEmpty;
  final Decimal notional = multiply(Decimal.fromInt(quantity), price);
  final Decimal? commission = noCommission
      ? multiply(notional, promoteRatio(rates.commissionRate))
      : cashKrwOfText(input.commissionText);
  final Decimal? tax = noTax
      ? (a.side == OrderSide.sell
            ? multiply(notional, promoteRatio(rates.sellTaxRate))
            : Decimal.zero)
      : cashKrwOfText(input.taxText);
  if (commission == null ||
      tax == null ||
      commission < Decimal.zero ||
      tax < Decimal.zero ||
      commission + tax >= notional) {
    return bad(AdviceRecordTexts.cost);
  }

  // 가격 — 그날 일봉이 있으면 그 안(밖이면 ±10% 까지만 «장 밖 거래»로) · 없으면 앞 종가 ±30%.
  bool offHour = false;
  Decimal? farFrom;
  final AdvicePriceFacts? basis = facts.price;
  final double? low = basis?.low;
  final double? high = basis?.high;
  if (low != null && high != null) {
    final Decimal lo = promoteRatio(low);
    final Decimal hi = promoteRatio(high);
    if (price < lo || price > hi) {
      final bool near =
          price >= multiply(lo, Decimal.one - kOffHourBand) &&
          price <= multiply(hi, Decimal.one + kOffHourBand);
      if (!near || !retryCodes.contains(AdviceRetryCodes.offHourTrade)) {
        return AdviceRejected(
          AdviceRejectCodes.priceOutOfRange,
          AdviceRecordTexts.range(lo, hi),
          retryCode: near ? AdviceRetryCodes.offHourTrade : null,
          retryLabel: near ? AdviceRecordTexts.offHourRetry : null,
        );
      }
      offHour = true;
    }
  } else if (basis?.close ?? a.priceRef case final double ref) {
    final Decimal lo = multiply(
      promoteRatio(ref),
      Decimal.one - kDailyLimitBand,
    );
    final Decimal hi = multiply(
      promoteRatio(ref),
      Decimal.one + kDailyLimitBand,
    );
    if (price < lo || price > hi) {
      return AdviceRejected(
        AdviceRejectCodes.priceOutOfRange,
        AdviceRecordTexts.rangeOfDay(lo, hi),
      );
    }
    final Decimal close = promoteRatio(ref);
    if ((price - close).abs() > multiply(close, kAdvicePriceDoubt)) {
      farFrom = close;
    }
  }

  // 🆕 R501 — 받을 수는 있지만 안내와 많이 다르다. 파는 세금은 이익에 붙어 1% 를 쉽게 넘는다 → 보지 않는다.
  final Decimal cost = a.side == OrderSide.sell ? commission : commission + tax;
  // 🆕 R506 — 이 매매를 뒤 안내에 이미 적었나: 그 안내에 적은 것이 있고, 이것까지 더하면 그 안내의 수량을 넘는다. 여러 날에 나눠 사는 가운데
  // 날의 안내는 앞날 몫을 세지 않으므로, 그날 몫보다 많이 적혀 있을 때만 묻는다(이틀 치를 몰아 적었을 수 있다).
  final StoredAdvice? later = facts.others
      .where(
        (StoredAdvice o) =>
            o.side == a.side &&
            o.recorded > 0 &&
            o.tradeDate.yyyyMmDd.compareTo(a.tradeDate.yyyyMmDd) > 0 &&
            (o.recorded > o.quantity ||
                (o.countsUnrecordedOf(a) && quantity > o.remaining)),
      )
      .lastOrNull;
  final List<String> doubts = <String>[
    if (!a.fullyRecorded && quantity > a.remaining)
      a.remaining > 0
          ? AdviceRecordTexts.quantityDoubt(a.remaining, quantity)
          : AdviceRecordTexts.creditDoubt(quantity),
    if (later != null)
      AdviceRecordTexts.laterRecorded(later.tradeDate, later.recorded),
    if (farFrom != null) AdviceRecordTexts.priceDoubt(farFrom, price),
    if (cost > multiply(notional, kAdviceCostDoubt))
      AdviceRecordTexts.costDoubt(cost),
  ];
  final bool confirmed = retryCodes.contains(AdviceRetryCodes.duplicateAck);

  // 겹침 — 다 적은 안내에 같은 줄이 또 온 것도 «다 적었다»보다 이쪽이 먼저 말한다.
  final double priceReal = demoteToDouble(price);
  final DateTime since = nowUtc.toUtc().subtract(kAdviceDuplicateWindow);
  bool same(AdviceFillFact f) =>
      f.tradeDate == day &&
      f.quantity == quantity &&
      f.price == priceReal &&
      !f.authoredAtUtc.isBefore(since);
  final bool here = facts.fills.any(same);
  if (!confirmed && (here || facts.otherFills.any(same))) {
    return AdviceRejected(
      AdviceRejectCodes.duplicateSuspected,
      <String>[
        here
            ? AdviceRecordTexts.duplicate
            : AdviceRecordTexts.duplicateElsewhere,
        ...doubts,
      ].join(' '),
      retryCode: AdviceRetryCodes.duplicateAck,
      retryLabel: doubts.isEmpty
          ? AdviceRecordTexts.duplicateRetry
          : AdviceRecordTexts.doubtRetry,
    );
  }
  if (a.fullyRecorded) return bad(AdviceRecordTexts.complete);

  // 장부가 설 수 있나.
  if (a.side == OrderSide.sell) {
    if (quantity > facts.held) {
      return bad(AdviceRecordTexts.tooMany(facts.held));
    }
  } else {
    final Decimal need = notional + commission + tax;
    final Decimal cash = Decimal.parse(facts.cashText);
    if (need > cash) {
      return bad(
        <String>[
          AdviceRecordTexts.cashShort(need, cash),
          if (facts.sellUnrecorded)
            AdviceRecordTexts.sellFirst
          else if (a.credited > 0)
            AdviceRecordTexts.cashAfterCredit,
          if (later != null)
            AdviceRecordTexts.laterRecorded(later.tradeDate, later.recorded),
        ].join(' '),
      );
    }
  }

  if (!confirmed && doubts.isNotEmpty) {
    return AdviceRejected(
      AdviceRejectCodes.inputInvalid,
      doubts.join(' '),
      retryCode: AdviceRetryCodes.duplicateAck,
      retryLabel: AdviceRecordTexts.doubtRetry,
    );
  }

  final AdviceStatus now = a.effectiveStatus(today);
  final bool late =
      now == AdviceStatus.expired || now == AdviceStatus.superseded;
  return AdviceFillAccepted(
    advice: a,
    tradeDate: day,
    quantity: quantity,
    price: priceReal,
    commission: demoteToDouble(commission),
    tax: demoteToDouble(tax),
    estimated: <String>[if (noCommission) 'commission', if (noTax) 'tax'],
    offHour: offHour,
    priceSourceDay: basis?.day,
    backdate: _sessionsBetween(kr, day, today),
    prefilled: input.prefilledFields,
    toStatus: late
        ? now
        : quantity >= a.remaining
        ? AdviceStatus.filled
        : AdviceStatus.partial,
    late: late,
  );
}

int _sessionsBetween(ExchangeCalendar kr, TradeDate from, TradeDate to) {
  int n = 0;
  TradeDate d = from;
  while (d.yyyyMmDd.compareTo(to.yyyyMmDd) < 0) {
    try {
      d = kr.nextSession(d);
    } on StateError {
      break;
    }
    if (d.yyyyMmDd.compareTo(to.yyyyMmDd) > 0) break;
    n++;
  }
  return n;
}

/// 🔴 건너뜀 판정 — 열린 안내 · 기한이 지난 안내(«안 했다»).
AdviceOutcome judgeAdviceSkip(
  StoredAdvice? advice,
  AdviceSkipReason? reason, {
  required DateTime nowUtc,
}) {
  final TradeDate today = TradeDate(kstDateText(nowUtc));
  final AdviceRejected? closed = _closed(advice, today);
  if (closed != null) return closed;
  if (advice!.effectiveStatus(today) == AdviceStatus.filled) {
    return const AdviceRejected(
      AdviceRejectCodes.adviceNotOpen,
      AdviceRecordTexts.complete,
    );
  }
  if (reason == null) {
    return const AdviceRejected(
      AdviceRejectCodes.inputInvalid,
      AdviceRecordTexts.reasonBlank,
    );
  }
  return AdviceSkipAccepted(advice, reason);
}

/// 🔴 「내일 다시」 판정 — 기한이 지난 안내 · 한 번만.
AdviceOutcome judgeAdviceDefer(
  StoredAdvice? advice, {
  required DateTime nowUtc,
}) {
  final TradeDate today = TradeDate(kstDateText(nowUtc));
  final AdviceRejected? closed = _closed(advice, today);
  if (closed != null) return closed;
  if (advice!.effectiveStatus(today) != AdviceStatus.expired) {
    return const AdviceRejected(
      AdviceRejectCodes.adviceNotOpen,
      AdviceRecordTexts.deferClosed,
    );
  }
  if (advice.deferredOn != null) {
    return const AdviceRejected(
      AdviceRejectCodes.deferAlreadyUsed,
      AdviceRecordTexts.deferUsed,
    );
  }
  return AdviceDeferAccepted(advice);
}

/// 안내 명령 하나(id · 난수표 = 다른 명령과 같은 발급기).
class AdviceCommand {
  /// 만든다.
  const AdviceCommand({
    required this.kind,
    required this.payload,
    required this._issued,
  });

  /// 발급한다 — [payload] = 접수함에 요약만 남길 내용.
  factory AdviceCommand.issue({
    required CommandKind kind,
    required Map<String, Object?> payload,
    required String deviceId,
    required DateTime nowUtc,
    required Random random,
  }) => AdviceCommand(
    kind: kind,
    payload: payload,
    issued: SimOpeningCommand.issue(
      deviceId: deviceId,
      nowUtc: nowUtc,
      random: random,
    ),
  );

  /// 종류.
  final CommandKind kind;

  /// 내용.
  final Map<String, Object?> payload;

  final SimOpeningCommand _issued;

  /// 명령 id.
  String get commandId => _issued.commandId;

  /// 기기.
  String get deviceId => _issued.deviceId;

  /// `command_inbox.payload_digest`.
  String get payloadDigest =>
      sha256.convert(utf8.encode(jsonEncode(payload))).toString();

  /// 접수증.
  CommandReceipt receipt({
    required CommandState state,
    required String stateLabel,
    String? rejectCode,
    String? retryCode,
    String? retryLabel,
  }) => CommandReceipt(
    commandId: commandId,
    kind: kind,
    state: state,
    stateLabel: stateLabel,
    requestedAt: _issued.requestedAt,
    expiresAt: _issued.expiresAt,
    nonce: _issued.nonce,
    issuedByDeviceId: deviceId,
    rejectReasonCode: rejectCode,
    retryCode: retryCode,
    retryLabel: retryLabel,
  );

  /// 거부 접수증.
  CommandReceipt refuse(AdviceRejected r) => receipt(
    state: CommandState.rejected,
    stateLabel: r.stateLabel,
    rejectCode: r.code,
    retryCode: r.retryCode,
    retryLabel: r.retryLabel,
  );
}
