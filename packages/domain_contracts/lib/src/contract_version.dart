// 계약 버전 — 화면·픽스처·골든이 같은 계약을 보고 있는지 확인하는 단 하나의 값.
//
// 🔴 픽스처 봉투의 `meta.contract_version`(01 §5)과 같은 축이다. 한쪽만 올리면
//    C-1(뷰모델 골든)·C-15(픽스처↔DDL 정합)가 갈라진 채로 통과한다.
//
// ✅ **'1.0.0' 로 상향(2026-09-08 · G3 확정)** — 01 문서가 «상태: 확정 v1.0» 줄을 받는
//    바로 그 커밋이 이 값을 올리는 커밋이다(구 주석의 조건이 성립했다). 인벤토리 §10-1 의
//    「영역 E 첫 커밋은 올리지 않는다(보류)」는 그 커밋이 아니었다는 뜻이며, 지금 해제된다.
// 🔴 이 상수와 **전 픽스처 봉투**의 `meta.contract_version` 은 언제나 **같은 커밋에서 함께**
//    움직인다(1.0.0 상향 때 77개 · 1.1.0 상향 때 96개 · 1.2.0 상향 때 104개 · 1.3.0 상향 때 115개 ·
//    1.4.0 상향 때 122개 · 1.5.0 상향 때 126개 · 1.6.0 상향 때 135개 · 1.7.0 상향 때 141개 · 1.8.0 상향 때 159개 · 1.12.0 상향 때 174개 · 1.13.0 상향 때 176개 · 1.14.0 상향 때 176개 · 1.17.0 상향 때 240개 · 1.18.0 상향 때 248개 · 1.19.0 상향 때 256개 · 1.20.0 상향 때 271개 · 1.21.0 상향 때 283개 · 1.22.0 상향 때 298개 · 1.23.0 상향 때 305개 · 1.24.0 상향 때 322개 · 1.25.0 상향 때 339개 · 1.29.0 상향 때 365개 · 1.30.0 상향 때 365개 · 1.31.0 상향 때 367개 · 1.32.0 상향 때 375개 · 1.33.0 상향 때 390개 · 1.34.0 상향 때 390개 · 1.35.0 상향 때 393개 · 1.36.0 상향 때 393개 · 1.37.0 상향 때 398개 · 1.38.0 상향 때 398개 · 1.39.0 상향 때 402개 · 1.40.0 상향 때 402개 · 1.41.0 상향 때 402개) — 한쪽만 올리면 C-1·C-15 가
//    갈라진 채로 통과한다.
// 🆕 '1.2.0'(R2b 선행 M2 보강 · 01 §12) — 초안 포트 `DraftStore`·`DraftKind`·`DraftRecord`·입력 4종 ·
//    `JournalRepository.watchDecisionJournal`·`DecisionJournalVm` · 라우트 `journalRead`(41).
// 🆕 '1.3.0'(R10 선행 M2 보강 · 01 §13) — 성과 시리즈 표시 필드(`PerfPoint.xNormalized`·
//    `yNormalized`·`dateText`·`valueText` · `PerfSegment.startNormalized`·`endNormalized` ·
//    `PerfAxisTick` · `PerformanceSeries.seriesLabel`·`periodLabel`·`yTicks`·`unavailableLabel`) ·
//    `ReportArchiveRow.sectionLabel` · `DisclosureViewEvent.durationSec` 기본값 0 ·
//    `PerformanceRepository.series(range:)` nullable · 코드 `DisclosureSurfaceCodes`·
//    `GapReasonCodes.simExcluded` · 동작 링크 `AppNavActions.back`.
// 🆕 '1.4.0'(R11 선행 M2 보강 · 01 §14) — 입금 미리보기 `WhatIfApi.simulateDeposit({amountInput})` →
//    `DepositPreviewResult`(plan | 입력 거부 | 차단) · `PensionLimitVm` · `DepositPlan`·`OrderDraft`·
//    `SleeveAllocation` 표시 필드 · `ContributionSetting`/`MonthlyContributionVm.amountInputText` ·
//    `DepositRegistration(planId:)` 하나 · `DEPOSIT_REGISTER` 폰 전용(뷰어 4종) · 목표 경로
//    `PerformanceRepository.goalPath({yyyyMm})` · `GoalPathVm` 재설계(`GoalPathPoint` 폐기 ·
//    `PerfPoint` 재사용 · C-4 동시 금지 폐기) · `MonthlyReport.goalDeepLink` · 라우트
//    `reportGoalPath`(42) · 코드 `PlannerReasonCodes` · 받침대 `UnimplementedWhatIfApi`.
//    ⏸ S7-5(`WithdrawalPlan`)는 인출 규칙 결정(01 §8 미결 79) 뒤 첫 minor(번호는 그때 · 01 §14-15 · §15-3).
// 🆕 '1.5.0'(R12 선행 M2 보강 · 01 §15-3 · §8 미결 49) — 라우트 `journalRebalance`(43) ·
//    `RebalanceEvent.journalTimelineLink`·`detailDeepLink` · `JournalRebalanceScope` +
//    `JournalRepository.watchRebalanceScope` · `RebalanceRepository.watchEvent` · `watchEvents` 봉투
//    (`ListResult`) · 받침대 `UnimplementedRebalanceRepository` · 픽스처 122 → 126.
// 🆕 '1.6.0'(R12 선행 M2 보강 · 01 §15-4 · 발주자 결정 ①② 2026-10-07) — `S7-6a/b/c`·`S7-7`·`S7-10` 표시 계약:
//    `RebalancePreviewResult`(초안 | 차단) + `WhatIfApi.previewRebalance` 반환 · `ExecutionGapResult`
//    (리포트 | 빈·해당없음) + `ExecutionGapRepository.monthly({yyyyMm})` · `RebalanceRepository.watchEvents({range})`
//    (null = 전체 기간) · `PerformanceRepository.annualReview({year})`(null = 엔진 기본 연도) ·
//    `RebalanceEvent.thresholds`·`modeLabel`·`sectionLabel`(+ `asOf` = 관측 시각) · `RebalancePreview` 표시
//    필드 5 · `NextRebalanceVm.asOf`(+ 두 글자 nullable) · `AnnualReviewVm.yearLabel`·`afterTax`·
//    `afterTaxCounterfactual` · `AfterTaxLadder.referenceOnlyLabel` · `ExecutionGapReport.countLines`·
//    `correctionLines`(+ `complianceRateNormalized`·`modeAdviceLine` nullable) · `ThresholdCompare` →
//    `dto/common.dart`(이름·JSON 무변경) · 라우트 `ledgerExecutionGapMonth`·`rebalanceHistory`(45) ·
//    받침대 `UnimplementedExecutionGapRepository` · 픽스처 126 → 135(신설 9 · 개정 14 · 개명 1) —
//    🆕 tool/gen_r12_v16_fixtures.py(기준 542d13c 원문에서 멱등 생성).
// 🆕 '1.7.0'(J-4 선행 · 01 §16 · §8 미결 46 · 발주자 결정 2026-10-20 K1~K24 권고대로) — `J-4` 사후 blind 리뷰:
//    `BlindReviewChoice{score, label}`(선택지가 점수를 싣는다 · `BlindReviewScore` 필드 무변경) · `BlindReviewResult`
//    (채점 집행 뒤에만 · 금액 0 — K6) · `BlindReviewCard` +7(`titleText`·`contextChips`·`deviation`·
//    `journalStateLabel`·`journal`·`result`·`asOf`) · `BlindReviewQuestion.evidenceText` + `choices` 형 교체 ·
//    `JournalRepository.watchBlindReviewQueue({mode})`(봉투) · `watchBlindReviewCard(decisionId)` · 거부 코드
//    `BlindReviewRejectCodes`(`blind_review_reject`) · 받침대 2줄 · 라우트 45 그대로 · 픽스처 135 → 141(신설 6) —
//    🆕 tool/gen_j4_v17_fixtures.py(기준 76c2404 원문에서 멱등 생성).
// 🆕 '1.8.0'(R4 선행 · 01 §17 · 화면 ID `H6-*` · 발주자 결정 2026-10-20 K1~K5 · 2026-10-21 K14·K15·K16·K17·K27 권고대로) —
//    보유현황 `H6-1`~`H6-3` 표시 계약: `HoldingsRepository.watchHoldingsOverview({includePnl})` → `HoldingsOverviewVm`
//    (`HoldingsSleeveCard` · `HoldingsExternalSection` — 시스템 밖 행 = `ExternalHoldingRow` · K14) ·
//    `watchHoldingDetail(holdingId, {includePnl})` → `HoldingDetailVm`(손절선 = 기존 `StopLineNormalized` 글자 행 · K3) ·
//    `watchAllocation()` → `SleeveAllocationVm` · `HoldingRow` +7(`holdingId` · 표시 문자열 · 칩 · 링크) · `HoldingPnl` +2 ·
//    `SleeveAllocationRow` +7(밴드 축 `sleeveWeight`·`bandState`·`gauge` — 밴드 행 = B 만 · K27 · 비율 2 nullable) ·
//    🆕 `SleeveBandState` · `SleeveBandGauge` · `ExternalHoldingRow.quantityText` · 코드 `StopTierCodes`(`stop_tier`) ·
//    라우트 `holdingsOverview`·`holdingsDetail`·`holdingsAllocation`(48) · 받침대 `UnimplementedHoldingsRepository` ·
//    픽스처 141 → 159(신설 18 · 개정 3) — 🆕 tool/gen_h6_v18_fixtures.py(기준 f46e72f 원문에서 멱등 생성).
// 🆕 '1.9.0'(E9a · 단계 1b 마이그레이션 창 · 설계 13 §8 R19 · R20 · 발주자 결정 2026-10-21 추천안) —
//    스키마 v1 결정 반영: `ddl/*` = `mode` 3값 + 파일별 CHECK(`-- @sim` 태그 · `DEFAULT 'SIM'` 삭제) ·
//    명령 state 2표 8값(`NO_OPERATOR` 포함) · `CORPORATE_ACTION` 통합 · `dry_run` ⇔ `ExecPolicy` 파생 규칙 ·
//    수기 체결 `broker_order_no` NULL(+ CHECK) · `batch_e` 보관 · 🆕 [schemaVersion] = 1 · [hashFormatVersion] = 1 ·
//    `LedgerFile`(두 파일 · `application_id`) · `LedgerModeCheck` · `ledgerDdlFor`(SIM 판 파생) ·
//    C-15 열린 물음 2검사 → 등식 검사 · 픽스처 159(봉투 버전만 · 값 무변경).
// 🆕 '1.10.0'(E9a2 · X7 ㊲ · 설계 13 §8 R21 L1~L6 · 발주자 결정 2026-10-21 추천안) — 원장 사건:
//    `LedgerEventKind`(4) · `CorporateActionType`(분할·병합) · `CashFlowKind`(5) + `isExternal`(TWR 외부 흐름 =
//    입금·출금만) · `CommandKind.ledgerEventRecord` · `CommandApi.recordLedgerEvent(LedgerEventRecord)` ·
//    거부 코드 `LedgerEventRejectCodes`(`ledger_event_reject` 8) · 사유 코드 +5(`LEDGER_EVENT_*`) ·
//    `ddl/batch_f` = `ledger_event` 신설 + `cash_flow` 5값 재작성(+`source_event_id`) · `batch_d` 명령 kind +1 ·
//    받침대 1메서드 · 🆕 C-45 · 픽스처 159(봉투 버전만).
// 🆕 '1.11.0'(E7b0 · M3-2·M3-4 · 설계 13 §8 R22 D4·D5·D6·D14 · 발주자 결정 2026-10-21 추천안) — 실입금 등록:
//    거부 코드 `DepositRegisterRejectCodes`(`deposit_register_reject` 6 + 판정 순서 `precedence`) ·
//    사유 코드 `DEPOSIT_REGISTERED` · `ddl/batch_f` `cash_flow.account_alias`(계좌별 입금 행) ·
//    픽스처 `m7_deposit_register_receipts_4` → `_5`(`REJECTED` 1행 · 01 §8 미결 74 ✅) ·
//    판정 `depositReceiptViolations` → `testing.dart`(C-38 ⑨) · 픽스처 159(개명 1 · 봉투 버전).
// 🆕 '1.12.0'(R5·R13 선행 · 01 §21 · 발주자 확정 2026-10-22 — 🔴 8건 K9·K14·K18·K30·K35·K36·K46·K47 권고대로) —
//    X7 `A-1`~`A-4`·`L-3` + X5 `L-1`·`L-2` + `H-02` 리듬: 라우트 48 → 52(교체 2 `adviceFill`·`ledgerSelfReport` ·
//    신설 4 `adviceSkip`·`ledgerDiffs`·`ledgerRepairs`·`opsRhythm`) · `CommandApi` X7 3 인자 = 제출 DTO
//    (`ManualFillSubmission`·`AdviceSkipSubmission`·`SelfReportSubmission` — 파싱·맥락 = 구현 · K4) + `deferAdviceConfirm`
//    (`AdviceDeferConfirm` · `DEFER_ADVICE_CONFIRM` · K14 ⓐ) · `watchCommand` 구현 의무 ④(K42) · `CommandReceipt.retryCode`·
//    `retryLabel` · `SelfReportSession`·`SelfReportResult` + `watchSelfReportSession(yyyyMm, accountAlias)` · `SettingsActionId`
//    세션 2값(K9) · `AdviceItem` +7 · `AdviceAction.deepLink` · `AdviceInboxSummary` +4 · `ManualFillFormSpec` +5 ·
//    `SideOption`·`TradeDateOption` · `ReasonOption.deepLink` · `LedgerDiffRow` +8 · `LedgerRepairRow` +7 ·
//    `watchRepairs` · `OpsSummaryRepository.watchRhythm` · `OpsDailySummary.resumeLine` · 코드 `AdviceRejectCodes` 18 ·
//    `AdviceRetryCodes` · `ManualFillPrefillFields` · 받침대 +5 · 🆕 C-46·C-47 · 픽스처 159 → 174(신설 15 · 개정 22 ·
//    알림 등급 5행 — 미결 114) — 🆕 tool/gen_r5r13_v112_fixtures.py(기준 f54f602 원문에서 멱등 생성).
// 🆕 '1.13.0'(R13b 선행 · 01 §23 · 발주자 확정 2026-10-26 — 🔴 K1·K2·K7 권고대로) — `DiagnosticCell.level`
//    (`UiLevel` · 칸 색·아이콘 원천 · 해당 없음 = info · 파생 3쌍 blocked 0) · `DiagnosticsVm.headline` «늘 엔진 문장»
//    규약(주석) · 픽스처 174 → 176(신설 `m8/recon_board_ok`·`m8/ops_home_advice_suppressed_due` · 개정
//    `m8/recon_board_diff` · 등록부 m8 `advice_summary` extras 3) · C-47 ⑩⑪ — 🆕 tool/gen_r13b_v113_fixtures.py
//    (기준 fc25f77 원문에서 멱등 생성). 🔵 13 §8 R25 G7 의 E8a «1.13.0» 은 1.14.0 으로 민다(K1).
// 🆕 '1.14.0'(E8a · M1-7 데이터 어댑터 · 설계 13 §8 R23 D7·D8 · R24 B4·B5 · R25 G1~G8 — 발주자 «권고안대로» ·
//    '1.13.0'(R13b 선행 2 · PR #72 `638fca4`) 위로 다시 올렸다 — 13 §8 R25 G7·G8) —
//    `MarketDataSource`(시세·지표 원천 6값) · `GapReasonCodes` +5(`MISSING_ROW`·`NON_POSITIVE_PRICE`·`NEGATIVE_VOLUME`·
//    `PRICE_JUMP`·`CALENDAR_SUSPECT` — `data_gap.reason_code`) · 🆕 `ddl/batch_g_market_data.sql`(`market_series`·`fetch_log`
//    신설 · `daily_prices` += `source`·`fetched_at` · `regime_score_daily` += `source` · 스키마 v1 한 판) · `data_gap.dataset`
//    주석 += macro·regime·calendar · 🆕 C-48 · C-15 축 +3 · 픽스처 176(봉투 버전만).
// 🆕 '1.15.0'(R14 선행 · 01 §24 · 발주자 결정 2026-10-30 ①~④ · K1~K23) — 알림 센터·상세·워치독 표시 계약:
//    `AlertCenterVm`·`AlertSection`·`AlertDetailVm` · `AlertItem` +3(`raisedAtText`·`groupedText`·`detailDeepLink`) ·
//    `AlertRepository.watchCenter({required bool p0Only})`·`watchAlert(alertId)`(추가형 · `watchInbox` 무변경) ·
//    `CommandApi.acknowledgeAlert(String alertId)`(인자 교체 · 와이어 `AlertAck` 무변경) · 라우트 `alertsInbox`·`alertDetail`(54) ·
//    `WatchdogBoardVm` · `watchWatchdog()` 반환 교체 · `WatchdogCheck` − `slug` + `checkId` + `level` · 받침대
//    `UnimplementedAlertRepository`·`UnimplementedOpsStatusRepository` · 🆕 C-49 · 픽스처 176 → 187(신설 11 · 개정 5) —
//    🆕 tool/gen_r14_v115_fixtures.py(기준 1bb1a84 원문에서 멱등 생성).
// 🆕 '1.16.0'(R15 선행 · 01 §25 · 발주자 결정 2026-11-03 ①~④ · K1~K35) — X3 온보딩 위저드 표시·동작 계약:
//    `dto/onboarding.dart` VM 7(`OnboardingStartVm`·`OnboardingModeChoiceVm`·`OnboardingStepsVm`·`OnboardingStepDetailVm`·
//    `OnboardingFinishVm`·`RestartVm`·`PairingVm`) + 부품 5 · `OnboardingStep` +6(`requirementLabel` 등) ·
//    `OnboardingRepository` +6(추가형) · 🆕 `PairingRepository` · `SettingsActionId.onboardingDryRunStart` · args 화이트리스트 ·
//    라우트 64(온보딩 6 · `ledgerSimOpening` · `m5SimOpeningCash` · X1 2) · 사전 3축(`OnboardingResultCodes`·`BrokerRawCodes`·
//    `OnboardingSlotIds`) · 받침대 2 · 🆕 C-50 · 픽스처 187 → 219(신설 32 · 개정 6) — 🆕 tool/gen_r15_v116_fixtures.py
//    (기준 267e867 원문에서 멱등 생성). 엔진 다음 계약 판 = 1.17.0(E10 D11 4건 · 06 변경 이력) — 🆕 v1.17 이 R16 선행과
//    한 판으로 실었다(아래).
// 🆕 '1.17.0'(R16 선행 + 엔진 E10 D11 · 01 §26 · 발주자 결정 2026-11-04 ①~④ · K1~K33) — M8 장애·DR·핸드북·기기 리스크 표시 계약:
//    `dto/incident.dart`(`IncidentBanner`·`IncidentBannerVm` · `RunbookIndexVm`·`RunbookRow`·`RunbookVm`·`RunbookStep` · `EmergencyCardVm`) ·
//    enum `IncidentKind`·`HandbookEntryState` · 핸드북 추가형(`state`·`stateLabel`·`deepLink`·`children` · `outdatedNotice` ·
//    `missingLabel` · `asOf?` · `HandbookLiveValue`) · `DeviceRiskItem`·`DeviceRiskVm` · 🆕 `IncidentRepository`·`RunbookRepository`·
//    `HandbookRepository` · `OpsStatusRepository.watchDeviceRisk`(추가형) · 라우트 69 · `OpsSlotIds` · 받침대 3 + 1 · 🆕 C-51 ·
//    🔴 엔진 D11 4건(R31 체결 키 주석 · `JournalStatus.expired` · `AlertCodes.staleOrdersHeld` · PREVENTED 근거 = `JournalReasonCodes`) ·
//    픽스처 219 → 240(신설 21 · 개정 3) — 🆕 tool/gen_r16_v117_fixtures.py(기준 = M2 밑동 원문에서 멱등 생성).
//    엔진 다음 계약 판 = 1.18.0(13 §8 R55 E13i1·i2 · E11d X12 등 «계약 창» 몫 · 06 변경 이력) — 🆕 v1.18 이 R6 선행과
//    한 판으로 엔진 등재형 7 을 실었다 · E13i1·i2 등 나머지 = 1.19.0(아래).
// 🆕 '1.18.0'(R6 선행 + 엔진 등재형 7 · 01 §27 · 발주자 결정 2026-11-13 Q1~Q4 · K-a~K-z) — M9 S01 설정 홈 · S07 연결 관리 표시·동작 계약:
//    `SettingsHomeVm` 교체(`statusChip`·`annualReviewLink`·`groups`·`asOf`) · 🆕 `SettingsGroup`·`EngineStatusChip`·enum `SettingTier` ·
//    `SettingsCard` += `attentionText` − `actionAvailable` · `ConnectionsVm` += `lockedLabel` · `ConnectionRow` += `detailLine`·`level`·
//    `actions`·`channelPicker` − `actionAvailable` · 🆕 `NotifyChannelCard`·`NotifyChannelOption` · `typedef SettingsActionCall` ·
//    `SettingsActionId.notifyChannelSelect` · 🆕 `SettingsRepository` · 라우트 80(M9 11) · 사전 3(`connection_target`·`notify_channel`·
//    `settings_result`) · 받침대 1 · 🆕 C-52 · 🔴 엔진 등재형 7(`AlertCodes.safety` 3 · `resume` 3 · `JournalReasonCodes.leaseInvalid`) ·
//    픽스처 240 → 248(신설 8 · 개정 1 — `incident_token_expired` 바인딩) — 🆕 tool/gen_r6_v118_fixtures.py(기준 = M2 밑동 원문에서 멱등).
//    엔진 다음 계약 판 = 1.19.0(13 §8 R55 E13i1·i2 · E14i 재개 VM · E11d X12 등 + R6c S05 `OperationsVm` · 06 변경 이력) —
//    🆕 v1.19 가 R6c 선행과 한 판으로 E15i 굳은 몫을 실었다 · E13i·E14i 등 = 1.20.0(아래).
// 🆕 '1.19.0'(R6c 선행 + 엔진 E15i 굳은 몫 · 01 §28 · 발주자 위임 2026-11-14 — 권고대로 · K1~K26) — M9 S05 운용 관리 표시·동작 계약:
//    🆕 dto/operations.dart — `OperationsVm`·`RunModeCard`·`SimTrialCard`·`SimTrialCheck`·`RampBoard`·`RampCondition`·`JobRow`·
//    `EngineControl`·`UpdateGateCard` · `OperatingModeView` += `switchActions` · `SafetyState` += `holds` · `RampLevel` 주석(L0 미발행) ·
//    `SettingsRepository.watchOperations` · 🆕 `SettingsActionId.runtimeLivePromotion` · S05 args 5 · 사전 +7(`engine_stop_reason` ·
//    `sim_trial_item` · `sim_trial_state` · `live_observation_block` · `live_promotion_result` · `mode_startup` · `sim_opening_result`) ·
//    `SettingsResultCodes` +2 · `DecisionReasonCodes` += `LIVE_EXECUTE_PROMOTION`(엔진 E15e2 #161) ·
//    받침대 메서드 1 · 🆕 C-53 · 픽스처 248 → 256(신설 8) — 🆕 tool/gen_r6c_v119_fixtures.py(기준 = M2 밑동 원문에서 멱등).
//    엔진 다음 계약 판 = 1.20.0(E13i1 `SafetyActions`·거부 코드·라우트 3·`GaugeCodes`·생체 포트 · E13i2 VM · E14i 코드·동작·`ResumeGateVm` ·
//    fill-origin · `simToAuto` 표본 · 픽스처 정정 F1~F8 · 이름 붙은 알림 — 06 변경 이력 «2026-11-14 · 계약 v1.19») —
//    🆕 v1.20 이 R7 선행 + 겹침 몫으로 번호를 가져갔다 · 엔진 덩어리 = 1.21.0(아래).
// 🆕 '1.20.0'(R7 선행 + 엔진 겹침 몫 · 01 §29 · 발주자 위임 2026-11-14 — 권고대로 · K1~K39) — M9 S02 증권사 키 · S06 기기·접근 · S03 계좌 매핑 표시·동작 계약:
//    `CredentialListVm` += `modeNotice`·`leakRunbookLink`·`lockedLabel`·`asOf` · `CredentialCardVm` += `level`·`lastVerifiedText`·`requirementLabel`·
//    `whyLine`·`sealLabel`·`credentialSlotId`·`verifyAction`·`rotateLink`(키 조각 0 · 1단) · `DeviceAccessVm` += `leaseLevel`·`leaseEpochText`·
//    `migrationLink`·`pairing`·`emptyLabel`·`lockedLabel` · `DeviceRow` += `level`·`revokeAction`·`revokeConfirmText` · 🆕 `PairingTicketCard` ·
//    🆕 dto/accounts.dart — `AccountMappingVm`·`AccountRow`·`SleeveMappingRow`·`AccountMappingOption`(K39 — v1.12 `AccountOption` 과 이름 겹침 회피) ·
//    `SettingsRepository.watchCredentials`·`watchAccountMapping` · 라우트 81(`m4KeyRotation`) · R7 args 5 · 사전 +2(`credential_kind` — 엔진
//    `KisKeySet.wire` 겹침 · `settings_slot`) · `SettingsResultCodes` +3 · 받침대 메서드 2 · 🆕 C-54 · 픽스처 256 → 271(신설 15 · 개정 1 —
//    온보딩 `KIS_MOCK` → `KIS_PAPER`) — 🆕 tool/gen_r7_v120_fixtures.py(기준 = M2 밑동 원문에서 멱등 생성).
//    엔진 다음 계약 판 = 1.21.0(E15i 코드 등재 모음 · E13i1 `SafetyActions`·거부 코드·라우트 3·`GaugeCodes`·생체 포트 · E13i2 VM · E14i ·
//    E16i(13 R112 D21) · fill-origin · `simToAuto` 표본 · 픽스처 정정 F1~F8 · 이름 붙은 알림 — 창 = R7a 병합 뒤 · R7b 발송 전 ·
//    06 변경 이력 «2026-11-15 · 계약 v1.20») — 🆕 v1.21 이 포트·킬스위치·서약 몫을 실었다 · 나머지 = 1.22.0 · 1.23.0+(아래).
// 🆕 '1.21.0'(엔진 예고 1/2 · 01 §30 · 발주자 위임 2026-11-14 — 권고대로 · K1~K47) — M5 안전 쓰기 포트 + 체험 길:
//    🆕 commands/safety_actions.dart — `SafetyActions`(넷째 쓰기 창구 · 폰 전용 · `ui_safety` 만 · 표면 run·runKillResumeItem·
//    runPledge·watch) · `SafetyActionResult` · `SafetyActionCall` · `KillResumeItemSubmission` · `PledgeSubmission` ·
//    🆕 `SafetyActionId`(KILL_SWITCH_RESUME · PLEDGE_WRITE · PLEDGE_EDIT — run 화이트리스트 0) · `KillChecklistAck` += `activation` ·
//    🆕 `KillActivationRecord` · 열거 4(`KillActivationReason` · `KillActivationScope` · `KillResumeScenario` · `KillResumeCondition`) ·
//    🆕 dto/safety_gate.dart — `KillResumeGateVm`·`KillResumeItemRow`·`KillResumeChoice`·`PledgeVm` · 창구 2(`KillSwitchGateRepository` ·
//    `PledgeRepository`) · 라우트 84(`m5StoppedDecision`·`m5Pledge`·`m5RuleChangeGate`) · 사전 +4(`kill_switch_result` 12 ·
//    `safety_common_result` 2 · `pledge_result` 6 · `gauge` 4) · 받침대 3 · 🆕 C-55 · C-16 정정 · 픽스처 271 → 283(신설 12 · 개정 1 —
//    F3 `safety_states` L0 → L1) — 🆕 tool/gen_v121_fixtures.py(기준 = M2 밑동 원문에서 멱등 생성).
//    엔진 다음 계약 판 = 1.22.0(E13 나머지 — STOPPED·postmortem·개입·규칙 변경·재량·RECON 해제 · 사다리 · E14i 전량 ·
//    E15i 남은 굳은 몫(simToAuto 코드·단계·세션·결정 사유·위저드 동작·표본·가상 체결·모드 표지) · fill-origin · `resume_mode` · F8 ·
//    01 §6-7 — 창 = R7b 병합 뒤 · R7c 발송 전) · 1.23.0+(E16i · 엔진 문구 0 VM 3 · 이름 없는 알림 · 승격 세션 종류 ·
//    PNG 흔드는 F1·F2·F4~F7 — 굳는 대로) · 06 변경 이력 «2026-11-15 · 계약 판 나눔» — 🆕 v1.22 가 1.22.0 몫을 실었다 ·
//    나머지 = 1.23.0+(아래).
// 🆕 '1.22.0'(엔진 예고 2/2 · 01 §31 · 발주자 위임 2026-11-14 — 권고대로 · K48~K71) — M5 나머지 + X2 재개 + simToAuto + DDL 글자:
//    `SafetyActionId` +8(STOPPED_DECISION · INCIDENT_POSTMORTEM · RECON_CLEAR · INTERVENTION_STEP · DISCRETION_ADJUST ·
//    RULE_CHANGE_CANCEL · RULE_CHANGE_APPROVE · SEASONAL_WINDOW_CHOICE) · `SafetyActions` 표면 8(+ runStoppedDecision · runPostmortem ·
//    runRuleChangeApproval · runDiscretionAdjust · run 화이트리스트 4) · 제출 DTO 4 · 열거 3(`StoppedDecisionChoice` · `InterventionStepOutcome` ·
//    `SeasonalEntryChoice` — 🔴 타입 이름 ≠ 엔진) · 🆕 `BreakerLadderVm` · `ResumeGateVm` + 창구 2 · 받침대 3 · 사전 +12(E13 5 · E14i 3 ·
//    E15i 4) + 확장 4(`PlannedWorkKindCodes` · `GapReasonCodes` · `DecisionReasonCodes` · `BrokerRawCodes`) · `ModeMarkerText` ·
//    `SettingsActionId` handover +3 · 🆕 `KillChecklistSubmission`(`confirmKillChecklist` 인자 교체 — 미결 183 ⓐ) ·
//    `LedgerModeCheck.fillOrigin`(⏸ 태그 줄 = 엔진 재생성 PR) · DDL `resume_run_mirror.resume_mode` · 🆕 C-56 · 픽스처 283 → 298
//    (신설 15 · 개정 2 — F8 `resume_report_1` · `m9/handover_states` SIM_TO_AUTO) — 🆕 tool/gen_v122_fixtures.py.
//    엔진 다음 계약 판 = 1.23.0+(E16i · 엔진 문구 0 VM 3 · 이름 없는 알림 · 승격 세션 종류 · PNG 흔드는 F1·F2·F4~F7 ·
//    M5-1 폼 VM(미결 186) · M5-11 위저드 VM(미결 187) · `RuleChangeCategory` · postmortem·재량 원천 VM(미결 188) — 굳는 대로) ·
//    06 변경 이력 «2026-11-17 · 계약 v1.22» — 🆕 1.23.0 은 R8a 월 납입 몫이 가져갔다 · 엔진 예약 = 1.24.0+(아래).
// 🆕 '1.23.0'(R8a 선행 · 01 §32 · 발주자 위임 2026-11-14 — 권고대로 · K74~K103) — M9 `S13` 월 납입 설정:
//    `MonthlyContributionVm` 추가형(asOf · lockedLabel · changeLabel · editable = ui 미참조 표식) · 🆕 `SettingsRepository.watchContribution()` ·
//    🆕 `ContributionUpdateSubmission{amountInput 원문}` + `SettingsActions.runContributionUpdate`(표면 run·runContributionUpdate·watch — C-7) ·
//    🆕 `ContributionResultCodes` 6(엔진 `ContributionRejectCodes` 7 − 공용 `TRUSTED_TIME_UNKNOWN` · 🔴 타입 이름 ≠ 엔진) · 받침대 +2 ·
//    🆕 C-57 · 픽스처 298 → 305(신설 7 — `m9/monthly_contribution*` 6 · `m9/contribution_action_results`) — 🆕 tool/gen_r8_v123_fixtures.py.
//    다음 판 = 1.24.0(S04 창 — 엔진 결정 대기 01 §8 미결 190~194 · 엔진 예약 E16i · 엔진 문구 0 VM 3 · 이름 없는 알림 · 승격 세션 종류 ·
//    PNG 흔드는 F1·F2·F4~F7 · M5-1 폼 VM(미결 186) · M5-11 위저드 VM(미결 187) · `RuleChangeCategory` · E13 원천 VM(미결 188) 중
//    먼저 굳는 쪽 · 나머지 = 그 다음 번호) · 06 변경 이력 «2026-11-17 · 계약 v1.23» — 🆕 1.24.0 은 R9 세 화면 몫이 가져갔다 ·
//    나머지 = 1.25.0+(아래).
// 🆕 '1.24.0'(R9 선행 · 01 §33 · 발주자 위임 2026-11-14 — 권고대로 · K104~K143) — M9 `S09` 백업·복원 · `S10` 진단 · `S12` 연간 리뷰 목차:
//    `BackupVm` 교체(소비자 0) + 🆕 `RestorePointRow` · 🆕 `DiagnosticsScreenVm` + `SelfTestCard`(감싸개 — `DiagnosticsVm` 무변경) +
//    🆕 `SettingsRepository.watchDiagnosticsScreen()` · 🆕 `AnnualReviewIndexVm`(`OpsStatusRepository.watchAnnualReview` 반환 교체 · 이름 그대로 ·
//    세후·수치 칸 0) · args `backupRunNow`·`selftestGoldenRun`·`selftestIntegrityRun` = `{}` · 🆕 `BackupResultCodes` 8(`take` 경로) ·
//    `LedgerIntegrityResultCodes` 7(E13c1 · 🔴 타입 이름 ≠ 엔진) · C-5 도메인 간 중복 +2 · 받침대 · 🆕 C-58 · 픽스처 305 → 322(신설 17) —
//    🆕 tool/gen_r9_v124_fixtures.py. 🔴 S08(X4) · S11 = 이 판 0(⏸ R9d · R9e).
//    다음 판 = 1.25.0(E16i 나머지 + E16j 화면 · S04 창(01 §8 미결 190~194) · E13i2 VM 3 · 이름 없는 알림 · 승격 세션 종류 ·
//    PNG 흔드는 F1·F2·F4~F7 · M5-1 폼 VM(미결 186) · M5-11 위저드 VM(미결 187) · `RuleChangeCategory` · E13 원천 VM(미결 188) 중
//    먼저 굳는 쪽 · 나머지 = 그 다음 번호) · 06 변경 이력 «2026-11-18 · 계약 v1.24».
// 🆕 '1.25.0'(트랙 B 선행 · 01 §34 · 발주자 위임 2026-11-14 — 권고대로 · K144~K165) — 모의 체험 ④ X2 재개 · ⑤ 킬스위치 필수 화면:
//    🆕 `M5-1` `KillSwitchScreenVm`(+ `KillCancelRow` · 발동 뒤 기록 폼 `KillActivationFormVm`·`KillActivationItemRow`·`KillActivationChoice` —
//    01 §8 미결 186 닫음) · `KillSwitchGateRepository.watchKillSwitch()` · 🆕 `M5-5` `BlockBoardVm`·`BlockBoardRow` + 🆕 `BlockBoardRepository`
//    (사다리 `M5-4` · 게이지 `M5-7` 감싸기) · 🆕 X2 `ResumeReportVm` + `ResumeGateRepository.watchReport()`(`ResumeReport` 무변경) ·
//    `CommandApi.activateKillSwitch()` 인자 0(화면 기기 id·사유 0) · 🆕 `KillCancelOutcomeCodes` 5(엔진 wire · 🔴 타입 이름 ≠ 엔진) ·
//    `OpsSlotIds.killSwitch` · 받침대 · 🆕 C-59 · 픽스처 322 → 339(신설 17) — 🆕 tool/gen_trackb_v125_fixtures.py.
//    다음 판 = 1.26.0(M5-11 위저드 VM(미결 187 · 01-08 전 창) · RECON 해제 동작·E13 원천 VM(188 남은 몫) · E13i2 VM 3 ·
//    E16i 나머지 + E16j · S04 창(190~194) · 이름 없는 알림 · 승격 세션 종류 · PNG F1·F2·F4~F7 · `RuleChangeCategory` 중
//    먼저 굳는 쪽 · 나머지 = 그 다음 번호) · 06 변경 이력 «2026-11-19 · 계약 v1.25».
// 🆕 '1.26.0'(트랙 C 선행 · 01 §35 · 발주자 위임 2026-11-14 — 권고대로 · K166~K186) — 실전 커밋 필수 3묶음 + 사전 저널 꼴:
//    🆕 `M5-11` `HandoverWizardVm`·`HandoverWizardStepRow`(`HandoverStep` 감싸기 · 동작 = 기존 `SettingsActionId` · 세션 id = 엔진이 args 에 ·
//    01 §8 미결 187 닫음) + 🆕 `HandoverRepository.watchWizard()` · `handoverStatus` = 같은 본문(C-33 소유 +1) ·
//    🔴 SAF-405 첫 승인 최소판 `M5-9` 🆕 `RuleChangeGateVm`·`RuleChangeCandidateRow`·`RuleChangeQueueRow` + 🆕 `RuleChangeGateRepository` ·
//    🆕 `SafetyActionId.ruleChangeRequest` · `RuleChangeRequestSubmission` · `SafetyActions.runRuleChangeRequest`(냉각 30일·SAF-405 무변경) ·
//    🔴 RECON 해제 `BlockBoardRow.reconClear`(추가형) · 🆕 `ReconClearForm`·`ReconOriginChoice` · `ReconClearSubmission` ·
//    `SafetyActions.runReconClear`(표면 8 → 10) · `run` 화이트리스트에서 `reconClear` 뺌 · 🆕 `ReconClearResultCodes` 3(엔진 예고) ·
//    사전 저널 꼴 ⓐ(제출 DTO 3필드 + 구현이 id + 한 트랜잭션) · 받침대 +2 · 🆕 C-60 · 픽스처 339 → 359(신설 20) —
//    🆕 tool/gen_trackc_v126_fixtures.py.
//    다음 판 = 1.27.0(서약 편집(01 §8 미결 208 뒤) · 규칙 변경 CHANGELOG · `RuleChangeCategory` · 둘째 승인부터 창·DD 글자 · 개입 ·
//    재량 · postmortem 목록 · M5-3 STOPPED VM · `SIM_TO_AUTO_CONFIG_NOT_APPROVED` 등재 · S04 보기 VM(192 뒤) · E16i/E16j ·
//    이름 없는 알림 · PNG F1·F2·F4~F7 중 먼저 굳는 쪽 · 나머지 = 그 다음 번호) · 06 변경 이력 «2026-11-20 · 계약 v1.26».
// 🆕 '1.27.0'(E3d 계약 창 · 01 §36 · 발주자 위임 2026-11-14 — 권고대로 · K187~K195) — 엔진 등재 대기 알림 5 등재(`kAlertLevels` 표 밖 0):
//    🆕 `AlertCodes.safetyWarn` 4(`DEFENSIVE_FLOOR_BREACHED` · `GOLD_SHARE_HIGH` · `FINANCIAL_INCOME_CAP_EXCEEDED` · `KRW_LIQUIDITY_LOW` —
//    04 §1 Level 3 · §5-3 v2.46 · 엔진 E3d) · 🆕 `AlertCodes.derivedSync` 1(`DERIVED_FORK` — 04 §5-3 v2.45 · E16i 의 알림 몫만) ·
//    `values` 31 → 36 · 등급 = 주석 «잠정»(등급 사전 0 조문 그대로) · SAF-307 «초과 일수» = 계약 칸 0(월간 리포트 `D2_ALLOCATION`
//    메모 = 엔진 문자열 · 13항목 불변 C-25 · 01 §8 미결 209) · 🆕 C-61 · 픽스처 359 → 360(신설 1) — 🆕 tool/gen_e3d_v127_fixtures.py.
//    다음 판 = 1.28.0(v1.26 예고 «다음 판 = 1.27.0» 목록을 그대로 이어받는다 — 서약 편집(미결 208 뒤) · 규칙 변경 CHANGELOG ·
//    `RuleChangeCategory` · 둘째 승인부터 창·DD 글자 · 개입 · 재량 · postmortem 목록 · M5-3 STOPPED VM ·
//    `SIM_TO_AUTO_CONFIG_NOT_APPROVED` 등재 · S04 보기 VM(192 뒤) · E16i 나머지/E16j · 이름 없는 알림 · PNG F1·F2·F4~F7 중
//    먼저 굳는 쪽 · 나머지 = 그 다음 번호) · 06 변경 이력 «2026-11-20 · 계약 v1.27».
// 🆕 '1.28.0'(S04 첫 판 · 01 §37 · 발주자 위임 2026-11-14 — 권고대로 · K196~K207) — M9 `S04` 배분 화면 보기 전용:
//    🆕 `AllocationEditorVm`·`AllocationProfileCard`·`AllocationReadOnlySection`·`AllocationReadOnlyRow`(엔진 `AllocationView` 칸 1:1 ·
//    판정·잠김·빈 칸 0) · 🆕 `SettingsRepository.watchAllocationEditor()`(폰 · 뷰어) · 🆕 `AllocationRowCodes` 10(`allocation_row`) ·
//    🆕 `AllocationReadModelColumns` 7(`rm_config_view` 배분 열 · 01 §6-4 · 🔴 타입 이름 ≠ 엔진) · 받침대 +1 · 🆕 C-62 ·
//    픽스처 360 → 362(신설 2 — `m9/allocation_editor` · `_stale`) — 🆕 tool/gen_s04_v128_fixtures.py.
//    다음 판 = 1.29.0(v1.27 예약 목록 그대로 — 서약 편집(미결 208 뒤) · 규칙 변경 CHANGELOG · `RuleChangeCategory` · 둘째 승인부터 창·DD 글자 ·
//    개입 · 재량 · postmortem 목록 · M5-3 VM · `SIM_TO_AUTO_CONFIG_NOT_APPROVED` 등재 · S04 편집기 판(미결 190 · 191 · 194) · E16i/E16j ·
//    이름 없는 알림 · PNG F1·F2·F4~F7 중 먼저 굳는 쪽) · 06 변경 이력 «2026-11-20 · 계약 v1.28».
// 🆕 '1.29.0'(E11k-b 계약 창 · 01 §39 · 발주자 위임 2026-11-14 — 권고대로 · K223~K236 · 🔴 E16i 사전(01 §38)보다 먼저 —
//    12-08 SAF-405 첫 승인 요청 창 전 신뢰 시각) — Supabase 연결 · 신뢰 시각 · 리스:
//    🆕 `OnboardingSlotIds.supabaseConnect` = `SECRET_SUPABASE_CONNECT`(o_07 ② · 검증 = 기존 `connectionTest{target: SUPABASE}` · 1단 — 통과 = 금고) ·
//    🆕 `labels/supabase_codes.dart` `SupabaseInputResultCodes` 6 · `SupabaseTimeResultCodes` 8(엔진 enum 1:1 · 와이어 = 계약) ·
//    `LeaseRpcResultCodes` 5(`LEASE_INVALID` = v1.18 `JournalReasonCodes` 한 벌 · 새 사전 0) · 🆕 `schema/supabase_rpc.dart`
//    리스 RPC 표(이름 3 · 인자 5 · 반환 칸 3 · 🔴 `server_now` 0) · DDL `app_device.auth_uid`(D5) · RPC 서명 주석 · R-01 로그인 주석 정정 ·
//    🔴 o_07 VERIFIED = 쓰기-읽기 왕복 뒤(첫 판 = `IN_PROGRESS` 중간 상태) · 알림 · config 키 = 엔진 E11k-f 제안 뒤 · 🆕 C-64 ·
//    픽스처 363 → 365(신설 2 — `m8/onboarding_step_detail_supabase` · `m8/onboarding_supabase_connect_results`) —
//    🆕 tool/gen_e11k_v129_fixtures.py.
//    다음 판 = 1.30.0(🔴 E16i 계약 창 — 01 §38 · 설계 끝 · 이 판 병합 뒤 번호만 1.30.0) · 그다음 = E16j 화면 계약(01 §8 미결 211) ·
//    v1.28 예약 목록 나머지 · 06 변경 이력 «2026-11-2x · 계약 v1.29».
// 🆕 '1.30.0'(E16i 계약 창 · 01 §38 · 발주자 위임 2026-11-14 — 권고대로 · K209~K222 · 설계가 v1.29 보다 먼저 · 번호 = 병합 차례) —
//    X1 기기 이전 · X5 정정의 엔진 글자 사전: 🆕 `labels/migration_codes.dart` 21무리 · `labels/repair_codes.dart` 4무리 = 상수 103
//    (거부 · 막음 44 · 열거 글자 59 · 엔진 1:1 − 공용 `TRUSTED_TIME_UNKNOWN` − `BackupResultCodes` 한 벌 · 🔴 타입 이름 ≠ 엔진) ·
//    `byDomain` 76 → 101 · 🆕 `SafetyHoldCodes` `MIGRATION_IN_PROGRESS`(표시 hold) · C-5 문서 중복 7 → 15 · 🆕 C-63 · 엔진 대조 시험 2 ·
//    DTO · VM · 창구 · 라우트 0 · 픽스처 365 그대로(신설 0 · 버전 줄만) — 🆕 tool/gen_e16i_v130_fixtures.py.
//    다음 판 = 1.31.0(🔴 첫 후보 = E16j 화면 계약 — VM · 정정 명령 · 라우트 인자 · 01 §8 미결 211 · 그 밖 v1.28 예약 목록 그대로) ·
//    06 변경 이력 «2026-11-2x · 계약 v1.30».
// 🆕 '1.31.0'(E11k-d2 계약 창 · 01 §40 · 발주자 위임 2026-11-14 — 권고대로 · K237~K246) — o_07 ③ Supabase 로그인:
//    🆕 `OnboardingSlotIds.supabaseLogin` = `SECRET_SUPABASE_LOGIN`(② 통과 뒤 같은 단계에서 ② 슬롯 대신 · VM 칸 추가 0) ·
//    🆕 `SettingsActionId.supabaseSignIn`(`SUPABASE_SIGN_IN` · args `{}` · 1단 — 통과 = 새로고침 토큰 금고) ·
//    🆕 `SupabaseAuthResultCodes` 6(`supabase_auth_result` · 엔진 `SupabaseAuthFailure` 12 가운데 고유 6 · 전송 6 = `SupabaseTimeResultCodes` 한 벌) ·
//    🔴 o_07 VERIFIED = 쓰기-읽기 왕복 뒤(로그인 통과 = 여전히 `IN_PROGRESS`) · 로그아웃 노출 = 0(미결 216) · 🆕 C-65 ·
//    픽스처 365 → 367(신설 2 — `m8/onboarding_step_detail_supabase_login` · `m8/onboarding_supabase_signin_results`) —
//    🆕 tool/gen_e11k_d2_v131_fixtures.py.
//    다음 판 = 1.32.0(🔴 첫 후보 = E16j 화면 계약 — 01 §8 미결 211 · 그 밖 v1.28 예약 목록 그대로) · 06 변경 이력 «2026-11-2x · 계약 v1.31».
// 🆕 '1.32.0'(E16j-a 계약 창 · 01 §41 · 발주자 위임 2026-11-14 — 권고대로 · K247~K263) — X5 정정 마법사(E16j 나눔 a · X1 = 1.33.0):
//    🆕 `RepairWizardVm` · `RepairOriginChoice` · `RepairStageRow` · `RepairCorrectionForm` · `RepairFillChoice`(`dto/repair.dart`) ·
//    🆕 `RepairWizardRepository.watchRepair({targetId})` · 🆕 라우트 `x5RepairTarget`(`/:targetId` · 84 → 85 · 허브 `x5RepairWizard` 그대로) ·
//    `SafetyActions` +3(`runRepairCorrect` · `runRepairBaseline` · `runInterventionJournal`) + 제출 DTO 3 · `SafetyActionId` +4
//    (`repairAccept` = `run{diff_id}` 화이트리스트 · 나머지 = 결과 id) · 🆕 `BaselineApplyResultCodes` 1 · 받침대 +4 · op stub 3 · 🆕 C-66 ·
//    픽스처 367 → 375(신설 8 — 🆕 폴더 `x5/`) — 🆕 tool/gen_e16j_a_v132_fixtures.py · 🔴 엔진 결속 · 후보 · 재대사 · VM 생산 = 미결 217.
//    다음 판 = 1.33.0(🔴 첫 후보 = E16j-b X1 화면 계약 — 미결 211 남은 몫 · 그 밖 v1.28 예약 목록 그대로) · 06 변경 이력 «2026-11-2x · 계약 v1.32».
// 🆕 '1.33.0'(E16j-b 계약 창 · 01 §42 · 발주자 위임 2026-11-14 — 권고대로 · K264~K281) — X1 기기 이전 화면(미결 211 닫음):
//    🆕 `X1PlanWizardVm` · `X1RecoveryVm` · `X1StepRow` · `X1TicketCard` · `X1FencingCard` · `X1ReissueRow` · `X1RestoreCard` · `X1GateCard`
//    (`dto/migration.dart` · D-03 = `EmergencyCardVm` 재사용) · 🆕 `MigrationRepository`(3 스트림) · 라우트 신설 0 · 인자 0(주석 정정만) ·
//    `SafetyActionId` +6(`x1PlanStart` · `x1PlanStep` · `x1PlanAbort` · `x1EmergencyStart` · `x1ReissueRecord` · `x1RecoveryStep` — 전부 `run`
//    화이트리스트 · 표면 무변경) · 🆕 `X1SlotIds` 4(`x1_slot`) · 받침대 +1 · 🆕 C-67 · C-5 필드 규칙 +4 ·
//    픽스처 375 → 390(신설 15 — 🆕 폴더 `x1/`) — 🆕 tool/gen_e16j_b_v133_fixtures.py · 🔴 VM 생산 · 단계 진행기 · 저장 · 백업 원천 = 미결 218.
//    다음 판 = 1.34.0(첫 후보 = v1.28 예약 목록 그대로) · 06 변경 이력 «2026-11-2x · 계약 v1.33».
// 🆕 '1.34.0'(미결 214 작은 계약 창 · 01 §43 · 발주자 위임 2026-11-14 — 권고대로 · K282~K289) — Supabase 신원 모델(D5) DDL 만:
//    `ddl/batch_d_supabase.sql` `app_device.auth_uid` = not null · 🔴 unique 0(X1 새 폰 = 같은 운영 사용자 · 13 R221 PGlite 실증) +
//    색인 `ix_app_device_auth_uid` · RLS 6 «`app_device` 조인»(JWT `app_metadata` 클레임 0 · 미결 13 닫음 · 두 명령 INSERT 정책 분리 유지) ·
//    `recovery_secret.algo` 기본값 'sha256' · C-64 ③ 정정 + ⑨ · Dart 공개 API · 픽스처 내용 0(버전 줄만 390) ·
//    🔴 data_sync 부트스트랩 사본 재생성(`tool/make_supabase_bootstrap.py`). 다음 판 = 1.35.0(첫 후보 = v1.28 예약 목록 그대로) ·
//    06 변경 이력 «2026-11-21 · 계약 v1.34».
// 🆕 '1.35.0'(쌓인 계약 숙제 창 · 01 §44 · 발주자 위임 2026-11-14 — 권고대로 · K290~K302) — 미결 217 꼬리 4 · 219 · J-3 쓰기 · 저널 kind:
//    🆕 `RepairInputResultCodes` 1(`repair_input_result` · `REPAIR_AMOUNT_INVALID` · `runRepairCorrect` 거부 합집합) ·
//    정정 체인 상한 = 운영 설정 `operations.amend_chain_max`(SPEC 02 §4 · 계약 상수 0) · 표본 `ledger_diffs_4` L-1 조치 링크 = 대상 라우트 ·
//    🆕 `DecisionJournalKinds` 8(`decision_journal_kind` · 개입 3단계 = `INTERVENTION_JOURNAL` · C-5 문서 중복 15 → 18) ·
//    `SafetyState` += `holdLabels`(짝 문장 · 같은 차례 · 같은 길이 · 미결 219 닫음) · J-3 키 = 저널 id(안전 동작 `decision_id` 한 벌) ·
//    갈래 채우기 · 새 행 · `JournalDraftRejectCodes` 1 → 3 · 🆕 `JournalRuleCitedCodes` 3(`journal_rule_cited`) · `byDomain` +3 · 🆕 C-68 ·
//    픽스처 390 → 393(신설 3 · 개정 1) — 🆕 tool/gen_v135_contract_debts_fixtures.py · 🔴 엔진 · 조립 몫 = 미결 220 · 화면(Bob) = 미결 221.
//    다음 판 = 1.36.0(🔴 첫 후보 = D15 읽기 모델 열 표 — 13 §8 R230 L2 · E11l1 선행) · 06 변경 이력 «2026-11-21 · 계약 v1.35».
// 🆕 '1.36.0'(D15 읽기 모델 열 표 · 01 §45 · 13 R230 L2 · 발주자 위임 2026-11-14 — 권고대로 · K303~K316) — E11l1 선행 계약 창:
//    🆕 `schema/read_model_tables.dart` `ReadModelTables` 22(01 §6-4 20 + `rm_watchdog`(미결 142) + 🆕 `rm_list_envelope`(ListResult 봉투)) ·
//    열 = 결속 DTO `toJson()` 최상위 키(접두 · 제외 · 펼침 한 겹) + DTO 밖 열 + 규칙 5조 4칸 · 형 = 와이어 그대로 · NOT NULL = 키 + 5조 ·
//    펼친 옛 글자 → DTO 키(`rm_journal` `backdate` · `rm_advice` `reasons`·`decision` · `rm_advice_summary` `trust` · `rm_monthly_report`
//    `disclosure_view_count_text`) · G-22 어김 2 = 열 추가 · A6 = 열 0(뷰어 판 null) · `rm_sleeve_allocation` 금액 = 엔진 가림 글자(DTO 0줄) ·
//    목록 VM = 모드별 1행 · `ReadModelListCodes` 8 · RLS = select 전용 `app_device` ACTIVE 조인 · 🆕 C-69 · 픽스처 393(버전 줄만) —
//    🆕 tool/gen_v136_read_model_fixtures.py · `ddl/batch_d_supabase.sql` 주석(표 22 · 정본 = 이 상수) + data_sync 부트스트랩 사본 재생성.
//    🔴 엔진 · 조립 = 미결 222(E11l1 생성기 · E11l2 push) · 뷰어 조립 = 미결 223 · 다음 판 = 1.37.0(M5-13 · L-3 현금 축 — 미결 224 · 225).
// 🆕 '1.37.0'(M5 판 · 01 §46 · 13 §8 R249 · 발주자 위임 2026-11-14 — 권고대로 · K317~K329) — 미결 224 · 225 · 218 ⓕⓖ(X1 넘김 4):
//    🆕 `M5-13` 원장 실사 해소 게이트 `SelfAuditResolveVm` · `HeldCommandRow` · 창구 `SelfAuditResolveRepository.watchResolve()`(라우트 =
//    기존 `m5SelfAuditResolve` · 수동 해제 필드 0) · `SafetyActionId.heldCommandsConfirm`(`run{review_id}` · 표면 무변경) · 🆕
//    `HeldReviewResultCodes` 3(`held_review_result`) · `CANON_SELF_REPORT` = X5 정정 대상 아님(해소 = 다시 실사 0오차) · L-3 현금 축
//    (원천 = 계좌 별칭 두 갈래 · 허용 오차 = 운영 설정 키 · 값 = 발주자 수치 대기 · 계약 수치 0) · X1 🆕 `LeaseHandoverRpcNames`
//    (`device_retire`) · `LeaseHandoverRpcParams` 3 · 🆕 `LeaseHandoverResultCodes` 3(`lease_handover_result`) · `operator_lease` 티켓 2열 ·
//    `DecisionReasonCodes` +2(`X1_D03_CONFIRMED` · `X1_EMERGENCY_DECLARED` · kind = `SAFETY` · 스키마 0) · `byDomain` +2 · 🆕 C-70 ·
//    픽스처 393 → 398(신설 5) — 🆕 tool/gen_v137_m5_x7_x1_fixtures.py · 🔴 엔진 · 조립 = 미결 226 · 227 · 228 · postmortem = 1.38.0.
// 🆕 '1.38.0'(읽기 모델 push RPC 표 · 01 §47 · 13 §8 R251 · 발주자 위임 2026-11-14 — 권고대로 · K330~K337) — E11l2 선행 작은 창:
//    🆕 `schema/supabase_rpc.dart` `ReadModelPushRpcNames`(`rm_push`) · `ReadModelPushRpcParams` 4(`p_device_id` · `p_epoch` = 리스 글자 ·
//    `p_table` · `p_rows`) · `ReadModelPushRpcColumns` 4(`code` · `epoch` · `accepted` · `skipped`) · 🆕 `ReadModelPushResultCodes` 2
//    (`read_model_push_result` · 리스 거부 = `LeaseRpcResultCodes` 그대로) · 🆕 C-71 · 픽스처 398(버전 줄만) — 🆕 tool/gen_v138_rm_push_rpc_fixtures.py.
//    🔴 SQL 본문 · 클라이언트 = 엔진 E11l2(미결 222 ⓑ) · 다른 select 전용 표 쓰기 창구 = 미결 229 · 다음 판 = 1.39.0(뷰어 행 표 목록 차례 · 소속 열 ·
//    postmortem — 미결 230 · 188).
// 🆕 '1.39.0'(뷰어 목록 열 · postmortem · 리뷰 3차 등재 · 생체 목적 · 01 §48 · 13 §8 R269 · 발주자 위임 2026-11-14 — 권고대로 ·
//    K338~K352) — 미결 230 ⓐ~ⓔ · 188 postmortem · 238 · 리뷰 3차 엔진 예약 등재(231 · 233 · 235 · 205 ⓓ) · 236 계약 창 대기:
//    🆕 `ReadModelListColumn`(목록 열 · `listColumns`) — 차례 열 9(`timeline_rank` · `holdings_rank` · `series_rank` · `events_rank` ·
//    `rm_alert.inbox_rank` · `rm_advice.inbox_rank` · `history_rank` · `open_diffs_rank` · `queue_rank` · null = 목록 밖) · 봉투 +3
//    (`filtered_empty_label` · `scope_empty_label` · `has_more`) · `rm_config_view.range_presets` · 🆕 `routeParamKeyOf` · 230 ⓒ
//    `OpsSummaryRepository` 글자(`ReadModelListCodes.opsSummaryWatchRhythm`) · 🆕 `M5-4` `PostmortemListVm` · `PostmortemRow` ·
//    `PostmortemForm` · 창구 `PostmortemRepository.watchPostmortems` · 라우트 `m5Postmortem`(86) · 등재 `LIVE_PROMOTION_CONFIG_UNAVAILABLE` ·
//    `SIM_LEDGER_FATE_CONFIG_UNAVAILABLE` · `SIM_TO_AUTO_CONFIG_NOT_APPROVED` · `SIM_TO_AUTO_ACCOUNT_DUPLICATE` · 🆕 `LedgerWriteGateCodes`
//    (`LEDGER_CLOSED` · `ledger_write_gate`) · `AlertCodes` +3(`KILL_SWITCH_ACK_MISMATCH` P0 · push 2 P1 → 39) · 🆕
//    `SupabaseSignupResultCodes`(`SUPABASE_SIGNUP_OPEN`) · 배치 D 기기 넣기 정책 좁힘 · 리스 클레임 문언 · 🆕 `BiometricPurpose` 4 ·
//    `BiometricPromptText` · 🆕 C-72(+ 엔진 코드 ⊆ 계약 원천 대조 — 리뷰 3차 I-2) · 픽스처 398 → 402(신설 4 · 개정 1 gap7) —
//    🆕 tool/gen_v139_fixtures.py. 🔴 엔진 · 조립 = 미결 242(목록 열 채우기 · 봉투 글자) · 243(postmortem 조립 · 생체 배선 · 경보 · 가입 확인).
// 🆕 '1.40.0'(운영 폰 공유 표 push RPC · 01 §49 · 13 §8 R270 · 발주자 위임 2026-11-14 — 권고대로 · K353~) — 미결 229 · 222 ⓕ 작은 창:
//    🆕 `schema/supabase_rpc.dart` `OpsPushRpcNames`(`op_push`) · `OpsPushRpcParams` 4 · `OpsPushRpcColumns` 4(= `rm_push` 글자) ·
//    `OpsPushTables` 5(`command_ack` · `planned_work_mirror` · `resume_run_mirror` · `ledger_stamp` · `calendar_sync_status`) · 🆕
//    `OpsPushResultCodes` 2(`ops_push_result` · 리스 거부 = `LeaseRpcResultCodes` 그대로) · 배치 D 옛 4표 select `using (true)` →
//    `ReadModelRls.selectUsing`(K311 · ACTIVE 기기) · `command_ack` 머리 «op_push 만 · append-only» · 🆕 C-73 · 픽스처 402(버전 줄만) —
//    🆕 tool/gen_v140_ops_push_fixtures.py. 🔴 SQL 본문 = data_sync `sql/supabase_ops_push_rpc.sql`(부트스트랩 다섯째 조각 · 같은 PR) ·
//    실행기(X2 미러 · X5 스탬프) = 미결 244 · ack 쓰기 = E11m.
// 🆕 '1.41.0'(뷰어 페어링 · 명령 표 읽기 · 01 §50 · 13 §8 R272 · 발주자 위임 2026-11-14 — 권고대로 · K360~) — 미결 246 작은 창(E11m-0):
//    🆕 `schema/supabase_rpc.dart` `PairingRpcNames` 3(`pairing_ticket_issue` · `pairing_claim` · `pairing_revoke`) · `PairingRpcParams` 8 ·
//    `PairingRpcColumns`(= 리스 반환 글자) · `PairingTicketLimits`(1~60분) · `CommandReadRpcNames` 2(`command_open` · `command_status` — invoker) ·
//    `CommandReadRpcParams` 2 · `CommandOpenColumns` · `CommandStatusColumns` · `CommandReadLimits` · 🆕 `PairingRpcResultCodes` 3(`pairing_rpc_result`) ·
//    🆕 `labels/command_codes.dart` `CommandContextRejectCodes`(`RUN_MODE_MISMATCH`) · 🆕 `command_status_text.dart` `CommandStatusText`(G-26 카탈로그 2) ·
//    🆕 `commands/viewer_command_ttl.dart` `ViewerCommandTtl`(뷰어 4종) · 배치 D: 🆕 표 `pairing_ticket`(해시만 · 정책 0) · `command_queue` 맥락 3칸
//    not null + check · 두 INSERT 정책 += `requested_at = now()` · 🆕 색인 `command_ack(command_id)` · 🆕 C-74 · 픽스처 402(버전 줄만) —
//    🆕 tool/gen_v141_pairing_command_fixtures.py. 🔴 SQL 본문 = data_sync `sql/supabase_command_pairing_rpc.sql`(부트스트랩 여섯째 조각 ·
//    같은 PR) · 소비기 = E11m-a · 뷰어 `CommandApi` = E11m-b · 페어링 클라이언트 · 뷰어 세션(미결 247) = E11m-c.
// 🆕 '1.42.0'(실사 현금 판정 원장 기록 · 01 §51 · 13 §8 R281 · 발주자 위임 2026-11-14 — 권고대로 · K373~) — 미결 256 작은 창(DDL 만):
//    배치 F `self_report_balance` += `cash_check`(NOT NULL · CHECK 3값 + «대조함 ⇔ 허용 오차 값» 짝) · `cash_tolerance_krw`(0 이상 ·
//    대조함일 때만) · 🆕 `enums/ledger.dart` `SelfReportCashCheck` 3(`COMPARED` · `NO_TOLERANCE` · `LEDGER_UNKNOWN`) · C-15 축 +1 ·
//    🆕 C-75 · 픽스처 402(버전 줄만) — 🆕 tool/gen_v142_self_report_cash_check_fixtures.py. 🔴 두 칸 = 엔진 판정 → 원장 해시 모집단 밖
//    (투영 칸 · `hash_format_version` 무변경) · 로컬 스키마 v1 동결 전(R20 Q0)이라 표 본문(ALTER 0) · DTO · 창구 · 라우트 · `ui_*` = 0.
// 🆕 '1.43.0'(보관 명령 확정의 조건 · M5-13 글자 · 01 §52 · 13 §8 R286 · 발주자 위임 2026-11-14 — 권고대로 · K380~) — 미결 258 · 259 작은 창:
//    `BiometricPurpose` +1(`HELD_COMMANDS_CONFIRM`) · `BiometricPromptText` +1 · `HeldReviewResultCodes` +1(`HELD_REVIEW_NOT_REPLAYABLE`) ·
//    `AdviceRejectCodes` +1(`SELF_REPORT_ALREADY_AUDITED`) · 확정 = 묶음 전부를 다시 처리할 수 있을 때만(원문 = 기기 로컬 내구 큐 ⓐ — 새 저장 0 ·
//    `command_inbox` = 지문만 그대로) · 자가 보고 차이 = «다음 실사로 해소» · 행 조치 «실사 결과 보기»(미결 260 발주자 결정) · 🆕 C-76 · 픽스처
//    402 → 403(신설 1 · 개정 4) — 🆕 tool/gen_v143_held_review_fixtures.py. 🔴 여는 것 0 — 확정은 조립 카드(미결 267) 전까지 막혀 있다 · DDL · DTO 칸 ·
//    라우트 · 수치 0.
// 🆕 '1.45.0'(뷰어 페어링 글자 · 01 §53 · 13 §8 R312 · 발주자 위임 2026-11-14 — 권고대로 · K391~) — 미결 291 작은 창(1.44.0 = R304 자리 · 비어 있음):
//    🆕 `pairing_qr_payload.dart` `PairingQrPayload`(`of` · `encode` · `read` · 판 1) · `PairingQrOutcome` · 🆕 `PairingQrResultCodes` 3
//    (`pairing_qr_result`) · 🆕 `viewer_pairing_text.dart` `ViewerPairingText`(V-01 글자 · 등급 카탈로그 — 모르는 코드도 문장) · 🆕 C-77 · 픽스처
//    403(버전 줄만) — 🆕 tool/gen_v145_pairing_texts_fixtures.py. 🔴 조립(S06 슬롯 · V-01 스캔 · 페어링 클라이언트) 0 · DTO 칸 · 라우트 · SQL ·
//    DDL · `ui_*` · 수치 0.
// 🆕 '1.46.0'(원장을 열지 못한 까닭의 종류별 글자 · 01 §54 · 13 §8 R314 · 발주자 위임 2026-11-14 — 권고대로) — 미결 275 ⓐ · 294 ⓐ 글자:
//    🆕 `labels/ledger_open_codes.dart` `LedgerOpenRefusalCodes` 5(`ledger_open_refusal` · 여섯째 = `DB_OPEN_FAILED` 한 벌) · 🆕
//    `ledger_open_refusal_text.dart` `LedgerOpenRefusalText` · `LedgerOpenGuide`(FGS 머리 넷 · 할 일 넷 · 제목 · «앱을 지우거나 앱 데이터를 지우지 마세요») ·
//    `EngineWakeText` · `ModeMarkerText.unknown` · 🆕 C-78 · 픽스처 403(버전 줄만) — 🆕 tool/gen_v146_ledger_open_fixtures.py. 🔴 «복원»을
//    말하는 글자 = 실계좌 장부 ∧ 손상 하나(시키지 않는다) · 새 DTO · 칸 · 창구 · 라우트 · 동작 · DDL · `ui_*` · 수치 0.
// 🆕 '1.47.0'(수기 체결이 스스로 말하는 칸 · 01 §55 · 13 §8 R316 · 발주자 위임 2026-11-14 — 권고대로 · K430~) — 미결 255 작은 창(DDL 만):
//    배치 F `executions` += 10(`account_alias` · `trade_date` · `market` · `symbol` · `side` · `strategy_id` · `decision_id` = `MANUAL` ⇔ 값 있음 ·
//    빈 글자 금지 · `prefilled_fields` · `note` = 수기 행만 · `estimated_costs` = 수기 추정 행 ⇔ 값 있음) · 🔴 원장 해시 모집단 **안**(core 투영 · 골든 다시 고정 · `hash_format_version` ·
//    `schema_version` = 1 그대로 — 정식 설치 전) · 🆕 C-79 · 픽스처 403(버전 줄만) — 🆕 tool/gen_v147_manual_fill_columns_fixtures.py.
//    DTO · 창구 · 라우트 · `ui_*` · 수치 0 · 읽는 셈 = A-3 기록기 레인(이 PR 은 날짜 축 둘만 거래일로).
// 🆕 '1.48.0'(온보딩 남은 셋의 입력 칸 · 01 §56 · 13 §8 R304 · 발주자 위임 2026-11-14 — 권고대로 · K450~K461) — 미결 270 작은 창:
//    `OnboardingSlotIds` +3(`SECRET_HEALTHCHECKS` o_10 · `SECRET_NOTIFY_TEST` o_09 진행 중 · `SECRET_GITHUB_ARCHIVE` o_08) · `SettingsActionId` +1
//    `notifyTestConfirm`(o_09 받음 확인 — 보내기 = `connectionTest{NOTIFY_CHANNEL}` · 다른 동작) · 🆕 `labels/onboarding_connect_codes.dart` 사전 5
//    (`healthchecks_input_result` 4 · `healthchecks_result` 13(엔진 `HealthchecksErrorKind` 1:1) · `notify_test_result` 2 · `github_input_result` 5 ·
//    `github_archive_result` 9) · 🆕 C-80 · 픽스처 403 → 410(신설 7 = 상세 4 · 결과 3 · 나머지 버전 줄만) — 🆕 tool/gen_v148_onboarding_connect_fixtures.py.
//    🔴 계약만 — 엔진 카탈로그 글자 · 조립(금고 · 체크 만들기 · 빈 커밋) = 13 §8 R307 · R308 · DTO 칸 · 라우트 · DDL · `ui_*` · 수치 0.
// 🆕 '1.49.0'(킬스위치가 미체결을 다 취소하지 못했다는 경보 · 01 §57 · 13 §8 R325 · 발주자 위임 2026-11-14 — 권고대로 · K462~K471) — 미결 310 작은 창:
//    `AlertCodes` +1 `KILL_SWITCH_CANCEL_INCOMPLETE`(잠정 P0 · 사다리 · 묶음 `killSwitch` → 2 · 전량 40) · 실계좌 취소 보고에 실패 · 결과 불명 ·
//    의도 불명 · 후보 못 읽음이 하나라도 있으면 한 건(같은 한국 날 다시 = 새 행 0) · 다 접수 · 제출 중뿐 · 모의 = 0 · 🆕 C-81 ·
//    픽스처 410(버전 줄만) — 🆕 tool/gen_v149_kill_cancel_alert_fixtures.py. 엔진(같은 PR) = core `killCancelAlertCodes` · `kAlertLevels` ·
//    `kAlertTexts` · data_sync 킬스위치 저장 두 입구(발동 · 이어서)가 실행 모드를 필수로 받는다 · DTO · 칸 · 창구 · 라우트 · DDL · `ui_*` · 수치 0.
// 🆕 '1.50.0'(D9 올리기 묶음 · X1 진행기 결과 · S06 QR 생체 · 뷰어 게이트 글자 · 01 §58 · 13 §8 R343 · 발주자 위임 2026-11-14 — 권고대로 ·
//    K472~K483) — 미결 354 ⓐⓒⓓⓔ · 372 ⓐⓒ · 341 · 312 · 343 · 289 · 296 · 328 한 창(**계약만** — 엔진 · data_sync · 운영 앱 · `ui_*` 무변경):
//    🆕 `BackupUploadResultCodes` 5(`backup_upload_result` · 경보 등재 0) · `X1PlanStepResultCodes` 4(`x1_plan_step_result`) ·
//    `BiometricPurpose` +1 `viewerPairing`(S06 QR 발급 · 뒤에 더함) + `BiometricPromptText.viewerPairing` · 🆕 `viewer_gate_text.dart`
//    `ViewerGateText` 여섯(게이트 앞 넷 · 게이트 값 둘 · «업데이트» = 게이트 값 둘뿐) · `LedgerOpenRefusalText.x1EmergencyLink`(그리는 조건 =
//    비상 복원 D9g 뒤) · S09 표본 VM 3 · 결과 1(새 칸 0 — `lastBackupText` · `noticeText` 에 묶음) · X1 진행기 결과 표본 1 · 🆕 C-82 ·
//    픽스처 410 → 415(신설 5 · 나머지 버전 줄만) — 🆕 tool/gen_v150_d9_upload_viewer_gate_fixtures.py · 주석 정정(supabase_rpc 엔진 예고 걷음 ·
//    G-36 «읽지 못함 = 창 오류» · fill-origin 태그 1 · 카드 링크 · S06 표본 표지). 🔴 뺀 것 = 372 ⓑ(DDL 사본 = data_sync 바이트 대조 → 미결 380) ·
//    305 · 278(엔진 · 뷰어 시험이 지금 글자를 고정) · 엔진 상수 → 계약 참조 + 대조 시험 = 미결 381 · DTO 칸 · 창구 · 라우트 · DDL · 수치 0.
// 🆕 '1.51.0'(운영 폰 «지금 실행 모드» · 뷰어 명령 막힘 문장 · 월간 리포트 발행 알림 · o_08 머리 움직임 · 01 §59 · 13 §8 R350 · 발주자 위임
//    2026-11-14 — 권고대로 · K484~K492) — 미결 252 · 321 · 380 · 305 · 278 · 248 ⓒ 한 창(계약 + 엔진 · data_sync · 운영 앱 한 PR):
//    🆕 배치 D 표 `operator_run_mode`(한 행 · `run_mode` · `lease_epoch` = 서버가 넣는 지금 리스 세대 · RLS = ACTIVE 기기 읽기) ·
//    `OpsPushTables` +1(여섯째 · 덮음) · `OperatorRunModeColumns` · 🆕 이주 SQL 판 f3b4093c53e7 → 새 판(발주자 붙여 넣기) ·
//    🆕 `ViewerCommandGateText` 다섯(명령을 막은 까닭) · 🆕 `RunModeText`(실행 모드 이름 · core 두 사본 → 하나) · `AlertCodes` +2
//    `MONTHLY_REPORT_PUBLISHED` · `MONTHLY_REPORT_REVIEW_PENDING`(P2 · 묶음 `monthlyReport` · 전량 42 · 한 달 하나 · K23) ·
//    `GithubArchiveResultCodes` +1 `GITHUB_HEAD_MOVING`(10) · `routeParamKeyOf` 잘못된 % 꼴 = 원문(FormatException) · 소비 규칙 문언(248 ⓒ) ·
//    배치 D 리스 절 머리 주석(380) · 🆕 C-83 · 픽스처 415(개정 1 · 나머지 버전 줄만) — 🆕 tool/gen_v151_run_mode_fixtures.py.
//    🔴 뷰어 조립(명령 버튼 열기 · 실행 모드 읽기) = 다음 카드(R351 뷰어 lib 0줄) · 376 · 381 = 다음 창 · DTO 칸 · 라우트 · 수치 0.
// 🆕 '1.52.0'(X1 새 폰 받기 거부 등재 · 바깥 백업 올리기 거부 알림 · 뷰어 시각 까닭 글자 · 01 §60 · 13 §8 R359 · 발주자 위임 2026-11-14 —
//    권고대로 · K493~K499) — 미결 376 · 409 · 402 · 372 꼬리(289 · 296 · 343 = v1.50 에 이미 닫힘 확인) 한 창(계약 + core · data_sync 한 PR):
//    🆕 `X1PlanReceiveResultCodes` 3(`x1_plan_receive_result` · core `X1ReceiveLocalCodes` · data_sync `X1PlanReceiveCodes` = 이 상수 ·
//    대조 시험 둘) + 결과 표본 `x1/x1_plan_receive_results`(3 · 글자 = core `X1ScreenTexts.rejected`) · `AlertCodes` +3 `BACKUP_UPLOAD_TOO_LARGE` ·
//    `BACKUP_UPLOAD_SECRET_BLOCKED` · `BACKUP_UPLOAD_CONFLICT`(P1 잠정 · 묶음 `backupUpload` · 전량 45 · 목적지 S09 · 낸 곳 = data_sync
//    `DailyArchiveRun` · 🔴 경보 피로 = 바깥 지점마다 코드당 한 번) · 🆕 `ViewerClockText` 둘(서버 시각 모름 · 기기 시계 차이 — 그리는 조건 =
//    다음 뷰어 카드) · 주석 정정(`LeaseHandoverResultCodes` · `ReconClearResultCodes` · `HeldReviewResultCodes` «엔진 예고» 걷음) · 🆕 C-84 ·
//    픽스처 415 → 416(신설 1 · 나머지 버전 줄만) — 🆕 tool/gen_v152_x1_receive_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 — 엔진 · 표본 글자를 함께 바꾸는 따로 한 창) · 뷰어 · read_model_client · 운영 앱 셸 ·
//    `ui_*` · DTO 칸 · 창구 · 라우트 · DDL · 새 의존 · 수치 0.
// 🆕 '1.53.0'(뷰어 명령 소비 알림 2 · 01 §61 · 13 §8 R366 · 발주자 위임 2026-11-14 — 권고대로 · K500~) — 미결 433 한 창(계약 + core 등급 ·
//    글자 + 운영 앱 발행 한 PR · 434 ⓐ 운영 설정 등재 같은 PR · 계약 밖): `AlertCodes` +2 `VIEWER_COMMAND_PULL_BLOCKED`(잠정 P1 · 리스를
//    쥐었는데 명령 표를 구조적으로 못 읽음 = 그 깨어남 주문 잡 막음 · 목적지 `settingsConnections`) · `VIEWER_COMMAND_HANDLER_FAILED`(잠정 P2 ·
//    받은 명령 처리기 던짐 · 목적지 `journalTimeline`) · 묶음 `viewerCommand` · 전량 47 · 낸 곳 = 운영 앱 명령 소비 보고(`command_consume`) ·
//    🔴 경보 피로 = 낸 곳 · 코드 · 한국 날 하나 · 망 · 서버 오류 = 0 · 🆕 C-85 · 픽스처 416 그대로(버전 줄만) — 🆕 tool/gen_v153_viewer_command_alert_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 — 다음 창) · 뷰어 · read_model_client · `ui_*` · DTO 칸 · 창구 · 라우트 · DDL · 새 의존 · 수치 0.
// 🆕 '1.54.0'(X1 비상 복원 거부 등재 · S06 QR 연결 결과 머리 · 01 §62 · 13 §8 R368 · 발주자 위임 2026-11-14 — 권고대로 · K506~) — 미결 427 ·
//    438 ⓑ 한 창(계약 + core + 운영 앱 한 PR): 🆕 `X1EmergencyRestoreResultCodes` 5(`x1_emergency_restore_result` · core
//    `X1EmergencyRestoreCodes` = 이 상수 · 대조 시험) + 결과 표본 `x1/x1_emergency_restore_results`(5 · 글자 = core `X1ScreenTexts.rejected`) ·
//    S06 QR 카드 연결 결과 표본 `m9/device_access_claimed`(`pairing.headline` 만 다름 · DTO 칸 0 · 원래 QR 만료까지만) · 🆕 C-86 ·
//    픽스처 416 → 418(신설 2 · 나머지 버전 줄만) — 🆕 tool/gen_v154_x1_emergency_restore_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 — 12-29 모의 개시 뒤 따로 한 창) · S06 목록 읽기 실패 칸(436 — DTO 칸 + 화면 카드) ·
//    비상 복원 문(닫힌 그대로) · 뷰어 · read_model_client · `ui_*` · 창구 · 라우트 · DDL · 새 의존 · 수치 0.
// 🆕 '1.55.0'(S06 조회 기기 목록 읽기 실패 칸 · 01 §63 · 13 §8 R376 · 발주자 위임 2026-11-14 — 권고대로 · K511~) — 미결 436 한 창
//    (계약 + core + 운영 앱 + `ui_settings` 한 PR): `DeviceAccessVm` += `listNotice?`(🆕 `DeviceListNotice{text, level}`) · 글자 = 지금까지
//    기준 고지(`AsOf.label`) 꼬리에 붙던 그 글자(꼬리는 걷음 — 한 번만 말한다) · 등급 = 네트워크 WATCH · 연결 · 로그인 ACT ·
//    다시 읽기 = 다시 듣기(동작 id 0) · 🆕 C-87 · 픽스처 418 → 420(신설 2 = `m9/device_access_list_failed` · `m9/device_access_list_held` ·
//    개정 6 = `m9/device_access*` 에 `list_notice: null` 한 줄 · 나머지 버전 줄만) — 🆕 tool/gen_v155_device_list_notice_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 — 12-29 모의 개시 뒤 따로 한 창) · 뷰어 · read_model_client(S06 = 폰 전용) · 창구 ·
//    라우트 · 동작 id · DDL · 새 의존 · 수치 0.
// 🔴 '1.0.0' 은 «⚠️ M2-8 이름 미확정이 코드에서 사라졌다»는 뜻이지 «미결이 0건»이라는 뜻이
//    아니다. `docs/m2-8_naming.md` 의 ⏸ 22행은 **이름만 확정**이고 그 기능은 여전히 대기다
//    (01 §8). ⏸ 항목에 걸린 화면은 계속 «픽스처 고정 모드»다.

