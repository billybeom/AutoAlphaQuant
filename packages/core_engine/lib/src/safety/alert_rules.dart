// 알림 등급 · 묶음 키 · P0 ack 승급 사다리 · 확인 판정
// (04 §5-3 등급 표 · 앱 04 §5-4 사다리 · 06 M5-15 · 02 §2 v2.41 `alert_*` · 설계 13 §8 R68 H2~H6).
//
// 🔴 등급은 엔진이 정한다(화면 재분류 금지) · 모르는 코드 = 오류(등급을 지어내지 않는다).
// 🔴 같은 날 같은 낸 곳의 같은 코드 = 알림 1건(04 «배치당 · 체크당 · 일 1건»).
// 🔴 사다리 = P0 ∧ ≠ `ADVICE_EXIT_URGENT` · 15분 → 60분 · 건너뛰기 0 · 확인 = 즉시 정지(효력은 그것뿐).

import 'package:domain_contracts/domain_contracts.dart'
    show AdviceRejectCodes, AlertCodes, AlertLevel;

import '../ops/derived_sync.dart' show kDerivedForkAlertCode;
import '../ops/equity_snapshot.dart'
    show kBreakerStoppedAlertCode, kStoppedReleaseEligibleAlertCode;
import '../ops/ledger_integrity.dart' show kLedgerIntegrityAlertCode;
import '../ops/ledger_views.dart' show kstDateText;
import '../ops/p0s_warn.dart'
    show
        kDefensiveFloorAlertCode,
        kFinancialIncomeAlertCode,
        kGoldShareAlertCode,
        kKrwLiquidityAlertCode;
import '../resume/resume_alerts.dart'
    show
        kResumeCompletedAlertCode,
        kResumeDataGapAlertCode,
        kResumeTradingHaltedAlertCode;

