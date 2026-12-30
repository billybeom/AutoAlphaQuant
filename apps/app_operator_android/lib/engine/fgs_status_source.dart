// FGS 상태 원천(E11p3c-4 · 설계 13 §8 R102 · R94 · 앱 04 §5-6 `F-01`) — 깨어남이 끝날 때 상시 알림에 띄울 상태.
//
// 🔴 레벨 · 문구를 새로 짓지 않는다 — 재료는 엔진 읽기 모델 그대로(안전 상태 `SqliteSafetyRepository` · 알림 인박스 ·
//    마지막 브로커 대사 · 다음 리밸런싱) → `fgsStatusOf`(R94).
// 🔴 기동 거부 = BLOCKED · 문구 = 엔진 거부 코드 그대로(`SAF-405` 등) — 앞 깨어남의 «정상»이 남지 않게. 사람이 읽는 거부
//    문장은 엔진 몫(코어 글자 표 · 여기서 짓지 않는다).
// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못함 = BLOCKED · 문구 = 🆕 R314 종류별 계약 글자(«모드 모름» · 할 일 · «앱 데이터를 지우지
//    마세요» · 까닭 코드) — 앞 깨어남(또는 앞 프로세스가 Kotlin 에 남긴) «정상»이 남지 않게. 🔴 X1 안내 문장 · 링크는 쓰지 않는다
//    (판이 다른 파일까지 «비상 복원» 으로 보내지 않게 — 복원 글자는 계약이 실계좌 ∧ 손상에만 고른다).
// 🔴 온보딩 미완 = 띄우지 않는다(아직 아무것도 돌지 않았다 · Kotlin 이 앱 이름만 띄운다 · E11p2).
// 🔵 신뢰 시각 = 🆕 E11k-a(R197) 엔진과 같은 것(`BootInputs.trusted`) — 연결 전 · 못 잼 = 모름(해제 진행 게이지가 «모름» ·
//    지어내지 않는다).
// 🆕 리뷰 3차 H1-4(설계 13 §8 R261) — 안전 상태 = 화면(`OperatorSafetyRepository`)과 같은 재료: 기동 hold(`EngineReady.holds` ·
//    `LIVE_AWAITING_KEYS`) + 이 기기 id 의 표시 hold(`MIGRATION_IN_PROGRESS`) → FGS 도 hold 를 본다(H-01 배너와 엇갈리지 않게).
// 🆕 미결 294 ⓐ(설계 13 §8 R369) — 깨어남이 원장 열기 밖의 까닭으로 끝까지 가지 못함 = «마지막 상태를 새로 쓰지 못했습니다»(ACT) — 앞
//    문구(«정상»이든 풀린 거부든)가 지금 상태인 것처럼 남지 않게. 🔴 까닭 · 대사 0(이번 깨어남이 확인하지 못했다).

import 'package:core_engine/core_engine.dart' show TrustedClock, alertInboxOf;
import 'package:data_sync/data_sync.dart'
    show SqliteSafetyRepository, lastBrokerReconUtc, storedAlerts;
import 'package:domain_contracts/domain_contracts.dart'
    show AlertItem, AlertLevel, Clock, OperatingMode, RunMode, UiLevel;
import 'package:trading_runtime/trading_runtime.dart'
    show
        FgsFacts,
        FgsNotice,
        FgsStatus,
        JobCalendars,
        buildFgsLedgerRefusedNotice,
        buildFgsWakeStaleNotice,
        fgsStatusOf,
        kstDateOf,
        sessionsUntilNextRebalance;

import 'engine_boot.dart' show EngineReady, EngineRejected;
import 'ledger_files.dart' show LedgerOpenRefused;

/// 신뢰 시각 «모름»(E11k 전).
class UnknownTrustedClock implements TrustedClock {
  /// 만든다.
  const UnknownTrustedClock();

  @override
  DateTime? trustedNowUtc() => null;
}

/// 🔴 **열린**(수신 확인 전) P0 전부 — 🆕 R476 하나라도 새로 생기면 상시 알림이 울린다.
List<AlertItem> openP0sOf(Iterable<AlertItem> inbox) => <AlertItem>[
  for (final AlertItem a in inbox)
    if (a.level == AlertLevel.p0 && !(a.ack?.acked ?? false)) a,
];

