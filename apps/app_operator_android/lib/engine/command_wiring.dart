// 🆕 E11m-a — 회차 앞 명령 소비 조립(설계 13 §8 R274 · R272 Y5 · Y6 · 01 §10-8 · 01 §8 미결 244 ⓒ).
//
// 🔴 소비 자리 = 원격 리스를 끼우는 모드(live · simBroker — `leaseRemoteApplies`)이고 원격 원천 · 당김 · ack 포트가 다 있을 때만 ·
//    모의 내부(simInternal) = 원격 리스 0 → 소비 0(뷰어 = `command_status` 가 리스 만료를 보고 NO_OPERATOR) · 막음 0.
// 🔴 원장 = 기동 판정이 고른 지금 모드의 원장(파일 경계 — 다른 모드 명령 = 그 원장에 쓰지 않고 거부 ack).
// 🔴 리스 세대 = 그 원장 `sync_state` SUPABASE 행(op_push 미러와 같은 값) · 리스 확인 = 주문 잡과 같은 판정(`operatorLeaseGate`).
// 🔴 킬스위치 미체결 취소 경로 = 폰 버튼과 같은 값(🆕 R309 실계좌 = 계좌 브로커 · 그 밖 = 비움 — `killBrokersFor`) — 소비기가 따로 짓지 않는다.
// 🆕 R362(01 §8 미결 248 ⓑ) — ack 보내기의 사람이 볼 실패(`command_ack` 은 `op_push` 표 — 행 틀림 · 표 모름 · 응답 꼴 · 시크릿 차단) =
//    K344 P1(미결 243 ⓒ · 244 ⓓ 와 같은 결 · 낸 곳 `shared_push` 공용 · 한국 날 · 코드마다 한 건 → 2분 당김에도 하루 한 번) ·
//    다음에 다시(망 · 서버 · 로그인 · 리스) = 알림 0(경보 피로) · 🔴 적기가 던져도 소비 결과 · 주문 잡 판정은 그대로.
// 🆕 R366(01 §8 미결 433 · 계약 v1.53 · 01 §61) — 당김 구조 실패 · 처리기 던짐 = 조치가 다른 알림 둘(낸 곳 `command_consume` · 코드 ·
//    한국 날 하나): 리스를 쥐었는데 명령 표를 **사람이 손봐야 풀리는** 까닭으로 못 읽음(연결 칸 · 로그인 · 401/403 · 함수 없음 · 응답 꼴)
//    = `VIEWER_COMMAND_PULL_BLOCKED`(P1 · 연결 관리) · 망 · 서버 오류 = 0(일시 — 막힌 주문은 주문 잡 실패 기록 · 바깥 감시 핑이 드러낸다) ·
//    받은 명령 처리기가 던짐 = `VIEWER_COMMAND_HANDLER_FAILED`(P2 · 일지에서 직접 · 다음 당김에 다시) · 🔴 적기가 던져도 결과 · 판정 그대로.
// 🆕 R458(01 §8 미결 643 · 644 ⓑ) — 리스를 두 번 물어도 모르면 그 깨어남의 주문 잡이 «실패»로 끝난다(의도 행 0 → 09:30 · 10:30 에 다시).
//    🔴 발주 상한(15:00) 앞에서만 — 그 뒤에 남은 주문 잡은 마감 확인뿐이라 막으면 체결이 안 적히고 저녁 평가까지 선다.
// 🆕 R458(01 §8 미결 644 ⓐ · 계약 v1.66 · 01 §74) — 리스 까닭이 사람 몫이면 말한다(낸 곳 `command_consume` · 코드 · 한국 날 하나):
//    서버가 거부(다른 기기가 쥠 · 자격 없음 · 세대 다름 · 이 원장 봉인) = `OPERATOR_LEASE_REFUSED`(P1 · 기기 화면) ·
//    모르는 까닭이 연결 칸 · 로그인 · 키 거절 = 할 일이 같은 `VIEWER_COMMAND_PULL_BLOCKED` · 망 · 서버 오류 · 과속 = 0(일시).

