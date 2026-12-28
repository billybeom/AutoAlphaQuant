// 킬스위치 발동 순서기(SPEC v2.40 04 §3-6 · v2.14 · 설계 13 §8 R56 K6).
//
// 🔴 순서 = ① 차단 기록 먼저 ② 미체결 취소 시도 ③ 건별 보고 — ②③ 이 실패해도 ① 은 그대로다(fail-closed).
// 🔴 취소 = 오늘의 `SUBMITTED` · `PARTIAL` 중 잔량 > 0 ∧ 주문번호 있음 · `UNKNOWN` 은 취소하지 않는다(결과 불명에 새 호출 금지 — NR-2).
// 🔴 재시도 0 · 결과 불명 = «불명»으로 보고 · 보고에 금액을 싣지 않는다.
// 🆕 R309(01 §8 미결 239) — 같은 발동 안에서 이미 부른 취소는 다시 부르지 않는다(접수 · 불명 = 늘 · 실패 = 사람이 다시 누를 때만 다시) ·
//    그때 «제출 중» · 결과 불명이던 주문이 뒤에 접수되면 그것만 처음 취소한다([continueKillCancels] · 깨어남이 부른다).
// 🆕 미결 622(설계 13 §8 R451) — 증권사가 «이미 끝난 주문»이라고 답한 것([kOrderAlreadyDone])은 실패가 아니라 «미체결이 아니었음»이다: 장부의
//    잔량이 0 인 주문과 똑같이 보고에 싣지 않는다(거짓 P0 0). 적지 않으니 장부가 아직 열려 있으면 다음 깨어남이 다시 묻는다(조회뿐).

import 'dart:convert';

import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, RunMode;

import '../orders/order_ports.dart'
    show
        BrokerAccepted,
        BrokerRejected,
        IntentStatus,
        OrderBroker,
        OrderOutcomeUnknown;
import 'kill_switch.dart';

/// 🆕 미결 622 — `OrderBroker.cancel` 의 거절 코드: 증권사 조회에서 남은 수량이 0 이라(다 체결 · 이미 취소 · 거절) 취소를 보내지 않았다.
const String kOrderAlreadyDone = 'ORDER_ALREADY_DONE';

/// 취소 후보 — 오늘의 의도 한 건과 브로커 원주문 잔량.
class KillCancelCandidate {
  /// 후보를 만든다.
  const KillCancelCandidate({
    required this.intentId,
    required this.account,
    required this.symbol,
    required this.status,
    required this.brokerOrderNo,
    required this.remainingQty,
  });

  /// 의도 id.
  final String intentId;

  /// 계좌 별칭.
  final String account;

  /// 종목.
  final String symbol;

  /// 의도 상태.
  final IntentStatus status;

  /// 브로커 주문번호(`{주문일}:{ODNO}` · 없으면 null).
  final String? brokerOrderNo;

  /// 원주문 잔량.
  final int remainingQty;
}

/// 건별 결과.
enum KillCancelOutcome {
  /// 취소 접수.
  cancelled('CANCELLED'),

  /// 분명한 거절 · 브로커 없음 · 오류.
  failed('FAILED'),

  /// 취소 결과 불명.
  unknown('UNKNOWN'),

  /// 의도가 `UNKNOWN` 이라 취소하지 않았다(보고만).
  notCancelledUnknownIntent('NOT_CANCELLED_UNKNOWN_INTENT'),

  /// 제출 중(`RESERVED` · `SUBMITTING`) — 브로커에 닿지 않았거나 닿는 중(보고만).
  inFlight('IN_FLIGHT');

  const KillCancelOutcome(this.wire);

  /// 기록 글자.
  final String wire;
}

/// 건별 보고 한 줄(금액 0).
class KillCancelItem {
  /// 줄을 만든다.
  const KillCancelItem(this.intentId, this.symbol, this.outcome, {this.code});

  /// 의도 id.
  final String intentId;

  /// 종목.
  final String symbol;

  /// 결과.
  final KillCancelOutcome outcome;

  /// 브로커 코드 · 사유(있으면).
  final String? code;
}

