// 01 §1-5 조문 + §3 코드 사전의 **단일 소스**.
//
// ════════════════════════════════════════════════════════════════════════════
// §1-5 화면 문자열 규약 — «사유 문구»와 «정적 라벨»의 경계 (조문)
// ════════════════════════════════════════════════════════════════════════════
// 금지 2항은 «한국어를 한 글자도 쓰지 말라»가 아니라
// **«상태를 설명하는 문장을 화면이 만들지 말라»** 이다.
//
//   | 갈래                | 누가 만드나                | 어디에 두나                          |
//   |---------------------|---------------------------|--------------------------------------|
//   | 사유·상태·판정 문구 | 🔴 엔진(M2)               | DTO 의 label·actionLine·             |
//   |                     |                           | clearInstruction·headline·           |
//   |                     |                           | stateLabel·statusLabel·emptyLabel·   |
//   |                     |                           | disclosureNote — 화면 코드에         |
//   |                     |                           | 리터럴로 존재하지 않는다             |
//   | 정적 UI 라벨        | 화면 담당                 | `<패키지>/lib/l10n/labels.dart`       |
//   |                     |                           | **한 파일에만** 상수로               |
//
// - **판단 기준**: 데이터가 바뀌어도 글자가 그대로면 정적 라벨,
//   데이터·상태에 따라 달라지면 사유 문구다.
//   `if 상태 then A else B` 처럼 **분기로 고르는 것은 정적 라벨이 아니라 생성**이다.
// - 그래서 열거값에는 짝이 되는 `*Label` 문자열 필드가 반드시 붙는다
//   (`status`↔`statusLabel` · `visibility`↔`visibilityLabel` · `state`↔`stateLabel`).
//   짝이 없는 열거값을 발견하면 화면이 문구를 지어내지 말고 **계약 결함으로 보고**한다.
// - C-5 는 `lib/l10n/labels.dart` 를 제외한 `ui_*` 전 파일에서 한글 리터럴 0건을 요구한다.
//   `labels.dart` 안에서도 §3 의 사유 문구를 베껴 적으면 위반이다.
//   (보조 스캐너 = `tool/check_labels.sh`)
//
// 🔴 **이 폴더의 성격** — 여기 두는 것은 «어떤 **코드**가 오는가»의 상수 목록이지
//    화면이 코드를 보고 문자열을 고르라는 사전이 **아니다**. 화면이 매핑을 만들면 C-5 가
//    빌드를 실패시킨다. 이 목록의 쓰임은 ① 픽스처·DDL 대조(C-15) ② 미등록 코드 조기 실패다.
// 🔴 C-32 — 이 파일도 예외가 아니다. 월 납입 금액으로 읽힐 숫자·문자열을 적지 않는다.

import 'advice_codes.dart';
import 'alert_codes.dart';
import 'allocation_codes.dart'; // 🆕 v1.28
import 'command_codes.dart'; // 🆕 v1.41
import 'deviation_kind_codes.dart';
import 'disclosure_codes.dart';
import 'exit_kind.dart';
import 'flag_ids.dart';
import 'journal_codes.dart';
import 'ledger_event_codes.dart';
import 'ledger_open_codes.dart'; // 🆕 v1.46
import 'migration_codes.dart'; // 🆕 v1.30
import 'onboarding_codes.dart';
import 'onboarding_connect_codes.dart'; // 🆕 v1.48
import 'ops_codes.dart';
import 'origin_codes.dart';
import 'plan_codes.dart';
import 'repair_codes.dart'; // 🆕 v1.30
import 'saf_codes.dart';
import 'safety_codes.dart';
import 'settings_codes.dart';
import 'sim_codes.dart';
import 'supabase_codes.dart'; // 🆕 v1.29
import 'verdict_codes.dart';

