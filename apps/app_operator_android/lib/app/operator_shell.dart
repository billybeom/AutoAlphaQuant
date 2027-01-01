// operator 셸 주입(E11p3d-1 · 설계 13 §8 R104 · 06 M4-11 ⑥ · M4-12 · 01 §2 셸 주입).
//
// 🔴 실물이 있는 칸만 주입하고, 실물이 있는 화면만 레지스트리에 올린다 — 올리지 않은 라우트는 셸이 «자리 부재»
//    (`s01-placeholder`)로 그린다(빈 칸 · 크래시가 아니다 · M4-11 머리 «미주입 = 자리 부재»).
// 🔴 이번 조각 = 셸 뼈대 + 알림 센터 · 상세(실물 = `SqliteAlertRepository`) · 확인 버튼 = 명령 API 전이라 부재(null).
// 🆕 E11p3d-5(R107) — 캡처 막기 라우트 감싸기 · https 링크 = 브라우저.
// 🆕 E11p3d-3b(R113) — 안전 상태(셸 · 일지 · 분석 = 한 인스턴스) · 분석 · 설정 패키지의 실물 칸(시계 · 링크 · 운영 상태) 미리 주입.
//    🔴 주입 의무 = 실물이 있는 칸은 전부 — 빠진 칸은 화면이 `valueOrNull` 로 삼켜 배너가 소리 없이 사라진다(시험이 표로 지킨다).
// 🆕 E11p3d-5b(R115) — 온보딩 슬롯 빌더(M4-11 ①): `SECRET_KIS_MOCK` = KIS 키 세트 시크릿 칸(M4-4) · 나머지 슬롯 = 자리 부재(크기 0).
// 🆕 E11p3d-5c(R118) — 설정 · 온보딩 «동작» = `OperatorSettingsActions`(첫 칸 = 키 검증 1단) · 🔴 operator 빌드 주입 의무(M4-12 ⑤ · 비-null 단언 시험).
// 🆕 E11p4b(R125) — 온보딩 읽기 모델(`OperatorOnboardingRepository`) · 본문 4(첫 화면 · 운영 방식 · 단계 목록 · 단계 상세) ·
//    동작에 sim 파일(운영 방식 선택 · 키 검증 → 진척 기록). 마무리 · 재시작 = 4c · 4d.
// 🆕 E11p3d-2b(R133) — 홈(H-01) 본문 · 운영 리듬(H-02) = `OperatorOpsSummaryRepository`(오늘 요약 · 리듬) + 이미 있는 안전 상태 ·
//    진단 · 원천 없는 셋(안내 요약 · 슬리브 비중 · 원장 실사 배지 = «원천 없음» 오류 — 블록 부재 · 다시 시도).
// 🆕 E11p3d-5i(R151) — M9 S03 계좌 · 매핑 본문(읽기만 · 선택 · 검증 = 동작 · 실전 키 전 · 운영 설정 없음 = 슬리브 미지정).
// 🆕 E11p3d-4a(R147) — 알림 «확인했습니다» = `OperatorCommandApi.acknowledgeAlert`(엔진 `SqliteAlertSink.acknowledge` · 맥락 = 이 기기 id) ·
//    기기 id 가 없으면 주입하지 않는다(버튼 부재) · 알림 화면에만 주입(나머지 명령 = operator 구현 전).
// 🆕 E11p3d-5h(R146) — M9 S06 기기 · 접근 본문(캡처 막기 = `kSecureRoutePatterns` 이미 · 링크 = 레지스트리에 본문이 있는 화면만).
// 🆕 E11p3d-5f(R140) — M9 S07 연결 본문(`OperatorOpsStatusRepository.watchConnections` · 링크 = 레지스트리에 본문이 있는 화면만).
// 🆕 E11p3d-2c(R136) — H-03 물리 리스크 점검 본문(기기 측정 = `OperatorRuntime.deviceProbe` · 판정 = 엔진) — Android 전용 = 이 레지스트리.
// 🆕 E11p3d-5e(R134) — 더보기 본문 = M9 S01 설정 홈(`OperatorSettingsRepository.watchHome` · 링크 = 레지스트리에 본문이 있는 화면만).
// 🆕 E11q-q4a — M6 매매일지 «읽기» 넷(J-1 타임라인 = «일지» 탭 본문 · J-2 거래 상세 · J-3R 사전 저널 읽기 · J-1 회차 조건) ·
//    읽기 = `OperatorJournalRepository`(원장 한 파일) · 기간 프리셋 · 슬리브 = 셸 설정 원천 한 인스턴스.
// 🆕 E11q-q4b — J-5 미해소 보드(같은 저장소) · J-3 사전 저널 쓰기 = 계약 창 · M5-6 조립 뒤(지금 엔진이 J-3 로 보내는 길 0).
// 🆕 E11q-j4 — J-4 사후 blind 리뷰(같은 저장소 · K24 = LIVE 원장만 → 모의 기간 = 빈 문장) · 명령 칸 = 셸 명령 API 한 인스턴스
//    (🆕 E11q-j4s 점수 기록 = 엔진 기록기 · SPEC v2.47) → J-1 «리뷰 대기 n건» 배지 링크가 저절로 열린다.
// 🆕 E11q-q5a(R220) — M7 S7-7 연간 리뷰 · S7-10 이행 갭(인자 없음 · 그 달 = 한 위젯) = `OperatorPerformanceRepository` ·
//    `OperatorExecutionGapRepository` → S12 목차 두 행 · 월간 리포트 ⑧ 링크 목적지가 열린다.
// 🆕 E11q-q5b(R223) — M7 S7-2 성과 탐색(게이트 S7-2G → 같은 위젯 안 시리즈) · 열람 기록 = 분석 칸 명령 API(셸과 한 인스턴스) →
//    S7-7 연간 리뷰 A 행 «탐색» 링크가 저절로 열린다.
// 🆕 E11q-q5c(R226) — M7 S7-3 드로다운 맥락(같은 성과 창구 · 엔진 기본 구간) → S12 목차 «하락 구간 맥락» 행 · S7-2 링크가 열린다.
// 🆕 E11q-q5c2(R228) — M7 S7-3b 슬리브 기여(라우트 인자 0 · 화면은 구간 필수 → 본문이 런타임 시계로 엔진 기본 구간
//    `contributionDefaultRange`(이번 달 1일 ~ 오늘 · 한국)를 넘긴다 · 계약 무변경) → S7-2 «슬리브 기여 보기» 가 열린다.
// 🆕 E11q-d1 — M8 문서 다섯 길: D-02 런북 목록 · 상세 · D-03 긴급 카드 · B-01 핸드북 목차 = 레지스트리 · B-02 `handbook://` 쪽 =
//    셸 라우터가 직접(같은 창구) · 원천 = 엔진 원고 번들(원장 · 키 0 — 온보딩 전에도 열린다) · 🔴 M4-12 ① 핸드북 override 의무 = 지킴
//    (비-null 단언 시험) · 긴급 카드 인쇄 = 이 폰에 인쇄 원천 없음 → 엔진이 슬롯 이름을 비운다(버튼 부재).
// 🆕 미결 342(설계 13 §8 R358) — M9 S06 조회 기기 연결 = 페어링 처리기 한 인스턴스([operatorPairingProvider] — 실행 묶음 `pairingRpc`
//    없음 = null): 설정 동작(발급 · 폐기) · S06 VM(QR 카드) · 설정 슬롯 `PAIRING_QR_DISPLAY`(QR 칸)가 같은 것을 쓴다(티켓 = 메모리 하나).
// 🆕 E11q-d2 — M8 D-01 장애 배너 = `OperatorIncidentRepository`(화면 원장의 열린 사건 → 엔진 `incidentBannerVmOf` · 온보딩 전 =
//    sim 원장 · 조치 링크 = 레지스트리에 본문이 있을 때만) · 🔴 M4-12 ① «장애 override 의무» = 지킴(비-null 단언 시험 — R104 d6 닫음).

import 'dart:async' show unawaited;

import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisKeySet, KisRestClient;
import 'package:core_engine/core_engine.dart'
    show
        OrderStop,
        ReissueItem,
        allOrdersStoppedLineOf,
        contributionDefaultRange,
        kX1EmergencyRestoreOpen,
        orderStopLinkOf;
import 'package:data_sync/data_sync.dart'
    show
        ContributionSettingSource,
        DeviceDraftStore,
        DeviceLocal,
        SqliteOnboardingProgressStore,
        SupabaseBootstrapSql,
        SupabaseDeviceLedger,
        SupabaseFirstClaim,
        SupabaseX1Emergency,
        supabaseReadModelsSql;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AlertRepository,
        AppRoutes,
        CommandApi,
        DraftStore,
        LedgerEventRepository,
        LedgerRepository,
        LedgerTrustRepository,
        OnboardingAction,
        OnboardingSlotIds,
        OpsSlotIds,
        X1SlotIds,
        RunMode,
        RunModeIsSim,
        SafetyState,
        SettingsActions,
        SettingsSlotIds,
        StepState;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:ui_analytics/planner.dart'
    show
        DepositPlannerScreen,
        plannerCommandApiProvider,
        plannerConfigRepositoryProvider,
        plannerWhatIfApiProvider;
import 'package:ui_analytics/ui_analytics.dart'
    show
        AnnualReviewScreen,
        ContributionScreen,
        DrawdownContextScreen,
        ExecutionGapScreen,
        GoalPathScreen,
        MonthlyReportScreen,
        PerformanceExploreScreen,
        RebalanceEventScreen,
        RebalancePreviewScreen,
        RebalanceTimelineScreen,
        ReportArchiveScreen,
        analyticsClockProvider,
        analyticsCommandApiProvider,
        analyticsLinkOpenerProvider,
        analyticsWhatIfApiProvider,
        executionGapRepositoryProvider,
        performanceRepositoryProvider,
        rebalanceRepositoryProvider,
        safetyRepositoryProvider;
import 'package:ui_journal/journal_draft.dart'
    show
        AdviceSkipForm,
        JournalDraftForm,
        LedgerEventForm,
        ManualFillForm,
        SelfReportForm,
        journalCommandApiProvider,
        journalDraftStoreProvider,
        journalLedgerEventRepositoryProvider,
        journalSettingsActionsProvider;
import 'package:ui_journal/ui_journal.dart'
    show
        AdviceDetail,
        AdviceHistory,
        AdviceInbox,
        HoldingDetail,
        HoldingsAllocation,
        HoldingsOverview,
        JournalBlindReview,
        JournalDecisionDetail,
        JournalReadView,
        JournalTimeline,
        JournalUnknownBoard,
        LedgerDiffs,
        LedgerRepairs,
        journalAdviceCommandApiProvider,
        journalAdviceRepositoryProvider,
        journalBlindReviewCommandApiProvider,
        journalClockProvider,
        journalConfigRepositoryProvider,
        journalHoldingsRepositoryProvider,
        journalLedgerRepositoryProvider,
        journalLedgerTrustRepositoryProvider,
        journalLinkOpenerProvider,
        journalRebalanceRepositoryProvider,
        journalSafetyRepositoryProvider,
        journalTimelineRepositoryProvider;
import 'package:ui_safety/sim_opening.dart'
    show SimOpeningCash, safetySimOpeningCommandApiProvider;
import 'package:ui_safety/ui_safety.dart'
    show
        BlockBoardScreen,
        HandoverWizardScreen,
        KillResumeGateScreen,
        KillSwitchScreen,
        KillSwitchSlot,
        PledgePanel,
        PostmortemScreen,
        RepairWizardScreen,
        ResumeGateScreen,
        ResumeReportScreen,
        RuleChangeGateScreen,
        SafetyX1SlotBuilder,
        SelfAuditResolveScreen,
        X1PlanWizardScreen,
        X1RecoveryRoute,
        X1RecoveryScreen,
        killSwitchHomeLead,
        safetyActionsProvider,
        safetyBlockBoardRepositoryProvider,
        safetyHandoverRepositoryProvider,
        safetyKillCommandApiProvider,
        safetyKillSwitchGateRepositoryProvider,
        safetyLinkOpenerProvider,
        safetyMigrationRepositoryProvider,
        safetyPledgeRepositoryProvider,
        safetyPostmortemRepositoryProvider,
        safetyRepairWizardRepositoryProvider,
        safetyResumeGateRepositoryProvider,
        safetyRuleChangeGateRepositoryProvider,
        safetySelfAuditResolveRepositoryProvider,
        safetySettingsActionsProvider,
        safetyX1SlotBuilderProvider;
