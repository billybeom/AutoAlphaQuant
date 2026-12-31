// KIS 국내 주문 — core `OrderBroker` 포트 구현(설계 13 §8 R33 D12 · D16 · D18 · D19 · R37 Y1~Y8 · 02 §5-1 · 07 §6-3).
//
// 🔴 계좌 하나(= 앱키 하나 = [KisRestClient] 하나)에 한 벌이다(R33 D18). 유량 문은 시세 · 조회와 같이 쓴다(R29 L4).
// 🔴 TR 은 접속 환경에서만 나온다([KisTr.of]) — 도메인만 바꾸고 TR 을 그대로 두면 실주문이 나간다(R29 L2).
// 🔴 주문 POST 의 재시도 · 분류는 [KisRestClient.postOrder] 한 곳이다 — 여기서 다시 보내지 않는다(NR-2).
// 🔴 결과 불명은 `OrderOutcomeUnknown` 으로 던진다(순서기가 UNKNOWN 으로 기록한다). 분명한 거절은 `BrokerRejected` 값.
// 🟡 실전 TR · hashkey · 체결조회 이어받기 머리는 실측 전이다(07 §6-3 «실전 키 때» · R37 Y3 · Y6). 예수금 칸은 모의 실측됨(R41 J8).
// 🆕 E10g — 대사 잔고 포트(`BrokerBalanceSource` · 설계 13 §8 R41): 보유 = `output1` `pdno` → `hldg_qty` · 관측 현금 = `dnca_tot_amt`(D+0) · 🆕 R488 `prvs_rcdl_excc_amt`(D+2) · 이어받기.
//    🟡 실물 보유 행은 아직 못 봤다(실응답 2026-11-04 = 보유 0주) — 칸 이름은 KIS 문서 · 실험 278 의 같은 해석.
// 🆕 R442 — 실전 답의 꼴이 모의와 달라도 견딘다(리뷰 4차 A7 · E3 · 설계 13 §8 R442): 주문번호는 [kisOdno] 한 꼴로 맞추고, 취소 확인 수량
//    칸이 비거나 0 이면 일 마감 확인(15:40) 뒤에 그 주문을 가리키는 취소 행으로 읽는다. 모의에서 잰 답은 한 글자도 다르게 읽지 않는다.
// 🆕 미결 622(설계 13 §8 R451) — 취소는 조회한 남은 수량이 0 이면 보내지 않는다([kOrderAlreadyDone]) · 못 읽은 칸은 «모름»이라 보낸다.

import 'dart:math' show max, min;

import 'package:core_engine/core_engine.dart'
    show
        AccountBroker,
        BrokerAccepted,
        BrokerBalance,
        BrokerOrderRequest,
        BrokerRejected,
        BrokerSubmitResult,
        DailyFillRow,
        OrderOutcomeUnknown,
        OrderTypes,
        kDayEndCheckAfterKst,
        kOrderAlreadyDone;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show OrderSide, TradeDate;

import 'kis_environment.dart';
import 'kis_quotes.dart' show KisRejected;
import 'kis_rest_client.dart';

/// 국내 주문 · 조회 경로(02 §5-1 · 07 §6-3).
abstract final class KisOrderPaths {
  /// 현금 매수 · 매도.
  static const String orderCash = '/uapi/domestic-stock/v1/trading/order-cash';

  /// 정정 · 취소.
  static const String reviseCancel =
      '/uapi/domestic-stock/v1/trading/order-rvsecncl';

  /// 일별주문체결조회.
  static const String dailyFills =
      '/uapi/domestic-stock/v1/trading/inquire-daily-ccld';

  /// 잔고.
  static const String balance =
      '/uapi/domestic-stock/v1/trading/inquire-balance';
}

/// 환경별 TR(R37 Y3) — 모의 `V` · 실전 `T`(🟡 실전 실측 전).
final class KisTr {
  const KisTr._(
    this.buy,
    this.sell,
    this.cancel,
    this.dailyFills,
    this.balance,
  );

  /// 모의(07 §6-3 실측).
  static const KisTr mock = KisTr._(
    'VTTC0012U',
    'VTTC0011U',
    'VTTC0013U',
    'VTTC0081R',
    'VTTC8434R',
  );

