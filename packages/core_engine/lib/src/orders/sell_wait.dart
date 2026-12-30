// 매도 뒤 매수 — 같은 계좌의 매도가 팔렸는지 짧게 확인하고 «아직 안 들어온 매도 대금»을 잰다. 03 §5-4 · 04 §3-4 v2.55 ·
// 설계 13 §8 R431 OD2 · R435(01 §8 미결 578).
//
// 🔴 매수에 쓰는 돈은 늘 증권사가 말한 예수금이다. 여기서 잰 «들어올 돈»은 사는 데 쓰지 않고, 못 산 몫 가운데 매도 때문인 것을 가르는 데만
//    쓴다(그 몫만 다음 거래일로 넘어간다 — 매도와 상관없이 모자란 몫은 SPEC v2.54 LF10 그대로).
// 🔴 확인하지 못하면(조회 실패 · 행 없음 · 결과 불명) 안 팔린 것으로 본다 = 덜 산다.
// 🆕 R448(01 §8 미결 610) 취소된 매도(킬스위치 · 사람이 증권사 앱에서)도 «안 팔린 몫»이다 — 남은 수량은 0 이 되지만 그 매도를 믿고 세운
//    매수는 못 산다. 종전엔 남은 수량만 봐서 «더 들어올 돈 없음»으로 읽었고, 못 산 몫이 원장에도 알림에도 없이 그달에서 빠졌다. 더 기다린다고
//    팔리지는 않으니 기다림은 그친다.
// 🆕 R478(01 §8 미결 619) 매도 바로 앞 예수금이 없을 때 — ⓐ 그 조회가 실패했다 ⓑ 앞 회차가 팔고 꺼졌다 — 는 오늘 첫 주문 앞의 예수금(아침 대사가 적은
//    값 · [OpeningCash])에 그 뒤 판 돈을 더하고 산 돈을 빼 견준다. 그것도 없으면 아직 안 들어온 것으로 보되, 살 것을 다 사기에 모자란 만큼까지만
//    센다. 종전엔 0 으로 세어 못 산 몫이 원장에도 알림에도 없이 그달에서 빠졌다.
//    🔵 견줄 값이 아예 없고 계획이 원래 돈보다 큰 달이면 돈이 들어왔어도 넘긴다 — 있는 돈으로만 사므로 더 사지는 않고, 사흘 뒤 «주문이
//    빠졌다»고 한 번 헛알릴 수 있다(말없이 빠지는 것보다 낫다).
// 🔴 원장에 체결을 적지 않는다 — 한도 입력은 첫 주문 앞에 한 번 모은 값이라(`LimitInputsCollector`) 배치 도중 보유만 줄면 하루 손실로 보인다.
//    적는 자리 = 배치 뒤 대사(R397).

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';

import '../decimal_rules.dart';
import 'fills.dart';
import 'order_draft.dart';
import 'order_ports.dart';

/// 매도 체결을 다시 보는 횟수 — 안전 수치(한도 · 비중)가 아니라 기다림이다(설정 지문 밖). 5초 × 6번 = 계좌마다 많아야 30초 =
/// 대사가 어긋남을 다시 볼 때 기다리는 시간(`kReconRecheckDelay`)과 같다: 지정가 매도는 대개 몇 초 안에 팔리고, 세 계좌가 다 기다려도
/// 1분 30초라 배치가 폰을 깨워 두는 시간(10분) 안에 끝난다. 그동안 안 팔린 몫은 더 기다리지 않고 다음 거래일로 넘긴다.
const int kSellWaitAttempts = 6;

/// 매도 체결을 다시 보는 간격([kSellWaitAttempts]).
const Duration kSellWaitInterval = Duration(seconds: 5);

/// 체결됐는데 예수금이 이만큼(체결 대금의 비율) 넘게 덜 늘었으면 «아직 안 들어온 돈»으로 본다 — 그 안쪽은 수수료 어림의 차이다.
/// 🆕 R478 — 견줄 예수금을 모를 때도 살 돈이 이만큼 넘게 모자라야 그렇게 본다(그 안쪽 = 값 차이로 한두 주 모자란 날 · LF10).
const double _cashLagTolerance = 0.01;

/// 매도 체결을 얼마나 기다리나.
class SellWait {
  /// [sleep] 으로 [interval] 씩 많아야 [attempts] 번 기다린다.
  const SellWait({
    required Future<void> Function(Duration) this.sleep,
    this.attempts = kSellWaitAttempts,
    this.interval = kSellWaitInterval,
  });

  /// 기다리지 않는다(한 번만 본다) — 장중에 체결이 나지 않는 브로커.
  const SellWait.none() : sleep = null, attempts = 0, interval = Duration.zero;

  /// 기다리는 법.
  final Future<void> Function(Duration)? sleep;