/// 🔴 가장 이른 **열린**(수신 확인 전) P0 — 없으면 null.
AlertItem? earliestOpenP0(Iterable<AlertItem> inbox) {
  AlertItem? best;
  for (final AlertItem a in openP0sOf(inbox)) {
    final AlertItem? b = best;
    if (b == null ||
        a.raisedAt.isBefore(b.raisedAt) ||
        (a.raisedAt == b.raisedAt && a.alertId.compareTo(b.alertId) < 0)) {
      best = a;
    }
  }
  return best;
}

/// 🔴 준비된 원장의 FGS 상태(R94 재료 그대로) · 🆕 [trusted] = 엔진 신뢰 시각(R197 · 기본 = 모름) · 🆕 R261 [deviceId] = 이 기기 id
/// (표시 hold · 없음 = 그 hold 0).
FgsStatus fgsStatusForReady(
  EngineReady ready, {
  required JobCalendars calendars,
  required Clock clock,
  TrustedClock trusted = const UnknownTrustedClock(),
  String? deviceId,
}) {
  final DateTime now = clock.nowUtc();
  final List<AlertItem> open = openP0sOf(
    alertInboxOf(
      rows: storedAlerts(ready.db),
      nowUtc: now.toUtc(),
      min: AlertLevel.p0,
    ),
  );
  return fgsStatusOf(
    FgsFacts(
      runMode: ready.runMode,
      operatingMode: ready.operatingMode,
      safety: SqliteSafetyRepository(
        ready.db,
        mode: ready.runMode,
        clock: clock,
        trusted: trusted,
        // 🆕 R261(H1-4) — 화면과 같은 hold 재료(이 기기 id · 기동 hold).
        deviceId: deviceId,
        startupHolds: ready.holds,
      ).state(),
      openP0: earliestOpenP0(open),
      openP0Ids: <String>[for (final AlertItem a in open) a.alertId],
      lastReconAtUtc: lastBrokerReconUtc(ready.db),
      nextRebalanceInSessions: sessionsUntilNextRebalance(
        calendars.kr,
        kstDateOf(now),
      ),
    ),
  );
}

/// 🔴 기동 거부의 FGS 상태 — BLOCKED · 문구 = 엔진 거부 코드(차례 그대로).
FgsStatus fgsStatusForRejected(EngineRejected rejected) => FgsStatus(
  level: UiLevel.blocked,
  runMode: rejected.runMode,
  operatingMode: rejected.operatingMode,
  headline: rejected.triggered.join(' · '),
);

/// 🔴 원장을 열지 못한 기동의 FGS 알림 — BLOCKED · 🆕 R314 종류별 글자(«모드 모름» · 대사 칸 0 — 원장이 없어 모른다).
FgsNotice fgsNoticeForLedgerRefused(LedgerOpenRefused refused) =>
    buildFgsLedgerRefusedNotice(guide: refused.guide, code: refused.code);

/// 🆕 미결 294 ⓐ(R369) — 깨어남이 어디까지 갔다가 멈췄나(원장 거부는 따로 — [LedgerOpenRefused]).
class WakeFailure {
  /// 만든다 — 기본 = 원장을 열지도 못했다(엔진 조립 · 호스트 시작 실패).
  const WakeFailure({this.ledgerOpened = false, this.mode});

  /// 이 깨어남이 원장을 다 열었나(있는 live 까지) — 서 있는 원장 거부가 풀렸나를 가른다.
  final bool ledgerOpened;

  /// 이 깨어남의 기동 판정이 말한 모드(판정까지 가지 못함 = null — 🔴 앞 깨어남의 모드를 빌리지 않는다: 그 사이 바뀌었을 수 있다).
  final ({RunMode run, OperatingMode op})? mode;
}

/// 🔴 끝까지 가지 못한 깨어남의 FGS 알림(까닭은 말하지 않는다 — 던진 글을 들여다보지 않는다).
FgsNotice fgsNoticeForWakeFailed(WakeFailure failure) =>
    buildFgsWakeStaleNotice(mode: failure.mode);