export 'advice_codes.dart';
export 'alert_codes.dart';
export 'allocation_codes.dart'; // 🆕 v1.28
export 'command_codes.dart'; // 🆕 v1.41
export 'deviation_kind_codes.dart';
export 'disclosure_codes.dart';
export 'exit_kind.dart';
export 'flag_ids.dart';
export 'journal_codes.dart';
export 'ledger_event_codes.dart';
export 'ledger_open_codes.dart'; // 🆕 v1.46
export 'migration_codes.dart'; // 🆕 v1.30
export 'onboarding_codes.dart';
export 'onboarding_connect_codes.dart'; // 🆕 v1.48
export 'ops_codes.dart';
export 'origin_codes.dart';
export 'plan_codes.dart';
export 'repair_codes.dart'; // 🆕 v1.30
export 'saf_codes.dart';
export 'safety_codes.dart';
export 'settings_codes.dart';
export 'sim_codes.dart';
export 'supabase_codes.dart'; // 🆕 v1.29
export 'verdict_codes.dart';

/// 세후 사다리 층 코드 6종(01 §2-4 `AfterTaxStep.stepCode` · M2-8 A-7).
///
/// 🔴 **층을 합치거나 건너뛰지 않는다** — `AfterTaxLadder.steps` 의 순서 그대로 그린다.
/// 🔴 «정직 기대»·사다리 4자리 수치를 **코드·라벨·주석에 옮기지 않는다**(C-30).
///    인용처는 픽스처 `aftertax_ladder_1.json` 과 골든 `aftertax_full_S7` 뿐이다.
/// 🔴 표시의 정본은 `AfterTaxStep.valueText` 이고 `cagrPct`·`endMult` 는 골든 대조 전용이다.
abstract final class AfterTaxStepCodes {
  /// 세전.
  static const String pretax = 'PRETAX';

  /// POT 반영 후.
  static const String afterPot = 'AFTER_POT';

  /// POT + C 반영 후.
  static const String afterPotC = 'AFTER_POT_C';

  /// 인출세 5.5% 적용.
  static const String wd5p5 = 'WD_5P5';

  /// 인출세 16.5% 적용.
  static const String wd16p5 = 'WD_16P5';

  /// 정직 기대.
  static const String honest = 'HONEST';

  /// 전량 6종(순서 = 사다리 층 순서).
  static const Set<String> values = <String>{
    pretax,
    afterPot,
    afterPotC,
    wd5p5,
    wd16p5,
    honest,
  };
}

/// ⏸ `AsOf.staleReasonCode` 최소 카탈로그 4값(M2-8 A-2 · 01 §8-8).
///
/// ⏸ **엔진(M1) 확정 대기.** 문서 전체를 통틀어 이 필드의 값이 한 번도 열거되지 않았고,
/// 아래 4값은 §1-3·§2-11 `staleLabel` 용례에서 **역산**한 것이다.
/// 🔴 그래도 상수로 둔다 — 자유 문자열로 두면 화면이 코드→문구 매핑을 만들고
///    그것이 C-5 위반의 입구다. 🔴 값이 확정되면 **이 목록을 고치고 픽스처를 함께 고친다**.
abstract final class StaleReasonCodes {
  /// 엔진 정지.
  static const String engineDown = 'ENGINE_DOWN';

  /// push 지연. 🔴 [OriginCodes.pushLag] 와 **문자열이 같고 축이 다르다**.
  static const String pushLag = 'PUSH_LAG';

  /// 배치 미수행.
  static const String batchMissing = 'BATCH_MISSING';

  /// 시계 어긋남.
  static const String clockSkew = 'CLOCK_SKEW';

  /// 전량 4종(⏸).
  static const Set<String> values = <String>{
    engineDown,
    pushLag,
    batchMissing,
    clockSkew,
  };
}

/// 등재되지 않은 코드가 사전 조회에 들어왔을 때 던진다.
///
/// 🔴 «모르는 코드를 조용히 통과시키는 것»이 이 계약이 가장 막고 싶은 것이다 —
///    통과하면 화면이 그 코드를 보고 자기 나름의 문구·아이콘·색을 고르기 시작한다.
final class UnregisteredContractCodeError extends Error {
  UnregisteredContractCodeError(this.code, {this.domain});

  /// 등재되지 않은 코드.
  final String code;

  /// 조회 대상 도메인(전역 조회면 null).
  final String? domain;

  @override
  String toString() => domain == null
      ? 'UnregisteredContractCodeError: "$code" is not in the 01 §3 code dictionary'
      : 'UnregisteredContractCodeError: "$code" is not registered in domain "$domain"';
}