  /// 다시 보는 횟수 상한.
  final int attempts;

  /// 간격.
  final Duration interval;
}

/// 🆕 R478 — 계좌 별칭 → 오늘 첫 주문을 내기 앞의 예수금(D+2 · 모르는 계좌는 없다).
typedef OpeningCash = Map<String, Decimal>;

/// 매수에 쓸 예수금([cash] · null = 못 읽었다)과 안 들어온 매도 대금([owed] · 취소돼 끝내 안 들어올 몫과 들어왔는지 모르는 몫도 든다).
typedef SellMoney = ({Decimal? cash, Decimal owed});

/// 한 계좌가 오늘 낸 매도를 지켜본다.
class SellWatch {
  /// [before] = 첫 주문 앞의 오늘 체결조회(앞 회차가 냈거나 사람이 낸 매도가 들어 있다) · [cashBefore] = 매도 앞 예수금(null = 못 읽었다) ·
  /// 🆕 R478 [ownOrders] = 앱이 오늘 앞 회차에서 낸 주문의 번호 · [openingCash] = 오늘 첫 주문 앞의 예수금(null = 모른다) · [need] = 살 것을
  /// 다 사는 데 드는 돈.
  SellWatch(
    this._broker, {
    required this._today,
    required List<DailyFillRow> before,
    required double sellCostRate,
    required this._need,
    required this._ownOrders,
    this._cashBefore,
    this._openingCash,
  }) : _earlier = <DailyFillRow>[
         for (final DailyFillRow r in before)
           if (!r.isCancelRow &&
               r.side == OrderSide.sell &&
               (r.orderQty > r.cumFilledQty ||
                   _ownOrders.contains(r.brokerOrderNo)))
             r,
       ],
       _keep = oneMinus(sellCostRate),
       _spend = Decimal.one + promoteRatio(sellCostRate);

  final OrderBroker _broker;
  final TradeDate _today;
  final List<DailyFillRow> _earlier;
  final Decimal? _cashBefore, _openingCash;
  final Decimal _need;
  final Set<String> _ownOrders;
  final Decimal _keep, _spend;
  final List<({OrderIntentDraft draft, int quantity, String? orderNo})> _sent =
      <({OrderIntentDraft draft, int quantity, String? orderNo})>[];

  /// 지켜볼 매도가 없나.
  bool get isEmpty => _sent.isEmpty && _earlier.isEmpty;

  /// 이 배치가 낸 매도 — [orderNo] = null 이면 나갔는지 모른다(결과 불명).
  void sent(
    OrderIntentDraft draft, {
    required int quantity,
    required String? orderNo,
  }) => _sent.add((draft: draft, quantity: quantity, orderNo: orderNo));

  /// 다 팔려 돈이 들어올 때까지(많아야 [wait] 만큼 · 취소된 몫과 앞 회차가 이미 판 몫은 기다리지 않는다) 보고, 마지막에 읽은 예수금과 덜 들어온
  /// 돈을 돌려준다.
  Future<SellMoney> settle(SellWait wait) async {
    for (int waited = 0; ; waited++) {
      // 체결을 먼저 읽는다 — 두 조회 사이에 팔리면 «덜 들어온 돈»이 많게 잡힌다(넘기는 쪽 · 잃는 쪽이 아니다).
      final List<DailyFillRow>? rows = await _try(
        () => _broker.dailyFills(_today),
      );
      final Decimal? cash = await _try(_broker.orderableCashKrw);
      final ({Decimal coming, Decimal idle}) unpaid = _unpaid(rows, cash);
      final Future<void> Function(Duration)? sleep = wait.sleep;
      if (cash != null && unpaid.coming <= Decimal.zero ||
          waited >= wait.attempts ||
          sleep == null) {
        return (cash: cash, owed: unpaid.coming + unpaid.idle);
      }
      await sleep(wait.interval);
    }
  }