/// 취소 보고.
class KillCancelReport {
  /// 보고를 만든다.
  const KillCancelReport(this.items, {this.candidatesError});

  /// 건별.
  final List<KillCancelItem> items;

  /// 후보를 못 읽었으면 그 사유(그래도 차단은 유지).
  final String? candidatesError;

  /// 그 결과의 건수.
  int count(KillCancelOutcome o) =>
      items.where((KillCancelItem i) => i.outcome == o).length;

  /// 🔴 전부 깨끗한가(실패 · 불명 · 보고만 · 읽기 실패 0).
  bool get clean =>
      candidatesError == null &&
      items.every(
        (KillCancelItem i) => i.outcome == KillCancelOutcome.cancelled,
      );

  /// `kill_switch_event.summary` JSON(금액 0).
  String summaryJson() => jsonEncode(<String, Object?>{
    if (candidatesError != null) 'candidates_error': candidatesError,
    'items': <Object?>[
      for (final KillCancelItem i in items)
        <String, Object?>{
          'intent_id': i.intentId,
          'symbol': i.symbol,
          'outcome': i.outcome.wire,
          if (i.code != null) 'code': i.code,
        },
    ],
  });
}

/// 🆕 R325(01 §8 미결 310 · 계약 v1.49 · SPEC 04 §3-6 ⑤) — 취소 보고 → 낼 경보 코드.
///
/// 실계좌([RunMode.live])에서 취소를 끝내지 못한 주문이 있으면 `KILL_SWITCH_CANCEL_INCOMPLETE` 한 건: 실패(거절 · 브로커 없음 · 오류) ·
/// 결과 불명 · 의도 불명이라 취소하지 않음 · 후보를 못 읽음. 🔴 0 = 보고 없음 · 다 접수 · 제출 중뿐(이어서가 접수된 뒤 처음 부른다) ·
/// 모의(취소 경로가 없어 늘 «그대로 남습니다» — 할 일이 다르다 · R178 Y3) · 접수 성공은 알리지 않는다(건별 결과 = `M5-1` — 경보 피로).
Set<String> killCancelAlertCodes(
  KillCancelReport? report, {
  required RunMode mode,
}) {
  if (mode != RunMode.live || report == null) return const <String>{};
  final bool incomplete =
      report.candidatesError != null ||
      report.items.any(
        (KillCancelItem i) => switch (i.outcome) {
          KillCancelOutcome.failed ||
          KillCancelOutcome.unknown ||
          KillCancelOutcome.notCancelledUnknownIntent => true,
          KillCancelOutcome.cancelled || KillCancelOutcome.inFlight => false,
        },
      );
  return incomplete
      ? const <String>{AlertCodes.killSwitchCancelIncomplete}
      : const <String>{};
}

/// 후보 → (취소할 것 · 보고만 할 것)(K6).
(List<KillCancelCandidate>, List<KillCancelItem>) planKillCancels(
  List<KillCancelCandidate> candidates,
) {
  final List<KillCancelCandidate> cancel = <KillCancelCandidate>[];
  final List<KillCancelItem> reportOnly = <KillCancelItem>[];
  for (final KillCancelCandidate c in candidates) {
    switch (c.status) {
      case IntentStatus.submitted || IntentStatus.partial:
        if (c.remainingQty > 0 && c.brokerOrderNo != null) cancel.add(c);
      case IntentStatus.unknown:
        reportOnly.add(
          KillCancelItem(
            c.intentId,
            c.symbol,
            KillCancelOutcome.notCancelledUnknownIntent,
          ),
        );
      case IntentStatus.reserved || IntentStatus.submitting:
        reportOnly.add(
          KillCancelItem(c.intentId, c.symbol, KillCancelOutcome.inFlight),
        );
      case _:
        break;
    }
  }
  return (cancel, reportOnly);
}

/// 킬스위치 저장 포트(구현 = data_sync E13b).
abstract interface class KillSwitchStore {
  /// 지금 행.
  Future<KillSwitchRecord> read();

  /// 발동 기록 — 🔴 이미 활성이면 첫 발동 시각을 유지한다(멱등) · 돌려줌 = 기록 뒤 행.
  Future<KillSwitchRecord> activate({
    required DateTime atUtc,
    required String channel,
    String? deviceLabel,
  });