  /// 실전(🟡 실측 전).
  static const KisTr live = KisTr._(
    'TTTC0012U',
    'TTTC0011U',
    'TTTC0013U',
    'TTTC0081R',
    'TTTC8434R',
  );

  /// [environment] 의 TR — 🔴 이것 말고 TR 을 고르는 길은 없다.
  static KisTr of(KisEnvironment environment) => switch (environment) {
    KisEnvironment.mock => mock,
    KisEnvironment.live => live,
  };

  /// 매수 · 매도 · 취소 · 일별주문체결조회 · 잔고.
  final String buy, sell, cancel, dailyFills, balance;
}

/// 체결조회 이어받기 상한(R37 Y6) — 하루 주문은 60건 이하(SAF-401)라 넘으면 이상이다.
const int kKisFillPageLimit = 10;

/// 🆕 E10g — 잔고 이어받기 상한(R41 J5) — 보유 종목은 30 이하(SAF-203)라 넘으면 이상이다.
const int kKisBalancePageLimit = 10;

/// 체결조회 한 행 + 취소에 쓰는 지점 번호(`ord_gno_brno`).
class KisFillRow {
  /// 행을 만든다.
  const KisFillRow(this.row, {required this.branch});

  /// 02 `BrokerDailyFill` 꼴의 행(주문번호 = [kisOdno] 꼴).
  final DailyFillRow row;

  /// 주문 지점(`ord_gno_brno` — 취소 본문의 `KRX_FWDG_ORD_ORGNO`).
  final String branch;
}

/// 🆕 R442 — KIS 주문번호의 자릿수(공식 예제 `0000002101` · 모자라면 앞을 0 으로 채운 꼴).
const int kKisOdnoDigits = 10;

/// 🆕 R442 — 앱 안에서 쓰는 주문번호 꼴: 앞자리 0 의 개수만 10자리에 맞춘다(리뷰 4차 A7).
///
/// 🔴 접수 · 조회 · 취소가 모두 이 꼴로 견준다 — 뒤쪽(장부 · 체결 잇기 · 대사)은 글자가 같은지로 잇기 때문이다.
/// 🔵 10자리로 온 번호는 그대로다 — 앞 판이 장부에 적은 번호도 이어진다. 숫자가 아니거나 0 뿐인 번호도 그대로 둔다.
String kisOdno(String raw) {
  final RegExpMatch? m = RegExp(r'^0*([1-9]\d*)$').firstMatch(raw);
  return m == null ? raw : m.group(1)!.padLeft(kKisOdnoDigits, '0');
}

/// 행 칸 읽기 — KIS 는 소문자 칸이지만 대문자로 오는 응답도 받는다.
String? _field(Map<String, Object?> r, String key) {
  final Object? v = r[key] ?? r[key.toUpperCase()];
  return v is String ? v.trim() : null;
}

String _need(Map<String, Object?> r, String key) {
  final String? v = _field(r, key);
  if (v == null || v.isEmpty) throw FormatException('체결조회 행에 $key 가 없다');
  return v;
}

int _int(Map<String, Object?> r, String key) {
  final int? v = int.tryParse(_need(r, key));
  if (v == null) throw FormatException('체결조회 행의 $key 가 정수가 아니다');
  return v;
}

/// `YYYYMMDD` → ISO 날짜.
TradeDate kisDate(String ymd) {
  if (!RegExp(r'^\d{8}$').hasMatch(ymd)) {
    throw FormatException('날짜 꼴이 아니다(YYYYMMDD)', ymd);
  }
  return TradeDate(
    '${ymd.substring(0, 4)}-${ymd.substring(4, 6)}-${ymd.substring(6)}',
  );
}

/// ISO 날짜 → `YYYYMMDD`.
String kisYmd(TradeDate d) => d.yyyyMmDd.replaceAll('-', '');

bool _isCancelRow(Map<String, Object?> r) => _field(r, 'cncl_yn') == 'Y';

/// 0 이상의 정수 칸 — 없음 · 빈칸 · 숫자 아님 · 음수는 null(0 으로 읽지 않는다).
int? _count(Map<String, Object?> r, String key) {
  final int? v = int.tryParse(_field(r, key) ?? '');
  return v == null || v < 0 ? null : v;
}

/// 취소 행의 수량 «0»(또는 못 읽음) = 전량 — 앱은 전량 취소를 `ORD_QTY` «0»으로 보낸다. 어떤 주문 수량보다 크다.
const int _wholeOrder = 1 << 31;