/// 이 패키지가 표현하는 M2 계약의 버전.
// 🆕 '1.56.0'(실전 POT 계좌 확인 안 됨 = 주문 hold 표시 · 01 §64 · 13 §8 R378 · 발주자 위임 2026-11-14 — 권고대로 · K515~) — 미결 377 한 창
//    (계약 + core 한 PR): `SafetyHoldCodes` += `POT_ACCOUNT_UNCONFIRMED`(3종 · 도메인 `safety_hold` 그대로) · 짝 문장 = core
//    `kSafetyHoldLabels` · 싣는 자리 = core `modeStartupGate` 한 곳(실전에서 주문 배치가 막히는 조건과 같다) → 홈 배너 · S05 · 상시 알림이
//    같은 문장 · 거부 코드 `SAF309_*` 는 화면에 오지 않는다 · 🆕 C-88 · 픽스처 420 → 420(개정 1 = `safety_states_holds` 셋째 행 ·
//    나머지 버전 줄만) — 🆕 tool/gen_v156_pot_account_hold_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 — 12-29 모의 개시 뒤 따로 한 창) · DTO 칸 · 창구 · 라우트 · 동작 id · DDL · `ui_*` ·
//    뷰어 · read_model_client · 새 의존 · 수치 0.
// 🆕 '1.57.0'(다음 알람이 걸리지 않음을 말하는 고정 글자 · 01 §65 · 13 §8 R380 · 발주자 위임 2026-11-14 — 권고대로 · K520~) — 미결 449 한 창
//    (계약 글자 + trading_runtime + 운영 앱 한 PR): `EngineWakeText` += 다섯(`alarmNotSet` 머리 = 상시 알림 · 감시 보드 상태 글자 ·
//    뜻 · 할 일 둘 · 작업 이름 앞 말) · 감시 보드 행의 꼴(`WatchdogCheck`)은 그대로(칸 0 · 엔진이 행을 더 실을 뿐) · 🆕 C-89 ·
//    픽스처 420 → 420(신설 0 · 개정 0 · 버전 줄만) — 🆕 tool/gen_v157_alarm_not_set_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 · 453 — 12-29 모의 개시 뒤 따로 한 창 1.58.0) · DTO 칸 · 코드 사전 · 창구 · 라우트 ·
//    동작 id · DDL · `ui_*` · 뷰어 · read_model_client · 새 의존 · 수치 0.
// 🆕 '1.58.0'(연금저축 전용 실전 앱키 · 01 §66 · 13 §8 R387 · 발주자 위임 2026-11-14 — 권고대로 · K526~) — 발주자 실물(2026-12-23):
//    연금저축(22) 계좌의 앞 8자리가 일반 위탁과 다르다 = «위탁 · 연금저축 앱키 하나 공유» 가 성립하지 않는다(계약 + core · broker_gateway ·
//    data_sync · 운영 앱 한 PR): `CredentialKindCodes` += `KIS_PENSION`(5) · `SettingsSlotIds` += `SECRET_KIS_PENSION`(5) · 실전 카드 이름
//    «실전 · 위탁 01» · 🆕 C-90 · 픽스처 420 → 421(신설 1 · 개정 5 · 나머지 버전 줄만) — 🆕 tool/gen_v158_pension_key_fixtures.py.
//    🔴 뺀 것 = 앱 글자 문체 정리(01 §8 미결 420 · 453 — 다음 창 1.59.0) · DTO 칸 · 창구 · 라우트 · 동작 id · DDL · `ui_*` lib · 뷰어 ·
//    read_model_client · 새 의존 · 수치 0.
// 🆕 '1.59.0'(L-4 입출금 · 분배금 기록 · 01 §67 · 13 §8 R393 · 발주자 «495 진행» 2026-12-23 · 세부 = 발주자 위임 2026-11-14 — 권고대로 ·
//    K532~) — 미결 495(v1.10 01 §19 가 와이어 · 표 · 사전만 두고 화면을 뒤로 미뤘다) · 계약 + core · data_sync · read_model_client ·
//    ui_journal · ui_shell · 운영 앱 한 PR: 🆕 «화면 제출» `LedgerEventSubmission` · 🔵 `CommandApi.recordLedgerEvent(LedgerEventSubmission)`
//    (구현 0 이던 인자 꼴 교체) · 🆕 `LedgerEventFormVm` · `LedgerEventKindOption` · `LedgerEventRow` · 창구 `LedgerEventRepository` ·
//    라우트 `AppRoutes.ledgerEvent`(87) · 🆕 C-91 · 픽스처 421 → 425(신설 4 · 개정 0 · 나머지 버전 줄만) —
//    🆕 tool/gen_v159_ledger_event_form_fixtures.py.
//    🔴 뺀 것 = 분할 · 병합 투영(01 §8 미결 498 — 접수하면 `CORPORATE_ACTION_UNSUPPORTED`) · 낙폭의 출금 보정(미결 499 — 발주자 안전 결정) ·
//    앱 글자 문체 정리(미결 420 · 453 — 다음 창 1.60.0) · 코드 사전 · 동작 id · DDL · 뷰어 화면 · 새 의존 · 수치 0.
// 🆕 '1.60.0'(앱 화면 · 알림 글자를 쉬운 말로 · 01 §68 · 13 §8 R399 · 발주자 요청 2026-12-23 · 세부 = 발주자 위임 2026-11-14 — 권고대로 ·
//    K546~) — 미결 420(+ 453 ⓐⓑⓓ) 한 창: 엔진 · 화면 · 운영 앱이 사람에게 보이는 글자만 고친다(줄표 · 반말 종결 · 내부 용어를 걷음) ·
//    뜻 · 수치 · 코드 · 매매 설정 · 원장 그대로 · 453 = 운영 방식 고르는 화면의 틀린 설명 셋을 바로잡음 · 🆕 C-92 ·
//    픽스처 425 → 425(신설 0 · 한글 글자 값만 개정) — 🆕 tool/gen_v160_plain_korean_fixtures.py(글자 밖은 그대로인지 대조).
//    🔴 폰에 이미 저장된 옛 글자(일지 · 개입 기록의 보류 문구)는 계속 읽는다 · 뺀 것 = DTO 칸 · 코드 사전 · 창구 · 라우트 · 동작 id · DDL ·
//    새 의존 · 수치 0.
// 🆕 '1.61.0'(X1 새 폰 복구의 «증권사 키» 링크 · 01 §69 · 13 §8 R412 · 발주자 2026-12-24 «고쳐 줘» · 세부 = 발주자 위임 2026-11-14 —
//    권고대로 · K550~) — 미결 531 한 창: 복원한 새 폰은 생체 인증 전까지 온보딩 밖으로 나가지 못해, 빈 기간 다시 계산에 드는 실전 키를
//    넣을 길이 없었다 → `X1RecoveryVm` += `keysLink?`(복원 끝 ∧ 생체 전 ⇔ 링크 = `settingsCredentials`) · 🆕 C-93 · 픽스처 425 → 426
//    (신설 1 = `x1/recovery_keys_missing` · 개정 8 = `x1/recovery_*` 에 `keys_link` 한 줄 · 나머지 버전 줄만) —
//    🆕 tool/gen_v161_x1_keys_link_fixtures.py.
//    🔴 뺀 것 = 창구 · 라우트 · 동작 id · 코드 사전 · DDL · 뷰어 · 새 의존 · 수치 0 · 문(`kX1PlanOpenThrough` · `kX1EmergencyRestoreOpen`)은
//    닫힌 그대로.
// 🆕 '1.62.0'(빠진 주문 알림 · 01 §70 · 13 §8 R417 · 발주자 위임 2026-11-14 — 권고대로 · K552~) — 미결 535 ⓐ · 536 · 515 ⓐ 한 창(계약 +
//    core 등급 · 글자 + data_sync 발행 한 PR): `AlertCodes` +1 `PLANNED_ORDERS_MISSED`(잠정 P1 · 목적지 = 일지 · 48종) · 글자 둘을 실제와
//    맞춤 — `STALE_ORDERS_HELD`(까닭이 «지난 주문» 하나가 아니다 · 미결 537 · 538) · `RESUME_COMPLETED`(«주문은 … 나갑니다» → 남아
//    있으면) · 🆕 C-94 · 픽스처 426 → 426(신설 0 · 개정 2 = 그 두 글자 · 나머지 버전 줄만) — 🆕 tool/gen_v162_missed_orders_fixtures.py.
//    🔴 뺀 것 = DTO 칸 · 창구 · 라우트 · 동작 id · 다른 코드 사전 · DDL · 화면 · 뷰어 · 새 의존 · 한도 수치 0.
// 🆕 '1.63.0'(실제와 다르게 말하던 화면 글 · 01 §71 · 13 §8 R425 · 발주자 위임 2026-11-14 — 권고대로 · K556~) — 미결 505 앞부분 · 509 ·
//    541 ⓐ · 553 · 557 한 창(계약 + core · data_sync · ui_analytics · 운영 앱 한 PR): 🆕 `NotYetAvailable`(«아직 값이 없다» ≠ «읽지 못했다» —
//    읽기 창구가 던지고 화면이 글을 그대로 그린다) · 실전 전환 5단계 글을 실제로 되는 일에 맞춤(저장값 `KEEP` · `DISCARD` 불변) ·
//    입금 계획 · 리밸런싱 초안의 계좌 줄 `accountLabel?`(표시 이름 — 없으면 화면은 별칭 · 미결 557) · DDL 은 주석 한 줄만 ·
//    🆕 C-95 · 픽스처 426 → 427(신설 1 = `m7/deposit_plan_limit_isa` · 개정 22 = 그 5단계 글 17 + 계획의 계좌 5 · 나머지 버전 줄만) —
//    🆕 tool/gen_v163_screen_words_fixtures.py.
//    🔴 뺀 것 = 창구 · 라우트 · 동작 id · 코드 사전 · DDL 실행문 · 뷰어 · 새 의존 · 한도 수치 0 · 모의 파일을 지우거나 내보내는 동작 0.
// 🆕 '1.64.0'(1.60.0 뒤에 더해진 글자를 쉬운 말로 · 01 §72 · 13 §8 R445 · 발주자 요청 2026-12-27 · 세부 = 발주자 위임 2026-11-14 —
//    권고대로 · K564~) — 1.60.0(01 §68)과 같은 일을 그 뒤에 들어온 글자에 한다: 연결 상태 · 새 폰 복구 · 알림 셋 · 추가 입금 · 첫 저녁
//    안내 · 일지 까닭 둘 · 뜻 · 수치 · 코드 · 매매 설정 · 원장 그대로 · 🆕 C-96 · 픽스처 427 → 427(신설 0 · 개정 11 = 한글 글자 값만 ·
//    나머지 버전 줄만) — 🆕 tool/gen_v164_new_strings_fixtures.py(글자 밖은 그대로인지 대조).
//    🔴 뺀 것 = DTO 칸 · 코드 사전 · 창구 · 라우트 · 동작 id · DDL · 새 의존 · 수치 0.
// 🆕 '1.65.0'(오래 쉰 뒤의 안전 정지를 사람이 확인하는 단추 · 01 §73 · 13 §8 R446 · 발주자 결정 OD3 · OD4(R431) · 세부 = 발주자 위임
//    2026-11-14 — 권고대로 · K566~) — 미결 579 한 창(계약 + core · data_sync · `ui_safety` · 운영 앱 한 PR): 10거래일 넘게 꺼졌거나 7일 넘은
//    백업으로 되살려 선 정지가 하룻밤 지나면 저절로 풀렸다 → `SafetyActionId.resumeRelease`(`run{}`) · `ResumeGateVm` += `releaseText?` ·
//    `release?` · 🆕 사전 `ResumeReleaseResultCodes` 2(도메인 `resume_release_result` · 나머지 셋 = 멈춤 사유 글자) ·
//    `DecisionJournalKinds.resumeRelease` · 🆕 C-97 · 픽스처 427 → 431(신설 4 = `x2/resume_gate_safety_stop{,_confirmed,_recon}` ·
//    `x2/resume_release_results` · 개정 8 = 게이트 5 에 두 칸 + 글 3 · 나머지 버전 줄만) — 🆕 tool/gen_v165_safety_stop_release_fixtures.py.
//    🔴 뺀 것 = 창구 · 라우트 · 제출 DTO · `SafetyActions` 표면 · DDL · 뷰어 · 새 의존 · 한도 수치(재개 사다리 2 · 5 · 10 · 7일) 0.
// 🆕 '1.66.0'(운영 권한이 없어 주문을 못 내면 말한다 · 01 §74 · 13 §8 R458 · 발주자 위임 2026-11-14 — 권고대로 · K571~) — 미결 644 ⓐ 한 창
//    (계약 + core 등급 · 글자 + data_sync · 운영 앱 발행 한 PR): `AlertCodes` +1 `OPERATOR_LEASE_REFUSED`(잠정 P1 · 목적지 = 기기 화면 · 49종) ·
//    로그인 · 연결이 풀려 리스를 모르면 이미 있는 `VIEWER_COMMAND_PULL_BLOCKED` · 망 · 서버 오류 · 과속 = 알림 0 · 🆕 C-98 ·
//    픽스처 431 → 431(신설 0 · 개정 0 · 버전 줄만) — 🆕 tool/gen_v166_operator_lease_alert_fixtures.py.
//    🔴 뺀 것 = DTO 칸 · 창구 · 라우트 · 동작 id · 다른 코드 사전 · DDL · 화면 · 뷰어 · 새 의존 · 한도 수치 0.
// 🆕 '1.67.0'(모의에서 통과한 실전 키를 확정 전에 바꾸는 길 · 틀린 안내 글 셋 · 01 §75 · 13 §8 R464 · 발주자 위임 2026-11-14 — 권고대로 ·
//    K574~) — 미결 691 한 창(계약 + core · trading_runtime · `ui_settings` · 운영 앱 한 PR): `CredentialCardVm` += `accountText?` ·
//    `accountWarnText?` · `change?` · 🆕 `CredentialChangeVm`(단추 · 안내 · 자리 · `credentialVerify{kind}`) — 모의 중 통과한 실전 카드만 ·
//    주문 봉인 그대로(조회만) · 글자 = 킬스위치 화면 셋 · 재개 되보기 · 작업 감시 판 한계 고지(엔진 동작 0줄) · 🆕 C-99 ·
//    픽스처 431 → 432(신설 1 = `m9/credentials_sim_same_account` · 개정 21 · 나머지 버전 줄만) —
//    🆕 tool/gen_v167_live_key_change_fixtures.py.
//    🔴 뺀 것 = 창구 · 라우트 · 동작 id · 코드 사전 · DDL · 뷰어 · 실전 모드의 카드 동작 · 새 의존 · 한도 수치 0.
const String contractVersion = '1.67.0';

