// 🆕 계약 v1.41(01 §50 · K368 · 01 §10-8 «소비 규칙» · 13 §8 R272 Y5) — 명령 소비(맥락) 공통 거부 사전.
//
// 🔴 «어떤 코드가 오는가» 의 상수 목록이지 코드 → 문구 매핑이 아니다(labels.dart 머리) — 문구는 엔진이 ack `state_label` 에 함께 싣는다.

/// 명령 맥락 거부(도메인 `command_context_reject`) — 축 = `CommandReceipt.rejectReasonCode` · `command_ack.reject_reason_code`(모든 명령 종류).
/// 🔴 01 §10-8 소비 규칙(🆕 v1.51 문언 정정 · 01 §59 · 미결 248 ⓒ) — «발행 시점 맥락으로 판정 · `runMode` 불일치는 **예외 없이 거부**
///    (파일 경계는 협상 대상이 아니다) · 운영 방식 · 리스 세대 불일치 = 뜻이 그 값에 달린 기록 명령(X7)만 `staleContext`(거부 아님) ·
///    뷰어 4종(킬스위치 · 사전 저널 · blind 점수 · 열람 기록) = 보류 0(R274 A3)». 이 사전 = 그 «거부» 한 갈래의 글자다(`operatingMode` ·
///    `leaseEpoch` 불일치 = 거부 코드 아님).
/// 🔴 `AdviceRejectCodes.operatingModeMismatch`(`OPERATING_MODE_MISMATCH` · X7 안내 갈래 · 다른 축)와 다른 글자 ·
///    `LedgerWriteGateCodes.ledgerClosed`(같은 모드라도 원장 행이 CLOSE)와 다른 축.
abstract final class CommandContextRejectCodes {
  /// 명령의 발행 시점 `run_mode` ≠ 소비 시점 실행 모드(모의 명령이 실전 원장에 · 실전 명령이 모의 원장에 닿지 않는다) — 집행 0 · ack `REJECTED`.
  static const String runModeMismatch = 'RUN_MODE_MISMATCH';

  static const Set<String> values = <String>{runModeMismatch};
}
