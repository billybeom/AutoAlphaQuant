// 🆕 R309 — 킬스위치 실계좌 미체결 취소의 조립(01 §8 미결 239 · 설계 13 §8 R309 · SPEC 04 §3-6 v2.14 «미체결 전량 취소»).
//
// 🔴 취소하는 자리 = 실계좌(live)뿐 — 모의 내부의 가상 취소는 원장에 남지 않아 «취소 접수»가 거짓 보고가 된다(R178 Y3 · 빈 묶음 =
//    엔진이 «그대로 남습니다» 보고) · 계좌 = 코드 상수 별칭(설정을 못 읽어도 취소는 부른다) · 리스 · 실키 hold 와 무관(위험을 줄이는 쪽).
// 🔴 유량 문 · 토큰은 앱키 하나에 하나 — 브로커는 엔진과 **같은** `JobParts` 로 만든다(문을 둘 만들면 유량을 넘는다 · kis_sessions).
// 🔴 이어서(깨어남마다 · 켜져 있는 동안) — ① 아직 부르지 않은 취소만 처음 부른다(발동 때 제출 중이던 주문 · 발동 중에 죽은 앱) ② 열린
//    미체결이 남았으면 장중 체결 동기(실효 쓰기 0)로 원장을 브로커와 맞춘다 — 맞추지 않으면 취소가 끝났는데도 일 마감(15:45)까지
//    «남은 미체결 있음»이라 발동 뒤 기록이 거부되고 어긋남 P0 가 울린다. 던지지 않는다(회차를 막지 않는다).

import 'package:core_engine/core_engine.dart'
    show
        FillSyncReport,
        KillCancelReport,
        LazyAccountBroker,
        OrderBroker,
        TrustedClock,
        kP0sLiveKeyKindOfAlias,
        killSwitchActive,
        runFillSync;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeReport,
        OpsConfigRead,
        OpsConfigReady,
        SqliteKillSwitchStore,
        SqliteOrderLedger,
        currentP0sOpsConfig,
        readKillSwitchRecord;
import 'package:domain_contracts/domain_contracts.dart' show Clock, RunMode;
import 'package:trading_runtime/trading_runtime.dart'
    show JobCalendars, kstDateOf;

import 'data_job_runners.dart' show JobParts;
import 'engine_boot.dart' show EngineReady;
import 'operator_engine.dart' show CommandConsumeHook;

/// 실행 모드 → 취소 브로커(계좌 별칭 → 브로커).
typedef KillBrokersOf = Map<String, OrderBroker> Function(RunMode mode);

/// 🔴 [mode] 의 취소 브로커 — live = 실계좌 별칭마다 하나(처음 쓸 때 만든다 · 못 만들면 그 취소만 실패) · 그 밖 · 자리 없음 = 빈 묶음.
Map<String, OrderBroker> killBrokersFor(RunMode mode, JobParts parts) {
  final live = parts.liveAccountBroker;
  if (mode != RunMode.live || live == null) {
    return const <String, OrderBroker>{};
  }
  return <String, OrderBroker>{
    for (final String alias in kP0sLiveKeyKindOfAlias.keys)
      alias: LazyAccountBroker(() => live(alias)),
  };
}

/// 🔴 [of] 의 묶음 — 없거나 만들다 던지면 빈 묶음(발동의 차단 기록을 막지 않는다 · 취소는 엔진이 «취소 경로 없음»으로 보고한다).
Map<String, OrderBroker> killBrokersOrNone(KillBrokersOf? of, RunMode mode) {
  try {
    return of?.call(mode) ?? const <String, OrderBroker>{};
  } on Object {
    return const <String, OrderBroker>{};
  }
}

/// 이어서 한 번의 결과(시험 · 진단).
class KillFollowUpReport {
  /// 만든다.
  const KillFollowUpReport({
    this.cancels,
    this.cancelError,
    this.fills,
    this.fillError,
  });

  /// 새 취소 보고(달라진 것 없음 = null).
  final KillCancelReport? cancels;

  /// 취소 이어서가 던진 것.
  final Object? cancelError;

  /// 체결 동기(열린 미체결 0 · 설정 없음 = null).
  final FillSyncReport? fills;

  /// 체결 동기가 던진 것.
  final Object? fillError;
}

/// 이어서 한 번(던지지 않는다) — 자리 아님(모의 · 꺼짐) = null.
typedef KillFollowUp = Future<KillFollowUpReport?> Function(EngineReady ready);

/// 🔴 깨어남의 이어서 — 실계좌 ∧ 킬스위치 켜짐일 때만(그 밖 = 원장 읽기 한 번뿐 · 망 0).
KillFollowUp killFollowUpOf({
  required KillBrokersOf brokersOf,
  required Clock clock,
  required TrustedClock trusted,
  required JobCalendars calendars,
}) => (EngineReady ready) async {
  if (ready.runMode != RunMode.live) return null;
  final SqliteKillSwitchStore store = SqliteKillSwitchStore(
    ready.db,
    clock: clock,
    trusted: trusted,
  );
  KillCancelReport? cancels;
  Object? cancelError;
  FillSyncReport? fills;
  Object? fillError;
  final Map<String, OrderBroker> brokers;
  try {
    if (!killSwitchActive(readKillSwitchRecord(ready.db))) return null;
    brokers = brokersOf(ready.runMode);
  } on Object catch (e) {
    return KillFollowUpReport(cancelError: e);
  }
  try {
    // 🆕 R325(미결 310) — 새 보고가 취소를 끝내지 못했으면 저장이 P0 한 건(같은 깨어남의 FGS 상태가 읽는다).
    cancels = await store.continueCancels(
      brokers: brokers,
      mode: ready.runMode,
    );
  } on Object catch (e) {
    cancelError = e;
  }
  try {
    if (store.openOrderCount() > 0) {
      final OpsConfigRead r = currentP0sOpsConfig(ready.db, ready.runMode);
      if (r is OpsConfigReady) {
        final DateTime now = clock.nowUtc();
        fills = await runFillSync(
          ledger: SqliteOrderLedger(
            ready.db,
            mode: ready.runMode,
            clock: clock,
            kr: calendars.kr,
          ),
          brokers: brokers,
          tradeDate: kstDateOf(now),
          nowUtc: now,
          dayEnd: false,
          costs: r.config.fillCosts,
        );
      }
    }
  } on Object catch (e) {
    fillError = e;
  }
  return KillFollowUpReport(
    cancels: cancels,
    cancelError: cancelError,
    fills: fills,
    fillError: fillError,
  );
};

/// 회차 앞 갈고리 = 뷰어 명령 소비 → 킬스위치 이어서(같은 깨어남의 뷰어 발동도 여기서 이어진다) — 소비가 던져도 이어서는 돌고, 던진 것은
/// 그대로 낸다(그 깨어남의 주문 잡 막기 = 엔진 R274 A5).
CommandConsumeHook withKillFollowUp(
  CommandConsumeHook? commands,
  KillFollowUp followUp,
) => (EngineReady ready) async {
  final CommandConsumeReport? report;
  try {
    report = await commands?.call(ready);
  } finally {
    await followUp(ready);
  }
  return report;
};