/// 🆕 R442 — 원주문 행의 취소 확인 수량(리뷰 4차 E3). [byCancelRows] = 이 주문을 가리키는 취소 행의 수량(없으면 null).
///
/// 🔴 0 으로 잘못 읽으면 킬스위치로 취소한 주문이 «그날 못 산 몫»이 되어 다음 거래일에 다시 나간다.
/// 1. 칸에 1 이상이 적혀 왔으면 그 값.
/// 2. [dayOver] 가 아니면 0 — 장중에는 추측으로 닫지 않는다(취소가 접수만 된 때일 수 있고, 닫은 주문의 체결은 다시 묻지 않는다).
/// 3. 취소 행이 있으면 그 수량(체결 · 거절되지 않은 몫까지만).
/// 4. 취소 행이 없고 칸이 «0»이면 0.
/// 5. 취소 행이 없고 칸도 못 읽으면, 체결 · 거절 · 잔여 어디에도 없는 몫 — «모름»은 다시 내지 않는 쪽으로 읽는다.
int _cancelledQty(
  Map<String, Object?> r, {
  required int orderQty,
  required int filledQty,
  required int remainingQty,
  required int? byCancelRows,
  required bool dayOver,
}) {
  final int? told = _count(r, 'cncl_cfrm_qty');
  if (_isCancelRow(r)) return told ?? 0; // 판정은 원주문 행으로만 한다
  if (told != null && told > 0) return told;
  if (!dayOver) return 0;
  final int open = max(0, orderQty - filledQty - (_count(r, 'rjct_qty') ?? 0));
  if (byCancelRows != null) return min(byCancelRows, open);
  return told ?? max(0, open - remainingQty);
}

/// 원주문 번호 → 거절되지 않은 취소 행의 수량 합.
Map<String, int> _byCancelRows(List<Map<String, Object?>> rows) {
  final Map<String, int> cancels = <String, int>{};
  for (final Map<String, Object?> r in rows) {
    if (!_isCancelRow(r)) continue;
    final int asked = _count(r, 'ord_qty') ?? 0;
    final int refused = _count(r, 'rjct_qty') ?? 0;
    if (refused > 0 && refused >= asked) continue;
    final String original = kisOdno(_field(r, 'orgn_odno') ?? '');
    cancels[original] =
        (cancels[original] ?? 0) + (asked == 0 ? _wholeOrder : asked - refused);
  }
  return cancels;
}

/// 🆕 미결 622(R451) — [original](번호 [odno])이 이미 끝난 주문인가: 남은 수량이 0 이고, 주문한 수량이 체결 · 거절 · 취소로 다 설명된다.
///
/// 🔴 잔여 0 만으로는 모른다 — 증권사 앱에서 정정하면 수량이 새 번호의 행(`orgn_odno` = 이 주문)으로 옮겨 가 살아 있을 수 있다(🟡 실측 전).
/// 모르면 false = 취소를 보낸다(살아 있는 주문을 말없이 지나치는 쪽보다 한 번 거절당하는 쪽이 안전하다).
bool _alreadyDone(
  Map<String, Object?> original,
  String odno,
  List<Map<String, Object?>> rows,
) {
  final int? asked = _count(original, 'ord_qty');
  final int? filled = _count(original, 'tot_ccld_qty');
  if (_count(original, 'rmn_qty') != 0 || asked == null || filled == null) {
    return false;
  }
  if (rows.any(
    (Map<String, Object?> r) =>
        !_isCancelRow(r) && kisOdno(_field(r, 'orgn_odno') ?? '') == odno,
  )) {
    return false;
  }
  final int cancelled = max(
    _count(original, 'cncl_cfrm_qty') ?? 0,
    _byCancelRows(rows)[odno] ?? 0,
  );
  return filled + (_count(original, 'rjct_qty') ?? 0) + cancelled >= asked;
}