/// 엔진 등급 표(04 §5-3 · 계약 31 + 🆕 등재 대기 제안 1 `DERIVED_FORK` — 등재 = 계약 창 E16i).
const Map<String, AlertLevel> kAlertLevels = <String, AlertLevel>{
  // P0(04 §5-3).
  AlertCodes.orderOutcomeUnknown: AlertLevel.p0,
  AlertCodes.reconMismatch: AlertLevel.p0,
  AlertCodes.brokerAuthFailed: AlertLevel.p0,
  AlertCodes.maintenanceResumeFailed: AlertLevel.p0,
  AlertCodes.adviceExitUrgent: AlertLevel.p0,
  AlertCodes.adviceRevoked: AlertLevel.p0,
  AlertCodes.adviceSuppressed: AlertLevel.p0,
  // 🆕 미결 243 ⓒ(설계 13 §8 R276 · 계약 v1.39 K348 · 리뷰 3차 B-03) 킬스위치 발동 뒤 기록 확인 ≠ 엔진 미체결 — 잠정 P0(04 §5-3 등급 행 =
  //    v1.39 제안 · 사다리 있음 · 낸 곳 = 조립 명령 창구 `confirmKillChecklist`).
  AlertCodes.killSwitchAckMismatch: AlertLevel.p0,
  // 🆕 미결 310(설계 13 §8 R325 · 계약 v1.49 · 01 §57) 실계좌 킬스위치가 미체결을 다 취소하지 못함 — 잠정 P0(04 §5-3 등급 행 = v1.49 제안 ·
  //    사다리 있음 · 남은 주문이 체결될 수 있다 · 낸 곳 = data_sync 킬스위치 저장 `activateLocal` · `continueCancels`).
  AlertCodes.killSwitchCancelIncomplete: AlertLevel.p0,
  // P1(04 §5-3).
  AlertCodes.orderRejected: AlertLevel.p1,
  AlertCodes.rebalanceD1: AlertLevel.p1,
  AlertCodes.watchdogLate: AlertLevel.p1,
  AlertCodes.dataSourceDown: AlertLevel.p1,
  AlertCodes.backupStale: AlertLevel.p1,
  AlertCodes.maintenanceWindowOverdue: AlertLevel.p1,
  AlertCodes.adviceIssued: AlertLevel.p1,
  AlertCodes.adviceDueSoon: AlertLevel.p1,
  AlertCodes.ledgerTrustDowngrade: AlertLevel.p1,
  AlertCodes.manualFillRejected: AlertLevel.p1,
  AlertCodes.handoverCoolingActive: AlertLevel.p1,
  AlertCodes.handoverCommitted: AlertLevel.p1,
  // 계약 v1.17 잠정 P1(04 표 밖 · 엔진 D11).
  AlertCodes.staleOrdersHeld: AlertLevel.p1,
  // P2(04 §5-3).
  AlertCodes.rebalanceD7: AlertLevel.p2,
  AlertCodes.depositReminder: AlertLevel.p2,
  AlertCodes.adviceExpired: AlertLevel.p2,
  AlertCodes.selfAuditDue: AlertLevel.p2,
  AlertCodes.contributionChanged: AlertLevel.p2,
  // 등재 대기 제안 3(R68 H2).
  kBreakerStoppedAlertCode: AlertLevel.p0,
  kLedgerIntegrityAlertCode: AlertLevel.p0,
  kStoppedReleaseEligibleAlertCode: AlertLevel.p1,
  // 🆕 E14b 재개 묶음 제안 3(04 §5-3 v2.42 · R72 J9).
  kResumeTradingHaltedAlertCode: AlertLevel.p0,
  kResumeCompletedAlertCode: AlertLevel.p1,
  kResumeDataGapAlertCode: AlertLevel.p2,
  // 🆕 E16f3a 파생 FORK 제안 1(04 §5-3 v2.45 · R130 L6 — 계약 등재 = E16i).
  kDerivedForkAlertCode: AlertLevel.p0,
  // 🆕 E3d-1 SAF 경고 제안 4(04 §5-3 v2.46 · 설계 13 §8 R175 · R177 — 계약 등재 = 계약 창).
  kDefensiveFloorAlertCode: AlertLevel.p1,
  kGoldShareAlertCode: AlertLevel.p1,
  kFinancialIncomeAlertCode: AlertLevel.p1,
  kKrwLiquidityAlertCode: AlertLevel.p2,
  // 🆕 미결 243 ⓒ(설계 13 §8 R273 · 계약 v1.39 K344 · v1.41 K372) 공유 계층 push(`rm_push` · `op_push`) 실패 2 — 잠정 P1(04 §5-3 등급 행 =
  //    v1.39 제안) · 🔴 PUSH_LAG(망 · 서버 · 로그인 · 리스) = 알림 0.
  AlertCodes.readModelPushSecretBlocked: AlertLevel.p1,
  AlertCodes.readModelPushRejected: AlertLevel.p1,
  // 🆕 미결 321(계약 v1.51 · 01 §59 · v1.7 K23 · 04 §1-2) 월간 리포트 발행 2 — P2(04 §5-1c 등재 = v1.51 · 사다리 없음) · 한 달에 하나만 ·
  //    낸 곳 = data_sync `raiseMonthlyReportPublishAlert`(그 달 이름 · daily_data 앞머리).
  AlertCodes.monthlyReportPublished: AlertLevel.p2,
  AlertCodes.monthlyReportReviewPending: AlertLevel.p2,
  // 🆕 미결 409(계약 v1.52 · 01 §60 · 13 §8 R359) 바깥 백업 올리기 거부 3 — 잠정 P1(04 §5-1c 등재 = v1.52 · 04 §5-3 등급 행 = 제안 ·
  //    `BACKUP_STALE` 과 같은 층 · 사다리 없음) · 낸 곳 = data_sync `DailyArchiveRun`(매일 아카이브 돌기만) · 🔴 바깥 지점마다 코드당 한 번.
  AlertCodes.backupUploadTooLarge: AlertLevel.p1,
  AlertCodes.backupUploadSecretBlocked: AlertLevel.p1,
  AlertCodes.backupUploadConflict: AlertLevel.p1,
  // 🆕 미결 433(계약 v1.53 · 01 §61 · 13 §8 R366) 뷰어 명령 소비 2 — 받지 못함 = 잠정 P1(리스를 쥐었는데 명령 표를 못 읽으면 그 깨어남
  //    주문 잡이 돌지 않는다 · R274 A5) · 처리 못 함 = 잠정 P2(v1 = 일지 메모 · blind 채점 · 돈 · 주문 0) · 사다리 없음 ·
  //    낸 곳 = 운영 앱 명령 소비 보고(`command_consume`) · 🔴 낸 곳 · 코드 · 한국 날 하나 · 망 · 서버 오류 = 0.
  AlertCodes.viewerCommandPullBlocked: AlertLevel.p1,
  AlertCodes.viewerCommandHandlerFailed: AlertLevel.p2,
  // 🆕 미결 515 ⓐ · 535 · 536(계약 v1.62 · 01 §70 · 13 §8 R417) 빠진 주문 1 — 03 §5-4 «버리고 P1» · 사다리 없음 · 낸 곳 = 재개 묶음 하나.
  AlertCodes.plannedOrdersMissed: AlertLevel.p1,
  // 🆕 미결 644 ⓐ(계약 v1.66 · 01 §74 · 13 §8 R458) 운영 권한 없음 1 — 잠정 P1(풀릴 때까지 주문이 하나도 나가지 않는다) · 사다리 없음 ·
  //    낸 곳 = 운영 앱 명령 소비 보고(`command_consume`) · 🔴 낸 곳 · 코드 · 한국 날 하나 · 망 · 서버 오류 · 과속 = 0.
  AlertCodes.operatorLeaseRefused: AlertLevel.p1,
};