/// 01 §3 코드 사전의 **단일 소스**(인벤토리 §6 «전 목록 배럴»).
///
/// 집계: 문서 137 + 6 =
///   ① SAF 접두 대역 7행 → 접두 **문자열** 8개(§3-2 표가 `SAF-8xx`·`SAF-9xx` 를 한 행으로 묶는다)
///   ② 계절 게이트 픽스처값 `ENTRY_GATE_OCT` 1개(⏸ 코드명 확정 전까지 픽스처가 쓰는 값)
///   ③ ⏸ `AsOf.staleReasonCode` 4개(M2-8 A-2 · 엔진 확정 대기)
/// 🔴 도메인이 다르면 **같은 문자열이 두 번 등재될 수 있다**
///    (`MANUAL_ORDER`·`RECON_MISMATCH`·`SELF_AUDIT_DUE`·`PUSH_LAG` 네 쌍 + 🆕 v1.22 `JOURNAL_MISSING`(`flag_id` ↔
///    `discretion_result`) = 다섯 쌍 + 🆕 v1.24 `CHAIN_BROKEN`(`origin_code` ↔ `ledger_integrity_result`) ·
///    `RESTORE_ROLLBACK`(`origin_code` ↔ `backup_result`) = 일곱 쌍 + 🆕 v1.30 E16i(01 §38 · v1.24 K140 예고 실현 + 열거 글자) 여덟 —
///    `X1_LIVE_ONLY`(`backup_result` ↔ `x1_start_result`) · `UNKNOWN_ORDERS_REMAIN`(`resume_reason` ↔ `x1_step_block`) ·
///    `FAILED`(`kill_cancel_outcome` ↔ `x1_step_state`) · `BLOCKED`(`verdict_code` ↔ `x1_gate_state`) ·
///    `OBSERVING`(`resume_reason` ↔ `x1_gate_state`) · `PASSED`(`sim_trial_state` ↔ `x1_gate_state`) ·
///    `SQLITE_INTEGRITY`·`FORMAT_VERSION`(`ledger_integrity_result` ↔ `ledger_boundary_reason`) = **열다섯 글자**
///    (`RESTORE_ROLLBACK` 은 `ledger_boundary_reason` 까지 세 축) + 🆕 v1.35(01 §44 · K294) 저널 kind 셋 —
///    `DISCRETION` · `RECON_CLEAR` · `KILL_SWITCH_RESUME`(`deviation_kind` ↔ `decision_journal_kind`) = **열여덟 글자**) —
///    그래서 [all] 의 크기는 등재 건수보다 작다. 전역 조회보다 [requireRegisteredIn] 을 쓴다.
abstract final class ContractCodes {
  /// 도메인 → 코드 집합. 🔴 키 이름은 01 §3·§6 의 절 제목에서 따온다.
  static const Map<String, Set<String>> byDomain = <String, Set<String>>{
    'exit_kind': ExitKindCodes.values,
    'saf_band': SafBandCodes.values,
    'saf309': Saf309Codes.values,
    'verdict_code': VerdictCodes.values,
    'planned_work_kind': PlannedWorkKindCodes.values,
    'gap_reason_code': GapReasonCodes.values,
    'origin_code': OriginCodes.values,
    'flag_id': FlagIds.values,
    'safety_hold': SafetyHoldCodes.values,
    'advice_reject': AdviceRejectCodes.values,
    'advice_transition_cause': AdviceTransitionCauseCodes.values,
    'decision_reason': DecisionReasonCodes.values,
    'seasonal_entry_gate': SeasonalEntryGateCodes.values,
    'seasonal_entry_gate_fixture': <String>{
      SeasonalEntryGateCodes.fixtureEntryGatePass,
    },
    'alert_code': AlertCodes.values,
    'deviation_kind': DeviationKindCodes.values,
    'ledger_event': LedgerEventCodes.values,
    'operating_param_key': OperatingParamKeys.values,
    'aftertax_step': AfterTaxStepCodes.values,
    'stale_reason': StaleReasonCodes.values,
    // 🆕 v1.1 — J-2 체인 단계 · 전수 검사 층 · J-5 해소 단계 · J-1 배지
    'decision_chain_stage': DecisionChainStageCodes.values,
    'safety_check_level': SafetyCheckLevelCodes.values,
    'unknown_resolution_stage': UnknownResolutionStageCodes.values,
    'journal_badge': JournalBadgeCodes.values,
    // 🆕 v1.1 R2 준비(2026-09-23) — J-3 사전 저널 제출의 거부 사유
    //    (`CommandReceipt.rejectReasonCode` — X7 의 `advice_reject` 와 다른 축)
    'journal_draft_reject': JournalDraftRejectCodes.values,
    // 🆕 v1.3(R10 선행) — 성과 열람 기록의 화면 코드(`DisclosureViewEvent.surfaceCode`)
    'disclosure_surface': DisclosureSurfaceCodes.values,
    // 🆕 v1.4(R11 선행) — 플래너 주문 초안의 사유 칩(`OrderDraft.reasons[].code`)
    'planner_reason': PlannerReasonCodes.values,
    // 🆕 E7a3-2(설계 13 §8 R18 D-11 · 계약 버전 불변) — 리밸런싱 미리보기 초안의 사유 칩
    'rebalance_reason': RebalanceReasonCodes.values,
    // 🆕 v1.7(J-4 선행) — blind 리뷰 점수 제출의 거부 사유(`CommandReceipt.rejectReasonCode`)
    'blind_review_reject': BlindReviewRejectCodes.values,
    // 🆕 v1.8(R4 선행) — 손절선 등급(`StopLineNormalized.tierCode` · C-44 ⑦ 이 픽스처와 맞댄다)
    'stop_tier': StopTierCodes.values,
    // 🆕 v1.10(E9a2 · ㊲) — 원장 사건 기록의 거부 사유(`CommandReceipt.rejectReasonCode`)
    'ledger_event_reject': LedgerEventRejectCodes.values,
    // 🆕 v1.11(E7b0) — 실입금 등록의 거부 사유(`CommandReceipt.rejectReasonCode`)
    'deposit_register_reject': DepositRegisterRejectCodes.values,
    // 🆕 v1.12(01 §21 · K20) — X7 기록 명령의 재제출 선택지(`CommandReceipt.retryCode`)
    'advice_retry': AdviceRetryCodes.values,
    // 🆕 v1.12(K19) — 수기 체결 초안의 «채우기» 필드(`ManualFillInput.prefilledFields` · C-5 «values 집합 = 등재»)
    'manual_fill_prefill': ManualFillPrefillFields.values,
    // 🆕 v1.16(01 §25 · K21) — 온보딩·페어링 결과의 앱 코드(`ActionResult.reasonCode` · `PairingResult.reasonCode`)
    'onboarding_result': OnboardingResultCodes.values,
    // 🆕 v1.16(01 §25 · K21) — 브로커 원문 코드(계약 표본이 쓰는 것 · 전수 아님 · 01 §8 미결 157)
    'broker_raw': BrokerRawCodes.values,
    // 🆕 v1.16(01 §25 · K21) — 온보딩 🔒 슬롯 이름(`secretSlotId`·`slotId`·`loginSlotId`·`scannerSlotId`)
    'onboarding_slot': OnboardingSlotIds.values,
    // 🆕 v1.17(01 §26 · K19) — M8 운영 슬롯 이름(`EmergencyCardVm.printSlotId`)
    'ops_slot': OpsSlotIds.values,
    // 🆕 v1.17(01 §26 · 엔진 D11 · K28) — 일지 사유 칩 코드 중 D11 2종(`TradeJournalEntry.reasons[].code` · 🔴 전수 아님)
    'journal_reason': JournalReasonCodes.values,
    // 🆕 v1.18(01 §27 · K-n ⓗ) — M9 연결 대상 · 알림 채널 · 설정 동작 결과
    'connection_target': ConnectionTargetCodes.values,
    'notify_channel': NotifyChannelCodes.values,
    'settings_result': SettingsResultCodes.values,
    // 🆕 v1.19(01 §28 · K14) — S05 엔진 중지 사유(사람)
    'engine_stop_reason': EngineStopReasonCodes.values,
    // 🆕 v1.19(01 §28 · K15 · K21) — E15i 등재형(엔진 글자 1:1)
    'sim_trial_item': SimTrialItemCodes.values,
    'sim_trial_state': SimTrialItemStateCodes.values,
    'live_observation_block': LiveObservationBlockCodes.values,
    'live_promotion_result': LivePromotionResultCodes.values,
    'mode_startup': ModeStartupCodes.values,
    'sim_opening_result': SimOpeningResultCodes.values,
    // 🆕 v1.20(01 §29 · K8 · K9) — S02 키 세트 종류(엔진 겹침) · M9 슬롯 이름
    'credential_kind': CredentialKindCodes.values,
    'settings_slot': SettingsSlotIds.values,
    // 🆕 v1.21(01 §30 · K12 · K13) — M5 결과 · 게이지(엔진 글자 1:1)
    'kill_switch_result': KillSwitchResultCodes.values,
    'safety_common_result': SafetyCommonResultCodes.values,
    'pledge_result': PledgeResultCodes.values,
    'gauge': GaugeCodes.values,
    // 🆕 v1.22(01 §31) — E13 나머지 · E14i · E15i(엔진 글자 1:1)
    'stopped_decision_result': StoppedDecisionResultCodes.values,
    'postmortem_result': PostmortemResultCodes.values,
    'intervention_result': InterventionResultCodes.values,
    'rule_change_result': RuleChangeResultCodes.values,
    'discretion_result': DiscretionResultCodes.values,
    'resume_reason': ResumeItemReasonCodes.values,
    'seasonal_choice_result': SeasonalChoiceResultCodes.values,
    'planned_work_reject': PlannedWorkRejectCodes.values,
    // 🆕 v1.65(01 §73 · K566) — 안전 정지 확인 거부 2(나머지 셋 = `resume_reason` 한 벌)
    'resume_release_result': ResumeReleaseResultCodes.values,
    'sim_to_auto_result': SimToAutoResultCodes.values,
    'sim_to_auto_commit_result': SimToAutoCommitResultCodes.values,
    'handover_session_result': HandoverSessionResultCodes.values,
    'sim_to_auto_step': SimToAutoStepIds.values,
    // 🆕 v1.23(01 §32 · K80) — S13 월 납입 거부(엔진 글자 1:1 − 공용)
    'contribution_result': ContributionResultCodes.values,
    // 🆕 v1.24(01 §33 · K119) — S09 백업 거부 · S10 무결성 사유(엔진 글자 1:1)
    'backup_result': BackupResultCodes.values,
    'ledger_integrity_result': LedgerIntegrityResultCodes.values,
    // 🆕 v1.25(01 §34 · K151) — 킬스위치 미체결 취소 결과(엔진 wire 1:1 · 사전 도메인 사이 겹침 0 — 같은 글자는 열거 와이어뿐)
    'kill_cancel_outcome': KillCancelOutcomeCodes.values,
    // 🆕 v1.26(01 §35 · K182) — RECON 해제 거부(공용 2 따로 · 생산 = core `reconClearRejectCode` — v1.52 K498 «엔진 예고» 걷음)
    'recon_clear_result': ReconClearResultCodes.values,
    // 🆕 v1.28(01 §37 · K200) — S04 읽기 행 코드(엔진 글자 1:1 · 화면 미참조)
    'allocation_row': AllocationRowCodes.values,
    // 🆕 v1.29(01 §39 · E11k-b) — Supabase 연결 · 신뢰 시각 · 리스(엔진 enum 1:1 · 와이어 글자 = 계약 · 🔴 타입 이름 ≠ 엔진)
    'supabase_input_result': SupabaseInputResultCodes.values,
    'supabase_time_result': SupabaseTimeResultCodes.values,
    'lease_rpc_result': LeaseRpcResultCodes.values,
    // 🆕 v1.31(01 §40 · E11k-d2) — Supabase 로그인 · 세션 고유 실패(전송 6 = `supabase_time_result` 한 벌)
    'supabase_auth_result': SupabaseAuthResultCodes.values,
    // 🆕 v1.30(01 §38 · E16i) — X1 기기 이전 · 새 폰 복구 · 유지보수 창(엔진 글자 1:1 − 공용 `TRUSTED_TIME_UNKNOWN`)
    'x1_start_result': X1StartResultCodes.values,
    'x1_step_block': X1StepBlockCodes.values,
    'x1_journal_result': X1JournalResultCodes.values,
    'x1_boot_refusal': X1BootRefusalCodes.values,
    'x1_restore_result': X1RestoreResultCodes.values,
    'x1_fencing_result': X1FencingResultCodes.values,
    'x1_reissue_result': X1ReissueResultCodes.values,
    'x1_reissue_item': X1ReissueItemCodes.values,
    'x1_recovery_result': X1RecoveryResultCodes.values,
    'x1_order_seal': X1OrderSealCodes.values,
    'x1_gate_reason': X1GateReasonCodes.values,
    'maintenance_window_result': MaintenanceWindowResultCodes.values,
    'x1_intent_reason': X1IntentReasonCodes.values,
    'x1_plan_step': X1StepCodes.values,
    'x1_step_state': X1StepStateCodes.values,
    'x1_kind': X1KindCodes.values,
    'x1_role': X1RoleCodes.values,
    'x1_recovery_step': X1RecoveryStepCodes.values,
    'x1_gate_state': X1GateStateCodes.values,
    'x1_gap_violation': X1GapViolationCodes.values,
    'maintenance_window_event': MaintenanceWindowEventCodes.values,
    // 🆕 v1.30(01 §38 · E16i) — X5 정정 · 새 기준점 · X1/X5 경계 · 파생 관계(엔진 글자 1:1)
    'repair_result': RepairResultCodes.values,
    'baseline_result': BaselineResultCodes.values,
    'ledger_boundary_reason': LedgerBoundaryReasonCodes.values,
    'derived_relation': DerivedRelationCodes.values,
    // 🆕 v1.46(01 §54 · 미결 275 ⓐ · 13 R299 LR13) — 원장 파일을 열지 않은 까닭 5(열리지 않음 = `ledger_boundary_reason` 한 벌)
    'ledger_open_refusal': LedgerOpenRefusalCodes.values,
    // 🆕 v1.32(01 §41 · E16j-a) — 새 기준점 저장 쪽 거부(ds `BaselineStoreCodes` − 공용)
    'baseline_apply_result': BaselineApplyResultCodes.values,
    // 🆕 v1.33(01 §42 · E16j-b) — X1 이전 화면 🔒 슬롯 이름
    'x1_slot': X1SlotIds.values,
    // 🆕 v1.35(01 §44) — X5 정정 원문 거부(K291) · 원장 저널 kind(K294) · J-3 인용 규칙(K300)
    'repair_input_result': RepairInputResultCodes.values,
    'decision_journal_kind': DecisionJournalKinds.values,
    'journal_rule_cited': JournalRuleCitedCodes.values,
    // 🆕 v1.37(01 §46) — M5-13 보관 명령 일괄 확정 거부(K319) · X1 계획 이전 리스 넘김 거부(K324 · K325)
    'held_review_result': HeldReviewResultCodes.values,
    'lease_handover_result': LeaseHandoverResultCodes.values,
    // 🆕 v1.38(01 §47 · K333 · E11l2) — 읽기 모델 push RPC 고유 거부 2(리스 거부 = `lease_rpc_result` 한 벌)
    'read_model_push_result': ReadModelPushResultCodes.values,
    // 🆕 v1.39(01 §48 · K347 · K349 ④) — 닫힌 원장 쓰기 거부(모든 명령 접수증 · 동작 결과) · o_07 공개 가입 확인
    'ledger_write_gate': LedgerWriteGateCodes.values,
    'supabase_signup_result': SupabaseSignupResultCodes.values,
    // 🆕 v1.40(01 §49 · 미결 229 · 13 R270) — 운영 폰 공유 표 push RPC 고유 거부 2(리스 거부 = `lease_rpc_result` 한 벌)
    'ops_push_result': OpsPushResultCodes.values,
    // 🆕 v1.41(01 §50 · 미결 246 · 13 R272) — 뷰어 페어링 RPC 고유 거부 3(리스 거부 = `lease_rpc_result` 한 벌) · 명령 runMode 불일치 거부
    'pairing_rpc_result': PairingRpcResultCodes.values,
    'command_context_reject': CommandContextRejectCodes.values,
    // 🆕 v1.45(01 §53 · 미결 291 ⓐ) — 페어링 QR 글자 거절 3(주소 · 키 축 = `supabase_input_result` 한 벌).
    'pairing_qr_result': PairingQrResultCodes.values,
    // 🆕 v1.48(01 §56 · K456) — 온보딩 남은 셋(o_10 · o_09 · o_08)의 결과 사전
    'healthchecks_input_result': HealthchecksInputResultCodes.values,
    'healthchecks_result': HealthchecksResultCodes.values,
    'notify_test_result': NotifyTestResultCodes.values,
    'github_input_result': GithubInputResultCodes.values,
    'github_archive_result': GithubArchiveResultCodes.values,
    // 🆕 v1.50(01 §58 · K473 · K476 · 미결 354 ⓐⓔ) — 원장 백업 바깥 올리기 · 받기 거부 5 · X1 옛 폰 4~9단계 바깥 재료 거부 4
    //    (엔진 글자 1:1 · 🔴 타입 이름 ≠ 엔진 · 있는 글자 재사용 = 새 등재 0 · 사전 도메인 사이 겹침 0)
    'backup_upload_result': BackupUploadResultCodes.values,
    'x1_plan_step_result': X1PlanStepResultCodes.values,
    // 🆕 v1.52(01 §60 · K494 · 미결 376) — X1 새 폰 받기 거부 3(엔진 core `X1ReceiveLocalCodes` 1:1 · 🔴 타입 이름 ≠ 엔진 ·
    //    사전 도메인 사이 겹침 0)
    'x1_plan_receive_result': X1PlanReceiveResultCodes.values,
    // 🆕 v1.54(01 §62 · K506 · 미결 427) — X1 비상 복원 거부 5(엔진 core `X1EmergencyRestoreCodes` 1:1 · 🔴 타입 이름 ≠ 엔진 ·
    //    사전 도메인 사이 겹침 0)
    'x1_emergency_restore_result': X1EmergencyRestoreResultCodes.values,
  };