/// 🆕 R442 — 일별주문체결조회의 행 전부 → [KisFillRow]. 🔴 이어받은 쪽까지 다 모아 부른다(원주문과 취소 행이 다른 쪽에 올 수 있다).
///
/// [dayOver] = 그 주문일의 일 마감 확인 시각이 지났는가 — 비거나 0 인 취소 확인 수량은 그 뒤에만 취소 행으로 읽는다.
List<KisFillRow> parseKisFillRows(
  List<Map<String, Object?>> rows, {
  required bool dayOver,
}) {
  final Map<String, int> cancels = _byCancelRows(rows);
  return <KisFillRow>[
    for (final Map<String, Object?> r in rows)
      parseKisFillRow(
        r,
        byCancelRows: cancels[kisOdno(_need(r, 'odno'))],
        dayOver: dayOver,
      ),
  ];
}

/// 일별주문체결조회 `output1` 한 행 → [KisFillRow](02 `BrokerDailyFill` · R37 Y6). 모르는 값은 FormatException.
///
/// 🆕 R442 [byCancelRows] = 이 주문을 가리키는 취소 행의 수량(없으면 null) · [dayOver] = 일 마감 확인 뒤([parseKisFillRows] 가 넣는다).
KisFillRow parseKisFillRow(
  Map<String, Object?> r, {
  int? byCancelRows,
  bool dayOver = false,
}) {
  final OrderSide side = switch (_need(r, 'sll_buy_dvsn_cd')) {
    '01' => OrderSide.sell,
    '02' => OrderSide.buy,
    final String v => throw FormatException('모르는 매도매수 구분', v),
  };
  final String? unitPrice = _field(r, 'ord_unpr');
  final String? original = _field(r, 'orgn_odno');
  final String? time = _field(r, 'ord_tmd');
  final String odno = _need(r, 'odno');
  final int orderQty = _int(r, 'ord_qty');
  final int filledQty = _int(r, 'tot_ccld_qty');
  final int remainingQty = _int(r, 'rmn_qty');
  return KisFillRow(
    DailyFillRow(
      orderDate: kisDate(_need(r, 'ord_dt')),
      odno: kisOdno(odno),
      isCancelRow: _isCancelRow(r),
      originalOdno: original == null || original.isEmpty
          ? null
          : kisOdno(original),
      symbol: _need(r, 'pdno'),
      side: side,
      orderQty: orderQty,
      orderPrice: unitPrice == null || unitPrice.isEmpty
          ? null
          : Decimal.parse(unitPrice),
      orderTime: time == null || time.isEmpty ? null : time,
      cumFilledQty: filledQty,
      cumFilledAmount: Decimal.parse(_need(r, 'tot_ccld_amt')),
      remainingQty: remainingQty,
      cancelConfirmedQty: _cancelledQty(
        r,
        orderQty: orderQty,
        filledQty: filledQty,
        remainingQty: remainingQty,
        byCancelRows: byCancelRows,
        dayOver: dayOver,
      ),
    ),
    branch: _field(r, 'ord_gno_brno') ?? '',
  );
}

/// 잔고 응답 → 매수에 쓸 예수금(R37 Y7 — `output2[0].prvs_rcdl_excc_amt` · D+2 정산 예수금 · 음수 = 0).
Decimal parseKisOrderableCash(Map<String, Object?> body) {
  final Object? out = body['output2'];
  final Object? first = out is List<Object?> && out.isNotEmpty
      ? out.first
      : out;
  if (first is! Map<String, Object?>) {
    throw const FormatException('잔고 응답에 output2 가 없다');
  }
  final String? v = _field(first, 'prvs_rcdl_excc_amt');
  final Decimal? cash = v == null ? null : Decimal.tryParse(v);
  if (cash == null) {
    throw const FormatException(
      '잔고 output2 에 prvs_rcdl_excc_amt 가 없거나 숫자가 아니다',
    );
  }
  return cash < Decimal.zero ? Decimal.zero : cash;
}

/// 🆕 E10g — 잔고 `output1` → 종목 → 보유 수량(R41 J3). 0 은 넣지 않고 같은 종목 여러 행은 더한다.
/// 칸이 없거나 정수가 아니면 FormatException(지어내지 않는다 — 대사는 그 계좌를 «대사 못 함»으로 둔다).
Map<String, int> parseKisHoldings(List<Object?> rows) {
  final Map<String, int> out = <String, int>{};
  for (final Object? row in rows) {
    if (row is! Map<String, Object?>) {
      throw const FormatException('잔고 output1 행이 객체가 아니다');
    }
    final String? symbol = _field(row, 'pdno');
    if (symbol == null || symbol.isEmpty) {
      throw const FormatException('잔고 행에 pdno 가 없다');
    }
    final int? qty = int.tryParse(_field(row, 'hldg_qty') ?? '');
    if (qty == null || qty < 0) {
      throw FormatException('잔고 행의 hldg_qty 가 0 이상 정수가 아니다', symbol);
    }
    if (qty == 0) continue;
    out[symbol] = (out[symbol] ?? 0) + qty;
  }
  return out;
}