import 'package:ui_settings/ui_settings.dart'
    show
        Accounts,
        AnnualReviewEntry,
        BackupRestore,
        Connections,
        Credentials,
        Devices,
        Diagnostics,
        MonthlyContribution,
        Operations,
        SettingsDisplayMode,
        SettingsHome,
        StrategyAllocation,
        settingsActionsProvider,
        settingsClockProvider,
        settingsDisplayModeProvider,
        settingsLinkOpenerProvider,
        settingsOpsStatusRepositoryProvider,
        settingsRepositoryProvider,
        settingsSlotBuilderProvider;
import 'package:ui_shell/ui_shell.dart';

import '../platform/platform.dart' show AndroidSealedBox;
import '../safety/biometric_sign_field.dart';
import '../safety/golden_selftest_field.dart';
import '../safety/pairing_qr_field.dart';
import '../safety/recovery_checksum_field.dart';
import '../safety/x1_receive_scan_field.dart';
import '../safety/x1_recovery_code_field.dart';
import '../safety/x1_reissue_field.dart';
import '../safety/x1_ticket_qr_field.dart';
import '../secret/github_archive_connect_field.dart';
import '../secret/healthchecks_connect_field.dart';
import '../secret/kis_key_set_field.dart';
import '../secret/notify_test_slot.dart';
import '../secret/restart_login_slot.dart';
import '../secret/secret_handoff.dart';
import '../secret/supabase_connect_field.dart';
import '../secret/supabase_login_field.dart';
import '../secret/supabase_reconnect.dart';
import '../secret/supabase_sql_field.dart';
import 'operator_advice.dart';
import 'operator_archive.dart';
import 'operator_backup.dart';
import 'operator_biometric.dart';
import 'operator_block_board.dart';
import 'operator_clock.dart'
    show operatorClockBeatProvider, operatorScreenClockOf;
import 'operator_command_api.dart';
import 'operator_display_mode.dart' show OperatorDisplayMode;
import 'operator_documents.dart';
import 'operator_golden.dart' show OperatorGolden;
import 'operator_handover.dart';
import 'operator_incident.dart';
import 'operator_journal.dart';
import 'operator_kill_switch.dart';
import 'operator_ledger_event.dart';
import 'operator_live_promotion.dart';
import 'operator_migration.dart';
import 'operator_onboarding.dart';
import 'operator_ops_status.dart';
import 'operator_ops_summary.dart';
import 'operator_order_stop.dart' show operatorOrderStopOf;
import 'operator_pairing.dart'
    show OperatorPairing, operatorPairingNowUtc, operatorPairingOf;
import 'operator_performance.dart';
import 'operator_pledge.dart';
import 'operator_postmortem.dart';
import 'operator_repair.dart';
import 'operator_reread.dart'
    show OperatorAlertRepository, OperatorLedgerRepository;
import 'operator_resume.dart';
import 'operator_rule_change.dart';
import 'operator_runtime.dart';
import 'operator_safety.dart';
import 'operator_self_audit_resolve.dart';
import 'operator_self_report.dart';
import 'operator_settings_actions.dart';
import 'operator_settings_repository.dart';
import 'operator_view.dart';
import 'operator_x1_plan.dart' show OperatorX1Plan;
import 'operator_x1_reissue.dart' show OperatorX1Reissue, x1ReissueFieldSlotOf;
import 'operator_x1_scan.dart'
    show OperatorX1ReceiveScan, operatorX1ReceiveScanOf;
import 'secure_screen.dart';

/// 실행 묶음(조립 앱이 주입).
final Provider<OperatorRuntime> operatorRuntimeProvider =
    Provider<OperatorRuntime>(
      (Ref ref) => throw UnimplementedError(
        'operatorRuntimeProvider must be overridden',
      ),
    );

/// 화면 상태(깨어남마다 바뀐다).
final ChangeNotifierProvider<ValueNotifier<OperatorView?>>
operatorViewProvider = ChangeNotifierProvider<ValueNotifier<OperatorView?>>(
  (Ref ref) => ref.watch(operatorRuntimeProvider).view,
);

/// 🆕 R484(미결 693 ⓑ) — 안전 상태 밖에서 모든 주문을 막는 까닭(홈 큰 카드) — 화면 상태 · 명령 확인이 바뀔 때 + 화면 시계의 박자마다
/// 다시 본다(봉인은 다른 잡이 원장에 적으므로 알려 주는 이가 없다).
final Provider<OrderStop?> operatorOrderStopProvider = Provider<OrderStop?>((
  Ref ref,
) {
  final OperatorRuntime rt = ref.watch(operatorRuntimeProvider);
  ref.watch(operatorViewProvider);
  ref.watch(operatorClockBeatProvider);
  rt.commandStop.addListener(ref.invalidateSelf);
  ref.onDispose(() => rt.commandStop.removeListener(ref.invalidateSelf));
  return operatorOrderStopOf(rt);
});

/// 🔴 화면이 읽는 원장 — 기동 판정이 고른 파일(첫 깨어남 전 · 온보딩 미완 = sim 파일).
final Provider<Database> operatorDbProvider = Provider<Database>(
  (Ref ref) =>
      ref.watch(operatorViewProvider).value?.db ??
      ref.watch(operatorRuntimeProvider).files.sim,
);

/// 🆕 R353(미결 365 · 368) — 일일 아카이브 · 바깥 올리기(한 인스턴스 — 깨어남 뒤 칸(`main.dart`)과 S09 «지금 백업»이 같은 것을
/// 쓴다 · 둘은 차례로 돈다).
final Provider<OperatorArchive> operatorArchiveProvider =
    Provider<OperatorArchive>(
      (Ref ref) => OperatorArchive(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 D9f2c(R355 · 미결 374 ⓐ ⓑ) — X1 옛 폰 4~9단계 재료 · 넘김 티켓 보관(한 인스턴스 — 단계 동작 · 화면 읽기 · QR 칸이 같은 것을
/// 쓴다 · 백업 = [operatorArchiveProvider] 같은 인스턴스 · 🔴 문 = core 그대로).
final Provider<OperatorX1Plan> operatorX1PlanProvider =
    Provider<OperatorX1Plan>((Ref ref) {
      final OperatorX1Plan p = OperatorX1Plan(
        ref.watch(operatorRuntimeProvider),
        backupNow: ref.watch(operatorArchiveProvider).backupNow,
      );
      ref.onDispose(p.dispose);
      return p;
    });

/// 🆕 E11q-c2(R201) — M9 S09 백업(한 인스턴스 — 읽기 · «지금 백업» 동작이 같은 것을 쓴다 · 만들면 읽기가 다시 낸다) ·
/// 🆕 R353 — 바깥 올리기 · 아카이브 체크포인트 = [operatorArchiveProvider].
final Provider<OperatorBackup> operatorBackupProvider =
    Provider<OperatorBackup>((Ref ref) {
      final OperatorBackup b = OperatorBackup(
        ref.watch(operatorRuntimeProvider),
        upload: ref.watch(operatorArchiveProvider),
      );
      ref.onDispose(b.dispose);
      return b;
    });

/// 🆕 미결 342 ⓐ(R358) — S06 조회 기기 페어링 처리기(한 인스턴스 — 설정 동작 · S06 VM · QR 칸이 같은 메모리 티켓을 쓴다 · 실행 묶음
/// `pairingRpc` 없음 = null → 카드 · 버튼 · QR 칸 부재).
final Provider<OperatorPairing?> operatorPairingProvider =
    Provider<OperatorPairing?>((Ref ref) {
      final OperatorPairing? p = operatorPairingOf(
        ref.watch(operatorRuntimeProvider),
      );
      if (p != null) ref.onDispose(p.dispose);
      return p;
    });

/// 🆕 R113 — 운영 상태(셸 · 설정 = 한 인스턴스 — 바깥 목록 캐시를 같이 쓴다).
final Provider<OperatorOpsStatusRepository> operatorOpsStatusProvider =
    Provider<OperatorOpsStatusRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorOpsStatusRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
        // 🆕 R201 — S09 백업.
        backup: ref.watch(operatorBackupProvider),
        // 🆕 R358 — S06 QR 카드(같은 처리기 인스턴스).
        pairing: ref.watch(operatorPairingProvider),
      );
    });

/// 🆕 R147 — 명령 API(알림 화면 주입 · 한 인스턴스 — 낸 명령의 접수증을 쥔다).
final Provider<OperatorCommandApi> operatorCommandApiProvider =
    Provider<OperatorCommandApi>(
      (Ref ref) => OperatorCommandApi(
        ref.watch(operatorRuntimeProvider),
        // 🆕 E11q-q6 — 정기 실사 제출(L-3 · 같은 세션 장부).
        selfReport: ref.watch(operatorSelfReportProvider),
        // 🆕 R393 — 입출금 · 분배금 기록 제출(L-4).
        ledgerEvent: ref.watch(operatorLedgerEventProvider),
        // 🆕 R493 — 투자 안내 기록 · 건너뜀 · 미룸.
        advice: ref.watch(operatorAdviceProvider),
      ),
    );

/// 🆕 R493 — 투자 안내(안내함 · 상세 · 지난 안내 · 기록 폼 · 명령 한 인스턴스 · 앱 안 모의 전용).
final Provider<OperatorAdvice> operatorAdviceProvider =
    Provider<OperatorAdvice>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorAdvice(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 R393(미결 495) — `L-4` 입출금 · 분배금 기록(폼 · 제출 한 인스턴스).
final Provider<OperatorLedgerEvent> operatorLedgerEventProvider =
    Provider<OperatorLedgerEvent>(
      (Ref ref) => OperatorLedgerEvent(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 E11q-q6 — `L-3` 정기 실사(세션 장부 · 세션 VM · 제출 — 한 인스턴스: 보유 · 일지 가림이 같은 장부를 읽는다 ·
/// 해소 링크 = 레지스트리에 `M5-13` 본문이 있을 때만).
final Provider<OperatorSelfReport> operatorSelfReportProvider =
    Provider<OperatorSelfReport>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      final OperatorSelfReport sr = OperatorSelfReport(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
      ref.onDispose(sr.sessions.dispose);
      return sr;
    });

/// 🆕 E11q-q6 — 입력 초안(`DraftStore` = 기기 로컬 봉함 · 원장 밖 별도 파일 · 계열 = 화면 상태의 실행 모드 ·
/// 처음 읽을 때 연다).
final Provider<DraftStore> operatorDraftStoreProvider = Provider<DraftStore>((
  Ref ref,
) {
  final OperatorRuntime rt = ref.watch(operatorRuntimeProvider);
  final DeviceLocal local = DeviceLocal.open(
    directory: rt.files.directory,
    box: AndroidSealedBox(),
    isSim: () => rt.view.value?.flags.runMode.isSim ?? true,
  );
  ref.onDispose(() => unawaited(local.close()));
  return DeviceDraftStore(local);
});

/// 🆕 R171 — 보유(H6-1 · 한 인스턴스 · 링크 = 셸이 실제로 쓰는 레지스트리에 본문이 있는 화면만).
final Provider<OperatorHoldingsRepository> operatorHoldingsProvider =
    Provider<OperatorHoldingsRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorHoldingsRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
        // 🆕 E11q-q6 — `L-3` 실사 세션 중 = «숨김»(같은 장부).
        selfReportSessions: ref.watch(operatorSelfReportProvider).sessions,
      );
    });