// 🆕 R484(01 §8 미결 693 ⓑ) — 같은 보고로 «모든 주문이 막힌 까닭»을 화면에 넘긴다([orderStopAfter] · 말일 뿐 — 막는 판정 0줄):
//    알림을 내는 까닭과 같은 가름이라, 일시(망 · 서버 · 과속)에는 홈도 말하지 않는다.

import 'package:core_engine/core_engine.dart'
    show LeaseGate, LeaseVerdict, OrderStop, TrustedClock;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeJob,
        CommandConsumeReport,
        CommandConsumeStop,
        CommandOpenFailure,
        CommandOpenReader,
        OpsPusher,
        OpsTablePush,
        SqliteAlertSink,
        SqliteLeaseGate,
        kSharedPushAlertSource,
        sharedPushAlertCodes;
import 'package:domain_contracts/domain_contracts.dart' show AlertCodes, Clock;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show JobCalendars, kKrOrderCutoffKst, kstTimeOfDay;

import 'engine_boot.dart' show EngineReady;
import 'kill_cancel.dart' show KillBrokersOf, killBrokersOrNone;
import 'lease_wiring.dart'
    show LeaseRemoteOf, leaseNeedsHand, leaseRemoteApplies, operatorLeaseGate;
import 'operator_engine.dart' show CommandConsumeHook;

/// 🆕 회차 앞 명령 소비 한 번 — 포트 · 원천 하나라도 없으면 null(조립 밖 · 시험 = 소비 0) · 🆕 R309 [killBrokersOf] = 뷰어 발동의 취소 브로커 ·
/// 🆕 R484 [onReport] = 보고를 화면에 넘기는 자리(던져도 소비 결과 · 판정은 그대로).
CommandConsumeHook? commandConsumeHookOf({
  required CommandOpenReader? reader,
  required OpsPusher? pusher,
  required LeaseRemoteOf? leaseRemote,
  required String? deviceId,
  required TrustedClock trusted,
  required Clock clock,
  required JobCalendars calendars,
  KillBrokersOf? killBrokersOf,
  void Function(CommandConsumeReport report, {required bool needsHand})?
  onReport,
}) {
  if (reader == null || pusher == null || leaseRemote == null) return null;
  return (EngineReady ready) async {
    if (!leaseRemoteApplies(ready.runMode)) return null;
    // 🆕 R458 — 마지막으로 물은 원격 원천(까닭을 읽는다 · 봉인이라 묻지 않았으면 null).
    LeaseGate? asked;
    final int epoch = SqliteLeaseGate(
      ready.db,
      mode: ready.runMode,
      clock: clock,
    ).epoch();
    final CommandConsumeReport r =
        await CommandConsumeJob(
          ready.db,
          clock: clock,
          trusted: trusted,
          kr: calendars.kr,
          reader: reader,
          pusher: pusher,
          killSwitchBrokers: killBrokersOrNone(killBrokersOf, ready.runMode),
        ).run(
          deviceId: deviceId,
          epoch: epoch,
          runMode: ready.runMode,
          lease: () async {
            asked = null;
            try {
              return await operatorLeaseGate(
                ready.db,
                mode: ready.runMode,
                clock: clock,
                remote: (Database db) => asked = leaseRemote(db),
              ).check();
            } on Object {
              return LeaseVerdict.unknown;
            }
          },
          ordersAhead: kstTimeOfDay(clock.nowUtc()) < kKrOrderCutoffKst,
        );
    final bool needsHand = leaseNeedsHand(asked);
    try {
      onReport?.call(r, needsHand: needsHand);
    } on Object {
      // 화면에 못 넘긴 것뿐이다(다음 확인이 다시).
    }
    await commandConsumeAlerts(
      ready.db,
      clock: clock,
      report: r,
      needsHand: needsHand,
    );
    return r;
  };
}

/// 🆕 R366(433) — 명령 소비 알림의 낸 곳(낸 곳 · 코드 · 한국 날 하나 — 2분 당김에도 하루 한 번).
const String kCommandConsumeAlertSource = 'command_consume';