  /// 전 도메인의 코드 합집합(중복 문자열은 한 번만 남는다).
  static final Set<String> all = <String>{
    for (final Set<String> codes in byDomain.values) ...codes,
  };

  /// 이 도메인이 사전에 있는가.
  static bool hasDomain(String domain) => byDomain.containsKey(domain);

  /// 어느 도메인에든 등재된 코드인가.
  static bool isRegistered(String code) => all.contains(code);

  /// 이 도메인에 등재된 코드인가. 도메인 자체가 없으면 false.
  static bool isRegisteredIn(String domain, String code) =>
      byDomain[domain]?.contains(code) ?? false;

  /// 이 코드가 속한 도메인 전부(중복 등재가 있으므로 **집합**을 돌려준다).
  static Set<String> domainsOf(String code) => <String>{
    for (final MapEntry<String, Set<String>> e in byDomain.entries)
      if (e.value.contains(code)) e.key,
  };

  /// 🔴 **미등록이면 실패한다** — 도메인을 지정한 조회(권장).
  ///
  /// 반환값은 입력 [code] 그대로이므로 파이프라인 안에서 그대로 쓸 수 있다.
  /// Throws [UnregisteredContractCodeError].
  static String requireRegisteredIn(String domain, String code) {
    if (!byDomain.containsKey(domain)) {
      throw UnregisteredContractCodeError(code, domain: domain);
    }
    if (!byDomain[domain]!.contains(code)) {
      throw UnregisteredContractCodeError(code, domain: domain);
    }
    return code;
  }

  /// 🔴 **미등록이면 실패한다** — 도메인을 모를 때의 전역 조회.
  ///
  /// 🔴 도메인을 아는 자리에서는 [requireRegisteredIn] 을 쓴다.
  /// 전역 조회는 «`flag_id` 자리에 알림 코드가 들어온 것»을 잡지 못한다.
  /// Throws [UnregisteredContractCodeError].
  static String requireRegistered(String code) {
    if (!all.contains(code)) {
      throw UnregisteredContractCodeError(code);
    }
    return code;
  }
}
