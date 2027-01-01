// 모드 조합 가드 · 기동 판정(앱 06 X6-3 · X7-8 · X18 · 01 §10-2 · SPEC v2.44 04 §3-1 v2.44 ①② · 설계 13 §8 R80 D2 · D3 · R81 V1~V5).
//
// 🔴 12칸 판정 = 01 §10-2 **칸별**(허용 6 · 금지 5 · 조건부 1) · 레코드 망라 switch — 축 값이 늘면 컴파일이 깨진다.
// 🔴 판정은 순수 함수 하나 · 강제는 두 자리(기동 판정 · 주문 잡 셋 본체 앞) · 화면은 판정하지 않는다.
// 🔴 `LIVE_AWAITING_KEYS` = hold(기동은 한다 · 배치만 멈춘다) · 자동 매매에서만 · 안내 모드는 키가 없는 것이 정상.
// 🆕 R342(01 §8 미결 304 · SPEC 04 §1 SAF-309) — 실전 기동 거부 = **주문 배치 hold**([ModeStartupGate.orderHold]): 잡을 다 끄지 않는다
//    (대사 · 마감 확인 · 판정 잡은 돈다) · 막는 자리 = `kr_order` 앞(그 잡이 스스로 다시 판정한다 — `LIVE_AWAITING_KEYS` 와 같은 결).
// 🔴 거부 코드는 계약 1.19.0 등재 전까지 엔진 문자열(01 §10-2 · `SafetyHoldCodes` 와 같은 글자).

import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, OperatingMode, RunMode, SafetyHoldCodes;

import '../safety/rule_change.dart' show startupConfigGate;
import '../safety/saf309.dart'
    show PotAccountGate, Saf309Decision, Saf309Verdict, TaxAccountType;

/// 조합 거부 코드(01 §10-2 · 계약 등재 = 1.19.0).
const String kModeCombinationDenied = 'MODE_COMBINATION_DENIED';

/// 금고 자격증명의 환경 ≠ 실행 모드가 기대하는 환경(02 §4 v2.44 `brokerKindFor`).
const String kCredentialEnvMismatch = 'CREDENTIAL_ENV_MISMATCH';

/// 🆕 R493 — 장부를 무엇과 맞춰 보나: 증권사 잔고와 스스로 대조([OperatingMode.autoTrade]) · 사람이 적는 잔고 점검([OperatingMode.advisory]).
///
/// 투자 안내라도 앱 안 모의는 앞의 것이다 — 가상 계좌가 곧 이 장부라 사람이 따로 적을 잔고가 없다(잔고 점검 표식 · 알림 · 화면도 서지 않는다).
OperatingMode ledgerCheckModeOf(RunMode run, OperatingMode op) =>
    run == RunMode.simInternal ? OperatingMode.autoTrade : op;

/// 12칸 한 칸의 판정.
enum ModeCell {
  /// 허용.
  allowed,

  /// 금지.
  denied,

  /// 조건부(#12 — 유효한 `handover_session_id` 가 있을 때만).
  conditional,
}

/// 01 §10-2 칸별 판정(#1~#12).
ModeCell modeCombinationCell(RunMode run, OperatingMode op, ExecPolicy exec) =>
    switch ((run, op, exec)) {
      (RunMode.simInternal, OperatingMode.autoTrade, ExecPolicy.execute) =>
        ModeCell.allowed, // #1
      (RunMode.simInternal, OperatingMode.autoTrade, ExecPolicy.dryRun) =>
        ModeCell.denied, // #2
      (RunMode.simInternal, OperatingMode.advisory, ExecPolicy.execute) =>
        ModeCell.allowed, // #3
      (RunMode.simInternal, OperatingMode.advisory, ExecPolicy.dryRun) =>
        ModeCell.denied, // #4
      (RunMode.simBroker, OperatingMode.autoTrade, ExecPolicy.execute) =>
        ModeCell.allowed, // #5
      (RunMode.simBroker, OperatingMode.autoTrade, ExecPolicy.dryRun) =>
        ModeCell.denied, // #6
      (RunMode.simBroker, OperatingMode.advisory, ExecPolicy.execute) =>
        ModeCell.denied, // #7
      (RunMode.simBroker, OperatingMode.advisory, ExecPolicy.dryRun) =>
        ModeCell.denied, // #8
      (RunMode.live, OperatingMode.autoTrade, ExecPolicy.dryRun) =>
        ModeCell.allowed, // #9
      (RunMode.live, OperatingMode.autoTrade, ExecPolicy.execute) =>
        ModeCell.allowed, // #10
      (RunMode.live, OperatingMode.advisory, ExecPolicy.execute) =>
        ModeCell.allowed, // #11
      (RunMode.live, OperatingMode.advisory, ExecPolicy.dryRun) =>
        ModeCell.conditional, // #12
    };

/// 조합이 허용되나 — 조건부 칸은 [handoverSessionValid] 일 때만.
bool modeCombinationAllowed(
  RunMode run,
  OperatingMode op,
  ExecPolicy exec, {
  required bool handoverSessionValid,
}) => switch (modeCombinationCell(run, op, exec)) {
  ModeCell.allowed => true,
  ModeCell.denied => false,
  ModeCell.conditional => handoverSessionValid,
};

/// 실키 검증 전 hold 가 걸리나(live ∧ 자동 매매 ∧ 미검증 · 01 §9-5 ③).
bool liveAwaitingKeys(
  RunMode run,
  OperatingMode op, {
  required bool liveKeysVerified,
}) => run == RunMode.live && op == OperatingMode.autoTrade && !liveKeysVerified;