/// 🆕 E11q-q4a — 매매일지 읽기(J-1 · J-2 · J-3R · 회차 범위 · 한 인스턴스 · 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorJournalRepository> operatorJournalProvider =
    Provider<OperatorJournalRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorJournalRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
        // 🆕 E11q-q6 — `L-3` 실사 세션 중 = «숨김»(같은 장부).
        selfReportSessions: ref.watch(operatorSelfReportProvider).sessions,
      );
    });

/// 🆕 R172 — 리밸런싱(다음 회차 · H6-3 하단 · 한 인스턴스 · 미리보기 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorRebalanceRepository> operatorRebalanceProvider =
    Provider<OperatorRebalanceRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorRebalanceRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 E11q-q5a(R220) — M7 성과 창구(S7-7 연간 리뷰 · A 행 탐색 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorPerformanceRepository> operatorPerformanceProvider =
    Provider<OperatorPerformanceRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorPerformanceRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 E11q-q5a(R220) — S7-10 이행 갭(운영 방식 = 화면 상태).
final Provider<OperatorExecutionGapRepository> operatorExecutionGapProvider =
    Provider<OperatorExecutionGapRepository>(
      (Ref ref) =>
          OperatorExecutionGapRepository(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 R180 — M5-2 재개판 초안(이 앱 실행 동안 · 문항 제출과 게이트 읽기가 같이 쓴다).
final Provider<OperatorKillResumeDraft> operatorKillResumeDraftProvider =
    Provider<OperatorKillResumeDraft>((Ref ref) {
      final OperatorKillResumeDraft d = OperatorKillResumeDraft();
      ref.onDispose(d.dispose);
      return d;
    });

/// 🆕 R178 — M5-1 킬스위치 읽기(한 인스턴스 · 게이트 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorKillSwitchGateRepository>
operatorKillSwitchGateProvider = Provider<OperatorKillSwitchGateRepository>((
  Ref ref,
) {
  final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
  return OperatorKillSwitchGateRepository(
    ref.watch(operatorRuntimeProvider),
    hasBody: bodies.byPattern.containsKey,
    // 🆕 R180 — M5-2 게이트 = 문항 제출과 같은 초안.
    draft: ref.watch(operatorKillResumeDraftProvider),
  );
});

/// 🆕 R185 — M5-5 차단 보드 읽기(한 인스턴스 · 행 링크 · 재개 결정 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorBlockBoardRepository> operatorBlockBoardProvider =
    Provider<OperatorBlockBoardRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorBlockBoardRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
        // 🆕 R189 — 폰 = 안전 동작 창구 늘 주입(`safetyActionsProvider`) · 잠김(미결 169) = 아직 0 → RECON 해제 폼을 낸다.
        reconClearable: true,
      );
    });

/// 🆕 R280 — M5-13 원장 실사 해소 게이트 읽기(한 인스턴스 · 쓰기 = 안전 동작 인스턴스 `run(heldCommandsConfirm)`).
final Provider<OperatorSelfAuditResolveRepository>
operatorSelfAuditResolveProvider = Provider<OperatorSelfAuditResolveRepository>(
  (Ref ref) => OperatorSelfAuditResolveRepository(
    ref.watch(operatorRuntimeProvider),
    // 🆕 R385 — `L-3` 실사 세션 중 = «숨김»(같은 장부).
    selfReportSessions: ref.watch(operatorSelfReportProvider).sessions,
  ),
);

/// 🆕 R186 — X2 재개 리포트 · 게이트 읽기(한 인스턴스 · 리포트 링크 = 레지스트리에 본문이 있을 때만 · 🆕 R195 계절 3택 = 켜짐).
final Provider<OperatorResumeGateRepository> operatorResumeGateProvider =
    Provider<OperatorResumeGateRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorResumeGateRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 R367(미결 439) — 비상 복원 문 한 원천(거부 화면 링크 · X1 비상 화면 · 안전 동작이 같은 값을 본다) · 🔴 운영 = core 닫힘 상수
/// 그대로(여기서 열지 않는다 · 시험만 갈아 끼운다).
final Provider<bool> operatorX1EmergencyDoorProvider = Provider<bool>(
  (Ref ref) => kX1EmergencyRestoreOpen,
);

/// 🆕 R367 — 셸 없는 비상 화면이 서 있나(앱 루트가 켜고 끈다 · 서 있는 동안 = 그 내비게이터가 링크를 받는다).
final StateProvider<bool> operatorX1EmergencyPageProvider = StateProvider<bool>(
  (Ref ref) => false,
);

/// 🆕 E16j-b — X1 기기 이전 읽기(한 인스턴스 · 쓰기 = 안전 동작 인스턴스 `run` X1 id 6 · 슬롯 = 이 폰에 원천 없음 → 자리 부재).
final Provider<OperatorMigrationRepository> operatorMigrationProvider =
    Provider<OperatorMigrationRepository>((Ref ref) {
      final OperatorRuntime rt = ref.watch(operatorRuntimeProvider);
      // 🆕 D9f2b2b(R349 · 374 ⓒ) — 받기 스캔 칸 = 받기 흐름 + 플랫폼 스캐너 둘 다 있을 때만(없으면 받기 준비 화면 0 · 막힘 문장).
      return OperatorMigrationRepository(
        rt,
        planReceiveScanSlot: operatorX1ReceiveScanOf(rt) != null,
        // 🆕 D9f2c — 메모리 티켓(카드 · QR 칸 재료 · 바뀌면 다시 읽는다).
        plan: ref.watch(operatorX1PlanProvider),
        emergencyRestoreOpen: ref.watch(operatorX1EmergencyDoorProvider),
      );
    });

/// 🆕 E16j-a(R227) — X5 정정 마법사 읽기(한 인스턴스 · 대상 · 이력 · X1 안내 링크 = 레지스트리에 본문이 있을 때만 ·
/// 쓰기 = 안전 동작 인스턴스 — 단계 · 아무것도 안 하기 · 저널 · 정정 · 새 기준점).
final Provider<OperatorRepairWizardRepository> operatorRepairWizardProvider =
    Provider<OperatorRepairWizardRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorRepairWizardRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 R188 — M5-9 규칙 변경 게이트 읽기(한 인스턴스 · 쓰기 = 안전 동작 인스턴스 — 요청 · 승인 · 취소).
final Provider<OperatorRuleChangeGateRepository>
operatorRuleChangeGateProvider = Provider<OperatorRuleChangeGateRepository>(
  (Ref ref) =>
      OperatorRuleChangeGateRepository(ref.watch(operatorRuntimeProvider)),
);

/// 🆕 R191 — M5-11 위저드 원천 · 동작(한 인스턴스 — 읽기 · 설정 동작 인스턴스가 같은 것을 쓴다).
final Provider<OperatorHandover> operatorHandoverProvider =
    Provider<OperatorHandover>((Ref ref) {
      final OperatorHandover h = OperatorHandover(
        ref.watch(operatorRuntimeProvider),
      );
      ref.onDispose(h.close);
      return h;
    });

/// 🆕 R191 — M5-11 위저드 읽기(`m5HandoverWizard` · `handoverStatus` 같은 흐름 · 쓰기 창구 없음 = 행 동작 0).
final Provider<OperatorHandoverRepository> operatorHandoverRepositoryProvider =
    Provider<OperatorHandoverRepository>(
      (Ref ref) => OperatorHandoverRepository(
        ref.watch(operatorRuntimeProvider),
        ref.watch(operatorHandoverProvider),
        canAct: ref.watch(operatorSettingsActionsProvider) != null,
      ),
    );