// ════════════════════════════════════════════════════════════════════════════
// G-36 버전 스탬프 3필드 — `rm_config_view` 가 push 때마다 함께 갱신하는 값
// ════════════════════════════════════════════════════════════════════════════
// 01 §6-4 `rm_config_view` 는 `schema_version`(배치 DDL 번호) ·
// `hash_format_version`(X5-1 정규 직렬화 규약) · `contract_version`(이 파일) 셋을 싣는다.
// 뷰어는 **자기 빌드에 컴파일된 값**과 그 셋을 비교해 `ok`/`degraded`/`incompatible` 을
// 판정한다(04 §2-4 스키마 버전 게이트의 유일한 입력). 🔴 판정 문자열도 엔진이 준다.
// 🔴 이 행을 **읽었는데** 칸이 빠졌거나 꼴이 틀렸거나 서버가 이 물음을 받지 않으면(표 · 열 · 형 · 스키마가 이 빌드와 다름)
//    `ok` 가 아니라 **`incompatible`** 이다 — 잘못 그리는 것보다 안 그리는 것이 안전하다.
//    🆕 v1.50(01 §58 · K479 · 01 §8 미결 312) 정정: 행이 **없음**(첫 push 전 · 화면 모드 다름) · RLS 로 보이지 않음(폐기 = `revoked`
//    오류 · R294 VS8) · 읽지 못함(망 · 서버 · 세션)은 게이트 **값이 아니라 창구의 오류**다(업데이트로 풀리지 않는다 · R310) —
//    그때도 `ok` 가 아니고 본문을 그리지 않으며, 그릴 한 줄 = `ViewerGateText`(게이트 값 `degraded` · `incompatible` 의 글자도 거기).
//
// ✅ **값이 배정됐다(계약 v1.9.0 · 2026-10-21 · 설계 13 §8 R19 E9-10·E9-11).**
//    ⓐ `schema_version` = 02 기본 + 배치 A·B·C·F 를 한 판으로 만든 첫 스키마(01 §6-0). SPEC 개정 번호
//       (v2.33)와는 다른 축이다. 🔴 v1 은 첫 실기기 설치 때 얼리고, 그 전의 v1 수정은 번호를 바꾸지
//       않는다(R20 Q0) — 그 뒤 변경은 2.
//    ⓑ `hash_format_version` = 배치 F 의 `executions` 11컬럼을 포함한 정규 직렬화의 첫 판. 해시 체인
//       구현·해시 든 골든이 아직 없어 올릴 옛 값도 다시 고정할 것도 없다. 🆕 v1.47(01 §55) — 수기 체결 칸 10 을 더해
//       21컬럼 · 번호 1 그대로(정식 설치 0 = 지킬 스탬프 0 · 골든만 다시 고정). 🔴 설치 뒤에는 행이 있는 표의 투영을 바꾸지
//       못한다(01 §8 미결 277).
//    🔴 이 두 값을 바꾸는 커밋은 `ddl/README` 규약 3·6 과 뷰어 게이트(G-36)를 함께 움직인다.

