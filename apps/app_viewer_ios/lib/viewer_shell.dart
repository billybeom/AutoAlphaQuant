// 🆕 R347(설계 13 §8 · R345 VA1 «R345b» · 01 §8 미결 223 꼬리 · 252 · 312) — 뷰어 셸 조립: 라우트 본문 · 시계 · 링크 열기 · 명령 칸.
//
// 🔴 이 앱은 조립만 한다 — 계산 · 판정 · 사용자에게 보이는 문장을 짓지 않는다(금지 2항 · 글자 = 계약 · 화면 패키지).
// 🔴 등록하는 본문 = 읽기 화면만 — 그 화면이 읽는 칸이 전부 이 파일 · `viewerReadModelOverrides` 로 서는 것.
//    빼는 것(docs/TARGETS.md · README §2): 키 입력(T-2) · J-3 사전 저널 폼(T-3 — iOS 가드가 `journalRead` 로 돌린다) ·
//    입금 플래너(T-4 · check_boundaries [7]) · 킬스위치 해제 화면(T-1) · 명령이 드는 화면(J-4 blind 리뷰 · 안내 수신함 ·
//    성과 탐색 — 명령 칸이 null 이 아닌 `CommandApi` 를 바란다) · 엔진 계산이 드는 화면(기여 = 기본 구간이 엔진 함수).
//    등록하지 않은 라우트 = 셸 «자리 부재»(`s01-placeholder`).
// 🔴 명령은 닫힌 쪽(01 §8 미결 252 · R345 VA4): 운영 폰이 지금 도는 실행 모드를 이 앱이 알 길이 없다(계약 칸 0 — 다음 계약 창
//    1.51 후보) → 명령 창구를 만들지 않는다 · 알림 확인 = 버튼 부재(null) · 미리보기(S7-6c) = null(T-4) ·
//    킬스위치 칸 = 막힌 표지 + `ModeMarkerText.unknown`. 모드를 모르는 채 명령을 내면 소비기가 «다른 실행 모드»로 거부하거나
//    지금 도는 원장에 닿지 않는다(R274 A3 · R277 VC5).

import 'package:domain_contracts/domain_contracts.dart'
    show AppRoutes, Clock, ModeMarkerText, OpsSlotIds;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_analytics/ui_analytics.dart'
    show
        AnnualReviewScreen,
        DrawdownContextScreen,
        ExecutionGapScreen,
        GoalPathScreen,
        MonthlyReportScreen,
        RebalanceEventScreen,
        RebalancePreviewScreen,
        RebalanceTimelineScreen,
        ReportArchiveScreen,
        analyticsClockProvider,
        analyticsLinkOpenerProvider,
        analyticsWhatIfApiProvider;
import 'package:ui_journal/ui_journal.dart'
    show
        HoldingDetail,
        HoldingsAllocation,
        HoldingsOverview,
        JournalDecisionDetail,
        JournalReadView,
        JournalTimeline,
        JournalUnknownBoard,
        LedgerDiffs,
        journalClockProvider,
        journalLinkOpenerProvider;
import 'package:ui_settings/ui_settings.dart'
    show
        Connections,
        Devices,
        Diagnostics,
        Operations,
        SettingsHome,
        StrategyAllocation,
        settingsClockProvider,
        settingsLinkOpenerProvider;
import 'package:ui_shell/ui_shell.dart'
    show
        AlertCenter,
        AlertDetail,
        DeviceRiskBoard,
        OpsHome,
        OpsRhythm,
        ShellBodyBuilder,
        ShellPlatform,
        ShellRouteBodies,
        WatchdogBoard,
        shellAlertCommandApiProvider,
        shellClockProvider,
        shellLinkOpenerProvider,
        shellOpsSlotBuilderProvider,
        shellPlatformProvider,
        shellRouteBodiesProvider;

