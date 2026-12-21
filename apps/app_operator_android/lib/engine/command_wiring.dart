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
//    당김 실패 · 처리기 던짐 = 알림 0(이 판) — 당김 실패가 주문을 막으면 주문 잡 실패 기록 · 바깥 감시 핑이 곧 드러낸다 · 조치가 다른
//    글(«주문을 미뤘습니다» · «폰에서 직접») = 새 경보 코드 → 계약 1.53 후보(01 §8 미결 433).

import 'package:core_engine/core_engine.dart' show LeaseVerdict, TrustedClock;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeJob,
        CommandConsumeReport,
        CommandOpenReader,
        OpsPusher,
        OpsTablePush,
        SqliteAlertSink,
        SqliteLeaseGate,
        kSharedPushAlertSource,
        sharedPushAlertCodes;
import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart' show JobCalendars;

import 'engine_boot.dart' show EngineReady;
import 'kill_cancel.dart' show KillBrokersOf, killBrokersOrNone;
import 'lease_wiring.dart'
    show LeaseRemoteOf, leaseRemoteApplies, operatorLeaseGate;
import 'operator_engine.dart' show CommandConsumeHook;

/// 🆕 회차 앞 명령 소비 한 번 — 포트 · 원천 하나라도 없으면 null(조립 밖 · 시험 = 소비 0) · 🆕 R309 [killBrokersOf] = 뷰어 발동의 취소 브로커.
CommandConsumeHook? commandConsumeHookOf({
  required CommandOpenReader? reader,
  required OpsPusher? pusher,
  required LeaseRemoteOf? leaseRemote,
  required String? deviceId,
  required TrustedClock trusted,
  required Clock clock,
  required JobCalendars calendars,
  KillBrokersOf? killBrokersOf,
}) {
  if (reader == null || pusher == null || leaseRemote == null) return null;
  return (EngineReady ready) async {
    if (!leaseRemoteApplies(ready.runMode)) return null;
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
            try {
              return await operatorLeaseGate(
                ready.db,
                mode: ready.runMode,
                clock: clock,
                remote: leaseRemote,
              ).check();
            } on Object {
              return LeaseVerdict.unknown;
            }
          },
        );
    await commandAckAlerts(ready.db, clock: clock, report: r);
    return r;
  };
}

/// 🆕 R362(248 ⓑ) — ack 보내기의 사람이 볼 실패 → K344 P1 을 그 원장에 적는다(없음 · 다음에 다시 = 0 · 던지지 않는다).
Future<void> commandAckAlerts(
  Database db, {
  required Clock clock,
  required CommandConsumeReport report,
}) async {
  final OpsTablePush? acks = report.acks;
  if (acks == null) return;
  final Set<String> codes = sharedPushAlertCodes(ops: <OpsTablePush>[acks]);
  if (codes.isEmpty) return;
  try {
    await SqliteAlertSink(db, clock: clock).emit(kSharedPushAlertSource, codes);
  } on Object {
    // 알림을 못 적은 것뿐이다(다음 당김이 다시 — 같은 날이면 한 건).
  }
}