/// 기동 판정 결과(04 §3-1 v2.44 ①).
class ModeStartupGate {
  /// 결과를 만든다.
  const ModeStartupGate({
    required this.start,
    required this.triggered,
    required this.holds,
    required this.pot,
  });

  /// 기동하나(거부 = 잡을 하나도 돌리지 않는다).
  final bool start;

  /// 걸린 거부 사유(차례 = SAF-405 → 조합 → 자격증명 환경).
  final List<String> triggered;

  /// 기동은 하되 멈추는 hold(🔴 화면 · 상시 알림 표시용 — 막는 정본 = 주문 잡 앞 판정) · 🆕 R378 [orderHold] 도 싣는다.
  final Set<String> holds;

  /// 🆕 R342 — SAF-309 POT 절세계좌 판정(실전 = 허용 · 거부 · 모의 = 허용 · 경고).
  final Saf309Verdict pot;

  /// 🆕 R342 — 주문 배치(`kr_order`)만 멈추는 SAF-309 거부 코드(없음 = null).
  /// 🔴 이 글자를 [holds] 에 넣지 않는다 — 그 칸은 화면 사전(`SafetyHoldCodes`)의 코드만 받고, 모르는 코드는 안전 상태 조립이
  /// 던진다 · 🆕 R378 표시 = `POT_ACCOUNT_UNCONFIRMED`(미결 377).
  String? get orderHold => orderHoldOf(pot);
}

/// 🆕 R342 — SAF-309 판정 → 주문 배치를 멈추는 코드(거부만 · 허용 · 모의 경고 = null).
String? orderHoldOf(Saf309Verdict pot) =>
    pot.decision == Saf309Decision.deny ? pot.code : null;

/// 🔴 기동 판정 — SAF-405 · 모드 조합 · 자격증명 환경을 한 번에 본다(R81 V3) · 🆕 R342 SAF-309(POT 계좌) = 주문 배치 hold.
/// [potAlias] = 지금 설정의 POT 계좌 별칭(못 읽음 = null) · [accountTypes] = 발주자 등록 계좌 목록(못 읽음 = 빈 목록) — 모름 = 실전 거부.
ModeStartupGate modeStartupGate({
  required RunMode runMode,
  required OperatingMode operatingMode,
  required ExecPolicy execPolicy,
  required bool handoverSessionValid,
  required int? approved,
  required bool credentialEnvironmentOk,
  required bool liveKeysVerified,
  required String? potAlias,
  required Map<String, TaxAccountType> accountTypes,
}) {
  final List<String> triggered = <String>[
    ...startupConfigGate(runMode: runMode, approved: approved).triggered,
    if (!modeCombinationAllowed(
      runMode,
      operatingMode,
      execPolicy,
      handoverSessionValid: handoverSessionValid,
    ))
      kModeCombinationDenied,
    if (!credentialEnvironmentOk) kCredentialEnvMismatch,
  ];
  final Saf309Verdict pot = PotAccountGate(
    runMode: runMode,
    accountTypes: accountTypes,
  ).startup(potAlias: potAlias);
  return ModeStartupGate(
    start: triggered.isEmpty,
    triggered: triggered,
    holds: <String>{
      if (liveAwaitingKeys(
        runMode,
        operatingMode,
        liveKeysVerified: liveKeysVerified,
      ))
        SafetyHoldCodes.liveAwaitingKeys,
      if (orderHoldOf(pot) != null) SafetyHoldCodes.potAccountUnconfirmed,
    },
    pot: pot,
  );
}

/// 🔴 주문 잡 앞 판정(R81 V4) — 거부 코드 · 통과 = null(조합 → hold 차례).
String? orderJobModeReject({
  required RunMode runMode,
  required OperatingMode operatingMode,
  required ExecPolicy execPolicy,
  required ModeFacts facts,
}) {
  if (!modeCombinationAllowed(
    runMode,
    operatingMode,
    execPolicy,
    handoverSessionValid: facts.handoverSessionValid,
  )) {
    return kModeCombinationDenied;
  }
  if (liveAwaitingKeys(
    runMode,
    operatingMode,
    liveKeysVerified: facts.liveKeysVerified,
  )) {
    return SafetyHoldCodes.liveAwaitingKeys;
  }
  return null;
}

/// 판정 입력(정본 = E15b `mode_transition` · 금고 = E11p).
class ModeFacts {
  /// 입력을 만든다.
  const ModeFacts({
    required this.handoverSessionValid,
    required this.liveKeysVerified,
  });

  /// 유효한 게이트 · 위저드 세션 토큰이 있나(#12).
  final bool handoverSessionValid;

  /// 실키가 검증됐나(`LIVE_AWAITING_KEYS`).
  final bool liveKeysVerified;
}

/// 판정 입력 포트(R81 V5 · 🔴 예외 = 거부).
abstract interface class ModeFactsSource {
  /// 지금의 입력.
  Future<ModeFacts> facts();
}

/// 모드 가드가 막았다(그 잡 FAILED · 브로커 0).
class ModeGuardRejected implements Exception {
  /// 거부를 만든다.
  const ModeGuardRejected(this.code);

  /// 거부 코드(`MODE_COMBINATION_DENIED` · `LIVE_AWAITING_KEYS` · 🆕 R342 `kr_order` 만 = `SAF309_DENY_*`).
  final String code;

  @override
  String toString() => 'ModeGuardRejected($code)';
}