  /// 덜 들어온 돈 — `coming` = 아직 들어올 수 있다(기다릴 까닭) · `idle` = 기다리지 않는다: 매도가 취소돼 오늘은 안 들어오는 것과, 앞 회차가 이미
  /// 팔았는데 들어왔는지 모르는 것(🆕 R478).
  /// 🔴 앞 회차가 판 돈은 기다리지 않는다 — 이 배치의 한도 입력은 첫 주문 앞에 모은 값이라, 기다리는 사이 들어온 돈으로 사면 그때 돈보다 큰
  ///    주문으로 보여 거부된다(거부 = 그달에서 빠진다). 넘기면 다음 날 들어온 돈으로 산다.
  ({Decimal coming, Decimal idle}) _unpaid(
    List<DailyFillRow>? rows,
    Decimal? cash,
  ) {
    final List<DailyFillRow> sellRows = <DailyFillRow>[
      for (final DailyFillRow r in rows ?? _earlier)
        if (!r.isCancelRow && r.side == OrderSide.sell) r,
    ];
    final Map<String, DailyFillRow> sells = <String, DailyFillRow>{
      for (final DailyFillRow r in sellRows) r.brokerOrderNo: r,
    };
    // 취소된 몫 = 체결도 잔여도 아닌 수량. 🔴 취소 확인 칸은 보지 않는다 — 장중에는 0 으로 올 수 있다(R442).
    // 값을 고친(정정) 매도의 몫은 새 번호의 주문이 이어받았으니 뺀다(두 번 세지 않는다). 🔵 원주문 줄만 보면 0 아래일 수 있다(새 줄의 수량 칸이
    // 남은 몫보다 크거나 원주문의 잔여가 아직 줄지 않은 때) — 새 줄이 그만큼 더 세므로 막지 않는다(막으면 합이 커진다).
    int cancelledQty(DailyFillRow r) {
      int left = r.orderQty - r.cumFilledQty - r.remainingQty;
      for (final DailyFillRow n in sellRows) {
        if (n.originalOdno == r.odno) left -= n.orderQty;
      }
      return left;
    }

    Decimal waiting = Decimal.zero;
    Decimal cancelled = Decimal.zero;
    Decimal paid = Decimal.zero;
    for (final (:OrderIntentDraft draft, :int quantity, :String? orderNo)
        in _sent) {
      final DailyFillRow? row = orderNo == null ? null : sells.remove(orderNo);
      waiting += multiply(
        Decimal.fromInt(row?.remainingQty ?? quantity),
        draft.sizingPrice,
      );
      if (row != null) {
        cancelled += multiply(
          Decimal.fromInt(cancelledQty(row)),
          draft.sizingPrice,
        );
      }
      paid += row?.cumFilledAmount ?? Decimal.zero;
    }
    // 앞 회차 · 사람이 낸 매도 — 값은 주문 단가(시장가 = 0 은 잴 수 없다 · 바로 팔린다).
    // 🆕 R478 판 돈은 앱이 낸 매도의 것만 센다 — 사람이 손으로 판 돈은 이 달의 계획이 믿고 세운 돈이 아니다.
    Decimal paidEarlier = Decimal.zero;
    for (final DailyFillRow r in sells.values) {
      final Decimal price = r.orderPrice ?? Decimal.zero;
      waiting += multiply(Decimal.fromInt(r.remainingQty), price);
      cancelled += multiply(Decimal.fromInt(cancelledQty(r)), price);
      if (_ownOrders.contains(r.brokerOrderNo)) {
        paidEarlier += r.cumFilledAmount;
      }
    }
    Decimal coming = multiply(waiting, _keep);
    Decimal idle = multiply(cancelled, _keep);
    if (cash != null) {
      // 팔렸는데 예수금에 아직 안 보이는 돈 — 판 돈보다 많을 수는 없다(그 밖의 까닭으로 준 예수금은 세지 않는다).
      final Decimal proceeds = multiply(paid, _keep);
      final Decimal? before = _cashBefore;
      // 🆕 R478 — 매도 바로 앞 예수금으로 견줄 수 없는 몫은 오늘 처음 예수금부터 센다(그것도 모르면 살 돈의 부족분).
      final Decimal missing = (_expected(rows) ?? _need) - cash;
      final Decimal late = _late(
        before == null ? missing : before + proceeds - cash,
        proceeds,
      );
      coming += late;
      idle += _late(missing - late, multiply(paidEarlier, _keep));
    }
    return (coming: coming, idle: idle);
  }

  /// 🆕 R478 — 오늘 팔고 산 돈([rows])이 다 오갔으면 보일 예수금(null = 첫 주문 앞 예수금이나 체결을 모른다).
  Decimal? _expected(List<DailyFillRow>? rows) {
    final Decimal? opening = _openingCash;
    if (opening == null || rows == null) return null;
    Decimal out = opening;
    for (final DailyFillRow r in rows) {
      if (r.isCancelRow) continue;
      out += r.side == OrderSide.sell
          ? multiply(r.cumFilledAmount, _keep)
          : -multiply(r.cumFilledAmount, _spend);
    }
    return out;
  }

  /// 예수금에서 비는 돈 [missing] 가운데 판 돈 [proceeds] 이 덜 들어온 것으로 볼 만큼.
  static Decimal _late(Decimal missing, Decimal proceeds) {
    if (missing <= multiply(proceeds, promoteRatio(_cashLagTolerance))) {
      return Decimal.zero;
    }
    return missing < proceeds ? missing : proceeds;
  }

  static Future<T?> _try<T>(Future<T> Function() read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }
}