/// 🆕 E10g — 잔고 응답 → 관측 현금(R41 J4 — `output2[0].dnca_tot_amt` · 예수금 총금액 · D+0). 없거나 숫자가 아니면 null.
Decimal? parseKisObservedCash(Map<String, Object?> body) {
  final Object? out = body['output2'];
  final Object? first = out is List<Object?> && out.isNotEmpty
      ? out.first
      : out;
  if (first is! Map<String, Object?>) return null;
  final String? v = _field(first, 'dnca_tot_amt');
  return v == null ? null : Decimal.tryParse(v);
}

/// 🆕 R488(01 §8 미결 726) — 대사에 함께 적을 매수 예수금(D+2 · [parseKisOrderableCash] 와 같은 값). 못 읽으면 null —
/// 관측만이라 대사를 막지 않는다.
Decimal? _orderableCashOrNull(Map<String, Object?> body) {
  try {
    return parseKisOrderableCash(body);
  } on FormatException {
    return null;
  }
}

DateTime _realNow() => DateTime.now().toUtc();

/// 계좌 하나의 KIS 주문 브로커(core `OrderBroker` 구현 · R37 · 🆕 E10g `BrokerBalanceSource` · R41).
final class KisOrderBroker implements AccountBroker {
  /// 브로커를 만든다. [now] = 접수 응답의 주문일(KST 날짜)과 일 마감이 지났는지를 정하는 시계.
  KisOrderBroker(this._client, {DateTime Function()? now})
    : _now = now ?? _realNow;

  final KisRestClient _client;
  final DateTime Function() _now;

  KisTr get _tr => KisTr.of(_client.environment);

  Map<String, String> get _account => <String, String>{
    'CANO': _client.credentials.accountNo,
    'ACNT_PRDT_CD': _client.credentials.productCode,
  };

  /// 지금의 KST 날짜.
  TradeDate get _kstToday {
    final DateTime k = _now().toUtc().add(const Duration(hours: 9));
    String two(int n) => n.toString().padLeft(2, '0');
    return TradeDate('${k.year}-${two(k.month)}-${two(k.day)}');
  }

  /// [day] 의 일 마감 확인 시각(15:40 KST · core 가 실효를 쓰는 때)이 지났는가.
  bool _dayOver(TradeDate day) => !_now()
      .toUtc()
      .add(const Duration(hours: 9))
      .isBefore(
        DateTime.parse('${day.yyyyMmDd}T00:00:00Z').add(kDayEndCheckAfterKst),
      );

  /// 매수 · 매도 본문(R37 Y4 — 실험 278 그대로).
  Map<String, String> orderBody(BrokerOrderRequest request) {
    if (request.quantity < 1) {
      throw ArgumentError.value(request.quantity, 'quantity', '1 이상이어야 한다');
    }
    final (String dvsn, String price) = switch (request.orderType) {
      OrderTypes.limit => ('00', _wonText(request.limitPrice)),
      OrderTypes.market when request.limitPrice == null => ('01', '0'),
      _ => throw ArgumentError.value(
        request.orderType,
        'orderType',
        '지정가(가격 있음) · 시장가(가격 없음)만 보낸다',
      ),
    };
    return <String, String>{
      ..._account,
      'PDNO': request.symbol,
      'ORD_DVSN': dvsn,
      'ORD_QTY': '${request.quantity}',
      'ORD_UNPR': price,
    };
  }

  String _wonText(Decimal? price) {
    if (price == null || price <= Decimal.zero || !price.isInteger) {
      throw ArgumentError.value(price, 'limitPrice', '지정가는 양의 정수 원이어야 한다');
    }
    return price.toBigInt().toString();
  }

  @override
  Future<BrokerSubmitResult> submit(BrokerOrderRequest request) async {
    final Map<String, String> body = orderBody(request);
    final KisOrderPost post = await _client.postOrder(
      KisOrderPaths.orderCash,
      request.side == OrderSide.buy ? _tr.buy : _tr.sell,
      body,
    );
    return _result(post);
  }