/// 로컬 SQLite 스키마 번호(`schema_version` 표의 행 · `rm_config_view.schema_version`).
const int schemaVersion = 1;

/// X5-1 정규 직렬화 규약 번호(`ledger_daily_hash.hash_format_version` · `rm_config_view`).
const int hashFormatVersion = 1;

// ════════════════════════════════════════════════════════════════════════════
// `config_hash` 의 자리 — 🔴 여기 상수로 두지 않는다
// ════════════════════════════════════════════════════════════════════════════
// `config_hash` 는 **엔진이 런타임에 만드는 값**이고, 계약에서는 DTO 필드로만 흐른다:
//   `DecisionRef.configHash` · `FeatureFlags.configHash` · `TriggerSnapshot.configHash` ·
//   `AfterTaxLadder.configHash` · `DepositPlan.configHash` · `HandbookIndex.configHash` ·
//   `CalendarEventDto.configHash` · 픽스처 봉투 `meta.config_hash`.
// 🔴 빌드 시점 상수를 두면 화면이 «지금 보고 있는 값»과 «컴파일된 값»을 비교하기 시작하고,
//    그 비교는 엔진의 판정을 화면이 재구현하는 것이다(경계 규칙 ①).
// 🔴 픽스처의 `config_hash` 는 `cfg_fake_…` 로 시작하는 **합성값**이며(01 §5 봉투),
//    C-13 이 픽스처의 값과 핸드북 메타의 값이 어긋나면 실패시킨다.
// 🔴 `operating_param_log`(월 납입 운영값)는 전략 `config_hash` 에 **들어가지 않는다**
//    (01 §6-2 — 골든벡터 불변).