/// 🆕 R173 — S7-6c «지금 기준 초안 보기»(엔진 What-if · 원장 상태 어댑터 · 리밸런싱 미리보기만).
final Provider<OperatorWhatIfApi> operatorWhatIfApiProvider =
    Provider<OperatorWhatIfApi>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorWhatIfApi(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 R133 — 홈 오늘 요약 · 운영 리듬(한 인스턴스).
final Provider<OperatorOpsSummaryRepository> operatorOpsSummaryProvider =
    Provider<OperatorOpsSummaryRepository>(
      (Ref ref) =>
          OperatorOpsSummaryRepository(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 E11q-d1 — M8 런북 · 긴급 카드(엔진 원고 번들 · 인쇄 = 이 폰 빌드 몫 없음).
final Provider<OperatorRunbookRepository> operatorRunbookProvider =
    Provider<OperatorRunbookRepository>(
      (Ref ref) => const OperatorRunbookRepository(),
    );

/// 🆕 E11q-d1 — M8 핸드북(엔진 원고 번들 · 설정 지문 = 화면이 읽는 원장 · 뒤처짐 = 엔진 규칙 지문 판정).
final Provider<OperatorHandbookRepository> operatorHandbookProvider =
    Provider<OperatorHandbookRepository>(
      (Ref ref) =>
          OperatorHandbookRepository(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 E11q-d2 — M8 D-01 장애 배너(화면 원장의 열린 사건 · 조치 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorIncidentRepository> operatorIncidentProvider =
    Provider<OperatorIncidentRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorIncidentRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 미결 243 ⓐ(R282) — `M5-4` postmortem 목록 + 쓰기(화면 원장의 열린 의무 건 · STOPPED 결정 링크 = 레지스트리에 본문이 있을 때만).
final Provider<OperatorPostmortemRepository> operatorPostmortemProvider =
    Provider<OperatorPostmortemRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorPostmortemRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
      );
    });

/// 🆕 R113 — 안전 상태(셸 · 일지 · 분석 = 한 인스턴스).
final Provider<OperatorSafetyRepository> operatorSafetyProvider =
    Provider<OperatorSafetyRepository>(
      (Ref ref) => OperatorSafetyRepository(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 R118 — 설정 · 온보딩 «동작»(금고 · 검증 HTTP 가 없으면 null = 컨트롤 부재 — 시험 · 화면 없는 조립).
final Provider<SettingsActions?> operatorSettingsActionsProvider =
    Provider<SettingsActions?>((Ref ref) {
      final OperatorRuntime rt = ref.watch(operatorRuntimeProvider);
      final vault = rt.vault;
      final net = rt.kisHttp;
      if (vault == null || net == null) return null;
      return OperatorSettingsActions(
        secrets: rt.secrets,
        vault: vault,
        clientOf: (KisCredentials c) =>
            KisRestClient(net, c, environment: c.environment),
        clock: rt.clock,
        sim: rt.files.sim,
        // 🆕 R412(미결 531) — X1 복구 화면이 «없는 키»를 곧바로 다시 센다.
        keysStored: () => rt.kisKeysStored.value++,
        // 🆕 R464(미결 691) — 모의 중 저장 뒤 «다른 카드와 같은 계좌»를 말한다(카드의 줄과 같은 모드 판정).
        runMode: () => rt.view.value?.flags.runMode ?? RunMode.simInternal,
        // 🆕 R160 — S10 무결성 자가진단 = 지금 화면이 읽는 원장.
        ledger: () => rt.view.value?.db,
        // 🆕 R167 — S10 골든벡터 셀프테스트(같은 원장에 기록).
        golden: rt.golden,
        // 🆕 R174 — S13 월 납입 쓰기(지금 화면 원장 · 신뢰 시각 · 이 기기 id · 없으면 null).
        contribution: () {
          final OperatorView? v = rt.view.value;
          final String? id = rt.deviceId;
          if (v == null || id == null) return null;
          return ContributionSettingSource(
            v.db,
            trusted: rt.trusted,
            clock: rt.clock,
            kr: rt.calendars.kr,
            deviceId: id,
          );
        },
        // 🆕 R191 — M5-11 위저드 동작 4(S5 고름 · 세션 시작 · 취소 · 확정 관문).
        handover: ref.watch(operatorHandoverProvider),
        // 🆕 R201 — S09 «지금 백업»(X1 `take` · 기기 안만).
        backup: ref.watch(operatorBackupProvider),
        // 🆕 E11k-c(R206) — o_07 ② 연결 확인 · 저장 뒤 신뢰 시각 바로 잼.
        supabaseTime: rt.supabaseTime,
        refreshTrusted: rt.refreshTrusted,
        // 🆕 E11k-d2(R216) — o_07 ③ 로그인.
        supabaseAuth: rt.supabaseAuth,
        // 🆕 R491(미결 743) — 처음 설정이 끝난 폰의 다시 로그인(글자 · 진척이 다르다).
        settled: () => operatorOnboardingDone(rt),
        // 🆕 E11q-s05(R252) — S05 실전 전환 요청 = 위저드 본문이 있을 때만 넘김 · 승격 = 생체 · 관찰 설정이 있을 때만.
        modeSwitch: ref
            .watch(shellRouteBodiesProvider)
            .byPattern
            .containsKey(AppRoutes.m5HandoverWizard),
        livePromotion: OperatorLivePromotion.availableIn(rt)
            ? OperatorLivePromotion(rt)
            : null,
        // 🆕 리뷰 3차 H1-1(R261) — 온보딩 마무리 뒤 엔진 깨어남 창구(실행 묶음 하나).
        wake: rt.wakeNow,
        // 🆕 R307 — o_10 healthchecks.io 연결 · o_09 시험 알림 왕복.
        healthchecks: rt.healthchecksOnboarding,
        // 🆕 R308 — o_08 GitHub 데이터 저장소 연결(이름 = 금고 밖 파일 · 토큰 = 금고).
        github: rt.githubArchiveOnboarding,
        githubRepo: rt.githubArchiveRepo,
        // 🆕 R358(미결 342) — S06 QR 발급 · 연결 끊기(같은 처리기 인스턴스 · 없음 = 구현 없음).
        pairing: ref.watch(operatorPairingProvider),
      );
    });

/// 🆕 R157 — 안전 동작(한 인스턴스 — 지금 = 서약).
final Provider<OperatorSafetyActions> operatorSafetyActionsProvider =
    Provider<OperatorSafetyActions>(
      (Ref ref) => OperatorSafetyActions(
        ref.watch(operatorRuntimeProvider),
        draft: ref.watch(operatorKillResumeDraftProvider),
        // 🆕 D9f2c — X1 옛 폰 4~9단계(같은 인스턴스가 티켓을 쥔다).
        x1Plan: ref.watch(operatorX1PlanProvider),
        x1EmergencyOpen: ref.watch(operatorX1EmergencyDoorProvider),
      ),
    );

/// 🆕 R115 — 온보딩 슬롯 빌더(M4-11 ①) — 엔진에 있는 키 세트의 시크릿 칸 · 🆕 R157 O-04 ② 서약(M5-8) · 🆕 R159 ③ 생체 서명 ·
/// 🆕 R167 ④ 골든벡터 셀프테스트 · 🆕 R206 o_07 ② Supabase 연결 칸 · 🆕 R216 ③ 로그인 칸 · 🆕 R229 ⑤ 복구 카드 체크섬 ·
/// 🆕 R307 o_10 healthchecks 두 키 칸 · o_09 진행 중 칸(보낸 시각 · 다시 보내기) · 🆕 R308 o_08 저장소 이름 · 토큰 칸 ·
/// 🆕 R358 설정 S06 `PAIRING_QR_DISPLAY` 조회 기기 연결 QR 칸(처리기 없음 = 자리 부재) ·
/// 나머지 = 자리 부재(크기 0 · 키 `m4-slot-absent`).
///
/// 🆕 R287 — 로그인 칸 위에 o_07 ① SQL 전문 칸(왕복이 조립된 폰만 · [bootstrapSql] = false(R-01 로그인 자리) = 없음 ·
/// 🆕 R491 처음 설정이 끝난 폰 = 없음 — SQL 은 이미 돌았다).
ShellSlotBuilder operatorSlotBuilder(
  OperatorRuntime rt, {
  bool bootstrapSql = true,
}) => (String slotId) {
  if (slotId == OnboardingSlotIds.pledgeWrite) return const PledgePanel();
  // 🆕 R248 — R-01 로그인 자리(연결 → 로그인 두 지점 · 칸 = 아래 o_07 ② · ③ 칸 그대로 · 제출 = 설정 동작 · 끝 = R-01 다시 읽기) ·
  //    기기 원장 읽기 없음 = 자리 부재(첫 화면 링크도 없다).
  final SupabaseDeviceLedger? ledger = rt.deviceLedger;
  if (slotId == OnboardingSlotIds.recoveryLogin && ledger != null) {
    return Consumer(
      builder: (BuildContext _, WidgetRef ref, Widget? _) {
        final SettingsActions? actions = ref.watch(
          operatorSettingsActionsProvider,
        );
        return RestartLoginSlot(
          connected: ledger.connected,
          field: operatorSlotBuilder(rt, bootstrapSql: false),
          run: actions == null
              ? null
              : (OnboardingAction a) => actions.run(a.id, args: a.args),
          onSettled: ref.read(operatorOnboardingProvider).poke,
          reconnect: rt.secrets.supabaseReconnect,
        );
      },
    );
  }
  // 🆕 R206 — o_07 ② 주소 · 공개 키 붙여넣기(KIS 칸과 같은 넘김 · 클립보드 정리 · 캡처 막기).
  if (slotId == OnboardingSlotIds.supabaseConnect) {
    return SupabaseReconnectField(
      asked: rt.secrets.supabaseReconnect,
      field: SupabaseConnectField(
        handoff: rt.secrets,
        janitor: rt.clipboard,
        secure: rt.secure,
      ),
    );
  }
  // 🆕 R216 — o_07 ③ 이메일 · 비밀번호 붙여넣기(② 통과 뒤 같은 단계 · 엔진 상세 VM 이 슬롯을 바꾼다).
  if (slotId == OnboardingSlotIds.supabaseLogin) {
    final Widget login = SupabaseLoginPanel(
      handoff: rt.secrets,
      janitor: rt.clipboard,
      secure: rt.secure,
    );
    // 끝난 폰 = 다시 로그인만(다른 프로젝트로 옮기는 길은 두지 않는다).
    if (operatorOnboardingDone(rt)) return login;
    // 🆕 R505(미결 781) — 처음 설정 중: 주소 · 공개 키 칸으로 되돌아가는 길이 있다 · 끝난 단계 = 그 길만(빈 로그인 칸 0 — 엔진 상세도
    //    동작을 걷는다). R-01([bootstrapSql] = false)은 진척이 아니라 금고를 본다 → 로그인 칸.
    final ValueNotifier<bool> asked = rt.secrets.supabaseReconnect;
    final bool allowed = operatorSupabaseReconnectAllowed(rt);
    if (bootstrapSql &&
        SqliteOnboardingProgressStore(
              rt.files.sim,
              clock: rt.clock,
            ).lastRecord('o_07')?.state ==
            StepState.verified) {
      return allowed
          ? SupabaseReconnectAsk(
              asked: asked,
              hint: SupabaseReconnectLabels.doneHint,
            )
          : const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (bootstrapSql && rt.supabaseRoundTrip != null)
          SupabaseSqlField(
            sql: () => SupabaseBootstrapSql.assemble(
              readModelsSql: supabaseReadModelsSql(),
            ),
          ),
        login,
        if (allowed)
          SupabaseReconnectAsk(
            asked: asked,
            hint: SupabaseReconnectLabels.loginHint,
          ),
      ],
    );
  }
  // 🆕 R307 — o_10 API key · Ping key 붙여넣기(Supabase 칸과 같은 넘김 · 클립보드 정리 · 캡처 막기).
  if (slotId == OnboardingSlotIds.healthchecksConnect) {
    return HealthchecksConnectField(
      handoff: rt.secrets,
      janitor: rt.clipboard,
      secure: rt.secure,
    );
  }
  // 🆕 R308 — o_08 저장소 이름 · Fine-grained 토큰 붙여넣기(healthchecks 칸과 같은 넘김 · 클립보드 정리 · 캡처 막기).
  if (slotId == OnboardingSlotIds.githubArchive) {
    return GithubArchiveConnectField(
      handoff: rt.secrets,
      janitor: rt.clipboard,
      secure: rt.secure,
    );
  }
  // 🆕 R307 — o_09 진행 중 칸(보낸 시각 = 진척 기록 · 다시 보내기 = 보내기와 같은 동작 · 값 칸 0).
  if (slotId == OnboardingSlotIds.notifyTest) {
    return Consumer(
      builder: (BuildContext _, WidgetRef ref, Widget? _) {
        final SettingsActions? actions = ref.watch(
          operatorSettingsActionsProvider,
        );
        return NotifyTestSlot(
          sentAt: () {
            final r = SqliteOnboardingProgressStore(
              rt.files.sim,
              clock: rt.clock,
            ).lastRecord('o_09');
            return r?.state == StepState.inProgress ? r!.updatedAtUtc : null;
          },
          run: actions == null
              ? null
              : (OnboardingAction a) => actions.run(a.id, args: a.args),
          onSettled: ref.read(operatorOnboardingProvider).poke,
        );
      },
    );
  }
  // 🆕 R358(미결 342 ⓒⓓ) — S06 조회 기기 연결 QR 칸(처리기의 메모리 티켓 · 캡처 막기 · 처리기 없음 = 자리 부재).
  if (slotId == SettingsSlotIds.pairingQrDisplay) {
    return Consumer(
      builder: (BuildContext _, WidgetRef ref, Widget? _) {
        final OperatorPairing? p = ref.watch(operatorPairingProvider);
        if (p == null) {
          return const SizedBox.shrink(key: Key('m4-slot-absent'));
        }
        return PairingQrField(
          ticket: p.ticket,
          secure: rt.secure,
          now: () => operatorPairingNowUtc(rt),
        );
      },
    );
  }
  // 🆕 R167 — O-04 ④ 골든벡터 셀프테스트(조립 앱 칸 · S10 과 같은 실행기 · 기록 = sim 파일).
  final OperatorGolden? golden = rt.golden;
  if (slotId == OnboardingSlotIds.selftestRun && golden != null) {
    return GoldenSelfTestField(run: () => golden.runHeadline(rt.files.sim));
  }
  // 🆕 R159 — O-04 ③ 생체 서명(플랫폼 몫 · 조립 앱 칸).
  if (slotId == OnboardingSlotIds.biometricSign) {
    return BiometricSignField(sign: OperatorBiometricSign(rt).sign);
  }
  // 🆕 R229 — O-04 ⑤ 복구 카드 체크섬(M4-10 · 종이 코드 다시 입력 → 첫 클레임 · 캡처 막기) · 흐름 없음 = 자리 부재.
  final SupabaseFirstClaim? claim = rt.firstClaim;
  if (slotId == OnboardingSlotIds.recoveryChecksum && claim != null) {
    return RecoveryChecksumField(
      confirm: claim.confirm,
      retry: claim.retry,
      pending: () => claim.fact().pending,
      secure: rt.secure,
    );
  }
  final KisKeySet? set = kisKeySetOfSlot(slotId);
  if (set == null) return const SizedBox.shrink(key: Key('m4-slot-absent'));
  return KisKeySetField(
    set: set,
    handoff: rt.secrets,
    janitor: rt.clipboard,
    secure: rt.secure,
  );
};

/// 🆕 E16t3c(R244) — X1 슬롯 빌더(01 §42 K274) — `SECRET_X1_RECOVERY_CODE` = 옛 종이 코드 + 새 복구 카드(비상 흐름 없음 = 자리 부재) ·
/// `SECRET_X1_REISSUE` = 🆕 R367 재발급 칸(지금 차례 항목의 붙여넣기 칸 → 확인하고 금고에 저장 · 설정 동작 없음 = 자리 부재) · 🆕 D9f2c(R355 · 374 ⓑ ⓕ) `X1_TICKET_QR_DISPLAY` = 넘김 QR 칸([plan] 의 메모리 티켓 ·
/// 다시 받기 · [plan] 없음 = 자리 부재) · 🆕 D9f2b2b(R349 · 374 ⓒ · 307) `X1_TICKET_QR_SCAN` = 새 폰 받기 스캔 칸(받기 흐름 + 플랫폼
/// 스캐너 · 하나라도 없으면 자리 부재) · 그 밖 = 자리 부재(크기 0 · 키 `x1-slot-absent`).
SafetyX1SlotBuilder operatorX1Slot(
  OperatorRuntime rt, {
  OperatorX1Plan? plan,
}) => (String slotId) {
  final SupabaseX1Emergency? e = rt.x1Emergency;
  if (slotId == X1SlotIds.recoveryCode && e != null) {
    return X1RecoveryCodeField(
      cardLines: e.cardLines,
      confirmCard: e.confirmCard,
      confirmed: () => e.cardConfirmed,
      handoff: rt.secrets,
      secure: rt.secure,
    );
  }
  if (slotId == X1SlotIds.reissueSecret) {
    return Consumer(
      builder: (BuildContext _, WidgetRef ref, Widget? _) {
        final SettingsActions? settings = ref.watch(
          operatorSettingsActionsProvider,
        );
        final OperatorX1Reissue? x = settings == null
            ? null
            : OperatorX1Reissue(rt, settings: settings);
        final ReissueItem? item = x?.turn();
        final String? field = item == null ? null : x1ReissueFieldSlotOf(item);
        if (x == null || item == null || field == null) {
          return const SizedBox.shrink(key: Key('x1-slot-absent'));
        }
        return X1ReissueField(
          key: ValueKey<ReissueItem>(item),
          item: item,
          held: x.held,
          save: x.save,
          field: operatorSlotBuilder(rt)(field),
        );
      },
    );
  }
  if (slotId == X1SlotIds.ticketQrDisplay && plan != null) {
    return X1TicketQrField(
      held: plan.held,
      reissue: plan.reissue,
      secure: rt.secure,
      now: () => rt.trusted.trustedNowUtc() ?? rt.clock.nowUtc(),
    );
  }
  final OperatorX1ReceiveScan? scan = operatorX1ReceiveScanOf(rt);
  if (slotId == X1SlotIds.ticketQrScan && scan != null) {
    return X1ReceiveScanField(
      scan: scan,
      handoff: rt.secrets,
      janitor: rt.clipboard,
      secure: rt.secure,
    );
  }
  return const SizedBox.shrink(key: Key('x1-slot-absent'));
};

/// 🆕 R182 — M8 운영 슬롯 빌더(01 §26 K19 · §34 K152) — 셸 킬스위치 자리(폰 홈 앱바 · 링크 화면 앱바) = `ui_safety`
/// `KillSwitchSlot`(꺼짐 = 발동 버튼 · 켜짐 = 상태 칩 → M5-1) · 🔴 셸은 자리만(확인 대화 · 핸들러 감싸기 0 — 04 §3-2) ·
/// 긴급정지 카드 인쇄(`emergencyCardPrint`) = 이 폰에 인쇄 원천 없음 → 자리 부재(크기 0 · 키 `m8-slot-absent`) ·
/// 🆕 E11q-d1 — 카드 VM 도 슬롯 이름을 비운다([kOperatorEmergencyCardPrintable] = false → 이 자리를 부르지 않는다).
Widget operatorOpsSlot(String slotId) {
  if (slotId == OpsSlotIds.killSwitch) return const KillSwitchSlot();
  return const SizedBox.shrink(key: Key('m8-slot-absent'));
}

/// 🆕 R468(미결 693 ⓐ) — 홈 큰 카드의 큰 글자: 킬스위치(늘 먼저 · `ui_safety` 글자) → 모든 주문이 막힌 까닭(엔진 글자 —
/// 잔고 불일치 · 재개 점검 · 장부 이상 · hold · 🆕 R484 [stop] = 기동 거부 · 리스 · 연결) → 없으면 null(카드 = 낙폭 단계).
/// 막지는 않는다 — 말할 뿐이다.
Widget? operatorHomeLead(SafetyState safety, {OrderStop? stop}) {
  final Widget? kill = killSwitchHomeLead(safety);
  if (kill != null) return kill;
  final String? line = allOrdersStoppedLineOf(safety, stop: stop);
  return line == null ? null : Text(line);
}

/// 🆕 R125 — 온보딩 읽기 모델(한 인스턴스 — 실측 캐시를 같이 쓴다).
final Provider<OperatorOnboardingRepository> operatorOnboardingProvider =
    Provider<OperatorOnboardingRepository>(
      (Ref ref) =>
          OperatorOnboardingRepository(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 R125 — 첫 실행 판정(미결 158) — 온보딩이 끝났나(`committed_at`).
final StreamProvider<bool> operatorOnboardingDoneProvider =
    StreamProvider<bool>(
      (Ref ref) => watchOnboardingDone(ref.watch(operatorRuntimeProvider)),
    );

/// 🆕 R125 — 셸 내비게이터 키.
final Provider<GlobalKey<NavigatorState>> operatorShellNavigatorKeyProvider =
    Provider<GlobalKey<NavigatorState>>(
      (Ref ref) => GlobalKey<NavigatorState>(debugLabel: 'shell'),
    );

/// 🆕 R125 — 온보딩 내비게이터 키.
final Provider<GlobalKey<NavigatorState>>
operatorOnboardingNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>(
  (Ref ref) => GlobalKey<NavigatorState>(debugLabel: 'onboarding'),
);

/// 🆕 R367 — 비상 내비게이터 키(셸 없는 비상 화면).
final Provider<GlobalKey<NavigatorState>>
operatorX1EmergencyNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>(
  (Ref ref) => GlobalKey<NavigatorState>(debugLabel: 'x1-emergency'),
);

Widget _alertCenter(Map<String, String> _) => const AlertCenter();

Widget _onboardingStart(Map<String, String> _) => const OnboardingStart();

Widget _onboardingMode(Map<String, String> _) => const OnboardingModePick();

Widget _onboardingSteps(Map<String, String> _) => const OnboardingStepList();

Widget _onboardingFinish(Map<String, String> _) => const OnboardingFinish();

Widget _onboardingRestart(Map<String, String> _) => const OnboardingRestart();

Widget _settingsCredentials(Map<String, String> _) => const Credentials();

Widget _settingsHome(Map<String, String> _) => const SettingsHome();

Widget _settingsConnections(Map<String, String> _) => const Connections();

Widget _settingsDevices(Map<String, String> _) => const Devices();

Widget _settingsAccounts(Map<String, String> _) => const Accounts();

Widget _settingsAllocation(Map<String, String> _) => const StrategyAllocation();

/// 🆕 E11q-s05(R252) — M9 S05 운용 관리(폰 전용 · 라우트 인자 0 · VM = 엔진 `operationsVmOf`).
Widget _settingsOperations(Map<String, String> _) => const Operations();

Widget _simOpeningCash(Map<String, String> _) => const SimOpeningCash();

Widget _settingsDiagnostics(Map<String, String> _) => const Diagnostics();

Widget _settingsBackup(Map<String, String> _) => const BackupRestore();

Widget _settingsAnnualReview(Map<String, String> _) =>
    const AnnualReviewEntry();

Widget _holdingsOverview(Map<String, String> _) => const HoldingsOverview();

Widget _holdingDetail(Map<String, String> p) =>
    HoldingDetail(holdingId: p['holdingId'] ?? '');

Widget _holdingsAllocation(Map<String, String> _) => const HoldingsAllocation();

Widget _planDeposit(Map<String, String> _) => const DepositPlannerScreen();

Widget _journalTimeline(Map<String, String> _) => const JournalTimeline();

Widget _journalDecision(Map<String, String> p) =>
    JournalDecisionDetail(decisionId: p['decisionId'] ?? '');

Widget _journalRead(Map<String, String> p) =>
    JournalReadView(decisionId: p['decisionId'] ?? '');

/// 🆕 미결 220 ⓔ — J-3 사전 저널(키 = 저널 id · 생성자 인자 그대로 · 키가 바뀌면 폼 상태를 새로).
Widget _journalDraft(Map<String, String> p) {
  final String id = p['decisionId'] ?? '';
  return JournalDraftForm(key: ValueKey<String>(id), decisionId: id);
}

// 🆕 R493 — X7 투자 안내 다섯(키 = 안내 id · 바뀌면 폼 상태를 새로).
Widget _adviceInbox(Map<String, String> _) => const AdviceInbox();

Widget _adviceHistory(Map<String, String> _) => const AdviceHistory();

Widget _adviceDetail(Map<String, String> p) {
  final String id = p['adviceId'] ?? '';
  return AdviceDetail(key: ValueKey<String>(id), adviceId: id);
}

Widget _adviceFill(Map<String, String> p) {
  final String id = p['adviceId'] ?? '';
  return ManualFillForm(key: ValueKey<String>(id), adviceId: id);
}

Widget _adviceSkip(Map<String, String> p) {
  final String id = p['adviceId'] ?? '';
  return AdviceSkipForm(key: ValueKey<String>(id), adviceId: id);
}

Widget _journalUnknownBoard(Map<String, String> _) =>
    const JournalUnknownBoard();

Widget _journalBlindReview(Map<String, String> _) => const JournalBlindReview();

Widget _journalRebalance(Map<String, String> p) {
  final String id = p['rebalanceEventId'] ?? '';
  return JournalTimeline(key: ValueKey<String>(id), rebalanceEventId: id);
}

Widget _killSwitch(Map<String, String> _) => const KillSwitchScreen();

Widget _releaseGate(Map<String, String> _) => const KillResumeGateScreen();

Widget _blockBoard(Map<String, String> _) => const BlockBoardScreen();

Widget _resumeReport(Map<String, String> _) => const ResumeReportScreen();

Widget _resumeGate(Map<String, String> _) => const ResumeGateScreen();

Widget _ruleChangeGate(Map<String, String> _) => const RuleChangeGateScreen();
Widget _postmortem(Map<String, String> _) => const PostmortemScreen();

Widget _selfAuditResolve(Map<String, String> _) =>
    const SelfAuditResolveScreen();

Widget _x1Plan(Map<String, String> _) => const X1PlanWizardScreen();

Widget _x1Receive(Map<String, String> _) =>
    const X1RecoveryScreen(route: X1RecoveryRoute.plan);

Widget _x1Emergency(Map<String, String> _) =>
    const X1RecoveryScreen(route: X1RecoveryRoute.emergency);

Widget _handoverWizard(Map<String, String> _) => const HandoverWizardScreen();

/// 🆕 E16j-a(R227) — 허브 · 대상 = 한 위젯(대상 id = 받은 인자 그대로 · 화면은 해석하지 않는다).
Widget _repairHub(Map<String, String> _) => const RepairWizardScreen();

Widget _repairTarget(Map<String, String> p) {
  final String id = p['targetId'] ?? '';
  return RepairWizardScreen(key: ValueKey<String>(id), targetId: id);
}

Widget _settingsContribution(Map<String, String> _) =>
    const MonthlyContribution();

Widget _rebalancePreview(Map<String, String> _) =>
    const RebalancePreviewScreen();

Widget _rebalanceHistory(Map<String, String> _) =>
    const RebalanceTimelineScreen();

Widget _rebalanceEvent(Map<String, String> p) {
  final String id = p['rebalanceEventId'] ?? '';
  return RebalanceEventScreen(key: ValueKey<String>(id), rebalanceEventId: id);
}

Widget _reportAnnual(Map<String, String> _) => const AnnualReviewScreen();

/// 🆕 R231 — S7-1 월간 리포트(그 달 = 받은 달 그대로 · 키 — 해석 · 검사 = 엔진).
Widget _reportMonthly(Map<String, String> p) {
  final String m = p['yyyyMm'] ?? '';
  return MonthlyReportScreen(key: ValueKey<String>(m), yyyyMm: m);
}

/// 🆕 R253 — S7-1b 보관함(라우트 인자 0 · VM = 엔진 `reportArchiveVmOf`).
Widget _reportArchive(Map<String, String> _) => const ReportArchiveScreen();

/// 🆕 R238 — S7-9 목표 경로(받은 달 그대로 · 키 = 달 — 진입점 = S7-1 「목표 경로 보기」).
Widget _reportGoalPath(Map<String, String> p) {
  final String m = p['yyyyMm'] ?? '';
  return GoalPathScreen(key: ValueKey<String>(m), yyyyMm: m);
}

/// S7-2 — 언제나 게이트부터(통과 사실 = 위젯 상태에만 · 03 §5 S7-2G ⓓ).
/// S7-3 — 엔진 기본 구간(인자 없음).
Widget _performanceDrawdown(Map<String, String> _) =>
    const DrawdownContextScreen();

/// 🆕 R228 — S7-3b(라우트 인자 0 · 화면은 구간 필수 → 엔진 기본 구간).
Widget _performanceContribution(Map<String, String> _) =>
    const _ContributionBody();

/// S7-3b 본문 — 런타임 시계 → 엔진 기본 구간(이번 달 · 한국) → 화면. 🔴 날짜 산술 = 엔진(`contributionDefaultRange`).
class _ContributionBody extends ConsumerWidget {
  const _ContributionBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ContributionScreen(
    range: contributionDefaultRange(
      ref.watch(operatorRuntimeProvider).clock.nowUtc(),
    ),
  );
}

Widget _performanceExplore(Map<String, String> _) =>
    const PerformanceExploreScreen();

Widget _executionGap(Map<String, String> _) => const ExecutionGapScreen();

/// 두 라우트 · 한 위젯(계약 v1.6 — 그 달 = 받은 달 그대로).
Widget _executionGapMonth(Map<String, String> p) {
  final String m = p['yyyyMm'] ?? '';
  return ExecutionGapScreen(key: ValueKey<String>(m), yyyyMm: m);
}

/// 🆕 R129 — 설정 읽기 모델(첫 칸 = S02 키 목록) · 🆕 R134 설정 홈 링크 = 셸이 실제로 쓰는 레지스트리에 본문이 있는 화면만.
final Provider<OperatorSettingsRepository> operatorSettingsRepositoryProvider =
    Provider<OperatorSettingsRepository>((Ref ref) {
      final ShellRouteBodies bodies = ref.watch(shellRouteBodiesProvider);
      return OperatorSettingsRepository(
        ref.watch(operatorRuntimeProvider),
        hasBody: bodies.byPattern.containsKey,
        // 🆕 R252 — S05 버튼 = 동작 창구가 있을 때만 · 신뢰 배지 = 홈 9b 와 한 인스턴스.
        canAct: ref.watch(operatorSettingsActionsProvider) != null,
        trustOf: ref.watch(operatorSelfReportProvider).gradeOf,
      );
    });

Widget _onboardingStep(Map<String, String> p) =>
    OnboardingStepDetail(stepId: p['stepId'] ?? '');

Widget _alertDetail(Map<String, String> p) =>
    AlertDetail(alertId: p['alertId'] ?? '');

Widget _watchdog(Map<String, String> _) => const WatchdogBoard();

Widget _opsRhythm(Map<String, String> _) => const OpsRhythm();

Widget _deviceRisk(Map<String, String> _) => const DeviceRiskBoard();

Widget _home(BuildContext _) => const OpsHome();

Widget _ledgerDiffs(Map<String, String> _) => const LedgerDiffs();

Widget _runbooks(Map<String, String> _) => const RunbookList();

/// 런북 상세(id = 받은 인자 그대로 · 모르는 id = 엔진 문장).
Widget _runbook(Map<String, String> p) {
  final String id = p['runbookId'] ?? '';
  return RunbookDetail(key: ValueKey<String>(id), runbookId: id);
}

Widget _emergencyCard(Map<String, String> _) => const EmergencyStopCard();

Widget _handbookIndex(Map<String, String> _) => const HandbookContents();

Widget _ledgerRepairs(Map<String, String> _) => const LedgerRepairs();

Widget _ledgerEvent(Map<String, String> _) => const LedgerEventForm();

Widget _ledgerSelfReport(Map<String, String> p) {
  final String m = p['yyyyMm'] ?? '';
  final String alias = p['accountAlias'] ?? '';
  return SelfReportForm(
    key: ValueKey<String>('$m/$alias'),
    yyyyMm: m,
    accountAlias: alias,
  );
}

/// 🔴 본문 레지스트리 — 실물이 있는 화면만(R104 d1).
const ShellRouteBodies
kOperatorRouteBodies = ShellRouteBodies(<String, ShellBodyBuilder>{
  AppRoutes.alertsInbox: _alertCenter,
  AppRoutes.alertDetail: _alertDetail,
  // 🆕 E11p3d-2(R109) — 감시 보드(로컬 판정 + 바깥 대조).
  AppRoutes.opsWatchdog: _watchdog,
  // 🆕 E11p3d-3a(R111) — 원장 대조 · 수리 기록(실물 = `SqliteLedgerRepository` · 같은 원장).
  AppRoutes.ledgerDiffs: _ledgerDiffs,
  AppRoutes.ledgerRepairs: _ledgerRepairs,
  // 🆕 R393(미결 495) — M6 L-4 입출금 · 분배금 기록(더보기 «운영» 카드 목적지 · 쓰기 = `OperatorCommandApi.recordLedgerEvent`).
  AppRoutes.ledgerEvent: _ledgerEvent,
  // 🆕 E11q-q6 — M6 L-3 정기 실사(그 달 · 그 계좌 · 세션 = 이 폰 · 가드 = 투자 안내 전용 — `SELF_AUDIT_DUE` 알림 ·
  //    L-1 자가 보고 대조 행 · 실사 결과 «다음 계좌» 목적지).
  AppRoutes.ledgerSelfReport: _ledgerSelfReport,
  // 🆕 E11p4b(R125) — 온보딩 넷(첫 화면 · 운영 방식 · 단계 목록 · 단계 상세 — 키 칸 = 슬롯 빌더 · 캡처 막기 = 칸이 스스로).
  AppRoutes.onboardingStart: _onboardingStart,
  AppRoutes.onboardingModePick: _onboardingMode,
  AppRoutes.onboardingSteps: _onboardingSteps,
  AppRoutes.onboardingStep: _onboardingStep,
  // 🆕 E11p4c(R127) — 마무리(O-04).
  AppRoutes.onboardingFinish: _onboardingFinish,
  // 🆕 R248 — R-01 기존 계정에서 다시 시작(O-00 링크 = 기기 원장 읽기 조립 있음 · 분기 = 새 폰 받기 · 비상 · 신규 온보딩).
  AppRoutes.onboardingRestart: _onboardingRestart,
  // 🆕 E11p4g(R156) — M5-14 가상 초기금(O-04 ⑥ 자동 매매 갈래 링크 목적지 · 제출 = `OperatorCommandApi` · R155).
  AppRoutes.m5SimOpeningCash: _simOpeningCash,
  // 🆕 E11p3d-5d(R129) — M9 S02 증권사 키(캡처 막기 = `kSecureRoutePatterns` · 키 칸 = 설정 슬롯 빌더).
  AppRoutes.settingsCredentials: _settingsCredentials,
  // 🆕 E11p3d-5e(R134) — M9 S01 설정 홈(더보기 탭 본문).
  AppRoutes.settingsHome: _settingsHome,
  // 🆕 E11p3d-5f(R140) — M9 S07 연결.
  AppRoutes.settingsConnections: _settingsConnections,
  // 🆕 E11p3d-5h(R146) — M9 S06 기기 · 접근.
  AppRoutes.settingsDevices: _settingsDevices,
  // 🆕 E11p3d-5i(R151) — M9 S03 계좌 · 매핑.
  AppRoutes.settingsAccounts: _settingsAccounts,
  // 🆕 E11q-s04b — M9 S04 배분 첫 판(보기 전용 · Bob R8b #307 `StrategyAllocation` · VM = R211 운영 설정 판 ·
  //    설정 판을 못 읽으면 공용 오류 화면 — 정본 기본값을 «읽은 것처럼» 보이지 않는다 K206).
  AppRoutes.settingsAllocation: _settingsAllocation,
  // 🆕 E11q-s05(R252) — M9 S05 운용 관리(모드 · 운영 방식 · 체험 · 램프 · 잡 · 엔진 상태 — 버튼 = 실전 전환 요청(→ M5-11 위저드) ·
  //    승격(생체 1회) · 운영 방식 전환 · 엔진 시작 · 중지 = 구현 원천 없음 → 엔진이 비운다 · M5-11 확정 성공 목적지 K175).
  AppRoutes.settingsOperations: _settingsOperations,
  // 🆕 E11p4k(R160) — M9 S10 진단(골든 = 실행기 전 판정 보류 · 무결성 = 정본 자가 대조).
  AppRoutes.settingsDiagnostics: _settingsDiagnostics,
  // 🆕 E11q-c2(R201) — M9 S09 백업·복원(«지금 백업» = X1 스냅숏 `take` · 기기 안만 · 바깥 올리기 = D9 미정 ·
  //    아카이브 IN_SYNC 전 = 엔진이 버튼을 비운다 K133 · 복원 = X1 마법사 몫 — 링크는 본문이 생기면).
  AppRoutes.settingsBackup: _settingsBackup,
  // 🆕 R168 — M9 S12 12월 연간 리뷰 목차(S01 카드 = 신뢰 시각 12월 · 목차 = 등록된 M7 화면만).
  AppRoutes.settingsAnnualReview: _settingsAnnualReview,
  // 🆕 E11q1(R171) — M6 H6-1 보유 현황(원장 · 모의 = 가상 현금 · 상세 · 배분 링크 = 등록되면).
  AppRoutes.holdingsOverview: _holdingsOverview,
  // 🆕 E11q1b(R172) — H6-2 종목 상세 · H6-3 슬리브 배분(= 홈 블록 4 탭 목적지 · 하단 다음 리밸런싱).
  AppRoutes.holdingsDetail: _holdingDetail,
  AppRoutes.holdingsAllocation: _holdingsAllocation,
  // 🆕 E11q2(R173) — M7 S7-6c 다음 리밸런싱 · 지금 기준 초안 · S7-6a 회차 목록 · S7-6b 회차 상세(원장 `rebalance_event`).
  AppRoutes.rebalancePreview: _rebalancePreview,
  AppRoutes.rebalanceHistory: _rebalanceHistory,
  AppRoutes.rebalanceEvent: _rebalanceEvent,
  // 🆕 E11q-q5a(R220) — M7 S7-7 연간 리뷰(S12 목차 «한 해의 결과» 목적지) · S7-10 이행 갭(S12 목차 · 월간 리포트 ⑧ 그 달).
  AppRoutes.reportAnnual: _reportAnnual,
  AppRoutes.ledgerExecutionGap: _executionGap,
  AppRoutes.ledgerExecutionGapMonth: _executionGapMonth,
  // 🆕 E11q-q5b(R223) — M7 S7-2 성과 탐색(게이트 → 시리즈 · S7-7 A 행 «탐색» 목적지).
  AppRoutes.performanceExplore: _performanceExplore,
  // 🆕 E11q-q5c(R226) — M7 S7-3 드로다운 맥락(S7-2 «낙폭 맥락 보기» · S12 목차 «하락 구간 맥락» 목적지).
  AppRoutes.performanceDrawdown: _performanceDrawdown,
  // 🆕 E11q-q5c2(R228) — M7 S7-3b 슬리브 기여(S7-2 «슬리브 기여 보기» 목적지 · 구간 = 엔진 기본).
  AppRoutes.performanceContribution: _performanceContribution,
  // 🆕 E11q-q5e(R231) — M7 S7-1 월간 리포트(읽을 때 짓기 · 신뢰 배지 = 브로커 대사 · 「자세히」 = S7-3 · S7-10 그 달 ·
  //    아카이브 = 🆕 R253 등록).
  AppRoutes.reportMonthly: _reportMonthly,
  // 🆕 E11q-s71b(R253) — M7 S7-1b 보관함(S7-1 «지난 리포트» 목적지 · 행 = S7-1 과 같은 «닫힌 달» · 링크 = 그 달 S7-1).
  AppRoutes.reportArchive: _reportArchive,
  // 🆕 E11q-q5d(R238) — M7 S7-9 목표 경로(S7-1 「목표 경로 보기」 목적지 하나 · 받은 달).
  AppRoutes.reportGoalPath: _reportGoalPath,
  // 🆕 E11q-q4a — M6 매매일지 읽기 넷(J-1 = «일지» 탭 본문 · J-2 = 일지 행 · H6-2 «매수 결정 보기» 목적지 ·
  //    J-3R = J-2 «저널 보기» 목적지 · J-1 회차 조건 = S7-6b «이 회차의 주문 n건» 목적지).
  AppRoutes.journalTimeline: _journalTimeline,
  AppRoutes.journalDecision: _journalDecision,
  AppRoutes.journalRead: _journalRead,
  // 🆕 미결 220 ⓔ — J-3 사전 저널 쓰기(키 = 저널 id · v1.35 K296 — `JOURNAL_MISSING` 배너 · 차단 보드 · J-2 «저널 작성» 목적지).
  AppRoutes.journalDraft: _journalDraft,
  AppRoutes.journalRebalance: _journalRebalance,
  // 🆕 R493 — X7 투자 안내(`A-1` 안내함 = 홈 안내 블록 · 알림 목적지 · `A-2` 상세 · `A-3` 기록 · `A-4` 건너뛰기 · 지난 안내).
  AppRoutes.adviceInbox: _adviceInbox,
  AppRoutes.adviceDetail: _adviceDetail,
  AppRoutes.adviceFill: _adviceFill,
  AppRoutes.adviceSkip: _adviceSkip,
  AppRoutes.adviceHistory: _adviceHistory,
  // 🆕 E11q-q4b — J-5 미해소 보드(J-1 «확인 중 n건» 배지 · `ORDER_OUTCOME_UNKNOWN` 알림 목적지 · 읽기만).
  AppRoutes.journalUnknownBoard: _journalUnknownBoard,
  // 🆕 E11q-j4 — J-4 사후 blind 리뷰(J-1 «리뷰 대기 n건» 배지 목적지 · 대기 목록의 머리 카드 · K24 = LIVE 원장만).
  AppRoutes.journalBlindReview: _journalBlindReview,
  // 🆕 E11q3(R174) — M7 S7-4 납입 플래너(미리보기 = 엔진 What-if · 등록 = 신뢰 시각 관문) · M9 S13 월 납입 설정.
  AppRoutes.planDeposit: _planDeposit,
  // 🆕 E11q-b1a(R178) — M5-1 킬스위치(발동 버튼 · 취소 보고 · 발동 뒤 기록 폼 · 체험 ⑤).
  AppRoutes.m5KillSwitch: _killSwitch,
  // 🆕 E11q-b1b(R180) — M5-2 재개 게이트(7문항 순차 · 서약 재생 · 7번 = 해제) → M5-1 게이트 링크가 저절로 열린다.
  AppRoutes.m5ReleaseGate: _releaseGate,
  // 🆕 E11q-b3(R185) — M5-5 차단 보드(홈 블록 1 · 3 · 알림 3종 · 대사 불일치 목적지 · 킬스위치 둘째 길 · 읽기만).
  AppRoutes.m5BlockBoard: _blockBoard,
  // 🆕 E11q-b2a(R186) — X2 재개 리포트 · 게이트(재개 미완 배너 · 차단 보드 재개 미완 행 · 알림 RESUME_COMPLETED 목적지 ·
  //    🆕 R195 계절 3택 쓰기 = 안전 동작 `run(seasonalWindowChoice)` · 🆕 R446 안전 정지 확인 = `run(resumeRelease)`).
  AppRoutes.x2ResumeReport: _resumeReport,
  AppRoutes.x2ResumeGate: _resumeGate,
  // 🆕 E11q-c0(R188) — M5-9 규칙 변경 게이트 «첫 승인 최소판»(SAF-405 첫 승인 요청 · 냉각 · 승인 · 취소).
  AppRoutes.m5RuleChangeGate: _ruleChangeGate,
  // 🆕 미결 243 ⓐ(R282 · K345) — M5-4 postmortem 목록 + 쓰기(D-01 «postmortem 쓰기» 배너 목적지 · 쓰기 = 안전 동작 `runPostmortem`).
  AppRoutes.m5Postmortem: _postmortem,
  // 🆕 R280 — M5-13 원장 실사 해소 게이트(L-3 결과 «차이 해소하기» · 차단 보드 «실사 해소 열기» · `ADVICE_SUPPRESSED` 알림 ·
  //    `ADVICE_LEDGER_UNVERIFIED` 해제 목적지 · 보관 일괄 확정 = 안전 동작 `run(heldCommandsConfirm)` · 수동 해제 0).
  AppRoutes.m5SelfAuditResolve: _selfAuditResolve,
  // 🆕 E16j-b — X1 기기 이전(옛 폰 마법사 = S06 · S09 `migrationLink` 목적지 · 새 폰 받기 · 비상 = R-01 분기 · 진행 = 1~3단계까지 ·
  //    4단계 이후 · 새 폰 복원 = 엔진 막힘 문장 — 미결 218) · 🆕 E16t3c 비상 앞쪽(시작 · 펜싱 · 재발급) 열림.
  AppRoutes.x1Migration: _x1Plan,
  AppRoutes.x1MigrationPlan: _x1Receive,
  AppRoutes.x1MigrationEmergency: _x1Emergency,
  // 🆕 E16j-a(R227) — X5 정정 마법사 허브 · 대상(L-1 «정정하기» · 차단 보드 · 배너 링크가 여기로 · 01 §8 미결 217).
  AppRoutes.x5RepairWizard: _repairHub,
  AppRoutes.x5RepairTarget: _repairTarget,
  // 🆕 E11q-c1(R191) — M5-11 simToAuto 위저드 · `handoverStatus` = 같은 본문(K173 · 알림 냉각 · 확정 목적지) ·
  //    M5-10 `m5HandoverGate` = 범위 밖 빈 자리(K174).
  AppRoutes.m5HandoverWizard: _handoverWizard,
  AppRoutes.handoverStatus: _handoverWizard,
  AppRoutes.settingsContribution: _settingsContribution,
  // 🆕 E11p3d-2b(R133) — H-02 운영 리듬(홈 블록 8 탭).
  AppRoutes.opsRhythm: _opsRhythm,
  // 🆕 E11p3d-2c(R136) — H-03 물리 리스크 점검(Android 전용 · 🆕 R301 진입 = S01 «기기 점검» 카드 · 홈 블록 9 = 화면 레인 다음 홈 카드).
  AppRoutes.opsDeviceRisk: _deviceRisk,
  // 🆕 E11q-d1 — M8 D-02 런북 목록 · 상세 · D-03 긴급 카드 · B-01 핸드북 목차(원고 번들 · `handbook://` 쪽 = 셸 라우터가 직접 ·
  //    🆕 R301 진입 = S01 «런북 목록» · «핸드북» 카드 — 긴급 카드는 런북 목록의 행이 유일한 출처).
  AppRoutes.opsRunbooks: _runbooks,
  AppRoutes.opsRunbook: _runbook,
  AppRoutes.opsEmergencyCard: _emergencyCard,
  AppRoutes.handbookIndex: _handbookIndex,
}, home: _home);

/// 🔴 operator 셸 주입 — 실물 있는 칸.
///
/// [displayMode] = 화면 모드(없음 = 설정 홈에 칸이 서지 않는다).
List<Override> operatorShellOverrides(
  OperatorRuntime runtime, {
  OperatorDisplayMode? displayMode,
}) => <Override>[
  settingsDisplayModeProvider.overrideWithValue(
    displayMode == null
        ? null
        : SettingsDisplayMode(
            now: displayMode.now,
            choose: displayMode.choose,
            light: AaqTheme.light(),
            dark: AaqTheme.dark(),
          ),
  ),
  operatorRuntimeProvider.overrideWithValue(runtime),
  shellPlatformProvider.overrideWithValue(ShellPlatform.androidOperator),
  // 🆕 R371(미결 452) — 시계 칸 넷 = 화면 시계(박자마다 새 객체 — 값이 그대로여도 화면이 신선도를 다시 본다).
  shellClockProvider.overrideWith(
    (Ref ref) => operatorScreenClockOf(ref, runtime.clock),
  ),
  shellConfigRepositoryProvider.overrideWithValue(
    OperatorConfigRepository(
      runtime.view,
      clock: runtime.clock,
      kr: runtime.calendars.kr,
    ),
  ),
  shellAlertRepositoryProvider.overrideWith(
    (Ref ref) => OperatorAlertRepository(
      ref.watch(operatorDbProvider),
      clock: runtime.clock,
    ) as AlertRepository,
  ),
  // 🆕 R147 — 확인(ack) = 명령 API(한 인스턴스) · 기기 id 없음 = null = 버튼 부재(셸 규약).
  shellAlertCommandApiProvider.overrideWith(
    (Ref ref) => runtime.deviceId == null
        ? null
        : ref.watch(operatorCommandApiProvider) as CommandApi,
  ),
  // 🆕 R157 — M5-8 서약(읽기 = sim 원장 · 쓰기 = 안전 동작 한 인스턴스 · 폰 = 늘 주입).
  safetyPledgeRepositoryProvider.overrideWith(
    (Ref ref) => OperatorPledgeRepository(ref.watch(operatorRuntimeProvider)),
  ),
  safetyActionsProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSafetyActionsProvider),
  ),
  // 🆕 R178 — M5-1 킬스위치 읽기 · 발동 · 기록 = 같은 명령 API 인스턴스(기기 id 없음 = null = 버튼 · 제출 부재) · 링크 = 셸.
  safetyKillSwitchGateRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorKillSwitchGateProvider),
  ),
  safetyKillCommandApiProvider.overrideWith(
    (Ref ref) => runtime.deviceId == null
        ? null
        : ref.watch(operatorCommandApiProvider) as CommandApi,
  ),
  safetyLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  // 🆕 R185 — M5-5 차단 보드 읽기(링크 = 위 셸 링크 열기 그대로).
  safetyBlockBoardRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorBlockBoardProvider),
  ),
  // 🆕 R280 — M5-13 원장 실사 해소 게이트 읽기(링크 = 위 셸 링크 열기 · 확정 = 위 안전 동작 인스턴스).
  safetySelfAuditResolveRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSelfAuditResolveProvider),
  ),
  // 🆕 R186 — X2 재개 리포트 · 게이트 읽기(링크 = 위 셸 링크 열기 · 계절 3택 쓰기 = 위 안전 동작 인스턴스 — R195).
  safetyResumeGateRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorResumeGateProvider),
  ),
  // 🆕 E16j-b — X1 기기 이전 읽기(시작 · 단계 · 그만두기 · 복구 단계 = 위 안전 동작 인스턴스).
  safetyMigrationRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorMigrationProvider),
  ),
  // 🆕 E16t3c(R244) — X1 슬롯 빌더(비상 복구 코드 · 재발급 값) · 🆕 D9f2c 티켓 QR 표시(같은 티켓 보관 인스턴스) · D9f2b2b 스캔.
  safetyX1SlotBuilderProvider.overrideWith(
    (Ref ref) =>
        operatorX1Slot(runtime, plan: ref.watch(operatorX1PlanProvider)),
  ),
  // 🆕 R227 — X5 정정 마법사 읽기(쓰기 = 위 안전 동작 인스턴스 · 링크 = 위 셸 링크 열기).
  safetyRepairWizardRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorRepairWizardProvider),
  ),
  // 🆕 R282 — M5-4 postmortem 읽기(쓰기 = 위 안전 동작 인스턴스 · 링크 = 위 셸 링크 열기).
  safetyPostmortemRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorPostmortemProvider),
  ),
  // 🆕 R188 — M5-9 규칙 변경 게이트 읽기(요청 · 승인 · 취소 = 위 안전 동작 인스턴스).
  safetyRuleChangeGateRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorRuleChangeGateProvider),
  ),
  // 🆕 R191 — M5-11 위저드 읽기 · 동작(= 설정 동작 인스턴스 — 없으면 null = 버튼 부재 · 링크 = 위 셸 링크 열기).
  safetyHandoverRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorHandoverRepositoryProvider),
  ),
  safetySettingsActionsProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSettingsActionsProvider),
  ),
  // 🆕 R156 — M5-14 가상 초기금 제출 = 같은 명령 API 인스턴스 · 기기 id 없음 = null = 제출 버튼 부재.
  safetySimOpeningCommandApiProvider.overrideWith(
    (Ref ref) => runtime.deviceId == null
        ? null
        : ref.watch(operatorCommandApiProvider) as CommandApi,
  ),
  // 🆕 R109 — 운영 상태(감시 보드 · 진단 = 실물 · 나머지 = 원천 없음).
  shellOpsStatusRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorOpsStatusProvider),
  ),
  // 🆕 R182 — M8 운영 슬롯 빌더(셸 킬스위치 자리 = `ui_safety` 발동 버튼 · 켜짐 칩 — 위 R178 주입을 그대로 쓴다).
  shellOpsSlotBuilderProvider.overrideWithValue(operatorOpsSlot),
  // 🆕 R465 — 홈 큰 카드 = 킬스위치가 켜져 있으면 그 글자가 먼저(글자 = `ui_safety` · 틀 = 셸) · 🆕 R468 그 밖에 모든 주문이 막힌 까닭.
  shellStatusLeadBuilderProvider.overrideWith((Ref ref) {
    final OrderStop? stop = ref.watch(operatorOrderStopProvider);
    return (SafetyState s) => operatorHomeLead(s, stop: stop);
  }),
  // 🆕 R484 — 안전 상태 밖의 까닭은 할 일이 다른 화면에 있다(그 밖 = 지금처럼 차단 현황).
  shellStatusLinkBuilderProvider.overrideWith((Ref ref) {
    final OrderStop? stop = ref.watch(operatorOrderStopProvider);
    return (SafetyState s) => orderStopLinkOf(s, stop: stop);
  }),
  // 🆕 E11q-d1 — M8 런북 · 긴급 카드 · 핸드북(🔴 M4-12 ① 핸드북 override 의무 · ② 런북 주입 — 엔진 원고 번들).
  shellRunbookRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorRunbookProvider),
  ),
  shellHandbookRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorHandbookProvider),
  ),
  // 🆕 E11q-d2 — M8 D-01 장애 배너(🔴 M4-12 ① 장애 override 의무 — 기본 null = 배너가 소리 없이 없다).
  shellIncidentRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorIncidentProvider),
  ),
  // 🆕 R115 — 온보딩 슬롯 빌더(본문 = 온보딩 원천이 서는 조각에서 등록 · 빌더는 미리).
  shellOnboardingSlotBuilderProvider.overrideWithValue(
    operatorSlotBuilder(runtime),
  ),
  // 🆕 R125 — 지금 서 있는 내비게이터의 키(온보딩 중 = 온보딩 · 뒤 = 셸) — 🔴 둘이 키를 나눠 쓰면 끝날 때
  //    온보딩 쪽 내비게이터(쌓인 화면째)가 셸 자리로 옮겨 붙는다(GlobalKey 재부착). 링크 열기 · 딥링크 중계 = 이 키를 따른다.
  shellNavigatorKeyProvider.overrideWith(
    // 🆕 R367 — 셸 없는 비상 화면이 서 있는 동안 = 비상 내비게이터(🆕 R412 온보딩보다 먼저 — 앱 루트와 같은 차례).
    (Ref ref) => ref.watch(operatorX1EmergencyPageProvider)
        ? ref.watch(operatorX1EmergencyNavigatorKeyProvider)
        : ref.watch(operatorOnboardingDoneProvider).valueOrNull == false
        ? ref.watch(operatorOnboardingNavigatorKeyProvider)
        : ref.watch(operatorShellNavigatorKeyProvider),
  ),
  // 🆕 R125 — 온보딩 읽기 모델.
  shellOnboardingRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorOnboardingProvider),
  ),
  // 🆕 R118 — 설정 · 온보딩 «동작» = 한 인스턴스(검증 진행 중 겹침을 한 곳에서 막는다).
  shellOnboardingActionsProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSettingsActionsProvider),
  ),
  settingsActionsProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSettingsActionsProvider),
  ),
  // 🆕 R129 — 설정 읽기 모델 · 🔴 설정 슬롯 빌더 = 온보딩과 같은 빌더(M4-12 ⑦ 주입 의무 · `SecretField` 한 벌 — 05 §4-1).
  settingsRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSettingsRepositoryProvider),
  ),
  settingsSlotBuilderProvider.overrideWithValue(operatorSlotBuilder(runtime)),
  // 🆕 R133 — H-01 오늘 요약 · H-02 리듬(실물) · 홈의 나머지 셋 = 원천 없음(지어내지 않는다).
  shellOpsSummaryRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorOpsSummaryProvider),
  ),
  shellAdviceRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorAdviceProvider),
  ),
  // 🆕 R171 — 보유(H6-1 = 원장 · 셸 홈 블록 4 · 일지 패키지 = 한 인스턴스).
  shellHoldingsRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorHoldingsProvider),
  ),
  // 🆕 E11q-q6 — 배지 = 원천 없음(그대로) · `L-3` 세션 = 정기 실사 한 인스턴스.
  shellLedgerTrustRepositoryProvider.overrideWith(
    (Ref ref) => OperatorLedgerTrustRepository(
      selfReport: ref.watch(operatorSelfReportProvider),
    ) as LedgerTrustRepository,
  ),
  // 🆕 R113 — 안전 상태 = 셸(H-01) · 일지 · 분석 한 인스턴스.
  shellSafetyRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSafetyProvider),
  ),
  // 🆕 R107 — 시크릿 · QR · 복구 라우트 = 캡처 막기(본문이 서 있는 동안).
  shellRouteBodiesProvider.overrideWithValue(
    secureRouteBodies(kOperatorRouteBodies, runtime.secure),
  ),
  // 🆕 R107 — https 링크 = 브라우저 · 앱 링크 = 셸(셸 기본 열기와 같은 내비게이터 · 홈 복귀).
  shellLinkOpenerProvider.overrideWith(
    (Ref ref) => OperatorLinkOpener(
      inner: ShellLinkOpener(
        navigatorKey: ref.watch(shellNavigatorKeyProvider),
        onHome: () => ref.read(shellTabIndexProvider.notifier).state = 0,
      ),
      external: runtime.openExternal,
    ),
  ),
  // 🆕 R111 — 일지 패키지 주입: 원장 읽기(화면이 고른 원장) · 시계 · 링크 열기 = 셸과 같은 것(https = 바깥).
  journalLedgerRepositoryProvider.overrideWith(
    (Ref ref) => OperatorLedgerRepository(
      ref.watch(operatorDbProvider),
      clock: runtime.clock,
      // 🆕 R385 — `L-3` 실사 세션 중 = «숨김»(같은 장부).
      selfReportSessions: ref.watch(operatorSelfReportProvider).sessions,
    ) as LedgerRepository,
  ),
  journalClockProvider.overrideWith(
    (Ref ref) => operatorScreenClockOf(ref, runtime.clock),
  ),
  // 🆕 E11q-q4a — 일지 읽기(J-1 · J-2 · J-3R · 회차 범위) · 기간 프리셋 · 슬리브 = 셸 설정 원천 한 인스턴스.
  journalTimelineRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorJournalProvider),
  ),
  journalConfigRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(shellConfigRepositoryProvider),
  ),
  journalHoldingsRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorHoldingsProvider),
  ),
  // 🆕 R172 — H6-3 하단 다음 리밸런싱(나머지 = 원천 없음 · q2).
  journalRebalanceRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorRebalanceProvider),
  ),
  journalLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  // 🆕 E11q-q6 — L-3 정기 실사 칸: 세션 VM · 세션 여닫기(이 폰 메모리) · 제출(명령 API 한 인스턴스) · 초안(기기 로컬).
  journalLedgerTrustRepositoryProvider.overrideWith(
    (Ref ref) => OperatorLedgerTrustRepository(
      selfReport: ref.watch(operatorSelfReportProvider),
    ) as LedgerTrustRepository,
  ),
  // 🆕 R393 — L-4 입력 폼(제출 = 위 명령 API 한 인스턴스).
  journalLedgerEventRepositoryProvider.overrideWith(
    (Ref ref) =>
        ref.watch(operatorLedgerEventProvider) as LedgerEventRepository,
  ),
  journalSettingsActionsProvider.overrideWith(
    (Ref ref) => OperatorSelfReportActions(
      ref.watch(operatorSelfReportProvider),
      clock: runtime.clock,
    ) as SettingsActions,
  ),
  journalCommandApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorCommandApiProvider) as CommandApi,
  ),
  // 🆕 R493 — X7 투자 안내 화면(읽기 = 홈 안내 블록과 한 인스턴스 · 명령 = 위 명령 API 한 인스턴스).
  journalAdviceRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorAdviceProvider),
  ),
  journalAdviceCommandApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorCommandApiProvider) as CommandApi,
  ),
  // 🆕 E11q-j4 — J-4 명령 칸 = 같은 명령 API 인스턴스(v1.7 «같은 API 의 프로바이더가 둘» · 01 §16-8).
  journalBlindReviewCommandApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorCommandApiProvider) as CommandApi,
  ),
  journalDraftStoreProvider.overrideWith(
    (Ref ref) => ref.watch(operatorDraftStoreProvider),
  ),
  // 🆕 R113 — 일지 화면의 차단 배너(원장 대조 · 수리 기록이 이미 읽는다).
  journalSafetyRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSafetyProvider),
  ),
  // 🆕 R113 — 분석 · 설정 패키지의 실물 칸(본문은 원천이 서는 조각에서 등록 · 칸은 미리).
  safetyRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorSafetyProvider),
  ),
  analyticsClockProvider.overrideWith(
    (Ref ref) => operatorScreenClockOf(ref, runtime.clock),
  ),
  analyticsLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  // 🆕 R173 — M7 리밸런싱 칸(일지 칸과 한 인스턴스) · 초안 창구.
  rebalanceRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorRebalanceProvider),
  ),
  // 🆕 E11q-q5a(R220) — M7 성과 창구(연간 리뷰만 원천 · 나머지 = «원천 없음») · 이행 갭.
  performanceRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorPerformanceProvider),
  ),
  executionGapRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorExecutionGapProvider),
  ),
  analyticsWhatIfApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorWhatIfApiProvider),
  ),
  // 🆕 R223 — S7-2G 「그래도 보기」 열람 기록 = 셸 명령 API 한 인스턴스.
  analyticsCommandApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorCommandApiProvider),
  ),
  // 🆕 R174 — S7-4 플래너 칸 = 같은 What-if · 셸 설정 원천 · 명령 API 인스턴스.
  plannerWhatIfApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorWhatIfApiProvider),
  ),
  plannerConfigRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(shellConfigRepositoryProvider),
  ),
  plannerCommandApiProvider.overrideWith(
    (Ref ref) => ref.watch(operatorCommandApiProvider),
  ),
  settingsClockProvider.overrideWith(
    (Ref ref) => operatorScreenClockOf(ref, runtime.clock),
  ),
  settingsLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  settingsOpsStatusRepositoryProvider.overrideWith(
    (Ref ref) => ref.watch(operatorOpsStatusProvider),
  ),
];