  /// 취소 보고 기록(`kill_switch_event` CANCEL_REPORT).
  Future<void> recordCancelReport(KillCancelReport report, DateTime atUtc);
}

/// 발동 결과.
class KillActivationResult {
  /// 결과를 만든다.
  const KillActivationResult({
    required this.record,
    required this.report,
    required this.reportRecorded,
  });

  /// 기록 뒤 행(🔴 활성).
  final KillSwitchRecord record;

  /// 취소 보고.
  final KillCancelReport report;

  /// 보고를 저장했나(못 했어도 차단은 유지).
  final bool reportRecorded;
}

/// 🆕 R309 — 취소 시도 한 판의 결과 — 보고 · 저장했나(못 했어도 차단은 유지).
typedef KillCancelPass = ({KillCancelReport report, bool recorded});

/// 🆕 R309 — 취소 시도의 차례(구현 = data_sync — 같은 원장의 취소 시도가 겹치지 않게 한 줄로). 🔴 차단 기록은 차례를 기다리지 않는다.
typedef KillCancelTurn = Future<KillCancelPass> Function(
  Future<KillCancelPass> Function() pass,
);

/// 🆕 R309 — 취소 한 판 — [previous] = 이번 발동의 마지막 보고(없으면 null).
///
/// 🔴 접수 · 불명으로 보고한 의도는 다시 부르지 않고 그 결과를 그대로 싣는다(결과 불명에 새 호출 금지 — NR-2) · 실패로 보고한 의도는
/// [retryFailed](사람이 다시 누름)일 때만, 아직 열려 있으면 다시 부른다 · 그 밖(그때 제출 중 · 의도 불명 · 보고에 없던 것) = 처음 시도.
Future<KillCancelReport> runKillCancels({
  required List<KillCancelCandidate> candidates,
  required Map<String, OrderBroker> brokers,
  required KillCancelReport? previous,
  required bool retryFailed,
}) async {
  final (List<KillCancelCandidate> toCancel, List<KillCancelItem> reportOnly) =
      planKillCancels(candidates);
  final Set<String> open = <String>{
    for (final KillCancelCandidate c in toCancel) c.intentId,
  };
  final Map<String, KillCancelItem> kept = <String, KillCancelItem>{
    for (final KillCancelItem i in previous?.items ?? const <KillCancelItem>[])
      if (switch (i.outcome) {
        KillCancelOutcome.cancelled || KillCancelOutcome.unknown => true,
        KillCancelOutcome.failed => !retryFailed || !open.contains(i.intentId),
        KillCancelOutcome.notCancelledUnknownIntent ||
        KillCancelOutcome.inFlight => false,
      })
        i.intentId: i,
  };
  final List<KillCancelItem> tried = <KillCancelItem>[
    for (final KillCancelCandidate c in toCancel)
      if (!kept.containsKey(c.intentId)) ?await _cancelOne(c, brokers),
  ];
  return KillCancelReport(<KillCancelItem>[
    ...kept.values,
    ...tried,
    for (final KillCancelItem i in reportOnly)
      if (!kept.containsKey(i.intentId)) i,
  ]);
}

/// 취소 한 건 — null = 이미 끝난 주문([kOrderAlreadyDone])이라 취소할 것이 없었다.
Future<KillCancelItem?> _cancelOne(
  KillCancelCandidate c,
  Map<String, OrderBroker> brokers,
) async {
  final OrderBroker? b = brokers[c.account];
  if (b == null) {
    return KillCancelItem(
      c.intentId,
      c.symbol,
      KillCancelOutcome.failed,
      code: 'NO_BROKER',
    );
  }
  try {
    return switch (await b.cancel(c.brokerOrderNo!)) {
      BrokerAccepted() => KillCancelItem(
        c.intentId,
        c.symbol,
        KillCancelOutcome.cancelled,
      ),
      BrokerRejected(code: kOrderAlreadyDone) => null,
      BrokerRejected(:final String code) => KillCancelItem(
        c.intentId,
        c.symbol,
        KillCancelOutcome.failed,
        code: code,
      ),
    };
  } on OrderOutcomeUnknown {
    return KillCancelItem(c.intentId, c.symbol, KillCancelOutcome.unknown);
  } on Object catch (e) {
    return KillCancelItem(
      c.intentId,
      c.symbol,
      KillCancelOutcome.failed,
      code: e.runtimeType.toString(),
    );
  }
}