/// 🆕 R366(433) — 사람이 손봐야 풀리는 당김 실패(망 · 서버 오류 = 일시 → 알림 0).
const Set<CommandOpenFailure> kCommandPullBlockingFailures =
    <CommandOpenFailure>{
      CommandOpenFailure.config,
      CommandOpenFailure.notSignedIn,
      CommandOpenFailure.unauthorized,
      CommandOpenFailure.badResponse,
    };

/// 🆕 R366(433) — 이 보고가 낼 명령 소비 알림 코드(없음 = 빈 집합 · K344 ack = [commandConsumeAlerts] 가 따로) ·
/// 🆕 R458(644 ⓐ) [needsHand] = 리스를 모르는 까닭이 사람 몫인가([leaseNeedsHand]).
Set<String> commandConsumeAlertCodes(
  CommandConsumeReport report, {
  bool needsHand = false,
}) => <String>{
  if ((report.stop == CommandConsumeStop.pullFailed &&
          kCommandPullBlockingFailures.contains(report.pullFailure)) ||
      (report.stop == CommandConsumeStop.leaseUnknown && needsHand))
    AlertCodes.viewerCommandPullBlocked,
  if (report.stop == CommandConsumeStop.leaseNotHeld)
    AlertCodes.operatorLeaseRefused,
  if (report.localFailed > 0) AlertCodes.viewerCommandHandlerFailed,
};

/// 🆕 R484(693 ⓑ) — 이 확인 뒤 «사람이 풀 때까지 모든 회차가 막히는» 까닭(없음 = null) · [before] = 앞 확인이 남긴 것.
///
/// 🔴 알림([commandConsumeAlertCodes])과 같은 가름 — 일시(망 · 서버 오류 · 과속)는 새로 말하지도, 앞의 말을 걷지도 않는다. 다만 리스를
/// 쥐었다는 답까지 받았으면(당김만 실패) 앞의 «권한 없음»은 걷는다.
OrderStop? orderStopAfter(
  CommandConsumeReport report, {
  required bool needsHand,
  required OrderStop? before,
}) {
  if (commandConsumeAlertCodes(
    report,
    needsHand: needsHand,
  ).contains(AlertCodes.viewerCommandPullBlocked)) {
    return OrderStop.connectionBroken;
  }
  return switch (report.stop) {
    null || CommandConsumeStop.noDevice || CommandConsumeStop.noEpoch => null,
    CommandConsumeStop.leaseNotHeld => OrderStop.leaseRefused,
    CommandConsumeStop.leaseUnknown => before,
    CommandConsumeStop.pullFailed =>
      before == OrderStop.leaseRefused ? null : before,
  };
}

/// 🆕 R362(248 ⓑ) — ack 보내기의 사람이 볼 실패 → K344 P1 · 🆕 R366(433) 당김 구조 실패 · 처리기 던짐 → 명령 소비 알림을 그 원장에
/// 적는다(🆕 R458 [needsHand] = 리스 까닭이 사람 몫 · 없음 · 다음에 다시 = 0 · 낸 곳마다 따로 적어 하나가 던져도 다른 쪽은 남는다 · 던지지 않는다).
Future<void> commandConsumeAlerts(
  Database db, {
  required Clock clock,
  required CommandConsumeReport report,
  bool needsHand = false,
}) async {
  final OpsTablePush? acks = report.acks;
  final Set<String> shared = acks == null
      ? const <String>{}
      : sharedPushAlertCodes(ops: <OpsTablePush>[acks]);
  final Set<String> own = commandConsumeAlertCodes(
    report,
    needsHand: needsHand,
  );
  if (shared.isEmpty && own.isEmpty) return;
  final SqliteAlertSink sink = SqliteAlertSink(db, clock: clock);
  if (shared.isNotEmpty) {
    try {
      await sink.emit(kSharedPushAlertSource, shared);
    } on Object {
      // 알림을 못 적은 것뿐이다(다음 당김이 다시 — 같은 날이면 한 건).
    }
  }
  if (own.isNotEmpty) {
    try {
      await sink.emit(kCommandConsumeAlertSource, own);
    } on Object {
      // 위와 같다.
    }
  }
}