  BrokerSubmitResult _result(KisOrderPost post) => switch (post) {
    KisOrderAccepted(:final KisResponse response) => BrokerAccepted(
      odno: _odno(response),
      orderDate: _kstToday,
    ),
    KisOrderRefused(
      :final String code,
      :final String message,
      :final bool notSent,
      :final bool turnedAway,
    ) =>
      BrokerRejected(
        code: code,
        message: message,
        notSent: notSent,
        turnedAway: turnedAway,
      ),
    KisOrderUnknown(:final String reason, :final int attempts) =>
      throw OrderOutcomeUnknown('KIS 주문 결과 불명 — $reason(전송 $attempts)'),
  };

  String _odno(KisResponse r) {
    final Object? out = r.body?['output'];
    final String? odno = out is Map<String, Object?>
        ? _field(out, 'odno')
        : null;
    if (odno == null || odno.isEmpty) {
      // 접수됐는데 번호를 모른다 — 기록할 수 없으니 결과 불명으로 보낸다(R37 Y8).
      throw const OrderOutcomeUnknown('접수 응답에 ODNO 가 없다');
    }
    return kisOdno(odno);
  }

  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    final int colon = brokerOrderNo.indexOf(':');
    if (colon < 0) {
      throw ArgumentError.value(
        brokerOrderNo,
        'brokerOrderNo',
        '{주문일}:{ODNO} 꼴이 아니다',
      );
    }
    final TradeDate date = TradeDate(brokerOrderNo.substring(0, colon));
    final String odno = kisOdno(brokerOrderNo.substring(colon + 1));
    // 지점 번호는 그날 체결조회의 원주문 행에서 찾는다(R37 Y5). 🔴 온 그대로 읽는다 — 취소에 쓰지 않는 칸이 비었다고 취소를 못 보내면 안 된다.
    final List<Map<String, Object?>> rows = await _dailyRows(date);
    Map<String, Object?>? original;
    for (final Map<String, Object?> r in rows) {
      if (!_isCancelRow(r) && kisOdno(_field(r, 'odno') ?? '') == odno) {
        original = r;
      }
    }
    final String branch = original == null
        ? ''
        : _field(original, 'ord_gno_brno') ?? '';
    if (original == null || branch.isEmpty) {
      return const BrokerRejected(
        code: 'ORDER_NOT_FOUND',
        message: '체결조회에 그 원주문이 없다 — 취소를 보내지 않았다',
      );
    }
    if (_alreadyDone(original, odno, rows)) {
      return const BrokerRejected(
        code: kOrderAlreadyDone,
        message: '체결조회에서 이미 끝난 주문이다(남은 수량 0) — 취소를 보내지 않았다',
        notSent: true,
      );
    }
    final KisOrderPost post = await _client.postOrder(
      KisOrderPaths.reviseCancel,
      _tr.cancel,
      <String, String>{
        ..._account,
        'KRX_FWDG_ORD_ORGNO': branch,
        // 조회에 적혀 온 글자 그대로(KIS 예제 = «일별주문체결조회 output 의 odno 값 입력»).
        'ORGN_ODNO': _need(original, 'odno'),
        'ORD_DVSN': '00',
        'RVSE_CNCL_DVSN_CD': '02',
        'ORD_QTY': '0',
        'ORD_UNPR': '0',
        'QTY_ALL_ORD_YN': 'Y',
      },
    );
    return _result(post);
  }

  /// 일별주문체결조회 — 그날 하루 · 전 종목 · 이어받기(R37 Y6). 실패는 `KisUnavailable` · `KisRejected`.
  Future<List<KisFillRow>> fillRows(TradeDate orderDate) async =>
      parseKisFillRows(
        await _dailyRows(orderDate),
        dayOver: _dayOver(orderDate),
      );

  /// 그날 행 전부 — 온 그대로(이어받은 쪽까지).
  Future<List<Map<String, Object?>>> _dailyRows(TradeDate orderDate) async {
    final String ymd = kisYmd(orderDate);
    final List<Map<String, Object?>> out = <Map<String, Object?>>[];
    String fk = '';
    String nk = '';
    String cont = '';
    for (int page = 0; page < kKisFillPageLimit; page++) {
      final KisResponse r = await _client.get(
        KisOrderPaths.dailyFills,
        _tr.dailyFills,
        <String, String>{
          ..._account,
          'INQR_STRT_DT': ymd,
          'INQR_END_DT': ymd,
          'SLL_BUY_DVSN_CD': '00',
          'INQR_DVSN': '00',
          'PDNO': '',
          'CCLD_DVSN': '00',
          'ORD_GNO_BRNO': '',
          'ODNO': '',
          'INQR_DVSN_3': '00',
          'INQR_DVSN_1': '',
          'CTX_AREA_FK100': fk,
          'CTX_AREA_NK100': nk,
          'EXCG_ID_DVSN_CD': 'KRX',
        },
        trCont: cont,
      );
      if (!r.ok) {
        throw KisRejected(_tr.dailyFills, r.status, r.msgCd, r.msg1);
      }
      final Object? rows = r.body!['output1'];
      if (rows is List<Object?>) {
        for (final Object? row in rows) {
          if (row is Map<String, Object?>) out.add(row);
        }
      }
      final String nextNk = (r.body!['ctx_area_nk100'] as String? ?? '').trim();
      if (!(r.trCont == 'M' || r.trCont == 'F') || nextNk.isEmpty) {
        return out;
      }
      fk = (r.body!['ctx_area_fk100'] as String? ?? '').trim();
      nk = nextNk;
      cont = 'N';
    }
    throw KisUnavailable('체결조회 쪽이 $kKisFillPageLimit 을 넘는다', kKisFillPageLimit);
  }

  @override
  Future<List<DailyFillRow>> dailyFills(TradeDate orderDate) async =>
      <DailyFillRow>[
        for (final KisFillRow r in await fillRows(orderDate)) r.row,
      ];

  /// 잔고 조회 한 쪽(R41 J6 — 실험 278 과 같은 인자).
  Future<KisResponse> _balancePage({
    String fk = '',
    String nk = '',
    String cont = '',
  }) async {
    final KisResponse r = await _client.get(
      KisOrderPaths.balance,
      _tr.balance,
      <String, String>{
        ..._account,
        'AFHR_FLPR_YN': 'N',
        'OFL_YN': '',
        'INQR_DVSN': '02',
        'UNPR_DVSN': '01',
        'FUND_STTL_ICLD_YN': 'N',
        'FNCG_AMT_AUTO_RDPT_YN': 'N',
        'PRCS_DVSN': '00',
        'CTX_AREA_FK100': fk,
        'CTX_AREA_NK100': nk,
      },
      trCont: cont,
    );
    if (!r.ok) throw KisRejected(_tr.balance, r.status, r.msgCd, r.msg1);
    return r;
  }

  @override
  Future<Decimal> orderableCashKrw() async =>
      parseKisOrderableCash((await _balancePage()).body!);

  /// 🆕 E10g — 잔고(보유 · 관측 현금 · R41 J3~J5) — 이어받기로 보유 행을 다 모은다. 관측 현금 둘(D+0 · 🆕 R488 D+2) = 첫 쪽.
  @override
  Future<BrokerBalance> balance() async {
    final List<Object?> rows = <Object?>[];
    Decimal? cash, orderable;
    String fk = '';
    String nk = '';
    String cont = '';
    for (int page = 0; page < kKisBalancePageLimit; page++) {
      final KisResponse r = await _balancePage(fk: fk, nk: nk, cont: cont);
      final Map<String, Object?> body = r.body!;
      if (page == 0) {
        cash = parseKisObservedCash(body);
        orderable = _orderableCashOrNull(body);
      }
      final Object? out = body['output1'];
      if (out is List<Object?>) rows.addAll(out);
      final String nextNk = (body['ctx_area_nk100'] as String? ?? '').trim();
      if (!(r.trCont == 'M' || r.trCont == 'F') || nextNk.isEmpty) {
        return BrokerBalance(
          holdings: parseKisHoldings(rows),
          cashKrw: cash,
          orderableCashKrw: orderable,
        );
      }
      fk = (body['ctx_area_fk100'] as String? ?? '').trim();
      nk = nextNk;
      cont = 'N';
    }
    throw KisUnavailable(
      '잔고 쪽이 $kKisBalancePageLimit 을 넘는다',
      kKisBalancePageLimit,
    );
  }
}