/// 발동(K6) — ① 차단 기록 ② 취소 시도 ③ 보고. [brokers] = 계좌 별칭 → 브로커.
///
/// 🆕 R309 — [onBlocked] = 차단 기록 직후(취소 앞) 한 번 · [inTurn] = ②③ 의 차례(없으면 바로) · [previous] = 이번 발동의 마지막 보고
/// (차례를 얻은 뒤에 읽는다 — 다시 누름 · 다른 경로가 이미 취소한 것을 다시 부르지 않게).
Future<KillActivationResult> activateKillSwitch({
  required KillSwitchStore store,
  required Map<String, OrderBroker> brokers,
  required Future<List<KillCancelCandidate>> Function() candidates,
  required DateTime nowUtc,
  required String channel,
  String? deviceLabel,
  KillCancelReport? Function()? previous,
  KillCancelTurn? inTurn,
  void Function()? onBlocked,
}) async {
  // ① 🔴 차단이 먼저 — 여기서 실패하면 발동이 안 된 것이니 던진다(부르는 쪽이 다시 누른다).
  final KillSwitchRecord record = await store.activate(
    atUtc: nowUtc,
    channel: channel,
    deviceLabel: deviceLabel,
  );
  try {
    onBlocked?.call();
  } on Object {
    // 알림 쪽 실패는 취소를 막지 않는다.
  }
  // ②③ 취소 시도 · 보고 — 실패는 보고로만.
  Future<KillCancelPass> pass() async {
    KillCancelReport? last;
    try {
      last = previous?.call();
    } on Object {
      // 앞 보고를 못 읽음 = 없던 것으로 본다 — 🔴 취소 시도를 막지 않는다(이미 취소된 주문을 또 부르면 브로커가 거절할 뿐이다).
    }
    KillCancelReport report;
    try {
      report = await runKillCancels(
        candidates: await candidates(),
        brokers: brokers,
        previous: last,
        retryFailed: true,
      );
    } on Object catch (e) {
      // 🔴 후보를 못 읽어도 앞 판에서 이미 부른 취소는 잊지 않는다(다음 판이 다시 부르지 않게).
      report = KillCancelReport(
        last?.items ?? const <KillCancelItem>[],
        candidatesError: e.runtimeType.toString(),
      );
    }
    return (report: report, recorded: await _record(store, report, nowUtc));
  }

  final KillCancelPass p = await (inTurn == null ? pass() : inTurn(pass));
  return KillActivationResult(
    record: record,
    report: p.report,
    reportRecorded: p.recorded,
  );
}

/// 🆕 R309 — 발동 뒤 이어서(깨어남마다 · 켜져 있는 동안) — 아직 부르지 않은 취소만 처음 부른다(그때 제출 중 · 결과 불명이던 주문 ·
/// 발동 중에 앱이 죽어 취소까지 못 간 주문) · 🔴 다시 부름 0(실패도) · 달라진 것이 없으면 기록 0 · 돌려줌 = 새 보고(없으면 null).
Future<KillCancelReport?> continueKillCancels({
  required KillSwitchStore store,
  required Map<String, OrderBroker> brokers,
  required List<KillCancelCandidate> candidates,
  required KillCancelReport? previous,
  required DateTime nowUtc,
}) async {
  final KillCancelReport r = await runKillCancels(
    candidates: candidates,
    brokers: brokers,
    previous: previous,
    retryFailed: false,
  );
  if (previous != null && previous.summaryJson() == r.summaryJson()) {
    return null;
  }
  await store.recordCancelReport(r, nowUtc);
  return r;
}

Future<bool> _record(KillSwitchStore s, KillCancelReport r, DateTime at) async {
  try {
    await s.recordCancelReport(r, at);
    return true;
  } on Object {
    return false;
  }
}
