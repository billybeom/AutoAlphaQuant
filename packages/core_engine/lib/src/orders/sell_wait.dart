// 매도 뒤 매수 — 같은 계좌의 매도가 팔렸는지 짧게 확인하고 «아직 안 들어온 매도 대금»을 잰다. 03 §5-4 · 04 §3-4 v2.55 ·
// 설계 13 §8 R431 OD2 · R435(01 §8 미결 578).
//
// 🔴 매수에 쓰는 돈은 늘 증권사가 말한 예수금이다. 여기서 잰 «들어올 돈»은 사는 데 쓰지 않고, 못 산 몫 가운데 매도 때문인 것을 가르는 데만
//    쓴다(그 몫만 다음 거래일로 넘어간다 — 매도와 상관없이 모자란 몫은 SPEC v2.54 LF10 그대로).
// 🔴 확인하지 못하면(조회 실패 · 행 없음 · 결과 불명) 안 팔린 것으로 본다 = 덜 산다.
// 🆕 R448(01 §8 미결 610) 취소된 매도(킬스위치 · 사람이 증권사 앱에서)도 «안 팔린 몫»이다 — 남은 수량은 0 이 되지만 그 매도를 믿고 세운
//    매수는 못 산다. 종전엔 남은 수량만 봐서 «더 들어올 돈 없음»으로 읽었고, 못 산 몫이 원장에도 알림에도 없이 그달에서 빠졌다. 더 기다린다고
//    팔리지는 않으니 기다림은 그친다.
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

/// 매수에 쓸 예수금([cash] · null = 못 읽었다)과 안 들어온 매도 대금([owed] · 취소돼 끝내 안 들어올 몫도 든다).
typedef SellMoney = ({Decimal? cash, Decimal owed});

/// 한 계좌가 오늘 낸 매도를 지켜본다.
class SellWatch {
  /// [before] = 첫 주문 앞의 오늘 체결조회(앞 회차가 냈거나 사람이 낸 매도가 들어 있다) · [cashBefore] = 매도 앞 예수금(null = 모른다).
  SellWatch(
    this._broker, {
    required this._today,
    required List<DailyFillRow> before,
    required double sellCostRate,
    this._cashBefore,
  }) : _earlier = <DailyFillRow>[
         for (final DailyFillRow r in before)
           if (!r.isCancelRow &&
               r.side == OrderSide.sell &&
               r.orderQty > r.cumFilledQty)
             r,
       ],
       _keep = oneMinus(sellCostRate);

  final OrderBroker _broker;
  final TradeDate _today;
  final List<DailyFillRow> _earlier;
  final Decimal? _cashBefore;
  final Decimal _keep;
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

  /// 다 팔려 돈이 들어올 때까지(많아야 [wait] 만큼 · 취소된 몫은 기다리지 않는다) 보고, 마지막에 읽은 예수금과 덜 들어온 돈을 돌려준다.
  Future<SellMoney> settle(SellWait wait) async {
    for (int waited = 0; ; waited++) {
      // 체결을 먼저 읽는다 — 두 조회 사이에 팔리면 «덜 들어온 돈»이 많게 잡힌다(넘기는 쪽 · 잃는 쪽이 아니다).
      final List<DailyFillRow>? rows = await _try(
        () => _broker.dailyFills(_today),
      );
      final Decimal? cash = await _try(_broker.orderableCashKrw);
      final ({Decimal coming, Decimal cancelled}) unpaid = _unpaid(rows, cash);
      final Future<void> Function(Duration)? sleep = wait.sleep;
      if (cash != null && unpaid.coming <= Decimal.zero ||
          waited >= wait.attempts ||
          sleep == null) {
        return (cash: cash, owed: unpaid.coming + unpaid.cancelled);
      }
      await sleep(wait.interval);
    }
  }

  /// 덜 들어온 돈 — `coming` = 아직 들어올 수 있다(기다릴 까닭) · `cancelled` = 매도가 취소돼 오늘은 안 들어온다.
  ({Decimal coming, Decimal cancelled}) _unpaid(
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
    for (final DailyFillRow r in sells.values) {
      final Decimal price = r.orderPrice ?? Decimal.zero;
      waiting += multiply(Decimal.fromInt(r.remainingQty), price);
      cancelled += multiply(Decimal.fromInt(cancelledQty(r)), price);
    }
    Decimal coming = multiply(waiting, _keep);
    // 팔렸는데 예수금에 아직 안 보이는 돈 — 판 돈보다 많을 수는 없다(그 밖의 까닭으로 준 예수금은 세지 않는다).
    final Decimal? before = _cashBefore;
    if (before != null && cash != null) {
      final Decimal proceeds = multiply(paid, _keep);
      final Decimal late = before + proceeds - cash;
      if (late > multiply(paid, promoteRatio(_cashLagTolerance))) {
        coming += late < proceeds ? late : proceeds;
      }
    }
    return (coming: coming, cancelled: multiply(cancelled, _keep));
  }

  static Future<T?> _try<T>(Future<T> Function() read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }
}