/// 기기 벽시계(`DateTime.now`) — 🆕 R351 신뢰 시각(`ViewerServerClock`)의 감시값(잠듦 · 시계 바꿈을 본다 · 시각 원천 아님 · 392).
/// 🔵 화면 시계 칸 = `ViewerFreshnessClock`(`viewerAssembly`) — 이 시계를 화면 칸에 바로 넣지 않는다(시험만). 카운트다운은 엔진 값을
/// 그대로 그린다(README §3).
final class ViewerDeviceClock implements Clock {
  /// 만든다.
  const ViewerDeviceClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

/// 뷰어가 그리는 라우트 본문(패턴 → 본문) · 홈 탭 = 운영 홈(H-01).
final ShellRouteBodies viewerRouteBodies = ShellRouteBodies(
  <String, ShellBodyBuilder>{
    // ui_shell — 알림 · 운영 상태.
    AppRoutes.alertsInbox: (_) => const AlertCenter(),
    AppRoutes.alertDetail: (Map<String, String> p) =>
        AlertDetail(alertId: p['alertId'] ?? ''),
    AppRoutes.opsWatchdog: (_) => const WatchdogBoard(),
    AppRoutes.opsRhythm: (_) => const OpsRhythm(),
    AppRoutes.opsDeviceRisk: (_) => const DeviceRiskBoard(),
    // ui_settings — 보기만(조치 칸 = 기본 null · 키 입력 화면 0 — T-2).
    AppRoutes.settingsHome: (_) => const SettingsHome(),
    AppRoutes.settingsConnections: (_) => const Connections(),
    AppRoutes.settingsDevices: (_) => const Devices(),
    AppRoutes.settingsAllocation: (_) => const StrategyAllocation(),
    AppRoutes.settingsOperations: (_) => const Operations(),
    AppRoutes.settingsDiagnostics: (_) => const Diagnostics(),
    // ui_journal — 보유 · 일지 읽기 · 원장 대조(J-3 폼 0 — T-3).
    AppRoutes.holdingsOverview: (_) => const HoldingsOverview(),
    AppRoutes.holdingsDetail: (Map<String, String> p) =>
        HoldingDetail(holdingId: p['holdingId'] ?? ''),
    AppRoutes.holdingsAllocation: (_) => const HoldingsAllocation(),
    AppRoutes.journalTimeline: (_) => const JournalTimeline(),
    AppRoutes.journalDecision: (Map<String, String> p) =>
        JournalDecisionDetail(decisionId: p['decisionId'] ?? ''),
    AppRoutes.journalRead: (Map<String, String> p) =>
        JournalReadView(decisionId: p['decisionId'] ?? ''),
    AppRoutes.journalRebalance: (Map<String, String> p) {
      final String id = p['rebalanceEventId'] ?? '';
      return JournalTimeline(key: ValueKey<String>(id), rebalanceEventId: id);
    },
    AppRoutes.journalUnknownBoard: (_) => const JournalUnknownBoard(),
    AppRoutes.ledgerDiffs: (_) => const LedgerDiffs(),
    // ui_analytics — 리밸런싱 · 리포트 · 이행 갭(플래너 0 — T-4 · [7]).
    AppRoutes.rebalancePreview: (_) => const RebalancePreviewScreen(),
    AppRoutes.rebalanceHistory: (_) => const RebalanceTimelineScreen(),
    AppRoutes.rebalanceEvent: (Map<String, String> p) {
      final String id = p['rebalanceEventId'] ?? '';
      return RebalanceEventScreen(
        key: ValueKey<String>(id),
        rebalanceEventId: id,
      );
    },
    AppRoutes.reportAnnual: (_) => const AnnualReviewScreen(),
    AppRoutes.reportMonthly: (Map<String, String> p) {
      final String m = p['yyyyMm'] ?? '';
      return MonthlyReportScreen(key: ValueKey<String>(m), yyyyMm: m);
    },
    AppRoutes.reportArchive: (_) => const ReportArchiveScreen(),
    AppRoutes.reportGoalPath: (Map<String, String> p) {
      final String m = p['yyyyMm'] ?? '';
      return GoalPathScreen(key: ValueKey<String>(m), yyyyMm: m);
    },
    AppRoutes.performanceDrawdown: (_) => const DrawdownContextScreen(),
    AppRoutes.ledgerExecutionGap: (_) => const ExecutionGapScreen(),
    AppRoutes.ledgerExecutionGapMonth: (Map<String, String> p) {
      final String m = p['yyyyMm'] ?? '';
      return ExecutionGapScreen(key: ValueKey<String>(m), yyyyMm: m);
    },
  },
  home: (BuildContext _) => const OpsHome(),
);

/// 셸 칸 — 플랫폼 · 본문 · 시계 · 링크 열기 · 명령 칸(닫힌 쪽).
List<Override> viewerShellOverrides({required Clock clock}) => <Override>[
  shellPlatformProvider.overrideWithValue(ShellPlatform.iosViewer),
  shellRouteBodiesProvider.overrideWithValue(viewerRouteBodies),
  // 시계 — 화면 패키지마다 칸이 따로다(같은 원천).
  shellClockProvider.overrideWithValue(clock),
  journalClockProvider.overrideWithValue(clock),
  analyticsClockProvider.overrideWithValue(clock),
  settingsClockProvider.overrideWithValue(clock),
  // 링크 열기 — 셸 내비게이터 하나로(운영 앱과 같은 길).
  journalLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  analyticsLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  settingsLinkOpenerProvider.overrideWith(
    (Ref ref) => ref.watch(shellLinkOpenerProvider),
  ),
  // 명령 = 닫힌 쪽(252) — null = 버튼 부재(알림 확인 · 미리보기).
  shellAlertCommandApiProvider.overrideWithValue(null),
  analyticsWhatIfApiProvider.overrideWithValue(null),
  shellOpsSlotBuilderProvider.overrideWithValue(viewerOpsSlot),
];

/// 셸 운영 칸 — 킬스위치 칸 = 막힌 표지(252) · 그 밖 칸 = 빈 자리.
///
/// 🔵 칸 id = 글자(열거 아님) — 전부 받는 갈래(C-12) 대신 같음 비교 하나.
Widget viewerOpsSlot(String slotId) => slotId == OpsSlotIds.killSwitch
    ? const ViewerKillSwitchBlocked()
    : const SizedBox.shrink(key: Key('v01-slot-none'));

/// 킬스위치 칸의 막힌 표지 — 운영 폰이 지금 도는 실행 모드를 모른다(252) · 누를 수 없다.
class ViewerKillSwitchBlocked extends StatelessWidget {
  /// 만든다.
  const ViewerKillSwitchBlocked({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 8),
    child: Tooltip(
      message: ModeMarkerText.unknown,
      child: Chip(
        key: Key('v01-kill-blocked'),
        avatar: Icon(Icons.block, size: 18),
        label: Text(ModeMarkerText.unknown),
      ),
    ),
  );
}