/// 코드의 등급 — 🔴 모르는 코드 = [ArgumentError](지어내지 않는다 · 잡 규약상 fail 핑).
AlertLevel alertLevelOf(String code) {
  final AlertLevel? l = kAlertLevels[code];
  if (l == null) throw ArgumentError.value(code, 'code', '등급 표에 없는 알림 코드');
  return l;
}

/// 사다리를 거는가 — P0 ∧ 손절 안내가 아님(04 §5-4 · 손절 안내는 T-90분 `ADVICE_DUE_SOON` 한 번).
bool alertHasLadder(String code) =>
    alertLevelOf(code) == AlertLevel.p0 && code != AlertCodes.adviceExitUrgent;

/// 묶음 키(R68 H3) — 한국 날 · 낸 곳 · 코드.
String alertDedupeKey({
  required String code,
  required String source,
  required DateTime raisedAtUtc,
}) => '${kstDateText(raisedAtUtc)}|$source|$code';

/// 알림 id(R68 H3) — 같은 묶음 = 같은 id.
String alertIdOf({
  required String code,
  required String source,
  required DateTime raisedAtUtc,
}) => 'AL-${kstDateText(raisedAtUtc)}-$source-$code';

/// 사다리 단계의 경과 기준(앱 04 §5-4) — 단계 1 = 15분(백업 채널) · 단계 2 = 60분(반복 알람 + 워치독).
const List<Duration> kAckLadder = <Duration>[
  Duration(minutes: 15),
  Duration(minutes: 60),
];

/// 지금 오를 단계(차례대로 · R68 H5) — 🔴 건너뛰기 0: 아직 적지 않은 가장 낮은 단계부터, 경과가 닿은 데까지.
List<int> dueEscalationSteps({
  required DateTime raisedAtUtc,
  required DateTime nowUtc,
  required bool acked,
  required Set<int> done,
}) {
  if (acked) return const <int>[];
  final Duration elapsed = nowUtc.difference(raisedAtUtc);
  final List<int> out = <int>[];
  for (int i = 0; i < kAckLadder.length; i++) {
    final int step = i + 1;
    if (done.contains(step)) continue;
    if (elapsed < kAckLadder[i]) break;
    out.add(step);
  }
  return out;
}

/// 확인 판정(R68 H4) — 사다리가 걸린 알림만 · 아니면 `INPUT_INVALID`(효력 없는 확인이라 다른 코드를 만들지 않는다).
String? alertAckRejectCode({required String? code}) =>
    code != null && alertHasLadder(code)
    ? null
    : AdviceRejectCodes.inputInvalid;

/// 사다리 채널 포트(R68 H6) — 실물(백업 채널 · 반복 알람 · 워치독 경보) = 폰 · 계정 뒤.
abstract interface class AlertEscalationChannel {
  /// [step] 단계를 보낸다 — 실패 = 예외(그 단계는 적지 않는다).
  Future<void> escalate({
    required String alertId,
    required String code,
    required int step,
  });
}

/// 알림 포트(잡 → 저장 · 발송) — 엔진이 정한 코드만 넘긴다(등급 · 묶음 · 발송은 받는 쪽).
///
/// 🆕 E13h1(R68 H1) — trading_runtime `job_contract.dart` 에서 옮겼다(구현 = data_sync `SqliteAlertSink` ·
/// trading_runtime 배럴이 같은 이름으로 다시 내보낸다 — E11c R45 C1 하트비트 포트 선례).
abstract interface class AlertSink {
  /// [check] 잡이 낸 알림 코드.
  Future<void> emit(String check, Set<String> codes);
}
